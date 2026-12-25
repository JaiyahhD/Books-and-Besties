-- Run after the private Crown Trials and Odyssey migration has succeeded.
-- Only the verified Society Founder can see unopened stages or answer keys.
-- No stage is unlocked, no scores/logs are changed, and no private content is seeded.
begin;
create or replace function public.society_crown_trial_preview(p_season uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not coalesce(public.society_is_founder(),false) then raise exception 'Society Founder only';end if;
 return coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'key',t.trial_key,'title',t.title,'description',t.description,'opens_at',t.opens_at,'stages',
 (select jsonb_agg(jsonb_build_object('number',g.stage_no,'title',g.title,'kind',g.kind,'prompt',g.prompt,'choices',g.choices,'answers',g.answers,'page_target',g.page_target,'reader_target',g.reader_target,'missions',g.missions,'unlocks_at',t.opens_at+case when t.trial_key='oath' then interval '0 days' else (g.stage_no-1)*interval '1 day' end) order by g.stage_no) from public.society_crown_trial_stages g where g.trial_id=t.id)) order by t.opens_at) from public.society_crown_trials t where t.season_id=p_season),'[]'::jsonb);
end$$;
revoke all on function public.society_crown_trial_preview(uuid) from public,anon,authenticated;
grant execute on function public.society_crown_trial_preview(uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
select 'Founder-only trial archive configured' as result;
