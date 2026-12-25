-- Golden Oath: earned Everglows only, separate raffle entry allowance, private
-- member stats, weighted external wheel, distinct recorded & notified winners.
begin;
alter table public.society_shop_items add column if not exists raffle_month date;
alter table public.society_shop_items add column if not exists raffle_draw_at timestamptz;
alter table public.society_shop_items add column if not exists raffle_winner_count integer;
do $guard$
declare r record;
begin
 for r in select conname from pg_constraint where conrelid='public.society_shop_items'::regclass and contype='c'
  and pg_get_constraintdef(oid) like '%per_member_limit%' and pg_get_constraintdef(oid) like '%ticket%' and pg_get_constraintdef(oid) not like '%raffle_month%'
 loop execute format('alter table public.society_shop_items drop constraint %I',r.conname); end loop;
 if not exists(select 1 from pg_constraint where conrelid='public.society_shop_items'::regclass and conname='society_raffle_configuration') then
  alter table public.society_shop_items add constraint society_raffle_configuration check(
   (raffle_month is null and raffle_draw_at is null and raffle_winner_count is null and (kind<>'ticket' or per_member_limit is not null))
   or (kind='ticket' and monthly and raffle_month is not null and extract(day from raffle_month)=1
    and raffle_draw_at is not null and raffle_winner_count is not null and raffle_winner_count between 1 and 20
    and opens_at is not null and closes_at is not null and (opens_at at time zone 'America/Chicago')::date>=raffle_month
    and raffle_draw_at>=closes_at and (raffle_draw_at at time zone 'America/Chicago')::date<(raffle_month+interval '1 month')::date));
 end if;
end
$guard$;
create unique index if not exists society_one_golden_oath_per_month on public.society_shop_items(raffle_month) where raffle_month is not null;
create table if not exists public.society_raffle_purchases(
 user_id uuid not null references public.profiles(id), request_key uuid not null, item_id uuid not null references public.society_shop_items(id),
 quantity integer not null check(quantity between 1 and 100), total bigint not null check(total>0), created_at timestamptz not null default now(), primary key(user_id,request_key)
);
create table if not exists public.society_raffle_winners(
 item_id uuid not null references public.society_shop_items(id), user_id uuid not null references public.profiles(id),
 slot integer not null check(slot>0), recorded_by uuid not null, created_at timestamptz not null default now(),
 primary key(item_id,slot), unique(item_id,user_id)
);
alter table public.society_raffle_purchases enable row level security;
alter table public.society_raffle_winners enable row level security;
revoke all on public.society_raffle_purchases,public.society_raffle_winners from public,anon,authenticated;
grant select on public.society_raffle_winners to authenticated;
drop policy if exists raffle_hq_read on public.society_raffle_winners;
create policy raffle_hq_read on public.society_raffle_winners for select to authenticated using(public.society_manage('treasury'));

-- Preserve existing checkout for ordinary items. Configured raffles use the
-- dedicated atomic checkout instead; they do not consume ordinary slots.
do $patch$
declare src text; oldcap text:=$a$where user_id=u and request_month=m and status<>'declined')>=2$a$;
 newcap text:=$a$where user_id=u and request_month=m and kind<>'ticket' and status<>'declined')>=2$a$;
 anchor text:=$a$ if w.balance-w.reserved<i.price then raise exception 'Not enough available Everglows';end if;$a$;
begin
 src:=pg_get_functiondef('public.society_checkout(uuid,uuid,jsonb)'::regprocedure);
 if position(newcap in src)=0 then
  if position(oldcap in src)=0 then raise exception 'Existing monthly checkout cap not found; apply the prior limit migration';end if;
  src:=replace(src,oldcap,newcap);
 end if;
 if position('Use the Golden Ticket Booth' in src)=0 then
  if position(anchor in src)=0 then raise exception 'Existing checkout balance check not found';end if;
  src:=replace(src,anchor,$a$ if i.kind='ticket' and i.raffle_month is not null then raise exception 'Use the Golden Ticket Booth to purchase raffle tickets';end if;$a$||chr(10)||anchor);
 end if;
 execute src;
end
$patch$;

create or replace function public.society_buy_raffle_tickets(p_item uuid,p_quantity integer,p_request uuid)
returns jsonb language plpgsql security definer set search_path='' as $fn$
declare u uuid:=auth.uid(); i public.society_shop_items%rowtype; w public.society_wallets%rowtype; b public.society_raffle_purchases%rowtype;
 m date:=date_trunc('month',now() at time zone 'America/Chicago')::date; cost bigint; n integer;
begin
 if u is null or public.society_approved(u) is distinct from true then raise exception 'Approved Bestie access required';end if;
 if p_request is null or p_quantity is null or p_quantity not between 1 and 100 then raise exception 'Choose 1 to 100 tickets per transaction';end if;
 insert into public.society_wallets(user_id) values(u) on conflict do nothing;
 select * into w from public.society_wallets where user_id=u for update;
 select * into b from public.society_raffle_purchases where user_id=u and request_key=p_request;
 if found then
  if b.item_id<>p_item or b.quantity<>p_quantity then raise exception 'Request already used for another purchase';end if;
  return jsonb_build_object('quantity',b.quantity,'total',b.total);
 end if;
 select * into i from public.society_shop_items where id=p_item for update;
 if not found or i.kind<>'ticket' or not i.published or i.raffle_month is distinct from m or now()<i.opens_at or now()>=i.closes_at then raise exception 'This Golden Oath is not accepting entries';end if;
 if i.stock is not null and i.stock<p_quantity then raise exception 'Not enough tickets remain';end if;
 if i.per_member_limit is not null and (select count(*) from public.society_orders where item_id=i.id and user_id=u and status='fulfilled')+p_quantity>i.per_member_limit then raise exception 'Ticket limit reached';end if;
 cost:=i.price::bigint*p_quantity;
 if w.balance-w.reserved<cost then raise exception 'Not enough available Everglows';end if;
 insert into public.society_raffle_purchases(user_id,request_key,item_id,quantity,total) values(u,p_request,i.id,p_quantity,cost);
 for n in 1..p_quantity loop
  insert into public.society_orders(user_id,item_id,item_name,kind,price,request_month,status,request_key)
  values(u,i.id,i.name,'ticket',i.price,m,'fulfilled',md5(u::text||':'||p_request::text||':'||n::text)::uuid);
 end loop;
 update public.society_wallets set balance=balance-cost where user_id=u;
 if i.stock is not null then update public.society_shop_items set stock=stock-p_quantity where id=i.id;end if;
 insert into public.society_ledger(user_id,delta,reason,event_key,actor) values(u,-cost,'Golden Oath: '||p_quantity||' ticket(s)','raffle:'||u||':'||p_request,u);
 insert into public.campus_notifications(user_id,title,message,notification_type) values(u,'Golden Tickets Secured!',p_quantity||' entry/entries in '||i.name||' are yours. Good luck, Bestie!','general');
 return jsonb_build_object('quantity',p_quantity,'total',cost);
end
$fn$;

create or replace function public.society_raffle_stats(p_item uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $fn$
declare u uuid:=auth.uid(); m date:=date_trunc('month',now() at time zone 'America/Chicago')::date; own_count bigint; total_count bigint; people bigint;
begin
 if u is null or public.society_approved(u) is distinct from true then raise exception 'Approved Bestie access required';end if;
 if not exists(select 1 from public.society_shop_items where id=p_item and published and raffle_month=m and kind='ticket') then return null;end if;
 select count(*) filter(where user_id=u),count(*),count(distinct user_id) into own_count,total_count,people
 from public.society_orders where item_id=p_item and kind='ticket' and status='fulfilled' and request_month=m;
 return jsonb_build_object('my_tickets',own_count,'total_tickets',total_count,'unique_besties',people,'won',exists(select 1 from public.society_raffle_winners where item_id=p_item and user_id=u));
end
$fn$;
create or replace function public.society_record_raffle_winner(p_item uuid,p_user uuid)
returns integer language plpgsql security definer set search_path='' as $fn$
declare i public.society_shop_items%rowtype; n integer;
begin
 if public.society_manage('treasury') is distinct from true then raise exception 'Treasury permission required';end if;
 select * into i from public.society_shop_items where id=p_item for update;
 if not found or i.raffle_month is null or not i.published or now()<i.raffle_draw_at or now()<i.closes_at then raise exception 'The draw is not open yet';end if;
 if exists(select 1 from public.society_raffle_winners where item_id=p_item and user_id=p_user) then raise exception 'This Bestie has already won this raffle';end if;
 if not exists(select 1 from public.society_orders where item_id=p_item and user_id=p_user and kind='ticket' and status='fulfilled' and request_month=i.raffle_month) then raise exception 'No eligible entry';end if;
 select count(*)::integer+1 into n from public.society_raffle_winners where item_id=p_item;
 if n>i.raffle_winner_count then raise exception 'All winner slots are filled';end if;
 insert into public.society_raffle_winners(item_id,user_id,slot,recorded_by) values(p_item,p_user,n,auth.uid());
 insert into public.campus_notifications(user_id,title,message,notification_type)
 values(p_user,'You Won the Golden Oath!', 'Congratulations, Bestie! You won a prize in '||i.name||'. The High Council will contact you with your reward details.','general');
 return n;
end
$fn$;
revoke all on function public.society_buy_raffle_tickets(uuid,integer,uuid),public.society_raffle_stats(uuid),public.society_record_raffle_winner(uuid,uuid) from public,anon,authenticated;
grant execute on function public.society_buy_raffle_tickets(uuid,integer,uuid),public.society_raffle_stats(uuid),public.society_record_raffle_winner(uuid,uuid) to authenticated;

-- Once entries exist, the raffle cannot be reused as next month's listing.
create or replace function public.society_lock_raffle_identity() returns trigger language plpgsql security definer set search_path='' as $fn$
begin
 if old.raffle_month is not null and (new.raffle_month is distinct from old.raffle_month or new.kind is distinct from old.kind)
 and exists(select 1 from public.society_orders where item_id=old.id) then raise exception 'Create a new monthly raffle; existing entries belong to their original month';end if;
 return new;
end
$fn$;
revoke all on function public.society_lock_raffle_identity() from public,anon,authenticated;
drop trigger if exists society_lock_raffle_identity on public.society_shop_items;
create trigger society_lock_raffle_identity before update on public.society_shop_items for each row execute function public.society_lock_raffle_identity();

update public.society_shop_items
set name='January Golden Oath',description='Two $50 gift cards. Two different Besties win! Each Golden Ticket is one entry in the January 27 wheel drawing.',
 instructions='Each ticket costs 150 earned Everglows. Multiple tickets are allowed; every ticket is one entry. Entry closes at midnight Central as January 27 begins. HQ draws two distinct winners and notifies each winner in Society Notices.',
 price=150,stock=null,per_member_limit=null,published=true,monthly=true,raffle_month='2027-01-01',
 opens_at='2027-01-01 00:00:00-06',closes_at='2027-01-27 00:00:00-06',raffle_draw_at='2027-01-27 00:00:00-06',raffle_winner_count=2
where id='bba20270-0000-4000-8000-000000000012'::uuid and raffle_month is null
 and not exists(select 1 from public.society_orders where item_id='bba20270-0000-4000-8000-000000000012'::uuid);

notify pgrst,'reload schema';
commit;
select name,price,stock,raffle_month,raffle_winner_count,published,closes_at at time zone 'America/Chicago' as entry_cutoff_ct from public.society_shop_items where raffle_month is not null order by raffle_month;
