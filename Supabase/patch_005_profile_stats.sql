-- Heatspot patch 005 — profile fields, heat_contributions + score, stats. Run once.
-- (name = profiles.display_name, username = profiles.handle; interests already exist.)

-- 1) Profile fields ---------------------------------------------------------
alter table public.profiles
    add column if not exists school                 text,
    add column if not exists grade                  text,
    add column if not exists sports                 text[]  not null default '{}',
    add column if not exists location_visible       boolean not null default true,
    add column if not exists profile_public         boolean not null default true,
    add column if not exists show_heat_stats        boolean not null default true,
    add column if not exists notifications_enabled  boolean not null default true,
    add column if not exists updated_at             timestamptz not null default now();

-- 2) heat_contributions -----------------------------------------------------
create table if not exists public.heat_contributions (
    id          uuid primary key default gen_random_uuid(),
    user_id     uuid not null references auth.users(id) on delete cascade,
    place_id    uuid references public.places(id) on delete set null,
    activity    text,
    kind        text not null check (kind in ('quick_heat','created_now','created_planned','joined_planned')),
    score_value int  not null default 1,
    lat         double precision,
    lon         double precision,
    created_at  timestamptz not null default now()
);
create index if not exists heat_contributions_user_idx  on public.heat_contributions(user_id);
create index if not exists heat_contributions_place_idx on public.heat_contributions(place_id);

alter table public.heat_contributions enable row level security;
drop policy if exists hc_select_own on public.heat_contributions;
create policy hc_select_own on public.heat_contributions for select using (user_id = auth.uid());
drop policy if exists hc_insert_own on public.heat_contributions;
create policy hc_insert_own on public.heat_contributions for insert with check (user_id = auth.uid());

-- 3) Quick heat (with 30-min per-place cooldown) ----------------------------
-- Inserts a score row AND a short live contribution so the map heat reflects it.
create or replace function public.add_quick_heat(p_place_id uuid, p_activity text, p_lat float8, p_lon float8)
returns boolean language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
    if uid is null then raise exception 'must be authenticated'; end if;
    if exists (select 1 from public.heat_contributions h
               where h.user_id = uid and h.place_id = p_place_id and h.kind = 'quick_heat'
                 and h.created_at > now() - interval '30 minutes') then
        return false;  -- cooldown: "You already added heat here recently."
    end if;
    insert into public.heat_contributions(user_id, place_id, activity, kind, score_value, lat, lon)
        values (uid, p_place_id, nullif(trim(p_activity), ''), 'quick_heat', 1, p_lat, p_lon);
    insert into public.contributions(user_id, place_id, kind, activity_tags, start_at, expires_at, low_key, visibility)
        values (uid, p_place_id, 'live',
                case when nullif(trim(p_activity), '') is null then '{}'::text[]
                     else array[trim(p_activity)] end,   -- no default tag
                now(), now() + interval '60 minutes', false, 'public_anon');
    return true;
end; $$;
grant execute on function public.add_quick_heat(uuid, text, float8, float8) to authenticated;

-- 4) create_contribution also records a heat_contributions score row --------
create or replace function public.create_contribution(
    place_id uuid, kind contribution_kind, activity_tags text[], label text default null,
    notes text default null, duration_minutes int default 60, scheduled_at timestamptz default null,
    expected_attendance int default null, low_key boolean default false,
    visibility visibility_type default 'public_anon', threshold int default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid; expires timestamptz;
begin
    if auth.uid() is null then raise exception 'must be authenticated'; end if;
    if kind = 'planned' then expires := coalesce(scheduled_at, now()) + interval '2 hours';
    else expires := now() + make_interval(mins => coalesce(duration_minutes, 60)); end if;

    insert into public.contributions
        (user_id, place_id, kind, activity_tags, label, notes, start_at, expires_at,
         scheduled_at, expected_attendance, low_key, visibility, threshold)
    values
        (auth.uid(), place_id, kind, activity_tags, label, notes, now(), expires,
         scheduled_at, expected_attendance, low_key, visibility, threshold)
    returning id into new_id;

    insert into public.heat_contributions(user_id, place_id, activity, kind, score_value)
    values (auth.uid(), place_id, activity_tags[1],
            case when kind = 'planned' then 'created_planned' else 'created_now' end,
            case when kind = 'planned' then 2 else 3 end);
    return new_id;
end; $$;
grant execute on function public.create_contribution(
    uuid, contribution_kind, text[], text, text, int, timestamptz, int, boolean, visibility_type, int) to authenticated;

-- 5) toggle_interest records a joined_planned score row (deduped, anti-farm) -
create or replace function public.toggle_interest(contribution_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare now_interested boolean; cnt int; thr int; pid uuid;
begin
    if exists (select 1 from public.interests i
               where i.contribution_id = toggle_interest.contribution_id and i.user_id = auth.uid()) then
        delete from public.interests i
         where i.contribution_id = toggle_interest.contribution_id and i.user_id = auth.uid();
        now_interested := false;
    else
        insert into public.interests (contribution_id, user_id)
        values (toggle_interest.contribution_id, auth.uid()) on conflict do nothing;
        now_interested := true;
        select c.place_id into pid from public.contributions c where c.id = toggle_interest.contribution_id;
        if not exists (select 1 from public.heat_contributions h
                       where h.user_id = auth.uid() and h.place_id = pid and h.kind = 'joined_planned'
                         and h.created_at > now() - interval '30 minutes') then
            insert into public.heat_contributions(user_id, place_id, kind, score_value)
            values (auth.uid(), pid, 'joined_planned', 1);
        end if;
    end if;
    select count(*) into cnt from public.interests i where i.contribution_id = toggle_interest.contribution_id;
    select c.threshold into thr from public.contributions c where c.id = toggle_interest.contribution_id;
    if thr is not null and cnt >= thr then perform public.promote_contribution(toggle_interest.contribution_id); end if;
    return now_interested;
end; $$;
grant execute on function public.toggle_interest(uuid) to authenticated;

-- 6) Per-user stats ---------------------------------------------------------
create or replace function public.get_my_stats()
returns table (heat_score int, heat_contributed int, spots_visited int, events_created int, planned_joins int)
language sql stable security definer set search_path = public as $$
    select
        coalesce(sum(score_value),0)::int,
        count(*) filter (where kind in ('quick_heat','created_now'))::int,
        count(distinct place_id)::int,
        count(*) filter (where kind in ('created_now','created_planned'))::int,
        count(*) filter (where kind = 'joined_planned')::int
    from public.heat_contributions where user_id = auth.uid();
$$;
grant execute on function public.get_my_stats() to anon, authenticated;
