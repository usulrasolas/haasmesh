// Drives the real monitor_tab.htm in headless Chromium with the node's backend stubbed, once plain and once
// with theme/synth.css, and compares what every control sends and shows.
// Usage: node theme_page_check.js <repo>   (exit 0 = all checks passed)
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const repo = process.argv[2], read = f => fs.readFileSync(path.join(repo, f), 'utf8');
const SEP = '/cgi-bin/luci/admin/haas_mesh_tab/webcmd', TOKEN = 'session-token-1';
let bad = 0;
const check = (msg, ok, extra) => { console.log((ok ? 'ok   - ' : 'FAIL - ') + msg + (ok || extra === undefined ? '' : ': ' + JSON.stringify(extra))); if (!ok) bad++; };

// what script/nodeshtml.sh and internethtml.sh print (class is unquoted there for the node lamps)
const row = (n, mesh, ping) => `<tr><th>\n<a href="http://192.168.2.${n}" rel="noopener noreferrer" target="_blank">192.168.2.${n}</a>\n</th><th>\n` +
  [mesh, ping].map(up => up ? `<span class=greendot onclick="flashNode(${n})"></span>` : `<span class=reddot onclick="removeNode(${n})"></span>`).join('\n</th><th>\n') + '\n</th></tr>\n';
const nodes = '<table><tr> <th>Node IP</th> <th>Mesh</th> <th>Ping</th> </tr>\n' + row(2, true, true) + row(3, true, false) + row(4, false, false) + '</table>\nStatus as of now';
const internet = '<table><tr> <th>Location</th> <th>Google</th> <th>OpenWRT</th> </tr>\n<tr><th>Pings</th><th><span class="greendot"></span> &nbsp 12.3 ms</th><th><span class="reddot"></span> &nbsp  ms</th></tr></table>';
const HOSTILE = '<img src=x onerror="window.PWNED=1"> output & more';
const answer = cmd => /nodeshtml/.test(cmd) ? nodes : /internethtml/.test(cmd) ? internet : /getapssid/.test(cmd) ? 'MyWifi' : /getmeshname/.test(cmd) ? 'MyMesh'
  : /makebatmap/.test(cmd) ? '<h4><a href="../../../../dotbat.html">Click to view map</a></h4>' : /removenode/.test(cmd) ? '<pre>\nWill remove node 4 \n</pre>' : HOSTILE + ' [' + cmd + ']';

// stand-in for LuCI's page frame and its XHR class (LuCI adds the session token to every post)
const head = css => `<!DOCTYPE html><html data-darkmode="true"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">${css ? '<style>' + css + '</style>' : ''}</head>
<body data-page="admin-haas_mesh_tab-tab_from_view"><header><a class="brand" href="/">node</a></header><div id="maincontent" class="container">
<script>function XHR(){} XHR.prototype.post=function(u,d,cb){d=Object.assign({token:'${TOKEN}'},d);
fetch(u,{method:'POST',body:new URLSearchParams(d)}).then(r=>r.text()).then(t=>cb({response:t,responseText:t}));};</script>`;
const page_html = css => read('monitor_tab.htm').replace('<%+header%>', () => head(css)).replace('<%+footer%>', '</div></body></html>')
  .replace(/<%:([^%]*)%>/g, '$1').replace(/<%=luci\.dispatcher\.build_url\([^%]*\)%>/g, SEP);

const btn = h => `[onclick="${h}"]`;
// every control: what is clicked, the command it must send, the element that must show the output, as text or HTML
const controls = [
  ['download test', btn('myDownload()'), '/root/script/speed_download.sh', 'download', 'text'],
  ['speedtest', btn('mySpeedtest()'), '/root/script/speedtest.sh', 'speedtest', 'text'],
  ['bandwidth', btn('myBandwidth()'), '/root/script/speednodes.sh', 'bandwidth', 'text'],
  ['network map', btn('myMap()'), '/root/script/makebatmap.sh', 'map', 'html'],
  ['path trace', btn('myTraceall()'), '/root/script/traceall.sh', 'traceall', 'text'],
  ['routing table', btn('myBatctlo()'), '/root/script/batctlo.sh', 'batctlo', 'text'],
  ['node logs', btn('myLogtails()'), '/root/script/foreachnode.sh "logread|tail" ', 'logtails', 'text'],
  ['root password', btn('changenodepass()'), "/root/script/setpasswds.sh 'pa'\\''ss $1'", 'commandout', 'text'],
  ['Wi-Fi name and password', btn('changeapssidpass()'), "/root/script/bg.sh /root/script/setapssidpw.sh 'MyWifi' 'ap pass'", 'commandout', 'text'],
  ['mesh name and password', btn('changemeshnamepass()'), "/root/script/bg.sh /root/script/setmeshssidpw.sh 'MyMesh' 'mesh pass'", 'commandout', 'text'],
  ['show progress (setup)', btn("showprogress('commandout')"), '/root/script/bg.sh --show', 'commandout', 'text'],
  ['script update', btn('updatehaasmesh()'), '/root/script/bg.sh /root/script/foreachnodeparallel.sh " /root/script/updatehaasmesh.sh " ', 'othercommandout', 'text'],
  ['firmware update', btn('updatefirmware()'), '/root/script/bg.sh /root/script/updateall.sh', 'othercommandout', 'text'],
  ['reboot', btn('rebootnode()'), '/root/script/foreachnodeparallel.sh " /root/script/reboot10s.sh & " ', 'othercommandout', 'text'],
  ['factory reset', btn('factoryreset()'), '/root/script/foreachnodeparallel.sh " /root/script/factoryreset10s.sh & " ', 'othercommandout', 'text'],
  ['show progress (other)', btn("showprogress('othercommandout')"), '/root/script/bg.sh --show', 'othercommandout', 'text'],
  ['flash the LED of node 2', '#nodes ' + btn('flashNode(2)') + ' >> nth=0', '/root/script/flashlednode.sh 2', 'othercommandout', 'text'],
  ['forget node 4', '#nodes ' + btn('removeNode(4)') + ' >> nth=0', '/root/script/removenode.sh 4', 'nodes', 'html'],
];

async function drive(browser, css, name) {
  const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
  const log = [], sent = [], errors = [], stray = [];
  page.on('pageerror', e => errors.push(e.message));
  page.on('dialog', d => { log.push('asks: ' + d.message()); d.accept(); });
  await page.route('**/*', r => {
    const q = r.request(), u = new URL(q.url());
    if (u.pathname === '/tab') return r.fulfill({ contentType: 'text/html', body: page_html(css) });
    if (u.pathname !== SEP) { if (q.resourceType() !== 'image' && u.pathname !== '/favicon.ico') stray.push(q.url()); return r.abort(); }
    const f = new URLSearchParams(q.postData() || ''); const cmd = f.get('cmd');
    sent.push({ method: q.method(), token: f.get('token'), keys: [...f.keys()].sort().join(), cmd });
    return r.fulfill({ contentType: 'text/plain', body: answer(cmd) });
  });
  await page.goto('http://node.test/tab');
  await page.waitForSelector('#nodes table'); await page.waitForSelector('#internet table');
  await page.waitForFunction(() => document.getElementById('meshname').value === 'MyMesh' && document.getElementById('apssid').value === 'MyWifi');
  check(name + ': opening the page asks for the Wi-Fi name, mesh name, internet and node status',
    sent.map(s => s.cmd).sort().join() === ['getapssid', 'getmeshname', 'internethtml', 'nodeshtml'].map(s => `/root/script/${s}.sh`).join(), sent);
  const table = await page.$$eval('#nodes tr', trs => trs.map(t => [t.innerText.split(/\s/)[0], ...[...t.querySelectorAll('span')].map(s => s.className)].join(' ')));
  check(name + ': the node table shows the nodes and lamps the backend reported',
    table.slice(1).join() === '192.168.2.2 greendot greendot,192.168.2.3 greendot reddot,192.168.2.4 reddot reddot', table);
  log.push(await page.$eval('#nodes', e => e.innerHTML), await page.$eval('#internet', e => e.innerHTML));

  await page.fill('#nodepass', "pa'ss $1"); await page.fill('#appass', 'ap pass'); await page.fill('#meshpass', 'mesh pass');
  for (const [what, sel, cmd, out, as] of controls) {
    const before = sent.length;
    await page.click(sel);                      // a real click: fails if styling covers or hides the control
    const want = answer(cmd);
    let shown = true;
    await page.waitForFunction(([id, w, as]) => { const e = document.getElementById(id); if (as === 'text') return e.textContent === w; const t = document.createElement('div'); t.innerHTML = w; return e.innerHTML === t.innerHTML; },
      [out, want, as], { timeout: 3000 }).catch(() => { shown = false; });
    check(`${name}: ${what} sends its command and shows the answer as ${as}`, shown && sent.length === before + 1 && sent[before].cmd === cmd, sent.slice(before));
    log.push(await page.$eval('#' + out, e => e.innerHTML));
  }
  const n = sent.length;
  await page.click('#buttonNodes'); log.push(await page.$eval('#buttonNodes', e => e.value));
  await page.click('#buttonNodes'); await page.waitForSelector('#nodes table'); log.push(await page.$eval('#buttonNodes', e => e.value));
  await page.waitForTimeout(100);
  check(name + ': the refresh button stops, then starts and refreshes at once', log.slice(-2).join() === 'Start refreshing,Stop refreshing' && sent.length === n + 2, [log.slice(-2), sent.length - n]);
  check(name + ': every request is a POST with the session token and one command', sent.every(s => s.method === 'POST' && s.token === TOKEN && s.keys === 'cmd,token'));
  check(name + ': command output never runs as HTML', await page.evaluate(() => window.PWNED === undefined));
  check(name + ': no script errors, nothing loaded from elsewhere', errors.length === 0 && stray.length === 0, [errors, stray]);
  await page.close();
  // the two page-load pairs may arrive in any order
  return JSON.stringify({ first: sent.slice(0, 4).map(s => s.cmd).sort(), rest: sent.slice(4, n), log });
}

(async () => {
  const browser = await chromium.launch(), css = read('theme/synth.css');
  const off = await drive(browser, '', 'theme off'), on = await drive(browser, css, 'theme on');
  check('theme on and off: identical requests, questions and page contents throughout', off === on);

  const ctx = await browser.newContext({ reducedMotion: 'reduce', viewport: { width: 390, height: 800 } });
  const p = await ctx.newPage();
  await p.route('**/*', r => { const u = new URL(r.request().url()); return u.pathname === '/tab' ? r.fulfill({ contentType: 'text/html', body: page_html(css) })
    : u.pathname === SEP ? r.fulfill({ body: answer(new URLSearchParams(r.request().postData()).get('cmd')) }) : r.abort(); });
  await p.goto('http://node.test/tab'); await p.waitForSelector('#nodes table');
  const lamp = c => p.$eval('#nodes .' + c, e => getComputedStyle(e, '::before').content);
  check('lamps carry words, not only colour', /UP/.test(await lamp('greendot')) && /DOWN/.test(await lamp('reddot')));
  check('nothing moves when reduced motion is asked for', await p.evaluate(() => document.getAnimations().length) === 0);
  const w = await p.evaluate(() => document.documentElement.scrollWidth);
  check('the page fits a 390 px wide phone', w <= 390, w);
  await browser.close();
  process.exit(bad ? 1 : 0);
})().catch(e => { console.log('could not run the browser: ' + e.message); process.exit(2); });
