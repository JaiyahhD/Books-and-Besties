-- January 2027: each approved HQ team assignment immediately grants preseason access.
-- Rerunnable even if the earlier manual-reveal version was installed. No data is removed.
-- Apply after the existing Council/Crown migrations. Competition status and trial dates are unchanged.
begin;
-- Retire the previous global release switch. Leave any old timestamp column intact.
drop trigger if exists society_crown_reveal_guard on public.crown_seasons;
drop function if exists public.society_crown_reveal_guard();
drop function if exists public.society_crown_preseason_set(uuid,boolean);

-- Compatibility with a previously deployed frontend; there is no global reveal delay.
create or replace function public.society_crown_teams_visible(p_season uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.crown_seasons s where s.id=p_season)
$$;

-- An approved assignment, not the date or completion of the other teams, unlocks the team.
create or replace function public.society_my_team(p_season uuid) returns uuid language sql stable security definer set search_path='' as $$
 select e.team_id from public.crown_enrollments e join public.crown_teams t on t.id=e.team_id and t.season_id=e.season_id
 where e.season_id=p_season and e.user_id=auth.uid()
 and e.status='approved' and e.team_id is not null and public.society_approved(auth.uid()) limit 1
$$;

create or replace function public.society_is_january_crown(p_season uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.crown_seasons s where s.id=p_season and s.starts_on=date '2027-01-01')
$$;
revoke all on function public.society_is_january_crown(uuid) from public,anon,authenticated;
grant execute on function public.society_is_january_crown(uuid) to authenticated;

-- Preserve other seasons' policies, while limiting raw January assignments to the
-- member's own record, assigned team, or authorized Crown HQ.
drop policy if exists crown_preseason_assignment_gate on public.crown_enrollments;
create policy crown_preseason_assignment_gate on public.crown_enrollments as restrictive for select to authenticated
 using(not public.society_is_january_crown(season_id)
 or public.society_manage('crown') or user_id=auth.uid() or team_id=public.society_my_team(season_id));

create or replace function public.society_crown_own_enrollment(p_season uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',e.id,'status',e.status,'team_id',e.team_id)
 from public.crown_enrollments e where e.season_id=p_season and e.user_id=auth.uid() and public.society_approved(auth.uid()) limit 1
$$;

-- Chat is independently open during January preseason; scores and trials are not.
create or replace function public.society_crown_chat_open(p_season uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.crown_seasons s where s.id=p_season and
 ((s.status='active' and (now() at time zone 'America/Chicago')::date between s.starts_on and s.ends_on)
 or (s.starts_on=date '2027-01-01' and s.status='upcoming'
     and now()<timestamptz '2027-01-01 00:00:00 America/Chicago')))
$$;
create or replace function public.society_crown_chat_access(p_season uuid,p_team uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select public.society_approved(auth.uid()) and exists(select 1 from public.crown_teams t where t.id=p_team and t.season_id=p_season)
 and (public.society_manage('crown') or coalesce(public.society_my_team(p_season)=p_team,false))
$$;
drop policy if exists crown_messages_read on public.society_team_messages;
create policy crown_messages_read on public.society_team_messages for select to authenticated using(public.society_crown_chat_access(season_id,team_id));
drop policy if exists crown_messages_write on public.society_team_messages;
create policy crown_messages_write on public.society_team_messages for insert to authenticated with check(user_id=auth.uid() and public.society_crown_chat_access(season_id,team_id) and public.society_crown_chat_open(season_id));
drop policy if exists crown_reactions_read on public.society_team_reactions;
create policy crown_reactions_read on public.society_team_reactions for select to authenticated using(exists(select 1 from public.society_team_messages m where m.id=message_id and public.society_crown_chat_access(m.season_id,m.team_id)));
drop policy if exists crown_reactions_write on public.society_team_reactions;
create policy crown_reactions_write on public.society_team_reactions for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from public.society_team_messages m where m.id=message_id and public.society_crown_chat_access(m.season_id,m.team_id) and public.society_crown_chat_open(m.season_id)));
drop policy if exists crown_reactions_delete on public.society_team_reactions;
create policy crown_reactions_delete on public.society_team_reactions for delete to authenticated using(user_id=auth.uid() and exists(select 1 from public.society_team_messages m where m.id=message_id and public.society_crown_chat_access(m.season_id,m.team_id) and public.society_crown_chat_open(m.season_id)));

-- Existing submission RPC already requires active season and Chicago reading dates.
-- Also protect direct and legacy inserts at the database table boundary.
create or replace function public.society_january_crown_insert_guard()
returns trigger language plpgsql set search_path='' security definer as $$
begin
 if exists(select 1 from public.crown_seasons s where s.id=new.season_id and s.starts_on=date '2027-01-01'
 and (s.status<>'active' or (now() at time zone 'America/Chicago')::date not between s.starts_on and s.ends_on)) then
  raise exception 'January page logging opens January 1 at midnight Central and closes at the season deadline';
 end if;
 return new;
end$$;
drop trigger if exists society_january_crown_insert_guard on public.crown_submissions;
create trigger society_january_crown_insert_guard before insert on public.crown_submissions for each row execute function public.society_january_crown_insert_guard();

-- Preserve own-team/leader/HQ scope of the older member leaderboard RPC.
CREATE OR REPLACE FUNCTION public.get_crown_member_leaderboard(p_season_id uuid)
 RETURNS TABLE(user_id uuid, display_name text, team_id uuid, team_name text, total_pages bigint, books_logged bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN

  IF auth.uid() IS NULL
     OR NOT public.is_approved_bestie()
  THEN
    RAISE EXCEPTION
      'Approved campus membership required.';
  END IF;

  RETURN QUERY
  SELECT
    e.user_id,
    COALESCE(p.display_name, 'Bestie'),
    t.id,
    t.name,
    COALESCE(SUM(sub.pages_read), 0)::bigint,
    COUNT(sub.id)::bigint
  FROM public.crown_enrollments e
  JOIN public.crown_teams t
    ON t.id = e.team_id
   AND t.season_id = e.season_id
  LEFT JOIN public.profiles p
    ON p.id = e.user_id
  LEFT JOIN public.crown_submissions sub
    ON sub.enrollment_id = e.id
   AND sub.status = 'eligible'
  WHERE e.season_id = p_season_id
    AND e.status = 'approved'
    AND (NOT public.society_is_new_crown(p_season_id) OR public.society_manage('crown') OR e.user_id=auth.uid() OR public.society_team_leader(p_season_id,t.id))
  GROUP BY
    e.user_id,
    p.display_name,
    t.id,
    t.name
  ORDER BY
    COALESCE(SUM(sub.pages_read), 0) DESC,
    COALESCE(p.display_name, 'Bestie') ASC;

END;
$function$;

revoke all on function public.society_crown_teams_visible(uuid),public.society_crown_own_enrollment(uuid),public.society_crown_chat_open(uuid),public.society_crown_chat_access(uuid,uuid),public.society_january_crown_insert_guard() from public,anon,authenticated;
grant execute on function public.society_crown_teams_visible(uuid),public.society_crown_own_enrollment(uuid),public.society_crown_chat_open(uuid),public.society_crown_chat_access(uuid,uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
select 'January assignment-based preseason ready' as checkpoint;
