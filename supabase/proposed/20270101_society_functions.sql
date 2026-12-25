-- Bestie Society 2027, additive launch migration.
-- Verified against the December 25 preflight. Run once after backup; it includes the privacy gate and pg_cron job.
-- Never run supabase/schema.sql against the existing campus database.
begin;
-- Abort without applying any writes if expected production objects are unavailable.
do $$begin
 if to_regclass('public.profiles') is null or to_regclass('public.crown_submissions') is null or to_regclass('public.campus_activity_templates') is null or to_regclass('public.library_journal_entries') is null then raise exception 'Wrong database project: expected campus tables absent';end if;
 if not exists(select 1 from pg_extension where extname='pg_cron') then raise exception 'pg_cron is not installed in this project';end if;
 if to_regclass('public.society_editions') is not null then raise exception 'Society activation already exists; do not rerun';end if;
end$$;

create table public.society_permissions (
 user_id uuid not null references public.profiles(id),
 scope text not null check(scope in ('editions','activities','crown','treasury','fulfillment')),
 primary key(user_id,scope)
);
alter table public.society_permissions enable row level security;
revoke all on public.society_permissions from public,anon,authenticated;
-- Fulfillment scope is granted separately in the private database by its owner.

create function public.society_approved(p_user uuid default auth.uid()) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.profiles p where p.id=p_user and p.membership_status='approved')
$$;
create function public.society_manage(p_scope text) returns boolean
language sql stable security definer set search_path='' as $$
 select public.society_approved(auth.uid()) and (
 exists(select 1 from public.society_permissions p where p.user_id=auth.uid() and p.scope=p_scope)
 or (p_scope in ('editions','activities','crown','treasury') and exists(select 1 from public.campus_staff s where s.user_id=auth.uid() and s.role='admin')))
$$;
revoke all on function public.society_approved(uuid),public.society_manage(text) from public,anon,authenticated;
grant execute on function public.society_manage(text),public.society_approved(uuid) to authenticated;

create table public.society_editions (
 edition_month date primary key check(extract(day from edition_month)=1),
 theme text not null, vibe text not null default '', leader_title text not null default 'Team Leaders',
 book_title text,book_author text, genre text, synopsis text,cover_url text,
 reading_starts_on date,reading_ends_on date,fable_url text,published boolean not null default false,
 check(reading_ends_on is null or reading_starts_on is null or reading_ends_on>=reading_starts_on)
);
alter table public.society_editions enable row level security;
revoke all on public.society_editions from public,anon,authenticated;
grant select on public.society_editions to anon,authenticated;
grant insert,update on public.society_editions to authenticated;
create policy edition_public on public.society_editions for select to anon,authenticated using(published);
create policy edition_managers_read on public.society_editions for select to authenticated using(public.society_manage('editions'));
create policy edition_managers_insert on public.society_editions for insert to authenticated with check(public.society_manage('editions'));
create policy edition_managers_update on public.society_editions for update to authenticated using(public.society_manage('editions')) with check(public.society_manage('editions'));
insert into public.society_editions(edition_month,theme,vibe,leader_title,book_title,book_author,genre,synopsis,cover_url,reading_starts_on,reading_ends_on,fable_url,published)
values ('2027-01-01','Legendborn','Secret societies · magic · legacy','Oathkeepers','Immortal Dark','Tigest Girma','Fantasy · Dark Academia · Vampires',$synopsis$It began long before my time, but something has always hunted our family.

Orphaned heiress Kidan Adane grew up far from the elusive society of vampires she was born into, where human bloodlines gain power through vampire companionship. She is obsessively protective, mildly nihilistic, and willing to do anything to save her loved ones. When her sister, June, disappears, Kidan is convinced a vampire stole her—the same vampire bound to her family bloodline, the cruel yet captivating Susenyos Sagad.

To find June, Kidan must infiltrate the elite Uxlay University—where students study to inherit their family fortune and select vampire companions. Kidan must study an arcane philosophy, work with four enigmatic students, and survive living with Susenyos—even as he does everything to drive her away. It doesn’t matter that Susenyos’s wickedness speaks to Kidan's own violent nature and tempts her to surrender to a life of darkness. She must find her sister and kill Susenyos at all costs. When a murder mirroring June’s disappearance shakes Uxlay, Kidan sinks further into the ruthless underworld of vampires, risking her very soul. There she discovers a centuries-old threat. And June could be at the center of it. To save her sister, Kidan must bring Uxlay to its knees and either break free from the horrors of her own actions or embrace the dark entanglements of love—and the blood it requires.$synopsis$,
'https://m.media-amazon.com/images/W/BW_MEDIAX_AVIF_MEASUREMENT_1306696-T4/images/I/916cb66RkpL._SL1500_.jpg','2027-01-01','2027-01-30','https://fable.co/club/books-and-besties-with-christina-cooper-465217461103',true);

-- Crown access: current team assignment is derived server-side, not from a client.
create function public.society_my_team(p_season uuid) returns uuid language sql stable security definer set search_path='' as $$
 select e.team_id from public.crown_enrollments e where e.season_id=p_season and e.user_id=auth.uid()
 and e.status='approved' and e.team_id is not null and public.society_approved(auth.uid()) limit 1
$$;
create table public.society_crown_captains (
 season_id uuid not null references public.crown_seasons(id),team_id uuid not null references public.crown_teams(id),
 slot integer not null check(slot in(1,2)), user_id uuid not null references public.profiles(id),
 primary key(team_id,slot),unique(season_id,user_id)
);
create table public.society_crown_bonus (
 id uuid primary key default gen_random_uuid(),season_id uuid not null references public.crown_seasons(id),
 team_id uuid not null references public.crown_teams(id),points integer not null check(points>0),
 source_key text not null unique,reason text not null,created_at timestamptz not null default now()
);
create table public.society_crown_reports (
 season_id uuid not null references public.crown_seasons(id),week_number integer not null check(week_number>0),
 published_at timestamptz not null default now(),standings jsonb not null,message text not null,
 primary key(season_id,week_number)
);
create table public.society_crown_finalized (
 season_id uuid primary key references public.crown_seasons(id),finalized_at timestamptz not null default now(),actor uuid not null,standings jsonb not null
);
alter table public.society_crown_finalized enable row level security;
revoke all on public.society_crown_finalized from public,anon,authenticated;
create table public.society_crown_audit (
 id bigint generated always as identity primary key,season_id uuid not null,record_id uuid not null,
 actor_id uuid not null,action text not null,before_row jsonb,after_row jsonb,created_at timestamptz not null default now()
);
create table public.society_team_messages (
 id uuid primary key default gen_random_uuid(),season_id uuid not null references public.crown_seasons(id),
 team_id uuid not null references public.crown_teams(id),user_id uuid not null references public.profiles(id),
 body text not null check(length(trim(body)) between 1 and 1500),created_at timestamptz not null default now()
);
create table public.society_team_reactions (
 message_id uuid not null references public.society_team_messages(id) on delete cascade,
 user_id uuid not null references public.profiles(id),reaction text not null check(reaction in ('♡','✦','♛')),
 primary key(message_id,user_id,reaction)
);
create table public.society_team_settings (
 team_id uuid primary key references public.crown_teams(id),messenger_url text
);
create function public.society_team_leader(p_season uuid,p_team uuid) returns boolean language sql stable security definer set search_path='' as $$
 select public.society_approved(auth.uid()) and coalesce(public.society_my_team(p_season)=p_team,false) and exists(
 select 1 from public.society_crown_captains c where c.season_id=p_season and c.team_id=p_team and c.user_id=auth.uid())
$$;
-- Managers can see all standings through this RPC; member score RPC only uses caller's own team.
create function public.society_team_scores(p_season uuid)
returns table(team_id uuid,team_name text,total_pages bigint,bonus_points bigint,total_score bigint)
language sql stable security definer set search_path='' as $$
 select t.id,t.name,coalesce((select sum(s.pages_read) from public.crown_submissions s where s.season_id=p_season and s.team_id=t.id and s.status='eligible'),0)::bigint,
 coalesce((select sum(b.points) from public.society_crown_bonus b where b.season_id=p_season and b.team_id=t.id),0)::bigint,
 (coalesce((select sum(s.pages_read) from public.crown_submissions s where s.season_id=p_season and s.team_id=t.id and s.status='eligible'),0)
 +coalesce((select sum(b.points) from public.society_crown_bonus b where b.season_id=p_season and b.team_id=t.id),0))::bigint
 from public.crown_teams t where t.season_id=p_season
$$;
create function public.society_crown_summary(p_season_id uuid) returns jsonb language sql stable security definer set search_path='' as $$
 select to_jsonb(s) from public.society_team_scores(p_season_id) s where s.team_id=public.society_my_team(p_season_id)
$$;
create function public.society_my_crown_score(p_season_id uuid) returns bigint language sql stable security definer set search_path='' as $$
 select s.total_score from public.society_team_scores(p_season_id) s where s.team_id=public.society_my_team(p_season_id)
$$;
create function public.society_hq_scores(p_season uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.society_manage('crown') then raise exception 'Not authorized'; end if;
 return coalesce((select jsonb_agg(to_jsonb(s) order by s.total_score desc,s.team_name) from public.society_team_scores(p_season) s),'[]'::jsonb);
end $$;
create function public.society_crown_captain_set(p_season uuid,p_team uuid,p_slot integer,p_user uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_manage('crown') then raise exception 'Not authorized';end if;
 if p_slot not in(1,2) or not exists(select 1 from public.crown_teams t where t.id=p_team and t.season_id=p_season) then raise exception 'Invalid team or slot';end if;
 if p_user is null then delete from public.society_crown_captains where team_id=p_team and slot=p_slot;return;end if;
 if not exists(select 1 from public.crown_enrollments e where e.season_id=p_season and e.team_id=p_team and e.user_id=p_user and e.status='approved') then raise exception 'Choose an approved member assigned to this team';end if;
 insert into public.society_crown_captains values(p_season,p_team,p_slot,p_user) on conflict(team_id,slot) do update set user_id=excluded.user_id;
end $$;
create function public.society_crown_bonus_add(p_season uuid,p_team uuid,p_points integer,p_reason text,p_event text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_manage('crown') then raise exception 'Not authorized';end if;
 perform pg_advisory_xact_lock(hashtextextended('final:'||p_season,0));
 if exists(select 1 from public.society_crown_finalized where season_id=p_season) then raise exception 'Season is already finalized';end if;
 if p_points<=0 or p_points>10000 or nullif(trim(p_reason),'') is null or nullif(trim(p_event),'') is null or not exists(select 1 from public.crown_teams where id=p_team and season_id=p_season) or not exists(select 1 from public.crown_seasons where id=p_season and starts_on>='2027-01-01') then raise exception 'Invalid bonus';end if;
 insert into public.society_crown_bonus(season_id,team_id,points,source_key,reason) values(p_season,p_team,p_points,'manual:'||p_season||':'||p_team||':'||trim(p_event),trim(p_reason));
end $$;
-- Corrections preserve historical attribution and an immutable audit trail.
create function public.society_crown_correct(p_id uuid,p_title text,p_author text,p_pages integer,p_completed date,p_rating numeric,p_remove boolean default false) returns void language plpgsql security definer set search_path='' as $$
declare oldrow public.crown_submissions%rowtype; newrow public.crown_submissions%rowtype; season public.crown_seasons%rowtype; submitted date; day_total bigint;
begin
 select * into oldrow from public.crown_submissions where id=p_id;
 if not found then raise exception 'Book log not found';end if;
 perform pg_advisory_xact_lock(hashtextextended(oldrow.season_id||':'||oldrow.user_id,0));
 perform 1 from auth.users where id=oldrow.user_id for update;
 select * into oldrow from public.crown_submissions where id=p_id for update;
 if not found or not (public.society_manage('crown') or public.society_team_leader(oldrow.season_id,oldrow.team_id)) then raise exception 'Not authorized';end if;
 select * into season from public.crown_seasons where id=oldrow.season_id for share;
 if season.starts_on<'2027-01-01' then raise exception 'Use the historical review tool for pre-2027 records';end if;
 perform pg_advisory_xact_lock(hashtextextended('final:'||season.id,0));
 if exists(select 1 from public.society_crown_finalized f where f.season_id=season.id) then raise exception 'Finalized season: use logged HQ reward adjustments';end if;
 if season.status<>'active' and not public.society_manage('crown') then raise exception 'Season is not active';end if;
 if p_remove then update public.crown_submissions set status='voided',reviewed_by=auth.uid(),reviewed_at=now(),updated_at=now() where id=p_id returning * into newrow;
 else
  submitted:=(oldrow.created_at at time zone 'America/Chicago')::date;
  if p_pages is null or p_pages not between 1 and 1000 or coalesce(length(trim(p_title)),0) not between 1 and 250 or coalesce(length(trim(p_author)),0) not between 1 and 250 or p_rating is not null and p_rating not between 0 and 5 or p_completed is null or p_completed not between season.starts_on and season.ends_on or p_completed>submitted or submitted>p_completed+3 then raise exception 'Use 1–1000 pages and a valid completion date within 3 days of the original submission';end if;
  if oldrow.status='eligible' then
   if exists(select 1 from public.crown_submissions t where t.id<>p_id and t.user_id=oldrow.user_id and t.season_id=oldrow.season_id and t.status='eligible' and lower(trim(t.book_title))=lower(trim(p_title)) and lower(trim(t.book_author))=lower(trim(p_author))) then raise exception 'Duplicate book in this season';end if;
   select coalesce(sum(t.pages_read),0) into day_total from public.crown_submissions t where t.id<>p_id and t.user_id=oldrow.user_id and t.status='eligible' and (t.created_at at time zone 'America/Chicago')::date=submitted;
   if day_total+p_pages>1000 then raise exception 'This correction would exceed the original 1000-page daily limit';end if;
  end if;
  update public.crown_submissions set book_title=trim(p_title),book_author=trim(p_author),pages_read=p_pages,completed_on=p_completed,rating=p_rating,reviewed_by=auth.uid(),reviewed_at=now(),updated_at=now() where id=p_id returning * into newrow;
 end if;
 insert into public.society_crown_audit(season_id,record_id,actor_id,action,before_row,after_row) values(oldrow.season_id,p_id,auth.uid(),case when p_remove then 'void' else 'correct' end,to_jsonb(oldrow),to_jsonb(newrow));
end $$;
-- One seven-day snapshot, automatically stored and delivered to enrolled members.
create function public.society_publish_due_reports() returns integer language plpgsql security definer set search_path='' as $$
declare s record; w integer; snap jsonb; body text; n integer:=0; today date:=(now() at time zone 'America/Chicago')::date;
begin
 for s in select * from public.crown_seasons where starts_on>='2027-01-01' and status in('active','completed') and today>=starts_on+7 and today<=ends_on+1 for update loop
   w:=floor((today-s.starts_on)/7.0);
   if exists(select 1 from public.society_crown_reports r where r.season_id=s.id and r.week_number>=w) or exists(select 1 from public.society_crown_reports r where r.season_id=s.id and r.published_at>now()-interval '7 days') then continue;end if;
   select coalesce(jsonb_agg(to_jsonb(t) order by t.total_score desc,t.team_name),'[]'::jsonb) into snap from public.society_team_scores(s.id) t;
   select s.name||' · Weekly Crown Report '||w||E'\n'||coalesce(string_agg('#'||rank||' '||team_name||': '||total_pages||' pages · '||total_score||' total points',E'\n' order by rank,team_name),'')||E'\n\n'||case when extract(month from s.starts_on)=1 then 'Until the next gathering, Oathkeepers. Keep the pages turning and your oath strong.' else 'Until the next gathering, Besties. Keep the magic alive.' end into body
   from (select *,rank() over(order by total_score desc) as rank from public.society_team_scores(s.id)) q;
   insert into public.society_crown_reports(season_id,week_number,standings,message) values(s.id,w,snap,body);
   insert into public.campus_notifications(user_id,title,message,notification_type)
   select distinct e.user_id,'Weekly Crown Report',body,'general' from public.crown_enrollments e where e.season_id=s.id and e.status='approved' and e.team_id is not null and public.society_approved(e.user_id);
   n:=n+1;
 end loop;return n;
end $$;
create function public.society_hq_publish_due() returns integer language plpgsql security definer set search_path='' as $$
begin if not public.society_manage('crown') then raise exception 'Not authorized';end if;return public.society_publish_due_reports();end $$;

-- RLS for new Crown records. No raw global score API granted to members.
do $$declare t text;begin foreach t in array array['society_crown_captains','society_crown_bonus','society_crown_reports','society_crown_audit','society_team_messages','society_team_reactions','society_team_settings'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
end loop;end$$;
grant select on public.society_crown_captains,public.society_crown_reports,public.society_team_messages,public.society_team_reactions,public.society_team_settings to authenticated;
grant insert on public.society_team_messages,public.society_team_reactions to authenticated;
grant delete on public.society_team_reactions to authenticated;
grant insert,update on public.society_team_settings to authenticated;
create policy crown_captains_read on public.society_crown_captains for select to authenticated using(team_id=public.society_my_team(season_id) or public.society_manage('crown'));
create policy crown_report_read on public.society_crown_reports for select to authenticated using(public.society_my_team(season_id) is not null or public.society_manage('crown'));
create policy crown_messages_read on public.society_team_messages for select to authenticated using(team_id=public.society_my_team(season_id));
create policy crown_messages_write on public.society_team_messages for insert to authenticated with check(user_id=auth.uid() and team_id=public.society_my_team(season_id) and exists(select 1 from public.crown_seasons s where s.id=season_id and s.status='active'));
create policy crown_reactions_read on public.society_team_reactions for select to authenticated using(exists(select 1 from public.society_team_messages m where m.id=message_id and m.team_id=public.society_my_team(m.season_id)));
create policy crown_reactions_write on public.society_team_reactions for insert to authenticated with check(user_id=auth.uid() and exists(select 1 from public.society_team_messages m where m.id=message_id and m.team_id=public.society_my_team(m.season_id)));
create policy crown_reactions_delete on public.society_team_reactions for delete to authenticated using(user_id=auth.uid());
create policy crown_settings_read on public.society_team_settings for select to authenticated using(exists(select 1 from public.crown_teams t where t.id=team_id and (public.society_my_team(t.season_id)=t.id or public.society_manage('crown'))));
create policy crown_settings_insert on public.society_team_settings for insert to authenticated with check(public.society_manage('crown') or exists(select 1 from public.crown_teams t where t.id=team_id and public.society_team_leader(t.season_id,t.id)));
create policy crown_settings_update on public.society_team_settings for update to authenticated using(public.society_manage('crown') or exists(select 1 from public.crown_teams t where t.id=team_id and public.society_team_leader(t.season_id,t.id))) with check(public.society_manage('crown') or exists(select 1 from public.crown_teams t where t.id=team_id and public.society_team_leader(t.season_id,t.id)));
-- Revoke the raw standings helper and scheduler. Public-facing wrappers validate caller.
revoke all on function public.society_my_team(uuid),public.society_team_leader(uuid,uuid),public.society_team_scores(uuid),public.society_crown_summary(uuid),public.society_my_crown_score(uuid),public.society_hq_scores(uuid),public.society_crown_captain_set(uuid,uuid,integer,uuid),public.society_crown_bonus_add(uuid,uuid,integer,text,text),public.society_crown_correct(uuid,text,text,integer,date,numeric,boolean),public.society_publish_due_reports(),public.society_hq_publish_due() from public,anon,authenticated;
grant execute on function public.society_my_team(uuid),public.society_team_leader(uuid,uuid),public.society_crown_summary(uuid),public.society_my_crown_score(uuid),public.society_hq_scores(uuid),public.society_crown_captain_set(uuid,uuid,integer,uuid),public.society_crown_bonus_add(uuid,uuid,integer,text,text),public.society_crown_correct(uuid,text,text,integer,date,numeric,boolean),public.society_hq_publish_due() to authenticated;
grant execute on function public.society_publish_due_reports() to service_role;

-- IMPORTANT: apply the separate Crown privacy gate AFTER old grants/policies have
-- been reviewed. The new UI does not call old leaderboards, but UI is not security.

-- Everglows: positive balance, separate reserved funds, idempotent event ledger.
create table public.society_wallets (
 user_id uuid primary key references public.profiles(id),balance bigint not null default 0 check(balance>=0),
 reserved bigint not null default 0 check(reserved>=0 and reserved<=balance)
);
create table public.society_reward_rules (
 code text primary key, label text not null,amount integer not null check(amount between 0 and 100000),enabled boolean not null default true
);
insert into public.society_reward_rules(code,label,amount) values
('review','Published completed-book review',15),('bingo','Monthly Bingo completion',75),('alphabet','Alphabet Rush letter',5),
('quest','Monthly Side Quest completion',50),('crown_winner','Winning Crown team',150),('crown_highest','Highest pages on team',100);
create table public.society_ledger (
 id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id),
 delta bigint not null check(delta<>0),reason text not null,event_key text not null unique,actor uuid,
 created_at timestamptz not null default now()
);
create table public.society_shop_items (
 id uuid primary key default gen_random_uuid(),name text not null check(length(trim(name)) between 1 and 100),
 description text not null, instructions text not null default '',kind text not null check(kind in('frame','background','relic','mystery','ticket','monthly_digital','physical')),
 price integer not null check(price between 1 and 1000000), stock integer check(stock>=0), published boolean not null default false,
 opens_at timestamptz,closes_at timestamptz,monthly boolean not null default false,
 per_member_limit integer check(per_member_limit>0),image_url text,cosmetic_value text,
 check(kind<>'physical' or stock is not null),check(kind<>'ticket' or per_member_limit is not null),
 check(not monthly or (opens_at is not null and closes_at is not null)),check(closes_at is null or opens_at is null or closes_at>opens_at)
);
create table public.society_orders (
 id uuid primary key default gen_random_uuid(),user_id uuid not null references public.profiles(id),item_id uuid not null references public.society_shop_items(id),
 item_name text not null,kind text not null,price integer not null check(price>0),request_month date not null,
 status text not null check(status in('pending','approved','declined','preparing','dispatched','fulfilled')),
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 decision_note text,tracking text,request_key uuid not null,unique(user_id,request_key)
);
create unique index society_physical_month_cap on public.society_orders(user_id,request_month) where kind='physical' and status<>'declined';
create index society_orders_item_user on public.society_orders(item_id,user_id);
-- No direct client access, even for managers. Only verified fulfillment users can read shipping.
create table public.society_shipping (
 order_id uuid primary key references public.society_orders(id),
 recipient text not null,street text not null,unit text,city text not null,state text not null,zip text not null,country text not null check(country='US'),delivery_details text,
 created_at timestamptz not null default now()
);
create table public.society_equipped (
 user_id uuid not null references public.profiles(id),kind text not null check(kind in('frame','background')),
 item_id uuid not null references public.society_shop_items(id),primary key(user_id,kind)
);
do $$declare t text;begin foreach t in array array['society_wallets','society_reward_rules','society_ledger','society_shop_items','society_orders','society_shipping','society_equipped'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
end loop;end$$;
grant select on public.society_reward_rules,public.society_ledger,public.society_shop_items,public.society_orders,public.society_equipped to authenticated;
grant update on public.society_reward_rules to authenticated;
grant insert,update on public.society_shop_items to authenticated;
create policy reward_rules_read on public.society_reward_rules for select to authenticated using(public.society_approved(auth.uid()));
create policy reward_rules_edit on public.society_reward_rules for update to authenticated using(public.society_manage('treasury')) with check(public.society_manage('treasury'));
create policy ledger_read on public.society_ledger for select to authenticated using(public.society_approved(auth.uid()) and user_id=auth.uid() or public.society_manage('treasury'));
create policy shop_read on public.society_shop_items for select to authenticated using(public.society_approved(auth.uid()) and (published or exists(select 1 from public.society_orders o where o.item_id=society_shop_items.id and o.user_id=auth.uid() and o.status<>'declined')) or public.society_manage('treasury') or public.society_manage('fulfillment'));
create policy shop_create on public.society_shop_items for insert to authenticated with check(public.society_manage('treasury'));
create policy shop_modify on public.society_shop_items for update to authenticated using(public.society_manage('treasury')) with check(public.society_manage('treasury'));
create policy orders_read on public.society_orders for select to authenticated using(public.society_approved(auth.uid()) and user_id=auth.uid() or public.society_manage('treasury') or public.society_manage('fulfillment'));
create policy equipped_read on public.society_equipped for select to authenticated using(public.society_approved(auth.uid()) and user_id=auth.uid());

create function public.society_wallet() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare b bigint; r bigint;
begin
 if not public.society_approved(auth.uid()) then raise exception 'Not authorized';end if;
 select balance,reserved into b,r from public.society_wallets where user_id=auth.uid();
 return jsonb_build_object('available',coalesce(b,0)-coalesce(r,0),'reserved',coalesce(r,0),'total',coalesce(b,0));
end$$;
-- Internal helper. Caller must never be able to choose an arbitrary event key from the frontend.
create function public.society_credit(p_user uuid,p_delta bigint,p_reason text,p_key text,p_actor uuid default null) returns boolean language plpgsql security definer set search_path='' as $$
declare w public.society_wallets%rowtype;
begin
 if not public.society_approved(p_user) or p_delta=0 then return false;end if;
 insert into public.society_wallets(user_id) values(p_user) on conflict do nothing;
 select * into w from public.society_wallets where user_id=p_user for update;
 if exists(select 1 from public.society_ledger where event_key=p_key) then return false;end if;
 if w.balance+p_delta<w.reserved then raise exception 'Insufficient unreserved Everglows';end if;
 insert into public.society_ledger(user_id,delta,reason,event_key,actor) values(p_user,p_delta,p_reason,p_key,p_actor);
 update public.society_wallets set balance=balance+p_delta where user_id=p_user;
 return true;
end$$;
create function public.society_award_rule(p_user uuid,p_rule text,p_reference text) returns boolean language plpgsql security definer set search_path='' as $$
declare r public.society_reward_rules%rowtype;
begin
 select * into r from public.society_reward_rules where code=p_rule and enabled;
 if not found or r.amount=0 then return false;end if;
 return public.society_credit(p_user,r.amount,r.label,p_rule||':'||p_user||':'||p_reference,null);
end$$;
create function public.society_hq_adjust(p_users uuid[],p_delta integer,p_reason text,p_event uuid) returns integer language plpgsql security definer set search_path='' as $$
declare u uuid;n integer:=0;
begin
 if not public.society_manage('treasury') then raise exception 'Not authorized';end if;
 if p_delta=0 or abs(p_delta)>100000 or length(trim(p_reason)) not between 3 and 200 or p_event is null or cardinality(p_users) not between 1 and 100 then raise exception 'Invalid adjustment';end if;
 for u in select distinct v from unnest(p_users) v order by v loop
 if public.society_credit(u,p_delta,trim(p_reason),'adjust:'||p_event||':'||u,auth.uid()) then
 insert into public.campus_notifications(user_id,title,message,notification_type) values(u,'Everglow adjustment',case when p_delta>0 then '+' else '' end||p_delta||' Everglows · '||trim(p_reason),'general');n:=n+1;
 end if;end loop;return n;
end$$;
create function public.society_checkout(p_item uuid,p_request uuid,p_shipping jsonb default null) returns uuid language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); w public.society_wallets%rowtype; i public.society_shop_items%rowtype; o uuid; m date:=date_trunc('month',now() at time zone 'America/Chicago')::date; shipping boolean; st text;
begin
 if not public.society_approved(u) or p_request is null then raise exception 'Sign in as an approved Bestie';end if;
 insert into public.society_wallets(user_id) values(u) on conflict do nothing;
 select * into w from public.society_wallets where user_id=u for update;
 select id into o from public.society_orders where user_id=u and request_key=p_request;
 if found then return o;end if;
 select * into i from public.society_shop_items where id=p_item for update;
 if not found or not i.published or (i.opens_at is not null and now()<i.opens_at) or (i.closes_at is not null and now()>=i.closes_at) or i.stock=0 then raise exception 'Listing unavailable or sold out';end if;
 if w.balance-w.reserved<i.price then raise exception 'Not enough available Everglows';end if;
 if i.per_member_limit is not null and (select count(*) from public.society_orders where user_id=u and item_id=i.id and status<>'declined')>=i.per_member_limit then raise exception 'Item redemption limit reached';end if;
 shipping:=i.kind='physical';
 if shipping then
  if exists(select 1 from public.society_orders where user_id=u and request_month=m and kind='physical' and status<>'declined') then raise exception 'One physical redemption per month; your existing request counts';end if;
  if p_shipping is null or p_shipping->>'country' is distinct from 'US' or coalesce(length(trim(p_shipping->>'recipient')),0) not between 2 and 100 or coalesce(length(trim(p_shipping->>'street')),0) not between 3 and 150 or coalesce(length(trim(p_shipping->>'city')),0) not between 2 and 100 or coalesce(p_shipping->>'zip','') !~ '^[0-9]{5}(-[0-9]{4})?$' or coalesce(length(p_shipping->>'unit'),0)>50 or coalesce(length(p_shipping->>'delivery_details'),0)>300 then raise exception 'Enter valid US shipping information';end if;
  st:=upper(coalesce(p_shipping->>'state',''));
  if st<>all(array['AL','AK','AZ','AR','CA','CO','CT','DE','DC','FL','GA','HI','ID','IL','IN','IA','KS','KY','LA','ME','MD','MA','MI','MN','MS','MO','MT','NE','NV','NH','NJ','NM','NY','NC','ND','OH','OK','OR','PA','RI','SC','SD','TN','TX','UT','VT','VA','WA','WV','WI','WY']) then raise exception 'Domestic US shipping only';end if;
 else
  if p_shipping is not null then raise exception 'Shipping information is not needed for this item';end if;
 end if;
 insert into public.society_orders(user_id,item_id,item_name,kind,price,request_month,status,request_key)
 values(u,i.id,i.name,i.kind,i.price,m,case when shipping then 'pending' else 'fulfilled' end,p_request) returning id into o;
 if shipping then
  update public.society_wallets set reserved=reserved+i.price where user_id=u;
  insert into public.society_shipping(order_id,recipient,street,unit,city,state,zip,country,delivery_details)
  values(o,trim(p_shipping->>'recipient'),trim(p_shipping->>'street'),nullif(trim(p_shipping->>'unit'),''),trim(p_shipping->>'city'),st,p_shipping->>'zip','US',nullif(trim(p_shipping->>'delivery_details'),''));
 else
  -- Digital items and giveaway entries are fulfilled immediately.
  update public.society_wallets set balance=balance-i.price where user_id=u;
  if i.stock is not null then update public.society_shop_items set stock=stock-1 where id=i.id;end if;
  insert into public.society_ledger(user_id,delta,reason,event_key,actor) values(u,-i.price,'Redeemed: '||i.name,'order:'||o,u);
 end if;
 insert into public.campus_notifications(user_id,title,message,notification_type) values(u,case when shipping then 'Redemption pending' else 'Treasure unlocked' end,case when shipping then i.name||' is awaiting Council approval. Your Everglows are reserved.' else 'You redeemed '||i.name||'!' end,'general');
 return o;
end$$;
create function public.society_fulfillment(p_order uuid,p_action text,p_note text default null,p_tracking text default null) returns void language plpgsql security definer set search_path='' as $$
declare o public.society_orders%rowtype;i public.society_shop_items%rowtype;w public.society_wallets%rowtype;u uuid;
begin
 if not public.society_manage('fulfillment') then raise exception 'Fulfillment permission required';end if;
 if p_action not in ('approved','declined','preparing','dispatched','fulfilled') or coalesce(length(p_note),0)>250 or coalesce(length(p_tracking),0)>100 then raise exception 'Invalid status';end if;
 select user_id into u from public.society_orders where id=p_order and kind='physical';
 if not found then raise exception 'Physical order not found';end if;
 -- Match checkout lock order: wallet then order then listing.
 select * into w from public.society_wallets where user_id=u for update;
 select * into o from public.society_orders where id=p_order for update;
 if o.status=p_action then return;end if;
 if o.status='pending' and p_action in('approved','declined') then
  if w.user_id is null or w.reserved<o.price then raise exception 'Reservation not found';end if;
  if p_action='approved' then
   select * into i from public.society_shop_items where id=o.item_id for update;
   if not found or i.stock is null or i.stock<1 then raise exception 'Out of stock. Decline to return the reserved Everglows';end if;
   update public.society_shop_items set stock=stock-1 where id=i.id;
   update public.society_wallets set reserved=reserved-o.price,balance=balance-o.price where user_id=u;
   insert into public.society_ledger(user_id,delta,reason,event_key,actor) values(u,-o.price,'Approved redemption: '||o.item_name,'order:'||o.id,auth.uid());
  else
   update public.society_wallets set reserved=reserved-o.price where user_id=u;
   delete from public.society_shipping where order_id=o.id;
  end if;
 elsif not ((o.status='approved' and p_action='preparing') or (o.status in('approved','preparing') and p_action='dispatched') or (o.status='dispatched' and p_action='fulfilled')) then raise exception 'Invalid status transition';
 end if;
 update public.society_orders set status=p_action,updated_at=now(),decision_note=nullif(trim(p_note),''),tracking=coalesce(nullif(trim(p_tracking),''),tracking) where id=o.id;
 -- Minimize sensitive data: delete mailing address when the request is fulfilled or declined.
 if p_action='fulfilled' then delete from public.society_shipping where order_id=o.id;end if;
 insert into public.campus_notifications(user_id,title,message,notification_type) values(u,'Redemption '||p_action,o.item_name||' · '||case when p_action='declined' then 'Your reserved Everglows and monthly slot have been released.' else p_action end,'general');
end$$;
create function public.society_shipping_details(p_order uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.society_manage('fulfillment') then raise exception 'Fulfillment permission required';end if;
 return (select to_jsonb(s)-'created_at' from public.society_shipping s where s.order_id=p_order);
end$$;
create function public.society_equip(p_item uuid,p_kind text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_approved(auth.uid()) or p_kind not in('frame','background') then raise exception 'Not authorized';end if;
 if p_item is null then delete from public.society_equipped where user_id=auth.uid() and kind=p_kind;return;end if;
 if not exists(select 1 from public.society_orders o where o.user_id=auth.uid() and o.item_id=p_item and o.kind=p_kind and o.status='fulfilled') then raise exception 'You do not own this treasure';end if;
 insert into public.society_equipped values(auth.uid(),p_kind,p_item) on conflict(user_id,kind) do update set item_id=excluded.item_id;
end$$;
revoke all on function public.society_wallet(),public.society_credit(uuid,bigint,text,text,uuid),public.society_award_rule(uuid,text,text),public.society_hq_adjust(uuid[],integer,text,uuid),public.society_checkout(uuid,uuid,jsonb),public.society_fulfillment(uuid,text,text,text),public.society_shipping_details(uuid),public.society_equip(uuid,text) from public,anon,authenticated;
grant execute on function public.society_wallet(),public.society_hq_adjust(uuid[],integer,text,uuid),public.society_checkout(uuid,uuid,jsonb),public.society_fulfillment(uuid,text,text,text),public.society_shipping_details(uuid),public.society_equip(uuid,text) to authenticated;

-- Monthly activity cloning uses existing playable template configs. HQ chooses the source
-- for each activity; it does not overwrite records or restart a completed board.
create table public.society_alphabet_rounds (
 root_id uuid not null references public.campus_activities(id),round_no integer not null check(round_no between 1 and 3),
 activity_id uuid not null unique references public.campus_activities(id),completed_at timestamptz,board_snapshot jsonb,
 primary key(root_id,round_no)
);
alter table public.society_alphabet_rounds enable row level security;
revoke all on public.society_alphabet_rounds from public,anon,authenticated;
grant select on public.society_alphabet_rounds to authenticated;
create policy alphabet_rounds_read on public.society_alphabet_rounds for select to authenticated using(public.society_manage('activities') or (public.society_approved(auth.uid()) and exists(select 1 from public.campus_activities a where a.id=activity_id and a.eligibility='all_besties' and a.status in('published','archived'))) or (public.society_approved(auth.uid()) and completed_at is not null));

create function public.society_prepare_month(p_month date,p_bingo uuid,p_alphabet uuid,p_quest uuid,p_publish boolean default false) returns jsonb language plpgsql security definer set search_path='' as $$
declare src public.campus_activities%rowtype; k text; v uuid; new_id uuid; label text; start_at timestamptz; end_at timestamptz; result jsonb:='[]'::jsonb;
begin
 if not public.society_manage('activities') then raise exception 'Not authorized';end if;
 if extract(day from p_month)<>1 or p_month<'2027-01-01' then raise exception 'Choose a month in 2027 or later';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-month:'||p_month,0));
 start_at:=p_month::timestamp at time zone 'America/Chicago';
 end_at:=((p_month+interval '1 month')::timestamp at time zone 'America/Chicago')-interval '1 microsecond';
 for k,v,label in select * from (values ('reading_bingo',p_bingo,'Monthly Bingo'),('alphabet_rush',p_alphabet,'Alphabet Rush'),('side_quest',p_quest,'Side Quest')) x(k,v,label) loop
  select a.* into src from public.campus_activities a join public.campus_activity_templates t on t.id=a.template_id where a.id=v and t.template_key=k and t.is_active and a.format='template';
  if not found then raise exception 'Select a valid source for %',label;end if;
  if exists(select 1 from public.campus_activities a where a.template_id=src.template_id and a.starts_at>=start_at and a.starts_at<=end_at and a.status<>'archived') then raise exception '% already has a record for this month. Edit the existing record in HQ.',label;end if;
  insert into public.campus_activities(activity_key,title,slug,activity_type,description,format,template_id,template_config,eligibility,status,starts_at,ends_at,publish_at,is_active,created_by,updated_by,instructions)
  values('society-'||k||'-'||to_char(p_month,'YYYY-MM'),to_char(p_month,'FMMonth')||' '||label,'society-'||k||'-'||to_char(p_month,'YYYY-MM'),src.activity_type,src.description,'template',src.template_id,src.template_config,'all_besties',case when p_publish then 'published' else 'draft' end,start_at,end_at,start_at,p_publish,auth.uid(),auth.uid(),src.instructions)
  returning id into new_id;
  if k='alphabet_rush' then insert into public.society_alphabet_rounds(root_id,round_no,activity_id) values(new_id,1,new_id);end if;
  result:=result||jsonb_build_array(jsonb_build_object('id',new_id,'title',label));
 end loop;
 return result;
end$$;

create function public.society_activity_open(p_activity uuid,p_kind text) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.campus_activities a join public.campus_activity_templates t on t.id=a.template_id
 where a.id=p_activity and (a.status='published' or (a.status='scheduled' and p_kind in('reading_bingo','alphabet_rush'))) and t.template_key=p_kind and a.eligibility='all_besties'
 and a.starts_at>=('2027-01-01'::timestamp at time zone 'America/Chicago') and now()>=a.starts_at and now()<=a.ends_at and (a.publish_at is null or now()>=a.publish_at))
$$;
create table public.society_crests (
 user_id uuid not null references public.profiles(id),crest_key text not null,caption text not null,earned_month date not null,source_key text not null,
 created_at timestamptz not null default now(),primary key(user_id,crest_key,source_key)
);
alter table public.society_crests enable row level security;
revoke all on public.society_crests from public,anon,authenticated;
grant select on public.society_crests to authenticated;
create policy crests_read on public.society_crests for select to authenticated using(public.society_approved(auth.uid()));
create function public.society_grant_crest(p_user uuid,p_key text,p_caption text,p_ref text,p_month date default date_trunc('month',now() at time zone 'America/Chicago')::date) returns void language sql security definer set search_path='' as $$
 insert into public.society_crests(user_id,crest_key,caption,earned_month,source_key) select p_user,p_key,p_caption,p_month,p_ref where public.society_approved(p_user) on conflict do nothing
$$;

-- Reward triggers only process qualifying 2027+ actions; they never backfill old history.
create function public.society_review_reward() returns trigger language plpgsql security definer set search_path='' as $$
declare enrol record; awarded boolean;
begin
 if (now() at time zone 'America/Chicago')::date<'2027-01-01' or new.visibility<>'public' or nullif(trim(new.review_text),'') is null or not public.society_approved(new.user_id) or not exists(select 1 from public.library_shelves s where s.user_id=new.user_id and s.book_id=new.book_id and s.shelf_status='completed') then return new;end if;
 if tg_op='UPDATE' then if old.visibility='public' and nullif(trim(old.review_text),'') is not null then return new;end if;end if;
 awarded:=public.society_award_rule(new.user_id,'review',new.book_id::text);
 -- Crown review credit is independent of reward amount/rule. Only one credit per book per season.
 select e.season_id,e.team_id into enrol from public.crown_enrollments e join public.crown_seasons s on s.id=e.season_id
 where e.user_id=new.user_id and e.status='approved' and e.team_id is not null and s.status='active' and s.starts_on>='2027-01-01' and (now() at time zone 'America/Chicago')::date between s.starts_on and s.ends_on limit 1;
 if found then insert into public.society_crown_bonus(season_id,team_id,points,source_key,reason) values(enrol.season_id,enrol.team_id,25,'review:'||enrol.season_id||':'||new.user_id||':'||new.book_id,'Eligible published book review') on conflict(source_key) do nothing;end if;
 return new;
end$$;
create trigger society_review_reward_trigger after insert or update of visibility,review_text on public.library_journal_entries for each row execute function public.society_review_reward();

create function public.society_bingo_reward() returns trigger language plpgsql security definer set search_path='' as $$
declare n integer; cfg jsonb; done_count integer; u uuid;
begin
 if not public.society_activity_open(new.activity_id,'reading_bingo') or not public.society_approved(new.member_id) then return new;end if;
 select template_config into cfg from public.campus_activities where id=new.activity_id;
 if coalesce(cfg->>'board_size','') not in ('3','4','5') then return new;end if;
 n:=(cfg->>'board_size')::integer;
 perform pg_advisory_xact_lock(hashtextextended(new.activity_id::text,0));
 if cfg->>'mode'='community' then
  select count(distinct square_index) into done_count from public.campus_bingo_marks where activity_id=new.activity_id and square_index between 0 and n*n-1;
  if done_count=n*n then for u in select distinct member_id from public.campus_bingo_marks where activity_id=new.activity_id and square_index between 0 and n*n-1 order by member_id loop
    perform public.society_award_rule(u,'bingo',new.activity_id::text);perform public.society_grant_crest(u,'bingo','Bingo Enchanted',new.activity_id::text);
  end loop;end if;
 else
  select count(distinct square_index) into done_count from public.campus_bingo_marks where activity_id=new.activity_id and member_id=new.member_id and square_index between 0 and n*n-1;
  if done_count=n*n then perform public.society_award_rule(new.member_id,'bingo',new.activity_id::text);perform public.society_grant_crest(new.member_id,'bingo','Bingo Enchanted',new.activity_id::text);end if;
 end if;return new;
end$$;
create trigger society_bingo_reward_trigger after insert on public.campus_bingo_marks for each row execute function public.society_bingo_reward();

create function public.society_quest_reward() returns trigger language plpgsql security definer set search_path='' as $$
declare cfg jsonb; n integer; done_count integer; u uuid;
begin
 if not public.society_activity_open(new.activity_id,'side_quest') or not public.society_approved(new.member_id) then return new;end if;
 select template_config into cfg from public.campus_activities where id=new.activity_id;
 if jsonb_typeof(cfg->'missions') is distinct from 'array' then return new;end if;
 n:=jsonb_array_length(cfg->'missions');if n=0 then return new;end if;
 perform pg_advisory_xact_lock(hashtextextended(new.activity_id::text,0));
 if cfg->>'participation_mode'='community' then
  select count(distinct c.mission_id) into done_count from public.campus_side_quest_completions c where c.activity_id=new.activity_id and exists(select 1 from jsonb_array_elements(cfg->'missions') m where m->>'id'=c.mission_id::text);
  if done_count=n then for u in select distinct member_id from public.campus_side_quest_completions c where c.activity_id=new.activity_id and exists(select 1 from jsonb_array_elements(cfg->'missions') m where m->>'id'=c.mission_id::text) order by member_id loop
   perform public.society_award_rule(u,'quest',new.activity_id::text);perform public.society_grant_crest(u,'quest','Quest Conqueror',new.activity_id::text);
  end loop;end if;
 else
  select count(distinct c.mission_id) into done_count from public.campus_side_quest_completions c where c.activity_id=new.activity_id and c.member_id=new.member_id and exists(select 1 from jsonb_array_elements(cfg->'missions') m where m->>'id'=c.mission_id::text);
  if done_count=n then perform public.society_award_rule(new.member_id,'quest',new.activity_id::text);perform public.society_grant_crest(new.member_id,'quest','Quest Conqueror',new.activity_id::text);end if;
 end if;return new;
end$$;
create trigger society_quest_reward_trigger after insert on public.campus_side_quest_completions for each row execute function public.society_quest_reward();

create function public.society_alphabet_reward() returns trigger language plpgsql security definer set search_path='' as $$
declare r public.society_alphabet_rounds%rowtype; a public.campus_activities%rowtype; n integer; next_id uuid; snap jsonb; u uuid;
begin
 if upper(new.letter)!~'^[A-Z]$' or not public.society_activity_open(new.activity_id,'alphabet_rush') or not public.society_approved(new.member_id) then return new;end if;
 perform pg_advisory_xact_lock(hashtextextended(new.activity_id::text,0));
 if not public.society_activity_open(new.activity_id,'alphabet_rush') then return new;end if;
 insert into public.society_alphabet_rounds(root_id,round_no,activity_id) values(new.activity_id,1,new.activity_id) on conflict(activity_id) do nothing;
 select * into r from public.society_alphabet_rounds where activity_id=new.activity_id for update;
 if r.completed_at is not null then return new;end if;
 select count(distinct upper(letter)) into n from public.campus_alphabet_entries where activity_id=new.activity_id and upper(letter)~'^[A-Z]$';
 -- Award just once per member, valid letter, and round; HQ can correct abused awards.
 perform public.society_award_rule(new.member_id,'alphabet',new.activity_id||':'||upper(new.letter));
 if n<>26 then return new;end if;
 select jsonb_agg(jsonb_build_object('letter',upper(letter),'book_title',book_title,'book_author',book_author) order by upper(letter)) into snap from public.campus_alphabet_entries where activity_id=new.activity_id and upper(letter)~'^[A-Z]$';
 update public.society_alphabet_rounds set completed_at=now(),board_snapshot=snap where activity_id=new.activity_id;
 for u in select distinct member_id from public.campus_alphabet_entries where activity_id=new.activity_id and upper(letter)~'^[A-Z]$' order by member_id loop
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
create trigger society_alphabet_reward_trigger after insert on public.campus_alphabet_entries for each row execute function public.society_alphabet_reward();

-- Closed-season rewards: explicit HQ finalization prevents awards before a competition is final.
create function public.society_finalize_crown(p_season uuid) returns integer language plpgsql security definer set search_path='' as $$
declare r record; n integer:=0; m date; top_score bigint;
begin
 if not public.society_manage('crown') then raise exception 'Not authorized';end if;
 select date_trunc('month',starts_on)::date into m from public.crown_seasons where id=p_season and status in('completed','closed') and starts_on>='2027-01-01';
 if not found then raise exception 'Close the 2027 season before finalizing';end if;
 perform pg_advisory_xact_lock(hashtextextended('final:'||p_season,0));
 if exists(select 1 from public.society_crown_finalized where season_id=p_season) then return 0;end if;
 insert into public.society_crown_finalized(season_id,actor,standings) values(p_season,auth.uid(),public.society_hq_scores(p_season));
 select max(total_score) into top_score from public.society_team_scores(p_season);
 for r in select e.user_id,e.team_id,t.name from public.crown_enrollments e join public.crown_teams t on t.id=e.team_id join public.society_team_scores(p_season) s on s.team_id=e.team_id where e.season_id=p_season and e.status='approved' and s.total_score=top_score and top_score>0 order by e.user_id loop
  if public.society_award_rule(r.user_id,'crown_winner',p_season::text) then n:=n+1;end if;
  perform public.society_grant_crest(r.user_id,'crown-winner','The Crowned Order · '||r.name,p_season::text,m);
 end loop;
 for r in select * from (select user_id,team_id,sum(pages_read) pages,rank() over(partition by team_id order by sum(pages_read) desc) pos from public.crown_submissions where season_id=p_season and status='eligible' group by user_id,team_id) q where pos=1 and pages>0 order by user_id loop
  if public.society_award_rule(r.user_id,'crown_highest',p_season::text) then n:=n+1;end if;
  perform public.society_grant_crest(r.user_id,'crown-highest','The Page Laureates',p_season::text,m);
 end loop;
 return n;
end$$;
revoke all on function public.society_activity_open(uuid,text),public.society_grant_crest(uuid,text,text,text,date),public.society_review_reward(),public.society_bingo_reward(),public.society_quest_reward(),public.society_alphabet_reward(),public.society_prepare_month(date,uuid,uuid,uuid,boolean),public.society_finalize_crown(uuid) from public,anon,authenticated;
grant execute on function public.society_prepare_month(date,uuid,uuid,uuid,boolean),public.society_finalize_crown(uuid) to authenticated;
create function public.society_join_crown(p_season uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_approved(auth.uid()) or not exists(select 1 from public.crown_seasons where id=p_season and starts_on>='2027-01-01' and status in('upcoming','active') and ends_on>=(now() at time zone 'America/Chicago')::date) then raise exception 'Enrollment is not open';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_season||':'||auth.uid(),0));
 if not exists(select 1 from public.crown_enrollments where season_id=p_season and user_id=auth.uid()) then
 insert into public.crown_enrollments(season_id,user_id,status) values(p_season,auth.uid(),'pending');end if;
end$$;
create function public.society_team_roster(p_season uuid,p_team uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not(public.society_manage('crown') or coalesce(public.society_my_team(p_season)=p_team,false)) then raise exception 'Not authorized';end if;
 return coalesce((select jsonb_agg(jsonb_build_object('user_id',p.id,'display_name',p.display_name,'captain_slot',c.slot) order by p.display_name) from public.crown_enrollments e join public.profiles p on p.id=e.user_id left join public.society_crown_captains c on c.season_id=e.season_id and c.team_id=e.team_id and c.user_id=e.user_id where e.season_id=p_season and e.team_id=p_team and e.status='approved'),'[]'::jsonb);
end$$;
create function public.society_team_logs(p_season uuid,p_team uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not(public.society_manage('crown') or coalesce(public.society_team_leader(p_season,p_team),false)) then raise exception 'Team leadership or HQ access required';end if;
 return coalesce((select jsonb_agg(to_jsonb(q) order by q.completed_on desc) from (select s.id,s.user_id,p.display_name,s.book_title,s.book_author,s.pages_read,s.completed_on,s.rating,s.status from public.crown_submissions s join public.profiles p on p.id=s.user_id where s.season_id=p_season and s.team_id=p_team order by s.completed_on desc limit 1000) q),'[]'::jsonb);
end$$;
revoke all on function public.society_join_crown(uuid),public.society_team_roster(uuid,uuid),public.society_team_logs(uuid,uuid) from public,anon,authenticated;
grant execute on function public.society_join_crown(uuid),public.society_team_roster(uuid,uuid),public.society_team_logs(uuid,uuid) to authenticated;

create function public.society_crown_captains_save(p_season uuid,p_team uuid,p_first uuid,p_second uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_manage('crown') or not exists(select 1 from public.crown_teams where id=p_team and season_id=p_season) then raise exception 'Not authorized';end if;
 if p_first is not null and p_first=p_second then raise exception 'Choose two different leaders';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_team::text,0));
 delete from public.society_crown_captains where team_id=p_team;
 perform public.society_crown_captain_set(p_season,p_team,1,p_first);
 perform public.society_crown_captain_set(p_season,p_team,2,p_second);
end$$;
revoke all on function public.society_crown_captains_save(uuid,uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.society_crown_captains_save(uuid,uuid,uuid,uuid) to authenticated;

-- Create all teams in one transaction; preserve other seasons and existing member IDs.
create function public.society_create_monthly_crown(p_month date,p_name text,p_teams text[]) returns uuid language plpgsql security definer set search_path='' as $$
declare season uuid; team text; end_date date:= (p_month+interval '1 month - 1 day')::date;
begin
 if not public.society_manage('crown') then raise exception 'Not authorized';end if;
 if p_month<'2027-01-01' or p_month is null or extract(day from p_month)<>1 or length(trim(p_name)) not between 1 and 100 or cardinality(p_teams) not between 2 and 8 or (extract(month from p_month)=1 and p_month='2027-01-01' and cardinality(p_teams)<>3) or (select count(distinct lower(trim(t))) from unnest(p_teams) t)<>cardinality(p_teams) or exists(select 1 from unnest(p_teams) t where t is null or length(trim(t)) not between 1 and 80) then raise exception 'Choose a valid month and distinct team names; January 2027 requires three teams';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-crown-seasons',0));
 if exists(select 1 from public.crown_seasons s where (s.starts_on<=end_date and s.ends_on>=p_month) or lower(s.name)=lower(trim(p_name))) then raise exception 'A season already overlaps this month or has that name';end if;
 insert into public.crown_seasons(name,starts_on,ends_on,status) values(trim(p_name),p_month,end_date,'upcoming') returning id into season;
 foreach team in array p_teams loop insert into public.crown_teams(season_id,name,emoji) values(season,trim(team),'♛');end loop;
 return season;
end$$;
create function public.society_assign_crown(p_season uuid,p_team uuid,p_user uuid) returns void language plpgsql security definer set search_path='' as $$
declare e uuid; old_team uuid;
begin
 if not public.society_manage('crown') or not public.society_approved(p_user) or not exists(select 1 from public.crown_teams t join public.crown_seasons s on s.id=t.season_id where t.id=p_team and s.id=p_season and s.starts_on>='2027-01-01' and s.status in('upcoming','active')) then raise exception 'Not authorized or invalid team';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_season||':'||p_user,0));
 select id,team_id into e,old_team from public.crown_enrollments where season_id=p_season and user_id=p_user for update;
 if found then
  if old_team is distinct from p_team and exists(select 1 from public.crown_submissions where season_id=p_season and user_id=p_user) then raise exception 'Cannot reassign after any books are logged; historical team attribution is protected';end if;
  if old_team is distinct from p_team then delete from public.society_crown_captains where season_id=p_season and user_id=p_user;end if;
  update public.crown_enrollments set team_id=p_team,status='approved' where id=e;
 else insert into public.crown_enrollments(user_id,season_id,team_id,status) values(p_user,p_season,p_team,'approved');end if;
end$$;
create function public.society_crown_lifecycle(p_season uuid,p_action text) returns void language plpgsql security definer set search_path='' as $$
declare s public.crown_seasons%rowtype; today date:=(now() at time zone 'America/Chicago')::date;
begin
 if not public.society_manage('crown') then raise exception 'Not authorized';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-crown-seasons',0));
 select * into s from public.crown_seasons where id=p_season and starts_on>='2027-01-01' for update;
 if not found then raise exception 'New season not found';end if;
 if p_action='active' and s.status='upcoming' and today between s.starts_on and s.ends_on and not exists(select 1 from public.crown_seasons where status='active' and id<>p_season) then
  if (select count(*) from public.crown_teams where season_id=p_season)<2 then raise exception 'Create at least two teams';end if;
  if exists(select 1 from public.crown_teams t where t.season_id=p_season and (select count(*) from public.society_crown_captains c join public.crown_enrollments e on e.season_id=c.season_id and e.team_id=c.team_id and e.user_id=c.user_id and e.status='approved' where c.team_id=t.id and public.society_approved(c.user_id))<>2) then raise exception 'Assign two approved leaders to every team before activation';end if;
  update public.crown_seasons set status='active' where id=p_season;
 elsif p_action='completed' and s.status='active' and today>s.ends_on then
  update public.crown_seasons set status='completed' where id=p_season;
 else raise exception 'Season lifecycle action unavailable for this date/status';end if;
end$$;
revoke all on function public.society_create_monthly_crown(date,text,text[]),public.society_assign_crown(uuid,uuid,uuid),public.society_crown_lifecycle(uuid,text) from public,anon,authenticated;
grant execute on function public.society_create_monthly_crown(date,text,text[]),public.society_assign_crown(uuid,uuid,uuid),public.society_crown_lifecycle(uuid,text) to authenticated;

-- Verified production book rules: use a single lock+validation path for member
-- and authorized on-behalf submissions; no auth impersonation or password changes.
create function public.society_submit_crown_for(p_season uuid,p_member uuid,p_title text,p_author text,p_pages integer,p_rating numeric,p_completed date) returns uuid
language plpgsql security definer set search_path='' as $$
declare season public.crown_seasons%rowtype; enrol public.crown_enrollments%rowtype; today date:=(now() at time zone 'America/Chicago')::date; day_total bigint; result uuid;
begin
 if not public.society_approved(auth.uid()) or not public.society_approved(p_member) then raise exception 'Approved campus membership required';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_season||':'||p_member,0));
 perform 1 from auth.users where id=p_member for update;
 select * into season from public.crown_seasons where id=p_season for share;
 if not found or season.starts_on<'2027-01-01' or season.status<>'active' or today not between season.starts_on and season.ends_on then raise exception 'Book logging is only open in an active current Crown season';end if;
 select * into enrol from public.crown_enrollments where season_id=p_season and user_id=p_member and status='approved' and team_id is not null for share;
 if not found or not (p_member=auth.uid() or public.society_manage('crown') or public.society_team_leader(p_season,enrol.team_id)) then raise exception 'Only the member, their team leader, or approved Crown HQ can submit this log';end if;
 if coalesce(length(trim(p_title)),0) not between 1 and 250 or coalesce(length(trim(p_author)),0) not between 1 and 250 or p_pages is null or p_pages not between 1 and 1000 or p_rating is not null and p_rating not between 0 and 5 then raise exception 'Valid book title/author, 1–1000 pages, and rating 0–5 are required';end if;
 if p_completed is null or p_completed not between season.starts_on and season.ends_on or p_completed>today or today>p_completed+3 then raise exception 'Log a completed book within three days and during this season';end if;
 if exists(select 1 from public.crown_submissions s where s.user_id=p_member and s.season_id=p_season and s.status='eligible' and lower(trim(s.book_title))=lower(trim(p_title)) and lower(trim(s.book_author))=lower(trim(p_author))) then raise exception 'This book was already logged this month';end if;
 select coalesce(sum(s.pages_read),0) into day_total from public.crown_submissions s where s.user_id=p_member and s.status='eligible' and (s.created_at at time zone 'America/Chicago')::date=today;
 if day_total+p_pages>1000 then raise exception 'Daily limit exceeded. A Bestie may log at most 1000 pages per day';end if;
 insert into public.crown_submissions(season_id,enrollment_id,user_id,team_id,book_title,book_author,pages_read,rating,completed_on,status)
 values(p_season,enrol.id,p_member,enrol.team_id,trim(p_title),trim(p_author),p_pages,p_rating,p_completed,'eligible') returning id into result;
 if p_member<>auth.uid() then
 insert into public.society_crown_audit(season_id,record_id,actor_id,action,after_row) select p_season,result,auth.uid(),'add for member',to_jsonb(s) from public.crown_submissions s where s.id=result;
 end if;
 return result;
end$$;
revoke all on function public.society_submit_crown_for(uuid,uuid,text,text,integer,numeric,date) from public,anon,authenticated;
grant execute on function public.society_submit_crown_for(uuid,uuid,text,text,integer,numeric,date) to authenticated;

-- Journal rows remain owner-only under the existing RLS. Only public review
-- fields leave the server via this narrowly projected RPC; private_notes never do.
create function public.society_public_reviews(p_limit integer default 24,p_offset integer default 0) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if not public.society_approved(auth.uid()) then raise exception 'Approved membership required';end if;
 if p_limit is null or p_offset is null or p_limit not between 1 and 50 or p_offset not between 0 and 10000 then raise exception 'Invalid page';end if;
 return coalesce((select jsonb_agg(to_jsonb(r) order by r.created_at desc,r.id) from (
 select j.id,j.book_id,b.title,b.author,p.display_name,j.rating,j.review_text,j.has_spoilers,j.created_at
 from public.library_journal_entries j join public.library_books b on b.id=j.book_id join public.profiles p on p.id=j.user_id
 where j.visibility='public' and nullif(trim(j.review_text),'') is not null and p.membership_status='approved'
 order by j.created_at desc,j.id limit p_limit offset p_offset) r),'[]'::jsonb);
end$$;
revoke all on function public.society_public_reviews(integer,integer) from public,anon,authenticated;
grant execute on function public.society_public_reviews(integer,integer) to authenticated;

-- 2027 privacy gate: retain historical access and route the current competition
-- through own-team or authorized Council score paths.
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

-- Backward-compatible replacements of the exact audited production routines.
CREATE OR REPLACE FUNCTION public.submit_crown_book(p_season_id uuid, p_book_title text, p_book_author text, p_pages_read integer, p_rating numeric, p_completed_on date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_enrollment_id uuid;
  v_team_id uuid;
  v_starts_on date;
  v_ends_on date;
  v_season_status text;
  v_submission_id uuid;
  v_today date;
  v_daily_pages bigint;
BEGIN
  IF public.society_is_new_crown(p_season_id) THEN RETURN public.society_submit_crown_for(p_season_id,auth.uid(),p_book_title,p_book_author,p_pages_read,p_rating,p_completed_on); END IF;

  IF v_user_id IS NULL
     OR NOT public.is_approved_bestie()
  THEN
    RAISE EXCEPTION
      'Approved campus membership is required.';
  END IF;

  SELECT starts_on, ends_on, status
  INTO v_starts_on, v_ends_on, v_season_status
  FROM public.crown_seasons
  WHERE id = p_season_id
  FOR SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Monthly Crown season not found.';
  END IF;

  IF v_season_status <> 'active' THEN
    RAISE EXCEPTION
      'Book submissions are only open during an active Crown season.';
  END IF;

  SELECT e.id, e.team_id
  INTO v_enrollment_id, v_team_id
  FROM public.crown_enrollments e
  JOIN public.crown_teams t
    ON t.id = e.team_id
   AND t.season_id = e.season_id
  WHERE e.user_id = v_user_id
    AND e.season_id = p_season_id
    AND e.status = 'approved'
  LIMIT 1;

  IF v_enrollment_id IS NULL THEN
    RAISE EXCEPTION
      'You are not approved for this Crown season.';
  END IF;

  IF p_book_title IS NULL
     OR char_length(btrim(p_book_title)) NOT BETWEEN 1 AND 250
     OR p_book_author IS NULL
     OR char_length(btrim(p_book_author)) NOT BETWEEN 1 AND 250
  THEN
    RAISE EXCEPTION
      'A valid book title and author are required.';
  END IF;

  IF p_pages_read IS NULL
     OR p_pages_read NOT BETWEEN 1 AND 1000
  THEN
    RAISE EXCEPTION
      'Pages must be between 1 and 1000.';
  END IF;

  IF p_rating IS NOT NULL
     AND p_rating NOT BETWEEN 0 AND 5
  THEN
    RAISE EXCEPTION
      'Rating must be between 0 and 5.';
  END IF;

  v_today :=
    (now() AT TIME ZONE 'America/Chicago')::date;

  IF p_completed_on IS NULL
     OR p_completed_on < v_starts_on
     OR p_completed_on > v_ends_on
     OR p_completed_on > v_today
  THEN
    RAISE EXCEPTION
      'Completion date must be within the season and not in the future.';
  END IF;

  IF v_today > p_completed_on + 3 THEN
    RAISE EXCEPTION
      'Books must be logged within 3 days of completion.';
  END IF;

  -- Serialize submissions by the same Bestie.
  PERFORM 1
  FROM auth.users
  WHERE id = v_user_id
  FOR UPDATE;

  -- Prevent duplicate books within this season.
  IF EXISTS (
    SELECT 1
    FROM public.crown_submissions s
    WHERE s.user_id = v_user_id
      AND s.season_id = p_season_id
      AND s.status = 'eligible'
      AND lower(btrim(s.book_title)) =
          lower(btrim(p_book_title))
      AND lower(btrim(s.book_author)) =
          lower(btrim(p_book_author))
  ) THEN
    RAISE EXCEPTION
      'You have already logged this book this month.';
  END IF;

  -- Count all eligible pages submitted today,
  -- using Central Time rather than completion date.
  SELECT COALESCE(SUM(s.pages_read), 0)
  INTO v_daily_pages
  FROM public.crown_submissions s
  WHERE s.user_id = v_user_id
    AND s.status = 'eligible'
    AND s.created_at >=
      (v_today::timestamp AT TIME ZONE 'America/Chicago')
    AND s.created_at <
      ((v_today + 1)::timestamp AT TIME ZONE 'America/Chicago');

  IF v_daily_pages + p_pages_read > 1000 THEN
    RAISE EXCEPTION
      'Daily limit exceeded. You can log a maximum of 1000 pages per day.';
  END IF;

  INSERT INTO public.crown_submissions (
    season_id,
    enrollment_id,
    user_id,
    team_id,
    book_title,
    book_author,
    pages_read,
    rating,
    completed_on,
    status
  )
  VALUES (
    p_season_id,
    v_enrollment_id,
    v_user_id,
    v_team_id,
    btrim(p_book_title),
    btrim(p_book_author),
    p_pages_read,
    p_rating,
    p_completed_on,
    'eligible'
  )
  RETURNING id INTO v_submission_id;

  RETURN v_submission_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_crown_team_leaderboard(p_season_id uuid)
 RETURNS TABLE(team_id uuid, team_name text, team_emoji text, total_pages bigint, books_logged bigint, contributing_members bigint)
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
    t.id,
    t.name,
    t.emoji,
    COALESCE(SUM(sub.pages_read), 0)::bigint,
    COUNT(sub.id)::bigint,
    COUNT(DISTINCT sub.user_id)::bigint
  FROM public.crown_teams t
  LEFT JOIN public.crown_submissions sub
    ON sub.team_id = t.id
   AND sub.season_id = p_season_id
   AND sub.status = 'eligible'
  WHERE t.season_id = p_season_id
    AND (NOT public.society_is_new_crown(p_season_id) OR public.society_manage('crown') OR t.id=public.society_my_team(p_season_id))
  GROUP BY t.id, t.name, t.emoji
  ORDER BY
    COALESCE(SUM(sub.pages_read), 0) DESC,
    t.name ASC;

END;
$function$;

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

CREATE OR REPLACE FUNCTION public.review_crown_submission(p_submission_id uuid, p_status text, p_pages_read integer, p_staff_note text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF EXISTS(SELECT 1 FROM public.crown_submissions cs WHERE cs.id=p_submission_id AND public.society_is_new_crown(cs.season_id)) THEN RAISE EXCEPTION 'Use the new High Council Crown log correction tool'; END IF;

  IF auth.uid() IS NULL
     OR NOT public.is_campus_staff()
  THEN
    RAISE EXCEPTION
      'Campus staff access required.';
  END IF;

  IF p_status IS NULL
     OR p_status NOT IN ('eligible', 'voided')
  THEN
    RAISE EXCEPTION
      'Invalid submission status.';
  END IF;

  IF p_pages_read IS NULL
     OR p_pages_read NOT BETWEEN 1 AND 10000
  THEN
    RAISE EXCEPTION
      'Invalid page count.';
  END IF;

  UPDATE public.crown_submissions
  SET
    status = p_status,
    pages_read = p_pages_read,
    staff_note = p_staff_note,
    reviewed_by = auth.uid(),
    reviewed_at = now(),
    updated_at = now()
  WHERE id = p_submission_id;

  RETURN FOUND;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_assign_crown_dorm(p_season_id uuid, p_user_id uuid, p_team_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_enrollment_id uuid;
  v_count integer;
BEGIN
  IF public.society_is_new_crown(p_season_id) THEN PERFORM public.society_assign_crown(p_season_id,p_team_id,p_user_id); RETURN; END IF;
  IF auth.uid() IS NULL OR NOT public.is_campus_admin() THEN
    RAISE EXCEPTION
      'Only campus administrators can assign dorm residents';
  END IF;

  IF p_season_id IS NULL
     OR p_user_id IS NULL
     OR p_team_id IS NULL THEN
    RAISE EXCEPTION
      'Season, member and team are required';
  END IF;

  -- Serialize changes for this member and season.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      p_season_id::text || ':' || p_user_id::text,
      0
    )
  );

  IF NOT EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = p_user_id
      AND membership_status = 'approved'
  ) THEN
    RAISE EXCEPTION
      'Only approved campus members can be assigned';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.crown_seasons
    WHERE id = p_season_id
  ) THEN
    RAISE EXCEPTION
      'Monthly Crown season not found';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.crown_teams
    WHERE id = p_team_id
      AND season_id = p_season_id
  ) THEN
    RAISE EXCEPTION
      'Selected team does not belong to this season';
  END IF;

  -- UUID-safe enrollment lookup.
  SELECT count(*)
  INTO v_count
  FROM public.crown_enrollments
  WHERE user_id = p_user_id
    AND season_id = p_season_id;

  IF v_count > 1 THEN
    RAISE EXCEPTION
      'Multiple enrollment records found for this member and season; reconcile them first';
  END IF;

  IF v_count = 0 THEN
    INSERT INTO public.crown_enrollments
      (user_id, season_id, team_id, status)
    VALUES
      (p_user_id, p_season_id, p_team_id, 'approved')
    RETURNING id INTO v_enrollment_id;

  ELSE
    SELECT id
    INTO STRICT v_enrollment_id
    FROM public.crown_enrollments
    WHERE user_id = p_user_id
      AND season_id = p_season_id;

    UPDATE public.crown_enrollments
    SET team_id = p_team_id,
        status = 'approved'
    WHERE id = v_enrollment_id;
  END IF;

  -- Preserve earned pages when transferring a resident.
  -- Existing submissions follow the member to their new team.
  UPDATE public.crown_submissions
  SET team_id = p_team_id,
      enrollment_id = v_enrollment_id,
      updated_at = now()
  WHERE season_id = p_season_id
    AND user_id = p_user_id
    AND (
      team_id IS DISTINCT FROM p_team_id
      OR enrollment_id IS DISTINCT FROM v_enrollment_id
    );
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_unassign_crown_dorm(p_season_id uuid, p_user_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_enrollment public.crown_enrollments%ROWTYPE;
BEGIN
  IF public.society_is_new_crown(p_season_id) THEN RAISE EXCEPTION 'Use the new Crown roster; historical team attribution must be retained'; END IF;

  -- Only authorized campus administrators.
  IF auth.uid() IS NULL
     OR NOT public.is_campus_admin() THEN

    RAISE EXCEPTION
      'Only Campus administrators can remove dorm assignments.'
      USING ERRCODE = '42501';

  END IF;

  -- Find the member's existing enrollment.
  SELECT *
  INTO v_enrollment
  FROM public.crown_enrollments
  WHERE season_id = p_season_id
    AND user_id = p_user_id
  FOR UPDATE;

  -- Verify an approved dorm assignment exists.
  IF NOT FOUND
     OR v_enrollment.team_id IS NULL
     OR v_enrollment.status <> 'approved' THEN

    RETURN jsonb_build_object(
      'success', false,
      'message', 'No approved dorm assignment was found.'
    );

  END IF;

  -- Remove dorm assignment while keeping
  -- the enrollment and reading history.
  UPDATE public.crown_enrollments
  SET
    team_id = NULL,
    status = 'pending'
  WHERE id = v_enrollment.id;

  RETURN jsonb_build_object(
    'success', true,
    'message', 'Dorm assignment removed; enrollment retained.'
  );

EXCEPTION
  WHEN not_null_violation OR check_violation THEN

    RAISE EXCEPTION
      'Current enrollment constraints do not allow an unassigned pending resident. Inspect crown_enrollments constraints before changing the schema.';

END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_activate_crown_season(p_season_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_season record;
BEGIN
  IF public.society_is_new_crown(p_season_id) THEN PERFORM public.society_crown_lifecycle(p_season_id,'active'); RETURN true; END IF;
  IF auth.uid() IS NULL
     OR NOT public.is_campus_admin() THEN
    RAISE EXCEPTION
      'Campus administrator access required';
  END IF;

  IF p_season_id IS NULL THEN
    RAISE EXCEPTION 'Season is required';
  END IF;

  SELECT id, status, starts_on, ends_on
  INTO v_season
  FROM public.crown_seasons
  WHERE id = p_season_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Monthly Crown season not found';
  END IF;

  IF v_season.status <> 'upcoming' THEN
    RAISE EXCEPTION
      'Only upcoming seasons can be activated';
  END IF;

  IF CURRENT_DATE < v_season.starts_on THEN
    RAISE EXCEPTION
      'This season cannot be activated before its start date';
  END IF;

  IF CURRENT_DATE > v_season.ends_on THEN
    RAISE EXCEPTION
      'This season has already passed its end date';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.crown_teams
    WHERE season_id = p_season_id
  ) THEN
    RAISE EXCEPTION
      'Create at least one team before activating the season';
  END IF;

  UPDATE public.crown_seasons
  SET status = 'active'
  WHERE id = p_season_id;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_complete_crown_season(p_season_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_season record;
BEGIN
  IF public.society_is_new_crown(p_season_id) THEN PERFORM public.society_crown_lifecycle(p_season_id,'completed'); RETURN true; END IF;
  IF auth.uid() IS NULL
     OR NOT public.is_campus_admin() THEN
    RAISE EXCEPTION
      'Campus administrator access required';
  END IF;

  IF p_season_id IS NULL THEN
    RAISE EXCEPTION 'Season is required';
  END IF;

  SELECT id, status, ends_on
  INTO v_season
  FROM public.crown_seasons
  WHERE id = p_season_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Monthly Crown season not found';
  END IF;

  IF v_season.status <> 'active' THEN
    RAISE EXCEPTION
      'Only active seasons can be completed';
  END IF;

  IF CURRENT_DATE < v_season.ends_on THEN
    RAISE EXCEPTION
      'This season cannot be completed before its end date';
  END IF;

  UPDATE public.crown_seasons
  SET status = 'completed'
  WHERE id = p_season_id;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_create_crown_season(p_name text, p_starts_on date, p_ends_on date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_id uuid;
  v_name text := pg_catalog.btrim(p_name);
BEGIN
  IF p_starts_on>='2027-01-01' THEN RAISE EXCEPTION 'Create the season and teams in the new High Council'; END IF;
  IF auth.uid() IS NULL
     OR NOT public.is_campus_admin() THEN
    RAISE EXCEPTION 'Campus administrator access required';
  END IF;

  IF v_name IS NULL
     OR pg_catalog.char_length(v_name) NOT BETWEEN 1 AND 100 THEN
    RAISE EXCEPTION 'Season name must contain 1 to 100 characters';
  END IF;

  IF p_starts_on IS NULL OR p_ends_on IS NULL
     OR p_ends_on < p_starts_on THEN
    RAISE EXCEPTION 'Enter valid season dates';
  END IF;

  IF p_starts_on <= CURRENT_DATE THEN
    RAISE EXCEPTION 'New seasons must begin in the future';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.crown_seasons
    WHERE pg_catalog.lower(name) = pg_catalog.lower(v_name)
  ) THEN
    RAISE EXCEPTION 'A Crown season already has this name';
  END IF;

  INSERT INTO public.crown_seasons (
    name, starts_on, ends_on, status
  )
  VALUES (
    v_name, p_starts_on, p_ends_on, 'upcoming'
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_update_crown_season(p_season_id uuid, p_name text, p_starts_on date, p_ends_on date)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_name text := pg_catalog.btrim(p_name);
  v_status text;
BEGIN
  IF public.society_is_new_crown(p_season_id) OR p_starts_on>='2027-01-01' THEN RAISE EXCEPTION '2027 seasons are managed in the new High Council'; END IF;
  IF auth.uid() IS NULL
     OR NOT public.is_campus_admin() THEN
    RAISE EXCEPTION 'Campus administrator access required';
  END IF;

  IF p_season_id IS NULL THEN
    RAISE EXCEPTION 'Season is required';
  END IF;

  IF v_name IS NULL
     OR pg_catalog.char_length(v_name) NOT BETWEEN 1 AND 100 THEN
    RAISE EXCEPTION 'Season name must contain 1 to 100 characters';
  END IF;

  IF p_starts_on IS NULL OR p_ends_on IS NULL
     OR p_ends_on < p_starts_on THEN
    RAISE EXCEPTION 'Enter valid season dates';
  END IF;

  SELECT status INTO v_status
  FROM public.crown_seasons
  WHERE id = p_season_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Crown season not found';
  END IF;

  IF v_status <> 'upcoming' THEN
    RAISE EXCEPTION 'Only upcoming seasons can be edited';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.crown_enrollments
    WHERE season_id = p_season_id
  ) OR EXISTS (
    SELECT 1 FROM public.crown_submissions
    WHERE season_id = p_season_id
  ) THEN
    RAISE EXCEPTION
      'Season has participant or submission history; editing is locked';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.crown_seasons
    WHERE id <> p_season_id
      AND pg_catalog.lower(name) = pg_catalog.lower(v_name)
  ) THEN
    RAISE EXCEPTION 'A Crown season already has this name';
  END IF;

  UPDATE public.crown_seasons
  SET name = v_name,
      starts_on = p_starts_on,
      ends_on = p_ends_on
  WHERE id = p_season_id;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_create_crown_team(p_season_id uuid, p_name text, p_emoji text DEFAULT '👑'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_id uuid;
  v_name text := pg_catalog.btrim(p_name);
  v_emoji text := COALESCE(
    NULLIF(pg_catalog.btrim(p_emoji), ''),
    '👑'
  );
  v_status text;
BEGIN
  IF public.society_is_new_crown(p_season_id) THEN RAISE EXCEPTION 'Create 2027 teams with the new monthly season'; END IF;
  IF auth.uid() IS NULL
     OR NOT public.is_campus_admin() THEN
    RAISE EXCEPTION 'Campus administrator access required';
  END IF;

  IF v_name IS NULL
     OR pg_catalog.char_length(v_name) NOT BETWEEN 1 AND 100 THEN
    RAISE EXCEPTION 'Team name must contain 1 to 100 characters';
  END IF;

  IF pg_catalog.char_length(v_emoji) > 20 THEN
    RAISE EXCEPTION 'Team emoji is too long';
  END IF;

  SELECT status INTO v_status
  FROM public.crown_seasons
  WHERE id = p_season_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Crown season not found';
  END IF;

  IF v_status <> 'upcoming' THEN
    RAISE EXCEPTION 'Teams can only be created for upcoming seasons';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.crown_teams
    WHERE season_id = p_season_id
      AND pg_catalog.lower(name) = pg_catalog.lower(v_name)
  ) THEN
    RAISE EXCEPTION 'This season already has a team with that name';
  END IF;

  INSERT INTO public.crown_teams (
    season_id, name, emoji
  )
  VALUES (
    p_season_id, v_name, v_emoji
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.notify_crown_leaderboard_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_season_id uuid;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_season_id := OLD.season_id;
  ELSE
    v_season_id := NEW.season_id;
  END IF;

  IF public.society_is_new_crown(v_season_id) THEN RETURN COALESCE(NEW,OLD); END IF;

  PERFORM realtime.send(
    jsonb_build_object(
      'season_id', v_season_id,
      'event', 'leaderboard_changed'
    ),
    'leaderboard_changed',
    'crown-leaderboard-' || v_season_id::text,
    false
  );

  RETURN COALESCE(NEW, OLD);
END;
$function$;

-- A final safety check stops activation if an unknown browser-callable definer RPC
-- references raw Crown submissions. No database rows are included in the output.
do $$
declare unknown_name text;
begin
 select p.oid::regprocedure::text into unknown_name
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.prokind='f' and p.prosecdef and p.prosrc ilike '%crown_submissions%'
 and (has_function_privilege('authenticated',p.oid,'execute') or has_function_privilege('anon',p.oid,'execute'))
 and p.proname not like 'society\_%'
 and p.proname not in ('submit_crown_book','review_crown_submission','get_crown_team_leaderboard','get_crown_member_leaderboard','admin_assign_crown_dorm','admin_update_crown_season','admin_unassign_crown_dorm','notify_crown_leaderboard_change') limit 1;
 if unknown_name is not null then raise exception 'Unexpected Crown RPC requires review: %',unknown_name;end if;
end$$;
-- pg_cron was confirmed installed in the production preflight. Hourly Chicago-aware
-- check publishes no more than one weekly snapshot per active season.
select cron.schedule('bestie-society-weekly-crown','5 * * * *','select public.society_publish_due_reports()');
commit;

-- A plain installation confirmation, without account data or production counts.
select 'Society database installed' as society_activation;
