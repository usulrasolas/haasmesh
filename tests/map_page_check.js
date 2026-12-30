// Loads the assembled mesh map page in headless Chromium and reports script errors.
// Usage: node map_page_check.js <path to dotbat.html>   (exit 0 = page built its graph without errors)
const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  const errors = [];
  page.on('pageerror', e => errors.push('pageerror: ' + e.message));
  page.on('console', m => { if (m.type() === 'error') errors.push('console: ' + m.text()); });
  page.on('requestfailed', r => errors.push('failed to load: ' + r.url()));
  await page.goto('file://' + process.argv[2]);
  await page.waitForTimeout(500);
  const state = await page.evaluate(() => ({
    jq: window.jQuery && window.jQuery.fn.jquery,
    springy: typeof window.springy,
    nodes: window.graph ? window.graph.nodes.length : -1,
    edges: window.graph ? window.graph.edges.length : -1,
  }));
  await browser.close();
  console.log(JSON.stringify(state));
  errors.forEach(e => console.log(e));
  process.exit(errors.length === 0 && state.springy === 'object' && state.nodes >= 2 && state.edges >= 1 ? 0 : 1);
})().catch(e => { console.log('could not run the browser: ' + e.message); process.exit(2); });
