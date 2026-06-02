-- Heatspot patch 001 — fixes found during live verification. Safe to run once.

-- 1) Remove the stale 9-arg create_contribution so live check-ins resolve unambiguously.
drop function if exists public.create_contribution(
    uuid, contribution_kind, text[], text, int, timestamptz, boolean, visibility_type, int);

-- 2) toggle_interest: fully-qualify column refs (param name collided with interests.contribution_id).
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
grant execute on function public.toggle_interest(uuid) to authenticated;

-- 3) Clear verification test rows (no real users yet → safe to wipe).
delete from public.interests;
delete from public.contributions;
