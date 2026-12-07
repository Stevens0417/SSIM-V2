// Real local Auth/PostgREST workflow checks. No mocked authorization or hosted writes.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {chromium}=require('playwright');
const {createClient}=require('@supabase/supabase-js');
const root=path.resolve(__dirname,'../..');
const dir=path.join(root,'artifacts/customers-account-access');
const base='http://127.0.0.1:3000',api='http://127.0.0.1:55535';
const password='Synthetic-only-123456!';
const checks=[],errors=[];
let blockedExternal=0,customerPosts=0;
async function client(account){
 const sb=createClient(api,'synthetic-local-anon',{auth:{persistSession:false,autoRefreshToken:false}});
 let result=await sb.auth.signInWithPassword({email:account+'@customers.synthetic.test',password});
 if(result.error)result=await sb.auth.signUp({email:account+'@customers.synthetic.test',password});
 assert(!result.error,'Local synthetic Auth failed; credentials omitted');
 assert.equal(result.data.user.role,'authenticated');
 return sb;
}
async function signIn(page,account){
 await page.getByLabel('Email',{exact:true}).fill(account+'@customers.synthetic.test');
 await page.getByLabel('Password',{exact:true}).fill(password);
 await page.locator('button[type=submit]').click();
 await page.getByRole('heading',{name:'Customers',exact:true}).waitFor();
 await page.getByText('Loading customers…',{exact:true}).waitFor({state:'hidden'});
}
async function signOut(page){
 await page.getByRole('button',{name:'Sign Out',exact:true}).filter({visible:true}).click();
 await page.getByLabel('Email',{exact:true}).waitFor();
}
async function fill(page,name,optional=true){
 for(const [label,value] of Object.entries({'Customer Name *':name,'Phone *':'555-0100','Address *':'1 Synthetic Lane','City *':'Testville','Province *':'ON','Postal Code *':'K0A 0A0'}))await page.getByLabel(label,{exact:true}).fill(value);
 if(optional){await page.getByLabel('Farm Name',{exact:true}).fill('Synthetic Farm');await page.getByLabel('TSA Number',{exact:true}).fill('TEST');}
}
async function create(page,name){
 await page.getByRole('button',{name:'+ Add Customer',exact:true}).click();
 await fill(page,name);
 await page.getByRole('button',{name:'Add Customer',exact:true}).click();
 await page.getByText(`Customer "${name}" added.`,{exact:true}).waitFor();
}
async function noForeign(page,foreign){assert(!(await page.locator('body').innerText()).includes(foreign));}
async function mobile(page){
 await page.setViewportSize({width:390,height:844});
 await page.getByRole('button',{name:'Open menu',exact:true}).click();
 assert(await page.getByText('Account',{exact:true}).filter({visible:true}).isVisible());
 await page.getByRole('link',{name:'Customers',exact:true}).click();
 await page.getByRole('heading',{name:'Customers',exact:true}).waitFor();
}
async function observeLeaks(page){
 await page.evaluate(()=>{
  window.__customerLeaks=[];
  const markers=['A Private Farm','A Private Details','OLD ACCOUNT FORM','OLD ACCOUNT SEARCH'];
  new MutationObserver(()=>{
   const text=document.body.innerText+' '+[...document.querySelectorAll('input')].map(e=>e.value).join(' ');
   if(markers.some(marker=>text.includes(marker)))window.__customerLeaks.push(true);
  }).observe(document.body,{subtree:true,childList:true,characterData:true,attributes:true});
 });
}
async function race(page,context,kind){
 let release,seen;
 const gate=new Promise(resolve=>release=resolve),started=new Promise(resolve=>seen=resolve);
 let held=false;
 const pattern='**/rest/v1/customers?*';
 const handler=async route=>{
  if(!held&&route.request().method()===(kind==='read'?'GET':'PATCH')){
   held=true;
   const response=await route.fetch();
   const body=await response.body();
   seen();await gate;
   await route.fulfill({response,body});
  }else await route.continue();
 };
 await context.route(pattern,handler);
 if(kind==='read'){
  await page.reload({waitUntil:'domcontentloaded'});
 }else{
  await page.getByRole('row').filter({hasText:'A Private Farm'}).getByRole('button',{name:'Edit',exact:true}).click();
  await page.getByLabel('City *',{exact:true}).fill('OLD ACCOUNT FORM');
  await page.getByPlaceholder('Search customers…',{exact:true}).fill('OLD ACCOUNT SEARCH');
  await page.getByRole('button',{name:'Save Changes',exact:true}).click();
 }
 await started;
 await signOut(page);
 await observeLeaks(page);
 await signIn(page,'b');
 await page.getByRole('row').filter({hasText:'B Private Farm'}).waitFor();
 release();
 await page.waitForTimeout(250);
 assert.equal((await page.evaluate(()=>window.__customerLeaks)).length,0,'Late A response must never render under B');
 await noForeign(page,'A Private Farm');
 assert.equal(await page.getByLabel('City *',{exact:true}).count(),0);
 assert.equal(await page.getByPlaceholder('Search customers…',{exact:true}).inputValue(),'');
 await context.unroute(pattern,handler);
 checks.push('same-browser account switch with delayed A '+kind+' response');
}
(async()=>{
 fs.mkdirSync(dir,{recursive:true});
 const [sa,sb,sc]=await Promise.all(['a','b','new'].map(client));
 const browser=await chromium.launch({executablePath:'/usr/bin/chromium',headless:true,args:['--no-sandbox']});
 async function session(){
  const context=await browser.newContext({viewport:{width:1440,height:1100}});
  await context.route('**/*',route=>{
   const url=new URL(route.request().url());
   if(!['127.0.0.1','localhost'].includes(url.hostname)){blockedExternal++;return route.abort();}
   if(url.pathname==='/rest/v1/customers'&&route.request().method()==='POST')customerPosts++;
   return route.continue();
  });
  const page=await context.newPage();
  page.on('pageerror',e=>errors.push(e.message));
  page.on('dialog',dialog=>dialog.accept()); // Synthetic local delete confirmations only.
  await page.goto(base+'/customers');
  assert.equal(await page.getByRole('heading',{name:'Customers',exact:true}).count(),0,'Unauthenticated customer data stays hidden');
  return {context,page};
 }
 const A=await session(),B=await session(),N=await session();
 await signIn(A.page,'a');await signIn(B.page,'b');await signIn(N.page,'new');
 await noForeign(A.page,'B Private Farm');await noForeign(B.page,'A Private Farm');
 await A.page.getByPlaceholder('Search customers…',{exact:true}).fill('B Private Farm');
 await A.page.getByText('No customers match your search.',{exact:true}).waitFor();
 await A.page.getByPlaceholder('Search customers…',{exact:true}).fill('');
 checks.push('A/B direct URL and desktop navigation, isolated search; unauthenticated gate');
 await N.page.getByText('No customers yet. Add your first customer above.',{exact:true}).waitFor();
 await N.page.getByRole('button',{name:'+ Add Customer',exact:true}).click();
 const postsBefore=customerPosts;
 await N.page.getByRole('button',{name:'Add Customer',exact:true}).click();
 for(const message of ['Customer name is required','Phone number is required','Address is required','City is required','Province is required','Postal code is required'])assert(await N.page.getByText(message,{exact:true}).isVisible());
 assert.equal(customerPosts,postsBefore,'Invalid form must not submit');
 await fill(N.page,'First Browser Customer');
 await N.page.getByRole('button',{name:'Add Customer',exact:true}).click();
 await N.page.getByText('Customer "First Browser Customer" added.',{exact:true}).waitFor();
 checks.push('new empty account, six field-level required checks before write, first customer');
 await create(A.page,'Browser Shared Farm');await create(B.page,'Browser Shared Farm');
 const ca=(await sa.from('customers').select('*').eq('customer_name','Browser Shared Farm').single()).data;
 const cb=(await sb.from('customers').select('*').eq('customer_name','Browser Shared Farm').single()).data;
 assert(ca&&cb&&ca.id!==cb.id&&ca.user_id!==cb.user_id);
 await A.page.getByRole('button',{name:'+ Add Customer',exact:true}).click();await fill(A.page,'Browser Shared Farm');
 await A.page.getByRole('button',{name:'Add Customer',exact:true}).click();
 await A.page.getByText('Customer name already exists',{exact:true}).waitFor();
 await A.page.getByRole('button',{name:'Cancel',exact:true}).click();
 checks.push('same name succeeds in two accounts; within-account duplicate gives field error');
 await A.page.getByRole('row').filter({hasText:'Browser Shared Farm'}).getByRole('button',{name:'Edit',exact:true}).click();
 await A.page.getByLabel('Farm Name',{exact:true}).fill('  ');await A.page.getByLabel('TSA Number',{exact:true}).fill('');
 await A.page.getByRole('button',{name:'Save Changes',exact:true}).click();
 await A.page.getByText('Customer "Browser Shared Farm" updated.',{exact:true}).waitFor();
 const edited=(await sa.from('customers').select('*').eq('id',ca.id).single()).data;
 assert.equal(edited.farm_name,null);assert.equal(edited.tsa_number,null);assert.equal(edited.user_id,ca.user_id);
 await A.page.getByRole('row').filter({hasText:'A Private Farm'}).getByRole('button',{name:'Delete',exact:true}).click();
 await A.page.getByText('Cannot delete this customer because it has linked business records. Existing history must be retained.',{exact:true}).waitFor();
 await N.page.getByRole('row').filter({hasText:'First Browser Customer'}).getByRole('button',{name:'Delete',exact:true}).click();
 await N.page.getByText('Customer "First Browser Customer" deleted.',{exact:true}).waitFor();
 checks.push('optional clearing persists with correct owner; linked delete blocked; unused delete succeeds');
 for(const action of ['update','delete']){
  const name='Stale Browser '+action;
  await create(N.page,name);
  const gone=(await sc.from('customers').delete().eq('customer_name',name).select('id')).data;
  assert.equal(gone.length,1);
  const row=N.page.getByRole('row').filter({hasText:name});
  if(action==='update'){
   await row.getByRole('button',{name:'Edit',exact:true}).click();
   await N.page.getByRole('button',{name:'Save Changes',exact:true}).click();
  }else await row.getByRole('button',{name:'Delete',exact:true}).click();
  await N.page.getByText('Customer not found or unavailable',{exact:true}).waitFor();
  assert(!(await N.page.locator('body').innerText()).includes(`Customer "${name}" ${action==='update'?'updated':'deleted'}.`));
  if(action==='update')await N.page.getByRole('button',{name:'Cancel',exact:true}).click();
 }
 checks.push('stale-row update/delete show generic unavailable, never false success');
 await A.page.getByRole('link',{name:'Orders',exact:true}).click();
 await A.page.getByRole('button',{name:'+ New Customer',exact:true}).click();
 for(const [placeholder,value] of Object.entries({'Customer name':'Quick-add A Farm','Phone number':'555-0100','Street address':'1 Synthetic Lane','City':'Testville','Province':'ON','Postal code':'K0A 0A0'}))await A.page.getByPlaceholder(placeholder,{exact:true}).fill(value);
 await A.page.getByRole('button',{name:'Save Customer',exact:true}).click();
 await A.page.getByPlaceholder('Search customers…',{exact:true}).waitFor();
 await A.page.waitForFunction(()=>document.querySelector('input[placeholder="Search customers…"]').value==='Quick-add A Farm');
 assert((await sa.from('customers').select('id').eq('customer_name','Quick-add A Farm')).data.length===1);
 assert((await sb.from('customers').select('id').eq('customer_name','Quick-add A Farm')).data.length===0);
 await A.page.getByRole('link',{name:'Customers',exact:true}).click();
 await A.page.getByRole('row').filter({hasText:'Quick-add A Farm'}).waitFor();
 checks.push('Orders quick-add uses owner trigger and appears only in A Customers/selectors');
 for(const [account,foreign] of [[A,'B Private Farm'],[B,'A Private Farm']]){
  await mobile(account.page);await noForeign(account.page,foreign);
  await account.page.screenshot({path:path.join(dir,(account===A?'a':'b')+'-mobile.png'),fullPage:true});
  await account.page.setViewportSize({width:1440,height:1100});
 }
 await A.page.screenshot({path:path.join(dir,'a-desktop.png'),fullPage:true});
 await B.page.screenshot({path:path.join(dir,'b-desktop.png'),fullPage:true});
 checks.push('A/B mobile Account menu and direct Customers page');
 await race(A.page,A.context,'read');
 await signOut(A.page);await signIn(A.page,'a');
 await A.page.getByPlaceholder('Search customers…',{exact:true}).fill('OLD ACCOUNT SEARCH');
 await A.page.getByPlaceholder('Search customers…',{exact:true}).fill('');
 await race(A.page,A.context,'mutation');
 assert.deepEqual(errors,[]);assert.equal(blockedExternal,0);
 fs.writeFileSync(path.join(dir,'browser-results.json'),JSON.stringify({passed:true,authorization:'real GoTrue browser sign-ins and PostgREST RLS',production_requests:0,checks,screenshots:['a-desktop.png','b-desktop.png','a-mobile.png','b-mobile.png']},null,2));
 console.log('PASS:',checks.length,'real local authenticated browser workflow groups; no production requests.');
 await browser.close();
})().catch(error=>{console.error(error);process.exit(1)});
