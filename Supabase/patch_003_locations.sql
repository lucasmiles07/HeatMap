-- Heatspot patch 003 — custom locations + Mercer Island Middle School. Run once.

-- Add Mercer Island Middle School as a default suggested place.
insert into public.places (id, name, type, location, radius_m, region) values
  ('11111111-1111-1111-1111-111111111107','Mercer Island Middle School','field',
     st_point(-122.2293, 47.5631)::geography, 160, 'Mercer Island')
on conflict (id) do update
  set name = excluded.name, location = excluded.location, region = excluded.region;

-- find_or_create_place: returns a nearby existing place (within 75m) or creates a custom
-- one, so a user can type ANY location and still get a real place_id to attach activity to.
create or replace function public.find_or_create_place(p_name text, p_lat float8, p_lon float8)
returns uuid language plpgsql security definer set search_path = public as $$
declare existing uuid; new_id uuid;
begin
    if auth.uid() is null then raise exception 'must be authenticated'; end if;
    select id into existing from public.places
        where st_dwithin(location, st_point(p_lon, p_lat)::geography, 75)
        order by st_distance(location, st_point(p_lon, p_lat)::geography)
        limit 1;
    if existing is not null then return existing; end if;
    insert into public.places (name, type, location, radius_m, region, is_seed)
        values (coalesce(nullif(trim(p_name), ''), 'Spot'), 'other',
                st_point(p_lon, p_lat)::geography, 150, null, false)
        returning id into new_id;
    return new_id;
end; $$;

grant execute on function public.find_or_create_place(text, float8, float8) to authenticated;
