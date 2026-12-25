-- B&B: scheduled score reveals and the final Vault launch preparation.
-- Install before the first reveal on January 8. No existing accounts, logs,
-- team assignments, wallet balances, orders, reports or calendar events are modified.
begin;

alter table public.society_crown_reports add column if not exists cutoff_at timestamptz;

-- Private score-only journal. Record deltas at the time they occur, including
-- corrections, voids and bonus replacements. This lets the scheduler recover an
-- exact cutoff snapshot without counting pages entered afterwards.
create table if not exists public.society_crown_reveal_events (
 id bigint generated always as identity primary key,
 season_id uuid not null, team_id uuid not null,
 happened_at timestamptz not null,
 pages_delta bigint not null default 0, bonus_delta bigint not null default 0
);
create index if not exists society_crown_reveal_events_cutoff on public.society_crown_reveal_events(season_id,happened_at,team_id);
create table if not exists public.society_crown_reveal_tracking (
 singleton boolean primary key default true check(singleton),
 installed_at timestamptz not null
);
alter table public.society_crown_reveal_events enable row level security;
alter table public.society_crown_reveal_tracking enable row level security;
revoke all on public.society_crown_reveal_events,public.society_crown_reveal_tracking from public,anon,authenticated;

-- Freeze writes briefly during initialization so no score changes go untracked.
lock table public.crown_submissions,public.society_crown_bonus in share row exclusive mode;
do $init$
declare t timestamptz:=clock_timestamp();
begin
 insert into public.society_crown_reveal_tracking(singleton,installed_at) values(true,t) on conflict do nothing;
 if not found then return;end if;
 insert into public.society_crown_reveal_events(season_id,team_id,happened_at,pages_delta)
 select l.season_id,l.team_id,t,sum(l.pages_read)
 from public.crown_submissions l join public.crown_seasons s on s.id=l.season_id
 where s.starts_on>='2027-01-01' and l.status='eligible' and l.team_id is not null
 group by l.season_id,l.team_id;
 insert into public.society_crown_reveal_events(season_id,team_id,happened_at,bonus_delta)
 select b.season_id,b.team_id,t,sum(b.points)
 from public.society_crown_bonus b join public.crown_seasons s on s.id=b.season_id
 where s.starts_on>='2027-01-01' group by b.season_id,b.team_id;
end;
$init$;

create or replace function public.society_capture_crown_reveal_delta()
returns trigger language plpgsql security definer set search_path='' as $fn$
declare row_data jsonb; direction integer; t timestamptz:=clock_timestamp();
 uid_season uuid; uid_team uuid; pages bigint; bonus bigint;
begin
 -- Undo the old contribution, then add the new one. Equal old/new values cancel.
 for direction in -1..1 loop
  if direction=-1 and tg_op in ('UPDATE','DELETE') then row_data:=to_jsonb(old);
  elsif direction=1 and tg_op in ('INSERT','UPDATE') then row_data:=to_jsonb(new);
  else continue;end if;
  uid_season:=(row_data->>'season_id')::uuid;
  uid_team:=(row_data->>'team_id')::uuid;
  if uid_team is null or not exists(select 1 from public.crown_seasons s where s.id=uid_season and s.starts_on>='2027-01-01') then continue;end if;
  pages:=0;bonus:=0;
  if tg_table_name='crown_submissions' and row_data->>'status'='eligible' then
   pages:=direction*coalesce((row_data->>'pages_read')::bigint,0);
  elsif tg_table_name='society_crown_bonus' then
   bonus:=direction*coalesce((row_data->>'points')::bigint,0);
  end if;
  if pages<>0 or bonus<>0 then
   insert into public.society_crown_reveal_events(season_id,team_id,happened_at,pages_delta,bonus_delta)
   values(uid_season,uid_team,t,pages,bonus);
  end if;
 end loop;
 return null;
end;
$fn$;
revoke all on function public.society_capture_crown_reveal_delta() from public,anon,authenticated;
drop trigger if exists society_capture_crown_pages on public.crown_submissions;
create trigger society_capture_crown_pages after insert or update or delete on public.crown_submissions
for each row execute function public.society_capture_crown_reveal_delta();
drop trigger if exists society_capture_crown_bonus on public.society_crown_bonus;
create trigger society_capture_crown_bonus after insert or update or delete on public.society_crown_bonus
for each row execute function public.society_capture_crown_reveal_delta();

-- Replace the old weekly job's function in place. Three snapshots per month,
-- always 07:00 Central (both standard and daylight time). No live rival totals.
create or replace function public.society_publish_due_reports()
returns integer language plpgsql security definer set search_path='' as $fn$
declare season_row record; w integer; d integer; cutoff timestamptz; snap jsonb; body text;
 n integer:=0; ct_now timestamp:=clock_timestamp() at time zone 'America/Chicago';
 tracking_from timestamptz; reveal_name text;
begin
 if not pg_try_advisory_xact_lock(hashtextextended('society-crown-fixed-reveals',0)) then return 0;end if;
 select installed_at into tracking_from from public.society_crown_reveal_tracking where singleton;
 if tracking_from is null then return 0;end if;
 -- Do not hold locks for ordinary polls when no cutoff is due.
 if not exists(
  select 1 from public.crown_seasons s cross join (values(1,8),(2,16),(3,24)) as r(slot_no,day_no)
  where s.starts_on=date_trunc('month',ct_now)::date and s.starts_on>='2027-01-01'
   and s.status in('active','completed')
   and (s.starts_on+(r.day_no-1)+time '07:00')<=ct_now
   and ((s.starts_on+(r.day_no-1)+time '07:00') at time zone 'America/Chicago')>=tracking_from
   and not exists(select 1 from public.society_crown_reports x where x.season_id=s.id and x.week_number=r.slot_no)
 ) then return 0;end if;
 -- Wait for no in-flight score transactions, or safely retry on the next poll.
 begin
  lock table public.crown_submissions,public.society_crown_bonus in share mode nowait;
 exception when lock_not_available then return 0;
 end;
 for season_row in select * from public.crown_seasons where starts_on=date_trunc('month',ct_now)::date
   and starts_on>='2027-01-01' and status in('active','completed')
 loop
  for w,d in select * from (values(1,8),(2,16),(3,24)) as v(slot_no,day_no) loop
   cutoff:=(season_row.starts_on+(d-1)+time '07:00') at time zone 'America/Chicago';
   if cutoff>clock_timestamp() or cutoff<tracking_from or season_row.starts_on+(d-1)>season_row.ends_on
    or exists(select 1 from public.society_crown_reports r where r.season_id=season_row.id and r.week_number=w) then continue;end if;
   -- Sum historical deltas up to the scheduled cutoff, not when the job runs.
   with totals as (
    select t.id as team_id,t.name as team_name,
      coalesce(sum(e.pages_delta),0)::bigint as total_pages,
      coalesce(sum(e.bonus_delta),0)::bigint as bonus_points
    from public.crown_teams t left join public.society_crown_reveal_events e
      on e.season_id=season_row.id and e.team_id=t.id and e.happened_at<cutoff
    where t.season_id=season_row.id group by t.id,t.name
   ), scores as (
    select *,total_pages+bonus_points as total_score,
      rank() over(order by total_pages+bonus_points desc) as rank
    from totals
   )
   select coalesce(jsonb_agg(to_jsonb(q) order by total_score desc,team_name),'[]'::jsonb)
   into snap from scores q;
   reveal_name:=case w when 1 then 'First Crown Reveal' when 2 then 'Second Crown Reveal' else 'Third Crown Reveal' end;
   select season_row.name||' · '||reveal_name||E'\n'||
    'Scores sealed at '||to_char(cutoff at time zone 'America/Chicago','FMMonth FMDD')||', 7:00 AM Central.'||E'\n'||
    coalesce(string_agg('#'||(x->>'rank')||' '||(x->>'team_name')||': '||(x->>'total_pages')||' pages + '||(x->>'bonus_points')||' bonus points = '||(x->>'total_score')||' points',E'\n' order by (x->>'rank')::int,x->>'team_name'),'')||E'\n\n'||
    case when w=3 then 'The final reveal is in HQ’s hands. Keep turning pages until the reading deadline, Besties!'
    when extract(month from season_row.starts_on)=1 then 'Until our next gathering, Oathkeepers. Keep the pages turning and your oath strong.'
    else 'Until our next gathering, Besties. Keep the magic alive.' end
   into body from jsonb_array_elements(snap) x;
   insert into public.society_crown_reports(season_id,week_number,cutoff_at,standings,message)
   values(season_row.id,w,cutoff,snap,body) on conflict(season_id,week_number) do nothing;
   if not found then continue;end if;
   insert into public.campus_notifications(user_id,title,message,notification_type)
   select distinct e.user_id,reveal_name,body,'general' from public.crown_enrollments e
   where e.season_id=season_row.id and e.status='approved' and e.team_id is not null and public.society_approved(e.user_id);
   n:=n+1;
  end loop;
 end loop;
 return n;
end;
$fn$;
revoke all on function public.society_publish_due_reports() from public,anon,authenticated;
grant execute on function public.society_publish_due_reports() to service_role;
-- Same named job replaces the old schedule; five-minute polling includes 7:00 AM.
select cron.schedule('bestie-society-weekly-crown','*/5 * * * *','select public.society_publish_due_reports()');

-- Update only the untouched draft description. Actual stock is set by HQ;
-- never publish or invent quantities. The giveaway remains a draft.
update public.society_shop_items
set name='January Bookish Mail',
 description='A little enchanted bookish mail from the Society. The contents are a surprise and change with each monthly edition.',
 instructions='Domestic US shipping only. Request redemption before the cutoff; HQ checks available stock and approves or declines your request. Your Everglows are reserved while pending.'
where id='bba20270-0000-4000-8000-000000000011'::uuid and not published
 and name='The January Keepsake' and stock=0;

notify pgrst,'reload schema';
commit;

select jobname,schedule,active from cron.job where jobname='bestie-society-weekly-crown';
select name,kind,price,stock,published from public.society_shop_items
where id in('bba20270-0000-4000-8000-000000000011','bba20270-0000-4000-8000-000000000012') order by name;
select installed_at as reveal_tracking_started from public.society_crown_reveal_tracking;
