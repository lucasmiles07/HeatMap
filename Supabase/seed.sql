-- Heatspot seed — REAL PLACES ONLY. No fake people, hotspots, or events.
-- Heat, events, and "people here" counts come entirely from real users at runtime.
-- Run after the migrations. Safe to re-run (upserts by id).

insert into public.places (id, name, type, location, radius_m, region)
values
  ('11111111-1111-1111-1111-111111111101','Mercer Island High','field',
     st_point(-122.2270, 47.5586)::geography, 180, 'Mercer Island'),
  ('11111111-1111-1111-1111-111111111102','Luther Burbank Park','park',
     st_point(-122.2230, 47.5905)::geography, 220, 'Mercer Island'),
  ('11111111-1111-1111-1111-111111111103','Island Crest Park','park',
     st_point(-122.2280, 47.5470)::geography, 200, 'Mercer Island'),
  ('11111111-1111-1111-1111-111111111104','Marymoor Park','park',
     st_point(-122.1180, 47.6580)::geography, 300, 'Redmond'),
  ('11111111-1111-1111-1111-111111111105','Starfire Sports','field',
     st_point(-122.2530, 47.4490)::geography, 250, 'Tukwila'),
  ('11111111-1111-1111-1111-111111111106','Bellevue High','field',
     st_point(-122.1960, 47.6020)::geography, 180, 'Bellevue')
on conflict (id) do update
  set name = excluded.name, type = excluded.type, location = excluded.location,
      radius_m = excluded.radius_m, region = excluded.region;
