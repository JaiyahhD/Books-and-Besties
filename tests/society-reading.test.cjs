const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {progress,oneEmoji}=require('../js/society-reading.js');
const read=p=>fs.readFileSync(path.join(__dirname,'..',p),'utf8');
test('Annual goals only count dated completions in the chosen year from either collection',()=>{
 const rows=[{shelf_status:'completed',completed_on:'2027-01-30',pages_read:200},{shelf_status:'completed',completed_on:'2027-05-02',pages_read:350,personal:true},{shelf_status:'completed',completed_on:'2026-12-31',pages_read:400},{shelf_status:'currently_reading',completed_on:null,pages_read:50},{shelf_status:'completed',completed_on:null,pages_read:99}];
 assert.deepEqual(progress(rows,2027),{books:2,pages:550});
 assert.deepEqual(progress(rows,2026),{books:1,pages:400});
 assert.deepEqual(progress(rows,2028),{books:0,pages:0});
});
test('Tag emoji allows one grapheme including complex emoji, not words or multiple emoji',()=>{
 for(const s of ['✨','👩🏽‍💻','🇺🇸','❤️','1️⃣'])assert.equal(oneEmoji(s),true,s);
 for(const s of ['','a','1','✨💗','💗hello'])assert.equal(oneEmoji(s),false,s);
});
test('Tag ownership, transfer and staff-only mutation contracts',()=>{
 const sql=read('supabase/proposed/20270117_reading_collection_and_bulletin.sql');
 assert.match(sql,/foreign key\(tag_id,user_id\)/);
 assert.match(sql,/where id=p_shelf and user_id=u for update/);
 assert.match(sql,/where id=p_personal and user_id=u for update/);
 assert.match(sql,/set shelf_id=\(select id from public.library_shelves where user_id=u and book_id=target_book\),personal_id=null/);
 assert.match(sql,/society_manage\('communications'\) is distinct from true/);
 assert.match(sql,/publication_status='archived'.*archived_at=coalesce/);
 assert.match(sql,/society_deleted_at=now\(\),society_deleted_by=auth.uid\(\)/);
 const bulletin=read('announcements.html');
 assert.match(bulletin,/if\(isStaff\)\{const actions=/);
 assert.match(bulletin,/society_bulletin_delete/);
 assert.match(bulletin,/p_action:"delete"/);
});

const {progressUpdate,progressDisplay}=require('../js/society-reading.js');
test('pages and percentages convert without inventing page totals',()=>{
  assert.deepEqual(progressUpdate('percent',50,333),{pages_read:167,reading_progress_pct:50});
  assert.deepEqual(progressUpdate('percent',65,null,12),{pages_read:12,reading_progress_pct:65});
  assert.deepEqual(progressUpdate('pages',50,200),{pages_read:50,reading_progress_pct:25});
  assert.deepEqual(progressUpdate('pages',12,null),{pages_read:12,reading_progress_pct:null});
  assert.equal(progressDisplay({reading_progress_pct:0,pages_read:15},100),0);
  assert.throws(()=>progressUpdate('percent',101,100));
  assert.throws(()=>progressUpdate('percent',33.333,100));
  assert.throws(()=>progressUpdate('pages',101,100));
  assert.throws(()=>progressUpdate('pages','',100));
});
