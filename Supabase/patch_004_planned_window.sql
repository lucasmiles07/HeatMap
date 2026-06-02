-- Heatspot patch 004 — planned events should persist past their start time so they can
-- "move" from Planned(blue) to Now(red), instead of vanishing. Plus clean QA test rows.

-- get_planned now returns any non-expired planned event (incl. ones whose start time has
-- passed). The client colors them: scheduled_at in future = blue, started = red.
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
      and c.expires_at > now()          -- keep until it actually expires (start + 2h)
      and st_intersects(p.location,
            st_makeenvelope(min_lon, min_lat, max_lon, max_lat, 4326)::geography)
    order by c.scheduled_at asc nulls last;
$$;

-- Clean up QA/verification rows so the app starts from a real, empty state.
delete from public.interests;
delete from public.contributions;
delete from public.places where id not in (
    '11111111-1111-1111-1111-111111111101','11111111-1111-1111-1111-111111111102',
    '11111111-1111-1111-1111-111111111103','11111111-1111-1111-1111-111111111104',
    '11111111-1111-1111-1111-111111111105','11111111-1111-1111-1111-111111111106',
    '11111111-1111-1111-1111-111111111107');
