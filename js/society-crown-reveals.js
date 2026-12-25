/* Central-time cutoff schedule; scores are never computed in the browser. */
(function(root){
 "use strict";
 const dates=[8,16,24];
 function schedule(seasonStart){
  const [year,month]=seasonStart.split('-').map(Number);
  const centralHour=new Intl.DateTimeFormat('en-US',{timeZone:'America/Chicago',hour:'numeric',hourCycle:'h23'});
  return dates.map((day,i)=>{
   let t=Date.UTC(year,month-1,day,12);
   if(Number(centralHour.format(t))!==7)t+=3600000;
   return {slot:i+1,day,at:t,label:['First Crown Reveal','Second Crown Reveal','Third Crown Reveal'][i]};
  });
 }
 function next(seasonStart,slot){return schedule(seasonStart).find(x=>x.slot>Number(slot||0))||null}
 function remaining(at,now=Date.now()){
  const seconds=Math.max(0,Math.ceil((at-now)/1000));
  return [Math.floor(seconds/86400),Math.floor(seconds/3600)%24,Math.floor(seconds/60)%60,seconds%60];
 }
 const format=at=>new Intl.DateTimeFormat('en-US',{timeZone:'America/Chicago',month:'long',day:'numeric',hour:'numeric',minute:'2-digit',timeZoneName:'short'}).format(at);
 const api={schedule,next,remaining,format};
 if(typeof module==='object'&&module.exports)module.exports=api;else root.BB_CROWN_REVEALS=api;
})(typeof window==='object'?window:globalThis);
