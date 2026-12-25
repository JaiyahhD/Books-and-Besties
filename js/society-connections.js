/* Optional OAuth identities. Password login remains enabled; no provider secrets here. */
(() => {
"use strict";
const providers={facebook:"Facebook",discord:"Discord"};
const esc=v=>String(v??"").replace(/[&<>"']/g,x=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[x]));
const dest=()=>new URL("society-auth-return.html",location.href).href;
const scopes=p=>p==="facebook"?"email":"identify email";
function makeClient(){const c=window.BB_CONFIG;if(!window.supabase||!c?.SUPABASE_URL||!c?.SUPABASE_ANON_KEY)throw Error("Sign-in service unavailable.");return window.supabase.createClient(c.SUPABASE_URL,c.SUPABASE_ANON_KEY)}
async function enabled(client){const r=await client.from("society_oauth_options").select("provider,enabled");return r.error?{}:Object.fromEntries((r.data||[]).map(x=>[x.provider,x.enabled===true]))}
function status(el,message,error=false){el.textContent=message;el.classList.toggle("bb-error",error)}
async function signIn(client,provider,el,button,mode="signin"){
 button.disabled=true;try{sessionStorage.setItem("bb-oauth-flow",JSON.stringify({mode,provider}));const r=await client.auth.signInWithOAuth({provider,options:{scopes:scopes(provider),redirectTo:dest()}});if(r.error)throw r.error;}
 catch(err){sessionStorage.removeItem("bb-oauth-flow");status(el,err.message||"This provider is unavailable. You can still use your existing sign-in.",true);button.disabled=false}
}
async function renderLogin(root,{mode="signin",client:existingClient=null}={}){
 if(!root)return;let client;try{client=existingClient||makeClient()}catch{return;}const flags=await enabled(client),signup=mode==="signup",home=mode==="home";
 const available=Object.entries(providers).filter(([p])=>flags[p]===true);
 if(!available.length){root.hidden=true;root.innerHTML="";return}
 root.hidden=false;root.innerHTML='<div class="bb-oauth-divider"><span>'+(signup?"or join with":home?"or enter / join with":"or enter with")+'</span></div><div class="bb-oauth-buttons">'+available.map(([p,label])=>'<button type="button" class="bb-oauth-btn bb-oauth-'+p+'" data-provider="'+p+'"><span aria-hidden="true">'+(p==="facebook"?"f":"✦")+'</span>'+(signup?"Join with ":"Continue with ")+label+'</button>').join("")+'</div><p class="bb-oauth-hint">New Besties still require HQ membership approval. Already a Bestie? Sign in with your original email and connect your provider in Society Dossier first, especially if your provider uses a different email.</p><p class="bb-oauth-status" role="status"></p>';
 if(home||!signup){root.insertAdjacentHTML("beforeend",'<p class="bb-oauth-hint">New accounts: by joining, you agree to the <a href="terms.html">Terms of Service</a> and acknowledge the <a href="privacy.html">Privacy Policy</a>.</p>');}
 root.querySelectorAll("[data-provider]:not([disabled])").forEach(b=>b.onclick=()=>signIn(client,b.dataset.provider,root.querySelector("[role=status]"),b,signup||home?"signup":"signin"));
}
async function renderConnections(client,user,root){
 const [flags,auth]=await Promise.all([enabled(client),client.auth.getUser()]);
 const actual=auth.data?.user;if(!actual||actual.id!==user.id){root.innerHTML="<h2>Connected sign-ins</h2><p>Sign in again to manage your connections.</p>";return}
 const identities=new Set((actual.identities||[]).map(x=>x.provider));
 const available=Object.entries(providers).filter(([p])=>flags[p]===true||identities.has(p));
 root.innerHTML='<div class="bb-section-head"><div><h2>Connected sign-ins</h2><p>Link optional sign-in methods to your existing Bestie account. No new membership or roles are created by linking.</p></div></div>'+ (available.length?'<div class="bb-connection-grid">'+available.map(([p,label])=>'<article class="bb-connection-tile"><span class="bb-oauth-symbol '+p+'">'+(p==="facebook"?"f":"✦")+'</span><div><h3>'+label+'</h3><p>'+(identities.has(p)?(flags[p]?"Connected":"Connected · sign-in currently unavailable"):"Not connected")+'</p></div>'+(identities.has(p)?'<span class="bb-tag">Linked</span>':'<button class="bb-btn light" type="button" data-link="'+p+'">Connect</button>')+'</article>').join("")+'</div>':'<p>No optional sign-ins are currently available.</p>')+'<p class="bb-oauth-hint">Your existing email/password sign-in remains available. A connection is never required for membership.</p><p role="status" class="bb-oauth-status"></p>';
 root.querySelectorAll("[data-link]").forEach(b=>b.onclick=async()=>{
  const p=b.dataset.link;if(!confirm("Connect "+providers[p]+" to your existing Bestie account?"))return;b.disabled=true;
  try{sessionStorage.setItem("bb-oauth-flow",JSON.stringify({mode:"link",provider:p,expectedUser:user.id}));const r=await client.auth.linkIdentity({provider:p,options:{scopes:scopes(p),redirectTo:dest()}});if(r.error)throw r.error}
  catch(err){sessionStorage.removeItem("bb-oauth-flow");status(root.querySelector("[role=status]"),err.message||"Connection failed. Your existing login has not changed.",true);b.disabled=false}
 });
}
async function callback(root){
 const params=new URLSearchParams(location.search),hash=new URLSearchParams(location.hash.slice(1));
 let flow={};try{flow=JSON.parse(sessionStorage.getItem("bb-oauth-flow")||"{}")}catch{}
 const returnPath=flow.mode==="link"?"society-dossier.html":flow.mode==="signup"?"register.html":"login.html";
 const fail=message=>{root.innerHTML='<h1>Society sign-in</h1><p role="alert">'+esc(message)+'</p><a class="bb-btn" href="'+returnPath+'">Return to the Society</a>';sessionStorage.removeItem("bb-oauth-flow");history.replaceState(null,"",location.pathname)};
 try{
  const error=params.get("error_description")||hash.get("error_description")||params.get("error")||hash.get("error");if(error){fail(error);return}
  if(!["signin","signup","link"].includes(flow.mode)||!Object.hasOwn(providers,flow.provider)){fail("No active social sign-in request was found. Please start again from the Society.");return}
  const client=makeClient();let session=await client.auth.getSession();if(!session.data?.session&&params.get("code"))session=await client.auth.exchangeCodeForSession(params.get("code"));
  if(session.error||!session.data?.session)throw session.error||Error("The sign-in did not complete. You may still use your original password login.");
  const u=await client.auth.getUser(),user=u.data?.user;if(u.error||!user)throw u.error||Error("Could not verify your account.");
  if(flow.mode==="link"&&(!flow.expectedUser||flow.expectedUser!==user.id)){await client.auth.signOut({scope:"local"});throw Error("The returned identity did not match your existing account. Please sign in with your original email and contact HQ. No accounts were merged.")}
  if(!(user.identities||[]).some(identity=>identity.provider===flow.provider)){if(flow.mode!=="link")await client.auth.signOut({scope:"local"});throw Error("The requested sign-in was not connected. Please try again from your original account.")}
  const p=await client.from("profiles").select("id,membership_status,display_name").eq("id",user.id).maybeSingle();
  if(p.data?.membership_status==="pending"&&!p.error&&flow.mode!=="link"){
   await client.auth.signOut({scope:"local"});sessionStorage.removeItem("bb-oauth-flow");history.replaceState(null,"",location.pathname);
   root.innerHTML='<h1>Welcome, future Bestie!</h1><p role="status">Your membership request is awaiting High Council approval. Once approved, return and enter using the same connected provider.</p><a class="bb-btn" href="index.html">Back to Society Hall</a>';return;
  }
  if(!p.error&&p.data?.membership_status==="suspended"){
   let mode="suspended";try{const state=await client.rpc("society_my_membership_state");if(!state.error&&state.data)mode=state.data;}catch{}
   if(mode==="paused"){sessionStorage.removeItem("bb-oauth-flow");history.replaceState(null,"",location.pathname);location.replace("society-bookshelf.html");return;}
   await client.auth.signOut({scope:"local"});fail(mode==="revoked"?"Your membership is no longer active. Contact HQ.":"Your membership is currently suspended. Contact HQ.");return;
  }
  if(p.error||!p.data||p.data.membership_status!=="approved"){await client.auth.signOut({scope:"local"});fail(p.data?.membership_status==="suspended"?"Your membership is currently suspended. Contact HQ.":"This sign-in was not linked to an approved Bestie profile. Use your original account to link the provider, or contact HQ if you are new.");return}
  sessionStorage.removeItem("bb-oauth-flow");history.replaceState(null,"",location.pathname);
  location.replace(flow.mode==="link"?"society-dossier.html":"index.html");
 }catch(err){fail(err.message||"Unable to complete sign-in.")}
}
async function renderHQ(c,root){
 const flags=await enabled(c.client),founder=c.staff?.is_founder===true;
 root.innerHTML='<section class="bb-card"><h2>Society Connections</h2><p>Facebook and Discord are optional logins. They do not grant community roles or replace the existing email/password system.</p><div class="bb-connection-grid">'+Object.entries(providers).map(([p,label])=>'<article class="bb-connection-tile"><span class="bb-oauth-symbol '+p+'">'+(p==="facebook"?"f":"✦")+'</span><div><h3>'+label+'</h3><p>'+(flags[p]?"Website sign-in enabled":"Website sign-in disabled")+'</p><a href="'+(p==="facebook"?"https://supabase.com/docs/guides/auth/social-sign-in/auth-facebook":"https://supabase.com/docs/guides/auth/social-sign-in/auth-discord")+'" target="_blank" rel="noopener noreferrer">Provider setup instructions</a></div>'+(founder?'<button class="bb-btn light" data-toggle-provider="'+p+'">'+(flags[p]?"Disable":"Enable")+'</button>':'')+'</article>').join("")+'</div><div class="bb-section"><h3>Before enabling a provider</h3><ol><li>Configure its OAuth application credentials in the existing B&amp;B Supabase Authentication provider settings. Keep secrets out of GitHub.</li><li>Enable manual identity linking in Supabase Auth. Add your production callback URL and the local testing URL to the allowed redirect URLs.</li><li>Test password login and connect one existing HQ account before inviting members to switch.</li></ol><label class="bb-field">Callback URL for this website<input class="bb-input" readonly value="'+esc(new URL("society-auth-return.html",c.to("index.html")).href)+'"></label><p class="bb-oauth-hint">These switches control only website buttons, not the actual Supabase provider configuration. Only the founder can change them.</p><p role="status" id="provider-status"></p></div></section>';
 root.querySelectorAll("[data-toggle-provider]").forEach(b=>b.onclick=async()=>{const p=b.dataset.toggleProvider,next=!flags[p];if(next&&!confirm("Have you configured and tested "+providers[p]+" in the existing Supabase project, including manual linking and callback URLs?"))return;b.disabled=true;const r=await c.client.rpc("society_set_oauth_option",{p_provider:p,p_enabled:next});if(r.error){status(root.querySelector("#provider-status"),r.error.message,true);b.disabled=false}else await renderHQ(c,root)});
}
window.BB_SOCIETY_CONNECT={renderLogin,renderConnections,callback,renderHQ};
})();
