-- Monthly rollover and announcement day, apply after 20270104_crown_society.sql.
-- No accounts, teams, old logs, balances, calendar events, or historic reports are removed.
begin;
do $$begin
 if to_regclass('public.society_crown_agreements') is null then raise exception 'Install the Crown Society migration first';end if;
end$$;
-- Correct existing future/unopened monthly seasons that used the old last-day end date.
-- Completed or active history is not rewritten.
update public.crown_seasons s
set ends_on=(s.starts_on+interval '1 month - 2 days')::date
where s.starts_on>='2027-01-01' and s.status='upcoming' and extract(day from s.starts_on)=1
 and s.ends_on=(s.starts_on+interval '1 month - 1 day')::date
 and not exists(select 1 from public.crown_submissions b where b.season_id=s.id);

-- The next season may be created in advance. Its roster, logs, scores and reports
-- are scoped to its own season ID; no destructive resets or reusing participant records.
create or replace function public.society_create_monthly_crown(p_month date,p_name text,p_teams text[]) returns uuid language plpgsql security definer set search_path='' as $$
declare season uuid; team text; end_date date:= (p_month+interval '1 month - 2 days')::date;
begin
 if not public.society_manage('crown') then raise exception 'Not authorized';end if;
 if p_month is null or p_month<'2027-01-01' or p_month<date_trunc('month',now() at time zone 'America/Chicago')::date or extract(day from p_month)<>1 or coalesce(length(trim(p_name)),0) not between 1 and 100 or coalesce(cardinality(p_teams),0) not between 2 and 8 or (extract(month from p_month)=1 and p_month='2027-01-01' and cardinality(p_teams)<>3) or (select count(distinct lower(trim(t))) from unnest(p_teams) t)<>cardinality(p_teams) or exists(select 1 from unnest(p_teams) t where t is null or length(trim(t)) not between 1 and 80) then raise exception 'Choose a valid month and distinct team names; January 2027 requires three teams';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-crown-seasons',0));
 if exists(select 1 from public.crown_seasons s where (s.starts_on<=end_date and s.ends_on>=p_month) or lower(s.name)=lower(trim(p_name))) then raise exception 'A season already overlaps this month or has that name';end if;
 insert into public.crown_seasons(name,starts_on,ends_on,status) values(trim(p_name),p_month,end_date,'upcoming') returning id into season;
 foreach team in array p_teams loop insert into public.crown_teams(season_id,name,emoji) values(season,trim(team),'♛');end loop;
 return season;
end$$;

-- A future prepared activity is scheduled, not published before its opening time.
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
  values('society-'||k||'-'||to_char(p_month,'YYYY-MM'),to_char(p_month,'FMMonth')||' '||label,'society-'||k||'-'||to_char(p_month,'YYYY-MM'),src.activity_type,src.description,'template',src.template_id,src.template_config,'all_besties',case when not coalesce(p_publish,false) then 'draft' when start_at>now() then 'scheduled' else 'published' end,start_at,end_at,start_at,(coalesce(p_publish,false) and start_at<=now()),auth.uid(),auth.uid(),src.instructions)
  returning id into new_id;
  if k='alphabet_rush' then insert into public.society_alphabet_rounds(root_id,round_no,activity_id) values(new_id,1,new_id);end if;
  result:=result||jsonb_build_array(jsonb_build_object('id',new_id,'title',label));
 end loop;
 return result;
end$$;

-- Shared readiness check used only within the privileged scheduling/HQ functions.
create or replace function public.society_crown_ready(p_season uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.crown_seasons s where s.id=p_season
   and s.starts_on>='2027-01-01'
   and extract(day from s.starts_on)=1
   and s.ends_on=(s.starts_on+interval '1 month - 2 days')::date
   and (select count(*) from public.crown_teams t where t.season_id=s.id)>=2
   and (s.starts_on<>'2027-01-01' or (select count(*) from public.crown_teams t where t.season_id=s.id)=3)
   and not exists(select 1 from public.crown_teams t where t.season_id=s.id and not exists(
     select 1 from public.society_crown_captains c join public.crown_enrollments e
       on e.season_id=c.season_id and e.team_id=c.team_id and e.user_id=c.user_id and e.status='approved'
     where c.season_id=s.id and c.team_id=t.id and public.society_approved(c.user_id))))
$$;

create or replace function public.society_crown_lifecycle(p_season uuid,p_action text) returns void
language plpgsql security definer set search_path='' as $$
declare s public.crown_seasons%rowtype; today date:=(now() at time zone 'America/Chicago')::date;
begin
 if not coalesce(public.society_manage('crown'),false) then raise exception 'Not authorized';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-crown-seasons',0));
 select * into s from public.crown_seasons where id=p_season and starts_on>='2027-01-01' for update;
 if not found then raise exception 'New season not found';end if;
 if p_action='active' and s.status='upcoming' and today between s.starts_on and s.ends_on and not exists(select 1 from public.crown_seasons where starts_on>='2027-01-01' and status='active' and id<>p_season) then
  if not public.society_crown_ready(p_season) then raise exception 'Check the monthly dates, team count and at least one approved leader per team before activation';end if;
  update public.crown_seasons set status='active' where id=p_season;
 elsif p_action='completed' and s.status='active' and today>s.ends_on then
  update public.crown_seasons set status='completed' where id=p_season;
 elsif (p_action='active' and s.status='active') or (p_action='completed' and s.status='completed') then return;
 else raise exception 'Season lifecycle action unavailable for this date/status';end if;
end$$;

-- The Central midnight check closes the current competition
-- on its gifting/announcement day and opens a fully prepared new month.
-- Never auto-finalize winners, award rewards, or assign gifting partners.
create or replace function public.society_roll_monthly_crown() returns void
language plpgsql security definer set search_path='' as $$
declare today date:=(now() at time zone 'America/Chicago')::date; month_start date:=date_trunc('month',now() at time zone 'America/Chicago')::date; chosen uuid; n integer;
begin
 if today<'2027-01-01' then return;end if;
 if not pg_try_advisory_xact_lock(hashtextextended('society-crown-seasons',0)) then return;end if;
 update public.crown_seasons set status='completed'
 where starts_on>='2027-01-01' and status='active' and ends_on<today;
 if exists(select 1 from public.crown_seasons where starts_on>='2027-01-01' and status='active') then return;end if;
 select count(*) into n from public.crown_seasons where starts_on=month_start and status='upcoming' and today<=ends_on;
 if n<>1 then return;end if;
 select id into chosen from public.crown_seasons where starts_on=month_start and status='upcoming' and today<=ends_on for update;
 if public.society_crown_ready(chosen) then update public.crown_seasons set status='active' where id=chosen and status='upcoming';end if;
end$$;

-- Private singleton-per-month receipt. A successful transaction sends each
-- approved Bestie one notice, and retrying the job never duplicates it.
create table if not exists public.society_monthly_activity_openings(
 edition_month date primary key,
 opened_at timestamptz not null default now(),
 notified_members integer not null default 0
);
alter table public.society_monthly_activity_openings enable row level security;
revoke all on public.society_monthly_activity_openings from public,anon,authenticated;
create or replace function public.society_open_monthly_activities() returns void
language plpgsql security definer set search_path='' as $$
declare month_start date:=date_trunc('month',now() at time zone 'America/Chicago')::date;
 start_at timestamptz:=month_start::timestamp at time zone 'America/Chicago';
 next_at timestamptz:=(month_start+interval '1 month')::timestamp at time zone 'America/Chicago';
 n integer; receipt date;
begin
 if month_start<'2027-01-01' then return;end if;
 if not pg_try_advisory_xact_lock(hashtextextended('society-month:'||month_start,0)) then return;end if;
 -- Only prepared, due, all-Besties templates in the current month are published.
 update public.campus_activities a set status='published',is_active=true
 from public.campus_activity_templates t
 where a.template_id=t.id and t.template_key in('reading_bingo','alphabet_rush','side_quest')
 and t.is_active and a.format='template' and a.eligibility='all_besties' and a.status='scheduled'
 and a.starts_at>=start_at and a.starts_at<next_at and a.starts_at<=now() and a.ends_at>=now()
 and a.publish_at is not null and a.publish_at<=now();
 -- Do not claim ALL activities are open until Bingo, Rush and Side Quest really are open.
 if exists(select 1 from public.society_monthly_activity_openings where edition_month=month_start) then return;end if;
 select count(distinct t.template_key) into n
 from public.campus_activities a join public.campus_activity_templates t on t.id=a.template_id
 where t.template_key in('reading_bingo','alphabet_rush','side_quest') and t.is_active
 and a.format='template' and a.eligibility='all_besties' and a.status='published'
 and a.starts_at>=start_at and a.starts_at<next_at and now() between a.starts_at and a.ends_at
 and (a.publish_at is null or a.publish_at<=now());
 if n<>3 then return;end if;
 insert into public.society_monthly_activity_openings(edition_month) values(month_start) on conflict do nothing returning edition_month into receipt;
 if receipt is null then return;end if;
 insert into public.campus_notifications(user_id,title,message,notification_type)
 select p.id,to_char(month_start,'FMMonth')||' activities are open!',
 'A new literary world awaits, Besties! Monthly Bingo, Alphabet Rush and Side Quests are now open in the Enchanted Quarters. Let the magic begin!','general'
 from public.profiles p where p.membership_status='approved';
 get diagnostics n=row_count;
 update public.society_monthly_activity_openings set notified_members=n where edition_month=month_start;
end$$;

-- No member may call the internal scheduler or readiness functions.
revoke all on function public.society_crown_ready(uuid),public.society_roll_monthly_crown(),public.society_open_monthly_activities() from public,anon,authenticated;
-- Existing pg_cron was verified by the earlier database migration. The functions
-- calculate Central dates themselves, including DST and February/leap years.
select cron.schedule('bestie-society-monthly-crown','*/5 * * * *','select public.society_roll_monthly_crown()');
select cron.schedule('bestie-society-monthly-activities','*/5 * * * *','select public.society_open_monthly_activities()');
commit;
select name as season_name,status,starts_on as reading_opens,ends_on as reading_closes,
 ends_on+1 as announcements_and_gifting
from public.crown_seasons where starts_on>='2027-01-01' order by starts_on;
