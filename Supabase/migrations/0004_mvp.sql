-- Heatspot MVP: profile fields, richer events, realtime, anonymous-auth friendliness.
-- Run after 0001–0003.

-- ---------------------------------------------------------------------------
-- 1) Profile fields used by setup (bio, interests, join/host intent).
-- ---------------------------------------------------------------------------
alter table public.profiles
    add column if not exists bio        text,
    add column if not exists interests  text[] not null default '{}',
    add column if not exists intent     text   not null default 'both';

-- ---------------------------------------------------------------------------
-- 2) Richer event fields (notes + organizer headcount estimate).
-- ---------------------------------------------------------------------------
alter table public.contributions
    add column if not exists notes               text,
    add column if not exists expected_attendance int;

-- ---------------------------------------------------------------------------
-- 3) create_contribution now accepts notes + expected_attendance.
-- ---------------------------------------------------------------------------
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

grant execute on function public.create_contribution(
    uuid, contribution_kind, text[], text, text, int, timestamptz, int, boolean, visibility_type, int
) to authenticated;

-- ---------------------------------------------------------------------------
-- 4) Realtime: stream changes on contributions + interests so the map/list update
--    instantly when people join, leave, RSVP, or create. (Section 9.)
-- ---------------------------------------------------------------------------
do $$
begin
    begin
        alter publication supabase_realtime add table public.contributions;
    exception when duplicate_object then null; end;
    begin
        alter publication supabase_realtime add table public.interests;
    exception when duplicate_object then null; end;
end $$;

-- ---------------------------------------------------------------------------
-- 5) handle_new_user: copy a display name from metadata when present (Apple/anon).
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
    insert into public.profiles (id, handle, display_name)
    values (
        new.id,
        'user_' || substr(new.id::text, 1, 8),
        coalesce(new.raw_user_meta_data->>'full_name',
                 new.raw_user_meta_data->>'name', 'Player')
    )
    on conflict (id) do nothing;
    return new;
end;
$$;
