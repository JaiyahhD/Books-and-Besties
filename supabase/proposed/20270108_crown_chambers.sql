-- Add a season-scoped Crown Bulletin. Existing accounts, rosters, dates and scores are unchanged.
begin;
do $$begin
 if to_regclass('public.society_crown_agreements') is null then raise exception 'Install Crown Society first';end if;
end$$;
create table if not exists public.society_crown_announcements (
 id uuid primary key default gen_random_uuid(),
 season_id uuid not null references public.crown_seasons(id),
 title text not null check(length(trim(title)) between 1 and 140),
 body text not null check(length(trim(body)) between 1 and 4000),
 created_by uuid not null default auth.uid() references public.profiles(id),
 created_at timestamptz not null default now()
);
create index if not exists society_crown_announcements_season_idx on public.society_crown_announcements(season_id,created_at desc);
alter table public.society_crown_announcements enable row level security;
revoke all on public.society_crown_announcements from public,anon,authenticated;
grant select (id,season_id,title,body,created_at) on public.society_crown_announcements to authenticated;
grant insert (season_id,title,body) on public.society_crown_announcements to authenticated;
grant update (title,body) on public.society_crown_announcements to authenticated;
grant delete on public.society_crown_announcements to authenticated;
drop policy if exists crown_announcement_read on public.society_crown_announcements;
create policy crown_announcement_read on public.society_crown_announcements for select to authenticated using(
 public.society_manage('crown') or
 (public.society_approved(auth.uid()) and exists(
  select 1 from public.society_crown_agreements a where a.season_id=society_crown_announcements.season_id
   and a.user_id=auth.uid() and a.rules_version='2027-01-v1'
 ))
);
drop policy if exists crown_announcement_insert on public.society_crown_announcements;
create policy crown_announcement_insert on public.society_crown_announcements for insert to authenticated with check(
 public.society_manage('crown') and created_by=auth.uid() and exists(select 1 from public.crown_seasons s where s.id=season_id and s.starts_on>='2027-01-01')
);
drop policy if exists crown_announcement_edit on public.society_crown_announcements;
create policy crown_announcement_edit on public.society_crown_announcements for update to authenticated using(public.society_manage('crown')) with check(
 public.society_manage('crown') and exists(select 1 from public.crown_seasons s where s.id=season_id and s.starts_on>='2027-01-01')
);
drop policy if exists crown_announcement_delete on public.society_crown_announcements;
create policy crown_announcement_delete on public.society_crown_announcements for delete to authenticated using(public.society_manage('crown'));
commit;
select 'Crown announcements ready' as checkpoint,count(*) as existing_announcements from public.society_crown_announcements;
