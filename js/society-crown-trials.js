/* Crown Trials: server-validated seven-stage adventures. Answer keys never live in the browser. */
(() => {
  const esc=v=>String(v??"").replace(/[&<>"']/g,x=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[x]);
  const fmt=v=>v?new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",month:"short",day:"numeric",hour:"numeric",minute:"2-digit"}).format(new Date(v))+" CT":"TBD";
  const get=r=>{if(r.error)throw r.error;return r.data};
  const num=n=>Number(n||0).toLocaleString();
  const symbols={sigil:"◇",relic:"✧",oath:"♛"};
  const colors={sigil:0,relic:1,oath:2};
  function centralParts(value){const parts=Object.fromEntries(new Intl.DateTimeFormat("en-CA",{timeZone:"America/Chicago",year:"numeric",month:"2-digit",day:"2-digit",hour:"2-digit",minute:"2-digit",hourCycle:"h23"}).formatToParts(new Date(value)).map(p=>[p.type,p.value]));return {day:parts.year+"-"+parts.month+"-"+parts.day,time:parts.hour+":"+parts.minute}}
  async function render(c,root,season,team,preview=false,admin=false){
    let selected=null,stageNo=null,rows=[],busy=false,version=0,interval;
    root.innerHTML='<section class="bb-card"><div class="bb-section-head"><h2>The Crown Trials</h2><button type="button" class="bb-btn light" data-trial-refresh>Refresh</button></div><p>'+(preview?'HQ preview · Inspect the actual seven stages and questions before opening. No live progress, submissions or points.':'Three team adventures. A new stage unlocks daily; earlier stages stay open through the Crown deadline. Finish all seven to record your placement.')+'</p><div data-trial-grid class="bb-crown-trial-grid"></div><div data-trial-detail hidden></div><p data-trial-status role="status"></p></section>';
    const grid=root.querySelector("[data-trial-grid]"),detail=root.querySelector("[data-trial-detail]"),status=root.querySelector("[data-trial-status]");
    function message(s){status.textContent=s||""}
    function draw(){
      grid.innerHTML=rows.length?rows.map(t=>{const done=(t.stages||[]).filter(s=>s.completed).length;return '<article class="bb-crown-trial-tile" data-trial-tint="'+(colors[t.key]??0)+'"><span class="bb-trial-token">'+(symbols[t.key]||"✦")+'</span><h3>'+esc(t.title)+'</h3><p>'+esc(t.description)+'</p><span class="bb-tag">'+(preview?"HQ preview":t.finish?"Completed · #"+t.finish.place:t.active?"Open":"Opens "+esc(fmt(t.opens_at)))+'</span><div class="bb-trial-stage-strip">'+t.stages.map(s=>'<span class="'+(s.completed?"done":"")+'">'+s.number+'</span>').join("")+'</div><small>'+ (preview?"7 stages":done+" of 7 sealed")+'</small><button type="button" data-trial-id="'+esc(t.id)+'" class="bb-btn light">'+(preview?"Inspect stages":t.finish?"View completed trial":"View trial")+'</button></article>'}).join(""):'<p class="bb-empty">No Crown Trials are configured for this season.</p>';
      grid.querySelectorAll("[data-trial-id]").forEach(b=>b.onclick=()=>{selected=b.dataset.trialId;const t=rows.find(x=>x.id===selected);stageNo=t.stages.find(x=>!x.completed&&x.prompt)?.number||t.stages[0]?.number;drawDetail();detail.scrollIntoView({block:"nearest",behavior:"smooth"})});
      drawDetail();
    }
    function drawDetail(){
      const t=rows.find(x=>x.id===selected);
      if(!t){detail.hidden=true;return}
      detail.hidden=false;
      const g=t.stages.find(x=>x.number===stageNo)||t.stages[0];
      const stats=t.reading||{},readTarget=g?Math.min(g.reader_target,Math.max(1,Number(stats.roster||g.reader_target))):0;
      const canSubmit=!preview&&t.active&&g?.prompt&&!g.completed&&!t.finish;
      detail.innerHTML='<section class="bb-trial-board"><div class="bb-section-head"><div><h3>'+esc(t.title)+'</h3><p>Opens '+esc(fmt(t.opens_at))+' · First +300 / Second +200 / Third +100</p></div><button type="button" class="bb-btn light" data-close>Close</button></div>'+
      (admin&&preview?'<form data-schedule class="bb-trial-schedule"><label>Opening day (Central)<input type="date" name="day" class="bb-input" required value="'+centralParts(t.opens_at).day+'"></label><label>Opening time (Central)<input type="time" name="time" class="bb-input" required value="'+centralParts(t.opens_at).time+'"></label><button class="bb-btn light" type="submit">Save opening</button></form><p class="bb-trial-small">Only an unopened trial can be rescheduled; all seven stages must release by the reading deadline.</p>':"")+
      (t.finish?'<p class="bb-tag">Your team finished #'+t.finish.place+' · '+t.finish.points+' Crown points</p>':"")+
      '<div class="bb-trial-stage-buttons" aria-label="Trial stages">'+t.stages.map(s=>'<button type="button" class="bb-btn light '+(s.completed?"sealed":"")+'" data-stage="'+s.number+'" aria-pressed="'+(s.number===g.number)+'">'+(s.completed?"✓ ":s.prompt||preview?"":"🔒 ")+s.number+'</button>').join("")+'</div>'+
      '<article class="bb-trial-challenge"><span class="bb-kicker">Stage '+g.number+' of 7 · '+esc(fmt(g.unlocks_at))+'</span><h3>'+esc(g.title)+'</h3>'+
      (g.prompt?'<p class="bb-trial-prompt">'+esc(g.prompt)+'</p>':'<p>This stage is sealed. Wait for its scheduled opening and complete the previous stages.</p>')+
      (g.kind==="reading"&&g.prompt?'<div class="bb-trial-read-meter"><label>Eligible pages '+(preview?num(g.page_target)+" target":num(stats.pages)+" / "+num(g.page_target))+'</label>'+(preview?"":'<progress max="'+g.page_target+'" value="'+Math.min(g.page_target,Number(stats.pages||0))+'"></progress>')+'<label>Distinct completed-book readers '+(preview?num(g.reader_target)+" target":num(stats.readers)+" / "+num(readTarget))+'</label>'+(preview?"":'<progress max="'+Math.max(1,readTarget)+'" value="'+Math.min(readTarget,Number(stats.readers||0))+'"></progress>')+'</div><p class="bb-trial-small">Eligible pages are cumulative since the opening date; partial reads count for pages, completed books count toward distinct readers. The group-size ceiling adjusts if a team has fewer participating Besties.</p>':"")+
      (g.completed?'<p class="bb-tag">✓ Stage sealed'+(g.proof?.solved?' · '+esc(g.proof.solved):"")+'</p>':"")+
      (canSubmit&&g.kind==="answer"?'<form data-attempt class="bb-list">'+(g.choices?.length?'<div class="bb-trial-choice-grid">'+g.choices.map(a=>'<label class="bb-trial-choice"><input type="radio" required name="answer" value="'+esc(a)+'"> <span>'+esc(a)+'</span></label>').join("")+'</div>':'<label>Decoded answer<input class="bb-input" name="answer" required maxlength="200" autocomplete="off" placeholder="Enter your team answer"></label>')+'<button type="submit" class="bb-btn">Seal answer</button></form>':canSubmit&&g.kind==="reading"?'<form data-attempt><button class="bb-btn" type="submit">Verify &amp; seal milestone</button></form>':preview&&g.choices?.length?'<div class="bb-trial-choice-grid">'+g.choices.map(a=>'<div class="bb-trial-choice">'+esc(a)+'</div>').join("")+'</div>':"")+
      (preview?'<p class="bb-trial-small">Preview only — no answers or points submitted.</p>':!t.active&&!g.completed&&g.prompt?'<p>Submissions are closed until the season is active and the trial opens.</p>':"")+'</article></section>';
      detail.querySelector("[data-close]").onclick=()=>{selected=null;drawDetail()};
      detail.querySelectorAll("[data-stage]").forEach(b=>b.onclick=()=>{stageNo=Number(b.dataset.stage);drawDetail()});
      const schedule=detail.querySelector("[data-schedule]");
      if(schedule)schedule.onsubmit=async e=>{e.preventDefault();const f=new FormData(schedule),b=schedule.querySelector("button");b.disabled=true;try{get(await c.client.rpc("society_crown_trial_reschedule",{p_trial:t.id,p_day:f.get("day"),p_time:f.get("time")}));await refresh();message("Opening time saved.")}catch(err){message(err.message||"Unable to reschedule.")}finally{b.disabled=false}};
      const form=detail.querySelector("[data-attempt]");
      if(form)form.onsubmit=async e=>{e.preventDefault();if(busy)return;busy=true;const b=form.querySelector("button");b.disabled=true;try{if(c.isStaff&&!confirm("Submit this stage on behalf of the selected team? Your staff identity will be recorded."))return;const r=get(await c.client.rpc("society_crown_trial_submit",{p_trial:t.id,p_team:team,p_stage:g.number,p_answer:String(new FormData(form).get("answer")||"")}));if(r.ok){stageNo=Math.min(7,g.number+1);await refresh()}message(r.message)}catch(err){message(err.message||"Unable to submit.")}finally{busy=false;b.disabled=false}};
    }
    async function refresh(){const seq=++version;try{const result=get(await c.client.rpc(preview?"society_crown_trial_preview":"society_crown_trial_state",preview?{p_season:season.id}:{p_season:season.id,p_team:team}));if(seq!==version||!root.isConnected)return;rows=result||[];draw()}catch(e){message("Crown Trials unavailable: "+(e.message||"Install the Crown Trials SQL update."))}}
    root.querySelector("[data-trial-refresh]").onclick=()=>refresh();
    await refresh();
    // Refresh while the tab is visible, without destroying an answer currently being typed.
    if(!preview)interval=setInterval(()=>{if(!root.isConnected){clearInterval(interval);return}if(!document.hidden&&!root.closest("[hidden]")&&!busy&&!detail.querySelector("[data-attempt]"))refresh()},30000);
  }
  window.BB_CROWN_TRIALS={render};
})();
