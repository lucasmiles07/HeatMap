-- Heatspot realtime fan-out (Section 9).
-- Realtime respects RLS, and `contributions` RLS hides other users' rows — so clients
-- can't subscribe to it for *cross-user* updates. Instead we expose a single public
-- "pulse" row (no private data) that a trigger bumps on ANY contribution/interest change.
-- Every client may subscribe to it and re-fetch the k-anonymized aggregates on each tick,
-- so the map/list update instantly when anyone joins, leaves, RSVPs, or creates.

create table if not exists public.activity_pulse (
    id        int primary key default 1,
    bumped_at timestamptz not null default now(),
    check (id = 1)
);
insert into public.activity_pulse (id) values (1) on conflict (id) do nothing;

alter table public.activity_pulse enable row level security;
drop policy if exists activity_pulse_select_all on public.activity_pulse;
create policy activity_pulse_select_all on public.activity_pulse for select using (true);
-- No write policy: only the trigger (security definer) updates it.

create or replace function public.bump_activity_pulse()
returns trigger language plpgsql security definer set search_path = public as $$
begin
    update public.activity_pulse set bumped_at = now() where id = 1;
    return null;
end;
$$;

drop trigger if exists contributions_pulse on public.contributions;
create trigger contributions_pulse
    after insert or update or delete on public.contributions
    for each statement execute function public.bump_activity_pulse();

drop trigger if exists interests_pulse on public.interests;
create trigger interests_pulse
    after insert or update or delete on public.interests
    for each statement execute function public.bump_activity_pulse();

do $$
begin
    begin
        alter publication supabase_realtime add table public.activity_pulse;
    exception when duplicate_object then null; end;
end $$;
