/* Private reading goals and reusable tags. No data is stored in browser-only storage. */
(() => {
  "use strict";
  const el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n};
  const ownYear=()=>Math.max(2027,+new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",year:"numeric"}).format(new Date()));
  const fmt=n=>Number(n||0).toLocaleString();
  const fail=r=>{if(r.error)throw Error(r.error.message);return r.data||[]};
  const field=(label,input)=>{const n=el("label",undefined,"field");n.append(el("span",label),input);return n};
  const button=(label,cls="bb-btn light")=>{const n=el("button",label,cls);n.type="button";return n};
  async function allRows(client,table,columns,userId){
    const out=[];
    for(let start=0;;start+=500){const data=fail(await client.from(table).select(columns).eq("user_id",userId).order("id").range(start,start+499));out.push(...data);if(data.length<500)return out;}
  }
  function progress(rows,year){
    const done=rows.filter(r=>r.shelf_status==="completed"&&String(r.completed_on||"").slice(0,4)===String(year));
    return {books:done.length,pages:done.reduce((sum,r)=>sum+Math.max(0,Number(r.pages_read)||0),0)};
  }
  function progressUpdate(mode,value,total,existingPages=0){
    if(value===null||value===undefined||String(value).trim()==="")throw Error("Enter reading progress.");
    const n=Number(value),t=Number(total),known=Number.isInteger(t)&&t>0;
    if(!Number.isFinite(n)||n<0)throw Error("Enter a valid reading progress value.");
    if(mode==="percent"){
      if(n>100||Math.abs(n*100-Math.round(n*100))>1e-8)throw Error("Enter a percentage from 0 to 100, with up to two decimals.");
      return {pages_read:known?Math.round(t*n/100):Math.max(0,Number(existingPages)||0),reading_progress_pct:n};
    }
    if(!Number.isSafeInteger(n)||n>100000||(known&&n>t))throw Error("Enter a whole page count no greater than the book total.");
    return {pages_read:n,reading_progress_pct:known?Math.round(n/t*10000)/100:null};
  }
  function progressDisplay(row,total){
    return row.reading_progress_pct!=null?Number(row.reading_progress_pct):Number(total)>0?Math.min(100,Math.round((Number(row.pages_read)||0)/Number(total)*10000)/100):null;
  }
  function oneEmoji(v){
    if(!v||v.length>32)return false;
    const segments=typeof Intl.Segmenter==="function"?[...new Intl.Segmenter(undefined,{granularity:"grapheme"}).segment(v)].length:[...v].length;
    return segments===1&&(/\p{Extended_Pictographic}|\p{Regional_Indicator}|[#*0-9]\uFE0F?\u20E3/u.test(v));
  }
  function mountGoals(root,client,userId,initialRows){
    if(!root)return null;
    root.classList.add("reading-goals");
    const header=el("div",undefined,"bb-section-head");header.append(el("h2","✦ My Annual Reading Goals"));
    const year=el("input");year.type="number";year.min="2000";year.max="2100";year.step="1";year.value=String(ownYear());year.required=true;year.setAttribute("aria-label","Goal year");
    const form=el("form",undefined,"reading-goal-form"),books=el("input"),pages=el("input");
    for(const [input,max] of [[books,10000],[pages,10000000]]){input.type="number";input.min="1";input.max=String(max);input.step="1";input.placeholder="No goal set"}
    const fields=el("div",undefined,"form-grid");fields.append(field("Year",year),field("Books to finish (optional)",books),field("Pages to read (optional)",pages));
    const save=el("button","Save my goals","bb-btn");save.type="submit";
    const note=el("p","Choose either goal, both, or leave them blank. Progress counts books marked Spellbound with a finish date in the selected year and their logged pages.","reading-goal-note");
    const status=el("p","","status");status.setAttribute("role","status");const meters=el("div",undefined,"reading-goal-meters");
    form.append(fields,save,status);root.replaceChildren(header,note,form,meters);
    let data=initialRows||[],goal=null,loadedYear=null,seq=0,rowsLoaded=Array.isArray(initialRows);
    function draw(){
      meters.replaceChildren();
      if(!rowsLoaded){meters.append(el("p","Reading progress is unavailable."));return}
      if(loadedYear!==Number(year.value))return;
      const p=progress(data,loadedYear);
      for(const [label,current,target] of [["Books finished",p.books,goal?.book_goal],["Pages logged",p.pages,goal?.page_goal]]){
        const card=el("article",undefined,"reading-goal-meter");card.append(el("strong",label),el("p",fmt(current)+(target?" / "+fmt(target):" · no goal set")));
        if(target){const bar=el("progress");bar.max=target;bar.value=Math.min(target,current);bar.setAttribute("aria-label",label+" progress");card.append(bar,el("small",Math.floor(current*100/target)+"% "+(current>=target?"— goal reached!":"complete")))}
        meters.append(card);
      }
    }
    async function load(){
      const y=Number(year.value);const n=++seq;save.disabled=true;books.disabled=true;pages.disabled=true;loadedYear=null;meters.replaceChildren();
      if(!Number.isInteger(y)||y<2000||y>2100){status.textContent="Choose a year between 2000 and 2100.";return}
      status.textContent="Loading your goals…";
      try{const r=await client.from("society_reading_goals").select("book_goal,page_goal").eq("user_id",userId).eq("goal_year",y).maybeSingle();if(n!==seq)return;if(r.error)throw Error(r.error.message);goal=r.data;loadedYear=y;books.value=goal?.book_goal??"";pages.value=goal?.page_goal??"";books.disabled=false;pages.disabled=false;save.disabled=false;status.textContent="";draw()}
      catch(e){if(n===seq)status.textContent="Unable to load goals. Install the reading collection update or refresh. "+e.message}
    }
    year.addEventListener("change",load);
    form.addEventListener("submit",async e=>{
      e.preventDefault();const y=Number(year.value);if(loadedYear!==y)return;
      const payload={user_id:userId,goal_year:y,book_goal:books.value?Number(books.value):null,page_goal:pages.value?Number(pages.value):null,updated_at:new Date().toISOString()};
      save.disabled=true;year.disabled=true;books.disabled=true;pages.disabled=true;status.textContent="Saving…";
      try{const r=await client.from("society_reading_goals").upsert(payload,{onConflict:"user_id,goal_year"});if(r.error)throw Error(r.error.message);goal=payload;status.textContent="♡ Your goals are saved.";draw()}
      catch(e){status.textContent="Unable to save: "+e.message}
      finally{save.disabled=false;year.disabled=false;books.disabled=false;pages.disabled=false}
    });
    load();
    if(!rowsLoaded)Promise.all([allRows(client,"library_shelves","shelf_status,pages_read,completed_on",userId),allRows(client,"society_personal_books","shelf_status,pages_read,completed_on",userId)]).then(r=>{data=r.flat();rowsLoaded=true;draw()}).catch(()=>{rowsLoaded=false;draw()});
    return {updateRows(rows){data=rows;rowsLoaded=true;draw()}};
  }
  function makeTags({client,userId,manager,filter,onChange}){
    let tags=[],links=[],ready=false;
    const color=(v)=>/^#[0-9a-f]{6}$/i.test(v||"")?v:"#DEB5CD";
    const tagLabel=t=>(t.emoji?t.emoji+" ":"")+t.label;
    const chip=t=>{const n=el("span",tagLabel(t),"reading-tag-chip");n.style.setProperty("--tag-color",color(t.color));return n};
    function attached(row){return tags.filter(t=>links.some(l=>l.tag_id===t.id&&(row.personal?l.personal_id===row.id:l.shelf_id===row.id)))}
    function renderManager(){
      manager.replaceChildren();const summary=el("summary","✦ Manage my reading tags");manager.append(summary);
      const body=el("div",undefined,"reading-tags-manager");manager.append(body);
      if(!ready){body.append(el("p","Tags are unavailable until the reading collection update is installed."));return}
      const description=el("p","Create reusable tags with your own names, colors and one emoji. Assign them from any book card.");
      const form=el("form",undefined,"reading-tag-form");const name=el("input"),emoji=el("input"),shade=el("input");
      name.required=true;name.maxLength=40;name.placeholder="e.g. Favorite romance";emoji.required=true;emoji.maxLength=32;emoji.value="✨";emoji.placeholder="One emoji";shade.type="color";shade.value="#DEB5CD";
      const editor=el("div",undefined,"reading-tag-fields");editor.append(field("Tag name",name),field("One emoji",emoji),field("Color",shade));
      const save=el("button","Create tag","bb-btn");save.type="submit";const cancel=button("Cancel edit");cancel.hidden=true;
      const status=el("p","","status");status.setAttribute("role","status");
      form.append(editor,save,cancel,status);body.append(description,form);
      const list=el("div",undefined,"reading-tag-list");body.append(list);
      let editing=null;
      function reset(){editing=null;form.reset();emoji.value="✨";shade.value="#DEB5CD";save.textContent="Create tag";cancel.hidden=true;status.textContent=""}
      cancel.onclick=reset;
      for(const t of tags){const row=el("div",undefined,"reading-tag-registry");row.append(chip(t));const edit=button("Edit"),remove=button("Delete");
        edit.onclick=()=>{editing=t.id;name.value=t.label;emoji.value=t.emoji||"✨";shade.value=color(t.color);save.textContent="Save tag";cancel.hidden=false;name.focus()};
        remove.onclick=async()=>{if(!confirm("Delete this tag from all your books? No books will be removed."))return;remove.disabled=true;try{fail(await client.from("society_reading_tags").delete().eq("id",t.id).eq("user_id",userId));await refresh()}catch(e){status.textContent=e.message;remove.disabled=false}};
        row.append(edit,remove);list.append(row);
      }
      if(!tags.length)list.append(el("p","No personal tags yet."));
      form.onsubmit=async e=>{e.preventDefault();const label=name.value.trim(),symbol=emoji.value.trim();if(!label||!oneEmoji(symbol)){status.textContent="Enter a tag name and exactly one emoji.";return}save.disabled=true;try{const payload={user_id:userId,label,emoji:symbol,color:shade.value};const r=editing?await client.from("society_reading_tags").update(payload).eq("id",editing).eq("user_id",userId):await client.from("society_reading_tags").insert(payload);fail(r);await refresh()}catch(e){status.textContent=e.message;save.disabled=false}};
    }
    async function refresh(){
      try{[tags,links]=await Promise.all([allRows(client,"society_reading_tags","id,label,emoji,color",userId),allRows(client,"society_reading_tag_links","tag_id,shelf_id,personal_id",userId)]);tags.sort((a,b)=>a.label.localeCompare(b.label));ready=true}
      catch{ready=false;tags=[];links=[]}
      const old=filter.value;filter.replaceChildren(new Option("All tags",""),...tags.map(t=>new Option(tagLabel(t),t.id)));filter.value=tags.some(t=>t.id===old)?old:"";filter.disabled=!ready;
      renderManager();onChange();
    }
    function assignUI(row){
      const root=el("div",undefined,"reading-book-tags");const chips=el("div",undefined,"reading-tag-chips");for(const t of attached(row))chips.append(chip(t));
      const btn=button("＋ Tags");btn.disabled=!ready;btn.setAttribute("aria-label","Manage tags for "+(row.library_books?.title||"book"));root.append(chips,btn);
      btn.onclick=()=>{const dialog=el("dialog",undefined,"bb-dialog reading-tag-dialog");dialog.append(el("h2","Tags · "+(row.library_books?.title||"Book")));const list=el("div",undefined,"reading-tag-options"),selected=new Set(attached(row).map(t=>t.id));
        for(const t of tags){const wrap=el("label",undefined,"reading-tag-option"),check=el("input");check.type="checkbox";check.value=t.id;check.checked=selected.has(t.id);wrap.append(check,chip(t));list.append(wrap)}
        if(!tags.length)list.append(el("p","Make a tag in Manage my reading tags first."));
        const controls=el("div",undefined,"links"),save=button("Save tags","bb-btn"),cancel=button("Cancel"),status=el("p","","status");status.setAttribute("role","status");save.disabled=!tags.length;controls.append(save,cancel);dialog.append(list,controls,status);document.body.append(dialog);dialog.addEventListener("close",()=>dialog.remove(),{once:true});cancel.onclick=()=>dialog.close();dialog.showModal();
        save.onclick=async()=>{save.disabled=true;try{fail(await client.rpc("society_set_reading_tags",{p_shelf:row.personal?null:row.id,p_personal:row.personal?row.id:null,p_tags:[...list.querySelectorAll("input:checked")].map(n=>n.value)}));dialog.close();await refresh()}catch(e){status.textContent=e.message;save.disabled=false}};
      };
      return root;
    }
    return {refresh,attached,assignUI,tagLabel};
  }
  if(typeof window!=="undefined")window.BB_READING={allRows,progress,oneEmoji,mountGoals,makeTags,progressUpdate,progressDisplay};
  if(typeof module!=="undefined")module.exports={progress,oneEmoji,progressUpdate,progressDisplay};
})();
