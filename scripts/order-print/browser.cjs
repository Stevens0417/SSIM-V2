// Controlled local UI integration. Fake Auth/catalog/RPC replies only; no database.
const assert = require('node:assert/strict');
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('playwright');
const base = 'http://127.0.0.1:3000';
const dir = path.resolve(process.env.ORDER_PRINT_ARTIFACTS || path.join(__dirname,'../../artifacts/order-print'));
fs.mkdirSync(dir,{recursive:true});
const uid='00000000-0000-4000-8000-000000000001', cid='00000000-0000-4000-8000-000000000002';
const p1='00000000-0000-4000-8000-000000000011',p2='00000000-0000-4000-8000-000000000012',p3='00000000-0000-4000-8000-000000000013';
const t1='00000000-0000-4000-8000-000000000021',t2='00000000-0000-4000-8000-000000000022';
const o1='00000000-0000-4000-8000-000000000031',o2='00000000-0000-4000-8000-000000000032';
const iid='00000000-0000-4000-8000-000000000041';
const user={id:uid,aud:'authenticated',role:'authenticated',email:'grower@synthetic.example',app_metadata:{provider:'email'},user_metadata:{},created_at:'2026-12-01T00:00:00Z'};
const enc=x=>Buffer.from(JSON.stringify(x)).toString('base64url');
const token=enc({alg:'HS256',typ:'JWT'})+'.'+enc({sub:uid,aud:'authenticated',role:'authenticated',exp:Math.floor(Date.now()/1000)+36000})+'.synthetic-test-signature';
const customer={id:cid,customer_name:'Synthetic Grower',farm_name:'Print Validation Farm',phone_number:'555-0100',address:'1 Test Lane',city:'Testville',province:'ON',postal_code:'K0A 0A0',tsa_number:'SYNTHETIC'};
const pricing=[{season_year:2027,product_id:p1,product_name:'DKC 100-01',crop:'corn',chu:3025,seed_trait:'Corn Test Trait',treatment_id:t1,treatment_name:'FUNGICIDE',retail_price:433,break_even_price:300},{season_year:2027,product_id:p2,product_name:'DKB 25-17XF Soybean',crop:'soybean',chu:'2800',seed_trait:'Roundup Ready 2 Xtend',treatment_id:t2,treatment_name:'FUNGICIDE OPTIMIZE',retail_price:555,break_even_price:400}];
const saved={id:iid,order_id:o1,product_id:p3,treatment_id:t1,package_type:'bag',units:500,retail_price_per_unit:433,tote_bulk_discount_per_unit:0,line_subtotal_before_discounts:216500,brand_grower_discount_amount:21650,tote_bulk_discount_amount:0,line_total_after_discounts_before_early_pay:194850,early_pay_discount_amount:15566.35,line_total_after_all_discounts:179283.65,break_even_price_per_unit:300,profit_per_unit:89.7,total_profit:44850};
const rows=[{...saved,order_item_id:iid,order_date:'2026-12-05',customer_id:cid,customer_name:customer.customer_name,product_name:'Historical Soybean',treatment_name:'Saved Treatment',notes:'Historical fixture',brand_grower_pct:10,early_pay_pct:8,line_total_profit:44850},{...saved,order_item_id:'00000000-0000-4000-8000-000000000042',order_id:o2,product_id:p1,product_name:'DKC 100-01',customer_name:customer.customer_name,order_date:'2026-12-05',treatment_name:'FUNGICIDE',notes:'Current fixture',brand_grower_pct:10,early_pay_pct:8,line_total_profit:44850}];
const writes=[],metadataRequests=[];
let releaseLogo, firstPrint=true;
const logoGate=new Promise(resolve=>{releaseLogo=resolve});
let metadataDelay=0,metadataFail=false;
const server=http.createServer(async(req,res)=>{
 res.setHeader('Access-Control-Allow-Origin','*');res.setHeader('Access-Control-Allow-Headers','*');res.setHeader('Access-Control-Allow-Methods','GET,POST,OPTIONS');res.setHeader('Content-Type','application/json');
 if(req.method==='OPTIONS'){res.end('{}');return;}
 const url=new URL(req.url,'http://127.0.0.1:55435');let data;
 if(url.pathname==='/auth/v1/token')data={access_token:token,refresh_token:'synthetic-refresh',expires_in:36000,token_type:'bearer',user};
 else if(url.pathname==='/auth/v1/user')data=user;
 else if(url.pathname==='/rest/v1/customers')data=[customer];
 else if(url.pathname==='/rest/v1/v_pricing_seasons')data=[{season_year:2027}];
 else if(url.pathname==='/rest/v1/v_pricing_options')data=pricing;
 else if(url.pathname==='/rest/v1/v_order_items_this_season')data=rows;
 else if(url.pathname==='/rest/v1/orders')data={id:url.searchParams.get('id')?.slice(3)||o1,order_date:'2026-12-05',customer_id:cid,season_year:2027,brand_grower_pct:10,early_pay_pct:8,notes:'Historical fixture'};
 else if(url.pathname==='/rest/v1/order_items')data=[{...saved,order_id:url.searchParams.get('order_id')?.slice(3)||o1,product_id:url.searchParams.get('order_id')==='eq.'+o2?p1:p3}];
 else if(url.pathname==='/rest/v1/products'){
  metadataRequests.push(url.searchParams.get('id'));
  await new Promise(resolve=>setTimeout(resolve,metadataDelay));
  if(metadataFail){res.statusCode=500;data={message:'Synthetic metadata failure'};}
  else data=[{id:p3,product_name:'Historical Soybean',chu:2650,seed_trait:'Legacy Product Trait',retail_price:999}];
 } else if(url.pathname==='/rest/v1/rpc/ssim_write_v1'){
  let body='';for await(const chunk of req)body+=chunk;writes.push(JSON.parse(body));data={id:o1};
 } else data=[];
 res.end(JSON.stringify(data));
});
async function choose(page,placeholder,text){const inputs=await page.getByPlaceholder(placeholder,{exact:true}).filter({visible:true}).all();let target=inputs[0];for(const input of inputs)if(!(await input.inputValue()))target=input;await target.fill(text);await page.getByText(text,{exact:true}).filter({visible:true}).last().click();}
async function print(page){
 const popupPromise=page.waitForEvent('popup');
 await page.getByRole('button',{name:'Print',exact:true}).click();
 const popup=await popupPromise;
 await popup.waitForSelector('table');
 if(firstPrint){
  await popup.evaluate(async()=>{
   const font=new FontFace('PrintReadinessProbe','url(/__print-readiness-font.ttf)');
   document.fonts.add(font);
   void document.fonts.load('9px PrintReadinessProbe');
   await font.load();
  });
  await popup.waitForTimeout(450); // The old automatic timer must not print while the logo is held.
  assert.equal(await popup.evaluate(()=>window.__printCalls),0);
  assert(await popup.getByRole('button',{name:'Print',exact:true}).isDisabled());
  firstPrint=false;releaseLogo();
 }
 await popup.waitForSelector('[data-print-layout-ready="true"]');
 await popup.waitForFunction(()=>window.__printCalls===1);
 await popup.getByRole('button',{name:'Print',exact:true}).click();
 assert.equal(await popup.evaluate(()=>window.__printCalls),2);
 for(const snapshot of await popup.evaluate(()=>window.__printSnapshots)){
  assert(snapshot.ready && snapshot.imagesReady && snapshot.fontsReady,'Both print paths must wait for layout, fonts and images');
  assert(snapshot.gap>=0 && snapshot.gap<=2,'Both print paths use the settled grid');
 }
 return popup;
}
async function edit(page,product){await page.getByRole('button',{name:'This Season Order Items',exact:true}).click();await page.getByRole('row').filter({hasText:product}).getByRole('button',{name:'Edit',exact:true}).click();await page.getByRole('heading',{name:'Edit Order',exact:true}).waitFor();}
(async()=>{
 await new Promise(resolve=>server.listen(55435,'127.0.0.1',resolve));
 const browser=await chromium.launch({executablePath:'/usr/bin/chromium',headless:true,args:['--no-sandbox']});
 const context=await browser.newContext({viewport:{width:1440,height:1000}});
 await context.route('**/*',route=>{const u=new URL(route.request().url());return ['127.0.0.1','localhost'].includes(u.hostname)?route.continue():route.abort();});
 await context.route('**/assets/logos/dekalb.png',async route=>{await logoGate;await route.continue()});
 await context.route('**/__print-readiness-font.ttf',async route=>{
  await new Promise(resolve=>setTimeout(resolve,80));
  await route.fulfill({contentType:'font/ttf',body:fs.readFileSync('/usr/share/fonts/truetype/open-sans/OpenSans-Regular.ttf')});
 });
 await context.addInitScript(()=>{
  window.__printCalls=0;window.__printSnapshots=[];
  window.print=()=>{
   window.dispatchEvent(new Event('beforeprint'));
   const page=document.querySelector('[data-print-layout-ready]');
   const footer=document.querySelector('tbody tr:last-child').getBoundingClientRect();
   const section=document.querySelector('table').parentElement.getBoundingClientRect();
   window.__printSnapshots.push({ready:page.dataset.printLayoutReady==='true',imagesReady:[...page.querySelectorAll('img')].every(img=>img.complete&&img.naturalWidth>0),fontsReady:document.fonts.status==='loaded',gap:section.bottom-footer.bottom});
   window.__printCalls++;
  };
 });
 const page=await context.newPage(),errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto(base+'/auth?redirectTo=/orders');await page.getByLabel('Email',{exact:true}).fill(user.email);await page.getByLabel('Password',{exact:true}).fill('Synthetic-only-123!');await page.locator('button[type=submit]').click();await page.waitForURL(base+'/orders');
 await choose(page,'Search customers…',customer.customer_name);await choose(page,'Product…','DKC 100-01');await choose(page,'Treatment…','FUNGICIDE');await page.locator('tbody input[type=number]').fill('500');
 let size=page.getByLabel('Seed Size, line 1',{exact:true});await size.fill('AR2');
 let popup=await print(page);assert.equal(writes.length,0,'Print before save must not write');assert.match(await popup.locator('table').innerText(),/AR2/);await popup.close();
 await page.getByRole('button',{name:'Save Order',exact:true}).click();await page.getByText('Order updated successfully.').waitFor();assert.equal(await size.inputValue(),'AR2');
 await size.fill('AF2');await page.getByRole('button',{name:'Update Order',exact:true}).click();await page.getByRole('button',{name:'Update Order',exact:true}).waitFor();
 await size.fill('AR2');await page.getByRole('button',{name:'Update Order',exact:true}).click();await page.getByRole('button',{name:'Update Order',exact:true}).waitFor();
 assert.deepEqual(writes[1].p_payload,writes[2].p_payload,'Only size changed; payload/fingerprint must be identical');
 assert(!JSON.stringify(writes).match(/printSeedSize|seed_size|AR2|AF2|seed_trait|chu/));
 await page.getByRole('button',{name:'+ Add Row',exact:true}).click();await choose(page,'Product…','DKB 25-17XF Soybean');await choose(page,'Treatment…','FUNGICIDE OPTIMIZE');
 await page.getByLabel('Seed Size, line 2',{exact:true}).fill('Medium round AR2');
 await page.getByTitle('Remove row',{exact:true}).first().click();assert.equal(await page.getByLabel('Seed Size, line 1',{exact:true}).inputValue(),'Medium round AR2');
 await choose(page,'Product…','DKC 100-01');assert.equal(await page.getByLabel('Seed Size, line 1',{exact:true}).inputValue(),'');
 await page.getByLabel('Seed Size, line 1',{exact:true}).fill('Keep through package change');await page.locator('tbody select').selectOption('tote');assert.equal(await page.getByLabel('Seed Size, line 1',{exact:true}).inputValue(),'Keep through package change');
 await page.getByRole('button',{name:'New Order',exact:true}).click();assert.equal(await page.getByLabel('Seed Size, line 1',{exact:true}).inputValue(),'');
 await page.setViewportSize({width:390,height:844});await choose(page,'Search customers…',customer.customer_name);await choose(page,'Product…','DKB 25-17XF Soybean');await choose(page,'Treatment…','FUNGICIDE OPTIMIZE');await page.getByLabel('Units',{exact:true}).fill('3');await page.getByLabel('Seed Size',{exact:true}).fill('Mobile AR2');popup=await print(page);assert.match(await popup.locator('table').innerText(),/Mobile AR2/);assert.match(await popup.locator('table').innerText(),/2,800/);await popup.close();await page.evaluate(()=>window.scrollTo(0,0));await page.screenshot({path:path.join(dir,'mobile-entry.png'),fullPage:true});
 await page.setViewportSize({width:1440,height:1000});metadataDelay=300;await edit(page,'Historical Soybean');assert.equal(await page.getByLabel('Seed Size, line 1',{exact:true}).inputValue(),'');await page.getByRole('button',{name:'Print',exact:true}).waitFor({state:'visible'});await page.waitForFunction(()=>[...document.querySelectorAll('button')].some(b=>b.textContent==='Print'&&!b.disabled));
 await page.getByLabel('Seed Size, line 1',{exact:true}).fill('Historical AR2');popup=await print(page);const txt=await popup.locator('table').innerText();assert.match(txt,/2,650/);assert.match(txt,/Legacy Product Trait/);assert.match(txt,/\$433.00/);assert(!txt.includes('$999.00'));assert.match(txt,/\$216,500.00/);assert.match(txt,/\$358.57/);assert.match(await popup.locator('body').innerText(),/\$179,283.65/);await popup.emulateMedia({media:'print'});await popup.pdf({path:path.join(dir,'saved-order-print.pdf'),format:'Letter',printBackground:true,preferCSSPageSize:true});await popup.screenshot({path:path.join(dir,'saved-order-print.png'),fullPage:true});await popup.close();
 await page.getByRole('button',{name:'Update Order',exact:true}).click();await page.getByRole('button',{name:'Update Order',exact:true}).waitFor();assert.equal(writes.at(-1).p_payload.items[0].line_total_after_all_discounts,179283.65);assert.equal(writes.at(-1).p_payload.items[0].id,iid);assert.equal(await page.getByLabel('Seed Size, line 1',{exact:true}).inputValue(),'Historical AR2');
 await edit(page,'Historical Soybean');assert.equal(await page.getByLabel('Seed Size, line 1',{exact:true}).inputValue(),'');
 // Delayed old-product metadata must not leak into the newly loaded product.
 await page.getByRole('button',{name:'New Order',exact:true}).click();metadataDelay=800;await edit(page,'Historical Soybean');await edit(page,'DKC 100-01');await page.waitForTimeout(1000);popup=await print(page);assert.match(await popup.locator('table').innerText(),/3,025/);assert(!(await popup.locator('table').innerText()).includes('Legacy Product Trait'));await popup.close();
 await page.getByRole('button',{name:'New Order',exact:true}).click();metadataFail=true;metadataDelay=0;await edit(page,'Historical Soybean');await page.getByRole('button',{name:'Retry print metadata',exact:true}).waitFor();assert(await page.getByRole('button',{name:'Print',exact:true}).isDisabled());metadataFail=false;await page.getByRole('button',{name:'Retry print metadata',exact:true}).click();await page.waitForFunction(()=>[...document.querySelectorAll('button')].some(b=>b.textContent==='Print'&&!b.disabled));
 assert(metadataRequests.length>0);assert.deepEqual(errors,[]);fs.writeFileSync(path.join(dir,'ui-results.json'),JSON.stringify({passed:true,controlled_auth_and_rpc:true,production_requests:0,rpc_calls:writes.length,metadata_batch_reads:metadataRequests.length,tests:['print-before-save','auto-and-manual-print','size-survives-save','identical-outbound-update-payloads','stable-row-after-removal','product-reset','package-retention','new-form-reset','mobile-input-and-print','saved-order-blank-size','catalog-fallback','historical-price-and-financial-preservation','metadata-race','metadata-error-and-retry'],database_objects_changed:0,business_rows_changed:0},null,2));
 console.log('PASS: controlled local order UI, desktop/mobile, print-before-save, save/update RPC capture, fallback/race and automatic/manual print.');await browser.close();server.close();
})().catch(e=>{console.error(e);server.close();process.exit(1)});
