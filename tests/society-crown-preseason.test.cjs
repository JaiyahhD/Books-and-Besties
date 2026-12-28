const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const read=f=>fs.readFileSync(path.join(__dirname,'..',f),'utf8');
const sql=read('supabase/proposed/20270120_january_crown_preseason.sql');
const lobby=read('js/society.js'),chambers=read('js/society-functions.js');
test('each approved team placement opens access immediately without a global reveal',()=>{
 const myTeam=sql.split('create or replace function public.society_my_team')[1].split('$$;')[0];
 assert.match(myTeam,/e.user_id=auth.uid\(\)/);
 assert.match(myTeam,/e.status='approved' and e.team_id is not null and public.society_approved\(auth.uid\(\)\)/);
 assert.doesNotMatch(myTeam,/preseason_reveal_at|society_crown_ready|now\(/);
 assert.match(sql,/drop function if exists public.society_crown_preseason_set/);
 assert.doesNotMatch(chambers,/preseason-toggle|society_crown_preseason_set/);
 assert.match(lobby,/target.dataset.myTeam/);
 assert.match(lobby,/String\(assigned.data\|\|""\)!==target.dataset.myTeam/);
 const date=ms=>new Intl.DateTimeFormat('en-CA',{timeZone:'America/Chicago',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date(ms));
 assert.equal(date('2026-12-28T06:00:00Z'),'2026-12-28');
 assert.equal(date('2027-01-01T05:59:59Z'),'2026-12-31');
 assert.equal(date('2027-01-01T06:00:00Z'),'2027-01-01');
});
test('assignment and private chat gates enforce team scope separately from scoring',()=>{
 assert.match(sql,/crown_preseason_assignment_gate.*as restrictive for select/);
 assert.match(sql,/society_my_team\(p_season\)=p_team/);
 assert.match(sql,/user_id=auth.uid\(\) and public.society_crown_chat_access\(season_id,team_id\) and public.society_crown_chat_open\(season_id\)/);
 assert.match(sql,/s.starts_on=date '2027-01-01' and s.status='upcoming'\s+and now\(\)<timestamptz '2027-01-01 00:00:00 America\/Chicago'/);
 assert.match(sql,/or public.society_manage\('crown'\) or user_id=auth.uid\(\) or team_id=public.society_my_team\(season_id\)/);
 assert.match(sql,/before insert on public.crown_submissions/);
 assert.match(sql,/s.status<>'active' or \(now\(\) at time zone 'America\/Chicago'\)::date not between s.starts_on and s.ends_on/);
});
test('real logging form previews disabled fields with no submission handler; chat has its own gate',()=>{
 assert.match(lobby,/canLog=agreed&&season.status==="active"&&today>=season.starts_on/);
 assert.match(lobby,/fieldset.*\(canLog\?'':'disabled'\)/);
 assert.match(lobby,/if\(canLog\)\$\("crown-form"\)\?\.addEventListener/);
 assert.match(chambers,/chatOpen=chatResult.error\?active:chatResult.data===true/);
 assert.match(chambers,/if\(leader&&!preseason\)/);
 assert.match(chambers,/if\(needsAgreement&&!preseason\)/);
 assert.match(chambers,/if\(preseason&&needsAgreement\)/);
});

test('page logging fields share aligned labels, full width and identical control height',()=>{
 const form=lobby.split('async function crownReading(')[1].split('let logRows=')[0];
 for(const label of ['Reading type','Book title','Author','Pages','Start date','End date / date read']){
  assert.ok(form.includes('<label class="bb-field">'+label),label+' uses the common stacked field layout');
 }
 assert.match(form,/fieldset class="bb-list bb-crown-log-fields"/);
 const css=read('css/society.css');
 assert.match(css,/#society-main #crown-form \.bb-input\{display:block;width:100%;max-width:none;min-width:0;height:45px;box-sizing:border-box\}/);
 assert.match(css,/\.bb-form-grid\{display:grid;grid-template-columns:repeat\(2,minmax\(0,1fr\)\)/);
 assert.match(css,/@media\(max-width:560px\)\{\.bb-form-grid\{grid-template-columns:1fr\}/);
});
