const {test}=require('node:test');
const assert=require('node:assert/strict');
const {schedule,next,remaining,format}=require('../js/society-crown-reveals.js');
test('All 12 months reveal precisely at 7 AM Central on 8,16,24',()=>{
 for(let month=1;month<=12;month++){
  const date='2027-'+String(month).padStart(2,'0')+'-01';
  const snaps=schedule(date);
  assert.deepEqual(snaps.map(s=>s.day),[8,16,24]);
  for(const s of snaps){
   const parts=new Intl.DateTimeFormat('en-US',{timeZone:'America/Chicago',hour:'numeric',minute:'2-digit',day:'numeric',month:'numeric',hourCycle:'h23'}).formatToParts(s.at);
   const fields=Object.fromEntries(parts.map(p=>[p.type,p.value]));
   assert.equal(+fields.hour,7);assert.equal(+fields.minute,0);assert.equal(+fields.day,s.day);assert.equal(+fields.month,month);
  }
 }
});
test('January is CST and July is CDT',()=>{
 assert.equal(new Date(schedule('2027-01-01')[0].at).toISOString(),'2027-01-08T13:00:00.000Z');
 assert.equal(new Date(schedule('2027-07-01')[0].at).toISOString(),'2027-07-08T12:00:00.000Z');
});
test('Reveal sequence stops after third snapshot; next season resets',()=>{
 assert.equal(next('2027-01-01',0).slot,1);assert.equal(next('2027-01-01',1).slot,2);
 assert.equal(next('2027-01-01',2).slot,3);assert.equal(next('2027-01-01',3),null);
 assert.equal(next('2027-02-01',0).day,8);
});
test('Countdown clamps at zero instead of exposing a negative time',()=>{
 const at=Date.UTC(2027,0,8,13);assert.deepEqual(remaining(at,at-(5*86400+14*3600+32*60+12)*1000),[5,14,32,12]);
 assert.deepEqual(remaining(at,at+100),[0,0,0,0]);assert.match(format(at),/7:00 AM/);
});
