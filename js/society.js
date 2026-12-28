/* Books & Besties: shared Society shell and new pages.
   All members continue using the existing Supabase project and auth user IDs. */
(() => {
  "use strict";
  const root = new URL("../", document.currentScript.src);
  const to = path => new URL(path, root).href;
  const route = location.pathname.split("/").pop() || "index.html";
  const page = document.body.dataset.societyPage || "legacy";
  const main = document.getElementById("society-main");
  const $ = id => document.getElementById(id);
  const clean = value => String(value ?? "").replace(/Â·/g,"·").replace(/â€“/g,"–").replace(/â€™/g,"’");
  const esc = value => clean(value).replace(/[&<>"']/g, m => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[m]));
  const safeURL = value => { try {const u = new URL(value);return ["https:","http:"].includes(u.protocol)?u.href:"";} catch {return "";} };
  const number = n => Number(n ?? 0).toLocaleString();
  const link = (path,label,css="bb-btn") => '<a class="'+css+'" href="'+esc(to(path))+'">'+esc(label)+'</a>';
  const external = (url,label,css="bb-btn") => '<a class="'+css+'" href="'+esc(safeURL(url)||"https://fable.co/")+'" target="_blank" rel="noopener noreferrer">'+esc(label)+'</a>';
  const config = window.BB_CONFIG || {};
  let client = null, user = null, profile = null, staff = null, authChecked = false, avatarURL = "";
  const months = ["January","February","March","April","May","June","July","August","September","October","November","December"];
  const themes = ["Legendborn","The Love Hypothesis","Bridgerton","Disney","The Great Gatsby","Dreamland Billionaires","A Good Girl’s Guide to Murder","The Empyrean Series","Harry Potter","Twilight","I, Medusa","The Plight Before Christmas"];
  const vibes = ["Secret societies · magic · legacy","Pink academia · STEM · romance","Regency romance · spring","Fairytales · wonder · happily ever after","Roaring twenties · glamour","Dreamland · romance","Mystery · investigation","Dragon riders · adventure","Enchanted academia","Moody Pacific Northwest","Mythology · power","Cozy holiday magic"];
  const chicago = () => {const parts=new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",year:"numeric",month:"2-digit",day:"2-digit"}).formatToParts(new Date());return ["year","month","day"].map(t=>parts.find(p=>p.type===t).value).join("-");};
  const currentEdition = () => {
    const parts = new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",year:"numeric",month:"numeric"}).formatToParts(new Date());
    let year=+parts.find(x=>x.type==="year").value,month=+parts.find(x=>x.type==="month").value;
    if(year<2027){year=2027;month=1;}
    const start=year+"-"+String(month).padStart(2,"0")+"-01";
    const end=year+"-"+String(month).padStart(2,"0")+"-"+new Date(year,month,0).getDate();
    return {year,month,start,end,label:months[month-1],theme:themes[month-1],vibe:vibes[month-1]};
  };
  // The existing app uses the same origin and Auth account; no separate registration.
  let installPrompt=null,installedThisVisit=false;
  const standalone=()=>installedThisVisit||navigator.standalone===true||matchMedia("(display-mode: standalone)").matches;
  const embedded=window.parent!==window;
  const mobile=matchMedia("(max-width:850px)");
  const updatePocket=()=>{
    document.querySelectorAll("[data-pocket-label]").forEach(e=>e.textContent=standalone()?"Books & Besties":"Install Books & Besties");
    document.querySelectorAll("[data-pocket-status]").forEach(e=>e.textContent=standalone()?"You’re in the app!":installPrompt?"Ready to install":"Open the install guide");
  };
  if(!embedded){
    window.addEventListener("beforeinstallprompt",event=>{event.preventDefault();installPrompt=event;updatePocket()});
    window.addEventListener("appinstalled",()=>{installedThisVisit=true;installPrompt=null;updatePocket()});
    window.addEventListener("pageshow",updatePocket);
    matchMedia("(display-mode: standalone)").addEventListener?.("change",updatePocket);
    const viewport=document.querySelector('meta[name="viewport"]');
    if(viewport&&!viewport.content.includes("viewport-fit"))viewport.content+=",viewport-fit=cover";
    let appleTitle=document.querySelector('meta[name="apple-mobile-web-app-title"]');if(!appleTitle){appleTitle=document.createElement("meta");appleTitle.name="apple-mobile-web-app-title";document.head.append(appleTitle)}appleTitle.content="Books & Besties";
  }
  async function openPocket(){
    if(installPrompt&&!standalone()){
      const prompt=installPrompt;installPrompt=null;
      try{const outcome=await prompt.prompt();if(outcome?.outcome==="accepted"){updatePocket();return}}catch{}
      updatePocket();
    }
    if($("bbs-pocket-dialog"))return;
    const d=document.createElement("dialog");d.id="bbs-pocket-dialog";d.className="bb-dialog bb-pocket-dialog";
    d.setAttribute("aria-labelledby","bbs-pocket-title");
    d.innerHTML='<div class="bb-pocket-heading"><img src="'+to("assets/society-icon-192.png")+'" alt=""><div><h2 id="bbs-pocket-title">Books &amp; Besties</h2><p>Install the app</p></div><button class="bb-btn light" type="button" data-pocket-close aria-label="Close install guide">×</button></div>'+
      (standalone()?'<p class="bb-pocket-installed">✦ You’re already using the Books &amp; Besties app.</p>':'<p>Keep your Society close. Install the app directly from your browser — no new account or app store required.</p>'+
      '<div class="bb-pocket-steps"><details open><summary>iPhone &amp; iPad</summary><p>Open this website in Safari. Tap Share, choose Add to Home Screen, and tap Add. If offered, keep Open as Web App enabled.</p></details><details><summary>Android</summary><p>Open the website in Chrome, tap the ⋮ menu, then Install app or Add to Home screen. Confirm the installation.</p></details><details><summary>Desktop</summary><p>In Chrome or Edge, look for the install icon or app installation option in the browser menu. On supported Macs, Safari offers Add to Dock.</p></details></div>'+
      (!window.isSecureContext?'<p class="bb-pocket-warning">Installation requires the published HTTPS website or a trusted localhost preview.</p>':""))+
      '<div class="bb-pocket-note"><strong>Society Notices</strong><p>Your bell updates while you use the Society. Phone lock-screen alerts are not enabled yet.</p><strong>Your account stays yours.</strong><p>Use the same approved sign-in. An internet connection is required for member features, scores and purchases.</p></div>';
    document.body.append(d);d.querySelector("[data-pocket-close]").onclick=()=>d.close();d.addEventListener("close",()=>d.remove(),{once:true});d.showModal();
  }
  function closeMobileMenu(){
    document.body.classList.remove("society-mobile-open");
    $("bbs-menu")?.setAttribute("aria-expanded",String(!mobile.matches&&!document.body.classList.contains("society-collapsed")));
  }
  function renderPocketNav(){
    if(embedded||!$("bbs-sidebar"))return;
    document.body.classList.toggle("society-member-pocket",approved());
    document.body.classList.toggle("society-standalone",standalone());
    $("bbs-pocket-nav")?.remove();
    $("bbs-pocket-tools")?.remove();
    const tools=document.createElement("div");tools.id="bbs-pocket-tools";
    tools.innerHTML='<button class="bbs-link bbs-small bbs-pocket-install" type="button" title="Books &amp; Besties"><span class="bbs-symbol" aria-hidden="true">✧</span><span class="bbs-link-label" data-pocket-label>Install Books & Besties</span></button>'+
      (approved()?'<button class="bbs-link bbs-small bbs-mobile-only" type="button" data-pocket-help><span class="bbs-symbol" aria-hidden="true">?</span><span class="bbs-link-label">Society Guide</span></button><button class="bbs-link bbs-small bbs-mobile-only" type="button" data-pocket-out><span class="bbs-symbol" aria-hidden="true">↪</span><span class="bbs-link-label">Sign out</span></button>':"");
    $("bbs-sidebar").querySelector(".bbs-external").before(tools);
    tools.querySelector(".bbs-pocket-install").onclick=()=>{closeMobileMenu();openPocket()};
    tools.querySelector("[data-pocket-help]")?.addEventListener("click",()=>{closeMobileMenu();guide()});
    tools.querySelector("[data-pocket-out]")?.addEventListener("click",()=>{closeMobileMenu();$("bbs-log-out")?.click()});
    if(approved()){
      const bar=document.createElement("nav");bar.id="bbs-pocket-nav";bar.setAttribute("aria-label","Books & Besties quick navigation");
      const shortNames=["Hall","Quarters","Crown","Bookshelf","Dossier"];
      bar.innerHTML=[nav[0],nav[2],nav[3],nav[5],nav[1]].map(([symbol,label,path,routes],i)=>'<a href="'+to(path)+'" aria-label="'+esc(label)+'" '+((routes.includes(route)||(path==="monthly-crown.html"&&route==="team-chambers.html"))?'class="active" aria-current="page"':"")+'><span aria-hidden="true">'+symbol+'</span><small>'+shortNames[i]+'</small></a>').join("");
      document.body.append(bar);
    }
    updatePocket();
  }
  function pocketCard(){
    if(embedded||!main||$("bbs-pocket-card"))return;
    const card=document.createElement("section");card.id="bbs-pocket-card";card.className="bb-card bb-pocket-card bb-section";
    card.innerHTML='<img src="'+to("assets/society-icon-192.png")+'" alt=""><div><h2>Books &amp; Besties</h2><p>The Society, right on your home screen.</p><small data-pocket-status></small></div><button class="bb-btn" type="button" data-pocket-label>Install Books & Besties</button>';
    main.querySelector(".bb-footer").before(card);card.querySelector("button").onclick=openPocket;updatePocket();
  }
  const edition=currentEdition();
  window.BB_SOCIETY_EDITION=edition;
  const nav = [
    ["⌂","The Society Hall","index.html",["index.html","locker.html"]],
    ["♡","Society Dossier","society-dossier.html",["society-dossier.html","profile.html","library-card.html"]],
    ["✦","Enchanted Quarters","activities.html",["activities.html","activity-alphabet.html","activity-bingo.html","activity-side-quest.html","activity-social.html","alphabet-rush.html","bingo.html","side-quest.html"]],
    ["♛","Monthly Crown","monthly-crown.html",["monthly-crown.html","housing.html","dorm.html","lounge.html","bulletin.html","crown-review.html"]],
    ["✧","Crown Society Rules","crown-society.html",["crown-society.html"]],
    ["▤","My Bookshelf","society-bookshelf.html",["society-bookshelf.html","shelves.html","library.html","journal.html"]],
    ["♙","The Bestie Registry","bestie-registry.html",["bestie-registry.html"]],
    ["✧","The Hall of Distinction","hall-of-distinction.html",["hall-of-distinction.html","honors.html"]],
    ["◇","The Gilded Vault","gilded-vault.html",["gilded-vault.html"]],
    ["⚙","The High Council","high-council.html",["high-council.html","campus-hq.html","library-review.html"],true]
  ];
  const approved=()=>profile?.membership_status==="approved";
  let membershipMode=null;
  const restricted=()=>["paused","suspended","revoked"].includes(membershipMode);
  const limitedLibrary=()=>membershipMode==="paused";
  const libraryRoutes=["society-bookshelf.html","shelves.html","library.html"];
  function membershipNotice(){
    const paused=limitedLibrary(),heading=paused?"Your membership is paused":membershipMode==="revoked"?"Your membership is no longer active":"Your membership is suspended";
    if(main)main.innerHTML=intro(heading,paused?"Your reading collection and the Grand Library remain available.":"Please contact the High Council regarding your membership.")+'<section class="bb-card"><p>Your account history has not been deleted.</p>'+ (paused?link("society-bookshelf.html","Open My Bookshelf"):"")+'</section>'+footer();
  }
  const isStaff=()=>approved()&&["admin","moderator"].includes(staff?.role);
  const memberLink=(path,label,css="bb-btn")=>link(approved()?path:"login.html",label,css);
  const title=nav.find(n=>n[3].includes(route))?.[1]||({"team-chambers.html":"Team Chambers","login.html":"Enter the Society","register.html":"Society Induction","forgot-password.html":"Recover your account","reset-password.html":"Reset your password"}[route]||"The Bestie Society");
  function initial(name){return String(name||"B").trim().slice(0,1).toUpperCase()||"B";}
  function emblem(i,cls=""){return '<span class="bb-emblem '+cls+'" aria-hidden="true" style="--ex:'+((i%4)*100/3)+'%;--ey:'+(Math.floor(i/4)*100/3)+'%"></span>';}
  function useAvatar(){
    if(!avatarURL)return;
    for(const el of document.querySelectorAll("#bbs-topbar .bbs-avatar, #society-main .bb-dossier-avatar")){
      const img=document.createElement("img");img.alt="";img.src=avatarURL;img.addEventListener("load",()=>el.replaceChildren(img),{once:true});
    }
  }
  function guide(){
    const entries=[["The Society Hall","Your monthly edition, Society Selection, activities, reading record and announcements."],["Society Dossier","Edit your profile and Bestie Keepsake."],["Enchanted Quarters","Play monthly Bingo, Alphabet Rush and Side Quests."],["Monthly Crown","Join your competition team, log completed books and see scheduled score reveals."],["My Bookshelf","Manage your personal collection, discover the Grand Library and keep a reading journal."],["Bestie Registry","Find fellow Besties by their reader interests."],["Hall of Distinction","Celebrate genuine community achievements and earned Crests."],["Gilded Vault","Learn about Everglows, redeem rewards and manage your treasures."]];
    if(isStaff())entries.push(["The High Council","Manage Society tools according to your HQ permissions."]);
    const d=document.createElement("dialog");d.className="bb-dialog bb-guide";d.innerHTML='<div class="bb-section-head"><h2>Your Society Guide</h2><button class="bb-btn light" aria-label="Close guide">×</button></div><div class="bb-guide-list">'+entries.map(([a,b])=>'<article><strong>'+esc(a)+'</strong><p>'+esc(b)+'</p></article>').join("")+'</div>';document.body.append(d);d.querySelector("button").onclick=()=>d.close();d.addEventListener("close",()=>d.remove(),{once:true});d.showModal();
  }
  function initShell(){
    document.body.classList.add("society-shell-page");
    document.body.dataset.societyRoute=route;
    if(window.parent!==window&&["campus-hq.html","library-review.html"].includes(route)&&new URLSearchParams(location.search).get("society_workspace")==="1")document.body.classList.add("society-workspace-embed");
    try{if(localStorage.getItem("bb-society-sidebar")==="collapsed")document.body.classList.add("society-collapsed");}catch{}
    document.body.insertAdjacentHTML("afterbegin", '<div id="bbs-mobile-overlay" aria-hidden="true"></div><aside id="bbs-sidebar" aria-label="Society navigation"><a class="bbs-brand" href="'+to("index.html")+'"><img class="bbs-crest" src="'+to("assets/society-crest.webp")+'" alt="Books and Besties"><span class="bbs-brand-title">The Bestie Society</span><p class="bbs-motto">Twelve literary worlds</p></a><nav class="bbs-nav" id="bbs-nav" class="bbs-nav"></nav><div class="bbs-external"><p>Find us elsewhere</p><a class="bbs-link bbs-small" href="'+esc(safeURL(config.FACEBOOK_URL)||"https://www.facebook.com/share/g/1DQiL7jpnA/")+'" target="_blank" rel="noopener noreferrer"><span class="bbs-symbol">f</span><span class="bbs-link-label">Facebook Group ↗</span></a><a class="bbs-link bbs-small" href="'+esc(safeURL(config.FABLE_URL)||"https://fable.co/club/books-and-besties-with-christina-cooper-465217461103")+'" target="_blank" rel="noopener noreferrer"><span class="bbs-symbol">▣</span><span class="bbs-link-label">Fable ↗</span></a></div></aside><header id="bbs-topbar"><button type="button" class="bbs-menu" id="bbs-menu" aria-label="Toggle Society navigation" aria-expanded="true">☰</button><p class="bbs-page-title">'+esc(title)+'</p><span class="bbs-spacer"></span><div id="bbs-actions" style="display:flex;align-items:center;gap:7px"></div></header><section id="bbs-notice-panel" role="dialog" aria-label="Society Notices" hidden></section>');
    $("bbs-menu").setAttribute("aria-controls","bbs-sidebar");
    closeMobileMenu();mobile.addEventListener?.("change",closeMobileMenu);
    $("bbs-sidebar").addEventListener("click",event=>{if(event.target.closest("a")&&mobile.matches)closeMobileMenu()});
    $("bbs-menu").addEventListener("click",()=>{
      if(mobile.matches){const open=document.body.classList.toggle("society-mobile-open");$("bbs-menu").setAttribute("aria-expanded",String(open));}
      else{const closed=document.body.classList.toggle("society-collapsed");$("bbs-menu").setAttribute("aria-expanded",String(!closed));try{localStorage.setItem("bb-society-sidebar",closed?"collapsed":"expanded");}catch{}}
    });
    $("bbs-mobile-overlay").addEventListener("click",closeMobileMenu);
    document.addEventListener("keydown",event=>{if(event.key==="Escape"){$("bbs-notice-panel").hidden=true;$("bbs-bell")?.setAttribute("aria-expanded","false");closeMobileMenu();}});
    renderNavigation();
    let group=route==="shelves.html"||route==="library.html"||route==="journal.html"?[["society-bookshelf.html","My Bookshelf"],["shelves.html","Literary Vault"],["library.html","Grand Library"],["journal.html","My Literary Grimoire"]]:route==="profile.html"||route==="library-card.html"?[["society-dossier.html","Society Dossier"],["profile.html","Edit my Dossier"],["library-card.html","Bestie Keepsake"]]:["monthly-crown.html","crown-society.html","team-chambers.html","housing.html","dorm.html","lounge.html","bulletin.html"].includes(route)?[["monthly-crown.html","Monthly Crown"],["crown-society.html","The Crown Society"],["team-chambers.html","Team Chambers"]]:null;
    if(group){const bar=document.createElement("nav");bar.id="bbs-subnav";bar.setAttribute("aria-label",title+" sections");bar.innerHTML=group.map(([p,l])=>'<a class="'+(route===p?"active":"")+'" href="'+to(p)+'">'+esc(l)+'</a>').join("");$("bbs-topbar").after(bar);}
  }
  function renderNavigation(){
    if(restricted()){
      $("bbs-nav").innerHTML=limitedLibrary()?'<a class="bbs-link" href="'+to("society-bookshelf.html")+'"><span class="bbs-symbol">▤</span><span class="bbs-link-label">My Bookshelf</span></a><a class="bbs-link" href="'+to("library.html")+'"><span class="bbs-symbol">✦</span><span class="bbs-link-label">Grand Library</span></a>':"";
      $("bbs-actions").innerHTML='<span class="bbs-top-action">'+esc(membershipMode==="paused"?"Paused membership":"Membership restricted")+'</span><button id="bbs-log-out" type="button">Sign out</button>';
      $("bbs-log-out").onclick=async()=>{await client.auth.signOut();location.replace(to("login.html"))};
      document.body.classList.add("society-restricted");return;
    }
    const available=nav.filter(n=>!n[4]||isStaff());
    function navLink([symbol,label,path,routes],i){
      const permitted=i===0||approved(),active=routes.includes(route)||(path==="monthly-crown.html"&&["team-chambers.html","crown-society.html"].includes(route));
      return '<a title="'+esc(label)+'" class="bbs-link '+(path==="crown-society.html"?"bbs-crown-rules ":"")+(active?"active":"")+'" href="'+to(permitted?path:"login.html")+'" '+(routes.includes(route)?'aria-current="page"':'')+'><span class="bbs-symbol" aria-hidden="true">'+symbol+'</span><span class="bbs-link-label">'+esc(label)+'</span></a>';
    }
    const rules=available.find(n=>n[2]==="crown-society.html"),crownRoute=["monthly-crown.html","crown-society.html","team-chambers.html","housing.html","dorm.html","lounge.html","bulletin.html","crown-review.html"].includes(route);
    let crownOpen=crownRoute;try{const saved=localStorage.getItem("bb-crown-submenu");if(saved!==null)crownOpen=saved==="open"}catch{}
    $("bbs-nav").innerHTML=available.map((n,i)=>{
      if(n[2]==="crown-society.html")return "";
      const a=navLink(n,i);
      return n[2]==="monthly-crown.html"?'<div class="bbs-crown-group"><div class="bbs-crown-heading">'+a+'<button type="button" class="bbs-crown-toggle" aria-label="Toggle Monthly Crown submenus" aria-controls="bbs-crown-submenu" aria-expanded="'+crownOpen+'"><span aria-hidden="true">⌄</span></button></div><div class="bbs-crown-submenu" id="bbs-crown-submenu" '+(crownOpen?"":"hidden")+'>'+navLink(rules,1)+'</div></div>':a;
    }).join("");
    const crownToggle=$("bbs-nav").querySelector(".bbs-crown-toggle"),crownSubmenu=$("bbs-crown-submenu");
    crownToggle?.addEventListener("click",()=>{const open=crownSubmenu.hidden;crownSubmenu.hidden=!open;crownToggle.setAttribute("aria-expanded",String(open));try{localStorage.setItem("bb-crown-submenu",open?"open":"closed")}catch{}});
    renderPocketNav();
    if(!authChecked){$("bbs-actions").innerHTML='<a class="bbs-top-action" href="'+to("login.html")+'">Enter the Society</a>';return}
    if(approved()){
      $("bbs-actions").innerHTML='<a class="bbs-top-action bbs-wallet" id="bbs-wallet" href="'+to("gilded-vault.html")+'" aria-label="Everglows wallet">◇ <span id="bbs-balance">Everglows</span></a><button class="bbs-bell" id="bbs-bell" type="button" aria-label="Society Notices" aria-expanded="false">🔔<span id="bbs-unread" class="bbs-dot" hidden></span></button><a class="bbs-top-action" href="'+to("society-dossier.html")+'"><span class="bbs-avatar">'+esc(initial(profile.display_name))+'</span><span class="bbs-profile-name">'+esc(profile.display_name||"Bestie")+(staff?.role_label?'<small class="bbs-role-label">'+esc(staff.role_label)+'</small>':"")+'</span></a><button id="bbs-log-out" type="button" aria-label="Sign out" title="Sign out">Out</button>';
      $("bbs-bell").addEventListener("click",()=>{const p=$("bbs-notice-panel");p.hidden=!p.hidden;$("bbs-bell").setAttribute("aria-expanded",String(!p.hidden));if(!p.hidden)loadNotices(true)});
      $("bbs-log-out").addEventListener("click",async()=>{const b=$("bbs-log-out");b.disabled=true;try{const r=await client.auth.signOut();if(r.error)throw r.error;location.replace(to("index.html"));}catch{b.disabled=false;b.textContent="Retry";}});
      $("bbs-actions").querySelector('a[href$="society-dossier.html"]')?.setAttribute("aria-label","Open my Society Dossier");
      const help=document.createElement("button");help.type="button";help.className="bbs-help";help.textContent="?";help.setAttribute("aria-label","Open Society Guide");help.onclick=guide;$("bbs-actions").prepend(help);useAvatar();
      loadNotices(false);loadWallet();
    }else{$("bbs-actions").innerHTML='<a class="bbs-top-action" href="'+to("login.html")+'">Enter the Society</a><a class="bbs-top-action bbs-wallet" href="'+to("register.html")+'">Join the Besties</a>';}
  }
  async function authenticate(){
    try{
      if(window.BB_CAMPUS_GUARD?.getClient)client=window.BB_CAMPUS_GUARD.getClient();
      else if(window.BB_CAMPUS_CLIENT)client=window.BB_CAMPUS_CLIENT;
      else if(window.supabase?.createClient&&config.SUPABASE_URL&&config.SUPABASE_ANON_KEY)client=window.supabase.createClient(config.SUPABASE_URL,config.SUPABASE_ANON_KEY);
      if(!client)return;
      const result=await client.auth.getUser();
      user=result.data?.user||null;
      if(!user||result.error)return;
      const p=await client.from("profiles").select("id,display_name,membership_status,favorite_book,favorite_genres,reading_personality,avatar_path").eq("id",user.id).maybeSingle();
      if(p.error)return;
      profile=p.data;
      membershipMode=profile?.membership_status;
      if(membershipMode==="suspended"){const state=await client.rpc("society_my_membership_state");if(!state.error&&["paused","suspended","revoked"].includes(state.data))membershipMode=state.data;}
      if(profile?.avatar_path){try{avatarURL=safeURL(client.storage.from("bestie-avatars").getPublicUrl(profile.avatar_path).data.publicUrl);}catch{}}
      if(approved()){const s=await client.from("campus_staff").select("role").eq("user_id",user.id).maybeSingle();staff=s.data||null;if(staff){try{const role=await client.rpc("society_current_role");if(!role.error&&role.data){staff.role_label=role.data.label;staff.is_founder=role.data.founder===true;}}catch{}}}
    }catch(error){console.warn("Society session unavailable",error?.message);}
    finally{authChecked=true;renderNavigation();}
  }
  async function loadWallet(){
    if(!client||!approved())return;
    try{const r=await client.rpc("society_wallet");if(!r.error&&r.data){const w=Array.isArray(r.data)?r.data[0]:r.data;if(w&&w.available!=null){$("bbs-balance").textContent=number(w.available)+" Everglows";if($("wallet-summary"))$("wallet-summary").textContent=number(w.available)+" available · "+number(w.reserved)+" reserved";}}}catch{}
  }
  let noticesLimit=20;
  async function loadNotices(open){
    if(!approved())return;
    const panel=$("bbs-notice-panel");
    const [count,r]=await Promise.all([client.from("campus_notifications").select("id",{head:true,count:"exact"}).eq("user_id",user.id).eq("is_read",false),open?client.from("campus_notifications").select("id,title,message,is_read,created_at,notification_type").eq("user_id",user.id).order("created_at",{ascending:false}).limit(noticesLimit):Promise.resolve({data:[]})]);
    if(r.error||count.error){if(open)panel.innerHTML="<h2>Society Notices</h2><p>Notices are unavailable right now.</p>";return;}
    const rows=r.data||[],unread=count.count||0,dot=$("bbs-unread");if(dot){dot.hidden=!unread;dot.textContent=unread>99?"99+":String(unread);}
    if(!open||panel.hidden)return;
    const destination=n=>/activities are open/i.test(n.title)?["activities.html","Enter the Quarters"]:/weekly crown report|crown reveal/i.test(n.title)?["monthly-crown.html","View Crown Report"]:/everglow|redemption|treasure|not quite this time|magic is on the move|little magic is being prepared/i.test(n.title)?["gilded-vault.html","Open the Vault"]:/announcement/i.test(n.notification_type||"")||/announcement/i.test(n.title)?["announcements.html","View the Bulletin"]:null;
    panel.innerHTML="<h2>Society Notices</h2>"+(unread?'<p>'+number(unread)+' unread · <button id="bbs-all-read">Mark all read</button></p>':"<p>You’re all caught up, Bestie!</p>")+(rows.length?rows.map(n=>{const dest=destination(n);return '<article class="bbs-notice '+(!n.is_read?"unread":"")+'"><strong>'+esc(n.title)+'</strong><p>'+esc(n.message)+'</p><small>'+esc(new Date(n.created_at).toLocaleDateString())+'</small>'+(!n.is_read?' <button data-notice="'+esc(n.id)+'">Mark read</button>':"")+(dest?'<p>'+link(dest[0],dest[1],"bb-btn light")+'</p>':"")+'</article>'}).join(""):"")+(rows.length===noticesLimit?'<button class="bb-btn light" id="bbs-more-notices">Load more notices</button>':"");
    panel.querySelectorAll("[data-notice]").forEach(b=>b.addEventListener("click",async()=>{b.disabled=true;const update=await client.from("campus_notifications").update({is_read:true}).eq("id",b.dataset.notice).eq("user_id",user.id);if(!update.error)loadNotices(true);else{b.disabled=false;b.textContent="Retry";}}));
    $("bbs-all-read")?.addEventListener("click",async()=>{const r=await client.from("campus_notifications").update({is_read:true}).eq("user_id",user.id).eq("is_read",false);if(!r.error)loadNotices(true);});
    $("bbs-more-notices")?.addEventListener("click",()=>{noticesLimit+=20;loadNotices(true)});
  }
  function policyLinks(){return '<nav class="bb-policy-links" aria-label="Website policies">'+[["privacy.html","Privacy Policy"],["terms.html","Terms of Service"],["data-deletion.html","Data Deletion"]].map(([path,label])=>'<a href="'+esc(to(path))+'">'+label+'</a>').join("")+'</nav>';}
  function footer(){return '<footer class="bb-footer"><span>Books &amp; Besties · Read. Connect. Belong.</span>'+policyLinks()+'<span>Twelve literary worlds. One Society. ♡</span></footer>';}
  function intro(head,sub,tag="The Bestie Society"){return '<section class="bb-card bb-dark bb-page-intro"><div><p class="bb-kicker">'+esc(tag)+'</p><h1>'+esc(head)+'</h1><p>'+esc(sub)+'</p></div><img width="74" height="88" style="object-fit:contain" alt="" src="'+to("assets/society-crest.webp")+'"></section>';}
  const tile=(title,desc,path,label,tag="")=>'<article class="bb-card bb-tile bb-illustrated-tile">'+emblem(({"Literary Vault":8,"The Grand Library":6,"My Literary Grimoire":14,"Bestie Keepsake":2,"My Literary Record":0,"My Treasures":4,"Membership":2,"Editorial Desk":6,"Communications":14})[title]??8)+(tag?'<span class="bb-tag">'+esc(tag)+'</span>':"")+'<h3>'+esc(title)+'</h3><p>'+esc(desc)+'</p>'+link(path,label)+'</article>';
  function protectedPage(requireStaff=false){
    if(approved()&&(!requireStaff||isStaff()))return true;
    main.innerHTML=intro(title,"An exclusive space for the Society.")+'<section class="bb-card"><h2>'+ (authChecked&&user?"Membership or permission required":"Enter the Society")+'</h2><p>'+ (user?"Your account does not currently have access to this space.":"Sign in with your existing Bestie account to continue.")+'</p>'+link("login.html","Enter the Society")+' '+link("index.html","Return to Society Hall","bb-btn light")+'</section>'+footer();
    return false;
  }
  function activityCard(name,symbol,key,desc,button,path,dark=false){
    return '<article class="bb-card bb-activity bb-dark bb-act-'+key+'"><div class="bb-act-title">'+emblem({bingo:12,alphabet:13,quest:14,crown:15}[key])+'<div><h3>'+name+'</h3><p class="bb-activity-kind">'+esc(key==="crown"?"Team competition · Assigned Besties":key==="alphabet"?"Community activity · All Besties":"Individual activity · All Besties")+'</p></div></div><p id="bb-progress-'+key+'">'+esc(desc)+'</p><div class="bb-meter" id="bb-meter-'+key+'" hidden><span></span></div>'+memberLink(path,button, "bb-btn")+'</article>';
  }
  async function home(){
    const pickDefault=edition.year===2027&&edition.month===1?{"book_title": "Immortal Dark", "book_author": "Tigest Girma", "genre": "Fantasy · Dark Academia · Vampires", "synopsis": "It began long before my time, but something has always hunted our family.\n\nOrphaned heiress Kidan Adane grew up far from the elusive society of vampires she was born into, where human bloodlines gain power through vampire companionship. She is obsessively protective, mildly nihilistic, and willing to do anything to save her loved ones. When her sister, June, disappears, Kidan is convinced a vampire stole her—the same vampire bound to her family bloodline, the cruel yet captivating Susenyos Sagad.\n\nTo find June, Kidan must infiltrate the elite Uxlay University—where students study to inherit their family fortune and select vampire companions. Kidan must study an arcane philosophy, work with four enigmatic students, and survive living with Susenyos—even as he does everything to drive her away. It doesn’t matter that Susenyos’s wickedness speaks to Kidan's own violent nature and tempts her to surrender to a life of darkness. She must find her sister and kill Susenyos at all costs. When a murder mirroring June’s disappearance shakes Uxlay, Kidan sinks further into the ruthless underworld of vampires, risking her very soul. There she discovers a centuries-old threat. And June could be at the center of it. To save her sister, Kidan must bring Uxlay to its knees and either break free from the horrors of her own actions or embrace the dark entanglements of love—and the blood it requires.", "cover_url": "https://m.media-amazon.com/images/W/BW_MEDIAX_AVIF_MEASUREMENT_1306696-T4/images/I/916cb66RkpL._SL1500_.jpg", "reading_starts_on": "2027-01-01", "reading_ends_on": "2027-01-30", "fable_url": "https://fable.co/club/books-and-besties-with-christina-cooper-465217461103"}:null;
    const pick=pickDefault||{};
    main.innerHTML='<div class="bb-banner"><img src="'+to("assets/society-banner.webp")+'" alt="Books & Besties: The Bestie Society — Twelve literary worlds. One Society."></div>'+
    '<div class="bb-home-grid"><section class="bb-card bb-dark bb-edition" data-month="'+edition.month+'"><p class="bb-kicker">'+esc(edition.label+" · "+edition.year)+'</p><h1 id="bb-theme">'+esc(edition.theme)+'</h1><p class="bb-script">The '+esc(edition.label)+' Edition</p><p id="bb-vibe">'+esc(edition.vibe)+'</p><div>'+memberLink("activities.html","Explore the Edition","bb-btn light")+'</div></section>'+
    '<section class="bb-card bb-book"><p class="bb-kicker">Society Selection</p><div class="bb-book-top"><div class="bb-book-cover" id="bb-cover"><span aria-hidden="true">✦</span>'+esc(pick.book_title||"BOOK PICK")+'</div><div><h3 class="bb-book-title" id="bb-book-title">'+esc(pick.book_title||"Coming soon")+'</h3><p id="bb-book-author">'+esc(pick.book_author||"Monthly book pick")+'</p><span class="bb-tag" id="bb-book-genre" '+(!pick.genre?"hidden":"")+'>'+esc(pick.genre||"")+'</span></div></div><details id="bb-book-details" '+(!pick.synopsis?"hidden":"")+'><summary>Read more</summary><p id="bb-book-synopsis">'+esc(pick.synopsis||"")+'</p></details><p id="bb-reading-dates" hidden></p><div id="bb-fable">'+external(config.FABLE_URL||"https://fable.co/club/books-and-besties-with-christina-cooper-465217461103","Visit Fable ↗")+'</div></section>'+
    '<section class="bb-card bb-stats-card"><p class="bb-kicker">My Literary Record</p><h3>'+esc(approved()?"Hello, "+profile.display_name+"!":"Welcome, Bestie!")+'</h3><div id="bb-personal-stats" class="bb-stats">'+(approved()?"<p>Loading your reading record…</p>":"<p>Enter the Society to see your reading progress, activities and personal collection.</p>"+link("login.html","Enter the Society")+link("register.html","Join the Besties","bb-btn light")+'<div id="society-oauth-home" hidden></div>')+'</div></section></div>'+
    '<section class="bb-section"><div class="bb-section-head"><h2>✦ The Enchanted Quarters</h2>'+memberLink("activities.html","All activities","")+'</div><div class="bb-activity-grid">'+activityCard("Monthly Bingo","▦","bingo","Make every square count.","Enter Bingo","activities.html")+activityCard("Alphabet Rush","Aa","alphabet","26 letters, one community.","Enter Rush","activities.html")+activityCard("Side Quests","✧","quest","Your monthly bookish adventures.","Enter Quests","activities.html")+activityCard("Monthly Crown","♛","crown","Completed books. Earn your crown.","Enter Monthly Crown","monthly-crown.html",true)+'</div></section>'+
    '<div class="bb-bottom-grid"><section class="bb-card"><div class="bb-section-head"><h2>Monthly Editions</h2><span class="bb-kicker">The year ahead</span></div><div class="bb-months bb-edition-grid">'+months.map((m,i)=>'<div class="bb-month '+(i+1===edition.month?"current":"")+'" title="'+esc(themes[i])+'">'+emblem(i)+'<strong>'+m.slice(0,3)+'</strong><span>'+esc(themes[i])+'</span></div>').join("")+'</div></section><section class="bb-card"><div class="bb-section-head"><h2>Society Bulletin</h2></div><div id="bb-bulletin" class="bb-list"><p>'+ (approved()?"Loading announcements…":"The Society awaits! Join us on Facebook for community updates.")+'</p></div>'+external(config.FACEBOOK_URL||"https://www.facebook.com/share/g/1DQiL7jpnA/","Facebook community ↗","bb-btn light")+'</section></div>'+footer();
    if(!user&&window.BB_SOCIETY_CONNECT)window.BB_SOCIETY_CONNECT.renderLogin($("society-oauth-home"),{mode:"home",client}).catch(()=>{});
    if(pickDefault)applyEdition(pickDefault);
    // New edition table is optional until its additive migration is approved; fallbacks are honest.
    if(client){try{const r=await client.from("society_editions").select("theme,vibe,book_title,book_author,genre,synopsis,cover_url,reading_starts_on,reading_ends_on,fable_url").eq("edition_month",edition.start).eq("published",true).maybeSingle();if(!r.error&&r.data)applyEdition(r.data);}catch{}}
    if(approved()){loadStats("bb-personal-stats");loadActivityProgress();loadBulletin();}
  }
  function applyEdition(d){
    if(d.theme)$("bb-theme").textContent=clean(d.theme);if(d.vibe)$("bb-vibe").textContent=clean(d.vibe);
    $("bb-book-title").textContent=d.book_title||"Coming soon";
    $("bb-book-author").textContent=d.book_author||"Monthly book pick";
    $("bb-book-genre").hidden=!d.genre;$("bb-book-genre").textContent=clean(d.genre);
    $("bb-book-details").hidden=!d.synopsis;$("bb-book-synopsis").textContent=clean(d.synopsis);
    const cover=$("bb-cover");
    if(safeURL(d.cover_url)){const img=document.createElement("img");img.className="bb-book-cover";img.id="bb-cover";img.src=safeURL(d.cover_url);img.alt=d.book_title?d.book_title+" cover":"Book cover";img.referrerPolicy="no-referrer";cover.replaceWith(img);}
    else{const blank=document.createElement("div");blank.className="bb-book-cover";blank.id="bb-cover";blank.textContent=d.book_title||"BOOK PICK";cover.replaceWith(blank)}
    const dateLabel=v=>new Date(v+"T12:00:00").toLocaleDateString("en-US",{month:"short",day:"numeric",year:"numeric"});
    $("bb-reading-dates").hidden=!d.reading_starts_on&&!d.reading_ends_on;$("bb-reading-dates").textContent=[d.reading_starts_on,d.reading_ends_on].filter(Boolean).map(dateLabel).join(" – ");
    $("bb-fable").innerHTML=external(safeURL(d.fable_url)||"https://fable.co/club/books-and-besties-with-christina-cooper-465217461103","Read on Fable ↗");
  }
  async function loadStats(id){
    const target=$(id);if(!target||!approved())return;
    const rows=[];for(let range=0;range<20000;range+=500){
      const r=await client.from("library_shelves").select("shelf_status,pages_read,completed_on").eq("user_id",user.id).range(range,range+499);
      if(r.error){target.innerHTML='<p>Reading stats unavailable.</p>'+link("shelves.html","Open my shelves","bb-btn light");return;}
      rows.push(...(r.data||[]));if((r.data||[]).length<500)break;
    }
    for(let range=0;range<20000;range+=500){
      const r=await client.from("society_personal_books").select("shelf_status,pages_read,completed_on").eq("user_id",user.id).range(range,range+499);
      if(r.error)break;
      rows.push(...(r.data||[]));if((r.data||[]).length<500)break;
    }
    const completed=rows.filter(x=>x.shelf_status==="completed"),yr=String(edition.year);
    const stats=[["Books on shelf",rows.length],["Currently reading",rows.filter(x=>x.shelf_status==="currently_reading").length],["Books completed",completed.length],["Pages logged",completed.reduce((sum,x)=>sum+(Number(x.pages_read)||0),0)]];
    target.innerHTML=stats.map(([l,n])=>'<div class="bb-stat"><span>'+l+'</span><strong>'+number(n)+'</strong></div>').join("")+link("society-bookshelf.html","My Bookshelf","bb-btn light");
  }
  async function loadActivityProgress(){
    const {data:templates,error:te}=await client.from("campus_activity_templates").select("id,template_key");
    const r=await client.from("campus_activities").select("id,title,activity_key,template_id,starts_at,ends_at,status,is_active,publish_at").eq("status","published").order("created_at",{ascending:false}).limit(60);
    if(r.error||te){if($("bb-activity-status"))$("bb-activity-status").textContent="Current activities could not be loaded. Please try again later.";return;}
    const map=new Map((templates||[]).map(t=>[t.id,t.template_key]));
    const known={reading_bingo:["bingo","campus_bingo_marks","activity-bingo.html"],alphabet_rush:["alphabet","campus_alphabet_entries","activity-alphabet.html"],side_quest:["quest","campus_side_quest_completions","activity-side-quest.html"]};
    const used=new Set();
        for(const key of ["bingo","alphabet","quest"]){const el=$("bb-progress-"+key);if(el){const button=el.closest(".bb-activity").querySelector("a");button.removeAttribute("href");button.setAttribute("aria-disabled","true");button.textContent="Awaiting this month’s activity";}}
    for(const a of r.data||[]){
      const k=known[map.get(a.template_id)]||known[a.activity_key];if(!k||used.has(k[0]))continue;
      const localMonth=d=>new Intl.DateTimeFormat("en-CA",{timeZone:"America/Chicago",year:"numeric",month:"2-digit"}).formatToParts(new Date(d)).filter(p=>p.type==="year"||p.type==="month").sort((a,b)=>a.type==="year"?-1:b.type==="year"?1:0).map(p=>p.value).join("-");
      if(!a.starts_at||!a.ends_at||localMonth(a.starts_at)!==edition.start.slice(0,7)||Date.now()<Date.parse(a.starts_at)||Date.now()>Date.parse(a.ends_at)||a.publish_at&&Date.now()<Date.parse(a.publish_at))continue;used.add(k[0]);
      const [key,table,path]=k, target=$("bb-progress-"+key);if(!target)continue;
      let query=client.from(table).select("id",{head:true,count:"exact"}).eq("activity_id",a.id);
      if(key!=="alphabet")query=query.eq("member_id",user.id);else query=query.not("completed_at","is",null);const q=await query;
      if(!q.error){target.textContent=key==="alphabet"?number(q.count)+" letters completed":number(q.count)+(key==="bingo"?" squares marked":" quests completed");const max=key==="alphabet"?26:key==="bingo"?25:0;if(max){const m=$("bb-meter-"+key);m.hidden=false;m.firstElementChild.style.width=Math.min(100,100*q.count/max)+"%"}}
      const button=target.closest(".bb-activity").querySelector("a");button.href=to(path+"?id="+encodeURIComponent(a.id));button.removeAttribute("aria-disabled");button.textContent={bingo:"Enter Bingo",alphabet:"Enter Rush",quest:"Enter Quests"}[key];
    }
    if(!used.has("alphabet")&&$("bb-progress-alphabet")){
      const r=await client.from("society_alphabet_rounds").select("activity_id,completed_at,round_no").eq("round_no",3).not("completed_at","is",null).gte("completed_at",edition.start).order("completed_at",{ascending:false}).limit(5);
      const finished=(r.data||[]).find(x=>new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",year:"numeric",month:"numeric"}).format(new Date(x.completed_at))===new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",year:"numeric",month:"numeric"}).format(new Date(edition.start+"T12:00:00Z")));
      if(finished){const target=$("bb-progress-alphabet"),button=target.closest("article").querySelector("a");target.textContent="All three rounds completed";button.href=to("activity-alphabet.html?id="+encodeURIComponent(finished.activity_id));button.removeAttribute("aria-disabled");button.textContent="View completed rounds";used.add("alphabet");}
    }
    if(isStaff()){
      const preview=await client.from("campus_activities").select("id,title,template_id,status,starts_at,ends_at").order("created_at",{ascending:false}).limit(120);
      for(const a of preview.data||[]){const k=known[map.get(a.template_id)];if(!k||used.has(k[0])||!a.starts_at||new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",year:"numeric",month:"numeric"}).format(new Date(a.starts_at))!==new Intl.DateTimeFormat("en-US",{timeZone:"America/Chicago",year:"numeric",month:"numeric"}).format(new Date(edition.start+"T12:00:00Z")))continue;
        const el=$("bb-progress-"+k[0]);if(!el)continue;const b=el.closest("article").querySelector("a");el.textContent="HQ preview · "+a.status;b.href=to(k[2]+"?id="+encodeURIComponent(a.id));b.removeAttribute("aria-disabled");b.textContent="Preview "+({bingo:"Bingo",alphabet:"Rush",quest:"Quests"}[k[0]]);used.add(k[0]);
      }
    }
    if($("bb-activity-status"))$("bb-activity-status").textContent=isStaff()?"HQ can preview upcoming and archived boards below, without opening them for members.":used.size===3?"All three monthly activities are available!":used.size?"Some monthly activities are open. The remaining adventures are awaiting HQ.":"New monthly activities will appear here when HQ publishes them.";
  }
  async function loadBulletin(){
    const r=await client.from("campus_announcements").select("id,title,message,published_at,scheduled_for,created_at").eq("publication_status","published").order("created_at",{ascending:false}).limit(8);
    const target=$("bb-bulletin");if(!target)return;
    if(r.error){target.textContent="Announcements are unavailable right now.";return}
    const rows=(r.data||[]).filter(x=>!x.scheduled_for||new Date(x.scheduled_for)<=new Date()).slice(0,3);
    target.innerHTML=rows.length?rows.map(x=>'<div class="bb-list-item"><strong>'+esc(x.title)+'</strong><p>'+esc(x.message.length>160?x.message.slice(0,160)+"…":x.message)+'</p></div>').join(""):"<p>No published announcements yet.</p>";
    target.insertAdjacentHTML("beforeend",link("announcements.html","All Society Bulletin notices","bb-btn light"));
  }
  const januaryTeams=["The Rootbound Royals","The Bloodmarked Belles","The Oathbound Oracles"];
  const crownRules=[
    ["Team Placement","Teams are created strictly based on participants’ monthly reading averages to promote fair competition. Besties may not select their teams, request specific teammates, or request team swaps."],
    ["Reading & Scoring","Monthly Crown is scored by total eligible pages read, not the number of books completed. Completed books and eligible partial pages may be logged once per title per month. Audiobook listeners must use the Kindle edition’s page count when logging their reads. Only count pages read during this season."],
    ["Reading Logs","All pages must be logged through the official Monthly Crown website before the designated deadline. Reading and logging close at 11:59 PM Central Time on the penultimate calendar day. The last day is reserved for HQ’s winner announcement and gifting assignments. Log a completed or eligible partial read within three days; maximum 1,000 pages per day. One entry per title and author per month: never count the same pages twice. Unlogged pages will not count toward your team’s final score."],
    ["Team Standings","Official score snapshots are revealed on the 8th, 16th and 24th of each month at 7:00 AM Central. Only eligible pages and bonus points logged before that cutoff count in the reveal. Each team can see its own live score in its private Team Chambers; all other scores stay sealed until the next reveal. The winning team is determined by the highest overall Crown score: eligible pages plus approved bonus points."],
    ["Team Communication","All participants must join their assigned Messenger group chat and stay informed of important announcements, activities, and deadlines. The Team Chambers provide another place to connect."],
    ["Gifting Obligations","Besties on non-winning teams must gift their assigned Bestie a minimum of $10. Gifting assignments will be announced under the official Monthly Crown winning status."],
    ["Gifting Deadline","Participants have 48 hours following the announcement of gifting assignments to purchase their gifts and submit proof of purchase (POP) under the designated status."],
    ["Gifting Violations","Failure to fulfill gifting obligations results in the following tiered consequences: First offense — official warning and temporary Monthly Crown ban until the outstanding gifting obligation is fulfilled. Second offense — three-month Monthly Crown ban; the outstanding gifting obligation must also be fulfilled before eligibility is restored. Serving a suspension does not eliminate your gifting obligation."],
    ["Inactivity","Besties who register but finish the month with zero logged pages will be ineligible to participate in the following month’s Monthly Crown. A page count must be logged by the 10th day of the month to remain on the team."],
    ["Withdrawals","Once teams have been assigned, withdrawal requests will be reviewed by HQ on a case-by-case basis."],
    ["Participation Agreement","By registering, you agree to all Monthly Crown rules, gifting obligations, deadlines, and associated consequences. HQ reviews gifting violations, inactivity, withdrawals and eligibility."]
  ];
  function teamTint(name,index=0){
    const n=String(name||"").toLowerCase();
    return n.includes("bloodmarked")?"blood":n.includes("rootbound")?"root":n.includes("oathbound")?"oath":["blood","root","oath"][index%3];
  }
  function teamEmblem(name,index=0){return {blood:8,root:0,oath:15}[teamTint(name,index)];}
  async function loadCrownSubmenu(){
    if(!approved()||window.parent!==window)return;
    const params=new URLSearchParams(location.search),chosen=isStaff()&&params.get("staff")==="1"&&/^[0-9a-f-]{36}$/i.test(params.get("season")||"")?params.get("season"):null;
    let seasonQuery=client.from("crown_seasons").select("id");
    seasonQuery=chosen?seasonQuery.eq("id",chosen):seasonQuery.eq("starts_on",edition.start);
    const r=await seasonQuery.maybeSingle();if(r.error||!r.data)return;
    const season=r.data.id,m=await client.rpc("society_my_team",{p_season:season});
    const visible=edition.start==="2027-01-01"&&chicago()<edition.start&&!isStaff()?await client.rpc("society_crown_teams_visible",{p_season:season}):{data:true};
    const myTeam=m.error||visible.data!==true?null:m.data;
    let teams=[];
    if(isStaff()){
      const staffTeams=await client.rpc("society_hq_scores",{p_season:season});
      if(!staffTeams.error&&Array.isArray(staffTeams.data))teams=staffTeams.data.map(t=>({id:t.team_id,name:t.team_name}));
    }
    if(!teams.length&&myTeam){const t=await client.from("crown_teams").select("id,name").eq("id",myTeam).eq("season_id",season).maybeSingle();if(!t.error&&t.data)teams=[t.data]}
    teams.sort((a,b)=>(a.id===myTeam?-1:b.id===myTeam?1:0)||a.name.localeCompare(b.name));
    $("bbs-nav").querySelectorAll("[data-crown-team]").forEach(x=>x.remove());
    const rules=$("bbs-crown-submenu")?.querySelector('a[href$="crown-society.html"]');if(!rules)return;
    let last=rules;
    const activeTeam=params.get("team")||myTeam||(isStaff()?teams[0]?.id:null);
    for(const t of teams){
      const a=document.createElement("a");a.dataset.crownTeam=t.id;a.dataset.teamTint=teamTint(t.name);
      const active=route==="team-chambers.html"&&activeTeam===t.id;
      a.className="bbs-link bbs-crown-rules bbs-my-team"+(active?" active":"");a.href=to(isStaff()?"team-chambers.html?staff=1&season="+encodeURIComponent(season)+"&team="+encodeURIComponent(t.id):"team-chambers.html");a.title=t.name;
      if(active)a.setAttribute("aria-current","page");
      a.innerHTML='<span class="bbs-symbol" aria-hidden="true">♛</span><span class="bbs-link-label">'+esc(t.name)+(isStaff()&&t.id===myTeam?'<small class="bbs-team-own">My team</small>':"")+'</span>';
      last.after(a);last=a;
    }
  }
  async function crownAnnouncements(season,element){
    const r=await client.from("society_crown_announcements").select("id,title,body,created_at").eq("season_id",season.id).order("created_at",{ascending:false}).limit(30);
    element.innerHTML=r.error?'<p class="bb-empty">Crown announcements unavailable. Please check back.</p>':(r.data||[]).map(a=>'<article class="bb-crown-announcement"><span class="bb-tag">High Council · '+esc(new Date(a.created_at).toLocaleDateString("en-US",{timeZone:"America/Chicago"}))+'</span><h3>'+esc(a.title)+'</h3><p>'+esc(a.body)+'</p></article>').join("")||'<p class="bb-empty">No Crown announcements yet, Bestie.</p>';
  }
  function crownCountdown(element){
    const count=element?.querySelector("[data-reveal-countdown]");if(!count)return;
    const at=Number(count.dataset.revealCountdown),remaining=window.BB_CROWN_REVEALS.remaining(at);
    if(Date.now()>=at){count.innerHTML='<p class="bb-reveal-wait">The seal is opening… awaiting the official snapshot.</p>';return}
    count.querySelectorAll("[data-time-unit]").forEach((n,i)=>{n.textContent=String(remaining[i]).padStart(2,"0")});
  }
  async function crownReport(season,element,canView=true){
    if(!element||!window.BB_CROWN_REVEALS)return;
    const r=canView?await client.from("society_crown_reports").select("week_number,cutoff_at,published_at,standings").eq("season_id",season.id).not("cutoff_at","is",null).order("cutoff_at",{ascending:false}).limit(1).maybeSingle():{data:null};
    if(r.error){element.innerHTML='<p class="bb-empty">Official reveals are temporarily unavailable. Rival totals remain sealed.</p>';return}
    const d=r.data,list=Array.isArray(d?.standings)?d.standings:[],next=window.BB_CROWN_REVEALS.next(season.starts_on,d?.week_number);
    const max=Math.max(1,...list.map(x=>Number(x.total_score||0)));
    const label=d?["","First Crown Reveal","Second Crown Reveal","Third Crown Reveal"][d.week_number]||"Crown Reveal":"The standings are sealed";
    const remaining=next?window.BB_CROWN_REVEALS.remaining(next.at):[];
    const names=["Days","Hours","Minutes","Seconds"];
    const countdown=next?'<div class="bb-reveal-next"><p class="bb-kicker">Until the next Crown Reveal</p><div class="bb-reveal-clock" data-reveal-countdown="'+next.at+'">'+remaining.map((n,i)=>'<div><strong data-time-unit>'+String(n).padStart(2,"0")+'</strong><small>'+names[i]+'</small></div>').join("")+'</div><p class="bb-reveal-date">'+esc(window.BB_CROWN_REVEALS.format(next.at))+'</p></div>':'<div class="bb-reveal-next"><p class="bb-kicker">The final chapter</p><p>All three scheduled reveals are complete. Final results and gifting assignments will be announced by HQ.</p></div>';
    element.innerHTML='<div class="bb-crown-reveal"><p class="bb-kicker">♛ Official standings</p><h3>'+esc(label)+'</h3>'+(d?'<p class="bb-reveal-date">Sealed '+esc(window.BB_CROWN_REVEALS.format(Date.parse(d.cutoff_at)))+'</p><div class="bb-reveal-standings">'+list.map((x,i)=>'<article class="bb-reveal-team"><div class="bb-reveal-team-heading"><span class="bb-reveal-rank">#'+number(x.rank??i+1)+'</span><div><strong>'+esc(x.team_name)+'</strong><small>'+number(x.total_pages)+' pages · '+number(x.bonus_points||0)+' bonus points</small></div><b>'+number(x.total_score)+'<small> total points</small></b></div><div class="bb-reveal-bar"><i style="width:'+Math.min(100,Math.max(0,Number(x.total_score||0)/max*100))+'%;background:'+({blood:"#d96c9c",root:"#8fbd9d",oath:"#b6a0e6"}[teamTint(x.team_name,i)])+'"></i></div></article>').join("")+'</div>':'<p>'+(canView?"No scores are shown until the first official reveal.":"Team standings are available to assigned participants.")+'</p>')+countdown+'<p class="bb-reveal-reminder">Keep turning pages, Besties. Your team’s live progress is always in your private Team Chambers.</p></div>';
    crownCountdown(element);
  }
  function crownPreviewLink(){return isStaff()?'<a class="bb-btn light" href="'+to("team-chambers.html?preview=1")+'">✦ Preview active team layout</a> '+link("team-chambers.html?staff=1","Open live team chambers","bb-btn light"):"";}
  function crownDoor(){return '<a class="bb-crown-society-door" href="'+to("crown-society.html")+'">'+emblem(15)+'<div><span class="bb-kicker">The Crown Society</span><h2>The Rules, FAQs &amp; Crown Decrees</h2><p>Enter the Society to learn the competition rules, bonus points, gifting and participation expectations.</p></div><span class="bb-door-arrow" aria-hidden="true">→</span></a>';}
  function crownSociety(){
    if(!protectedPage())return;
    main.innerHTML=intro("The Crown Society","Your official rules, scorekeeping guide and participation agreement.","Monthly Crown · 2027")+'<div class="bb-crown-rules-layout"><section class="bb-card bb-crown-rules"><div class="bb-section-head"><h2>The Crown Decrees</h2><button type="button" class="bb-btn light" id="rules-toggle">Expand all</button></div>'+crownRules.map(([name,description],i)=>'<details class="bb-crown-rule" '+(i===0?"open":"")+'><summary><span class="bb-rule-number">'+String(i+1).padStart(2,"0")+'</span><strong>'+esc(name)+'</strong></summary><p>'+esc(description)+'</p></details>').join("")+'<p class="bb-crown-reminder">Remember, Besties: claiming the crown is a competition, but accountability is a commitment.</p>'+link("monthly-crown.html","Return to Monthly Crown")+'</section><aside class="bb-crown-side"><section class="bb-card bb-crown-bonus-guide"><h2>Ways to earn extra Crown points</h2><p>Bonuses add to your team’s page-based score. They do not increase your personal page count.</p><div class="bb-bonus-reward"><span>✦ Published eligible review</span><strong>+25</strong></div><h3>Major challenges</h3><div class="bb-bonus-reward"><span>♛ First place</span><strong>+300</strong></div><div class="bb-bonus-reward"><span>✧ Second place</span><strong>+200</strong></div><div class="bb-bonus-reward"><span>◇ Third place</span><strong>+100</strong></div><h3>Mini challenges</h3><div class="bb-bonus-reward"><span>♛ First place</span><strong>+150</strong></div><div class="bb-bonus-reward"><span>✧ Second place</span><strong>+100</strong></div><div class="bb-bonus-reward"><span>◇ Third place</span><strong>+50</strong></div><p class="bb-lexicon-note">HQ assigns all placements manually, including incomplete challenges based on progress. Challenges stay open from their release until midnight entering the last day of each month. Everglows are separate.</p></section><section class="bb-card"><h2>Frequently asked questions</h2>'+[["Can I pick or swap my team?","No. HQ assigns teams according to monthly reading averages. Withdrawals are reviewed individually."],["Can I log part of a book?","Yes, when eligible. Log only the pages you read this month. Choose completed or partial; a book can be logged only once per month."],["Does a review earn points?","An eligible published book review earns an extra 25 points for your team. Private notes do not count."],["When are scores revealed?","On the 8th, 16th and 24th at 7 AM Central. Your own team score stays visible; other team totals are revealed only in the official Crown Reveal until HQ announces the winner."],["When does Monthly Crown end?","The first day opens a freshly prepared season. Reading and logging end on the day before the last calendar day; the last day is for announcing winners and gifting assignments. All dates use Central Time."],["Do I have to join Messenger?","Yes; join the chat for your assigned team. HQ or the team’s leader shares its link in Team Chambers."],["What if I miss a gifting deadline or need to withdraw?","Contact HQ. Gifting obligations, violations, inactivity and withdrawals are handled according to the rules above."]].map(([q,a])=>'<details class="bb-crown-faq"><summary>'+esc(q)+'</summary><p>'+esc(a)+'</p></details>').join("")+'</section></aside></div>'+footer();
    const toggle=$("rules-toggle");toggle.onclick=()=>{const rules=[...main.querySelectorAll(".bb-crown-rule")],open=rules.some(d=>!d.open);rules.forEach(d=>d.open=open);toggle.textContent=open?"Collapse all":"Expand all";};
  }
  async function crown(){
    if(!protectedPage())return;
    main.innerHTML=intro("Monthly Crown",edition.month===1?"The Oathkeepers Edition: three teams, one crown.":"Every eligible page counts.",edition.label+" Edition")+crownDoor()+(isStaff()?'<div class="bb-crown-preview-action">'+crownPreviewLink()+'</div>':"")+'<section class="bb-card bb-crown-lobby" id="crown-season"><h2>Opening the competition…</h2></section>'+footer();
    const r=await client.from("crown_seasons").select("id,name,starts_on,ends_on,status").eq("starts_on",edition.start).maybeSingle();
    const target=$("crown-season");
    if(r.error){target.innerHTML="<h2>Competition unavailable</h2><p>We couldn’t load the current season.</p>";return}
    if(!r.data){target.dataset.seasonStatus="none";target.innerHTML='<h2>'+esc(edition.label)+' Crown is being prepared</h2><p>Your new season will start with a fresh scoreboard. Previous seasons are not shown here.</p><div class="bb-team-gates">'+[0,1,2].map((n)=>'<article class="bb-team-gate">'+emblem([0,8,15][n])+'<h3>'+esc(edition.year===2027&&edition.month===1?januaryTeams[n]:"Team "+(n+1))+'</h3><p>Awaiting HQ setup</p></article>').join("")+'</div><p class="bb-empty">Your team and book logging will be available when the new season is prepared and opens.</p>';return}
    const season=r.data;target.dataset.seasonStatus=season.status;
    const visibility=await client.rpc("society_crown_teams_visible",{p_season:season.id});
    const revealed=visibility.error?season.starts_on!=="2027-01-01"||season.status!=="upcoming":visibility.data===true;target.dataset.crownRevealed=String(revealed);
    const preseason=season.starts_on==="2027-01-01"&&season.status==="upcoming"&&chicago()<season.starts_on;
    let enroll=await client.rpc("society_crown_own_enrollment",{p_season:season.id});
    if(enroll.error&&visibility.error){const old=await client.from("crown_enrollments").select("id,team_id,status").eq("user_id",user.id).eq("season_id",season.id).maybeSingle();enroll={...old,data:old.data&&!revealed?{...old.data,team_id:null,status:"pending"}:old.data};}
    if(enroll.error){target.innerHTML="<h2>Competition unavailable</h2><p>Your team assignment could not be loaded.</p>";return}
    const enrolled=enroll.data?.status==="approved"&&!!enroll.data.team_id;
    const team=enrolled?await client.from("crown_teams").select("name,emoji").eq("id",enroll.data.team_id).eq("season_id",season.id).maybeSingle():{data:null};
    const dateText=d=>new Date(d+"T12:00:00Z").toLocaleDateString("en-US",{month:"short",day:"numeric",timeZone:"UTC"});
    const giftingDay=new Date(Date.parse(season.ends_on+"T00:00:00Z")+86400000).toISOString().slice(0,10);
    const dates=esc(dateText(season.starts_on)+" – "+dateText(season.ends_on));
    const crownDateNotice=chicago()>season.ends_on?"Reading and page logging are closed. HQ announces the winners and gifting assignments on "+dateText(giftingDay)+".":season.status==="upcoming"?(preseason?(revealed?"Preseason is open! Meet your team and preview page logging. Submissions unlock January 1 at midnight Central.":"Team assignments are sealed until the High Council reveals them on or after December 30. Page logging opens January 1 at midnight Central."):"The season opens when its teams and leaders are ready."): "Reading and logging close at 11:59 PM Central on "+dateText(season.ends_on)+".";
    target.innerHTML='<div class="bb-section-head"><h2>'+esc(season.name)+'</h2><span class="bb-tag">'+dates+' · '+esc(season.status)+'</span></div><div class="bb-crown-calendar"><span>♛ <strong>Winner &amp; gifting day</strong> · '+esc(dateText(giftingDay))+'</span><p>'+esc(crownDateNotice)+'</p>'+link("crown-society.html","Read rules & FAQs","bb-btn light")+'</div><div class="bb-cards"><div class="bb-card"><p class="bb-kicker">My team</p><h3>'+esc(team.data?.name||"Not assigned")+'</h3></div><div class="bb-card"><p class="bb-kicker">Official reveals</p><h3>8th · 16th · 24th</h3><p>7 AM Central</p></div><div class="bb-card"><p class="bb-kicker">Live team progress</p><h3>Private Chambers</h3><p>Only your own team and HQ can see your live score.</p></div></div>';
    const teamList=await client.from("crown_teams").select("id,name,emoji").eq("season_id",season.id).order("name");
    const gates=(!revealed&&!isStaff()||teamList.error?[]:teamList.data||[]);
    if(enrolled&&!gates.some(t=>t.id===enroll.data.team_id)&&team.data)gates.push({...team.data,id:enroll.data.team_id});
    if(gates.length)target.insertAdjacentHTML("afterbegin",'<div class="bb-gate-heading"><span>✦</span><h2>Enter the Crown Chambers</h2><p>Enter your own team. Other team scores stay sealed until the next official reveal.</p></div><div class="bb-team-gates">'+gates.map((t,i)=>{const mine=enrolled&&t.id===enroll.data.team_id;return '<article class="bb-team-gate '+(mine?"mine":"")+'" data-team-tint="'+teamTint(t.name,i)+'">'+emblem(teamEmblem(t.name,i))+'<h3>'+esc(t.name)+'</h3>'+(mine?link("team-chambers.html","Enter my team"):'<span class="bb-gate-lock">'+(enrolled?"Team members only":"Awaiting assignment")+'</span>')+'</article>';}).join("")+'</div>');
    // Existing members can acknowledge without changing their team assignment.
    const acknowledgment=await client.from("society_crown_agreements").select("rules_version").eq("season_id",season.id).eq("user_id",user.id).eq("rules_version","2027-01-v1").maybeSingle();
    const openSeason=["upcoming","active"].includes(season.status)&&chicago()<=season.ends_on;
    if(openSeason&&!acknowledgment.data){
      target.insertAdjacentHTML("beforeend",'<section class="bb-crown-agreement"><h3>'+(!enroll.data?"Join Monthly Crown":"Crown Society participation agreement")+'</h3><p>Read the '+link("crown-society.html","official Crown Society rules","")+' before '+(!enroll.data?"registering":"acknowledging")+'.</p><label class="bb-agree-check"><input type="checkbox" id="crown-agree-checkbox"> I have read and agree to the rules, gifting obligations, deadlines and consequences.</label><button class="bb-btn" id="join-crown" disabled>'+(!enroll.data?"Agree &amp; register":"Acknowledge the rules")+'</button><p id="join-message" role="status"></p></section>');
      const check=$("crown-agree-checkbox"),button=$("join-crown");check.onchange=()=>button.disabled=!check.checked;
      button.onclick=async()=>{if(!check.checked)return;button.disabled=true;const x=await client.rpc("society_crown_agree",{p_season:season.id,p_acknowledged:true,p_register:!enroll.data});if(x.error){$("join-message").textContent=x.error.message;button.disabled=false;}else{button.hidden=true;check.disabled=true;$("join-message").textContent=!enroll.data?"Enrollment requested! HQ will assign your team.":"Agreement recorded. Welcome to the Crown Society.";location.reload();}};
    }
    if(acknowledgment.data||isStaff()||enrolled){
      target.insertAdjacentHTML("afterend",'<div class="bb-crown-hall-grid"><section class="bb-card"><div class="bb-section-head"><h2>♛ Crown Announcements</h2><span class="bb-tag">From HQ</span></div><div class="bb-list bb-scroll-list" id="crown-announcements">Opening the bulletin…</div></section><section class="bb-card bb-reveal-panel"><h2>Crown Score Reveals</h2><p>The last official snapshot remains visible until the next reveal.</p><div id="crown-report" class="bb-list"><p>Opening the Crown seal…</p></div></section></div>');
      await crownAnnouncements(season,$("crown-announcements"));await crownReport(season,$("crown-report"),enrolled||isStaff());setInterval(()=>{if(document.visibilityState==="visible")crownCountdown($("crown-report"))},1000);setInterval(()=>{if(document.visibilityState==="visible")crownReport(season,$("crown-report"),enrolled||isStaff()).catch(()=>{})},30000);
    }
    if(!enrolled){target.insertAdjacentHTML("beforeend",'<p class="bb-empty bb-section">' + (preseason&&!revealed?"Your team will be revealed when HQ opens preseason.":"HQ will confirm team assignments. Your private team menu will appear when assigned.") + '</p>'+(enroll.data?'<span class="bb-tag">Enrollment '+esc(enroll.data.status)+'</span>':""));return}
    target.insertAdjacentHTML("beforeend",'<div class="bb-action-row bb-section">'+link("team-chambers.html","Enter "+(team.data?.name||"my Team Chambers"))+'</div>');
    // The lobby deliberately never queries live team scores or reading logs.
    // Members can see their own live totals in the private Team Chambers.

  }
  function crownRating(name="rating",value=null){
    const options=['<option value="">Not rated</option>'];
    for(let i=0;i<=10;i++){const n=i/2,full=Math.floor(n),half=n%1!==0,stars="★".repeat(full)+(half?"½":"")+"☆".repeat(5-full-(half?1:0));options.push('<option value="'+n+'" '+(value!==null&&value!==""&&Number(value)===n?"selected":"")+'>'+stars+' · '+n+' / 5</option>')}
    return '<label class="bb-field">Rating (optional)<select class="bb-input bb-star-rating" name="'+esc(name)+'">'+options.join("")+'</select></label>';
  }
  async function crownReading(season,root,agreed){
    const today=chicago(),canLog=agreed&&season.status==="active"&&today>=season.starts_on&&today<=season.ends_on,preview=season.starts_on==="2027-01-01"&&season.status==="upcoming"&&today<season.starts_on;
    root.innerHTML='<section class="bb-card"><h2>Log your pages</h2><p>Completed or eligible partial books. One entry per title and author this month; log within 3 days, maximum 1,000 pages per day.</p>'+((canLog||preview)?(preview?'<p class="bb-empty"><strong>✧ Preseason preview</strong> · Page logging unlocks January 1 at midnight Central.</p>':'')+'<form id="crown-form" class="bb-list"><fieldset class="bb-list" style="border:0;padding:0;margin:0;min-width:0" '+(canLog?'':'disabled')+'><label>Reading type<select name="read-type" class="bb-input"><option value="completed">Completed book</option><option value="partial">Eligible partial pages</option></select></label><label>Book title<input class="bb-input" name="title" required maxlength="250"></label><label>Author<input class="bb-input" name="author" required maxlength="250"></label><label>Pages<input class="bb-input" type="number" name="pages" min="1" max="1000" required></label><div class="bb-form-grid"><label>Start date<input class="bb-input" type="date" name="start" max="'+esc(preview?season.starts_on:today)+'" required></label><label>End date / date read<input class="bb-input" type="date" name="date" min="'+esc(season.starts_on)+'" max="'+esc(preview?season.starts_on:today<season.ends_on?today:season.ends_on)+'" required></label></div>'+crownRating()+'<button class="bb-btn" type="submit">Submit my pages</button></fieldset><p id="crown-message" role="status"></p></form>':'<p class="bb-empty">Book logging opens when this season becomes active.</p>')+ '</section><section class="bb-card bb-section"><div class="bb-section-head"><h2>My Reading Log</h2><button class="bb-btn light" id="crown-refresh">Refresh</button></div><p><strong id="crown-personal-pages">—</strong> eligible pages this season</p><div id="crown-log" class="bb-list bb-scroll-list"></div><button class="bb-btn light" id="crown-more" hidden>More books</button></section>';
    let logRows=[],visible=12;
    function renderLogs(){const el=$("crown-log");el.innerHTML=logRows.slice(0,visible).map(b=>'<article class="bb-list-item"><strong>'+esc(b.book_title)+'</strong><p>'+esc(b.book_author)+" · "+number(b.pages_read)+" pages · "+(b.is_partial?"Partial":"Completed")+" · "+esc(b.started_on||"Start not recorded")+" – "+esc(b.completed_on)+(b.rating==null?"":" · ★ "+number(b.rating)+"/5")+" · "+esc(b.status)+'</p></article>').join("")||"<p>No logs for this season yet.</p>";$("crown-more").hidden=visible>=logRows.length;}
    async function refresh(){const data=await client.from("crown_submissions").select("id,book_title,book_author,pages_read,started_on,completed_on,rating,status,is_partial").eq("season_id",season.id).eq("user_id",user.id).order("completed_on",{ascending:false}).limit(1000);if(data.error){$("crown-log").textContent="Unable to load your log.";return}logRows=data.data||[];if($("crown-personal-pages"))$("crown-personal-pages").textContent=number(logRows.filter(x=>x.status==="eligible").reduce((n,x)=>n+Number(x.pages_read||0),0));renderLogs();}
    $("crown-refresh").addEventListener("click",refresh);$("crown-more").addEventListener("click",()=>{visible+=12;renderLogs()});
    if(canLog)$("crown-form")?.addEventListener("submit",async event=>{event.preventDefault();const form=event.currentTarget,f=new FormData(form),b=form.querySelector("button");b.disabled=true;$("crown-message").textContent="Submitting…";try{const x=await client.rpc("society_submit_crown_dated",{p_season:season.id,p_member:user.id,p_title:String(f.get("title")).trim(),p_author:String(f.get("author")).trim(),p_pages:Number(f.get("pages")),p_rating:f.get("rating")===""?null:Number(f.get("rating")),p_started:f.get("start"),p_read_on:f.get("date"),p_partial:f.get("read-type")==="partial"});if(x.error)throw x.error;form.reset();$("crown-message").textContent="Book submitted! Your eligible pages are counted.";await refresh();}catch(e){$("crown-message").textContent=e.message||"Unable to submit.";}finally{b.disabled=false;}});

    await refresh();
  }
  async function quarters(){
    if(!protectedPage())return;
    main.innerHTML=intro("The Enchanted Quarters","Three monthly adventures. All approved Besties are welcome.",edition.label+" Edition")+'<section class="bb-section bb-cards">'+activityCard("Monthly Bingo","▦","bingo","Mark your monthly reading prompts.","Enter Bingo","activities.html")+activityCard("Alphabet Rush","Aa","alphabet","Claim letters with the community.","Enter Rush","activities.html")+activityCard("Side Quest","✧","quest","Explore this month’s bookish adventures.","Enter Quests","activities.html")+'</section><p class="bb-empty bb-section" id="bb-activity-status">Checking for this month’s published activities…</p>'+(isStaff()?'<section class="bb-card bb-section"><div class="bb-section-head"><div><h2>HQ Activity Preview</h2><p>View draft, scheduled, open and archived activity boards.</p></div><label class="bb-field">Edition month<input class="bb-input" type="month" id="hq-preview-month" value="'+edition.start.slice(0,7)+'"></label></div><div id="hq-preview-activities" class="bb-list">Loading boards…</div></section>':"")+footer();
    await loadActivityProgress();
    if(isStaff()){
      const input=$("hq-preview-month"),target=$("hq-preview-activities"),paths={reading_bingo:"activity-bingo.html",alphabet_rush:"activity-alphabet.html",side_quest:"activity-side-quest.html"};let seq=0;
      async function preview(){const gen=++seq;if(!input.value)return;target.textContent="Loading edition…";const [year,month]=input.value.split("-").map(Number),end=new Date(Date.UTC(year,month,1)).toISOString().slice(0,10);
        const [t,a]=await Promise.all([client.from("campus_activity_templates").select("id,template_key"),client.from("campus_activities").select("id,title,template_id,status,starts_at").gte("starts_at",input.value+"-01").lt("starts_at",end).order("starts_at")]);if(gen!==seq)return;
        if(t.error||a.error){target.textContent="Unable to open preview records.";return;}const types=new Map((t.data||[]).map(x=>[x.id,x.template_key]));
        target.innerHTML=(a.data||[]).filter(x=>paths[types.get(x.template_id)]).map(x=>'<article class="bb-stat"><span><b>'+esc(x.title)+'</b> · '+esc(x.status)+'</span>'+link(paths[types.get(x.template_id)]+"?id="+encodeURIComponent(x.id),"Preview","bb-btn light")+'</article>').join("")||"<p>No activities prepared for this month yet.</p>";
      }input.onchange=preview;await preview();
    }
  }
  function bookshelf(){
    if(limitedLibrary()){
      main.innerHTML=intro("My Bookshelf","Your membership is paused. Your personal reading collection and Grand Library remain available.")+'<div class="bb-cards">'+tile("Literary Vault","Manage your personal books and reading progress.","shelves.html","Open my collection")+tile("The Grand Library","Browse shared books.","library.html","Browse the library")+'</div>'+footer();return;
    }
    if(!protectedPage())return;
    main.innerHTML=intro("My Bookshelf","Your stories, your goals, your own little literary world.")+'<div class="bb-cards">'+tile("Literary Vault","Manage your books, reading statuses, dates and progress.","shelves.html","Open my collection","My collection")+tile("The Grand Library","Explore the member-contributed catalog and add books.","library.html","Browse the library","Shared catalog")+tile("My Literary Grimoire","Your ratings, reviews, private notes and favorite quotes.","journal.html","Open my journal","Reading journal")+'</div><section class="bb-section bb-card"><h2>My Literary Record</h2><div class="bb-stats" id="bb-bookshelf-stats"><p>Loading reading data…</p></div></section><section class="bb-section bb-card" id="bb-reading-goals"></section><section class="bb-section bb-card"><div class="bb-section-head"><h2>Society Lexicon</h2></div><div class="bb-lexicon">'+[["☾","The Unwritten","Want to read","rose"],["✦","Under the Spell","Reading","violet"],["♛","Spellbound","Completed","gold"],["❀","Dormant","Paused","sage"],["↻","Reenchanted","Rereading","blue"],["◇","The Forsaken","DNF","berry"]].map(([i,n,d,t])=>'<article class="bb-lexicon-card" data-tone="'+t+'"><span class="bb-lexicon-symbol" aria-hidden="true">'+i+'</span><div><strong>'+esc(n)+'</strong><p>'+esc(d)+'</p></div></article>').join("")+'</div><p class="bb-lexicon-note">Dormant and Reenchanted are planned additions to the existing reading statuses.</p></section>' +footer();
    loadStats("bb-bookshelf-stats");window.BB_READING?.mountGoals($("bb-reading-goals"),client,user.id);
  }
  async function dossier(){
    if(!protectedPage())return;
    main.innerHTML=intro("Society Dossier","Make your Bestie identity unmistakably yours.")+'<section class="bb-dossier-notice" aria-label="Latest Society announcement"><span class="bb-notice-emblem" aria-hidden="true">✦</span><div><span class="bb-kicker">The Society Bulletin</span><div id="bb-dossier-announcement"><p>Opening the latest announcement…</p></div></div>'+link("announcements.html","View bulletin","bb-btn light")+'</section><section class="bb-card bb-member-card bb-dossier-card"><div class="bb-member-avatar bb-dossier-avatar">'+esc(initial(profile.display_name))+'</div><div><h2>'+esc(profile.display_name)+'</h2><p>'+esc(profile.reading_personality||"Literary identity")+'</p>'+(staff?.role_label?'<span class="bb-tag">'+esc(staff.role_label)+'</span>':"")+'</div>'+link("profile.html","Edit my Dossier")+'</section><div class="bb-cards bb-section">'+tile("Bestie Keepsake","View or download your personal literary card.","library-card.html","Open my Keepsake")+tile("My Literary Record","View your reading stats and status key.","society-bookshelf.html","My Bookshelf")+tile("My Treasures","Explore Everglows and collectible rewards.","gilded-vault.html","Open the Vault")+'</div><section class="bb-dossier-adventures bb-dark bb-card bb-section"><div class="bb-dossier-adventure-content"><p class="bb-kicker">'+esc(edition.label)+' Edition</p><h2>Enchanted Quarters</h2><p>Monthly Bingo · Alphabet Rush · Side Quests</p>'+link("activities.html","Enter the Enchanted Quarters")+'</div><div class="bb-dossier-activity-emblems" aria-hidden="true">'+[12,13,14].map(n=>emblem(n)).join("")+'</div></section>'+footer();useAvatar();
    pocketCard();
    if(window.BB_SOCIETY_CONNECT){const connections=document.createElement("section");connections.className="bb-card bb-section";connections.id="society-linked-connections";main.querySelector(".bb-footer").before(connections);await window.BB_SOCIETY_CONNECT.renderConnections(client,user,connections).catch(()=>{connections.innerHTML="<h2>Connected sign-ins</h2><p>Connections are unavailable right now.</p>"});}
    const a=await client.from("campus_announcements").select("title,message,published_at,scheduled_for,created_at").eq("publication_status","published").order("published_at",{ascending:false,nullsFirst:false}).order("created_at",{ascending:false}).limit(15);
    const latest=(a.data||[]).find(x=>(!x.scheduled_for||Date.parse(x.scheduled_for)<=Date.now())&&(!x.published_at||Date.parse(x.published_at)<=Date.now()));
    $("bb-dossier-announcement").innerHTML=a.error?"<p>Announcements are unavailable right now.</p>":latest?"<h3>"+esc(latest.title)+"</h3><p>"+esc(String(latest.message||"").slice(0,230))+(String(latest.message||"").length>230?"…":"")+"</p>":"<p>No new announcements yet, Bestie.</p>";
  }
  async function registry(){
    if(!protectedPage())return;
    main.innerHTML=intro("The Bestie Registry","Discover the other readers who call the Society home.")+'<section class="bb-card"><label for="bb-member-search"><strong>Find a Bestie</strong></label><br><input class="bb-input" id="bb-member-search" type="search" placeholder="Search nickname, favorite book, genres or reading personality"><p id="bb-registry-status" role="status">Loading directory…</p><div class="bb-registry-keepsakes" id="bb-registry"></div><div class="bb-section-head"><button class="bb-btn light" id="bb-registry-prev" disabled>Previous</button><span id="bb-registry-page"></span><button class="bb-btn light" id="bb-registry-next" disabled>Next</button></div></section>'+footer();
    let pageNo=0,rows=[],roleTitles=new Map(),roleSeals=new Map(),renderSeq=0;
    async function fetchMembers(){
      for(let offset=0;;offset+=500){const r=await client.from("profiles").select("id,display_name,favorite_book,reading_personality,favorite_genres").eq("membership_status","approved").order("display_name",{ascending:true}).order("id").range(offset,offset+499);if(r.error){$("bb-registry-status").textContent="The registry is unavailable under the current access policies.";return}rows.push(...(r.data||[]));if((r.data||[]).length<500)break;}
      try{const titles=await client.rpc("society_staff_titles");if(!titles.error)roleTitles=new Map((titles.data||[]).map(x=>[x.user_id,x.label]));const seals=await client.rpc("society_role_seals");if(!seals.error){for(const x of seals.data||[]){if(!roleSeals.has(x.user_id))roleSeals.set(x.user_id,[]);roleSeals.get(x.user_id).push(x)}}}catch{}render();
    }
    function roles(p){return roleSeals.has(p.id)?roleSeals.get(p.id).map(x=>'<span class="bb-role-seal" style="--seal:'+(/^#[0-9a-f]{6}$/i.test(String(x.seal_color))?x.seal_color:"#BD8CB2")+'">✦ '+esc(x.label)+'</span>').join(""):roleTitles.has(p.id)?'<span class="bb-registry-role">'+esc(roleTitles.get(p.id))+'</span>':""}
    async function render(){
      const seq=++renderSeq,q=$("bb-member-search").value.trim().toLowerCase(),visible=rows.filter(x=>[x.display_name,x.favorite_book,x.reading_personality,Array.isArray(x.favorite_genres)?x.favorite_genres.join(" "):x.favorite_genres].filter(Boolean).join(" ").toLowerCase().includes(q));const count=Math.max(1,Math.ceil(visible.length/18));pageNo=Math.min(pageNo,count-1);const page=visible.slice(pageNo*18,pageNo*18+18);$("bb-registry-status").textContent=visible.length+" accessible Besties";$("bb-registry-page").textContent="Page "+(pageNo+1)+" of "+count;$("bb-registry-prev").disabled=pageNo===0;$("bb-registry-next").disabled=pageNo>=count-1;
      if(!page.length){$("bb-registry").innerHTML='<p>No matching Besties.</p>';return}
      $("bb-registry").innerHTML='<p>Opening Bestie Keepsakes…</p>';
      const r=await client.rpc("society_registry_keepsakes",{p_ids:page.map(x=>x.id)});if(seq!==renderSeq)return;
      const found=new Map((r.data||[]).map(x=>[x.id,x.card]));
      $("bb-registry").innerHTML=page.map(p=>{
        const c=found.get(p.id),show=c&&(c.visibility==="public"||p.id===user.id);
        const favorite=p.favorite_book?'<p><b>Favorite book:</b> '+esc(p.favorite_book)+'</p>':'';
        const genres=show&&c.favorite_genres?'<p><b>Favorite genres:</b> '+esc(Array.isArray(c.favorite_genres)?c.favorite_genres.join(", "):c.favorite_genres)+'</p>':'';
        return '<article class="bb-keepsake-card"><img class="bb-keepsake-crest" alt="Society crest" src="assets/society-crest.webp"><span class="bb-keepsake-ribbon">✦ Bestie Keepsake ✦</span><h3>'+esc(p.display_name||"Bestie")+'</h3><div class="bb-keepsake-roles">'+roles(p)+'</div>'+(show?'<p class="bb-keepsake-personality">♡ '+esc(c.reading_personality||"Certified Book Bestie")+'</p><div class="bb-keepsake-stats">'+[[c.total_books,"Shelved"],[c.completed_books,"Finished"],[c.currently_reading,"Reading"]].map(([n,l])=>'<div><strong>'+number(n||0)+'</strong><small>'+l+'</small></div>').join("")+'</div>'+genres+favorite+'<a class="bb-keepsake-link" href="library-card.html?user='+encodeURIComponent(p.id)+'">View keepsake →</a>':'<p>'+ (r.error?"Keepsake unavailable until the database update is installed.":"This Bestie’s keepsake is private or not yet set up.")+'</p>')+'</article>';
      }).join("");
    }
    $("bb-member-search").addEventListener("input",()=>{pageNo=0;render()});$("bb-registry-prev").onclick=()=>{pageNo=Math.max(0,pageNo-1);render()};$("bb-registry-next").onclick=()=>{pageNo++;render()};await fetchMembers();
  }
  function distinction(){
    if(!protectedPage())return;
    const crests=[["The Crowned Order","Monthly Crown winning team"],["The Page Laureates","Highest page count per team"],["The Bingo Enchanted","Monthly Bingo completion"],["Letter Adept","Alphabet Rush round one"],["Letter Virtuoso","Alphabet Rush round two"],["Alphabet Ascendant","Alphabet Rush round three"],["Quest Conqueror","Side Quest completion"],["The Distinguished Order","Quarterly community recognition"]];
    main.innerHTML=intro("The Hall of Distinction","Celebrating the magic our Besties bring to the Society.")+'<div class="bb-cards">'+crests.map(([a,b])=>'<article class="bb-card bb-tile"><span class="bb-tag">✧ Society Crest</span><h3>'+esc(a)+'</h3><p>'+esc(b)+'</p></article>').join("")+'</div><p class="bb-empty bb-section">January begins a new recognition history. Earned crests and recipient displays will appear once the recognition system is activated.</p>'+footer();
  }
  function vault(){
    if(!protectedPage())return;
    const tabs=["Everglow Guide","Permanent Collection","Monthly Treasures","Golden Ticket Booth","My Treasures"];
    const rows=[["Published review",15],["Monthly Bingo completion",75],["Alphabet Rush letter",5],["Monthly Side Quest completion",50],["Monthly Crown winner",150],["Highest pages on team",100]];
    const cards=[["Enchanted Frames","Profile and Keepsake cosmetics."],["Literary Relics","Collectible digital charms and keepsakes."],["Bookshelf Enchantments","Unlockable personal bookshelf backgrounds."],["Mystery Treasures","Optional virtual surprise collectibles."]];
    main.innerHTML=intro("The Gilded Vault","Earn Everglows. Collect a little magic. Make the Society yours.","The Everglow Economy")+'<section class="bb-card" style="margin-bottom:16px"><p class="bb-kicker">Your Everglows</p><h2 id="wallet-summary">Wallet activation pending</h2><p>Everglows are separate from Monthly Crown points and never expire.</p></section><div class="bb-tabs" role="tablist" aria-label="Vault sections">'+tabs.map((t,i)=>'<button type="button" role="tab" aria-selected="'+(i===0)+'" id="vault-tab-'+i+'" data-tab="'+i+'">'+esc(t)+'</button>').join("")+'</div><section id="vault-panel" role="tabpanel" aria-labelledby="vault-tab-0"></section>'+footer();
    function open(i){
      main.querySelectorAll("[data-tab]").forEach(b=>b.setAttribute("aria-selected",String(+b.dataset.tab===i)));$("vault-panel").setAttribute("aria-labelledby","vault-tab-"+i);
      const guide='<div class="bb-bottom-grid"><section class="bb-card"><h2>How to earn Everglows</h2><table class="bb-table"><thead><tr><th>Accomplishment</th><th>Everglows</th></tr></thead><tbody>'+rows.map(([a,n])=>'<tr><td>'+esc(a)+'</td><td>+'+n+'</td></tr>').join("")+'</tbody></table><p>Special events and manual rewards are managed by HQ.</p></section><section class="bb-card"><h2>How the Vault works</h2><p>Everglows cannot be purchased with money or exchanged for cash. Digital rewards are instant when available; giveaway entry limits are set by HQ.</p><p><strong>Physical treasures:</strong> one approved or pending request per month, U.S. shipping only, subject to inventory and staff approval. Your Everglows are reserved while pending; a decline releases the balance and monthly slot.</p><p>Monthly exclusives retire at their listing’s cutoff.</p></section></div>';
      if(i===0){$("vault-panel").innerHTML=guide;return}
      if(i===1){$("vault-panel").innerHTML='<div class="bb-cards">'+cards.map(([a,b])=>'<article class="bb-card bb-tile"><span class="bb-tag">Digital</span><h3>'+esc(a)+'</h3><p>'+esc(b)+'</p></article>').join("")+'</div><p class="bb-empty bb-section">Shop listings will appear after the Royal Treasury is configured. Purchases are not active yet.</p>';}
      if(i===2)$("vault-panel").innerHTML='<section class="bb-card"><h2>Monthly Treasures</h2><p>Exclusive digital and physical collectibles with a monthly redemption window. One pending or approved physical request per calendar month; U.S. shipping only.</p><p class="bb-empty">No published monthly collection yet.</p></section>';
      if(i===3)$("vault-panel").innerHTML='<section class="bb-card"><h2>Golden Ticket Booth</h2><p>Redeem Everglows for entries to special B&B giveaways. Each giveaway will list its own entry limit and closing date.</p><p class="bb-empty">No open giveaways yet.</p></section>';
      if(i===4)$("vault-panel").innerHTML='<section class="bb-card"><h2>My Treasures</h2><p>Owned collectibles, equipped cosmetics, redemption history and transactions will live here when the Treasury is activated.</p></section>';
    }
    main.querySelectorAll("[data-tab]").forEach(b=>b.addEventListener("click",()=>open(+b.dataset.tab)));open(0);loadWallet();
  }
  function council(){
    if(!protectedPage(true))return;
    const cards=[["Council Overview","Open the current operational dashboard.","campus-hq.html#hq-overview","Open dashboard"],["Monthly Editions","Prepare Monthly Editions and activities; edition studio is planned.","campus-hq.html#hq-activities","Activity studio"],["Enchanted Quarters","Manage current and future activity records.","campus-hq.html#hq-activities","Manage activities"],["Monthly Crown","Create seasons, teams, enrollments and review logs.","campus-hq.html#hq-crown","Crown management"],["Membership","Review existing members and maintain their accounts.","campus-hq.html#hq-members","Member management"],["Editorial Desk","Review and moderate shared library reports.","library-review.html","Open Editorial Desk"],["Communications","Manage announcements and Society Notices.","campus-hq.html#hq-communications","Communication studio"],["Staff Permissions","Existing staff access controls remain enforced.","campus-hq.html#hq-staff-management","Staff management"]];
    main.innerHTML=intro("The High Council","Manage your Society from a single, organized workspace.","Authorized staff")+'<div class="bb-cards">'+cards.filter(x=>x[0]!=="Staff Permissions"||staff?.role==="admin").map(x=>tile(...x)).join("")+'<article class="bb-card bb-tile"><span class="bb-tag">Existing calendar retained</span><h3>The Book of Dates</h3><p>Open the existing Campus HQ schedule without copying or replacing your events.</p>'+external("https://bbcampushq.netlify.app/","Open Book of Dates ↗")+'</article><article class="bb-card bb-tile"><span class="bb-tag">Planned activation</span><h3>The Royal Treasury</h3><p>Shop inventory, wallet adjustments and the Redemption Desk will use the new secure currency backend.</p>'+link("gilded-vault.html","Preview the Vault","bb-btn light")+'</article></div><p class="bb-empty bb-section">Existing permissions still govern the linked tools. The integrated calendar and new fulfillment permissions will be activated after their backups and database review are complete.</p>'+footer();
  }
  function restyleLegacy(){
    if(route==="campus-hq.html"){
      const sidebar=document.querySelector(".layout .sidebar");if(!sidebar)return;
      const buttons=[...sidebar.querySelectorAll("[data-section]")];
      const sectionNames={overview:"Council Overview",members:"Membership & Induction",communications:"Society Bulletin & Notices",activities:"Activity Manager",crown:"Crown Administration",honors:"Recognition Archive","exclusive-studio":"Exclusive Studio",polls:"Poll Archive",access:"Event Access","dorm-design":"Dorm Design Archive","dorm-assignments":"Dorm Assignments",commons:"Community Moderation","staff-management":"Legacy Staff Management"};
      sidebar.querySelector("h2").textContent="Council tools";
      const back=document.createElement("a");back.href=to("high-council.html");back.className="nav-btn bb-hq-return";back.textContent="← High Council";sidebar.insertBefore(back,buttons[0]);
      const groups=[["Community",["overview","members","communications"]],["Activities & Crown",["activities","crown"]],["Administration",["staff-management","honors","exclusive-studio","access"]],["Legacy tools",["polls","dorm-design","dorm-assignments","commons"]]];
      for(const [name,keys] of groups){const d=document.createElement("details");d.className="bb-legacy-hq-group";const summary=document.createElement("summary");summary.textContent=name;d.append(summary);for(const key of keys){const b=buttons.find(x=>x.dataset.section===key);if(b){b.textContent=sectionNames[key];d.append(b);}}if([...d.querySelectorAll("button")].some(b=>b.classList.contains("active")))d.open=true;sidebar.append(d);}
      sidebar.querySelectorAll("a:not(.bb-hq-return)").forEach(a=>{if(a.href.includes("library-review"))a.textContent="Editorial Desk";else a.textContent="Society Hall";});
      const sync=()=>{const active=sidebar.querySelector(".nav-btn.active");if(active?.closest("details"))active.closest("details").open=true;};window.addEventListener("hashchange",sync);setTimeout(sync,250);
    }
  }
  async function boot(){initShell();if(!main&&!document.body.classList.contains("society-workspace-embed")){const policies=document.createElement("footer");policies.className="bb-policy-legacy";policies.innerHTML=policyLinks();document.body.append(policies);}await authenticate();restyleLegacy();
    if(restricted()){
      if(limitedLibrary()&&libraryRoutes.includes(route)){if(page==="society-bookshelf")bookshelf();return;}
      if(route!=="index.html"){location.replace(to(limitedLibrary()?"society-bookshelf.html":"index.html"));return;}
      membershipNotice();return;
    }
    const ctx={client,user,profile,staff,main,edition,approved:approved(),isStaff:isStaff(),esc,safeURL,number,link,external,intro,tile,footer,$,to,loadWallet,protectedPage,chicago,teamTint,teamEmblem,crownReading,crownRating,crownReport};window.BB_SOCIETY_CONTEXT=ctx;if(window.BB_SOCIETY_FUNCTIONS?.decorate)window.BB_SOCIETY_FUNCTIONS.decorate(ctx).catch(()=>{});if(route==="activity-alphabet.html"&&page==="legacy"&&window.BB_SOCIETY_FUNCTIONS?.alphabetNav)window.BB_SOCIETY_FUNCTIONS.alphabetNav(ctx).catch(()=>{});if(approved())loadCrownSubmenu().catch(()=>{});if(!main)return;switch(page){case"activity-bingo":case"activity-alphabet":case"activity-side-quest":{const key={"activity-bingo":"reading_bingo","activity-alphabet":"alphabet_rush","activity-side-quest":"side_quest"}[page];if(!window.BB_SOCIETY_ACTIVITIES?.play)throw Error("Activity module failed to load");await window.BB_SOCIETY_ACTIVITIES.play(ctx,key);break;}case"home":await home();break;case"quarters":await quarters();if(window.BB_SOCIETY_FUNCTIONS)await window.BB_SOCIETY_FUNCTIONS.rounds(ctx);break;case"crown":await crown();break;case"crown-society":crownSociety();break;case"society-bookshelf":bookshelf();if(window.BB_SOCIETY_FUNCTIONS)await window.BB_SOCIETY_FUNCTIONS.reviews(ctx);break;case"society-dossier":await dossier();break;case"bestie-registry":await registry();break;case"hall-of-distinction":if(window.BB_SOCIETY_FUNCTIONS)await window.BB_SOCIETY_FUNCTIONS.distinction(ctx);else distinction();break;case"gilded-vault":if(window.BB_SOCIETY_FUNCTIONS)await window.BB_SOCIETY_FUNCTIONS.vault(ctx);else vault();break;case"high-council":if(window.BB_SOCIETY_FUNCTIONS)await window.BB_SOCIETY_FUNCTIONS.council(ctx);else council();break;case"team-chambers":await window.BB_SOCIETY_FUNCTIONS?.team(ctx);break;}}
  boot().catch(error=>{console.error("Society failed to initialize",error);if(main)main.innerHTML=intro("The Society Hall","The Society could not load right now.")+link("login.html","Enter the Society");});
  const loadedChicago=chicago();
  async function checkSocietyClock(){if(!approved()||document.visibilityState!=="visible")return;const now=chicago();if(now.slice(0,7)!==loadedChicago.slice(0,7)&&["home","society-dossier","quarters","crown","team-chambers"].includes(page)){location.reload();return;}if(now!==loadedChicago&&["crown","team-chambers"].includes(page)){location.reload();return;}loadNotices(false).catch(()=>{});
    if(now.slice(-2)==="01"&&["home","quarters"].includes(page)&&["bingo","alphabet","quest"].some(k=>$("bb-progress-"+k)?.closest(".bb-activity")?.querySelector("a")?.getAttribute("aria-disabled")==="true"))loadActivityProgress().catch(()=>{});
    if(["crown","team-chambers"].includes(page)){
      const target=page==="crown"?$("crown-season"):$("team-body");
      if(target&&["upcoming","none"].includes(target.dataset.seasonStatus)){
        const {data}=await client.from("crown_seasons").select("id,status").eq(target.dataset.seasonId?"id":"starts_on",target.dataset.seasonId||edition.start).maybeSingle();
        if(data?.status&&data.status!==target.dataset.seasonStatus){location.reload();return;}
        if(data&&edition.start==="2027-01-01"&&target.dataset.crownRevealed!==undefined){const visible=await client.rpc("society_crown_teams_visible",{p_season:data.id});if(!visible.error&&String(visible.data===true)!==target.dataset.crownRevealed)location.reload();}
      }
    }
  }
  setInterval(()=>checkSocietyClock().catch(()=>{}),30000);document.addEventListener("visibilitychange",()=>checkSocietyClock().catch(()=>{}));
  if(!embedded&&"serviceWorker" in navigator&&window.isSecureContext&&!route.includes("reset-password")&&!route.includes("auth-return"))navigator.serviceWorker.register(to("society-sw.js"),{scope:root.pathname}).catch(error=>console.warn("Books & Besties app service worker unavailable",error?.message));
  if(!embedded){
    const syncOnline=()=>document.body.classList.toggle("society-offline",navigator.onLine===false);
    window.addEventListener("online",()=>{syncOnline();if(approved())loadNotices(false).catch(()=>{})});
    window.addEventListener("offline",syncOnline);syncOnline();
    const offline=document.createElement("div");offline.id="bbs-offline-status";offline.setAttribute("role","status");offline.textContent="You’re offline, Bestie — reconnect to save changes or refresh your Society.";
    document.body.append(offline);
  }
})();
