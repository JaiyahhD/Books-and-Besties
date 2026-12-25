-- The Bestie Society: private identity lookup, keepsakes, progress and Chronicles.
-- Run after 20270117. Existing accounts, shelves and official announcements remain intact.
begin;
create table if not exists public.society_member_identity (
 user_id uuid primary key references public.profiles(id) on delete cascade,
 facebook_name text check(char_length(facebook_name)<=100),
 share_activity boolean not null default false,
 share_personal_activity boolean not null default false,
 updated_at timestamptz not null default now(),
 check(not share_personal_activity or share_activity)
);
alter table public.society_member_identity enable row level security;
revoke all on public.society_member_identity from public,anon,authenticated;
grant select on public.society_member_identity to authenticated;
drop policy if exists society_identity_own on public.society_member_identity;
create policy society_identity_own on public.society_member_identity for select to authenticated using(user_id=auth.uid() and public.society_approved(auth.uid()));

create or replace function public.society_save_member_identity(p_facebook_name text,p_share_activity boolean,p_share_personal_activity boolean)
returns void language plpgsql security definer set search_path='' as $fn$
begin
 if public.society_approved(auth.uid()) is distinct from true then raise exception 'Approved membership required';end if;
 if char_length(btrim(coalesce(p_facebook_name,'')))>100 then raise exception 'Facebook name must be 100 characters or fewer';end if;
 insert into public.society_member_identity(user_id,facebook_name,share_activity,share_personal_activity)
 values(auth.uid(),nullif(btrim(p_facebook_name),''),coalesce(p_share_activity,false),coalesce(p_share_activity,false) and coalesce(p_share_personal_activity,false))
 on conflict(user_id) do update set facebook_name=excluded.facebook_name,share_activity=excluded.share_activity,share_personal_activity=excluded.share_personal_activity,updated_at=now();
end;
$fn$;
create or replace function public.society_staff_member_lookup(p_search text default '',p_status text default 'approved',p_limit integer default 100,p_offset integer default 0,p_ids uuid[] default null)
returns jsonb language plpgsql stable security definer set search_path='' as $fn$
declare result jsonb;
begin
 if public.society_manage('communications') is distinct from true then raise exception 'Approved staff access required';end if;
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (
  select p.id,p.display_name,p.membership_status,p.created_at,i.facebook_name
  from public.profiles p left join public.society_member_identity i on i.user_id=p.id
  where (p_status='all' or p.membership_status::text=p_status)
   and (p_ids is null or p.id=any(p_ids))
   and (strpos(lower(coalesce(p.display_name,'')),lower(btrim(coalesce(p_search,''))))>0
        or strpos(lower(coalesce(i.facebook_name,'')),lower(btrim(coalesce(p_search,''))))>0)
  order by p.display_name,p.id limit greatest(1,least(coalesce(p_limit,100),500)) offset greatest(coalesce(p_offset,0),0)
 ) x;
 return result;
end;
$fn$;
create or replace function public.society_registry_keepsakes(p_ids uuid[])
returns jsonb language plpgsql stable security invoker set search_path='' as $fn$
declare v_id uuid; card jsonb; result jsonb:='[]'::jsonb;
begin
 if public.society_approved(auth.uid()) is distinct from true then raise exception 'Approved membership required';end if;
 if coalesce(cardinality(p_ids),0)>60 then raise exception 'Request up to 60 keepsakes';end if;
 foreach v_id in array coalesce(p_ids,array[]::uuid[]) loop
  if not exists(select 1 from public.profiles where id=v_id and membership_status='approved') then continue;end if;
  begin
   select to_jsonb(public.get_library_card(v_id)) into card;
   if card->>'visibility'='public' or v_id=auth.uid() then
    result:=result||jsonb_build_array(jsonb_build_object('id',v_id,'card',card));
   end if;
  exception when others then
   -- The existing card RPC may deny private keepsakes; do not expose their contents.
   continue;
  end;
 end loop;
 return result;
end;
$fn$;

alter table public.library_shelves add column if not exists reading_progress_pct numeric(5,2) check(reading_progress_pct between 0 and 100),
 add column if not exists society_feed_rating numeric(2,1) check(society_feed_rating between 0.5 and 5 and society_feed_rating*2=trunc(society_feed_rating*2));
alter table public.society_personal_books add column if not exists reading_progress_pct numeric(5,2) check(reading_progress_pct between 0 and 100),
 add column if not exists society_feed_rating numeric(2,1) check(society_feed_rating between 0.5 and 5 and society_feed_rating*2=trunc(society_feed_rating*2));

create table if not exists public.society_reading_activity (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 source_kind text not null check(source_kind in ('catalog','personal')),
 source_id uuid not null,
 shelf_status text not null check(shelf_status in ('want_to_read','currently_reading','completed')),
 book_title text not null,
 book_author text,
 cover_url text,
 rating numeric(2,1) check(rating between 0.5 and 5 and rating*2=trunc(rating*2)),
 created_at timestamptz not null default now()
);
create index if not exists society_reading_activity_timeline on public.society_reading_activity(created_at desc,id desc);
create index if not exists society_reading_activity_source on public.society_reading_activity(user_id,source_kind,source_id,created_at desc);
alter table public.society_reading_activity enable row level security;
revoke all on public.society_reading_activity from public,anon,authenticated;
create or replace function public.society_record_reading_activity()
returns trigger language plpgsql security definer set search_path='' as $fn$
declare kind text:=case when tg_table_name='society_personal_books' then 'personal' else 'catalog' end;
 title text; author text; cover text; prefs public.society_member_identity%rowtype; event_status text;
begin
 if tg_op='DELETE' then
  delete from public.society_reading_activity where user_id=old.user_id and source_kind=kind and source_id=old.id;
  return old;
 end if;
 if coalesce(current_setting('bb.society_transfer',true),'')<>'' then return new;end if;
 select * into prefs from public.society_member_identity where user_id=new.user_id;
 if not found or not prefs.share_activity or (kind='personal' and not prefs.share_personal_activity) or public.society_approved(new.user_id) is distinct from true then return new;end if;
 event_status:=new.shelf_status::text;
 if event_status not in ('want_to_read','currently_reading','completed') then return new;end if;
 if tg_op='UPDATE' then
  if new.shelf_status is not distinct from old.shelf_status then
   if event_status='completed' and new.society_feed_rating is distinct from old.society_feed_rating then
    update public.society_reading_activity set rating=new.society_feed_rating where id=(
     select id from public.society_reading_activity where user_id=new.user_id and source_kind=kind and source_id=new.id and shelf_status='completed' order by created_at desc,id desc limit 1);
   end if;
   return new;
  end if;
 end if;
 if kind='personal' then title:=new.title;author:=new.author;cover:=new.cover_url;
 else select b.title,b.author,b.cover_url into title,author,cover from public.library_books b where b.id=new.book_id;end if;
 if title is not null then
  insert into public.society_reading_activity(user_id,source_kind,source_id,shelf_status,book_title,book_author,cover_url,rating)
  values(new.user_id,kind,new.id,event_status,title,author,cover,case when event_status='completed' then new.society_feed_rating end);
 end if;
 return new;
end;
$fn$;
drop trigger if exists society_chronicle_shelf on public.library_shelves;
create trigger society_chronicle_shelf after insert or update or delete on public.library_shelves for each row execute function public.society_record_reading_activity();
drop trigger if exists society_chronicle_personal on public.society_personal_books;
create trigger society_chronicle_personal after insert or update or delete on public.society_personal_books for each row execute function public.society_record_reading_activity();

create or replace function public.society_chronicles(p_limit integer default 20,p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path='' as $fn$
declare result jsonb;
begin
 if public.society_approved(auth.uid()) is distinct from true then raise exception 'Approved membership required';end if;
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from (
  select a.id,a.user_id,p.display_name,a.shelf_status,a.book_title,a.book_author,a.cover_url,a.rating,a.created_at
  from public.society_reading_activity a join public.profiles p on p.id=a.user_id join public.society_member_identity i on i.user_id=a.user_id
  where p.membership_status='approved' and i.share_activity and (a.source_kind='catalog' or i.share_personal_activity)
  order by a.created_at desc,a.id desc limit greatest(1,least(coalesce(p_limit,20),100)) offset greatest(coalesce(p_offset,0),0)
 ) x;
 return result;
end;
$fn$;
create or replace function public.society_chronicle_remove(p_id uuid)
returns void language plpgsql security definer set search_path='' as $fn$
begin
 if public.society_approved(auth.uid()) is distinct from true then raise exception 'Approved membership required';end if;
 delete from public.society_reading_activity where id=p_id and (user_id=auth.uid() or public.society_manage('communications') is true);
 if not found then raise exception 'Post not found or permission denied';end if;
end;
$fn$;
revoke all on function public.society_save_member_identity(text,boolean,boolean),public.society_staff_member_lookup(text,text,integer,integer,uuid[]),public.society_registry_keepsakes(uuid[]),public.society_record_reading_activity(),public.society_chronicles(integer,integer),public.society_chronicle_remove(uuid) from public,anon,authenticated;
grant execute on function public.society_save_member_identity(text,boolean,boolean),public.society_staff_member_lookup(text,text,integer,integer,uuid[]),public.society_registry_keepsakes(uuid[]),public.society_chronicles(integer,integer),public.society_chronicle_remove(uuid) to authenticated;

-- Retain progress and optional public rating when a private entry becomes a catalog shelf.
-- Keep previous private-origin posts private according to the original opt-in. No new post on transfer.
do $patch$
declare src text; ins text:=' insert into public.library_shelves(user_id,book_id,shelf_status,pages_read,started_on,completed_on)'; vals text:=' values(u,target_book,typed_shelf.shelf_status,b.pages_read,b.started_on,b.completed_on);'; del text:=' delete from public.society_personal_books where id=b.id and user_id=u;';
begin
 src:=pg_get_functiondef('public.society_publish_personal_book(uuid)'::regprocedure);
 if position('bb.society_transfer' in src)=0 then
  if position(ins in src)=0 or position(vals in src)=0 or position(del in src)=0 then raise exception 'Personal sharing function changed; inspect before patching';end if;
  src:=replace(src,ins,$p$ perform set_config('bb.society_transfer',b.id::text,true);
 insert into public.library_shelves(user_id,book_id,shelf_status,pages_read,started_on,completed_on,reading_progress_pct,society_feed_rating)$p$);
  src:=replace(src,vals,' values(u,target_book,typed_shelf.shelf_status,b.pages_read,b.started_on,b.completed_on,b.reading_progress_pct,b.society_feed_rating);');
  src:=replace(src,del,del||$p$
 perform set_config('bb.society_transfer','',true);$p$);
  execute src;
 end if;
end
$patch$;
commit;
select 'Bestie Registry' as item,'Public keepsakes ready; private cards protected' as result
union all select 'Private identity','Staff-only Facebook lookup ready'
union all select 'Reading collection','Pages or percent and optional completion rating ready'
union all select 'The Bestie Chronicles','Opt-in status feed ready; no historical posts created';
