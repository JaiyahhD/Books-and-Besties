/* Crown Trials: stage rules and private content come from authorized server RPCs. */
(() => {
 const esc=v=>String(v??"").replace(/[&<>"']/g,x=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"})[x]);
 const fmt=v=>v?new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",month:"short",day:"numeric",hour:"numeric",minute:"2-digit"}).format(new Date(v))+" CT":"TBD";
 const get=r=>{if(r.error)throw r.error;return r.data};
 const num=n=>Number(n||0).toLocaleString();
 const symbols={sigil:"◇",relic:"✧",oath:"♛"},colors={sigil:0,relic:1,oath:2};
 const mapIcons=["✦","♣","▤","♛","◇","⚜","♕"];
 const opt=(value,label,selected=false)=>'<option value="'+esc(value)+'"'+(selected?' selected':'')+'>'+esc(label)+'</option>';
 const isOdyssey=t=>t?.key==="oath";
 function centralParts(value){const parts=Object.fromEntries(new Intl.DateTimeFormat("en-CA",{timeZone:"America/Chicago",year:"numeric",month:"2-digit",day:"2-digit",hour:"2-digit",minute:"2-digit",hourCycle:"h23"}).formatToParts(new Date(value)).map(p=>[p.type,p.value]));return {day:parts.year+"-"+parts.month+"-"+parts.day,time:parts.hour+":"+parts.minute}}
 const action=(label,klass="bb-btn light")=>'<button type="submit" class="'+klass+'">'+esc(label)+'</button>';
 async function render(c,root,season,team,preview=false,admin=false){
  if(preview){
   const founder=await c.client.rpc("society_is_founder");
   if(!root.isConnected)return;
   if(founder.error||founder.data!==true){root.innerHTML='<section class="bb-card"><h2>Crown Trials</h2><p>The full advance preview is reserved for the Society Founder. Staff can still support every team in its live Team Chambers as stages unlock.</p></section>';return}
  }
  let selected=null,stageNo=null,rows=[],busy=false,version=0,detailVersion=0,interval;
  root.innerHTML='<section class="bb-card"><div class="bb-section-head"><h2>'+ (preview?"The Founder’s Trial Archive":"The Crown Trials") +'</h2><button type="button" class="bb-btn light" data-trial-refresh>Refresh</button></div><p>'+(preview?'Founder only · Review all future puzzles, answer keys, reading missions and opening dates. Nothing here submits a challenge or awards points.':'Two puzzle trials: one stage releases daily, with up to two completed per day. Reading adventures unlock in order with no daily cap.')+'</p><div data-trial-grid class="bb-crown-trial-grid"></div><div data-trial-create></div><div data-trial-detail hidden></div><p data-trial-status role="status" aria-live="polite"></p></section>';
  const grid=root.querySelector("[data-trial-grid]"),detail=root.querySelector("[data-trial-detail]"),status=root.querySelector("[data-trial-status]"),create=root.querySelector("[data-trial-create]");
  const message=s=>status.textContent=s||"";
  const rpc=(name,args)=>c.client.rpc(name,args).then(get);
  const staff=!!c.isStaff, myId=c.user?.id;
  async function doAction(form,fn){if(busy)return;busy=true;const b=form.querySelector('button[type=submit]');if(b)b.disabled=true;try{const result=await fn();if(result!==undefined)message(result)}catch(e){message(e.message||"Unable to save.")}finally{busy=false;if(b)b.disabled=false}}
  function draw(){
   grid.innerHTML=rows.length?rows.map(t=>{const done=(t.stages||[]).filter(s=>s.completed).length;return '<article class="bb-crown-trial-tile" data-trial-tint="'+(colors[t.key]??0)+'"><span class="bb-trial-token">'+(symbols[t.key]||"✦")+'</span><h3>'+esc(t.title)+'</h3><p>'+esc(t.description)+'</p><span class="bb-tag">'+(preview?"Founder preview":t.finish?"Completed · #"+t.finish.place:t.active?"Open":"Opens "+esc(fmt(t.opens_at)))+'</span><div class="bb-trial-stage-strip">'+t.stages.map(s=>'<span class="'+(s.completed?"done":"")+'">'+s.number+'</span>').join("")+'</div><small>'+(preview?"7 "+(isOdyssey(t)?"destinations":"stages"):done+" of 7 sealed")+'</small><button type="button" data-trial-id="'+esc(t.id)+'" class="bb-btn light">'+(preview?"Inspect "+(isOdyssey(t)?"map":"stages"):t.finish?"View completed trial":isOdyssey(t)?"Enter the map":"View trial")+'</button></article>'}).join(""):'<p class="bb-empty">No Crown Trials are configured for this season.</p>';
   grid.querySelectorAll("[data-trial-id]").forEach(b=>b.onclick=()=>{selected=b.dataset.trialId;const t=rows.find(x=>x.id===selected);stageNo=t.stages.find(x=>!x.completed&&x.prompt)?.number||t.stages[0]?.number;drawDetail();detail.scrollIntoView({block:"nearest",behavior:"smooth"})});
   create.innerHTML=admin&&preview&&!rows.some(isOdyssey)?'<details class="bb-card bb-section"><summary>Create this month’s reading adventure</summary><p>Copy the most recent Odyssey template, then customize each destination before opening.</p><form data-create-odyssey class="bb-list"><label>Adventure title<input class="bb-input" name="title" required maxlength="120"></label><div class="bb-form-grid"><label>Opening date (Central)<input type="date" name="day" class="bb-input" required min="'+esc(season.starts_on||"")+'" max="'+esc(season.ends_on||"")+'"></label><label>Opening time (Central)<input type="time" name="time" class="bb-input" value="19:00" required></label></div>'+action("Create reading adventure","bb-btn")+'</form></details>':"";
   const cf=create.querySelector("[data-create-odyssey]");if(cf)cf.onsubmit=e=>{e.preventDefault();doAction(cf,async()=>{const f=new FormData(cf);selected=await rpc("society_odyssey_create",{p_season:season.id,p_title:f.get("title"),p_day:f.get("day"),p_time:f.get("time")});stageNo=1;await refresh();return "Adventure created. Edit its destinations before opening."})};
   drawDetail();
  }
  function map(t,g){return '<div class="bb-odyssey-map"><div class="bb-map-heading"><span>✦ &nbsp; THE ENCHANTED ROUTE &nbsp; ✦</span><h3>'+esc(t.title)+'</h3><p>'+(preview?t.stages.length+' destinations available to preview':t.stages.filter(x=>x.completed).length+' of 7 destinations sealed')+'</p></div><div class="bb-map-route">'+t.stages.map(s=>{const open=!!(preview||s.prompt||s.completed);return '<button type="button" data-stage="'+s.number+'" class="bb-map-node '+(s.completed?"sealed":open?"available":"locked")+'" '+(!open?"disabled ":"")+'aria-pressed="'+(s.number===g.number)+'"><span class="bb-map-medallion">'+(s.completed?"✓":open?mapIcons[s.number-1]:"🔒")+'</span><small>DESTINATION '+s.number+'</small><strong>'+esc(open?s.title:"Sealed destination")+'</strong><span class="bb-map-state">'+(s.completed?"Sealed":open?"Explore":"Locked")+'</span></button>'}).join("")+'</div></div>'}
  function stageEdit(t,g){
   const missions=g.missions||[],shared=!!missions[0]?.shared;
   return '<details class="bb-card bb-section"><summary>Edit this destination (HQ)</summary><p>Changes are only allowed before the opening date.</p><form class="bb-list" data-odyssey-edit><label>Destination name<input class="bb-input" name="title" required maxlength="120" value="'+esc(g.title)+'"></label><label>Mission instructions<textarea class="bb-input" name="prompt" required maxlength="1000">'+esc(g.prompt)+'</textarea></label><label>Mission format<select class="bb-input" name="format">'+opt("individual","Individual slots",!shared)+opt("shared","Collective page goal",shared)+'</select></label><div class="bb-form-grid" data-shared-fields '+(!shared?"hidden":"")+'><label>Total team pages<input type="number" name="target" class="bb-input" min="1" max="100000" value="'+(g.page_target||1500)+'"></label><label>Minimum distinct readers<input type="number" name="readers" class="bb-input" min="1" max="100" value="'+(g.reader_target||3)+'"></label></div><div data-slot-editor>'+missions.map((m,i)=>slotEditor(m,i)).join("")+'</div><button type="button" class="bb-btn light" data-add-slot '+(shared?"hidden":"")+'>+ Add mission slot</button>'+action("Save destination","bb-btn")+'</form></details>';
  }
  function slotEditor(m={},i=0){return '<div class="bb-mission-editor" data-slot-editor-row><div class="bb-section-head"><strong>Mission slot</strong><button type="button" class="bb-btn light" data-remove-slot>Remove</button></div><label>Reading request<input class="bb-input" data-label maxlength="220" required value="'+esc(m.label||"")+'"></label><label>Minimum pages<input type="number" class="bb-input" data-pages min="0" max="100000" value="'+(m.pages||0)+'"></label><label><input type="checkbox" data-completed '+(m.completed?"checked":"")+'> Require a completed book</label><label><input type="checkbox" data-attest '+(m.attest?"checked":"")+'> Require reader confirmation of category, trope or other condition</label></div>'}
  function wireEdit(t,g){
   const f=detail.querySelector("[data-odyssey-edit]");if(!f)return;
   const list=f.querySelector("[data-slot-editor]"),format=f.querySelector("[name=format]"),add=f.querySelector("[data-add-slot]");
   function sync(){const shared=format.value==="shared";f.querySelector("[data-shared-fields]").hidden=!shared;add.hidden=shared;list.hidden=shared;if(shared)for(const el of list.querySelectorAll("input"))el.disabled=true;else for(const el of list.querySelectorAll("input"))el.disabled=false}
   add.onclick=()=>{if(list.children.length<10)list.insertAdjacentHTML("beforeend",slotEditor())};
   list.onclick=e=>{const b=e.target.closest("[data-remove-slot]");if(b&&list.children.length>1)b.closest("[data-slot-editor-row]").remove()};format.onchange=sync;sync();
   f.onsubmit=e=>{e.preventDefault();doAction(f,async()=>{const d=new FormData(f),shared=format.value==="shared",pages=shared?Number(d.get("target")):0,missions=shared?[{label:"Collective reading",pages,shared:true,completed:false,attest:false}]:Array.from(list.children).map(row=>({label:row.querySelector("[data-label]").value.trim(),pages:Number(row.querySelector("[data-pages]").value),completed:row.querySelector("[data-completed]").checked,attest:row.querySelector("[data-attest]").checked}));await rpc("society_odyssey_edit",{p_trial:t.id,p_stage:g.number,p_title:d.get("title"),p_prompt:d.get("prompt"),p_missions:missions,p_pages:pages,p_readers:shared?Number(d.get("readers")):missions.length});await refresh();return "Destination saved."})};
  }
  function previewMissions(g){return '<div class="bb-mission-grid">'+(g.missions||[]).map((m,i)=>'<article class="bb-mission"><span class="bb-tag">'+(m.shared?"Collective":"Mission "+(i+1))+'</span><h4>'+esc(m.label)+'</h4><p>'+(m.shared?num(g.page_target)+" total pages · "+g.reader_target+" distinct Besties":(m.completed?"Completed book":"Eligible pages")+(m.pages?" · "+num(m.pages)+" pages minimum":"")+(m.attest?" · Reader confirmation":""))+'</p></article>').join("")+'</div>'}
  function answerKey(g){return g.answers?.length?'<details class="bb-card bb-section"><summary>Reveal accepted answer'+(g.answers.length===1?'':'s')+'</summary><div class="bb-list">'+g.answers.map(a=>'<p><strong>'+esc(a)+'</strong></p>').join("")+'</div></details>':""}
  function entireTrial(t){
   return '<details class="bb-card bb-section"><summary><strong>View all '+t.stages.length+' '+(isOdyssey(t)?"destinations":"stages")+'</strong></summary><div class="bb-scroll-list bb-list" tabindex="0" aria-label="Complete private trial">'+t.stages.map(g=>'<article class="bb-card"><span class="bb-kicker">'+(isOdyssey(t)?"Destination ":"Stage ")+g.number+' · '+esc(isOdyssey(t)&&g.number>1?"After previous destination":fmt(g.unlocks_at))+'</span><h3>'+esc(g.title)+'</h3><p class="bb-trial-prompt">'+esc(g.prompt)+'</p>'+(g.choices?.length?'<p>Choices: '+g.choices.map(esc).join(" · ")+'</p>':"")+(isOdyssey(t)?previewMissions(g):answerKey(g))+'</article>').join("")+'</div></details>'
  }
  async function loadOdyssey(t,g,seq){
   const host=detail.querySelector("[data-missions]");if(!host)return;
   if(preview){host.innerHTML=previewMissions(g);return}
   try{const data=await rpc("society_odyssey_detail",{p_trial:t.id,p_team:team,p_stage:g.number});if(seq!==detailVersion||!host.isConnected)return;drawMissions(host,t,g,data)}
   catch(e){if(seq===detailVersion&&host.isConnected)host.textContent=e.message||"Unable to load reading missions."}
  }
  function drawMissions(host,t,g,d){
   const memberName=id=>d.members.find(m=>m.id===id)?.name||"Bestie";
   const active=t.active&&!g.completed&&!t.finish;
   const logs=d.logs||[],con=d.contributions||[],assign=d.assignments||[];
   host.innerHTML='<p class="bb-trial-small">Use existing eligible Crown logs entered after this destination unlocks. Books and pages cannot be reused on another destination. For literary categories, the contributing Bestie confirms the match; HQ may review it.</p><div class="bb-mission-grid">'+d.missions.map((m,i)=>{
    const slot=i+1,assigned=assign.find(a=>a.slot===slot)?.member,attached=con.filter(k=>k.slot===slot),valid=attached.filter(k=>k.valid),pages=valid.reduce((sum,k)=>sum+Number(k.pages),0),readers=new Set(valid.map(k=>k.member)).size,shared=m.shared,canAttach=active&&(shared||assigned&&(assigned===myId||staff));
    const available=logs.filter(l=>(staff||l.member===myId)&&(shared||l.member===assigned)&&(!m.completed||(!l.partial&&Number(l.pages)>=Number(m.pages||0))));
    return '<article class="bb-mission"><div class="bb-section-head"><span class="bb-tag">'+(shared?"Collective mission":"Mission "+slot)+'</span><span class="bb-mission-progress">'+(shared?num(pages)+" / "+num(d.page_target)+" pages · "+readers+" / "+d.reader_target+" readers":m.completed?(valid.length?"Book attached":"Book required"):num(pages)+" / "+num(m.pages)+" pages")+'</span></div><h4>'+esc(m.label)+'</h4>'+
    (!shared?'<p>'+ (assigned?"Assigned to "+esc(memberName(assigned)):"Awaiting assignment")+'</p>':'<p>Any teammate may contribute to this shared goal.</p>')+
    (active&&!shared&&!attached.length?'<form class="bb-list" data-assign="'+slot+'"><label>Assign a teammate<select class="bb-input" name="member">'+opt("","Unassigned",!assigned)+d.members.filter(u=>u.id===assigned||!assign.some(a=>a.member===u.id&&a.slot!==slot)).map(u=>opt(u.id,u.name,u.id===assigned)).join("")+'</select></label>'+action("Save assignment")+'</form>':"")+
    '<div class="bb-mission-logs">'+attached.map(k=>'<div class="bb-mission-log"><strong>'+esc(k.title)+'</strong><small>'+esc(k.author)+' · '+esc(k.name)+'</small><small>'+esc(k.started||"Start not recorded")+' – '+esc(k.date)+' · '+num(k.pages)+' pages · '+(k.partial?"Partial":"Completed")+(k.attested?" · Confirmed":"")+(!k.valid?" · Requires HQ review":"")+'</small>'+(active&&(staff||k.member===myId)?'<button type="button" class="bb-btn light bb-danger" data-remove-log="'+esc(k.id)+'" data-slot="'+slot+'">Remove entry</button>':"")+'</div>').join("")+'</div>'+
    (canAttach&&(!m.completed||!attached.length)?'<form class="bb-list" data-attach="'+slot+'"><label>Choose eligible reading log<select class="bb-input" name="log" required>'+opt("","Select a book")+available.map(l=>opt(l.id,memberName(l.member)+" · "+l.title+" by "+l.author+" · "+num(l.pages)+" pages · "+l.date)).join("")+'</select></label>'+(m.attest?'<label><input type="checkbox" name="attest" required> I confirm this book satisfies the mission.</label>':"")+(available.length?action("Attach reading log","bb-btn"):'<p class="bb-trial-small">No matching unused entries yet. Log reading in the Reading Log tab first.</p>')+'</form>':"")+'</article>'
   }).join("")+'</div>'+(active?'<form data-seal-odyssey class="bb-section">'+action("Seal destination & unlock next","bb-btn")+'</form>':"");
   const change=async(slot,act,member=null,log=null,attest=false)=>{await rpc("society_odyssey_change",{p_trial:t.id,p_team:team,p_stage:g.number,p_slot:slot,p_action:act,p_member:member,p_log:log,p_attest:attest});await loadOdyssey(t,g,detailVersion);return "Mission updated."};
   host.querySelectorAll("[data-assign]").forEach(f=>f.onsubmit=e=>{e.preventDefault();doAction(f,()=>{const val=new FormData(f).get("member");return change(Number(f.dataset.assign),val?"assign":"unassign",val||null)})});
   host.querySelectorAll("[data-attach]").forEach(f=>f.onsubmit=e=>{e.preventDefault();doAction(f,()=>{const d=new FormData(f);return change(Number(f.dataset.attach),"attach",null,d.get("log"),d.has("attest"))})});
   host.querySelectorAll("[data-remove-log]").forEach(b=>b.onclick=async()=>{if(busy||!confirm("Remove this reading entry from the unsealed mission? The Crown log stays intact."))return;busy=true;b.disabled=true;try{message(await change(Number(b.dataset.slot),"remove",null,b.dataset.removeLog))}catch(e){message(e.message)}finally{busy=false;b.disabled=false}});
   const seal=host.querySelector("[data-seal-odyssey]");if(seal)seal.onsubmit=e=>{e.preventDefault();doAction(seal,()=>submit(t,g,""))};
  }
  async function submit(t,g,answer){
   if(staff&&!confirm("Submit on behalf of this team? Your staff identity will be recorded."))return;
   const r=await rpc("society_crown_trial_submit",{p_trial:t.id,p_team:team,p_stage:g.number,p_answer:answer});
   if(r.ok){stageNo=Math.min(7,g.number+1);await refresh()}return r.message;
  }
  function drawDetail(){
   const seq=++detailVersion,t=rows.find(x=>x.id===selected);
   if(!t){detail.hidden=true;return}detail.hidden=false;
   const g=t.stages.find(x=>x.number===stageNo)||t.stages[0];if(!g){detail.innerHTML="<p>No stages configured.</p>";return}
   const odyssey=isOdyssey(t),canSubmit=!preview&&t.active&&g.prompt&&!g.completed&&!t.finish;
   detail.innerHTML='<section class="bb-trial-board"><div class="bb-section-head"><div><h3>'+esc(t.title)+'</h3><p>Opens '+esc(fmt(t.opens_at))+' · First +300 / Second +200 / Third +100</p></div><button type="button" class="bb-btn light" data-close>Close</button></div>'+
   (admin&&preview?'<form data-schedule class="bb-trial-schedule"><label>Opening day (Central)<input type="date" name="day" class="bb-input" required value="'+centralParts(t.opens_at).day+'"></label><label>Opening time (Central)<input type="time" name="time" class="bb-input" required value="'+centralParts(t.opens_at).time+'"></label>'+action("Save opening")+'</form><p class="bb-trial-small">Only unopened trials can be rescheduled.</p>':"")+
   (preview?entireTrial(t):"")+
   (t.finish?'<p class="bb-tag">Your team finished #'+t.finish.place+' · '+t.finish.points+' Crown points</p>':"")+
   (odyssey?map(t,g):'<div class="bb-trial-stage-buttons" aria-label="Trial stages">'+t.stages.map(s=>'<button type="button" class="bb-btn light '+(s.completed?"sealed":"")+'" data-stage="'+s.number+'" aria-pressed="'+(s.number===g.number)+'">'+(s.completed?"✓ ":s.prompt||preview?"":"🔒 ")+s.number+'</button>').join("")+'</div><p class="bb-trial-small">One new stage daily; seal up to two stages per Central calendar day when catching up.</p>')+
   '<article class="bb-trial-challenge"><span class="bb-kicker">'+(odyssey?"Destination ":"Stage ")+g.number+' of 7'+(odyssey?"":' · '+esc(fmt(g.unlocks_at)))+'</span><h3>'+esc(g.prompt||preview||g.completed?g.title:"Sealed")+'</h3>'+
   (g.prompt?'<p class="bb-trial-prompt">'+esc(g.prompt)+'</p>':'<p>This destination or stage is sealed. Complete the previous challenge'+(odyssey?".":" and wait for its opening.")+'</p>')+
   (g.completed?'<p class="bb-tag">✓ Sealed'+(g.proof?.solved?' · '+esc(g.proof.solved):"")+'</p>':"")+
   (odyssey&&g.prompt?'<div data-missions>Loading reading missions…</div>'+(admin&&preview?stageEdit(t,g):""):"")+
   (canSubmit&&!odyssey?'<form data-attempt class="bb-list">'+(g.choices?.length?'<div class="bb-trial-choice-grid">'+g.choices.map(a=>'<label class="bb-trial-choice"><input type="radio" required name="answer" value="'+esc(a)+'"> <span>'+esc(a)+'</span></label>').join("")+'</div>':'<label>Decoded answer<input class="bb-input" name="answer" required maxlength="200" autocomplete="off" placeholder="Enter your team answer"></label>')+action("Seal answer","bb-btn")+'</form>':preview&&g.choices?.length?'<div class="bb-trial-choice-grid">'+g.choices.map(a=>'<div class="bb-trial-choice">'+esc(a)+'</div>').join("")+'</div>':"")+
   (preview&&!odyssey?answerKey(g):"")+
   (preview?'<p class="bb-trial-small">Preview only — no answers or points submitted.</p>':!t.active&&!g.completed&&g.prompt?'<p>Submissions are closed.</p>':"")+'</article></section>';
   detail.querySelector("[data-close]").onclick=()=>{selected=null;drawDetail()};
   detail.querySelectorAll("[data-stage]").forEach(b=>b.onclick=()=>{stageNo=Number(b.dataset.stage);drawDetail()});
   const f=detail.querySelector("[data-schedule]");if(f)f.onsubmit=e=>{e.preventDefault();doAction(f,async()=>{const d=new FormData(f);await rpc("society_crown_trial_reschedule",{p_trial:t.id,p_day:d.get("day"),p_time:d.get("time")});await refresh();return "Opening time saved."})};
   const answer=detail.querySelector("[data-attempt]");if(answer)answer.onsubmit=e=>{e.preventDefault();doAction(answer,()=>submit(t,g,String(new FormData(answer).get("answer")||"")))};
   if(odyssey&&g.prompt){wireEdit(t,g);loadOdyssey(t,g,seq)}
  }
  async function refresh(){const seq=++version;try{const result=await rpc(preview?"society_crown_trial_preview":"society_crown_trial_state",preview?{p_season:season.id}:{p_season:season.id,p_team:team});if(seq!==version||!root.isConnected)return;rows=result||[];draw()}catch(e){message((e.code==="PGRST202"||String(e.message||"").includes("schema cache"))?(staff?"Crown Trials API is missing from Supabase. Run the complete private January Crown Trials & Odyssey SQL in the B&B project, then reload the API schema and refresh.":"Crown Trials are being prepared by HQ. Please check again soon."):"Crown Trials unavailable: "+(e.message||"Please retry."))}}
  root.querySelector("[data-trial-refresh]").onclick=()=>refresh();
  await refresh();
  if(!preview)interval=setInterval(()=>{if(!root.isConnected){clearInterval(interval);return}if(!document.hidden&&!root.closest("[hidden]")&&!busy&&!detail.querySelector("form"))refresh()},30000);
 }
 window.BB_CROWN_TRIALS={render};
})();
