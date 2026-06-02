-- ============================================================
-- Heatspot — full backend setup (IDEMPOTENT). Paste into Supabase SQL Editor → Run.
-- Safe to run repeatedly, including over a partially-applied schema. After running,
-- enable Anonymous sign-ins in Authentication settings (see README).
-- ============================================================

-- ---------- extensions ----------
create extension if not exists postgis;
create extension if not exists "uuid-ossp";

-- ---------- enum types (guarded so re-runs don't error) ----------
do $$ begin create type friendship_status as enum ('pending','accepted','blocked');
exception when duplicate_object then null; end $$;
do $$ begin create type place_type as enum ('field','park','gym','court','beach','other');
exception when duplicate_object then null; end $$;
do $$ begin create type contribution_kind as enum ('live','planned');
exception when duplicate_object then null; end $$;
do $$ begin create type visibility_type as enum ('public_anon','close_friends','hidden');
exception when duplicate_object then null; end $$;

-- ---------- tables ----------
create table if not exists public.profiles (
    id            uuid primary key references auth.users(id) on delete cascade,
    handle        text unique not null,
    display_name  text not null,
    avatar_url    text,
    settings      jsonb not null default jsonb_build_object(
                      'default_duration_minutes', 60,
                      'default_visibility', 'public_anon',
                      'low_key_by_default', false),
    created_at    timestamptz not null default now()
);
-- profile fields added by MVP (safe whether the table is new or pre-existing)
alter table public.profiles
    add column if not exists bio        text,
    add column if not exists interests  text[] not null default '{}',
    add column if not exists intent     text   not null default 'both';

create table if not exists public.friendships (
    id          uuid primary key default uuid_generate_v4(),
    user_id     uuid not null references public.profiles(id) on delete cascade,
    friend_id   uuid not null references public.profiles(id) on delete cascade,
    status      friendship_status not null default 'pending',
    created_at  timestamptz not null default now(),
    unique (user_id, friend_id),
    check (user_id <> friend_id)
);

create table if not exists public.places (
    id          uuid primary key default uuid_generate_v4(),
    name        text not null,
    type        place_type not null default 'other',
    location    geography(Point, 4326) not null,
    radius_m    double precision not null default 200,
    region      text,
    is_seed     boolean not null default false,
    created_at  timestamptz not null default now()
);
create index if not exists places_location_gix on public.places using gist (location);

create table if not exists public.contributions (
    id                  uuid primary key default uuid_generate_v4(),
    user_id             uuid not null references public.profiles(id) on delete cascade,
    place_id            uuid not null references public.places(id) on delete cascade,
    quantized_location  geography(Point, 4326),
    kind                contribution_kind not null default 'live',
    activity_tags       text[] not null default '{}',
    pulse               text,
    label               text,
    start_at            timestamptz not null default now(),
    expires_at          timestamptz not null,
    scheduled_at        timestamptz,
    low_key             boolean not null default false,
    visibility          visibility_type not null default 'public_anon',
    threshold           int,
    promoted            boolean not null default false,
    is_seed             boolean not null default false,
    created_at          timestamptz not null default now()
);
alter table public.contributions
    add column if not exists notes               text,
    add column if not exists expected_attendance int;
create index if not exists contributions_place_idx  on public.contributions (place_id);
create index if not exists contributions_active_idx on public.contributions (expires_at);
create index if not exists contributions_kind_idx   on public.contributions (kind);
create index if not exists contributions_user_idx   on public.contributions (user_id);

create table if not exists public.interests (
    id               uuid primary key default uuid_generate_v4(),
    contribution_id  uuid not null references public.contributions(id) on delete cascade,
    user_id          uuid not null references public.profiles(id) on delete cascade,
    created_at       timestamptz not null default now(),
    unique (contribution_id, user_id)
);
create index if not exists interests_contribution_idx on public.interests (contribution_id);

create table if not exists public.app_config (
    id          int primary key default 1,
    k_anonymity int not null default 3,
    check (id = 1)
);
insert into public.app_config (id, k_anonymity) values (1, 3) on conflict (id) do nothing;

create table if not exists public.activity_pulse (
    id        int primary key default 1,
    bumped_at timestamptz not null default now(),
    check (id = 1)
);
insert into public.activity_pulse (id) values (1) on conflict (id) do nothing;

-- ---------- helpers / views ----------
create or replace function public.current_k()
returns int language sql stable as $$
    select k_anonymity from public.app_config where id = 1;
$$;

create or replace function public.are_close_friends(a uuid, b uuid)
returns boolean language sql stable as $$
    select exists (
        select 1 from public.friendships f1
        join public.friendships f2 on f1.user_id = f2.friend_id and f1.friend_id = f2.user_id
        where f1.user_id = a and f1.friend_id = b
          and f1.status = 'accepted' and f2.status = 'accepted');
$$;

drop view if exists public.places_with_latlon;
create view public.places_with_latlon as
    select id, name, type,
           st_y(location::geometry) as latitude,
           st_x(location::geometry) as longitude,
           radius_m, region
    from public.places;

-- ---------- RPCs ----------
create or replace function public.get_place_heat(
    min_lat double precision, min_lon double precision,
    max_lat double precision, max_lon double precision)
returns table (
    place_id uuid, place_name text, latitude double precision, longitude double precision,
    live_count int, planned_count int, intensity double precision,
    dominant_tags text[], meets_k_anonymity boolean)
language sql stable security definer set search_path = public as $$
    with k as (select current_k() as k),
    bbox as (select st_makeenvelope(min_lon, min_lat, max_lon, max_lat, 4326)::geography as env),
    active as (
        select c.place_id, c.user_id, c.activity_tags, c.start_at, c.expires_at, c.low_key
        from public.contributions c
        where c.kind = 'live' and c.expires_at > now()),
    per_place as (
        select p.id as place_id, p.name as place_name,
            st_y(p.location::geometry) as latitude,
            st_x(p.location::geometry) as longitude,
            count(distinct a.user_id) filter (where not a.low_key) as live_count,
            bool_or(a.low_key) as has_low_key,
            coalesce(avg(greatest(0.0, least(1.0,
                extract(epoch from (a.expires_at - now())) /
                nullif(extract(epoch from (a.expires_at - a.start_at)), 0)
            ))) filter (where not a.low_key), 0) as avg_remaining,
            (select count(distinct c2.id) from public.contributions c2
             where c2.place_id = p.id and c2.kind = 'planned'
               and coalesce(c2.scheduled_at, c2.expires_at) > now()) as planned_count
        from public.places p
        join bbox on st_intersects(p.location, bbox.env)
        left join active a on a.place_id = p.id
        group by p.id, p.name, p.location)
    select pp.place_id, pp.place_name, pp.latitude, pp.longitude,
        pp.live_count, pp.planned_count::int,
        case when pp.has_low_key
             then least(0.5, (pp.live_count / 8.0) * greatest(0.3, pp.avg_remaining))
             else least(1.0, (pp.live_count / 8.0) * greatest(0.3, pp.avg_remaining)) end as intensity,
        coalesce((select array_agg(tag order by cnt desc) from (
            select tag, count(*) as cnt
            from active a2, unnest(a2.activity_tags) as tag
            where a2.place_id = pp.place_id and not a2.low_key
            group by tag order by cnt desc limit 4) t), '{}') as dominant_tags,
        (pp.live_count >= (select k from k)) as meets_k_anonymity
    from per_place pp
    where pp.live_count >= (select k from k);
$$;

create or replace function public.get_planned(
    min_lat double precision, min_lon double precision,
    max_lat double precision, max_lon double precision)
returns table (
    id uuid, place_id uuid, place_name text,
    latitude double precision, longitude double precision,
    activity_tags text[], label text, scheduled_at timestamptz,
    interested_count int, threshold int, viewer_interested boolean)
language sql stable security definer set search_path = public as $$
    select c.id, p.id as place_id, p.name as place_name,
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

-- Drop any earlier (9-arg) create_contribution so only the MVP version exists.
drop function if exists public.create_contribution(
    uuid, contribution_kind, text[], text, int, timestamptz, boolean, visibility_type, int);

create or replace function public.create_contribution(
    place_id uuid,
    kind contribution_kind,
    activity_tags text[],
    label text default null,
    notes text default null,
    duration_minutes int default 60,
    scheduled_at timestamptz default null,
    expected_attendance int default null,
    low_key boolean default false,
    visibility visibility_type default 'public_anon',
    threshold int default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare new_id uuid; expires timestamptz;
begin
    if auth.uid() is null then raise exception 'must be authenticated'; end if;
    if kind = 'planned' then
        expires := coalesce(scheduled_at, now()) + interval '2 hours';
    else
        expires := now() + make_interval(mins => coalesce(duration_minutes, 60));
    end if;
    insert into public.contributions
        (user_id, place_id, kind, activity_tags, label, notes, start_at, expires_at,
         scheduled_at, expected_attendance, low_key, visibility, threshold)
    values
        (auth.uid(), place_id, kind, activity_tags, label, notes, now(), expires,
         scheduled_at, expected_attendance, low_key, visibility, threshold)
    returning id into new_id;
    return new_id;
end;
$$;

create or replace function public.stop_contribution(contribution_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
    update public.contributions set expires_at = now()
     where id = contribution_id and user_id = auth.uid();
end; $$;

create or replace function public.extend_contribution(contribution_id uuid, minutes int)
returns void language plpgsql security definer set search_path = public as $$
begin
    update public.contributions set expires_at = expires_at + make_interval(mins => minutes)
     where id = contribution_id and user_id = auth.uid();
end; $$;

create or replace function public.promote_contribution(contribution_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
    update public.contributions
       set kind = 'live', promoted = true, start_at = now(),
           expires_at = greatest(now() + interval '90 minutes', expires_at)
     where id = contribution_id and kind = 'planned';
end; $$;

create or replace function public.toggle_interest(contribution_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare now_interested boolean; cnt int; thr int;
begin
    if exists (select 1 from public.interests i
               where i.contribution_id = toggle_interest.contribution_id
                 and i.user_id = auth.uid()) then
        delete from public.interests i
         where i.contribution_id = toggle_interest.contribution_id
           and i.user_id = auth.uid();
        now_interested := false;
    else
        insert into public.interests (contribution_id, user_id)
        values (toggle_interest.contribution_id, auth.uid()) on conflict do nothing;
        now_interested := true;
    end if;
    select count(*) into cnt from public.interests i
        where i.contribution_id = toggle_interest.contribution_id;
    select c.threshold into thr from public.contributions c
        where c.id = toggle_interest.contribution_id;
    if thr is not null and cnt >= thr then
        perform public.promote_contribution(toggle_interest.contribution_id);
    end if;
    return now_interested;
end; $$;

create or replace function public.send_friend_request(target_handle text)
returns void language plpgsql security definer set search_path = public as $$
declare target uuid;
begin
    select id into target from public.profiles where handle = target_handle;
    if target is null then raise exception 'no such handle'; end if;
    insert into public.friendships (user_id, friend_id, status)
    values (auth.uid(), target, 'pending') on conflict (user_id, friend_id) do nothing;
end; $$;

create or replace function public.accept_friend(requester_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
    update public.friendships set status = 'accepted'
        where user_id = requester_id and friend_id = auth.uid();
    insert into public.friendships (user_id, friend_id, status)
        values (auth.uid(), requester_id, 'accepted')
        on conflict (user_id, friend_id) do update set status = 'accepted';
end; $$;

create or replace function public.remove_friend(other_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
    delete from public.friendships
     where (user_id = auth.uid() and friend_id = other_id)
        or (user_id = other_id and friend_id = auth.uid());
end; $$;

create or replace function public.get_accepted_friends()
returns table (id uuid, handle text, display_name text, avatar_url text, settings jsonb)
language sql stable security definer set search_path = public as $$
    select pr.id, pr.handle, pr.display_name, pr.avatar_url, pr.settings
    from public.profiles pr where public.are_close_friends(auth.uid(), pr.id);
$$;

create or replace function public.get_pending_requests()
returns table (id uuid, handle text, display_name text, avatar_url text, settings jsonb)
language sql stable security definer set search_path = public as $$
    select pr.id, pr.handle, pr.display_name, pr.avatar_url, pr.settings
    from public.friendships f
    join public.profiles pr on pr.id = f.user_id
    where f.friend_id = auth.uid() and f.status = 'pending';
$$;

create or replace function public.bump_activity_pulse()
returns trigger language plpgsql security definer set search_path = public as $$
begin
    update public.activity_pulse set bumped_at = now() where id = 1;
    return null;
end; $$;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
    insert into public.profiles (id, handle, display_name)
    values (new.id, 'user_' || substr(new.id::text, 1, 8),
            coalesce(new.raw_user_meta_data->>'full_name',
                     new.raw_user_meta_data->>'name', 'Player'))
    on conflict (id) do nothing;
    return new;
end; $$;

-- ---------- RLS ----------
alter table public.profiles      enable row level security;
alter table public.friendships   enable row level security;
alter table public.places        enable row level security;
alter table public.contributions enable row level security;
alter table public.interests     enable row level security;
alter table public.app_config    enable row level security;
alter table public.activity_pulse enable row level security;

drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own on public.profiles for select using (id = auth.uid());
drop policy if exists profiles_insert_own on public.profiles;
create policy profiles_insert_own on public.profiles for insert with check (id = auth.uid());
drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists friendships_select_involved on public.friendships;
create policy friendships_select_involved on public.friendships for select using (user_id = auth.uid() or friend_id = auth.uid());
drop policy if exists friendships_insert_own on public.friendships;
create policy friendships_insert_own on public.friendships for insert with check (user_id = auth.uid());
drop policy if exists friendships_update_involved on public.friendships;
create policy friendships_update_involved on public.friendships for update using (user_id = auth.uid() or friend_id = auth.uid());
drop policy if exists friendships_delete_involved on public.friendships;
create policy friendships_delete_involved on public.friendships for delete using (user_id = auth.uid() or friend_id = auth.uid());

drop policy if exists places_select_all on public.places;
create policy places_select_all on public.places for select using (true);

drop policy if exists contributions_select_self_or_closefriend on public.contributions;
create policy contributions_select_self_or_closefriend on public.contributions
    for select using (
        user_id = auth.uid()
        or (visibility = 'close_friends' and public.are_close_friends(auth.uid(), user_id)));
drop policy if exists contributions_insert_own on public.contributions;
create policy contributions_insert_own on public.contributions for insert with check (user_id = auth.uid());
drop policy if exists contributions_update_own on public.contributions;
create policy contributions_update_own on public.contributions for update using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists contributions_delete_own on public.contributions;
create policy contributions_delete_own on public.contributions for delete using (user_id = auth.uid());

drop policy if exists interests_select_own on public.interests;
create policy interests_select_own on public.interests for select using (user_id = auth.uid());
drop policy if exists interests_insert_own on public.interests;
create policy interests_insert_own on public.interests for insert with check (user_id = auth.uid());
drop policy if exists interests_delete_own on public.interests;
create policy interests_delete_own on public.interests for delete using (user_id = auth.uid());

drop policy if exists app_config_select_all on public.app_config;
create policy app_config_select_all on public.app_config for select using (true);

drop policy if exists activity_pulse_select_all on public.activity_pulse;
create policy activity_pulse_select_all on public.activity_pulse for select using (true);

-- ---------- grants ----------
grant execute on function public.get_place_heat(double precision, double precision, double precision, double precision) to anon, authenticated;
grant execute on function public.get_planned(double precision, double precision, double precision, double precision) to anon, authenticated;
grant execute on function public.current_k() to anon, authenticated;
grant select on public.places_with_latlon to anon, authenticated;
grant execute on function public.get_close_friends_present() to authenticated;
grant execute on function public.create_contribution(uuid, contribution_kind, text[], text, text, int, timestamptz, int, boolean, visibility_type, int) to authenticated;
grant execute on function public.stop_contribution(uuid) to authenticated;
grant execute on function public.extend_contribution(uuid, int) to authenticated;
grant execute on function public.toggle_interest(uuid) to authenticated;
grant execute on function public.send_friend_request(text) to authenticated;
grant execute on function public.accept_friend(uuid) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;
grant execute on function public.get_accepted_friends() to authenticated;
grant execute on function public.get_pending_requests() to authenticated;

-- ---------- triggers ----------
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
    after insert on auth.users for each row execute function public.handle_new_user();

drop trigger if exists contributions_pulse on public.contributions;
create trigger contributions_pulse
    after insert or update or delete on public.contributions
    for each statement execute function public.bump_activity_pulse();

drop trigger if exists interests_pulse on public.interests;
create trigger interests_pulse
    after insert or update or delete on public.interests
    for each statement execute function public.bump_activity_pulse();

-- ---------- realtime publication (guarded) ----------
do $$ begin
    begin alter publication supabase_realtime add table public.contributions; exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.interests; exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.activity_pulse; exception when duplicate_object then null; end;
end $$;

-- ---------- seed: REAL PLACES ONLY (no fake people/heat/events) ----------
insert into public.places (id, name, type, location, radius_m, region) values
  ('11111111-1111-1111-1111-111111111101','Mercer Island High','field', st_point(-122.2270, 47.5586)::geography, 180, 'Mercer Island'),
  ('11111111-1111-1111-1111-111111111102','Luther Burbank Park','park',  st_point(-122.2230, 47.5905)::geography, 220, 'Mercer Island'),
  ('11111111-1111-1111-1111-111111111103','Island Crest Park','park',    st_point(-122.2280, 47.5470)::geography, 200, 'Mercer Island'),
  ('11111111-1111-1111-1111-111111111104','Marymoor Park','park',        st_point(-122.1180, 47.6580)::geography, 300, 'Redmond'),
  ('11111111-1111-1111-1111-111111111105','Starfire Sports','field',     st_point(-122.2530, 47.4490)::geography, 250, 'Tukwila'),
  ('11111111-1111-1111-1111-111111111106','Bellevue High','field',       st_point(-122.1960, 47.6020)::geography, 180, 'Bellevue')
on conflict (id) do update
  set name = excluded.name, type = excluded.type, location = excluded.location,
      radius_m = excluded.radius_m, region = excluded.region;
