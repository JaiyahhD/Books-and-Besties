-- Apply once, AFTER 20270101_society_functions.sql has successfully installed.
-- No account is created, deleted, or changed. Existing staff roles are retained.
begin;
do $$begin
 if to_regclass('public.society_permissions') is null then raise exception 'Install the Society functional migration first';end if;
 if to_regclass('public.society_founder') is not null then raise exception 'Role Desk already installed; do not rerun';end if;
end$$;

create table public.society_founder (
 singleton boolean primary key default true check(singleton),
 user_id uuid not null unique references public.profiles(id) on delete restrict,
 appointed_at timestamptz not null default now()
);
create table public.society_role_labels (
 role_key text primary key check(role_key in('founder','admin','moderator')),
 label text not null check(length(trim(label)) between 2 and 50)
);
insert into public.society_role_labels values
 ('founder','Grand Luminary'),('admin','Council Regent'),('moderator','Society Keeper');
create table public.society_role_audit (
 id uuid primary key default gen_random_uuid(),actor_id uuid not null references public.profiles(id),
 target_id uuid references public.profiles(id),action text not null,
 before_state jsonb,after_state jsonb,created_at timestamptz not null default now()
);
alter table public.society_founder enable row level security;
alter table public.society_role_labels enable row level security;
alter table public.society_role_audit enable row level security;
revoke all on public.society_founder,public.society_role_labels,public.society_role_audit from public,anon,authenticated;
grant select on public.society_role_labels to authenticated;
-- Legacy staff revocation must not leave orphaned explicit scope access.
create or replace function public.society_manage(p_scope text) returns boolean
language sql stable security definer set search_path='' as $$
 select public.society_approved(auth.uid()) and exists(
  select 1 from public.campus_staff s where s.user_id=auth.uid() and s.role in('admin','moderator') and
   (exists(select 1 from public.society_permissions p where p.user_id=s.user_id and p.scope=p_scope)
    or (s.role='admin' and p_scope in('editions','activities','crown','treasury')))
 )
$$;

create policy role_labels_read on public.society_role_labels for select to authenticated using(public.society_approved(auth.uid()));

create function public.society_is_founder() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.society_founder f join public.campus_staff s on s.user_id=f.user_id and s.role='admin' where f.user_id=auth.uid() and public.society_approved(f.user_id))
$$;
-- SQL Editor / database owner ONLY. No browser-callable first-user claim.
-- The owner supplies the verified existing founder member UUID.
create function public.society_bootstrap_founder(p_user uuid) returns text language plpgsql security definer set search_path='' as $$
declare founder_name text;
begin
 if exists(select 1 from public.society_founder) then raise exception 'Founder already configured';end if;
 select p.display_name into founder_name from public.profiles p join public.campus_staff s on s.user_id=p.id and s.role='admin' where p.id=p_user and p.membership_status='approved';
 if not found then raise exception 'Use a verified approved administrator account';end if;
 insert into public.society_founder(user_id) values(p_user);
 -- Founder has full operational and explicitly authorized fulfillment access.
 insert into public.society_permissions(user_id,scope) values(p_user,'fulfillment') on conflict do nothing;
 insert into public.society_role_audit(actor_id,target_id,action,after_state) values(p_user,p_user,'Founder established',jsonb_build_object('role','founder'));
 return 'Founder Role Desk configured for '||founder_name;
end$$;

-- Public-facing labels are separate from stored roles. An approved member can
-- see a staff title, but cannot change the role or read the role audit.
create function public.society_current_role() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('role',case when f.user_id is not null then 'founder' else s.role end,'label',l.label,'founder',f.user_id is not null)
 from public.campus_staff s left join public.society_founder f on f.user_id=s.user_id
 join public.society_role_labels l on l.role_key=case when f.user_id is not null then 'founder' else s.role end
 where s.user_id=auth.uid() and public.society_approved(s.user_id)
$$;
create function public.society_staff_titles() returns jsonb language sql stable security definer set search_path='' as $$
 select case when public.society_approved(auth.uid()) then coalesce((select jsonb_agg(jsonb_build_object('user_id',s.user_id,'label',l.label)) from public.campus_staff s left join public.society_founder f on f.user_id=s.user_id join public.society_role_labels l on l.role_key=case when f.user_id is not null then 'founder' else s.role end where public.society_approved(s.user_id)),'[]'::jsonb) else '[]'::jsonb end
$$;
create function public.society_role_desk(p_search text default '',p_limit integer default 100,p_offset integer default 0) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if not public.society_is_founder() then raise exception 'Founder access required';end if;
 if p_limit is null or p_offset is null or p_limit not between 1 and 100 or p_offset not between 0 and 10000 then raise exception 'Invalid page';end if;
 return coalesce((select jsonb_agg(to_jsonb(x) order by x.sort_order,x.display_name,x.id) from (
 select p.id,p.display_name,p.membership_status,case when f.user_id is not null then 'founder' else coalesce(s.role,'member') end as role,
 l.label,
 coalesce((select jsonb_agg(v.scope order by v.scope) from public.society_permissions v where v.user_id=p.id),'[]'::jsonb) as scopes,
 case when f.user_id is not null then 0 when s.role='admin' then 1 when s.role='moderator' then 2 else 3 end sort_order
 from public.profiles p left join public.campus_staff s on s.user_id=p.id left join public.society_founder f on f.user_id=p.id
 left join public.society_role_labels l on l.role_key=case when f.user_id is not null then 'founder' else s.role end
 where coalesce(p_search,'')='' or p.display_name ilike '%'||left(p_search,100)||'%'
 order by sort_order,p.display_name,p.id limit p_limit offset p_offset) x),'[]'::jsonb);
end$$;
create function public.society_set_role_labels(p_founder text,p_admin text,p_moderator text) returns void language plpgsql security definer set search_path='' as $$
declare before_labels jsonb;after_labels jsonb;
begin
 if not public.society_is_founder() then raise exception 'Founder access required';end if;
 if coalesce(length(trim(p_founder)),0) not between 2 and 50 or coalesce(length(trim(p_admin)),0) not between 2 and 50 or coalesce(length(trim(p_moderator)),0) not between 2 and 50 then raise exception 'Role labels must contain 2–50 characters';end if;
 select jsonb_object_agg(role_key,label) into before_labels from public.society_role_labels;
 update public.society_role_labels set label=case role_key when 'founder' then trim(p_founder) when 'admin' then trim(p_admin) else trim(p_moderator) end;
 select jsonb_object_agg(role_key,label) into after_labels from public.society_role_labels;
 insert into public.society_role_audit(actor_id,action,before_state,after_state) values(auth.uid(),'Role labels changed',before_labels,after_labels);
end$$;

-- Lock legacy staff mutations at the DB boundary once an explicit founder exists.
-- Authenticated founder and database owner can manage staff; existing members,
-- current account identities and staff rows are not touched at installation.
create function public.society_guard_staff_change() returns trigger language plpgsql security definer set search_path='' as $$
declare owner_id uuid;
begin
 select user_id into owner_id from public.society_founder where singleton;
 if owner_id is null then if tg_op='DELETE' then return old;else return new;end if;end if;
 if auth.uid() is not null then
  if not public.society_is_founder() then raise exception 'Staff role changes require the founder Role Desk';end if;
 elsif session_user not in ('postgres','supabase_admin') then
  raise exception 'Staff role changes require the founder Role Desk or database owner';
 end if;
 if tg_op in('UPDATE','DELETE') and old.user_id=owner_id then
  if tg_op='DELETE' then raise exception 'Founder role is protected';end if;
  if new.user_id is distinct from owner_id or new.role is distinct from 'admin' then raise exception 'Founder role is protected';end if;
 end if;
 if tg_op='DELETE' then return old;else return new;end if;
end$$;
create trigger society_staff_guard before insert or update or delete on public.campus_staff for each row execute function public.society_guard_staff_change();

create function public.society_set_staff_role(p_user uuid,p_role text,p_scopes text[] default array[]::text[]) returns jsonb
language plpgsql security definer set search_path='' as $$
declare old_role text; old_scopes jsonb; new_scopes jsonb; state text; sc text;
begin
 if not public.society_is_founder() then raise exception 'Founder access required';end if;
 if p_user is null or p_role is null or p_role not in('member','admin','moderator') or p_scopes is null then raise exception 'Invalid role';end if;
 if exists(select 1 from public.society_founder where user_id=p_user) then raise exception 'Founder role is protected';end if;
 if exists(select 1 from unnest(p_scopes) v where v is null or v not in('editions','activities','crown','treasury','fulfillment')) then raise exception 'Invalid permission';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-role:'||p_user,0));
 select membership_status into state from public.profiles where id=p_user for update;
 if not found then raise exception 'Member account not found';end if;
 if p_role<>'member' and state<>'approved' then raise exception 'Approve the member before assigning an HQ role';end if;
 select role into old_role from public.campus_staff where user_id=p_user for update;
 select coalesce(jsonb_agg(scope order by scope),'[]'::jsonb) into old_scopes from public.society_permissions where user_id=p_user;
 if p_role='member' then
  delete from public.campus_staff where user_id=p_user;
 else
  update public.campus_staff set role=p_role,assigned_at=now() where user_id=p_user;
  if not found then insert into public.campus_staff(user_id,role) values(p_user,p_role);end if;
 end if;
 delete from public.society_permissions where user_id=p_user;
 if p_role<>'member' then
  foreach sc in array p_scopes loop insert into public.society_permissions(user_id,scope) values(p_user,sc) on conflict do nothing;end loop;
 end if;
 select coalesce(jsonb_agg(scope order by scope),'[]'::jsonb) into new_scopes from public.society_permissions where user_id=p_user;
 insert into public.society_role_audit(actor_id,target_id,action,before_state,after_state)
 values(auth.uid(),p_user,'Staff role changed',jsonb_build_object('role',coalesce(old_role,'member'),'scopes',old_scopes),jsonb_build_object('role',p_role,'scopes',new_scopes));
 return jsonb_build_object('role',p_role,'scopes',new_scopes);
end$$;

-- No browser user can bootstrap founder or invoke the trigger helper directly.
revoke all on function public.society_bootstrap_founder(uuid),public.society_guard_staff_change(),public.society_is_founder(),public.society_current_role(),public.society_staff_titles(),public.society_role_desk(text,integer,integer),public.society_set_role_labels(text,text,text),public.society_set_staff_role(uuid,text,text[]) from public,anon,authenticated,service_role;
grant execute on function public.society_is_founder(),public.society_current_role(),public.society_staff_titles(),public.society_role_desk(text,integer,integer),public.society_set_role_labels(text,text,text),public.society_set_staff_role(uuid,text,text[]) to authenticated;
commit;
select 'Role Desk installed — founder bootstrap required' as role_desk_status;
