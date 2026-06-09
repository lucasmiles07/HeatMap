-- Heatspot patch 008 — PILOT K-anonymity = 1 (Mercer Island launch). Safe to rerun.
--
-- WHAT: lowers the k-anonymity threshold from 3 to 1 so a single person's live
-- heat is shown on the public map. The whole gate lives in one config row:
--   app_config.k_anonymity  ->  current_k()  ->  get_place_heat() WHERE live_count >= k
-- Changing this row flips both the server-side exclusion and the meets_k_anonymity
-- flag the iOS client filters on. No app/client code change is required.
--
-- WHY: with a ~25-person pilot, K=3 leaves the map empty (you almost never get 3
-- distinct live contributors at the same place), so the product looks dead.
--
-- PRIVACY TRADEOFF: K=3 hides a place until at least 3 distinct people are live
-- there, so no individual can be singled out as "the one person at location X".
-- K=1 removes that anonymity set: a lone contributor's place + activity becomes
-- publicly visible. Acceptable for a small, consenting pilot group; raise back to
-- 2–3 as the user base grows (just rerun with a higher value).
--
-- ROLLBACK: update public.app_config set k_anonymity = 3 where id = 1;

update public.app_config set k_anonymity = 1 where id = 1;
