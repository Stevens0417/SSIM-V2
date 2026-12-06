// Headless browser checks against the dedicated local stack; no production URLs accepted.
const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const path = require('node:path');
const fs = require('node:fs');
const { chromium } = require('playwright');
const base = 'http://127.0.0.1:3000';
const artifacts = path.resolve(__dirname, '../../artifacts/seed-size-removal');
fs.mkdirSync(artifacts, { recursive: true });
async function choose(page, placeholder, value) {
  const input = page.getByPlaceholder(placeholder, { exact: true }).filter({ visible: true }).first();
  await input.fill(value);
  await page.getByText(value, { exact: true }).last().click();
}
(async () => {
  const target = execFileSync('docker', ['exec', 'ssim-size-db', 'psql', '-U', 'postgres', '-d', 'ssim_size_synthetic', '-Atqc', "select current_database() || ':' || frozen::text from ssim_size_audit.release_control"], { encoding: 'utf8' }).trim();
  assert.equal(target, 'ssim_size_synthetic:false', 'Validate migrations and release only the synthetic freeze before browser tests');
  const browser = await chromium.launch({ executablePath: '/usr/bin/chromium', headless: true, args: ['--no-sandbox'] });
  const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = await context.newPage();
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  page.on('response', async response => { if (response.url().includes('/rpc/') && response.status()>=400) console.error('RPC error:', await response.text()); });
  await page.goto(base + '/auth');
  await page.locator('input[type=email]').fill('a@synthetic.example');
  await page.locator('input[type=password]').fill('Synthetic-only-123456!');
  await page.locator('button[type=submit]').click();
  await page.waitForURL(base + '/');
  const routes = ['/orders', '/deliveries', '/returns', '/replants', '/staged-deliveries', '/bayer-shipments', '/on-hand-inventory', '/adjustments'];
  for (const width of [1440, 390]) {
    await page.setViewportSize({ width, height: 1000 });
    for (const route of routes) {
      await page.goto(base + route);
      await page.waitForLoadState('networkidle');
      if (route === '/orders') assert.match(await page.locator('body').innerText(), /Seed size is for printing only and is not saved\./);
      else assert.doesNotMatch(await page.locator('body').innerText(), /seed\s*size/i, `${route} at ${width}`);
      assert.equal(await page.locator('select option[value=AR],select option[value=AR2],select option[value=AF2],select option[value=P26]').count(), 0);
      if (['/orders', '/bayer-shipments', '/on-hand-inventory'].includes(route)) {
        await page.screenshot({ path: path.join(artifacts, route.slice(1) + '-' + width + '.png'), fullPage: true });
      }
    }
  }
  await page.setViewportSize({ width: 1440, height: 1000 });
  // Save an actual corn order through the browser with no obsolete field.
  await page.goto(base + '/orders');
  await page.waitForLoadState('networkidle');
  await choose(page, 'Search customers…', 'Synthetic Customer 301');
  await choose(page, 'Product…', 'Synthetic Product 101');
  await choose(page, 'Treatment…', 'TREAT1');
  await page.locator('tbody input[type=number]').first().fill('3');
  await page.getByRole('button', { name: 'Save Order', exact: true }).click();
  await page.getByText(/Order (?:updated|saved) successfully/i).waitFor().catch(async error=>{console.error(await page.locator('body').innerText());throw error;});
  assert.match(await page.locator('body').innerText(), /Seed size is for printing only and is not saved\./);
  await page.screenshot({ path: path.join(artifacts, 'saved-corn-order.png'), fullPage: true });
  // Save an actual corn delivery through the browser; DB allocation is exercised.
  await page.goto(base + '/deliveries');
  await page.waitForLoadState('networkidle');
  await choose(page, 'Search customers…', 'Synthetic Customer 301');
  await choose(page, 'Select product…', 'Synthetic Product 101');
  // Product selection may resolve the sole treatment automatically.
  const treatmentInput = page.getByPlaceholder('Select treatment…', { exact: true }).filter({ visible: true }).first();
  if (await treatmentInput.isEnabled() && !(await treatmentInput.inputValue())) await choose(page, 'Select treatment…', 'TREAT1');
  await page.locator('tbody input[type=number]').first().fill('3');
  await page.getByRole('button', { name: 'Save Delivery', exact: true }).click();
  await page.getByText(/Saved delivery/i).waitFor();
  await page.screenshot({ path: path.join(artifacts, 'saved-corn-delivery.png'), fullPage: true });
  assert.deepEqual(errors, []);
  console.log('PASS: real Auth sign-in; 8 routes at desktop/mobile; manual corn order and delivery saves; no obsolete controls or browser errors.');
  await browser.close();
})().catch(error => { console.error(error.message); process.exit(1); });
