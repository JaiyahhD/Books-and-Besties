-- Gilded Vault opening collection, mystery reveals, and themed Society Notices.
-- Run ONCE in the existing Books & Besties Supabase SQL editor. Safe to rerun:
-- existing listing edits, balances, requests, accounts and shipping rows remain untouched.
begin;

-- Store an immutable reveal on each newly redeemed mystery collectible.
alter table public.society_shop_items add column if not exists mystery_rewards text[] not null default '{}'::text[];
alter table public.society_orders add column if not exists revealed_reward text;

create or replace function public.society_reveal_mystery() returns trigger
language plpgsql security definer set search_path='' as $fn$
declare pool text[]; n integer;
begin
 if new.kind <> 'mystery' then return new; end if;
 select array_agg(btrim(v)) into pool
 from public.society_shop_items i cross join lateral unnest(i.mystery_rewards) v
 where i.id=new.item_id and char_length(btrim(v)) between 1 and 100;
 n:=coalesce(cardinality(pool),0);
 if n=0 or n>30 then raise exception 'This mystery treasure is not configured. Please contact HQ.'; end if;
 new.revealed_reward:=pool[1+floor(random()*n)::integer];
 return new;
end;
$fn$;
revoke all on function public.society_reveal_mystery() from public,anon,authenticated;
drop trigger if exists society_vault_mystery_reveal on public.society_orders;
create trigger society_vault_mystery_reveal before insert on public.society_orders
for each row execute function public.society_reveal_mystery();

-- Patch only the existing notification statements. Keep current checkout locks,
-- idempotency, 2-per-month cap, 1 shipped cap, approval, and shipping privacy.
do $patch$
declare src text; old_line text; new_line text;
begin
 src:=pg_get_functiondef('public.society_checkout(uuid,uuid,jsonb)'::regprocedure);
 if position('Two Vault purchases per member per month' in src)=0 then
  raise exception 'Vault monthly cap not found; apply the verified purchase-limit patch first';
 end if;
 old_line:=$old$insert into public.campus_notifications(user_id,title,message,notification_type) values(u,case when shipping then 'Redemption pending' else 'Treasure unlocked' end,case when shipping then i.name||' is awaiting Council approval. Your Everglows are reserved.' else 'You redeemed '||i.name||'!' end,'general');$old$;
 new_line:=$new$insert into public.campus_notifications(user_id,title,message,notification_type) values(u,
  case when shipping then 'Your Treasure Awaits!' else 'Treasure Unlocked!' end,
  case when shipping then i.name||' · Your request has reached the High Council. Your Everglows are safely reserved while we review availability.'
  else i.name||' · Your treasure is now in My Treasures, Bestie!'||coalesce((select ' You discovered '||r.revealed_reward||'!' from public.society_orders r where r.id=o and r.revealed_reward is not null),'') end,'general');$new$;
 if position('Your Treasure Awaits!' in src)=0 then
  if position(old_line in src)=0 then raise exception 'Checkout notification has changed; inspect live function before patching'; end if;
  execute replace(src,old_line,new_line);
 end if;

 src:=pg_get_functiondef('public.society_fulfillment(uuid,text,text,text)'::regprocedure);
 old_line:=$old$insert into public.campus_notifications(user_id,title,message,notification_type) values(u,'Redemption '||p_action,o.item_name||' · '||case when p_action='declined' then 'Your reserved Everglows and monthly slot have been released.' else p_action end,'general');$old$;
 new_line:=$new$insert into public.campus_notifications(user_id,title,message,notification_type) values(u,
  case p_action when 'approved' then 'A Treasure Is Yours!' when 'declined' then 'Not Quite This Time, Bestie!' when 'preparing' then 'A Little Magic Is Being Prepared!' when 'dispatched' then 'Magic Is on the Move!' else 'Treasure Unlocked!' end,
  o.item_name||' · '||case p_action
   when 'approved' then 'The High Council has approved your redemption! Your enchanted treasure is officially yours, Bestie.'
   when 'declined' then 'Unfortunately, we could not fulfill your redemption request. Your Everglows and monthly purchase allowance have been restored.'
   when 'preparing' then 'Your treasure is being carefully prepared for its journey to you.'
   when 'dispatched' then 'Your treasure has departed the Gilded Vault. Keep an eye on your mailbox!'
   else 'Your redemption is complete. Enjoy your treasure, Bestie!' end
   ||coalesce(' From HQ: '||nullif(trim(p_note),''),'')
   ||case when p_action='dispatched' and nullif(trim(p_tracking),'') is not null then ' Tracking: '||trim(p_tracking) else '' end,'general');$new$;
 if position('A Treasure Is Yours!' in src)=0 then
  if position(old_line in src)=0 then raise exception 'Fulfillment notification has changed; inspect live function before patching'; end if;
  execute replace(src,old_line,new_line);
 end if;
end
$patch$;

-- Permanent and January collection. Published digital items open January 1 CT.
-- Physical and giveaway entries remain UNPUBLISHED and zero-stock until HQ
-- specifies the real item, giveaway details, actual quantities and then publishes.
with opening(id,name,description,instructions,kind,price,stock,published,opens_at,closes_at,monthly,per_member_limit,cosmetic_value,mystery_rewards) as (
 values
 ('bba20270-0000-4000-8000-000000000001'::uuid,'Rose Quartz Halo','A rosy enchanted frame for your Society identity.','Open My Treasures and equip the frame.','frame',250,null::integer,true,'2027-01-01 00:00:00-06'::timestamptz,null::timestamptz,false,1,'rose','{}'::text[]),
 ('bba20270-0000-4000-8000-000000000002'::uuid,'Amethyst Halo','A violet enchanted profile frame.','Open My Treasures and equip the frame.','frame',350,null,true,'2027-01-01 00:00:00-06',null,false,1,'violet','{}'::text[]),
 ('bba20270-0000-4000-8000-000000000003'::uuid,'Champagne Crown','A warm gold frame for your Society identity.','Open My Treasures and equip the frame.','frame',450,null,true,'2027-01-01 00:00:00-06',null,false,1,'ivory','{}'::text[]),
 ('bba20270-0000-4000-8000-000000000004'::uuid,'The Rose Reading Room','A soft rose bookshelf background.','Equip in My Treasures, then visit My Bookshelf.','background',350,null,true,'2027-01-01 00:00:00-06',null,false,1,'rose','{}'::text[]),
 ('bba20270-0000-4000-8000-000000000005'::uuid,'The Parchment Library','A warm ivory bookshelf enchantment.','Equip in My Treasures, then visit My Bookshelf.','background',450,null,true,'2027-01-01 00:00:00-06',null,false,1,'ivory','{}'::text[]),
 ('bba20270-0000-4000-8000-000000000006'::uuid,'The Emerald Sanctuary','A rich green bookshelf enchantment.','Equip in My Treasures, then visit My Bookshelf.','background',600,null,true,'2027-01-01 00:00:00-06',null,false,1,'emerald','{}'::text[]),
 ('bba20270-0000-4000-8000-000000000007'::uuid,'The Rootbound Seal','An exclusive emerald profile frame for January’s secret-society edition.','Equip the frame in My Treasures. Yours to keep after January.','frame',400,null,true,'2027-01-01 00:00:00-06','2027-02-01 00:00:00-06',true,1,'emerald','{}'::text[]),
 ('bba20270-0000-4000-8000-000000000008'::uuid,'The Midnight Archives','A midnight-blue and violet bookshelf background from January’s literary world.','Equip the background in My Treasures. Yours to keep after January.','background',550,null,true,'2027-01-01 00:00:00-06','2027-02-01 00:00:00-06',true,1,'midnight','{}'::text[]),
 ('bba20270-0000-4000-8000-000000000009'::uuid,'The Oathkeeper’s Relic','A January-exclusive digital collectible seal honoring the month’s reading adventures.','Your keepsake appears in My Treasures and stays after this edition ends.','monthly_digital',650,null,true,'2027-01-01 00:00:00-06','2027-02-01 00:00:00-06',true,1,null,'{}'::text[]),
 ('bba20270-0000-4000-8000-000000000010'::uuid,'The Bloodmarked Mystery','Unlock one surprise January digital collectible. Every redemption grants a collectible seal; there is no cash, physical prize, or additional currency.','Your randomly chosen collectible name appears in My Treasures after redemption.','mystery',400,null,true,'2027-01-01 00:00:00-06','2027-02-01 00:00:00-06',true,1,null,array['Moonlit Laurel','Crimson Quill','Starlit Oath','Gilded Eclipse']::text[]),
 ('bba20270-0000-4000-8000-000000000011'::uuid,'The January Keepsake','Draft: January’s physical collectible. HQ will identify the item and confirm stock before publishing.','US shipping only. Submit a redemption request; HQ reviews availability before approval.','physical',750,0,false,'2027-01-01 00:00:00-06','2027-01-26 00:00:00-06',true,1,null,'{}'::text[]),
 ('bba20270-0000-4000-8000-000000000012'::uuid,'The Golden Oath','Draft: one entry into a January Society giveaway. HQ will add the giveaway details and entry availability before publishing.','One entry per Bestie. A ticket is not a guaranteed prize.','ticket',500,0,false,'2027-01-01 00:00:00-06','2027-02-01 00:00:00-06',true,1,null,'{}'::text[])
)
insert into public.society_shop_items(id,name,description,instructions,kind,price,stock,published,opens_at,closes_at,monthly,per_member_limit,cosmetic_value,mystery_rewards)
select o.* from opening o where not exists(select 1 from public.society_shop_items i where lower(i.name)=lower(o.name))
on conflict(id) do nothing;

notify pgrst,'reload schema';
commit;

select name,kind,price,case when published then 'Scheduled / published' else 'Draft — HQ stock and details required' end as listing_status,
coalesce(stock::text,'Unlimited'),to_char(closes_at at time zone 'America/Chicago','YYYY-MM-DD HH12:MI AM') as cutoff_ct_exclusive
from public.society_shop_items where id::text like 'bba20270-0000-4000-8000-%'
order by id;
