-- January 2027 only: HQ can schedule or publish team access independently of scoring.
-- Apply after the existing Council/Crown migrations. No season status or trial dates change.
begin;
alter table public.crown_seasons add column if not exists preseason_reveal_at timestamptz;

create or replace function public.society_crown_teams_visible(p_season uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.crown_seasons s where s.id=p_season and
   (s.starts_on<>date '2027-01-01' or s.status<>'upcoming' or
    (s.preseason_reveal_at is not null and now()>=s.preseason_reveal_at
     and now()>=timestamptz '2026-12-30 00:00:00 America/Chicago')))
$$;

create or replace function public.society_crown_preseason_set(p_season uuid,p_reveal boolean)
returns timestamptz language plpgsql security definer set search_path='' as $$
declare s public.crown_seasons%rowtype; reveal timestamptz;
begin
 if not coalesce(public.society_manage('crown'),false) then raise exception 'High Council Crown access required';end if;
 select * into s from public.crown_seasons where id=p_season for update;
 if not found or s.starts_on<>date '2027-01-01' or s.status<>'upcoming' or now()>=timestamptz '2027-01-01 00:00:00 America/Chicago' then
  raise exception 'Only the upcoming January season can be revealed before launch';
 end if;
 if p_reveal is true then
  if not public.society_crown_ready(p_season) then raise exception 'Prepare all three teams and at least one approved Oathkeeper per team first';end if;
  reveal:=greatest(now(),timestamptz '2026-12-30 00:00:00 America/Chicago');
 elsif p_reveal is not false then raise exception 'Choose whether to reveal teams';end if;
 update public.crown_seasons set preseason_reveal_at=reveal where id=p_season;
 return reveal;
end$$;

-- A direct table update cannot bypass the reveal authority or earliest timestamp.
create or replace function public.society_crown_reveal_guard()
returns trigger language plpgsql set search_path='' security definer as $$
begin
 if tg_op='UPDATE' then
  if new.preseason_reveal_at is not distinct from old.preseason_reveal_at then return new;end if;
 elsif new.preseason_reveal_at is null then return new;
 end if;
 if not coalesce(public.society_manage('crown'),false) or new.starts_on<>date '2027-01-01' or new.status<>'upcoming'
 or now()>=timestamptz '2027-01-01 00:00:00 America/Chicago'
 or (new.preseason_reveal_at is not null and new.preseason_reveal_at<timestamptz '2026-12-30 00:00:00 America/Chicago') then
  raise exception 'Only High Council can release January teams from December 30';
 end if;
 return new;
end$$;
drop trigger if exists society_crown_reveal_guard on public.crown_seasons;
create trigger society_crown_reveal_guard before insert or update of preseason_reveal_at on public.crown_seasons
for each row execute function public.society_crown_reveal_guard();
revoke all on function public.society_crown_reveal_guard() from public,anon,authenticated;

-- The existing helper feeds roster, settings, reports, sidebar and score RPCs.
create or replace function public.society_my_team(p_season uuid) returns uuid language sql stable security definer set search_path='' as $$
 select e.team_id from public.crown_enrollments e where e.season_id=p_season and e.user_id=auth.uid()
 and e.status='approved' and e.team_id is not null and public.society_approved(auth.uid())
 and (public.society_crown_teams_visible(p_season) or public.society_manage('crown')) limit 1
$$;

-- Prevent direct table reads from exposing assignments before reveal, including legacy pages.
drop policy if exists crown_preseason_assignment_gate on public.crown_enrollments;
create policy crown_preseason_assignment_gate on public.crown_enrollments as restrictive for select to authenticated
 using(public.society_crown_teams_visible(season_id) or public.society_manage('crown') or (user_id=auth.uid() and team_id is null));
-- Let a member acknowledge the rules without revealing their assignment.
create or replace function public.society_crown_own_enrollment(p_season uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',e.id,'status',case when public.society_crown_teams_visible(p_season) then e.status else 'pending' end,
 'team_id',case when public.society_crown_teams_visible(p_season) then e.team_id else null end)
 from public.crown_enrollments e where e.season_id=p_season and e.user_id=auth.uid() and public.society_approved(auth.uid()) limit 1
$$;

-- Chat is independently open during the revealed January preseason; scores and trials are not.
create or replace function public.society_crown_chat_open(p_season uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.crown_seasons s where s.id=p_season and
 ((s.status='active' and (now() at time zone 'America/Chicago')::date between s.starts_on and s.ends_on)
 or (s.starts_on=date '2027-01-01' and s.status='upcoming' and public.society_crown_teams_visible(s.id)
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

-- Close the older member leaderboard RPC assignment leak before reveal.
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
    AND (public.society_crown_teams_visible(p_season_id) OR public.society_manage('crown'))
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

revoke all on function public.society_crown_teams_visible(uuid),public.society_crown_preseason_set(uuid,boolean),public.society_crown_own_enrollment(uuid),public.society_crown_chat_open(uuid),public.society_crown_chat_access(uuid,uuid),public.society_january_crown_insert_guard() from public,anon,authenticated;
grant execute on function public.society_crown_teams_visible(uuid),public.society_crown_preseason_set(uuid,boolean),public.society_crown_own_enrollment(uuid),public.society_crown_chat_open(uuid),public.society_crown_chat_access(uuid,uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
select 'January preseason ready' as checkpoint;
