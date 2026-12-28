const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const read=f=>fs.readFileSync(path.join(__dirname,'..',f),'utf8');
const sql=read('supabase/proposed/20270120_january_crown_preseason.sql');
const lobby=read('js/society.js'),chambers=read('js/society-functions.js');
test('preseason scheduling is authorized and never effective before December 30 Central',()=>{
 assert.match(sql,/society_manage\('crown'\).*High Council Crown access required/);
 assert.match(sql,/greatest\(now\(\),timestamptz '2026-12-30 00:00:00 America\/Chicago'\)/);
 assert.match(sql,/now\(\)>=s.preseason_reveal_at/);
 assert.match(sql,/society_crown_ready\(p_season\)/);
 const date=ms=>new Intl.DateTimeFormat('en-CA',{timeZone:'America/Chicago',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date(ms));
 assert.equal(date('2026-12-30T05:59:59Z'),'2026-12-29');
 assert.equal(date('2026-12-30T06:00:00Z'),'2026-12-30');
 assert.equal(date('2027-01-01T05:59:59Z'),'2026-12-31');
 assert.equal(date('2027-01-01T06:00:00Z'),'2027-01-01');
});
test('assignment and private chat gates enforce team scope separately from scoring',()=>{
 assert.match(sql,/crown_preseason_assignment_gate.*as restrictive for select/);
 assert.match(sql,/society_my_team\(p_season\)=p_team/);
 assert.match(sql,/user_id=auth.uid\(\) and public.society_crown_chat_access\(season_id,team_id\) and public.society_crown_chat_open\(season_id\)/);
 assert.match(sql,/society_crown_teams_visible\(s.id\)\s+and now\(\)<timestamptz '2027-01-01 00:00:00 America\/Chicago'/);
 assert.match(sql,/before insert on public.crown_submissions/);
 assert.match(sql,/s.status<>'active' or \(now\(\) at time zone 'America\/Chicago'\)::date not between s.starts_on and s.ends_on/);
});
test('real logging form previews disabled fields with no submission handler; chat has its own gate',()=>{
 assert.match(lobby,/canLog=agreed&&season.status==="active"&&today>=season.starts_on/);
 assert.match(lobby,/fieldset.*\(canLog\?'':'disabled'\)/);
 assert.match(lobby,/if\(canLog\)\$\("crown-form"\)\?\.addEventListener/);
 assert.match(chambers,/chatOpen=chatResult.error\?active:chatResult.data===true/);
 assert.match(chambers,/if\(leader&&!preseason\)/);
 assert.match(lobby,/target.dataset.crownRevealed/);
});
