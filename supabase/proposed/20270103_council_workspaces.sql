-- Apply after the Society functional migration and founder Role Desk.
-- Additive: preserves authentication, existing books, memberships, scores and reports.
begin;
do $$begin
 if to_regclass('public.society_founder') is null or to_regclass('public.society_crown_bonus') is null then raise exception 'Install the Society functions and Role Desk first';end if;
end$$;

-- All approved staff, plus the original approved contributor, may edit metadata.
-- Never changes ownership, ids, shelves, reviews, or book history.
create or replace function public.society_edit_catalog_book(p_book uuid,p_title text,p_author text,p_genre text,p_pages integer,p_description text,p_cover text,p_isbn text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_approved(auth.uid()) then raise exception 'Approved membership required';end if;
 if not exists(select 1 from public.library_books b where b.id=p_book and (b.created_by=auth.uid() or exists(select 1 from public.campus_staff s where s.user_id=auth.uid() and s.role in('admin','moderator')))) then raise exception 'Only the original contributor or authorized HQ can edit this book';end if;
 if coalesce(length(trim(p_title)),0) not between 1 and 250 or coalesce(length(trim(p_author)),0) not between 1 and 250 or length(coalesce(p_genre,''))>200 or length(coalesce(p_description,''))>10000 or length(coalesce(p_cover,''))>2000 or (p_pages is not null and p_pages not between 1 and 100000) or (nullif(trim(p_cover),'') is not null and p_cover !~ '^https://[^[:space:]]+$') or (nullif(trim(p_isbn),'') is not null and p_isbn !~ '^[0-9]{13}$') then raise exception 'Check title, author, page count, description, HTTPS cover URL and ISBN';end if;
 update public.library_books set title=trim(p_title),author=trim(p_author),genre=nullif(trim(p_genre),''),page_count=p_pages,description=nullif(trim(p_description),''),cover_url=nullif(trim(p_cover),''),isbn_13=nullif(trim(p_isbn),'') where id=p_book;
end$$;

-- Protected staff tiers retain their existing access checks; custom seals are
-- descriptive roles only. Only the founder can create, edit, assign or remove.
alter table public.society_role_labels add column if not exists seal_color text not null default '#B977A3' check(seal_color ~ '^#[0-9A-Fa-f]{6}$');
update public.society_role_labels set seal_color=case role_key when 'founder' then '#C69B43' when 'admin' then '#A04C80' else '#7862AB' end where seal_color='#B977A3';
create table if not exists public.society_custom_roles (
 id uuid primary key default gen_random_uuid(),label text not null check(length(trim(label)) between 2 and 50),
 seal_color text not null check(seal_color ~ '^#[0-9A-Fa-f]{6}$'),created_at timestamptz not null default now()
);
create unique index if not exists society_custom_role_label_unique on public.society_custom_roles(lower(label));
create table if not exists public.society_custom_role_members (
 role_id uuid not null references public.society_custom_roles(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 assigned_at timestamptz not null default now(),primary key(role_id,user_id)
);
alter table public.society_custom_roles enable row level security;
alter table public.society_custom_role_members enable row level security;
revoke all on public.society_custom_roles,public.society_custom_role_members from public,anon,authenticated;
create or replace function public.society_role_seals() returns jsonb language sql stable security definer set search_path='' as $$
 select case when public.society_approved(auth.uid()) then coalesce((select jsonb_agg(to_jsonb(x) order by x.label) from (
 select s.user_id,l.label,l.seal_color,true as staff from public.campus_staff s left join public.society_founder f on f.user_id=s.user_id join public.society_role_labels l on l.role_key=case when f.user_id is not null then 'founder' else s.role end where public.society_approved(s.user_id)
 union all
 select m.user_id,r.label,r.seal_color,false from public.society_custom_role_members m join public.society_custom_roles r on r.id=m.role_id where public.society_approved(m.user_id)
 ) x),'[]'::jsonb) else '[]'::jsonb end
$$;
create or replace function public.society_custom_role_list() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.society_is_founder() then raise exception 'Founder access required';end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'label',r.label,'seal_color',r.seal_color,'members',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'display_name',p.display_name) order by p.display_name,p.id) from public.society_custom_role_members a join public.profiles p on p.id=a.user_id where a.role_id=r.id),'[]'::jsonb)) order by r.label) from public.society_custom_roles r),'[]'::jsonb);
end$$;
create or replace function public.society_role_seal_save(p_id uuid,p_label text,p_color text,p_delete boolean default false) returns uuid language plpgsql security definer set search_path='' as $$
declare old_role jsonb; result uuid:=p_id;
begin
 if not public.society_is_founder() then raise exception 'Founder access required';end if;
 if p_id is not null then select to_jsonb(r) into old_role from public.society_custom_roles r where r.id=p_id for update;if not found then raise exception 'Role not found';end if;end if;
 if p_delete then
  if p_id is null then raise exception 'Choose a role';end if;
  insert into public.society_role_audit(actor_id,action,before_state) values(auth.uid(),'Custom seal removed',old_role||jsonb_build_object('members',(select coalesce(jsonb_agg(user_id),'[]'::jsonb) from public.society_custom_role_members where role_id=p_id)));
  delete from public.society_custom_roles where id=p_id;return p_id;
 end if;
 if coalesce(length(trim(p_label)),0) not between 2 and 50 or coalesce(p_color,'') !~ '^#[0-9A-Fa-f]{6}$' or exists(select 1 from public.society_role_labels where lower(label)=lower(trim(p_label))) then raise exception 'Use a unique title of 2–50 characters and a valid color';end if;
 if p_id is null then insert into public.society_custom_roles(label,seal_color) values(trim(p_label),p_color) returning id into result;
 else update public.society_custom_roles set label=trim(p_label),seal_color=p_color where id=p_id;end if;
 insert into public.society_role_audit(actor_id,action,before_state,after_state) values(auth.uid(),'Custom seal saved',old_role,jsonb_build_object('id',result,'label',trim(p_label),'seal_color',p_color));
 return result;
end$$;
create or replace function public.society_role_seal_assign(p_role uuid,p_user uuid,p_add boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_is_founder() then raise exception 'Founder access required';end if;
 if p_add is null or not exists(select 1 from public.society_custom_roles where id=p_role) or not exists(select 1 from public.profiles where id=p_user) then raise exception 'Choose an existing title and Bestie';end if;
 if p_add then
  if not public.society_approved(p_user) then raise exception 'Approve the member first';end if;
  insert into public.society_custom_role_members(role_id,user_id) values(p_role,p_user) on conflict do nothing;
 else delete from public.society_custom_role_members where role_id=p_role and user_id=p_user;end if;
 insert into public.society_role_audit(actor_id,target_id,action,after_state) values(auth.uid(),p_user,case when p_add then 'Custom seal assigned' else 'Custom seal removed from member' end,jsonb_build_object('role_id',p_role));
end$$;
create or replace function public.society_staff_seal_color(p_role text,p_color text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_is_founder() then raise exception 'Founder access required';end if;
 if p_role not in('founder','admin','moderator') or coalesce(p_color,'') !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'Invalid color or staff role';end if;
 update public.society_role_labels set seal_color=p_color where role_key=p_role;
 insert into public.society_role_audit(actor_id,action,after_state) values(auth.uid(),'Staff seal color changed',jsonb_build_object('role',p_role,'color',p_color));
end$$;

-- Team setup: edits are safe before launch. Only an unused team may be deleted.
-- All season and enrollment identities remain unchanged.
create or replace function public.society_crown_team_save(p_season uuid,p_team uuid,p_name text,p_emoji text,p_delete boolean default false) returns uuid language plpgsql security definer set search_path='' as $$
declare s public.crown_seasons%rowtype; t public.crown_teams%rowtype; result uuid:=p_team; label text:=trim(p_name); symbol text:=coalesce(nullif(trim(p_emoji),''),'♛');
begin
 if not public.society_manage('crown') then raise exception 'Crown management permission required';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-crown-seasons',0));
 select * into s from public.crown_seasons where id=p_season and starts_on>='2027-01-01' for update;
 if not found or s.status<>'upcoming' then raise exception 'Team structure can be changed only before season activation';end if;
 if p_team is not null then select * into t from public.crown_teams where id=p_team and season_id=p_season for update;if not found then raise exception 'Team not found in this season';end if;end if;
 if p_delete then
  if p_team is null then raise exception 'Choose a team';end if;
  if exists(select 1 from public.crown_enrollments where team_id=p_team) or exists(select 1 from public.crown_submissions where team_id=p_team) or exists(select 1 from public.society_crown_bonus where team_id=p_team) or exists(select 1 from public.society_team_messages where team_id=p_team) or exists(select 1 from public.society_crown_captains where team_id=p_team) or exists(select 1 from public.society_crown_games g where g.season_id=p_season and exists(select 1 from jsonb_array_elements(g.placements) x where x->>'team_id'=p_team::text)) then raise exception 'Remove assigned members first. Teams with logs, bonuses or messages must be retained';end if;
  delete from public.society_team_settings where team_id=p_team;
  delete from public.crown_teams where id=p_team;
  insert into public.society_crown_audit(season_id,record_id,actor_id,action,before_row) values(p_season,p_team,auth.uid(),'Empty team deleted',to_jsonb(t));return p_team;
 end if;
 if coalesce(length(label),0) not between 1 and 80 or length(symbol)>20 or exists(select 1 from public.crown_teams where season_id=p_season and lower(name)=lower(label) and id is distinct from p_team) then raise exception 'Choose a unique team name and short symbol';end if;
 if p_team is null then
  if (select count(*) from public.crown_teams where season_id=p_season)>=8 then raise exception 'Maximum eight teams';end if;
  insert into public.crown_teams(season_id,name,emoji) values(p_season,label,symbol) returning id into result;
 else update public.crown_teams set name=label,emoji=symbol where id=p_team;end if;
 insert into public.society_crown_audit(season_id,record_id,actor_id,action,before_row,after_row) values(p_season,result,auth.uid(),'Team saved',case when p_team is null then null else to_jsonb(t) end,jsonb_build_object('name',label,'emoji',symbol));
 return result;
end$$;
create or replace function public.society_crown_roster_change(p_season uuid,p_team uuid,p_user uuid,p_remove boolean default false) returns void language plpgsql security definer set search_path='' as $$
declare e public.crown_enrollments%rowtype;
begin
 if not public.society_manage('crown') then raise exception 'Crown management permission required';end if;
 if not exists(select 1 from public.crown_teams t join public.crown_seasons s on s.id=t.season_id where t.id=p_team and s.id=p_season and s.starts_on>='2027-01-01' and s.status in('upcoming','active')) then raise exception 'Choose a current or upcoming team';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_season||':'||p_user,0));
 select * into e from public.crown_enrollments where season_id=p_season and user_id=p_user for update;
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

-- Each game is independently named. Placement edits atomically replace only that
-- game's score contributions; weekly published snapshots are not rewritten.
create table if not exists public.society_crown_games (
 id uuid primary key default gen_random_uuid(),season_id uuid not null references public.crown_seasons(id),
 name text not null check(length(trim(name)) between 1 and 150),game_date date,placements jsonb not null default '[]'::jsonb,created_at timestamptz not null default now()
);
alter table public.society_crown_games enable row level security;
revoke all on public.society_crown_games from public,anon,authenticated;
grant select on public.society_crown_games to authenticated;
drop policy if exists crown_games_managers on public.society_crown_games;
create policy crown_games_managers on public.society_crown_games for select to authenticated using(public.society_manage('crown'));
create or replace function public.society_crown_game_save(p_season uuid,p_game uuid,p_name text,p_date date,p_placements jsonb,p_delete boolean default false) returns uuid language plpgsql security definer set search_path='' as $$
declare s public.crown_seasons%rowtype; g public.society_crown_games%rowtype; result uuid:=p_game; row_data jsonb; team_id uuid; place_no integer; points_no integer; old_state jsonb;
begin
 if not public.society_manage('crown') then raise exception 'Crown management permission required';end if;
 perform pg_advisory_xact_lock(hashtextextended('final:'||p_season,0));
 select * into s from public.crown_seasons where id=p_season and starts_on>='2027-01-01' for update;
 if not found or s.status not in('upcoming','active','completed') or exists(select 1 from public.society_crown_finalized where season_id=p_season) then raise exception 'This season cannot be edited';end if;
 if p_game is not null then select * into g from public.society_crown_games where id=p_game and season_id=p_season for update;if not found then raise exception 'Game not found';end if;old_state:=to_jsonb(g);end if;
 if p_delete then
  if p_game is null then raise exception 'Choose a game';end if;
  delete from public.society_crown_bonus where season_id=p_season and source_key like 'game:'||p_game||':%';
  delete from public.society_crown_games where id=p_game;
  insert into public.society_crown_audit(season_id,record_id,actor_id,action,before_row) values(p_season,p_game,auth.uid(),'Game results removed',old_state);return p_game;
 end if;
 if coalesce(length(trim(p_name)),0) not between 1 and 150 or (p_date is not null and p_date not between s.starts_on and s.ends_on) or p_placements is null or jsonb_typeof(p_placements)<>'array' then raise exception 'Enter a game name, optional season date and valid results';end if;
 if jsonb_array_length(p_placements)>8 then raise exception 'Too many placements';end if;
 if exists(select 1 from jsonb_array_elements(p_placements) x group by (x->>'team_id')::uuid having count(*)>1) or exists(select 1 from jsonb_array_elements(p_placements) x group by (x->>'place')::integer having count(*)>1) then raise exception 'Each team and placement must be distinct';end if;
 for row_data in select value from jsonb_array_elements(p_placements) loop
  team_id:=(row_data->>'team_id')::uuid;place_no:=(row_data->>'place')::integer;points_no:=(row_data->>'points')::integer;
  if team_id is null or place_no is null or points_no is null or place_no not between 1 and 8 or points_no not between 0 and 10000 or not exists(select 1 from public.crown_teams t where t.id=team_id and t.season_id=p_season) then raise exception 'Choose valid teams, places and points';end if;
 end loop;
 if p_game is null then insert into public.society_crown_games(season_id,name,game_date,placements) values(p_season,trim(p_name),p_date,p_placements) returning id into result;
 else update public.society_crown_games set name=trim(p_name),game_date=p_date,placements=p_placements where id=p_game;end if;
 delete from public.society_crown_bonus where season_id=p_season and source_key like 'game:'||result||':%';
 for row_data in select value from jsonb_array_elements(p_placements) loop
  points_no:=(row_data->>'points')::integer;
  if points_no>0 then insert into public.society_crown_bonus(season_id,team_id,points,source_key,reason) values(p_season,(row_data->>'team_id')::uuid,points_no,'game:'||result||':'||(row_data->>'team_id'),trim(p_name)||' · Place '||(row_data->>'place'));end if;
 end loop;
 insert into public.society_crown_audit(season_id,record_id,actor_id,action,before_row,after_row) values(p_season,result,auth.uid(),'Game results saved',old_state,jsonb_build_object('name',trim(p_name),'placements',p_placements));
 return result;
end$$;
-- Enforce January's three-team requirement on activation, even after edits.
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
  if exists(select 1 from public.crown_teams t where t.season_id=p_season and (select count(*) from public.society_crown_captains c join public.crown_enrollments e on e.season_id=c.season_id and e.team_id=c.team_id and e.user_id=c.user_id and e.status='approved' where c.team_id=t.id and public.society_approved(c.user_id))<>2) then raise exception 'Assign two approved leaders to every team before activation';end if;
  update public.crown_seasons set status='active' where id=p_season;
 elsif p_action='completed' and s.status='active' and today>s.ends_on then update public.crown_seasons set status='completed' where id=p_season;
 else raise exception 'Season lifecycle action unavailable for this date/status';end if;
end$$;
revoke all on function public.society_edit_catalog_book(uuid,text,text,text,integer,text,text,text),public.society_role_seals(),public.society_custom_role_list(),public.society_role_seal_save(uuid,text,text,boolean),public.society_role_seal_assign(uuid,uuid,boolean),public.society_staff_seal_color(text,text),public.society_crown_team_save(uuid,uuid,text,text,boolean),public.society_crown_roster_change(uuid,uuid,uuid,boolean),public.society_crown_game_save(uuid,uuid,text,date,jsonb,boolean) from public,anon,authenticated;
grant execute on function public.society_edit_catalog_book(uuid,text,text,text,integer,text,text,text),public.society_role_seals(),public.society_custom_role_list(),public.society_role_seal_save(uuid,text,text,boolean),public.society_role_seal_assign(uuid,uuid,boolean),public.society_staff_seal_color(text,text),public.society_crown_team_save(uuid,uuid,text,text,boolean),public.society_crown_roster_change(uuid,uuid,uuid,boolean),public.society_crown_game_save(uuid,uuid,text,date,jsonb,boolean) to authenticated;
commit;
select 'Council workspace upgrade installed' as society_council_status;
