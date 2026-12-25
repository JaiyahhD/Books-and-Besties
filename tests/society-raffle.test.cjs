const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const path=require('node:path');
const read=p=>fs.readFileSync(path.join(__dirname,'..',p),'utf8');
const ui=read('js/society-functions.js');
const sql=read('supabase/proposed/20270116_golden_oath_raffles.sql');
const chicagoMonth=vm.runInNewContext(ui.match(/const chicagoMonth=(.+);\n/)[1],{Intl,Date});
test('Raffle month rolls over at midnight Central, not UTC',()=>{
 assert.equal(chicagoMonth(new Date('2027-02-01T05:59:59Z')),'2027-01-01');
 assert.equal(chicagoMonth(new Date('2027-02-01T06:00:00Z')),'2027-02-01');
 assert.equal(chicagoMonth(new Date('2027-07-01T04:59:59Z')),'2027-06-01');
 assert.equal(chicagoMonth(new Date('2027-07-01T05:00:00Z')),'2027-07-01');
});
test('January seeds 150 Everglows, unlimited entries, two distinct winners',()=>{
 assert.match(sql,/price=150,stock=null,per_member_limit=null,published=true/);
 assert.match(sql,/closes_at='2027-01-27 00:00:00-06'/);
 assert.match(sql,/raffle_winner_count=2/);
 assert.match(sql,/unique\(item_id,user_id\)/);
});
test('Raffle contracts: private aggregate, wallet lock, regular cap exception, weighted entries and winner notice',()=>{
 assert.match(sql,/where user_id=u for update/);
 assert.match(sql,/kind<>'ticket' and status<>'declined'\)>=2/);
 assert.match(sql,/for n in 1\.\.p_quantity loop/);
 assert.match(sql,/count\(\*\) filter\(where user_id=u\)/);
 assert.match(sql,/You Won the Golden Oath!/);
 assert.match(ui,/remaining=entries\.filter\(e=>!won\.has\(e\.user_id\)\)/);
 assert.match(ui,/remaining\.map\(o=>nameFor\(o\.user_id\)\)\.join/);
 assert.match(ui,/\.neq\("kind","ticket"\)/);
});
