-- Staff operational access: no founder, treasury, shipping, user-role or other admin expansion.
-- Run after existing Council workspaces and Crown Society migrations. No trial questions or keys.
begin;
create or replace function public.society_manage(p_scope text) returns boolean
language sql stable security definer set search_path='' as $$
 select public.society_approved(auth.uid()) and exists(
  select 1 from public.campus_staff s where s.user_id=auth.uid() and s.role in('admin','moderator') and
   (p_scope in ('crown','editorial','communications') or exists(select 1 from public.society_permissions p where p.user_id=s.user_id and p.scope=p_scope)
    or (s.role='admin' and p_scope in('editions','activities','crown','treasury')))
 )
$$;
-- Existing undated entries retain NULL rather than fabricating a start date.
alter table public.crown_submissions add column if not exists started_on date;
create or replace function public.society_submit_crown_dated(p_season uuid,p_member uuid,p_title text,p_author text,p_pages integer,p_rating numeric,p_started date,p_read_on date,p_partial boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare result uuid;
begin
 if p_started is null or p_read_on is null or p_started>p_read_on then raise exception 'Choose a start date on or before the end date';end if;
 if p_rating is not null and (p_rating<0 or p_rating>5 or p_rating*2<>trunc(p_rating*2)) then raise exception 'Choose a rating in half-star increments from 0 to 5';end if;
 result:=public.society_submit_crown_pages(p_season,p_member,p_title,p_author,p_pages,p_rating,p_read_on,p_partial);
 update public.crown_submissions set started_on=p_started where id=result;
 insert into public.society_crown_audit(season_id,record_id,actor_id,action,after_row)
 select p_season,result,auth.uid(),'Dated reading log',to_jsonb(s) from public.crown_submissions s where id=result;
 return result;
end$$;
create or replace function public.society_correct_crown_dated(p_id uuid,p_title text,p_author text,p_pages integer,p_started date,p_completed date,p_rating numeric,p_remove boolean,p_partial boolean) returns void
language plpgsql security definer set search_path='' as $$
declare old_start date;
begin
 if not p_remove and p_started is not null and (p_completed is null or p_started>p_completed) then raise exception 'Start must be on or before the end date';end if;
 if not p_remove and p_rating is not null and (p_rating<0 or p_rating>5 or p_rating*2<>trunc(p_rating*2)) then raise exception 'Use a half-star rating from 0 to 5';end if;
 select started_on into old_start from public.crown_submissions where id=p_id;
 if not p_remove and p_started is null and old_start is not null then raise exception 'Keep a start date';end if;
 perform public.society_crown_correct_pages(p_id,p_title,p_author,p_pages,p_completed,p_rating,p_remove,p_partial);
 if not p_remove then
  update public.crown_submissions set started_on=p_started where id=p_id;
  insert into public.society_crown_audit(season_id,record_id,actor_id,action,before_row,after_row)
  select season_id,p_id,auth.uid(),'Reading start corrected',jsonb_build_object('started_on',old_start),jsonb_build_object('started_on',p_started) from public.crown_submissions where id=p_id;
 end if;
end$$;
create or replace function public.society_team_logs(p_season uuid,p_team uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not(coalesce(public.society_manage('crown'),false) or coalesce(public.society_team_leader(p_season,p_team),false)) then raise exception 'Not authorized';end if;
 return coalesce((select jsonb_agg(to_jsonb(q) order by q.completed_on desc) from (select s.id,s.user_id,p.display_name,s.book_title,s.book_author,s.pages_read,s.started_on,s.completed_on,s.rating,s.status,s.is_partial from public.crown_submissions s join public.profiles p on p.id=s.user_id where s.season_id=p_season and s.team_id=p_team order by s.completed_on desc limit 1000) q),'[]'::jsonb);
end$$;
revoke all on function public.society_submit_crown_dated(uuid,uuid,text,text,integer,numeric,date,date,boolean),public.society_correct_crown_dated(uuid,text,text,integer,date,date,numeric,boolean,boolean) from public,anon,authenticated;
grant execute on function public.society_submit_crown_dated(uuid,uuid,text,text,integer,numeric,date,date,boolean),public.society_correct_crown_dated(uuid,text,text,integer,date,date,numeric,boolean,boolean) to authenticated;

create or replace function public.society_edit_catalog_book(p_book uuid,p_title text,p_author text,p_genre text,p_pages integer,p_description text,p_cover text,p_isbn text)
returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.society_approved(auth.uid()) then raise exception 'Approved membership required';end if;
 if not exists(select 1 from public.library_books b where b.id=p_book and (b.created_by=auth.uid() or exists(select 1 from public.campus_staff s where s.user_id=auth.uid() and s.role in('admin','moderator')))) then raise exception 'Only the original contributor or authorized HQ can edit this book';end if;
 if coalesce(length(trim(p_title)),0) not between 1 and 250 or coalesce(length(trim(p_author)),0) not between 1 and 250 or length(coalesce(p_genre,''))>200 or length(coalesce(p_description,''))>10000 or length(coalesce(p_cover,''))>2000 or (p_pages is not null and p_pages not between 1 and 100000) or (nullif(trim(p_cover),'') is not null and p_cover !~ '^https://[^[:space:]]+$') or (nullif(trim(p_isbn),'') is not null and p_isbn !~ '^[0-9]{13}$') then raise exception 'Check title, author, page count, description, HTTPS cover URL and ISBN';end if;
 update public.library_books set title=trim(p_title),author=trim(p_author),genre=nullif(trim(p_genre),''),page_count=p_pages,description=nullif(trim(p_description),''),cover_url=nullif(trim(p_cover),''),isbn_13=nullif(trim(p_isbn),'') where id=p_book;
end$$;


revoke all on function public.society_edit_catalog_book(uuid,text,text,text,integer,text,text,text) from public,anon,authenticated;
grant execute on function public.society_edit_catalog_book(uuid,text,text,text,integer,text,text,text) to authenticated;

-- Existing archived posts are hidden on deletion; previously delivered notices remain intact.
alter table public.campus_announcements add column if not exists society_deleted_at timestamptz;
alter table public.campus_announcements add column if not exists society_deleted_by uuid references public.profiles(id);
drop policy if exists society_communications_read on public.campus_announcements;
create policy society_communications_read on public.campus_announcements for select to authenticated
 using(public.society_manage('communications') and society_deleted_at is null);
grant select on public.campus_announcements to authenticated;

create or replace function public.society_delete_archived_announcement(p_announcement_id uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not public.society_manage('communications') then raise exception 'High Council communications access required';end if;
 update public.campus_announcements set society_deleted_at=clock_timestamp(),society_deleted_by=auth.uid()
 where id=p_announcement_id and publication_status='archived' and society_deleted_at is null;
 if not found then raise exception 'Only an archived announcement may be deleted';end if;
end$$;
revoke all on function public.society_delete_archived_announcement(uuid) from public,anon,authenticated;
grant execute on function public.society_delete_archived_announcement(uuid) to authenticated;

-- Preserve existing announcement scheduler, delivery, editing and archival code.
-- Only exact legacy admin-check calls in these seven communications functions are
-- rewritten. No global admin helper or role is changed. If an installation uses
-- a different gate, report it for review instead of guessing.
create or replace function public.society_communications_allowed() returns boolean
language sql stable security definer set search_path='' as $$
 select public.society_manage('communications')
$$;
revoke all on function public.society_communications_allowed() from public,anon,authenticated;
grant execute on function public.society_communications_allowed() to authenticated;

do $$
declare f record; original text; revised text;
begin
 for f in select p.oid,p.proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
 and p.proname in('send_campus_announcement','admin_create_campus_draft','admin_edit_campus_announcement','admin_schedule_campus_announcement','admin_publish_campus_announcement','admin_archive_campus_announcement','admin_unschedule_campus_announcement')
 loop
  original:=pg_get_functiondef(f.oid);
  revised:=replace(original,'public.is_campus_admin()','public.society_communications_allowed()');
  revised:=replace(replace(revised,'''Campus administrator access required''','''High Council communications access required'''),'''Administrator access required''','''High Council communications access required''');
  if revised<>original then execute revised;
  elsif position('society_communications_allowed()' in original)=0 then raise warning 'Communication function % has a different gate; inspect before granting permission',f.proname;
  end if;
 end loop;
end$$;
notify pgrst, 'reload schema';
commit;
select p.proname, case when position('society_communications_allowed()' in pg_get_functiondef(p.oid))>0 then 'staff gate applied' else 'needs gate review' end as communications_access
from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
 and p.proname in('send_campus_announcement','admin_create_campus_draft','admin_edit_campus_announcement','admin_schedule_campus_announcement','admin_publish_campus_announcement','admin_archive_campus_announcement','admin_unschedule_campus_announcement')
order by p.proname;
