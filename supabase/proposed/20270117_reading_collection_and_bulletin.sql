-- Private annual goals and reusable personal book tags; full staff bulletin controls.
-- No existing accounts, reading entries, history, notices or balances are removed.
begin;
create table if not exists public.society_reading_goals (
 user_id uuid not null references public.profiles(id) on delete cascade,
 goal_year integer not null check(goal_year between 2000 and 2100),
 book_goal integer check(book_goal between 1 and 10000),
 page_goal integer check(page_goal between 1 and 10000000),
 updated_at timestamptz not null default now(),
 primary key(user_id,goal_year)
);
create table if not exists public.society_reading_tags (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 label text not null check(char_length(btrim(label)) between 1 and 40),
 color text not null default '#DEB5CD' check(color ~ '^#[0-9a-fA-F]{6}$'),
 emoji text not null default '✨' check(char_length(emoji) between 1 and 32),
 created_at timestamptz not null default now(),
 unique(id,user_id)
);
create unique index if not exists society_reading_tags_unique on public.society_reading_tags(user_id,lower(btrim(label)));
create table if not exists public.society_reading_tag_links (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 tag_id uuid not null,
 shelf_id uuid references public.library_shelves(id) on delete cascade,
 personal_id uuid references public.society_personal_books(id) on delete cascade,
 foreign key(tag_id,user_id) references public.society_reading_tags(id,user_id) on delete cascade,
 check((shelf_id is null)<>(personal_id is null))
);
create unique index if not exists society_shelf_tag_unique on public.society_reading_tag_links(shelf_id,tag_id) where shelf_id is not null;
create unique index if not exists society_personal_tag_unique on public.society_reading_tag_links(personal_id,tag_id) where personal_id is not null;
do $pol$
declare t text;
begin
 foreach t in array array['society_reading_goals','society_reading_tags'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select,insert,update,delete on public.%I to authenticated',t);
  execute format('drop policy if exists society_reading_owner on public.%I',t);
  execute format('create policy society_reading_owner on public.%I for all to authenticated using(user_id=auth.uid() and public.society_approved(auth.uid())) with check(user_id=auth.uid() and public.society_approved(auth.uid()))',t);
 end loop;
end
$pol$;
alter table public.society_reading_tag_links enable row level security;
revoke all on public.society_reading_tag_links from public,anon,authenticated;
grant select on public.society_reading_tag_links to authenticated;
drop policy if exists society_reading_links_owner on public.society_reading_tag_links;
create policy society_reading_links_owner on public.society_reading_tag_links for select to authenticated
 using(user_id=auth.uid() and public.society_approved(auth.uid()));

-- Assignment replaces only this member's tags on one owned book, in one transaction.
create or replace function public.society_set_reading_tags(p_shelf uuid,p_personal uuid,p_tags uuid[])
returns void language plpgsql security definer set search_path='' as $fn$
declare u uuid:=auth.uid();
begin
 if u is null or public.society_approved(u) is distinct from true or (p_shelf is null)=(p_personal is null) then raise exception 'Approved member and one book required';end if;
 if p_shelf is not null then
  perform 1 from public.library_shelves where id=p_shelf and user_id=u for update;
 else
  perform 1 from public.society_personal_books where id=p_personal and user_id=u for update;
 end if;
 if not found then raise exception 'Personal collection book not found';end if;
 if coalesce(cardinality(p_tags),0)>100 then raise exception 'Choose at most 100 tags for a book';end if;
 if exists(select 1 from unnest(coalesce(p_tags,'{}'::uuid[])) v(id) where not exists(select 1 from public.society_reading_tags t where t.id=v.id and t.user_id=u)) then raise exception 'Choose only your own tags';end if;
 delete from public.society_reading_tag_links where user_id=u and (shelf_id=p_shelf or personal_id=p_personal);
 insert into public.society_reading_tag_links(user_id,tag_id,shelf_id,personal_id)
 select u,v.id,p_shelf,p_personal from (select distinct unnest(coalesce(p_tags,'{}'::uuid[])) id) v;
end
$fn$;
revoke all on function public.society_set_reading_tags(uuid,uuid,uuid[]) from public,anon,authenticated;
grant execute on function public.society_set_reading_tags(uuid,uuid,uuid[]) to authenticated;

-- A private book shared into the Grand Library becomes a standard shelf record.
-- Transfer its private tag links before the existing function deletes the old row.
do $patch$
declare src text; anchor text:=' delete from public.society_personal_books where id=b.id and user_id=u;';
begin
 src:=pg_get_functiondef('public.society_publish_personal_book(uuid)'::regprocedure);
 if position('update public.society_reading_tag_links' in src)=0 then
  if position(anchor in src)=0 then raise exception 'Personal sharing function changed; inspect before patching';end if;
  src:=replace(src,anchor,$p$ update public.society_reading_tag_links
 set shelf_id=(select id from public.library_shelves where user_id=u and book_id=target_book),personal_id=null
 where user_id=u and personal_id=b.id;
$p$||anchor);
  execute src;
 end if;
end
$patch$;

-- Existing official bulletin controls are extended to every approved admin/moderator.
-- Deleted posts are archived and hidden, never delete previously delivered notices.
create or replace function public.society_bulletin_edit(p_id uuid,p_title text,p_message text)
returns void language plpgsql security definer set search_path='' as $fn$
begin
 if public.society_manage('communications') is distinct from true then raise exception 'Approved staff access required';end if;
 if coalesce(char_length(btrim(p_title)),0) not between 1 and 150 or coalesce(char_length(btrim(p_message)),0) not between 1 and 2000 then raise exception 'Enter title (1–150) and message (1–2000)';end if;
 update public.campus_announcements set title=btrim(p_title),message=btrim(p_message),updated_at=now(),updated_by=auth.uid()
 where id=p_id and society_deleted_at is null;
 if not found then raise exception 'Announcement not found';end if;
end
$fn$;
create or replace function public.society_bulletin_delete(p_id uuid)
returns void language plpgsql security definer set search_path='' as $fn$
begin
 if public.society_manage('communications') is distinct from true then raise exception 'Approved staff access required';end if;
 update public.campus_announcements set publication_status='archived',archived_at=coalesce(archived_at,now()),scheduled_for=null,
  society_deleted_at=now(),society_deleted_by=auth.uid(),updated_at=now(),updated_by=auth.uid()
 where id=p_id and society_deleted_at is null;
 if not found then raise exception 'Announcement not found';end if;
end
$fn$;
revoke all on function public.society_bulletin_edit(uuid,text,text),public.society_bulletin_delete(uuid) from public,anon,authenticated;
grant execute on function public.society_bulletin_edit(uuid,text,text),public.society_bulletin_delete(uuid) to authenticated;

-- Historical housing bulletin: retain audience, pinning and publication state.
-- Staff can see old/unpublished posts and explicitly remove them from both feeds.
alter table public.housing_announcements add column if not exists society_deleted_at timestamptz;
alter table public.housing_announcements add column if not exists society_deleted_by uuid references public.profiles(id);
drop policy if exists society_housing_bulletin_staff_read on public.housing_announcements;
create policy society_housing_bulletin_staff_read on public.housing_announcements for select to authenticated
 using(public.society_manage('communications') and society_deleted_at is null);
grant select on public.housing_announcements to authenticated;
create or replace function public.society_housing_bulletin_write(p_action text,p_id uuid default null,p_title text default null,p_content text default null,p_dorm uuid default null,p_pinned boolean default false)
returns uuid language plpgsql security definer set search_path='' as $fn$
declare result uuid;
begin
 if public.society_manage('communications') is distinct from true then raise exception 'Approved staff access required';end if;
 if p_action in('create','edit') and (coalesce(char_length(btrim(p_title)),0) not between 1 and 200 or coalesce(char_length(btrim(p_content)),0) not between 1 and 5000) then raise exception 'Enter title (1–200) and content (1–5000)';end if;
 case p_action
 when 'create' then
  insert into public.housing_announcements(dorm_id,author_id,title,content,is_published,is_pinned,published_at)
  values(p_dorm,auth.uid(),btrim(p_title),btrim(p_content),true,coalesce(p_pinned,false),now()) returning id into result;
 when 'edit' then
  update public.housing_announcements set title=btrim(p_title),content=btrim(p_content) where id=p_id and society_deleted_at is null returning id into result;
 when 'pin' then
  update public.housing_announcements set is_pinned=coalesce(p_pinned,false) where id=p_id and society_deleted_at is null returning id into result;
 when 'publish' then
  update public.housing_announcements set is_published=true,published_at=now() where id=p_id and society_deleted_at is null returning id into result;
 when 'unpublish' then
  update public.housing_announcements set is_published=false where id=p_id and society_deleted_at is null returning id into result;
 when 'delete' then
  update public.housing_announcements set is_published=false,society_deleted_at=now(),society_deleted_by=auth.uid() where id=p_id and society_deleted_at is null returning id into result;
 else raise exception 'Unknown bulletin action';
 end case;
 if result is null then raise exception 'Announcement not found';end if;
 return result;
end
$fn$;
revoke all on function public.society_housing_bulletin_write(text,uuid,text,text,uuid,boolean) from public,anon,authenticated;
grant execute on function public.society_housing_bulletin_write(text,uuid,text,text,uuid,boolean) to authenticated;
notify pgrst,'reload schema';
commit;
select 'Reading collection' as item,'Private tags, tag links and annual goals installed' as result
union all select 'Society Bulletin','Approved staff can create, edit and remove official and legacy announcements';
