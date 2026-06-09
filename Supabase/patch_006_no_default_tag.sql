-- Heatspot patch 006 — quick heat should have NO tag by default (was defaulting to 'pickup').

create or replace function public.add_quick_heat(p_place_id uuid, p_activity text, p_lat float8, p_lon float8)
returns boolean language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
    if uid is null then raise exception 'must be authenticated'; end if;
    if exists (select 1 from public.heat_contributions h
               where h.user_id = uid and h.place_id = p_place_id and h.kind = 'quick_heat'
                 and h.created_at > now() - interval '30 minutes') then
        return false;  -- cooldown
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
