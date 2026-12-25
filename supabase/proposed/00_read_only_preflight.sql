-- READ ONLY. Run this FIRST and export results for review before activating the migration.
-- Includes definitions, privileges and current staff names/UUIDs for role verification; no member email, password, notes or shipping addresses.
select jsonb_build_object(
 'crown_policies',(select jsonb_agg(to_jsonb(p)) from pg_policies p where schemaname='public' and tablename in('crown_seasons','crown_teams','crown_enrollments','crown_submissions','campus_alphabet_entries','campus_bingo_marks','campus_side_quest_completions','library_journal_entries','campus_staff')),
 'functions',(select jsonb_agg(jsonb_build_object('name',p.proname,'arguments',pg_get_function_identity_arguments(p.oid),'definition',pg_get_functiondef(p.oid),'grants',p.proacl)) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prokind='f' and (p.proname ilike '%crown%' or p.proname ilike '%housing%' or p.proname ilike '%bingo%' or p.proname ilike '%alphabet%' or p.proname ilike '%quest%')),
 'constraints',(select jsonb_agg(jsonb_build_object('table',c.conrelid::regclass::text,'name',c.conname,'definition',pg_get_constraintdef(c.oid))) from pg_constraint c where c.conrelid in('public.crown_submissions'::regclass,'public.crown_seasons'::regclass,'public.crown_enrollments'::regclass,'public.campus_activities'::regclass,'public.campus_alphabet_entries'::regclass,'public.campus_notifications'::regclass)),
 'views',(select jsonb_agg(jsonb_build_object('name',viewname,'definition',definition)) from pg_views where schemaname='public' and (definition ilike '%crown_%' or definition ilike '%campus_alphabet_entries%')),
 'staff_roles',(select jsonb_agg(jsonb_build_object('user_id',s.user_id,'display_name',p.display_name,'current_role',s.role)) from public.campus_staff s join public.profiles p on p.id=s.user_id),
 'extensions',(select jsonb_agg(extname) from pg_extension where extname in('pg_cron','pgcrypto'))
) as society_preflight;
