/* Enchanted Trials: shared activity UI, original activity IDs, private submissions. */
(() => {
"use strict";
const kinds={reading_bingo:["Monthly Bingo","▦","activity-bingo.html"],alphabet_rush:["Alphabet Rush","Aa","activity-alphabet.html"],side_quest:["Quest Scroll","✦","activity-side-quest.html"]};
const palette=[
["#1e2547","#752748","#f4d4e2","#d4ae69"],["#5a264b","#a14b76","#ffe0e8","#eac5a0"],["#453351","#52735b","#f7e9df","#d6b280"],["#3a315a","#93628f","#f8dce8","#e8c77d"],
["#263a39","#94622b","#f7ebcc","#dfbb71"],["#492e58","#a05579","#f6dce5","#d4b37d"],["#252e48","#6b386f","#e3d8ef","#c8a574"],["#29433c","#7b353f","#e6e5d5","#c8ac70"],
["#402948","#9a6440","#eddce4","#cda773"],["#293f48","#742d49","#e2e7e4","#c9b294"],["#3c384d","#876b43","#eee1d3","#cfb276"],["#343a50","#79324e","#f4dbe5","#dcbf8c"]];
const e=v=>String(v??"").replace(/[&<>"']/g,x=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[x]));
const get=r=>{if(r.error)throw r.error;return r.data};
const q=(r,id)=>r.querySelector("#"+id);
const asConfig=x=>typeof x==="string"?JSON.parse(x):x||{};
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const show=(el,message,error=false)=>{el.textContent=message;el.classList.toggle("bb-error",error)};
const nowOpen=a=>!!a&&["published","scheduled"].includes(a.status)&&(!a.starts_at||Date.parse(a.starts_at)<=Date.now())&&(!a.ends_at||Date.parse(a.ends_at)>Date.now())&&(!a.publish_at||Date.parse(a.publish_at)<=Date.now());
const monthOf=d=>{if(!d)return "";const p=new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",year:"numeric",month:"2-digit"}).formatToParts(new Date(d));return p.find(x=>x.type==="year").value+"-"+p.find(x=>x.type==="month").value};
const dateLabel=d=>d?new Date(d).toLocaleDateString("en-US",{timeZone:"America/Chicago",month:"short",day:"numeric"}):"";
const letters="ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("");
const formText=(label,name,value="",required=true,max=500)=>'<label class="bb-field">'+e(label)+'<input class="bb-input" name="'+e(name)+'" value="'+e(value)+'" maxlength="'+max+'" '+(required?"required":"")+'></label>';
const formArea=(label,name,value="",required=false)=>'<label class="bb-field">'+e(label)+'<textarea class="bb-input" rows="4" name="'+e(name)+'" '+(required?"required":"")+'>'+e(value)+'</textarea></label>';
const btn=(title,id,cls="bb-btn")=>'<button type="button" class="'+cls+'" id="'+id+'">'+e(title)+'</button>';
function dialog(title,body){const d=document.createElement("dialog");d.className="bb-dialog bb-trial-dialog";d.innerHTML='<div class="bb-section-head"><h2>'+e(title)+'</h2>'+btn("×","close-quest","bb-btn light")+'</div>'+body;document.body.append(d);q(d,"close-quest").onclick=()=>d.close();d.addEventListener("close",()=>d.remove(),{once:true});d.showModal();return d}
function submit(d,callback){const f=d.querySelector("form");f.addEventListener("submit",async ev=>{ev.preventDefault();const b=f.querySelector('button[type="submit"]'),s=q(d,"trial-dialog-status");b.disabled=true;try{await callback(new FormData(f),s)}catch(err){show(s,err.message||"Unable to save. Please try again.",true)}finally{b.disabled=false}})}
function nameMonth(month){return new Date(month+"-01T12:00:00Z").toLocaleDateString("en-US",{month:"long",year:"numeric",timeZone:"UTC"})}
function frame(c,kind,a,cfg,archive=[]){
 const month=monthOf(a?.starts_at)||c.edition.start.slice(0,7),index=Number(month.slice(5,7))-1,colors=palette[index]||palette[0],title=a?.title||kinds[kind][0],isJan=index===0;
 c.main.innerHTML='<section class="bb-trial" data-trial="'+kind+'" style="--trial-ink:'+colors[0]+';--trial-accent:'+colors[1]+';--trial-pink:'+colors[2]+';--trial-gold:'+colors[3]+'"><nav class="bb-trial-nav" aria-label="Activity navigation">'+c.link("activities.html","← Enchanted Quarters","bb-btn light")+Object.entries(kinds).map(([key,[name,symbol,path]])=>c.link(path,name,key===kind?"bb-btn":"bb-btn light")).join("")+'</nav><header class="bb-trial-hero '+(isJan?"bb-trial-january":"")+'"><div><p class="bb-kicker">'+e(nameMonth(month))+' Edition</p><h1>'+e(title)+'</h1><span class="bb-trial-kind">'+e((kind==="alphabet_rush"||cfg.mode==="community"||cfg.participation_mode==="community"?"Community activity":"Individual activity")+" · "+(a?.eligibility==="honors_only"?"Honors members":"All Besties"))+'</span><p>'+e(a?.description||"Your next literary adventure awaits.")+'</p></div><span class="bb-trial-seal" aria-hidden="true">'+e(kinds[kind][1])+'</span></header><div class="bb-trial-layout"><section class="bb-trial-main bb-card"><div class="bb-section-head"><div><span class="bb-tag">'+(nowOpen(a)?"Open":a?.status==="archived"?"Archived":"Closed / upcoming")+'</span><span class="bb-trial-dates">'+e(dateLabel(a?.starts_at))+' – '+e(dateLabel(a?.ends_at))+'</span></div>'+btn("Refresh","trial-refresh","bb-btn light")+'</div><div id="trial-progress"></div><div id="trial-board"></div><p id="trial-status" role="status"></p></section><aside class="bb-trial-sidebar"><details class="bb-card bb-trial-guide" open><summary>✦ How to play</summary><p>'+e(cfg.instructions||"Open an activity to view your instructions.")+'</p></details><div class="bb-card" id="trial-side"></div><div class="bb-card" id="trial-reward"><h3>◇ Everglows &amp; crests</h3><p>'+e(kind==="reading_bingo"?"Complete the entire board to earn your Bingo recognition.":kind==="alphabet_rush"?"Earn recognition for completed books and completed rounds, not reservations.":"Complete the Quest Scroll to earn recognition.")+'</p>'+c.link("gilded-vault.html","Reward guide","bb-btn light")+'</div>'+(archive.length?'<label class="bb-card bb-field">Activity records<select class="bb-input" id="trial-archive"><option value="">Choose a board</option>'+archive.map(x=>'<option value="'+e(x.id)+'" '+(x.id===a?.id?'selected':'')+'>'+e(x.title)+'</option>').join("")+'</select></label>':"")+'</aside></div></section>'+c.footer();
 if(matchMedia("(max-width: 760px)").matches)c.main.querySelector(".bb-trial-guide").open=false;const sel=q(c.main,"trial-archive");if(sel)sel.onchange=()=>{if(sel.value)location.href=c.to(kinds[kind][2]+"?id="+encodeURIComponent(sel.value))};
 return {root:c.main,board:q(c.main,"trial-board"),side:q(c.main,"trial-side"),status:q(c.main,"trial-status"),progress:q(c.main,"trial-progress"),refresh:q(c.main,"trial-refresh")};
}
function progress(ui,n,max,label){ui.progress.innerHTML='<div class="bb-section-head bb-trial-count"><b>'+e(label)+'</b><span>'+n+' / '+max+'</span></div><div class="bb-trial-meter" role="progressbar" aria-valuenow="'+n+'" aria-valuemin="0" aria-valuemax="'+max+'"><span style="width:'+Math.min(100,100*n/Math.max(max,1))+'%"></span></div>'}
async function findActivity(c,kind){
 const {client,edition}=c, id=new URLSearchParams(location.search).get("id");
 if(id&&!uuid.test(id))throw Error("This activity link is invalid.");
 let tq=client.from("campus_activity_templates").select("id,template_key").eq("template_key",kind);if(!c.isStaff)tq=tq.eq("is_active",true);const ts=get(await tq);
 if(!ts.length)throw Error("This activity template is unavailable.");
 const list=get(await client.from("campus_activities").select("id,title,description,template_id,template_config,starts_at,ends_at,publish_at,status,eligibility").eq("template_id",ts[0].id).order("starts_at",{ascending:false}).limit(48));
 const rows=list.filter(x=>c.isStaff||(x.eligibility==="all_besties"&&["published","scheduled","archived"].includes(x.status)));
 let activity=id?rows.find(x=>x.id===id):rows.find(x=>monthOf(x.starts_at)===edition.start.slice(0,7)&&nowOpen(x));if(!activity&&!id&&c.isStaff)activity=rows.find(x=>monthOf(x.starts_at)===edition.start.slice(0,7));
 if(id&&!activity){const r=await client.from("campus_activities").select("id,title,description,template_id,template_config,starts_at,ends_at,publish_at,status,eligibility").eq("id",id).eq("template_id",ts[0].id).maybeSingle();if(!r.error&&r.data&&(c.isStaff||r.data.eligibility==="all_besties"))activity=r.data}
 return {activity,rows,id};
}
async function bingo(c,a,rows){
 const cfg=asConfig(a.template_config),size=Number(cfg.board_size),prompts=cfg.prompts;
 if(![3,4,5].includes(size)||!Array.isArray(prompts)||prompts.length!==size*size)throw Error("HQ is still preparing this Bingo board.");
 const ui=frame(c,"reading_bingo",a,cfg,rows),free=Number.isInteger(cfg.free_index)?cfg.free_index:-1,community=cfg.mode==="community";
 let marks=new Map(),counts=[],busy=false;
 async function refresh(){
  marks=new Map(get(await c.client.from("campus_bingo_marks").select("id,square_index,book_title,book_author").eq("activity_id",a.id).eq("member_id",c.user.id)).map(x=>[x.square_index,x]));
  if(community){const r=await c.client.rpc("get_campus_bingo_progress",{p_activity_id:a.id});if(r.error&&!c.isStaff)throw r.error;counts=Array(size*size).fill(0);for(const row of r.data||[])counts[row.square_index]=Number(row.contributor_count||0)}
  render();
 }
 function render(){
  const complete=community?counts.filter(n=>n>0).length:marks.size;progress(ui,complete,size*size,community?"Community progress":"My reading progress");
  ui.board.innerHTML='<div class="bb-trial-bingo" style="--squares:'+size+'">'+prompts.map((p,i)=>'<button type="button" class="bb-bingo-square '+(marks.has(i)||community&&counts[i]>0?"is-marked":"")+'" data-square="'+i+'" aria-pressed="'+marks.has(i)+'"><span class="bb-square-symbol">'+(marks.has(i)?"✦":i===free?"♡":"◇")+'</span><span>'+e(p)+'</span>'+(community?'<small>'+Number(counts[i]||0)+' Besties</small>':"")+'</button>').join("")+'</div>'+(complete===size*size?'<p class="bb-completion-seal">♛ Bingo Enchanted! Your board is complete.</p>':"");
  ui.side.innerHTML='<h3>My marked squares</h3><div class="bb-trial-scroll">'+([...marks.entries()].sort((x,y)=>x[0]-y[0]).map(([i,x])=>'<article><strong>'+e(prompts[i])+'</strong><p>'+e(x.book_title?x.book_title+" — "+x.book_author:"Marked")+'</p></article>').join("")||'<p>Your qualifying reads will appear here.</p>')+'</div><p class="bb-trial-small">Your personal board is private from other Besties.</p>';
  ui.board.querySelectorAll("[data-square]").forEach(b=>b.onclick=()=>pick(Number(b.dataset.square)));
 }
 function pick(i){if(busy)return;const m=marks.get(i),open=nowOpen(a),requireBook=cfg.collect_books===true&&i!==free;
  const d=dialog(prompts[i],'<form class="bb-list"><p>'+e(i===free?"Your free square — no book required.":requireBook?"Enter your qualifying read to mark this square.":"Mark this square once you have completed the prompt.")+'</p>'+(i!==free?formText("Book title","title",m?.book_title,requireBook,150)+formText("Author","author",m?.book_author,requireBook,100):"")+(open&&!m?'<button class="bb-btn" type="submit">Mark square</button>':m&&open?btn("Remove my mark","remove-mark","bb-btn light"):'<p>Viewing saved progress.</p>')+'<p id="trial-dialog-status" role="status"></p></form>');
  if(open&&!m)submit(d,async(f,s)=>{busy=true;try{get(await c.client.from("campus_bingo_marks").insert({activity_id:a.id,member_id:c.user.id,square_index:i,book_title:String(f.get("title")||"").trim()||null,book_author:String(f.get("author")||"").trim()||null}));await refresh();d.close();show(ui.status,"Square saved!")}finally{busy=false}});
  if(m||!open)d.querySelectorAll("input").forEach(x=>x.readOnly=true);const remove=q(d,"remove-mark");if(remove)remove.onclick=async()=>{if(!confirm("Remove this mark?"))return;remove.disabled=true;try{get(await c.client.from("campus_bingo_marks").delete().eq("id",m.id).eq("member_id",c.user.id));await refresh();d.close()}catch(err){show(q(d,"trial-dialog-status"),err.message,true);remove.disabled=false}};
 }
 ui.refresh.onclick=()=>refresh().catch(x=>show(ui.status,x.message,true));await refresh();
}
async function alpha(c,found){
 const client=c.client,id=found.id||found.activity?.id;
 let rounds=[],active=found.activity,entries={},ui,busy=false,selected=null,rootId=null;
 // A completed root can be opened through its persisted snapshot even after archival.
 if(id){const own=get(await client.from("society_alphabet_rounds").select("root_id,round_no,activity_id,completed_at,board_snapshot").eq("activity_id",id).maybeSingle());rootId=own?.root_id||null}
 if(!rootId&&!active){const current=(await client.from("society_alphabet_rounds").select("root_id,round_no,activity_id,completed_at,board_snapshot").not("completed_at","is",null).order("completed_at",{ascending:false}).limit(20));const row=(current.data||[]).find(x=>monthOf(x.completed_at)===c.edition.start.slice(0,7));rootId=row?.root_id||null}
 if(rootId){rounds=get(await client.from("society_alphabet_rounds").select("root_id,round_no,activity_id,completed_at,board_snapshot").eq("root_id",rootId).order("round_no"));const r=rounds.find(x=>!x.completed_at)||rounds.at(-1);
  if(r&&!r.completed_at&&r.activity_id!==active?.id){const d=await client.from("campus_activities").select("id,title,description,template_id,template_config,starts_at,ends_at,publish_at,status,eligibility").eq("id",r.activity_id).maybeSingle();if(!d.error&&d.data)active=d.data}
  if(r?.completed_at)active={...(active||{}),id:r.activity_id,title:"Alphabet Rush · Completed",status:"archived"};
 }
 if(!active)throw Error("Alphabet Rush is awaiting HQ setup.");
 const cfg=asConfig(active.template_config);
 ui=frame(c,"alphabet_rush",active,cfg.instructions?cfg:{instructions:"Reserve a letter using a matching book title and author. Ignore A, An and The. Mark your reserved letter complete after finishing the book. All 26 must be completed to unlock the next round."},found.rows);
 const current=()=>rounds.find(x=>x.activity_id===active.id);
 function snapshot(r){const data=Array.isArray(r?.board_snapshot)?r.board_snapshot:[];return Object.fromEntries(data.map(x=>[x.letter,{...x,completed_at:x.completed_at||r.completed_at,name:x.claimed_by||""}]))}
 function drawSnapshot(r){const d=dialog("Completed Round "+r.round_no,'<div class="bb-trial-snapshot-grid">'+letters.map(l=>{const x=snapshot(r)[l];return '<article><b>'+l+'</b><p>'+e(x?.book_title||"—")+'</p><small>'+e(x?.book_author||"")+'</small></article>'}).join("")+'</div>');}
 function render(){
  const round=current()?.round_no||1,claimed=Object.keys(entries).length,done=Object.values(entries).filter(x=>x.completed_at).length;progress(ui,done,26,"Round "+round+" · completed books");ui.progress.insertAdjacentHTML("beforeend",'<p class="bb-alpha-status-line">'+claimed+' reserved · '+done+' completed · '+(26-claimed)+' available</p>');
  ui.board.innerHTML='<div class="bb-trial-letters">'+letters.map(l=>'<button type="button" class="bb-letter '+(entries[l]?.completed_at?"completed":entries[l]?"claimed":"")+(entries[l]?.member_id===c.user.id?" mine":"")+'" data-letter="'+l+'"><strong>'+l+'</strong><small>'+e(entries[l]?.completed_at?"✓ Completed":entries[l]?"Reserved · "+(entries[l].name||"Bestie"):"Available")+'</small></button>').join("")+'</div>'+(current()?.completed_at?'<p class="bb-completion-seal">♛ '+(round===3?"All three rounds complete!":"Round completed!")+'</p>':"");
  ui.side.innerHTML='<h3>Who claimed what</h3><div class="bb-trial-scroll">'+(letters.filter(l=>entries[l]).map(l=>'<article><strong>'+l+' · '+e(entries[l].name||"Bestie")+'</strong><p>'+e(entries[l].book_title)+' · '+e(entries[l].book_author)+'</p><small>'+(entries[l].completed_at?'✓ Completed':'◷ Reserved')+'</small></article>').join("")||"<p>Be the first to claim a letter!</p>")+'</div><div class="bb-section-head"><h3>Round keepsakes</h3></div><div class="bb-round-minis">'+[1,2,3].map(n=>{const r=rounds.find(x=>x.round_no===n);return r?.completed_at?'<button type="button" class="bb-mini-board" data-round="'+n+'" aria-label="Zoom completed round '+n+'"><b>Round '+n+' · ✓</b><span>'+letters.map(l=>'<i>'+l+'</i>').join("")+'</span><small>Zoom board</small></button>':'<div class="bb-mini-board"><b>Round '+n+'</b><small>'+(r||n===round?"Active":"Locked")+'</small></div>'}).join("")+'</div>';
  ui.board.querySelectorAll("[data-letter]").forEach(b=>b.onclick=()=>claim(b.dataset.letter));
  ui.side.querySelectorAll("[data-round]").forEach(b=>b.onclick=()=>drawSnapshot(rounds.find(r=>r.round_no===Number(b.dataset.round))));
 }
 async function refresh(){
  if(rootId){const list=get(await client.from("society_alphabet_rounds").select("root_id,round_no,activity_id,completed_at,board_snapshot").eq("root_id",rootId).order("round_no"));rounds=list;const next=list.find(x=>!x.completed_at);if(next&&next.activity_id!==active.id){location.replace(c.to("activity-alphabet.html?id="+next.activity_id));return}}
  if(current()?.completed_at){entries=snapshot(current());render();return}
  const rows=get(await client.from("campus_alphabet_entries").select("id,letter,member_id,book_title,book_author,completed_at").eq("activity_id",active.id).order("letter"));
  const ids=[...new Set(rows.map(r=>r.member_id))];const names=ids.length?(await client.from("profiles").select("id,display_name").in("id",ids)).data||[]:[];
  const map=new Map(names.map(r=>[r.id,r.display_name]));entries=Object.fromEntries(rows.map(r=>[r.letter,{...r,name:map.get(r.member_id)||"Bestie"}]));render();
 }
 function claim(l){
  const x=entries[l],open=nowOpen(active)&&!current()?.completed_at,own=x?.member_id===c.user.id;
  const d=dialog("Letter "+l,'<form class="bb-list">'+(x?'<p><strong>'+e(x.name||"Claimed")+'</strong> · '+e(x.book_title)+' by '+e(x.book_author)+'</p>'+(x.completed_at?'<p class="bb-quest-result">✓ Book completed</p>':own&&open?btn("Mark book completed","finish-letter")+btn("Release reservation","release-letter","bb-btn light"):'<p>Reserved · reading in progress</p>'):open?formText("Book title","title","",true,150)+formText("Author","author","",true,100)+'<button type="submit" class="bb-btn">Reserve '+l+'</button>':'<p>This round is closed.</p>')+'<p id="trial-dialog-status" role="status"></p></form>');
  if(!x&&open)submit(d,async(f,s)=>{const title=String(f.get("title")).trim(),author=String(f.get("author")).trim();if(title.replace(/^(the|an|a)\s+/i,"").trim().charAt(0).toUpperCase()!==l)throw Error("Choose a book title beginning with "+l+" (ignore A, An or The).");busy=true;try{const r=await client.from("campus_alphabet_entries").insert({activity_id:active.id,member_id:c.user.id,letter:l,book_title:title,book_author:author});if(r.error){await refresh();throw Error(r.error.code==="23505"?"Another Bestie already claimed that letter.":r.error.message)}d.close();if(!rootId){const rr=await client.from("society_alphabet_rounds").select("root_id").eq("activity_id",active.id).maybeSingle();rootId=rr.data?.root_id||null}await refresh();show(ui.status,"Letter reserved! Return when you finish the book.")}finally{busy=false}});
  const finish=q(d,"finish-letter");if(finish)finish.onclick=async()=>{if(!confirm("Confirm that you have finished this book? Completed letters will be locked."))return;finish.disabled=true;busy=true;try{get(await client.rpc("society_complete_alphabet_letter",{p_entry:x.id}));if(!rootId){const rr=await client.from("society_alphabet_rounds").select("root_id").eq("activity_id",active.id).maybeSingle();rootId=rr.data?.root_id||null}d.close();await refresh();show(ui.status,"Book completed! Your contribution now counts toward the round.")}catch(err){show(q(d,"trial-dialog-status"),err.message,true);finish.disabled=false}finally{busy=false}};
  const rel=q(d,"release-letter");if(rel)rel.onclick=async()=>{if(!confirm("Release this claim?"))return;rel.disabled=true;try{get(await client.from("campus_alphabet_entries").delete().eq("id",x.id).eq("member_id",c.user.id));d.close();await refresh()}catch(err){show(q(d,"trial-dialog-status"),err.message,true);rel.disabled=false}};
 }
 ui.refresh.onclick=()=>refresh().catch(x=>show(ui.status,x.message,true));await refresh();setInterval(()=>{if(!document.hidden&&!busy)refresh().catch(()=>{})},15000);
}
async function quests(c,a,rows){
 const cfg=asConfig(a.template_config),missions=cfg.missions||[],mode=cfg.participation_mode==="community"?"community":"individual";
 if(!missions.length)throw Error("HQ has not prepared the Quest Scroll.");
 const ui=frame(c,"side_quest",a,cfg,rows),client=c.client;let completions=new Map(),responses=new Map(),names=[],claimNames=new Map(),diary="",busy=false;
 async function refresh(){
  const [done,resp,finish]=await Promise.all([client.from("campus_side_quest_completions").select("id,mission_id,member_id,participation_mode").eq("activity_id",a.id),client.from("society_quest_responses").select("mission_id,response").eq("activity_id",a.id).eq("member_id",c.user.id),client.rpc("society_quest_finishers",{p_activity:a.id})]);
  completions=new Map(get(done).map(x=>[x.mission_id,x]));responses=new Map(get(resp).map(x=>[x.mission_id,x.response]));names=finish.error?[]:finish.data||[];if(mode==="community"){const ids=[...new Set([...completions.values()].map(x=>x.member_id))];if(ids.length){const p=await client.from("profiles").select("id,display_name").in("id",ids);claimNames=new Map((p.data||[]).map(x=>[x.id,x.display_name]));}}render();
 }
 function render(){
  const count=missions.filter(m=>completions.has(m.id)).length;progress(ui,count,missions.length,mode==="community"?"Community quest progress":"My quest progress");
  ui.board.innerHTML='<div class="bb-quest-grid">'+missions.map(m=>{const complete=completions.has(m.id),r=responses.get(m.id);return '<article class="bb-quest-scroll"><span class="bb-quest-symbol">'+e(m.icon||m.emoji||"✦")+'</span><div><small>'+e(({goals:"My intentions",quiz:"Personality quiz",puzzle:"Riddle challenge",books:"Three-book display",response:"Written response"})[m.mission_type]||"Quest")+'</small><h3>'+e(m.title)+'</h3><p>'+e(m.desc||m.description)+'</p>'+(r?.result?'<p class="bb-quest-result">'+e(r.result)+'</p>':"")+(m.mission_type==="books"&&r?.values?.length?'<div class="bb-book-keepsakes">'+r.values.map(x=>'<span>▤ '+e(x)+'</span>').join("")+'</div>':"")+'</div><button class="bb-btn '+(complete?"light":"")+'" data-quest="'+e(m.id)+'">'+(complete?"✓ View":"Open quest")+'</button></article>'}).join("")+'</div>'+(count===missions.length?'<p class="bb-completion-seal">♛ Quest Conqueror! The scroll is complete.</p>':"");
  ui.side.innerHTML='<h3>Quest progress</h3><div class="bb-trial-scroll">'+missions.map(m=>'<article><strong>'+e(m.title)+'</strong><p>'+(completions.has(m.id)?"✓ Completed"+(mode==="community"?" · "+e(claimNames.get(completions.get(m.id).member_id)||"Bestie"):""):"Awaiting completion")+'</p></article>').join("")+'</div><h3>Quest Scroll completers</h3><div class="bb-trial-scroll">'+(names.map(n=>'<p>✦ '+e(n)+'</p>').join("")||'<p>No complete scrolls to reveal yet.</p>')+'</div><p class="bb-trial-small">Private answers and diary entries are never displayed here.</p>';
  ui.board.querySelectorAll("[data-quest]").forEach(b=>b.onclick=()=>openQuest(missions.find(m=>m.id===b.dataset.quest)));
 }
 function openQuest(m){
  const kind=m.mission_type||"checkoff",r=responses.get(m.id)||{},values=r.values||[],done=completions.get(m.id),editable=nowOpen(a)&&(!done||done.member_id===c.user.id);let fields="";
  if(kind==="quiz")fields=(m.questions||[]).map((question,i)=>'<fieldset class="bb-quiz-question"><legend>'+e(question.question)+'</legend>'+question.options.map((opt,j)=>'<label><input type="radio" name="v'+i+'" value="'+["A","B","C"][j]+'" '+(values[i]===["A","B","C"][j]?"checked":"")+' required '+(!editable?"disabled":"")+'><span>'+e(opt)+'</span></label>').join("")+'</fieldset>').join("");
  else if(kind==="puzzle")fields=(m.riddles||[]).map((x,i)=>formText(x.question,"v"+i,values[i])).join("");
  else if(["goals","books","response"].includes(kind))fields=(m.labels||["Your response"]).map((x,i)=>formText(x,"v"+i,values[i])).join("");
  const count=kind==="quiz"?(m.questions||[]).length:kind==="puzzle"?(m.riddles||[]).length:kind==="checkoff"?0:(m.labels||["Your response"]).length;
  const d=dialog(m.title,'<form class="bb-list"><p>'+e(m.desc||m.description)+'</p>'+(r.result?'<p class="bb-quest-result">'+e(r.result)+'</p>':"")+fields+(editable?'<button class="bb-btn" type="submit">'+(done?"Save my response":"Complete quest")+'</button>':"<p>This quest is view-only.</p>")+(done?.member_id===c.user.id&&editable?btn("Undo completion","undo-quest","bb-btn light"):"")+'<p id="trial-dialog-status" role="status"></p></form>');
  if(!editable)d.querySelectorAll("input,textarea").forEach(x=>x.readOnly=true);
  if(editable)submit(d,async(f,s)=>{busy=true;try{const v=Array.from({length:count},(_,i)=>String(f.get("v"+i)||"").trim());const output=get(await client.rpc("society_submit_quest",{p_activity:a.id,p_mission:m.id,p_values:v}));await refresh();if(output?.result){show(s,output.result);d.querySelector('button[type="submit"]').textContent="Save response"}else d.close();show(ui.status,"Quest progress saved!")}finally{busy=false}});
  const undo=q(d,"undo-quest");if(undo)undo.onclick=async()=>{if(!confirm("Undo your completion? Your private response will remain saved."))return;undo.disabled=true;try{get(await client.from("campus_side_quest_completions").delete().eq("id",done.id).eq("member_id",c.user.id));await refresh();d.close()}catch(err){show(q(d,"trial-dialog-status"),err.message,true);undo.disabled=false}};
 }
 const d=await client.from("campus_side_quest_diaries").select("journal").eq("activity_id",a.id).eq("member_id",c.user.id).maybeSingle();diary=d.data?.journal||"";
 ui.root.querySelector(".bb-trial-main").insertAdjacentHTML("beforeend",'<details class="bb-trial-diary"><summary>My private quest diary</summary><form class="bb-list">'+formArea("Private notes","diary",diary)+(nowOpen(a)?'<button class="bb-btn" type="submit">Save diary</button>':"")+'<p id="diary-status" role="status"></p></form></details>');
 const f=ui.root.querySelector(".bb-trial-diary form");f.onsubmit=async ev=>{ev.preventDefault();if(!nowOpen(a))return;try{get(await client.from("campus_side_quest_diaries").upsert({activity_id:a.id,member_id:c.user.id,journal:String(new FormData(f).get("diary")),updated_at:new Date().toISOString()},{onConflict:"activity_id,member_id"}));show(q(ui.root,"diary-status"),"Diary saved privately.")}catch(err){show(q(ui.root,"diary-status"),err.message,true)}};
 ui.refresh.onclick=()=>refresh().catch(x=>show(ui.status,x.message,true));await refresh();if(mode==="community")setInterval(()=>{if(!document.hidden&&!busy)refresh().catch(()=>{})},15000);
}
async function play(c,kind){
 if(!c.protectedPage())return;
 try{const found=await findActivity(c,kind);if(kind==="alphabet_rush")await alpha(c,found);else if(!found.activity)throw Error("This month's activity has not opened yet.");else if(kind==="reading_bingo")await bingo(c,found.activity,found.rows);else await quests(c,found.activity,found.rows)}
 catch(err){c.main.innerHTML=c.intro(kinds[kind][0],"An enchanted adventure awaits.")+'<div class="bb-card"><p>'+e(err.message||"Activity unavailable.")+'</p>'+c.link("activities.html","Return to Enchanted Quarters")+'</div>'+c.footer()}
}
// The native Council editor uses the same server configuration as the public boards.
// Existing interaction records lock a board; no accidental prompt/mission replacement.
async function studio(c,root,requestedMonth){
 const client=c.client;
 let month=requestedMonth||c.edition.start.slice(0,7),kind="reading_bingo",activity=null,configuration=null,sequence=0;
 root.innerHTML='<div class="bb-section-head"><h2>Monthly activity studio</h2><span class="bb-tag">Prepare &amp; schedule</span></div><p>Choose an edition, customize its three activities, and schedule them for midnight Central. Boards with recorded progress are protected.</p><label class="bb-field">Edition month<input class="bb-input" type="month" id="studio-month" value="'+e(month)+'" min="'+e(c.edition.start.slice(0,7))+'"></label><div class="bb-tabs" id="studio-kinds">'+Object.entries(kinds).map(([key,[name]])=>'<button type="button" data-kind="'+key+'" aria-selected="'+(kind===key)+'">'+name+'</button>').join("")+'</div><div id="studio-content"></div>';
 const ed=q(root,"studio-content");
 function fresh(){
  if(month==="2027-01"&&window.BB_JANUARY_TRIALS?.[kind])return structuredClone(window.BB_JANUARY_TRIALS[kind]);
  return {title:nameMonth(month)+" "+kinds[kind][0],description:"",config:kind==="reading_bingo"?{mode:"personal",board_size:5,prompts:Array(25).fill("").map((x,i)=>i===12?"FREE SPACE":""),free_index:12,collect_books:true,instructions:""}:kind==="alphabet_rush"?{instructions:"Reserve a matching book title and author. Ignore A, An and The. Mark completed after finishing the book."}:{participation_mode:"individual",instructions:"",missions:[]}};
 }
 async function load(){
  const seq=++sequence;ed.innerHTML="<p>Opening activity studio…</p>";
  const [y,n]=month.split("-").map(Number),end=new Date(Date.UTC(y,n,1)).toISOString().slice(0,10);
  try{const templates=get(await client.from("campus_activity_templates").select("id").eq("template_key",kind).eq("is_active",true));if(!templates.length)throw Error("This activity template is unavailable.");
   const newMonth=new Date(Date.UTC(y,n-1,1)).toISOString().slice(0,10);
   const records=get(await client.from("campus_activities").select("id,title,description,template_config,status,starts_at").eq("template_id",templates[0].id).gte("starts_at",newMonth).lt("starts_at",end).order("created_at",{ascending:true}));
   if(seq!==sequence)return;if(records.length>1){ed.innerHTML='<p class="bb-empty">This edition already has multiple records or rounds. Its historical boards are protected. Open the activity for round archives.</p>';return}
   activity=records[0]||null;configuration=activity?{title:activity.title,description:activity.description,config:asConfig(activity.template_config)}:fresh();render();
  }catch(err){if(seq===sequence)show(ed,err.message,true)}
 }
 const sel=(label,name,opts,value)=>'<label class="bb-field">'+e(label)+'<select class="bb-input" name="'+name+'">'+opts.map(([v,l])=>'<option value="'+e(v)+'" '+(v===value?"selected":"")+'>'+e(l)+'</option>').join("")+'</select></label>';
 function missionFields(m,i){
  const type=m.mission_type||"checkoff", lines=type==="quiz"?(m.questions||[]).map(q=>[q.question,...q.options].join(" | ")).join("\n"):type==="puzzle"?(m.riddles||[]).map(r=>r.question+" | "+r.answer).join("\n"):(m.labels||["Your response"]).join("\n");
  return '<article class="bb-quest-studio-row" data-mission="'+i+'" data-id="'+e(m.id||crypto.randomUUID())+'"><div class="bb-section-head"><strong>Quest '+(i+1)+'</strong><button class="bb-btn light" type="button" data-remove="'+i+'">Remove</button></div>'+formText("Quest title","quest-title",m.title,true)+formArea("Quest task","quest-desc",m.desc||m.description,true)+sel("Quest format","quest-type",[["checkoff","Checkoff"],["goals","Reading intentions"],["quiz","Personality quiz"],["puzzle","Riddles"],["books","Book selections"],["response","Written responses"]],type)+formArea("Format details","quest-details",lines)+'<small>Quiz: one question per line, separated by | then three choices. Riddles: one riddle | answer per line. Other prompts: one field label per line.</small>'+formArea("Quiz results (A, B, C; one per line)","quest-results",(m.results||[]).join("\n"))+'</article>';
 }
 function readMissions(){
  return [...ed.querySelectorAll("[data-mission]")].map(row=>{
   const v=n=>row.querySelector('[name="'+n+'"]').value.trim(),type=v("quest-type"),title=v("quest-title"),desc=v("quest-desc"),lines=v("quest-details").split(/\n/).map(x=>x.trim()).filter(Boolean),r={id:row.dataset.id,title,desc,description:desc,mission_type:type,icon:({quiz:"☾",puzzle:"♜",books:"❖",goals:"✦"})[type]||"✧"};
   if(type==="quiz"){r.questions=lines.map(x=>{const [question,...options]=x.split("|").map(v=>v.trim());return {question,options}});r.results=v("quest-results").split(/\n/).filter(Boolean);}
   else if(type==="puzzle")r.riddles=lines.map(x=>{const [question,answer]=x.split("|").map(v=>v.trim());return {question,answer}});
   else if(type!=="checkoff")r.labels=lines;
   return r;
  })
 }
 function render(){
  const d=configuration,cfg=d.config||{};
  ed.innerHTML='<form class="bb-list" id="studio-form"><div class="bb-section-head"><h3>'+e(kinds[kind][0])+'</h3><span class="bb-tag">'+e(activity?.status||"New edition")+'</span></div>'+(activity?c.link(kinds[kind][2]+"?id="+activity.id,"Preview activity","bb-btn light"):"")+''+formText("Activity title","title",d.title,true,150)+formArea("Activity description","description",d.description)+formArea("Member instructions","instructions",cfg.instructions||"")+
   (kind==="reading_bingo"?'<div class="bb-form-grid">'+'<p class="bb-tag">Individual activity · All Besties</p>'+sel("Board size","size",[["3","3 × 3"],["4","4 × 4"],["5","5 × 5"]],String(cfg.board_size||5))+'</div>'+formArea("Square prompts in board order (one per line, including FREE SPACE)","prompts",(cfg.prompts||[]).join("\n"),true)+'<label><input type="checkbox" name="collect" '+(cfg.collect_books?"checked":"")+'> Record book title and author per square</label><small>To include a free square, enter FREE SPACE in its intended position.</small>':kind==="side_quest"?'<p class="bb-tag">Individual activity · All Besties</p>'+'<div id="quest-editor-list" class="bb-quest-studio-list">'+(cfg.missions||[]).map(missionFields).join("")+'</div>'+btn("Add a quest","add-quest","bb-btn light"):"<p>Alphabet Rush rolls through a maximum of three rounds, only after every reserved book is marked completed.</p>")+
   '<label><input type="checkbox" name="schedule" '+(["published","scheduled"].includes(activity?.status)||!activity?"checked":"")+'> Schedule at the beginning of this month (uncheck for draft)</label><button class="bb-btn" type="submit">Save activity</button><p id="studio-message" role="status"></p></form>';
  const form=q(ed,"studio-form"),list=q(ed,"quest-editor-list");
  function bindRows(){list?.querySelectorAll("[data-remove]").forEach(b=>b.onclick=()=>{b.closest("[data-mission]").remove()})}
  bindRows();const add=q(ed,"add-quest");if(add)add.onclick=()=>{list.insertAdjacentHTML("beforeend",missionFields({id:crypto.randomUUID(),title:"",desc:"",mission_type:"checkoff"},list.children.length));bindRows()};
  form.onsubmit=async ev=>{ev.preventDefault();const f=new FormData(form),status=q(ed,"studio-message"),b=form.querySelector('button[type="submit"]');b.disabled=true;
   try{
    const next={...cfg,instructions:String(f.get("instructions")||"").trim()};
    if(kind==="reading_bingo"){next.board_size=Number(f.get("size"));next.mode="personal";next.prompts=String(f.get("prompts")).split(/\r?\n/).map(x=>x.trim());if(next.prompts.length!==next.board_size**2||next.prompts.some(x=>!x))throw Error("Enter exactly "+next.board_size**2+" nonempty square prompts.");next.collect_books=f.has("collect");next.free_index=next.prompts.findIndex(x=>x.toUpperCase()==="FREE SPACE")}
    if(kind==="side_quest"){next.participation_mode="individual";next.missions=readMissions();if(!next.missions.length)throw Error("Add at least one quest.");for(const m of next.missions){if(!m.title||!m.desc)throw Error("Every quest needs a title and task.");if(m.mission_type==="quiz"&&(!m.questions.length||m.questions.some(q=>!q.question||q.options.length!==3||q.options.some(x=>!x))||m.results.length!==3))throw Error("Each quiz needs A/B/C choices and three result descriptions.");if(m.mission_type==="puzzle"&&(!m.riddles.length||m.riddles.some(r=>!r.question||!r.answer)))throw Error("Every riddle needs a question and answer.");if(m.labels&&!m.labels.length)throw Error("Add the response field labels.")}}
    const id=get(await client.rpc("society_save_month_activity",{p_month:month+"-01",p_kind:kind,p_title:f.get("title"),p_description:f.get("description"),p_config:next,p_schedule:f.has("schedule")}));
    activity={id,status:f.has("schedule")?"scheduled":"draft"};configuration={title:f.get("title"),description:f.get("description"),config:next};show(status,"Activity saved. "+(f.has("schedule")?"Ready for the monthly opening.":"Draft saved."));status.insertAdjacentHTML("beforeend"," "+c.link(kinds[kind][2]+"?id="+id,"Preview activity","bb-btn light"));
   }catch(err){show(status,err.message,true)}finally{b.disabled=false}
  }
 }
 q(root,"studio-month").onchange=ev=>{if(ev.target.value){month=ev.target.value;load()}};
 root.querySelectorAll("[data-kind]").forEach(b=>b.onclick=()=>{kind=b.dataset.kind;root.querySelectorAll("[data-kind]").forEach(x=>x.setAttribute("aria-selected",String(x===b)));load()});
 await load();
}
window.BB_SOCIETY_ACTIVITIES={play,studio};
})();
