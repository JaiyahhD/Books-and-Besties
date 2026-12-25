-- Apply only after the read-only preflight confirms no other definer functions/views
-- expose live scores. Old leaderboard routines will no longer work from legacy pages.
-- New High Council score tab uses the authorized replacement RPC.
begin;
create function public.society_is_new_crown(p_season uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.crown_seasons s where s.id=p_season and s.starts_on>='2027-01-01')
$$;
revoke all on function public.society_is_new_crown(uuid) from public,anon,authenticated;
grant execute on function public.society_is_new_crown(uuid) to authenticated;
create policy society_crown_submissions_private_2027 on public.crown_submissions as restrictive for select to authenticated using (
 not public.society_is_new_crown(season_id)
 or public.society_manage('crown') or (public.society_approved(auth.uid()) and user_id=auth.uid()) or team_id=public.society_my_team(season_id)
);
create policy society_crown_submissions_anon_private on public.crown_submissions as restrictive for select to anon using(false);
-- Revoke browser-client execution of historical cross-team standings functions, preserving them and their data.
do $$declare f record;begin
 for f in select p.oid::regprocedure as signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in('get_crown_team_leaderboard','get_crown_member_leaderboard') loop
 execute format('revoke execute on function %s from public,anon,authenticated',f.signature);
 end loop;
end$$;
commit;
