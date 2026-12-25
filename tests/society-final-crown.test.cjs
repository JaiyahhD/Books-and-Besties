const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const read=file=>fs.readFileSync(path.join(__dirname,'..',file),'utf8');
const sql=read('supabase/proposed/20270119_final_council_and_crown.sql');
test('January activities open at Central midnight and use the pre-existing penultimate day close',()=>{
 assert.match(sql,/when 'sigil' then 0 when 'relic' then 14 when 'oath' then 15 end\)::timestamp at time zone 'America\/Chicago'/);
 assert.match(sql,/\('tint','Tint & Tile','major',2\)/);
 assert.match(sql,/closing:=\(s.ends_on\+1\)::timestamp at time zone 'America\/Chicago'/);
 assert.match(sql,/today not between g.game_date and s.ends_on/);
 const rollover=read('supabase/proposed/20270105_monthly_rollover.sql');
 assert.match(rollover,/1 month - 2 days/);
});
test('Exactly sixteen unique themed Tint & Tile prompts with matching color backgrounds',()=>{
 const prompts=sql.split('insert into public.society_tint_prompts values')[1].split('on conflict(tile_no)')[0];
 const entries=[...prompts.matchAll(/\((\d+),'(?:[^']|'')+','([^']+)','(#[0-9a-f]{6})'\)/g)];
 assert.equal(entries.length,16);assert.deepEqual(entries.map(x=>Number(x[1])),Array.from({length:16},(_,i)=>i+1));assert.equal(new Set(entries.map(x=>x[3])).size,16);
});
test('Tint & Tile has private, owner-only claims, unique books and server-side deadline/attestation',()=>{
 assert.match(sql,/public.society_trial_team_ok\(g.season_id,p_team\) is distinct from true/);
 assert.match(sql,/public.society_my_team\(g.season_id\) is distinct from p_team/);
 assert.match(sql,/create unique index if not exists society_tint_unique_book/);
 assert.match(sql,/c.user_id<>u/);
 assert.match(sql,/p_completed<g.game_date or p_completed>least\(today,s.ends_on\)/);
 assert.match(sql,/p_attest is distinct from true/);
 assert.match(sql,/revoke all on public.society_tint_prompts,public.society_tint_claims from public,anon,authenticated/);
});
test('Manual fixed-category placements preserve the existing nonduplicating score writer',()=>{
 assert.match(sql,/\(4-\(x->>'place'\)::int\)\*case p_category when 'major' then 100 else 50 end/);
 assert.match(sql,/result:=public.society_crown_game_save\(p_season,p_game,p_name,p_date,normalized,false\)/);
 assert.match(sql,/if new.source_key like 'trial:%' then return null/);
 assert.match(sql,/result-'place'-'points'/);
 const old=read('supabase/proposed/20270103_council_workspaces.sql');
 assert.match(old,/delete from public.society_crown_bonus where season_id=p_season and source_key like 'game:'\|\|result/);
 const rewards=read('supabase/proposed/20270101_society_functions.sql');
 assert.match(rewards,/enrol.team_id,25,'review:'/);
});
test('Membership restriction overlay and reasons are not readable by regular members; active-only checks remain intact',()=>{
 assert.match(sql,/update public.profiles set membership_status='suspended' where id=p_user/);
 assert.match(sql,/revoke all on public.society_membership_restrictions,public.society_membership_audit from public,anon,authenticated/);
 assert.match(sql,/society_my_membership_state\(\) in \('approved','paused'\)/);
 assert.match(sql,/p_user=auth.uid\(\) or exists\(select 1 from public.society_founder/);
 assert.match(sql,/create policy society_active_membership_gate/);
 assert.doesNotMatch(sql,/delete from public\.(crown_enrollments|society_ledger|campus_staff|library_shelves)/);
});
