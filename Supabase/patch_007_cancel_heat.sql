-- Heatspot patch 007 — Heat ↔ Cancel Heat. Safe to run multiple times.
-- add_quick_heat changes return type (boolean → uuid), so it MUST be dropped first.

drop function if exists public.add_quick_heat(uuid, text, double precision, double precision);
drop function if exists public.add_quick_heat(uuid, text, float8, float8);
drop function if exists public.cancel_quick_heat(uuid);

-- add_quick_heat returns the new live contribution's id (NULL when on cooldown).
create function public.add_quick_heat(p_place_id uuid, p_activity text, p_lat float8, p_lon float8)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); new_id uuid;
begin
    if uid is null then raise exception 'must be authenticated'; end if;
    if exists (select 1 from public.heat_contributions h
               where h.user_id = uid and h.place_id = p_place_id and h.kind = 'quick_heat'
                 and h.created_at > now() - interval '30 minutes') then
        return null;  -- cooldown (spam guard)
    end if;
    insert into public.heat_contributions(user_id, place_id, activity, kind, score_value, lat, lon)
        values (uid, p_place_id, nullif(trim(p_activity), ''), 'quick_heat', 1, p_lat, p_lon);
    insert into public.contributions(user_id, place_id, kind, activity_tags, start_at, expires_at, low_key, visibility)
        values (uid, p_place_id, 'live',
                case when nullif(trim(p_activity), '') is null then '{}'::text[] else array[trim(p_activity)] end,
                now(), now() + interval '60 minutes', false, 'public_anon')
        returning id into new_id;
    return new_id;
end; $$;
grant execute on function public.add_quick_heat(uuid, text, float8, float8) to authenticated;

-- cancel_quick_heat: delete the user's contribution AND wipe the quick_heat cooldown row(s)
-- for that place, so a manual cancel never blocks re-adding heat.
create function public.cancel_quick_heat(p_contribution_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); pid uuid;
begin
    if uid is null then raise exception 'must be authenticated'; end if;
    select place_id into pid from public.contributions
        where id = p_contribution_id and user_id = uid;
    delete from public.contributions where id = p_contribution_id and user_id = uid;
    if pid is not null then
        delete from public.heat_contributions
            where user_id = uid and place_id = pid and kind = 'quick_heat';
    end if;
end; $$;
grant execute on function public.cancel_quick_heat(uuid) to authenticated;
