-- Final January Crown and Council upgrade. Run once after 20270118.
-- Private trial questions and old reading, wallet, role and team records are retained.
begin;

-- Use the existing suspended database status for paused/revoked accounts as well:
-- legacy active-only RPCs remain closed. The private overlay distinguishes the
-- three restrictions without altering the deployed membership enum/check constraint.
create table if not exists public.society_membership_restrictions (
 user_id uuid primary key references public.profiles(id) on delete cascade,
 restriction text not null check(restriction in ('paused','suspended','revoked')),
 reason text not null check(char_length(btrim(reason)) between 1 and 1000),
 changed_by uuid not null references public.profiles(id),
 changed_at timestamptz not null default now()
);
create table if not exists public.society_membership_audit (
 id bigint generated always as identity primary key,
 user_id uuid not null references public.profiles(id) on delete cascade,
 actor_id uuid not null references public.profiles(id),
 previous_status text not null,new_status text not null,reason text,
 created_at timestamptz not null default now()
);
alter table public.society_membership_restrictions enable row level security;
alter table public.society_membership_audit enable row level security;
revoke all on public.society_membership_restrictions,public.society_membership_audit from public,anon,authenticated;

create or replace function public.society_my_membership_state()
returns text language sql stable security definer set search_path='' as $$
 select case when p.membership_status::text='suspended' then coalesce(r.restriction,'suspended') else p.membership_status::text end
 from public.profiles p left join public.society_membership_restrictions r on r.user_id=p.id where p.id=auth.uid()
$$;
create or replace function public.society_library_access()
returns boolean language sql stable security definer set search_path='' as $$
 select coalesce(public.society_my_membership_state() in ('approved','paused'),false)
$$;
-- Preserve the old admissions RPC's side effects for pending applications if
-- the installed definition uses the recognized administrative authorization gate.
do $p$
declare src text; oid_to_patch regprocedure:=to_regprocedure('public.review_campus_application(uuid,text)');
begin
 if oid_to_patch is not null then
  src:=pg_get_functiondef(oid_to_patch);
  if position('public.is_campus_admin()' in src)>0 then
   execute replace(src,'public.is_campus_admin()','public.society_manage(''communications'')');
  end if;
 end if;
end$p$;
create or replace function public.society_membership_set(p_user uuid,p_action text,p_reason text default null)
returns void language plpgsql security definer set search_path='' as $$
declare prior text; actual text; effective text; detail text:=nullif(btrim(p_reason),'');
begin
 if public.society_manage('communications') is distinct from true then raise exception 'Active staff access required';end if;
 if p_user is null or p_user=auth.uid() or exists(select 1 from public.society_founder where user_id=p_user) then raise exception 'Staff cannot change their own or the Founder’s membership';end if;
 select membership_status::text into actual from public.profiles where id=p_user for update;
 if not found then raise exception 'Bestie not found';end if;
 prior:=case when actual='suspended' then coalesce((select restriction from public.society_membership_restrictions where user_id=p_user),'suspended') else actual end;
 if p_action in ('paused','suspended','revoked') then
  if prior not in ('approved','paused','suspended','revoked') then raise exception 'Only existing members can be restricted';end if;
  if detail is null or char_length(detail)>1000 then raise exception 'Enter a private staff reason of 1–1000 characters';end if;
  update public.profiles set membership_status='suspended' where id=p_user;
  insert into public.society_membership_restrictions(user_id,restriction,reason,changed_by)
  values(p_user,p_action,detail,auth.uid()) on conflict(user_id) do update set restriction=excluded.restriction,reason=excluded.reason,changed_by=excluded.changed_by,changed_at=now();
  effective:=p_action;
 elsif p_action='approved' then
  if prior not in ('pending','declined','paused','suspended','revoked') then raise exception 'This account is already active';end if;
  if prior='pending' and to_regprocedure('public.review_campus_application(uuid,text)') is not null and position('public.society_manage(''communications'')' in pg_get_functiondef(to_regprocedure('public.review_campus_application(uuid,text)')))>0 then
   execute 'select public.review_campus_application($1,$2)' using p_user,'approved'::text;
  else update public.profiles set membership_status='approved' where id=p_user;end if;
  delete from public.society_membership_restrictions where user_id=p_user;effective:='approved';
 elsif p_action='declined' and prior='pending' then
  if to_regprocedure('public.review_campus_application(uuid,text)') is not null and position('public.society_manage(''communications'')' in pg_get_functiondef(to_regprocedure('public.review_campus_application(uuid,text)')))>0 then
   execute 'select public.review_campus_application($1,$2)' using p_user,'declined'::text;
  else update public.profiles set membership_status='declined' where id=p_user;end if;effective:='declined';
 else raise exception 'Invalid membership transition';end if;
 if (select membership_status::text from public.profiles where id=p_user) is distinct from (case when effective in ('paused','revoked','suspended') then 'suspended' else effective end) then raise exception 'Membership status was not changed';end if;
 insert into public.society_membership_audit(user_id,actor_id,previous_status,new_status,reason)
 values(p_user,auth.uid(),prior,effective,detail);
end$$;
create or replace function public.society_membership_history(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if public.society_manage('communications') is distinct from true then raise exception 'Active staff access required';end if;
 return coalesce((select jsonb_agg(to_jsonb(h) order by h.created_at desc) from
  (select a.previous_status,a.new_status,a.reason,a.created_at,p.display_name as actor
   from public.society_membership_audit a left join public.profiles p on p.id=a.actor_id where a.user_id=p_user order by a.created_at desc,a.id desc limit 100) h),'[]'::jsonb);
end$$;
create or replace function public.society_staff_member_lookup(p_search text default '',p_status text default 'approved',p_limit integer default 100,p_offset integer default 0,p_ids uuid[] default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 if public.society_manage('communications') is distinct from true then raise exception 'Approved staff access required';end if;
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (
  select p.id,p.display_name,case when p.membership_status::text='suspended' then coalesce(r.restriction,'suspended') else p.membership_status::text end as membership_status,p.created_at,i.facebook_name,
   (p.id=auth.uid() or exists(select 1 from public.society_founder f where f.user_id=p.id)) as protected
  from public.profiles p left join public.society_member_identity i on i.user_id=p.id
  left join public.society_membership_restrictions r on r.user_id=p.id
  where (p_status='all' or (case when p.membership_status::text='suspended' then coalesce(r.restriction,'suspended') else p.membership_status::text end)=p_status)
   and (p_ids is null or p.id=any(p_ids))
   and (strpos(lower(coalesce(p.display_name,'')),lower(btrim(coalesce(p_search,''))))>0 or strpos(lower(coalesce(i.facebook_name,'')),lower(btrim(coalesce(p_search,''))))>0)
  order by p.display_name,p.id limit greatest(1,least(coalesce(p_limit,100),500)) offset greatest(coalesce(p_offset,0),0)
 ) x;
 return result;
end$$;
revoke all on function public.society_my_membership_state(),public.society_library_access(),public.society_membership_set(uuid,text,text),public.society_membership_history(uuid) from public,anon,authenticated;
grant execute on function public.society_my_membership_state(),public.society_library_access(),public.society_membership_set(uuid,text,text),public.society_membership_history(uuid) to authenticated;

-- Legacy admin/staff checks must also reject restricted memberships even if
-- their staff assignment is retained for later reactivation.
create or replace function public.is_campus_admin()
returns boolean language sql stable security definer set search_path='' as $$
 select public.society_approved(auth.uid()) and exists(select 1 from public.campus_staff where user_id=auth.uid() and role='admin')
$$;
create or replace function public.is_campus_staff()
returns boolean language sql stable security definer set search_path='' as $$
 select public.society_approved(auth.uid()) and exists(select 1 from public.campus_staff where user_id=auth.uid() and role in ('admin','moderator'))
$$;
drop policy if exists society_profile_restricted_gate on public.profiles;
create policy society_profile_restricted_gate on public.profiles as restrictive for select to authenticated using(id=auth.uid() or public.society_approved(auth.uid()));

-- Give limited access to owner-only personal data plus catalog SELECT, never
-- social activity, publishing, treasury or team actions.
do $p$
declare t text; tbl regclass; has_owner boolean;
begin
 foreach t in array array['library_shelves','society_personal_books','society_reading_goals','society_reading_tags'] loop
  tbl:=to_regclass('public.'||t);
  if tbl is not null and exists(select 1 from pg_attribute where attrelid=tbl and attname='user_id' and not attisdropped) then
   execute format('drop policy if exists society_paused_reading_owner on public.%I',t);
   execute format('create policy society_paused_reading_owner on public.%I for all to authenticated using(user_id=auth.uid() and public.society_library_access()) with check(user_id=auth.uid() and public.society_library_access())',t);
   execute format('drop policy if exists society_reading_access_gate on public.%I',t);
   execute format('create policy society_reading_access_gate on public.%I as restrictive for all to authenticated using(public.society_library_access()) with check(public.society_library_access())',t);
  end if;
 end loop;
end$p$;
drop policy if exists society_paused_catalog_read on public.library_books;
create policy society_paused_catalog_read on public.library_books for select to authenticated using(public.society_library_access());
drop policy if exists society_catalog_read_gate on public.library_books;
create policy society_catalog_read_gate on public.library_books as restrictive for select to authenticated using(public.society_library_access());
drop policy if exists society_catalog_insert_gate on public.library_books;
create policy society_catalog_insert_gate on public.library_books as restrictive for insert to authenticated with check(public.society_approved(auth.uid()));
drop policy if exists society_catalog_update_gate on public.library_books;
create policy society_catalog_update_gate on public.library_books as restrictive for update to authenticated using(public.society_approved(auth.uid())) with check(public.society_approved(auth.uid()));
drop policy if exists society_catalog_delete_gate on public.library_books;
create policy society_catalog_delete_gate on public.library_books as restrictive for delete to authenticated using(public.society_approved(auth.uid()));

drop policy if exists society_paused_reading_links on public.society_reading_tag_links;
create policy society_paused_reading_links on public.society_reading_tag_links for select to authenticated using(user_id=auth.uid() and public.society_library_access());
-- Paused accounts may read their own journal, but cannot publish reviews/quotes.
do $p$
declare t text;
begin
 foreach t in array array['library_journal_entries','library_quotes'] loop
  execute format('drop policy if exists society_paused_journal_read on public.%I',t);
  execute format('create policy society_paused_journal_read on public.%I for select to authenticated using(user_id=auth.uid() and public.society_library_access())',t);
  execute format('drop policy if exists society_journal_restricted_gate on public.%I',t);
  execute format('create policy society_journal_restricted_gate on public.%I as restrictive for select to authenticated using(public.society_approved(auth.uid()) or (user_id=auth.uid() and public.society_library_access()))',t);
  execute format('drop policy if exists society_journal_active_insert on public.%I',t);
  execute format('create policy society_journal_active_insert on public.%I as restrictive for insert to authenticated with check(public.society_approved(auth.uid()))',t);
  execute format('drop policy if exists society_journal_active_update on public.%I',t);
  execute format('create policy society_journal_active_update on public.%I as restrictive for update to authenticated using(public.society_approved(auth.uid())) with check(public.society_approved(auth.uid()))',t);
  execute format('drop policy if exists society_journal_active_delete on public.%I',t);
  execute format('create policy society_journal_active_delete on public.%I as restrictive for delete to authenticated using(public.society_approved(auth.uid()))',t);
 end loop;
end$p$;
-- Restrict direct activity table actions even if legacy owner-only policies omit membership.
do $p$
declare t text;
begin
 foreach t in array array['campus_bingo_marks','campus_alphabet_entries','campus_side_quest_completions','crown_enrollments','crown_submissions','society_team_messages','society_team_reactions','society_quest_responses','campus_activities','society_alphabet_rounds','campus_notifications','society_orders','society_ledger','campus_staff'] loop
  if to_regclass('public.'||t) is not null and exists(select 1 from pg_class where oid=to_regclass('public.'||t) and relrowsecurity) then
   execute format('drop policy if exists society_active_membership_gate on public.%I',t);
   execute format('create policy society_active_membership_gate on public.%I as restrictive for all to authenticated using(public.society_approved(auth.uid())) with check(public.society_approved(auth.uid()))',t);
  end if;
 end loop;
end$p$;
-- Update private tag assignment gate, retaining every ownership validation.
do $p$
declare src text;
begin
 src:=pg_get_functiondef('public.society_set_reading_tags(uuid,uuid,uuid[])'::regprocedure);
 if position('public.society_approved(u)' in src)>0 then execute replace(src,'public.society_approved(u)','public.society_library_access()');end if;
end$p$;

-- Placement desk: category and fixed values. Existing custom historical games keep
-- their saved awards. The old writer is now callable only from the validated wrapper.
alter table public.society_crown_games add column if not exists scoring_category text not null default 'major' check(scoring_category in ('major','mini'));
alter table public.society_crown_games add column if not exists activity_key text;
create unique index if not exists society_game_activity_key on public.society_crown_games(season_id,activity_key) where activity_key is not null;

create or replace function public.society_crown_game_save_v2(p_season uuid,p_game uuid,p_name text,p_date date,p_category text,p_placements jsonb,p_delete boolean default false)
returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid; current_game public.society_crown_games%rowtype; normalized jsonb;
begin
 if public.society_manage('crown') is distinct from true then raise exception 'Crown management permission required';end if;
 perform pg_advisory_xact_lock(hashtextextended('final:'||p_season,0));
 if p_game is not null then select * into current_game from public.society_crown_games where id=p_game and season_id=p_season for update;if not found then raise exception 'Game not found';end if;end if;
 if current_game.activity_key is not null and (p_delete or p_category<>current_game.scoring_category or p_name<>current_game.name or p_date is distinct from current_game.game_date) then raise exception 'Official Crown challenge details are fixed; edit placements only';end if;
 if not p_delete and exists(select 1 from public.society_crown_games g where g.season_id=p_season and g.activity_key is not null and lower(btrim(g.name))=lower(btrim(p_name)) and g.id is distinct from p_game) then raise exception 'Use the existing official challenge placement record';end if;
 if p_delete then return public.society_crown_game_save(p_season,p_game,p_name,p_date,'[]'::jsonb,true);end if;
 if p_category is null or p_category not in ('mini','major') or p_placements is null or jsonb_typeof(p_placements)<>'array' or jsonb_array_length(p_placements)>3 then raise exception 'Choose mini or major and up to three placements';end if;
 if exists(select 1 from jsonb_array_elements(p_placements) x where coalesce((x->>'place')::int,0) not between 1 and 3 or x->>'team_id' is null) then raise exception 'Choose valid first, second or third placements';end if;
 select coalesce(jsonb_agg(jsonb_build_object('team_id',x->>'team_id','place',(x->>'place')::int,'points',(4-(x->>'place')::int)*case p_category when 'major' then 100 else 50 end) order by (x->>'place')::int),'[]'::jsonb) into normalized from jsonb_array_elements(p_placements) x;
 result:=public.society_crown_game_save(p_season,p_game,p_name,p_date,normalized,false);
 update public.society_crown_games set scoring_category=p_category where id=result;
 return result;
end$$;
revoke all on function public.society_crown_game_save(uuid,uuid,text,date,jsonb,boolean) from public,anon,authenticated;
revoke all on function public.society_crown_game_save_v2(uuid,uuid,text,date,text,jsonb,boolean) from public,anon,authenticated;
grant execute on function public.society_crown_game_save_v2(uuid,uuid,text,date,text,jsonb,boolean) to authenticated;

-- January's existing private puzzles retain questions, answers and mission structure.
-- Preserve completed-stage evidence but stop automatic trial points at the ledger.
create or replace function public.society_crown_manual_trial_bonus()
returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.source_key like 'trial:%' then return null;end if;
 return new;
end$$;
drop trigger if exists society_manual_trial_bonus on public.society_crown_bonus;
create trigger society_manual_trial_bonus before insert on public.society_crown_bonus for each row execute function public.society_crown_manual_trial_bonus();
create or replace function public.society_crown_manual_trial_finish()
returns trigger language plpgsql security definer set search_path='' as $$
begin new.points:=0;return new;end$$;
drop trigger if exists society_manual_trial_finish on public.society_crown_trial_finishes;
create trigger society_manual_trial_finish before insert on public.society_crown_trial_finishes for each row execute function public.society_crown_manual_trial_finish();
revoke all on function public.society_crown_manual_trial_bonus(),public.society_crown_manual_trial_finish() from public,anon,authenticated;

-- Only adjust the requested upcoming January challenges; never rewrite a played trial.
update public.society_crown_trials t set opens_at=(s.starts_on+case t.trial_key when 'sigil' then 0 when 'relic' then 14 when 'oath' then 15 end)::timestamp at time zone 'America/Chicago'
from public.crown_seasons s where t.season_id=s.id and s.starts_on='2027-01-01'
 and t.trial_key in ('sigil','relic','oath') and not exists(select 1 from public.society_crown_trial_progress p where p.trial_id=t.id);

-- Register all four official activities in the same manual placement desk.
-- Do not reset previously assigned results when the migration is rerun.
do $p$
declare s record; a record; existing uuid;
begin
 for s in select id,starts_on from public.crown_seasons where starts_on='2027-01-01' loop
  for a in select * from (values ('sigil','The Sigil Cipher','mini',0),('tint','Tint & Tile','major',2),('relic','The Relic Hunt','mini',14),('oath','The Oathbound Odyssey','major',15)) v(key,name,category,offset_days) loop
   select id into existing from public.society_crown_games where season_id=s.id and activity_key=a.key limit 1;
   if existing is null then
    select id into existing from public.society_crown_games where season_id=s.id and activity_key is null and lower(btrim(name))=lower(a.name) order by created_at limit 1;
    if existing is null then insert into public.society_crown_games(season_id,name,game_date,scoring_category,activity_key) values(s.id,a.name,s.starts_on+a.offset_days,a.category,a.key);
    else update public.society_crown_games set activity_key=a.key,game_date=s.starts_on+a.offset_days,scoring_category=a.category where id=existing;end if;
   end if;
  end loop;
 end loop;
end$p$;

-- Tint & Tile: identical public prompts; every claim is private to its team.
create table if not exists public.society_tint_prompts (
 tile_no integer primary key check(tile_no between 1 and 16),name text not null,color text not null,hex text not null check(hex~'^#[0-9a-fA-F]{6}$')
);
insert into public.society_tint_prompts values
 (1,'Bloodmarked','Red','#a72b42'),(2,'Rosebound','Pink','#d77da5'),(3,'Arcane Majesty','Purple','#8052a2'),(4,'Sapphire Oath','Blue','#345b91'),
 (5,'Rootbound','Green','#447a4e'),(6,'Solar Sigil','Yellow','#d6b343'),(7,'Emberborn','Orange','#d77a38'),(8,'Ivory Veil','White','#eee5d6'),
 (9,'Shadowbound','Black','#25252c'),(10,'Ancestral Roots','Brown','#78503a'),(11,'Crimson Covenant','Burgundy','#79283e'),(12,'Celestial Aether','Light blue','#a8c5e3'),
 (13,'Mystic Reverie','Lavender','#b7a1d6'),(14,'Verdant Legacy','Sage','#a6b88c'),(15,'Merlin''s Tide','Teal','#347d80'),(16,'The Golden Oath','Gold','#b89a61')
on conflict(tile_no) do nothing;
create table if not exists public.society_tint_claims (
 game_id uuid not null references public.society_crown_games(id),
 team_id uuid not null references public.crown_teams(id),
 tile_no integer not null references public.society_tint_prompts(tile_no),
 user_id uuid not null references public.profiles(id),
 title text not null check(char_length(btrim(title)) between 1 and 250),
 author text not null check(char_length(btrim(author)) between 1 and 250),
 pages_read integer check(pages_read between 1 and 100000),
 completed_on date,cover_url text check(cover_url is null or (char_length(cover_url)<=2000 and cover_url~'^https://[^[:space:]]+$')),
 claimed_at timestamptz not null default clock_timestamp(),
 sealed_at timestamptz,
 primary key(game_id,team_id,tile_no),
 check(sealed_at is null or (pages_read is not null and completed_on is not null and cover_url is not null))
);
create unique index if not exists society_tint_unique_book on public.society_tint_claims(game_id,team_id,lower(regexp_replace(btrim(title),'[[:space:]]+',' ','g')),lower(regexp_replace(btrim(author),'[[:space:]]+',' ','g')));
alter table public.society_tint_prompts enable row level security;
alter table public.society_tint_claims enable row level security;
revoke all on public.society_tint_prompts,public.society_tint_claims from public,anon,authenticated;
create or replace function public.society_tint_state(p_season uuid,p_team uuid default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare g public.society_crown_games%rowtype; s public.crown_seasons%rowtype; opening timestamptz; closing timestamptz;
begin
 if p_team is null then
  if public.society_is_founder() is distinct from true then raise exception 'Founder preview only';end if;
 elsif public.society_trial_team_ok(p_season,p_team) is distinct from true then raise exception 'Team access required';end if;
 select * into g from public.society_crown_games where season_id=p_season and activity_key='tint';
 if not found then return null;end if;
 select * into s from public.crown_seasons where id=p_season;
 opening:=g.game_date::timestamp at time zone 'America/Chicago';closing:=(s.ends_on+1)::timestamp at time zone 'America/Chicago';
 return jsonb_build_object('id',g.id,'key','tint','title',g.name,'description','Fill sixteen enchanted tints with qualifying book covers together.','opens_at',opening,'closes_at',closing,'open_day',g.game_date,'end_day',s.ends_on,
 'active',s.status='active' and now()>=opening and now()<closing and not exists(select 1 from public.society_crown_finalized where season_id=s.id),
 'can_claim',p_team is not null and public.society_my_team(p_season)=p_team,
 'prompts',(select jsonb_agg(to_jsonb(p) order by p.tile_no) from public.society_tint_prompts p),
 'claims',coalesce((select jsonb_agg(jsonb_build_object('tile_no',c.tile_no,'user_id',c.user_id,'name',p.display_name,'title',c.title,'author',c.author,'pages_read',c.pages_read,'completed_on',c.completed_on,'cover_url',c.cover_url,'sealed_at',c.sealed_at) order by c.tile_no)
  from public.society_tint_claims c join public.profiles p on p.id=c.user_id where c.game_id=g.id and c.team_id=p_team),'[]'::jsonb));
end$$;

create or replace function public.society_tint_change(p_game uuid,p_team uuid,p_tile integer,p_action text,p_title text default null,p_author text default null,p_pages integer default null,p_completed date default null,p_cover text default null,p_attest boolean default false)
returns void language plpgsql security definer set search_path='' as $$
declare g public.society_crown_games%rowtype; s public.crown_seasons%rowtype; c public.society_tint_claims%rowtype; today date:=(clock_timestamp() at time zone 'America/Chicago')::date; cover text:=nullif(btrim(p_cover),''); u uuid:=auth.uid(); exists_claim boolean;
begin
 select * into g from public.society_crown_games where id=p_game and activity_key='tint';
 if not found or public.society_trial_team_ok(g.season_id,p_team) is distinct from true or public.society_my_team(g.season_id) is distinct from p_team then raise exception 'Assigned team membership required';end if;
 perform pg_advisory_xact_lock(hashtextextended('final:'||g.season_id,0));
 select * into s from public.crown_seasons where id=g.season_id for share;
 select * into g from public.society_crown_games where id=p_game for share;
 if s.status<>'active' or today not between g.game_date and s.ends_on or exists(select 1 from public.society_crown_finalized where season_id=s.id) then raise exception 'Tint & Tile is closed or has not unlocked yet';end if;
 perform pg_advisory_xact_lock(hashtextextended('tint:'||p_game||':'||p_team,0));
 if p_tile not between 1 and 16 or p_tile is null then raise exception 'Choose a valid tile';end if;
 select * into c from public.society_tint_claims where game_id=p_game and team_id=p_team and tile_no=p_tile for update;exists_claim:=found;
 if exists_claim and c.user_id<>u then raise exception 'This color is already claimed by a teammate';end if;
 if exists_claim and c.sealed_at is not null then raise exception 'Completed tiles cannot be changed';end if;
 if p_action='release' then
  if not exists_claim then raise exception 'No claim to release';end if;
  delete from public.society_tint_claims where game_id=p_game and team_id=p_team and tile_no=p_tile;return;
 end if;
 if p_action is null or p_action not in ('claim','save','complete') or (p_action='claim' and exists_claim) or (p_action<>'claim' and not exists_claim) then raise exception 'Refresh this tile before changing it';end if;
 if coalesce(char_length(btrim(p_title)),0) not between 1 and 250 or coalesce(char_length(btrim(p_author)),0) not between 1 and 250 then raise exception 'Enter the book title and author';end if;
 if p_pages is not null and p_pages not between 1 and 100000 then raise exception 'Enter valid pages read';end if;
 if p_completed is not null and (p_completed<g.game_date or p_completed>least(today,s.ends_on)) then raise exception 'The book must be completed during this challenge';end if;
 if cover is not null and (char_length(cover)>2000 or cover!~'^https://[^[:space:]]+$') then raise exception 'Use a valid HTTPS cover image URL';end if;
 if p_action='complete' and (p_pages is null or p_completed is null or cover is null or p_attest is distinct from true) then raise exception 'Complete every detail and confirm that at least half the cover matches the tile';end if;
 begin
  insert into public.society_tint_claims(game_id,team_id,tile_no,user_id,title,author,pages_read,completed_on,cover_url,sealed_at)
  values(p_game,p_team,p_tile,u,btrim(p_title),btrim(p_author),p_pages,p_completed,cover,case when p_action='complete' then clock_timestamp() end)
  on conflict(game_id,team_id,tile_no) do update set title=excluded.title,author=excluded.author,pages_read=excluded.pages_read,completed_on=excluded.completed_on,cover_url=excluded.cover_url,sealed_at=excluded.sealed_at;
 exception when unique_violation then raise exception 'This book is already claimed or completed on your team’s board';end;
 -- No score change here. Staff assign all placements in the placement desk.
end$$;
revoke all on function public.society_tint_state(uuid,uuid),public.society_tint_change(uuid,uuid,integer,text,text,text,integer,date,text,boolean) from public,anon,authenticated;
grant execute on function public.society_tint_state(uuid,uuid),public.society_tint_change(uuid,uuid,integer,text,text,text,integer,date,text,boolean) to authenticated;

-- Staff can compare actual challenge progress before allocating placements.
create or replace function public.society_crown_activity_progress(p_season uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if public.society_manage('crown') is distinct from true then raise exception 'Crown management required';end if;
 return coalesce((select jsonb_agg(to_jsonb(x) order by x.activity_key,x.team_name) from (
  select g.activity_key,t.id as team_id,t.name as team_name,
   case when g.activity_key='tint' then (select count(*) from public.society_tint_claims c where c.game_id=g.id and c.team_id=t.id and c.sealed_at is not null)
    else (select count(*) from public.society_crown_trial_progress p join public.society_crown_trials tr on tr.id=p.trial_id where tr.season_id=p_season and tr.trial_key=g.activity_key and p.team_id=t.id) end as completed,
   case when g.activity_key='tint' then 16 else (select count(*) from public.society_crown_trial_stages st join public.society_crown_trials tr on tr.id=st.trial_id where tr.season_id=p_season and tr.trial_key=g.activity_key) end as total,
   case when g.activity_key='tint' then (select case when count(*)=16 then max(c.sealed_at) end from public.society_tint_claims c where c.game_id=g.id and c.team_id=t.id and c.sealed_at is not null)
    else (select f.finished_at from public.society_crown_trial_finishes f join public.society_crown_trials tr on tr.id=f.trial_id where tr.season_id=p_season and tr.trial_key=g.activity_key and f.team_id=t.id) end as completed_at
  from public.society_crown_games g join public.crown_teams t on t.season_id=g.season_id where g.season_id=p_season and g.activity_key is not null
 ) x),'[]'::jsonb);
end$$;
revoke all on function public.society_crown_activity_progress(uuid) from public,anon,authenticated;
grant execute on function public.society_crown_activity_progress(uuid) to authenticated;

-- Native HQ communications list. All staff may see unpublished notices but
-- regular members may not use this endpoint.
create or replace function public.society_hq_communications_list(p_search text default '',p_status text default 'all',p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if public.society_manage('communications') is distinct from true then raise exception 'Active staff access required';end if;
 return coalesce((select jsonb_agg(to_jsonb(q) order by q.created_at desc,q.id) from
  (select id,title,message,publication_status,scheduled_for,published_at,created_at,archived_at
   from public.campus_announcements where society_deleted_at is null
   and (p_status='all' or publication_status::text=p_status)
   and strpos(lower(coalesce(title,'')||' '||coalesce(message,'')),lower(btrim(coalesce(p_search,''))))>0
   order by created_at desc,id limit 30 offset greatest(coalesce(p_offset,0),0)) q),'[]'::jsonb);
end$$;
revoke all on function public.society_hq_communications_list(text,text,integer) from public,anon,authenticated;
grant execute on function public.society_hq_communications_list(text,text,integer) to authenticated;

-- Preserve the installed PRIVATE puzzle and Odyssey implementation. Wrap only
-- the public API results so a completed stage cannot claim automatic points or
-- reveal an unofficial placement, even if an old private implementation returns it.
do $p$
begin
 if to_regprocedure('public.society_crown_trial_submit_internal(uuid,uuid,integer,text)') is null then
  alter function public.society_crown_trial_submit(uuid,uuid,integer,text) rename to society_crown_trial_submit_internal;
 end if;
 if to_regprocedure('public.society_crown_trial_state_internal(uuid,uuid)') is null then
  alter function public.society_crown_trial_state(uuid,uuid) rename to society_crown_trial_state_internal;
 end if;
end$p$;
create or replace function public.society_crown_trial_submit(p_trial uuid,p_team uuid,p_stage integer,p_answer text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 result:=public.society_crown_trial_submit_internal(p_trial,p_team,p_stage,p_answer);
 if p_stage=7 and result->>'ok'='true' then return (result-'place'-'points')||jsonb_build_object('message','Challenge complete! HQ will assign official placements.');end if;
 return result;
end$$;
create or replace function public.society_crown_trial_state(p_season uuid,p_team uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 result:=public.society_crown_trial_state_internal(p_season,p_team);
 return coalesce((select jsonb_agg(case when x->'finish' is not null and x->'finish'<>'null'::jsonb then jsonb_set(x,'{finish}',jsonb_build_object('finished_at',x->'finish'->'finished_at')) else x end order by ordinal)
 from jsonb_array_elements(result) with ordinality items(x,ordinal)),'[]'::jsonb);
end$$;
revoke all on function public.society_crown_trial_submit_internal(uuid,uuid,integer,text),public.society_crown_trial_state_internal(uuid,uuid),public.society_crown_trial_submit(uuid,uuid,integer,text),public.society_crown_trial_state(uuid,uuid) from public,anon,authenticated;
grant execute on function public.society_crown_trial_submit(uuid,uuid,integer,text),public.society_crown_trial_state(uuid,uuid) to authenticated;

-- Disallow direct profile status manipulation by client roles, while preserving
-- database-owned application approval functions and staff/security-definer RPCs.
create or replace function public.society_membership_protect_status()
returns trigger language plpgsql set search_path='' as $$
begin
 if current_user in ('anon','authenticated') and new.membership_status is distinct from old.membership_status then raise exception 'Membership changes require HQ approval';end if;
 return new;
end$$;
drop trigger if exists society_membership_protect_status on public.profiles;
create trigger society_membership_protect_status before update of membership_status on public.profiles for each row execute function public.society_membership_protect_status();
revoke all on function public.society_membership_protect_status() from public,anon,authenticated;

notify pgrst,'reload schema';
commit;
select 'Membership & Induction' as item,'Staff-only restrictions and audit; data retained' as result
union all select 'Crown placement desk','Manual mini and major scoring installed'
union all select 'Tint & Tile','16 shared prompts; team-private claims'
union all select t.title,to_char(t.opens_at at time zone 'America/Chicago','YYYY-MM-DD HH24:MI')||' CT · closes with Crown' from public.society_crown_trials t join public.crown_seasons s on s.id=t.season_id where s.starts_on='2027-01-01'
union all select 'Tint & Tile',g.game_date::text||' 00:00 CT · closes with Crown' from public.society_crown_games g join public.crown_seasons s on s.id=g.season_id where s.starts_on='2027-01-01' and g.activity_key='tint';
