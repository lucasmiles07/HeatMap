-- Heatspot patch 002 — avatars Storage bucket + RLS. Run once in the SQL Editor.

-- Public bucket so avatars render via a plain URL (AsyncImage / friends list).
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do update set public = true;

-- Anyone may read avatars.
drop policy if exists "avatars public read" on storage.objects;
create policy "avatars public read" on storage.objects
    for select using (bucket_id = 'avatars');

-- A signed-in user may write only their own object (uploaded with owner = auth.uid()).
drop policy if exists "avatars owner insert" on storage.objects;
create policy "avatars owner insert" on storage.objects
    for insert with check (bucket_id = 'avatars' and owner = auth.uid());

drop policy if exists "avatars owner update" on storage.objects;
create policy "avatars owner update" on storage.objects
    for update using (bucket_id = 'avatars' and owner = auth.uid());

drop policy if exists "avatars owner delete" on storage.objects;
create policy "avatars owner delete" on storage.objects
    for delete using (bucket_id = 'avatars' and owner = auth.uid());
