// Browser/PDF checks use only synthetic fixtures, with the actual component and CSS.
const fs = require('node:fs');
const path = require('node:path');
const Module = require('node:module');
const ts = require('typescript');
const React = require('react');
const { renderToStaticMarkup } = require('react-dom/server');
const { chromium } = require('playwright');
const { execFileSync } = require('node:child_process');
const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
const { fixture } = require('./fixtures.cjs');
const root = path.resolve(__dirname, '../..');
const originalResolve = Module._resolveFilename;
Module._resolveFilename = function (name, ...args) { return originalResolve.call(this, name.startsWith('@/') ? path.join(root, 'src', name.slice(2)) : name, ...args); };
for (const extension of ['.ts', '.tsx']) require.extensions[extension] = (module, file) => module._compile(ts.transpileModule(fs.readFileSync(file, 'utf8'), { compilerOptions: { jsx: ts.JsxEmit.ReactJSX, module: ts.ModuleKind.CommonJS, esModuleInterop: true } }).outputText, file);
require.extensions['.css'] = module => { module.exports = { __esModule: true, default: new Proxy({}, { get: (_, name) => name }) }; };
const View = require(path.join(root, 'src/components/print/OrderPrintView.tsx')).default;
const phase = process.argv[2] || 'after';
if (!['before', 'after'].includes(phase)) throw Error('Use before or after');
const dir = path.resolve(process.env.ORDER_PRINT_ARTIFACTS || path.join(root, 'artifacts/order-print'), phase);
fs.mkdirSync(dir, { recursive: true });
(async () => {
 const browser = await chromium.launch({ executablePath: '/usr/bin/chromium', headless: true, args: ['--no-sandbox'] });
 const page = await browser.newPage({ viewport: { width: 900, height: 1200 } });
 await page.emulateMedia({ media: 'print' });
 const results = {};
 for (const count of [1, 8, 24, 48]) {
  const css = ['src/app/globals.css', 'src/components/print/OrderPrintView.module.css', 'src/app/orders/print/print.module.css'].map(p => fs.readFileSync(path.join(root, p), 'utf8')).join('\n');
  const logo = fs.readFileSync(path.join(root, 'public/assets/logos/dekalb.png')).toString('base64');
  const html = renderToStaticMarkup(React.createElement(View, fixture(count))).replace('src="/assets/logos/dekalb.png"', `src="data:image/png;base64,${logo}"`);
  await page.setContent(`<html><head><style>${css}</style></head><body><div class="overlay">${html}</div></body></html>`);
  await page.locator('img').evaluate(img => img.decode());
  const metrics = await page.evaluate(() => {
   const rect = e => { const r=e.getBoundingClientRect(); return {x:r.x,y:r.y,width:r.width,height:r.height}; };
   return { page:rect(document.querySelector('.page')), header:rect(document.querySelector('.header')), grower:rect(document.querySelector('.sectionGrower')), discounts:rect(document.querySelector('.sectionDiscounts')), comments:rect(document.querySelector('.sectionComments')), signatures:rect(document.querySelector('.sectionSignatures')), items:rect(document.querySelector('.sectionItems,.sectionItemsMulti')), table:rect(document.querySelector('.itemsTable')), footer:rect(document.querySelector('.totalRow')), headers:[...document.querySelectorAll('thead th')].map(e=>e.textContent), clippedCells:[...document.querySelectorAll('.itemsTable th,.itemsTable td')].filter(e=>e.scrollWidth>e.clientWidth+1).map(e=>e.textContent) };
  });
  const pdf = path.join(dir, `${count}-lines.pdf`);
  await page.pdf({ path: pdf, format: 'Letter', printBackground: true, preferCSSPageSize: true, scale: 1 });
  await page.screenshot({ path:path.join(dir, `${count}-lines.png`), fullPage:true });
  const info=execFileSync('pdfinfo',[pdf],{encoding:'utf8'});
  metrics.pdfPages=Number(info.match(/Pages:\s+(\d+)/)[1]);
  const text=execFileSync('pdftotext',['-layout',pdf,'-'],{encoding:'utf8'});
  fs.writeFileSync(path.join(dir,`${count}-lines.txt`),text);
  if(phase==='after') {
   assert.equal(metrics.headers.length,10);
   assert.deepEqual(metrics.clippedCells,[]);
   assert.equal((text.match(/DKC 100-01|DKB 25-17XF Soybean/g)||[]).length,count,'PDF must retain every item');
   for(const title of ['PROGRAM DISCOUNTS','COMMENTS']) assert(text.includes(title));
   if(count<=8) { assert.equal(metrics.pdfPages,1);assert(metrics.footer.y+metrics.footer.height<=metrics.items.y+metrics.items.height+1); }
   if(count===48) assert((text.match(/QUANTITY/g)||[]).length>=2,'Table headers must repeat across print pages');
   if(count<=8) {
    const baseline=JSON.parse(fs.readFileSync(path.join(__dirname,'baseline-layout.json')));
    assert.equal(createHash('sha256').update(fs.readFileSync(path.join(__dirname,'fixtures.cjs'))).digest('hex'),baseline.fixture_sha256,'Keep the baseline fixture unchanged');
    const old=baseline.rectangles[count];
    metrics.unchangedSectionDeltas={};
    for(const name of ['page','items','header','grower','discounts','comments','signatures']) {
     const delta=Math.max(...['x','y','width','height'].map(k=>Math.abs(old[name][k]-metrics[name][k])));
     assert(delta<=1,`${name} moved ${delta}px`);metrics.unchangedSectionDeltas[name]=delta;
    }
   }
  }
  results[count]=metrics;
 }
 fs.writeFileSync(path.join(dir,'measurements.json'),JSON.stringify(results,null,2));
 console.log(JSON.stringify(results,null,2));
 await browser.close();
})().catch(e=>{console.error(e);process.exit(1)});
