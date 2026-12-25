const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require('node:path').join(__dirname,'../js/society-connections.js'),'utf8');

function setup({ flags={discord:true,facebook:false}, profile='approved', membershipMode='suspended', userId='existing-id', identities=['email','discord'], flow=null, error=null }={}){
  const state={ signouts:[], redirects:[], calls:[], storage:new Map(), history:[], lookups:[] };
  if(flow)state.storage.set('bb-oauth-flow',JSON.stringify(flow));
  const client={
    rpc:async()=>({data:membershipMode,error:null}),
    from(table){return {select(){if(table==='society_oauth_options')return Promise.resolve({data:Object.entries(flags).map(([provider,enabled])=>({provider,enabled}))});return {eq(key,id){state.lookups.push([table,key,id]);return {maybeSingle:async()=>({data:profile?{id:userId,membership_status:profile}:null})}}}}}},
    auth:{
      getSession:async()=>({data:{session:{}}}),
      getUser:async()=>({data:{user:{id:userId,identities:identities.map(provider=>({provider}))}}}),
      signOut:async(options)=>{state.signouts.push(options);return {error:null}},
      signInWithOAuth:async(args)=>{state.calls.push(['signin',args]);return {error}},
      linkIdentity:async(args)=>{state.calls.push(['link',args]);return {error}},
    }
  };
  const status={textContent:'',classList:{toggle(){}}};
  const root={innerHTML:'',hidden:true,querySelector(){return status},insertAdjacentHTML(_,html){this.innerHTML+=html},querySelectorAll(selector){const attr=selector.includes('data-link')?'link':'provider';return [...this.innerHTML.matchAll(new RegExp('data-'+attr+'="([^"]+)"','g'))].map(m=>{const b={dataset:{[attr]:m[1]},disabled:false};state.buttons??=[];state.buttons.push(b);return b})}};
  const context={URL,URLSearchParams,window:{BB_CONFIG:{SUPABASE_URL:'https://test.supabase.co',SUPABASE_ANON_KEY:'test'},supabase:{createClient:()=>client}},location:{href:'https://site.test/society-auth-return.html',search:'',hash:'',pathname:'/society-auth-return.html',replace:path=>state.redirects.push(path)},sessionStorage:{getItem:k=>state.storage.get(k),setItem:(k,v)=>state.storage.set(k,v),removeItem:k=>state.storage.delete(k)},history:{replaceState:(...args)=>state.history.push(args)},confirm:()=>true};
  vm.runInNewContext(source,context);
  return {state,root,client,api:context.window.BB_SOCIETY_CONNECT};
}
test('Login, registration and homepage show Discord only when enabled',async()=>{for(const mode of ['signin','signup','home']){const {api,root,state}=setup();await api.renderLogin(root,{mode});assert.match(root.innerHTML,/Discord/);assert.doesNotMatch(root.innerHTML,/Facebook/);assert.match(root.innerHTML,/HQ membership approval/);await state.buttons[0].onclick();assert.equal(state.calls[0][1].provider,'discord');assert.equal(JSON.parse(state.storage.get('bb-oauth-flow')).provider,'discord')}});
test('No inactive provider is displayed',async()=>{const {api,root}=setup({flags:{discord:false,facebook:false}});await api.renderLogin(root);assert.equal(root.hidden,true)});
test('Existing user links Discord with expected account ID',async()=>{const {api,root,state,client}=setup({identities:['email']});await api.renderConnections(client,{id:'existing-id'},root);assert.match(root.innerHTML,/data-link="discord"/);assert.doesNotMatch(root.innerHTML,/Facebook/);await state.buttons[0].onclick();assert.equal(state.calls[0][0],'link');assert.equal(state.calls[0][1].provider,'discord');assert.equal(JSON.parse(state.storage.get('bb-oauth-flow')).expectedUser,'existing-id')});
test('New Discord registration stays pending and does not enter the site',async()=>{const {api,root,state}=setup({profile:'pending',userId:'new-id',identities:['discord'],flow:{mode:'signup',provider:'discord'}});await api.callback(root);assert.match(root.innerHTML,/awaiting High Council approval/);assert.equal(state.signouts.length,1);assert.equal(state.redirects.length,0)});
test('Existing approved member returns to dossier with original ID',async()=>{const {api,root,state}=setup({flow:{mode:'link',provider:'discord',expectedUser:'existing-id'}});await api.callback(root);assert.equal(state.redirects[0],'society-dossier.html');assert.equal(state.lookups[0][2],'existing-id');assert.equal(state.signouts.length,0)});
test('Existing approved member can subsequently sign in with Discord',async()=>{const {api,root,state}=setup({flow:{mode:'signin',provider:'discord'}});await api.callback(root);assert.equal(state.redirects[0],'index.html');assert.equal(state.signouts.length,0)});
test('Mismatched account link is refused without loading member data',async()=>{const {api,root,state}=setup({userId:'different-id',flow:{mode:'link',provider:'discord',expectedUser:'existing-id'}});await api.callback(root);assert.match(root.innerHTML,/did not match/);assert.equal(state.signouts.length,1);assert.equal(state.lookups.length,0);assert.equal(state.redirects.length,0)});
test('Missing, declined or suspended membership never grants entry',async()=>{for(const profile of [null,'declined','suspended']){const {api,root,state}=setup({profile,flow:{mode:'signin',provider:'discord'}});await api.callback(root);assert.equal(state.signouts.length,1);assert.equal(state.redirects.length,0)}});
test('Provider absent from returned account cannot count as a successful link',async()=>{const {api,root,state}=setup({identities:['email'],flow:{mode:'link',provider:'discord',expectedUser:'existing-id'}});await api.callback(root);assert.match(root.innerHTML,/not connected/);assert.equal(state.redirects.length,0);assert.equal(state.signouts.length,0)});
test('Direct callback without an active OAuth request does not enter or sign out existing session',async()=>{const {api,root,state}=setup();await api.callback(root);assert.match(root.innerHTML,/No active social sign-in request/);assert.equal(state.redirects.length,0);assert.equal(state.signouts.length,0)});

test('Paused Discord member signs in only to the personal bookshelf',async()=>{const {api,root,state}=setup({profile:'suspended',membershipMode:'paused',flow:{mode:'signin',provider:'discord'}});await api.callback(root);assert.deepEqual(state.redirects,['society-bookshelf.html']);assert.equal(state.signouts.length,0)});
test('Revoked Discord member sees notice and is signed out',async()=>{const {api,root,state}=setup({profile:'suspended',membershipMode:'revoked',flow:{mode:'signin',provider:'discord'}});await api.callback(root);assert.match(root.innerHTML,/no longer active/);assert.equal(state.signouts.length,1);assert.equal(state.redirects.length,0)});
