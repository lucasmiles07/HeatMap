-- Heatspot Row Level Security (Section 8 — "critical").
-- Default-deny everywhere; public heat is reachable ONLY via the SECURITY DEFINER
-- RPCs in 0002 (which bypass RLS and return safe aggregates). Raw contributions are
-- never selectable for other users except a mutual close friend with close_friends
-- visibility.

alter table public.profiles      enable row level security;
alter table public.friendships   enable row level security;
alter table public.places        enable row level security;
alter table public.contributions enable row level security;
alter table public.interests     enable row level security;
alter table public.app_config    enable row level security;

-- ---------------- profiles ----------------
-- A user can read/update only their own profile row. Friends' display names are
-- delivered through get_close_friends_present / get_accepted_friends (definer).
create policy profiles_select_own on public.profiles
    for select using (id = auth.uid());
create policy profiles_insert_own on public.profiles
    for insert with check (id = auth.uid());
create policy profiles_update_own on public.profiles
    for update using (id = auth.uid()) with check (id = auth.uid());

-- ---------------- friendships ----------------
create policy friendships_select_involved on public.friendships
    for select using (user_id = auth.uid() or friend_id = auth.uid());
create policy friendships_insert_own on public.friendships
    for insert with check (user_id = auth.uid());
create policy friendships_update_involved on public.friendships
    for update using (user_id = auth.uid() or friend_id = auth.uid());
create policy friendships_delete_involved on public.friendships
    for delete using (user_id = auth.uid() or friend_id = auth.uid());

-- ---------------- places ----------------
-- Places are public locations; everyone may read them (read-only map for anon).
create policy places_select_all on public.places
    for select using (true);
-- No client writes; places are seeded/admin-managed via service role.

-- ---------------- contributions ----------------
-- The privacy keystone (Section 4/8). A client may read a raw contribution ONLY if:
--   • it's their own, OR
--   • the author is a mutual accepted close friend AND visibility = close_friends.
-- All public heat goes through definer RPCs, so anon/other users get nothing here.
create policy contributions_select_self_or_closefriend on public.contributions
    for select using (
        user_id = auth.uid()
        or (visibility = 'close_friends' and public.are_close_friends(auth.uid(), user_id))
    );
create policy contributions_insert_own on public.contributions
    for insert with check (user_id = auth.uid());
create policy contributions_update_own on public.contributions
    for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy contributions_delete_own on public.contributions
    for delete using (user_id = auth.uid());

-- ---------------- interests ----------------
create policy interests_select_own on public.interests
    for select using (user_id = auth.uid());
create policy interests_insert_own on public.interests
    for insert with check (user_id = auth.uid());
create policy interests_delete_own on public.interests
    for delete using (user_id = auth.uid());

-- ---------------- app_config ----------------
create policy app_config_select_all on public.app_config
    for select using (true);

-- ---------------------------------------------------------------------------
-- Execute grants: anon (read-only map) + authenticated may call the safe RPCs.
-- ---------------------------------------------------------------------------
grant execute on function public.get_place_heat(double precision, double precision, double precision, double precision) to anon, authenticated;
grant execute on function public.get_planned(double precision, double precision, double precision, double precision) to anon, authenticated;
grant execute on function public.current_k() to anon, authenticated;
grant select on public.places_with_latlon to anon, authenticated;

grant execute on function public.get_close_friends_present() to authenticated;
grant execute on function public.create_contribution(uuid, contribution_kind, text[], text, int, timestamptz, boolean, visibility_type, int) to authenticated;
grant execute on function public.stop_contribution(uuid) to authenticated;
grant execute on function public.extend_contribution(uuid, int) to authenticated;
grant execute on function public.toggle_interest(uuid) to authenticated;
grant execute on function public.send_friend_request(text) to authenticated;
grant execute on function public.accept_friend(uuid) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;
grant execute on function public.get_accepted_friends() to authenticated;
grant execute on function public.get_pending_requests() to authenticated;

-- ---------------------------------------------------------------------------
-- Auto-create a profile row on signup (Section 6 handle step can update it later).
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
    insert into public.profiles (id, handle, display_name)
    values (
        new.id,
        'user_' || substr(new.id::text, 1, 8),
        coalesce(new.raw_user_meta_data->>'full_name', 'Player')
    )
    on conflict (id) do nothing;
    return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
    after insert on auth.users
    for each row execute function public.handle_new_user();
