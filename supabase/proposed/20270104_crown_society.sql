-- Apply after 20270103_council_workspaces.sql.
-- Preserves accounts, prior seasons, team IDs, enrollments, reading logs, reports and balances.
begin;
do $$begin
 if to_regclass('public.society_crown_games') is null or to_regclass('public.society_founder') is null then raise exception 'Install the Council workspace upgrade first';end if;
end$$;

-- January setup: insert the missing confirmed teams without deleting or reassigning
-- existing members or leaders. Stop the seed if existing team names are unfamiliar.
do $$
declare s public.crown_seasons%rowtype; wanted text[]:=array['The Rootbound Royals','The Bloodmarked Belles','The Oathbound Oracles']; title text; matches integer; n integer;
begin
 perform pg_advisory_xact_lock(hashtextextended('society-crown-seasons',0));
 select count(*) into n from public.crown_seasons where starts_on<='2027-01-31' and ends_on>='2027-01-01';
 if n>1 then raise notice 'Multiple seasons overlap January; resolve in HQ before seeding teams.';return;end if;
 select * into s from public.crown_seasons where starts_on<='2027-01-31' and ends_on>='2027-01-01' for update;
 if not found then
  insert into public.crown_seasons(name,starts_on,ends_on,status) values('January 2027 Monthly Crown','2027-01-01','2027-01-31','upcoming') returning * into s;
 end if;
 if s.starts_on<>'2027-01-01' or s.ends_on<>'2027-01-31' or s.status<>'upcoming' then raise notice 'Existing January season is not an upcoming full-month season; no team changes were made.';return;end if;
 if exists(select 1 from public.crown_teams t where t.season_id=s.id and not exists(select 1 from unnest(wanted) w where lower(t.name) like '%'||lower(w)||'%')) then
  raise notice 'Existing January team names do not match confirmed names. Review the final lineup below; use HQ to rename existing teams, then rerun the migration.';return;
 end if;
 foreach title in array wanted loop
  select count(*) into matches from public.crown_teams t where t.season_id=s.id and lower(t.name) like '%'||lower(title)||'%';
  if matches>1 then raise notice 'Duplicate matching team for %. No team seeding performed.',title;return;end if;
 end loop;
 foreach title in array wanted loop
  -- Retain matching existing records, including their symbols and roster assignments.
  if not exists(select 1 from public.crown_teams t where t.season_id=s.id and lower(t.name) like '%'||lower(title)||'%') then
   insert into public.crown_teams(season_id,name,emoji) values(s.id,title,'♛');
  end if;
 end loop;
end$$;

-- One leader is required at activation; the second leadership seat is optional.
-- An upcoming season can have no assigned leaders while HQ sets up the roster.
create or replace function public.society_crown_lifecycle(p_season uuid,p_action text) returns void language plpgsql security definer set search_path='' as $$
declare s public.crown_seasons%rowtype; today date:=(now() at time zone 'America/Chicago')::date;
begin
 if not public.society_manage('crown') then raise exception 'Not authorized';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-crown-seasons',0));
 select * into s from public.crown_seasons where id=p_season and starts_on>='2027-01-01' for update;
 if not found then raise exception 'New season not found';end if;
 if p_action='active' and s.status='upcoming' and today between s.starts_on and s.ends_on and not exists(select 1 from public.crown_seasons where status='active' and id<>p_season) then
  if (select count(*) from public.crown_teams where season_id=p_season)<2 then raise exception 'Create at least two teams';end if;
  if s.starts_on='2027-01-01' and (select count(*) from public.crown_teams where season_id=p_season)<>3 then raise exception 'January requires exactly three teams';end if;
  if exists(select 1 from public.crown_teams t where t.season_id=p_season and not exists(select 1 from public.society_crown_captains c join public.crown_enrollments e on e.season_id=c.season_id and e.team_id=c.team_id and e.user_id=c.user_id and e.status='approved' where c.season_id=p_season and c.team_id=t.id and public.society_approved(c.user_id))) then raise exception 'Assign at least one approved leader to every team before activation; a second leader is optional';end if;
  update public.crown_seasons set status='active' where id=p_season;
 elsif p_action='completed' and s.status='active' and today>s.ends_on then update public.crown_seasons set status='completed' where id=p_season;
 else raise exception 'Season lifecycle action unavailable for this date/status';end if;
end$$;

create or replace function public.society_crown_captains_save(p_season uuid,p_team uuid,p_first uuid,p_second uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_manage('crown') or not exists(select 1 from public.crown_teams where id=p_team and season_id=p_season) then raise exception 'Not authorized';end if;
 if p_first is null and p_second is null and exists(select 1 from public.crown_seasons where id=p_season and status='active') then raise exception 'An active team must retain at least one leader';end if;
 if p_first is not null and p_first=p_second then raise exception 'Choose two different leaders';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_team::text,0));
 delete from public.society_crown_captains where team_id=p_team;
 perform public.society_crown_captain_set(p_season,p_team,1,p_first);
 perform public.society_crown_captain_set(p_season,p_team,2,p_second);
end$$;

create or replace function public.society_crown_roster_change(p_season uuid,p_team uuid,p_user uuid,p_remove boolean default false) returns void language plpgsql security definer set search_path='' as $$
declare e public.crown_enrollments%rowtype;
begin
 if not public.society_manage('crown') then raise exception 'Crown management permission required';end if;
 if not exists(select 1 from public.crown_teams t join public.crown_seasons s on s.id=t.season_id where t.id=p_team and s.id=p_season and s.starts_on>='2027-01-01' and s.status in('upcoming','active')) then raise exception 'Choose a current or upcoming team';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_season||':'||p_user,0));
 select * into e from public.crown_enrollments where season_id=p_season and user_id=p_user for update;
 -- Do not orphan an active team by removing or moving its last Oathkeeper.
 if e.id is not null and (p_remove or e.team_id is distinct from p_team) and exists(select 1 from public.crown_seasons where id=p_season and status='active') and exists(select 1 from public.society_crown_captains where season_id=p_season and team_id=e.team_id and user_id=p_user) then
  perform pg_advisory_xact_lock(hashtextextended(e.team_id::text,0));
  if not exists(select 1 from public.society_crown_captains c join public.crown_enrollments ce on ce.season_id=c.season_id and ce.team_id=c.team_id and ce.user_id=c.user_id and ce.status='approved' where c.season_id=p_season and c.team_id=e.team_id and c.user_id<>p_user and public.society_approved(c.user_id)) then raise exception 'Assign another approved leader before removing or moving this active team leader';end if;
 end if;

 if p_remove then
  if e.id is null or e.team_id is distinct from p_team or e.status<>'approved' then raise exception 'This member is not assigned to that team';end if;
  delete from public.society_crown_captains where season_id=p_season and user_id=p_user;
  update public.crown_enrollments set team_id=null,status='pending' where id=e.id;
  insert into public.society_crown_audit(season_id,record_id,actor_id,action,before_row,after_row) values(p_season,e.id,auth.uid(),'Member unassigned',to_jsonb(e),jsonb_build_object('status','pending','team_id',null));
 else
  if not public.society_approved(p_user) then raise exception 'Choose an approved member';end if;
  if exists(select 1 from public.crown_submissions where season_id=p_season and user_id=p_user and team_id is distinct from p_team) then raise exception 'Member has book logs for a different team; historical attribution is protected';end if;
  if e.id is not null then
   if e.team_id is distinct from p_team then delete from public.society_crown_captains where season_id=p_season and user_id=p_user;end if;
   update public.crown_enrollments set team_id=p_team,status='approved' where id=e.id;
  else insert into public.crown_enrollments(season_id,team_id,user_id,status) values(p_season,p_team,p_user,'approved') returning id into e.id;end if;
  insert into public.society_crown_audit(season_id,record_id,actor_id,action,after_row) values(p_season,e.id,auth.uid(),'Member assigned',jsonb_build_object('team_id',p_team,'user_id',p_user));
 end if;
end$$;

-- Rules acceptance is versioned and stored separately from enrollment. Existing
-- participants remain assigned; they may acknowledge the rules without rejoining.
create table if not exists public.society_crown_agreements(
 season_id uuid not null references public.crown_seasons(id),
 user_id uuid not null references public.profiles(id),
 rules_version text not null,
 agreed_at timestamptz not null default now(),
 primary key(season_id,user_id,rules_version)
);
alter table public.society_crown_agreements enable row level security;
revoke all on public.society_crown_agreements from public,anon,authenticated;
grant select on public.society_crown_agreements to authenticated;
drop policy if exists crown_agreement_read on public.society_crown_agreements;
create policy crown_agreement_read on public.society_crown_agreements for select to authenticated using((user_id=auth.uid() and public.society_approved(auth.uid())) or public.society_manage('crown'));
create or replace function public.society_crown_agree(p_season uuid,p_acknowledged boolean,p_register boolean default false) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_approved(auth.uid()) or p_acknowledged is distinct from true then raise exception 'Read and accept the Crown Society rules before registering';end if;
 if not exists(select 1 from public.crown_seasons where id=p_season and starts_on>='2027-01-01' and status in('upcoming','active') and ends_on>=(now() at time zone 'America/Chicago')::date) then raise exception 'This Crown season is not open';end if;
 if p_register then perform public.society_join_crown(p_season);
 elsif not exists(select 1 from public.crown_enrollments where season_id=p_season and user_id=auth.uid()) then raise exception 'Register for the season first';end if;
 insert into public.society_crown_agreements(season_id,user_id,rules_version) values(p_season,auth.uid(),'2027-01-v1') on conflict do nothing;
end$$;
revoke all on function public.society_crown_agree(uuid,boolean,boolean) from public,anon,authenticated;
grant execute on function public.society_crown_agree(uuid,boolean,boolean) to authenticated;
-- The new registration path records the agreement. Existing enrollment records
-- and staff assignment procedures are not modified.
revoke execute on function public.society_join_crown(uuid) from public,anon,authenticated;

-- A book can be recorded once, even if it is a partial read. The existing
-- server checks protect title/author uniqueness, 3-day logging window, daily
-- page cap, current season, team assignment and authorized on-behalf logging.
alter table public.crown_submissions add column if not exists is_partial boolean not null default false;
create or replace function public.society_submit_crown_pages(p_season uuid,p_member uuid,p_title text,p_author text,p_pages integer,p_rating numeric,p_read_on date,p_partial boolean default false) returns uuid
language plpgsql security definer set search_path='' as $$
declare result uuid;
begin
 if p_partial is null then raise exception 'Choose completed or partial';end if;
 result:=public.society_submit_crown_for(p_season,p_member,p_title,p_author,p_pages,p_rating,p_read_on);
 if p_partial then
  update public.crown_submissions set is_partial=true where id=result;
  insert into public.society_crown_audit(season_id,record_id,actor_id,action,after_row) select p_season,result,auth.uid(),'Partial book recorded',to_jsonb(s) from public.crown_submissions s where s.id=result;
 end if;
 return result;
end$$;
create or replace function public.society_crown_correct_pages(p_id uuid,p_title text,p_author text,p_pages integer,p_completed date,p_rating numeric,p_remove boolean,p_partial boolean) returns void language plpgsql security definer set search_path='' as $$
declare old_partial boolean;
begin
 if p_partial is null then raise exception 'Choose completed or partial';end if;
 perform public.society_crown_correct(p_id,p_title,p_author,p_pages,p_completed,p_rating,p_remove);
 if not p_remove then
  select is_partial into old_partial from public.crown_submissions where id=p_id;
  if old_partial is distinct from p_partial then
   update public.crown_submissions set is_partial=p_partial where id=p_id;
   insert into public.society_crown_audit(season_id,record_id,actor_id,action,before_row,after_row) select season_id,p_id,auth.uid(),'Book log type corrected',jsonb_build_object('is_partial',old_partial),to_jsonb(s) from public.crown_submissions s where id=p_id;
  end if;
 end if;
end$$;
create or replace function public.society_team_logs(p_season uuid,p_team uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not(coalesce(public.society_manage('crown'),false) or coalesce(public.society_team_leader(p_season,p_team),false)) then raise exception 'Not authorized';end if;
 return coalesce((select jsonb_agg(to_jsonb(q) order by q.completed_on desc) from (select s.id,s.user_id,p.display_name,s.book_title,s.book_author,s.pages_read,s.completed_on,s.rating,s.status,s.is_partial from public.crown_submissions s join public.profiles p on p.id=s.user_id where s.season_id=p_season and s.team_id=p_team order by s.completed_on desc limit 1000) q),'[]'::jsonb);
end$$;
revoke all on function public.society_submit_crown_pages(uuid,uuid,text,text,integer,numeric,date,boolean),public.society_crown_correct_pages(uuid,text,text,integer,date,numeric,boolean,boolean) from public,anon,authenticated;
grant execute on function public.society_submit_crown_pages(uuid,uuid,text,text,integer,numeric,date,boolean),public.society_crown_correct_pages(uuid,text,text,integer,date,numeric,boolean,boolean) to authenticated;
commit;
-- Verify January before assigning members. An unfamiliar preexisting team is
-- never deleted or automatically renamed. Any existing roster remains intact.
select s.name as season_name,s.status as season_status,t.name as team_name,
 (select count(*) from public.society_crown_captains c where c.team_id=t.id) as assigned_leaders
from public.crown_seasons s left join public.crown_teams t on t.season_id=s.id
where s.starts_on<='2027-01-31' and s.ends_on>='2027-01-01'
order by t.name;
