-- Apply after 20270106_enchanted_trials.sql. No existing logins or activity IDs are changed.
begin;
do $$begin
 if to_regclass('public.society_quest_responses') is null then raise exception 'Install Enchanted Trials first';end if;
end$$;
alter table public.campus_alphabet_entries add column if not exists completed_at timestamptz;
-- Legacy claims had no separate completion phase. Preserve old historical claims
-- and already completed rounds rather than reopening them or charging rewards back.
update public.campus_alphabet_entries e set completed_at=e.created_at
where e.completed_at is null and
 (exists(select 1 from public.campus_activities a where a.id=e.activity_id and (a.starts_at is null or a.starts_at<('2027-01-01'::timestamp at time zone 'America/Chicago')))
 or exists(select 1 from public.society_alphabet_rounds r where r.activity_id=e.activity_id and r.completed_at is not null));

create or replace function public.society_reserve_alphabet_letter() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if exists(select 1 from public.campus_activities a where a.id=new.activity_id and a.starts_at>=('2027-01-01'::timestamp at time zone 'America/Chicago')) then
  -- A reservation cannot self-award a completed timestamp through a direct insert.
  new.completed_at:=null;
  if exists(select 1 from public.society_alphabet_rounds r where r.activity_id=new.activity_id and r.completed_at is not null) then raise exception 'This round is already complete';end if;
 end if;
 return new;
end$$;
drop trigger if exists society_reserve_alphabet_letter on public.campus_alphabet_entries;
create trigger society_reserve_alphabet_letter before insert on public.campus_alphabet_entries for each row execute function public.society_reserve_alphabet_letter();

-- Members may release unfinished reservations; completed entries remain locked,
-- preserving the earned reward and finalized snapshots. Existing HQ correction
-- permissions continue to apply, and maintenance/cascade deletes remain possible.
create or replace function public.society_alphabet_release_check() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if old.completed_at is not null and auth.uid() is not null and not coalesce(public.society_manage('activities'),false)
 then raise exception 'Completed letters are locked; contact HQ for corrections';end if;
 return old;
end$$;
drop trigger if exists society_alphabet_release_check on public.campus_alphabet_entries;
create trigger society_alphabet_release_check before delete on public.campus_alphabet_entries for each row execute function public.society_alphabet_release_check();

create or replace function public.society_alphabet_reward() returns trigger language plpgsql security definer set search_path='' as $$
declare r public.society_alphabet_rounds%rowtype; a public.campus_activities%rowtype; n integer; next_id uuid; snap jsonb; u uuid;
begin
 if new.completed_at is null or (tg_op='UPDATE' and old.completed_at is not null) or upper(new.letter)!~'^[A-Z]$' or not public.society_activity_open(new.activity_id,'alphabet_rush') or not public.society_approved(new.member_id) then return new;end if;
 perform pg_advisory_xact_lock(hashtextextended(new.activity_id::text,0));
 if not public.society_activity_open(new.activity_id,'alphabet_rush') then return new;end if;
 insert into public.society_alphabet_rounds(root_id,round_no,activity_id) values(new.activity_id,1,new.activity_id) on conflict(activity_id) do nothing;
 select * into r from public.society_alphabet_rounds where activity_id=new.activity_id for update;
 if r.completed_at is not null then return new;end if;
 select count(distinct upper(letter)) into n from public.campus_alphabet_entries where activity_id=new.activity_id and completed_at is not null and upper(letter)~'^[A-Z]$';
 -- Award only upon completing the reserved book, once per member, letter and round; HQ can correct abused awards.
 perform public.society_award_rule(new.member_id,'alphabet',new.activity_id||':'||upper(new.letter));
 if n<>26 then return new;end if;
 select jsonb_agg(jsonb_build_object('letter',upper(e.letter),'book_title',e.book_title,'book_author',e.book_author,'claimed_by',coalesce(p.display_name,'Bestie'),'completed_at',e.completed_at) order by upper(e.letter)) into snap from public.campus_alphabet_entries e left join public.profiles p on p.id=e.member_id where e.activity_id=new.activity_id and e.completed_at is not null and upper(e.letter)~'^[A-Z]$';
 update public.society_alphabet_rounds set completed_at=now(),board_snapshot=snap where activity_id=new.activity_id;
 for u in select distinct member_id from public.campus_alphabet_entries where activity_id=new.activity_id and completed_at is not null and upper(letter)~'^[A-Z]$' order by member_id loop
  perform public.society_grant_crest(u,'alphabet-'||r.round_no,case r.round_no when 1 then 'Letter Adept' when 2 then 'Letter Virtuoso' else 'Alphabet Ascendant' end,new.activity_id::text);
 end loop;
 select * into a from public.campus_activities where id=new.activity_id;
 update public.campus_activities set status='archived',is_active=false where id=new.activity_id;
 if r.round_no<3 then
  insert into public.campus_activities(activity_key,title,slug,activity_type,description,format,template_id,template_config,eligibility,status,starts_at,ends_at,publish_at,is_active,created_by,updated_by,instructions)
  values('society-rush-'||r.root_id||'-'||(r.round_no+1),regexp_replace(a.title,' · Round [123]$','')||' · Round '||(r.round_no+1),'society-rush-'||r.root_id||'-'||(r.round_no+1),a.activity_type,a.description,a.format,a.template_id,a.template_config,a.eligibility,'published',a.starts_at,a.ends_at,a.publish_at,true,a.created_by,a.updated_by,a.instructions) returning id into next_id;
  insert into public.society_alphabet_rounds(root_id,round_no,activity_id) values(r.root_id,r.round_no+1,next_id);
 end if;
 return new;
end$$;
drop trigger if exists society_alphabet_reward_trigger on public.campus_alphabet_entries;
create trigger society_alphabet_reward_trigger after update of completed_at on public.campus_alphabet_entries for each row execute function public.society_alphabet_reward();
-- Ensure the room exists even when the board was created manually outside the native editor.
create or replace function public.society_complete_alphabet_letter(p_entry uuid) returns boolean language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid(); aid uuid; r public.campus_alphabet_entries%rowtype;
begin
 if not public.society_approved(uid) then raise exception 'Approved membership required';end if;
 select activity_id into aid from public.campus_alphabet_entries where id=p_entry and member_id=uid;
 if not found then raise exception 'You can complete only your own reservation';end if;
 perform pg_advisory_xact_lock(hashtextextended(aid::text,0));
 select * into r from public.campus_alphabet_entries where id=p_entry and member_id=uid for update;
 if not found then raise exception 'This reservation no longer exists';end if;
 if r.completed_at is not null then return false;end if;
 if not public.society_activity_open(aid,'alphabet_rush') or not public.can_play_campus_alphabet(aid) then raise exception 'This round is not open';end if;
 if exists(select 1 from public.society_alphabet_rounds where activity_id=aid and completed_at is not null) then raise exception 'This round is already completed';end if;
 update public.campus_alphabet_entries set completed_at=now() where id=p_entry;
 return true;
end$$;
revoke all on function public.society_reserve_alphabet_letter(),public.society_alphabet_release_check(),public.society_complete_alphabet_letter(uuid) from public,anon,authenticated;
-- The original RLS has no member UPDATE policy. Route completion through the
-- owner-checked RPC, and deny any direct updates even if a stale grant exists.
revoke update on public.campus_alphabet_entries from anon,authenticated;
grant execute on function public.society_complete_alphabet_letter(uuid) to authenticated;

update public.campus_activities a set template_config=jsonb_set(coalesce(a.template_config,'{}'::jsonb),'{instructions}',to_jsonb('Reserve an open letter with a matching book title and author. Ignore A, An and The at the beginning. After you finish the book, return to mark your own reserved letter completed. Only completed books count toward the round; all 26 must be completed before the next board opens. Maximum three rounds.'::text),true)
from public.campus_activity_templates t where a.template_id=t.id and t.template_key='alphabet_rush' and a.starts_at>=('2027-01-01'::timestamp at time zone 'America/Chicago') and a.status in('draft','scheduled','published');

-- Future unstarted drafts follow the agreed types. Do not reinterpret any
-- existing active or completed community board, or erase personal progress.
update public.campus_activities a set template_config=jsonb_set(coalesce(a.template_config,'{}'::jsonb),'{mode}','"personal"'::jsonb,true)
from public.campus_activity_templates t where a.template_id=t.id and t.template_key='reading_bingo'
and a.starts_at>=('2027-01-01'::timestamp at time zone 'America/Chicago') and a.status in('draft','scheduled')
and not exists(select 1 from public.campus_bingo_marks where activity_id=a.id);
update public.campus_activities a set template_config=jsonb_set(coalesce(a.template_config,'{}'::jsonb),'{participation_mode}','"individual"'::jsonb,true)
from public.campus_activity_templates t where a.template_id=t.id and t.template_key='side_quest'
and a.starts_at>=('2027-01-01'::timestamp at time zone 'America/Chicago') and a.status in('draft','scheduled')
and not exists(select 1 from public.campus_side_quest_completions where activity_id=a.id)
and not exists(select 1 from public.campus_side_quest_diaries where activity_id=a.id)
and not exists(select 1 from public.society_quest_responses where activity_id=a.id);

-- Read-only staff preview: draft, scheduled, active and archived template boards.
-- Playing still uses the existing per-activity time and owner checks.
drop policy if exists society_hq_preview_trials on public.campus_activities;
create policy society_hq_preview_trials on public.campus_activities for select to authenticated using(
 public.society_approved(auth.uid()) and public.is_campus_staff() and
 exists(select 1 from public.campus_activity_templates t where t.id=template_id and t.template_key in('reading_bingo','alphabet_rush','side_quest')));
drop policy if exists society_hq_preview_rounds on public.society_alphabet_rounds;
create policy society_hq_preview_rounds on public.society_alphabet_rounds for select to authenticated using(public.society_approved(auth.uid()) and public.is_campus_staff());

create or replace function public.society_save_month_activity(p_month date,p_kind text,p_title text,p_description text,p_config jsonb,p_schedule boolean) returns uuid language plpgsql security definer set search_path='' as $$
begin
 if not coalesce(public.society_manage('activities'),false) then raise exception 'Activity management permission required';end if;
 if p_kind='reading_bingo' then p_config:=jsonb_set(p_config,'{mode}','"personal"'::jsonb,true);
 elsif p_kind='side_quest' then p_config:=jsonb_set(p_config,'{participation_mode}','"individual"'::jsonb,true);end if;
 return public.society_write_month_activity(p_month,p_kind,p_title,p_description,p_config,p_schedule);
end$$;

create or replace function public.society_prepare_month(p_month date,p_bingo uuid,p_alphabet uuid,p_quest uuid,p_publish boolean default false) returns jsonb language plpgsql security definer set search_path='' as $$
declare src public.campus_activities%rowtype; k text; v uuid; new_id uuid; label text; start_at timestamptz; end_at timestamptz; result jsonb:='[]'::jsonb;
begin
 if not public.society_manage('activities') then raise exception 'Not authorized';end if;
 if p_month is null or extract(day from p_month)<>1 or p_month<'2027-01-01' or p_month<date_trunc('month',now() at time zone 'America/Chicago')::date then raise exception 'Choose a month in 2027 or later';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-month:'||p_month,0));
 start_at:=p_month::timestamp at time zone 'America/Chicago';
 end_at:=((p_month+interval '1 month')::timestamp at time zone 'America/Chicago')-interval '1 microsecond';
 for k,v,label in select * from (values ('reading_bingo',p_bingo,'Monthly Bingo'),('alphabet_rush',p_alphabet,'Alphabet Rush'),('side_quest',p_quest,'Side Quest')) x(k,v,label) loop
  select a.* into src from public.campus_activities a join public.campus_activity_templates t on t.id=a.template_id where a.id=v and t.template_key=k and t.is_active and a.format='template';
  if not found then raise exception 'Select a valid source for %',label;end if;
  if exists(select 1 from public.campus_activities a where a.template_id=src.template_id and a.starts_at>=start_at and a.starts_at<=end_at and a.status<>'archived') then raise exception '% already has a record for this month. Edit the existing record in HQ.',label;end if;
  insert into public.campus_activities(activity_key,title,slug,activity_type,description,format,template_id,template_config,eligibility,status,starts_at,ends_at,publish_at,is_active,created_by,updated_by,instructions)
  values('society-'||k||'-'||to_char(p_month,'YYYY-MM'),to_char(p_month,'FMMonth')||' '||label,'society-'||k||'-'||to_char(p_month,'YYYY-MM'),src.activity_type,src.description,'template',src.template_id,case when k='reading_bingo' then jsonb_set(src.template_config,'{mode}','"personal"'::jsonb,true) when k='side_quest' then jsonb_set(src.template_config,'{participation_mode}','"individual"'::jsonb,true) when k='alphabet_rush' then jsonb_set(src.template_config,'{instructions}',to_jsonb('Reserve an open letter with a matching title and author. Ignore A, An and The. After finishing the book, mark it completed. All 26 must be completed before another round opens.'::text),true) else src.template_config end,'all_besties',case when not coalesce(p_publish,false) then 'draft' when start_at>now() then 'scheduled' else 'published' end,start_at,end_at,start_at,(coalesce(p_publish,false) and start_at<=now()),auth.uid(),auth.uid(),src.instructions)
  returning id into new_id;
  if k='alphabet_rush' then insert into public.society_alphabet_rounds(root_id,round_no,activity_id) values(new_id,1,new_id);end if;
  result:=result||jsonb_build_array(jsonb_build_object('id',new_id,'title',label));
 end loop;
 return result;
end$$;

-- Social provider switches are intentionally OFF until the provider is configured
-- and tested in Supabase. These are only public UI flags; no client secrets are stored.
create table if not exists public.society_oauth_options(
 provider text primary key check(provider in('facebook','discord')),
 enabled boolean not null default false
);
insert into public.society_oauth_options(provider) values('facebook'),('discord') on conflict do nothing;
alter table public.society_oauth_options enable row level security;
revoke all on public.society_oauth_options from public,anon,authenticated;
grant select on public.society_oauth_options to anon,authenticated;
drop policy if exists society_oauth_read on public.society_oauth_options;
create policy society_oauth_read on public.society_oauth_options for select to anon,authenticated using(true);
create or replace function public.society_set_oauth_option(p_provider text,p_enabled boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_is_founder() then raise exception 'Founder permission required';end if;
 if p_provider not in('facebook','discord') or p_enabled is null then raise exception 'Invalid provider';end if;
 update public.society_oauth_options set enabled=p_enabled where provider=p_provider;
end$$;
revoke all on function public.society_set_oauth_option(text,boolean) from public,anon,authenticated;
grant execute on function public.society_set_oauth_option(text,boolean) to authenticated;
commit;
select provider,enabled as website_sign_in_enabled from public.society_oauth_options order by provider;
