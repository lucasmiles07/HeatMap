-- Heatspot RPCs and views (Section 8, 9).
-- Public heat is exposed ONLY through SECURITY DEFINER functions that return safe
-- aggregates with k-anonymity applied — never raw contributions (Section 4, 8).

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.current_k()
returns int language sql stable as $$
    select k_anonymity from public.app_config where id = 1;
$$;

-- Are two users mutually accepted close friends?
create or replace function public.are_close_friends(a uuid, b uuid)
returns boolean language sql stable as $$
    select exists (
        select 1 from public.friendships f1
        join public.friendships f2
          on f1.user_id = f2.friend_id and f1.friend_id = f2.user_id
        where f1.user_id = a and f1.friend_id = b
          and f1.status = 'accepted' and f2.status = 'accepted'
    );
$$;

-- Places with lat/lon split out for the client (avoids shipping WKB).
create or replace view public.places_with_latlon as
    select id, name, type,
           st_y(location::geometry) as latitude,
           st_x(location::geometry) as longitude,
           radius_m, region
    from public.places;

-- ---------------------------------------------------------------------------
-- get_place_heat(bbox) — k-anonymized live heat (Section 4, 9).
-- Emits a row only when distinct non-low-key live contributors >= K, so sub-K
-- places are invisible publicly. Low-key contributions are excluded from the
-- public count and cap displayed intensity.
-- ---------------------------------------------------------------------------
create or replace function public.get_place_heat(
    min_lat double precision, min_lon double precision,
    max_lat double precision, max_lon double precision
)
returns table (
    place_id uuid, place_name text, latitude double precision, longitude double precision,
    live_count int, planned_count int, intensity double precision,
    dominant_tags text[], meets_k_anonymity boolean
)
language sql stable security definer set search_path = public as $$
    with k as (select current_k() as k),
    bbox as (
        select st_makeenvelope(min_lon, min_lat, max_lon, max_lat, 4326)::geography as env
    ),
    active as (  -- active, public-counting live contributions (low_key excluded)
        select c.place_id, c.user_id, c.activity_tags, c.start_at, c.expires_at, c.low_key
        from public.contributions c
        where c.kind = 'live' and c.expires_at > now()
    ),
    per_place as (
        select
            p.id as place_id, p.name as place_name,
            st_y(p.location::geometry) as latitude,
            st_x(p.location::geometry) as longitude,
            count(distinct a.user_id) filter (where not a.low_key) as live_count,
            bool_or(a.low_key) as has_low_key,
            -- recency-weighted intensity: avg fraction of life remaining
            coalesce(avg(
                greatest(0.0, least(1.0,
                    extract(epoch from (a.expires_at - now())) /
                    nullif(extract(epoch from (a.expires_at - a.start_at)), 0)
                ))
            ) filter (where not a.low_key), 0) as avg_remaining,
            (select count(distinct c2.id) from public.contributions c2
             where c2.place_id = p.id and c2.kind = 'planned'
               and coalesce(c2.scheduled_at, c2.expires_at) > now()) as planned_count
        from public.places p
        join bbox on st_intersects(p.location, bbox.env)
        left join active a on a.place_id = p.id
        group by p.id, p.name, p.location
    )
    select
        pp.place_id, pp.place_name, pp.latitude, pp.longitude,
        pp.live_count, pp.planned_count::int,
        -- intensity scales with count and recency; low-key caps it (Section 4).
        case when pp.has_low_key
             then least(0.5, (pp.live_count / 8.0) * greatest(0.3, pp.avg_remaining))
             else least(1.0, (pp.live_count / 8.0) * greatest(0.3, pp.avg_remaining))
        end as intensity,
        coalesce((select array_agg(tag order by cnt desc)
         from (
            select tag, count(*) as cnt
            from active a2, unnest(a2.activity_tags) as tag
            where a2.place_id = pp.place_id and not a2.low_key
            group by tag order by cnt desc limit 4
         ) t), '{}') as dominant_tags,
        (pp.live_count >= (select k from k)) as meets_k_anonymity
    from per_place pp
    -- defense in depth: never emit sub-K places publicly (Section 4)
    where pp.live_count >= (select k from k);
$$;

-- ---------------------------------------------------------------------------
-- get_planned(bbox) — upcoming planned events with interest counts (Section 6, 9).
-- Exposes no user ids. `viewer_interested` reflects the caller's own RSVP.
-- ---------------------------------------------------------------------------
create or replace function public.get_planned(
    min_lat double precision, min_lon double precision,
    max_lat double precision, max_lon double precision
)
returns table (
    id uuid, place_id uuid, place_name text,
    latitude double precision, longitude double precision,
    activity_tags text[], label text, scheduled_at timestamptz,
    interested_count int, threshold int, viewer_interested boolean
)
language sql stable security definer set search_path = public as $$
    select
        c.id, p.id as place_id, p.name as place_name,
        st_y(p.location::geometry), st_x(p.location::geometry),
        c.activity_tags, c.label, c.scheduled_at,
        (select count(*)::int from public.interests i where i.contribution_id = c.id),
        c.threshold,
        exists (select 1 from public.interests i
                where i.contribution_id = c.id and i.user_id = auth.uid())
    from public.contributions c
    join public.places p on p.id = c.place_id
    where c.kind = 'planned'
      and c.expires_at > now()   -- persist past start time; client recolors started→red
      and st_intersects(p.location,
            st_makeenvelope(min_lon, min_lat, max_lon, max_lat, 4326)::geography)
    order by c.scheduled_at asc nulls last;
$$;

-- ---------------------------------------------------------------------------
-- get_close_friends_present() — the ONLY place a name appears (Section 4).
-- All three conditions enforced: mutual accepted friends, active contribution,
-- and visibility = close_friends. Place-level only.
-- ---------------------------------------------------------------------------
create or replace function public.get_close_friends_present()
returns table (friend_id uuid, display_name text, place_id uuid, place_name text)
language sql stable security definer set search_path = public as $$
    select distinct pr.id, pr.display_name, p.id, p.name
    from public.contributions c
    join public.profiles pr on pr.id = c.user_id
    join public.places p on p.id = c.place_id
    where c.kind = 'live' and c.expires_at > now()
      and c.visibility = 'close_friends'
      and public.are_close_friends(auth.uid(), c.user_id);
$$;

-- ---------------------------------------------------------------------------
-- create_contribution(...) — live or planned (Section 7, 9).
-- ---------------------------------------------------------------------------
create or replace function public.create_contribution(
    place_id uuid,
    kind contribution_kind,
    activity_tags text[],
    label text default null,
    duration_minutes int default 60,
    scheduled_at timestamptz default null,
    low_key boolean default false,
    visibility visibility_type default 'public_anon',
    threshold int default null
)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
    new_id uuid;
    expires timestamptz;
begin
    if auth.uid() is null then
        raise exception 'must be authenticated';
    end if;

    if kind = 'planned' then
        -- planned heat lives ~2h past its scheduled start unless it promotes earlier
        expires := coalesce(scheduled_at, now()) + interval '2 hours';
    else
        expires := now() + make_interval(mins => coalesce(duration_minutes, 60));
    end if;

    insert into public.contributions
        (user_id, place_id, kind, activity_tags, label, start_at, expires_at,
         scheduled_at, low_key, visibility, threshold)
    values
        (auth.uid(), place_id, kind, activity_tags, label, now(), expires,
         scheduled_at, low_key, visibility, threshold)
    returning id into new_id;

    return new_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- stop_contribution / extend_contribution — owner controls (Section 4, 6).
-- ---------------------------------------------------------------------------
create or replace function public.stop_contribution(contribution_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
    update public.contributions
       set expires_at = now()
     where id = contribution_id and user_id = auth.uid();
end;
$$;

create or replace function public.extend_contribution(contribution_id uuid, minutes int)
returns void
language plpgsql security definer set search_path = public as $$
begin
    update public.contributions
       set expires_at = expires_at + make_interval(mins => minutes)
     where id = contribution_id and user_id = auth.uid();
end;
$$;

-- ---------------------------------------------------------------------------
-- toggle_interest(contribution_id) — RSVP on/off, returns new state (Section 9).
-- Promotes the planned event to live when threshold is met (Section 7).
-- ---------------------------------------------------------------------------
create or replace function public.toggle_interest(contribution_id uuid)
returns boolean
language plpgsql security definer set search_path = public as $$
declare
    now_interested boolean;
    cnt int;
    thr int;
begin
    if exists (select 1 from public.interests
               where contribution_id = toggle_interest.contribution_id
                 and user_id = auth.uid()) then
        delete from public.interests
         where contribution_id = toggle_interest.contribution_id
           and user_id = auth.uid();
        now_interested := false;
    else
        insert into public.interests (contribution_id, user_id)
        values (toggle_interest.contribution_id, auth.uid())
        on conflict do nothing;
        now_interested := true;
    end if;

    -- Threshold promotion (Section 7): blue → red when interest >= threshold.
    select count(*) into cnt from public.interests
        where interests.contribution_id = toggle_interest.contribution_id;
    select threshold into thr from public.contributions
        where id = toggle_interest.contribution_id;
    if thr is not null and cnt >= thr then
        perform public.promote_contribution(toggle_interest.contribution_id);
    end if;

    return now_interested;
end;
$$;

-- ---------------------------------------------------------------------------
-- promote_contribution(id) — turn a planned event into live heat (Section 7).
-- ---------------------------------------------------------------------------
create or replace function public.promote_contribution(contribution_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
    update public.contributions
       set kind = 'live',
           promoted = true,
           start_at = now(),
           expires_at = greatest(now() + interval '90 minutes', expires_at)
     where id = contribution_id and kind = 'planned';
end;
$$;

-- ---------------------------------------------------------------------------
-- Friends RPCs (Section 8).
-- ---------------------------------------------------------------------------
create or replace function public.send_friend_request(target_handle text)
returns void
language plpgsql security definer set search_path = public as $$
declare target uuid;
begin
    select id into target from public.profiles where handle = target_handle;
    if target is null then raise exception 'no such handle'; end if;
    insert into public.friendships (user_id, friend_id, status)
    values (auth.uid(), target, 'pending')
    on conflict (user_id, friend_id) do nothing;
end;
$$;

create or replace function public.accept_friend(requester_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
    -- mark the incoming request accepted and create/accept the reverse edge
    update public.friendships set status = 'accepted'
        where user_id = requester_id and friend_id = auth.uid();
    insert into public.friendships (user_id, friend_id, status)
        values (auth.uid(), requester_id, 'accepted')
        on conflict (user_id, friend_id) do update set status = 'accepted';
end;
$$;

create or replace function public.remove_friend(other_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
    delete from public.friendships
     where (user_id = auth.uid() and friend_id = other_id)
        or (user_id = other_id and friend_id = auth.uid());
end;
$$;

create or replace function public.get_accepted_friends()
returns table (id uuid, handle text, display_name text, avatar_url text, settings jsonb)
language sql stable security definer set search_path = public as $$
    select pr.id, pr.handle, pr.display_name, pr.avatar_url, pr.settings
    from public.profiles pr
    where public.are_close_friends(auth.uid(), pr.id);
$$;

create or replace function public.get_pending_requests()
returns table (id uuid, handle text, display_name text, avatar_url text, settings jsonb)
language sql stable security definer set search_path = public as $$
    select pr.id, pr.handle, pr.display_name, pr.avatar_url, pr.settings
    from public.friendships f
    join public.profiles pr on pr.id = f.user_id
    where f.friend_id = auth.uid() and f.status = 'pending';
$$;
