// Drives the real monitor_tab.htm in headless Chromium with the node's backend stubbed, once plain and once
// with theme/synth.css and synth.js, and compares what every control sends and shows.
// Usage: node theme_page_check.js <repo>   (exit 0 = all checks passed)
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const repo = process.argv[2], read = f => fs.readFileSync(path.join(repo, f), 'utf8');
const SEP = '/cgi-bin/luci/admin/haas_mesh_tab/webcmd', TOKEN = 'session-token-1';
let bad = 0;
const check = (msg, ok, extra) => { console.log((ok ? 'ok   - ' : 'FAIL - ') + msg + (ok || extra === undefined ? '' : ': ' + JSON.stringify(extra))); if (!ok) bad++; };

// what script/nodeshtml.sh and internethtml.sh print (class is unquoted there for the node lamps)
const row = (n, mesh, ping, tq, cl) => `<tr><th>\n<a href="http://192.168.2.${n}" rel="noopener noreferrer" target="_blank">192.168.2.${n}</a>\n</th><th>\n` +
  [mesh, ping].map(up => up !== false ? `<span class=greendot${up === true ? '' : ` data-ms="${up}"`} onclick="flashNode(${n})"></span>` : `<span class=reddot onclick="removeNode(${n})"></span>`).join('\n</th><th>\n') + `\n</th><th>${tq || 'no data'}</th><th>${cl || 'no data'}</th></tr>\n`;
const table = rows => '<table><tr> <th>Node IP</th> <th>Mesh</th> <th>Ping</th> <th>Link quality</th> <th>Wi-Fi clients</th> </tr>\n' + rows + '</table>\nStatus as of now';
const nodes = table(row(2, true, '4.321') + row(3, true, false) + row(4, false, false));
const cell = (up, ms) => `<th>\n<span class="${up ? 'green' : 'red'}dot"></span>\n &nbsp ${ms} ms\n</th>`;
const inet = (a, b) => '<table><tr> <th>Location</th> <th>Google</th> <th>OpenWRT</th> </tr>\n<tr><th>Pings</th>' + a + b + '</tr></table>';
const internet = '<table><tr> <th>Location</th> <th>Google</th> <th>OpenWRT</th> </tr>\n<tr><th>Pings</th><th><span class="greendot"></span> &nbsp 12.3 ms</th><th><span class="reddot"></span> &nbsp  ms</th></tr></table>';
const HOSTILE = '<img src=x onerror="window.PWNED=1"> output & more';
const answer = cmd => /nodeshtml/.test(cmd) ? nodes : /internethtml/.test(cmd) ? internet : /getapssid/.test(cmd) ? 'MyWifi' : /getmeshname/.test(cmd) ? 'MyMesh'
  : /makebatmap/.test(cmd) ? '<h4><a href="../../../../dotbat.html">Click to view map</a></h4>' : /removenode/.test(cmd) ? '<pre>\nWill remove node 4 \n</pre>' : HOSTILE + ' [' + cmd + ']';

// stand-in for LuCI's page frame and its XHR class (LuCI adds the session token to every post)
const js = css => css ? '<script>' + read('theme/synth.js') + '</scr' + 'ipt>' : '';   // the theme's header loads both files
const head = css => `<!DOCTYPE html><html data-darkmode="true"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">${css ? '<style>' + css + '</style>' : ''}</head>
<body data-page="admin-haas_mesh_tab-tab_from_view"><header><a class="brand" href="/">node</a></header><div id="maincontent" class="container">
<script>function XHR(){} XHR.prototype.post=function(u,d,cb){d=Object.assign({token:'${TOKEN}'},d);
fetch(u,{method:'POST',body:new URLSearchParams(d)}).then(r=>r.text()).then(t=>cb({response:t,responseText:t}));};</script>`;
const page_html = css => read('monitor_tab.htm').replace('<%+header%>', () => head(css)).replace('<%+footer%>', () => '</div>' + js(css) + '</body></html>')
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

// page content without what the theme script adds: it only ever adds .hm-x elements and hm-* classes
const own = (page, id) => page.$eval('#' + id, e => { const c = e.cloneNode(true); c.querySelectorAll('.hm-x').forEach(x => x.remove());
  c.querySelectorAll('[class*="hm-"]').forEach(x => { [...x.classList].filter(k => k.startsWith('hm-')).forEach(k => x.classList.remove(k)); if (!x.className) x.removeAttribute('class'); if (/^--h-/.test(x.getAttribute('style') || '')) x.removeAttribute('style'); }); return c.innerHTML; });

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
  const table = await page.$$eval('#nodes tr', trs => trs.map(t => [t.innerText.split(/\s/)[0], ...[...t.querySelectorAll('[onclick]')].map(s => s.className.split(' ')[0])].join(' ')));
  check(name + ': the node table shows the nodes and lamps the backend reported',
    table.slice(1).join() === '192.168.2.2 greendot greendot,192.168.2.3 greendot reddot,192.168.2.4 reddot reddot', table);
  log.push(await own(page, 'nodes'), await own(page, 'internet'));

  await page.fill('#nodepass', "pa'ss $1"); await page.fill('#appass', 'ap pass'); await page.fill('#meshpass', 'mesh pass');
  for (const [what, sel, cmd, out, as] of controls) {
    const before = sent.length;
    await page.click(sel);                      // a real click: fails if styling covers or hides the control
    const want = answer(cmd);
    let shown = true;
    await page.waitForFunction(([id, w, as]) => { const e = document.getElementById(id); if (as === 'text') return e.textContent === w; const t = document.createElement('div'); t.innerHTML = w; return e.innerHTML === t.innerHTML; },
      [out, want, as], { timeout: 3000 }).catch(() => { shown = false; });
    check(`${name}: ${what} sends its command and shows the answer as ${as}`, shown && sent.length === before + 1 && sent[before].cmd === cmd, sent.slice(before));
    log.push(await own(page, out));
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

// successive refreshes with chosen data; answers are what the scripts would print
async function open(browser, css, opt) {
  const ctx = await browser.newContext(opt || {}), p = await ctx.newPage(), s = { nodes, internet, sent: 0, errors: [] };
  p.on('pageerror', e => s.errors.push(e.message));
  await p.route('**/*', r => { const u = new URL(r.request().url()); if (u.pathname === '/tab') return r.fulfill({ contentType: 'text/html', body: page_html(css) });
    if (u.pathname !== SEP) return r.abort(); s.sent++;
    const cmd = new URLSearchParams(r.request().postData()).get('cmd'); return r.fulfill({ body: /nodeshtml/.test(cmd) ? s.nodes : /internethtml/.test(cmd) ? s.internet : 'x' }); });
  s.load = async (n, i) => { s.nodes = n; s.internet = i; await p.goto('http://node.test/tab'); await p.waitForSelector('#nodes table'); await p.waitForSelector('#internet table'); await p.waitForTimeout(100); };
  s.refresh = async (n, i) => { s.nodes = n; s.internet = i; await p.evaluate(() => { document.querySelectorAll('#nodes table, #internet table').forEach(t => { t.dataset.old = 1; }); myNodes(); });
    await p.waitForFunction(() => !document.querySelector('[data-old]')); await p.waitForTimeout(50); };
  // one lamp: its word (CSS), its text, step class, history, marker; row and column count from 0, headings excluded
  s.lamp = (id, y, x) => p.evaluate(([id, y, x]) => { const th = document.querySelectorAll('#' + id + ' tr')[y + 1].cells[x], l = th.querySelector('.greendot, .reddot, .hm-lamp'), q = c => { const e = th.querySelector(c); return e ? e.textContent : null; };
    return { text: getComputedStyle(l, '::before').content.replace(/[^A-Z]/g, '') + l.textContent, step: [...l.classList].filter(c => c.startsWith('hm-') && c !== 'hm-x').join(), hist: q('.hm-hist'), was: q('.hm-was'),
      changed: th.classList.contains('hm-changed'), row: th.parentNode.classList.contains('hm-row'), anim: l.getAnimations().map(a => { const t = a.effect.getTiming(); return a.animationName + ' ' + t.iterations + ' ' + t.duration; }) }; }, [id, y, x]);
  s.sum = () => p.evaluate(() => { const e = document.querySelector('.hm-sum'); return e ? e.textContent : null; });
  s.p = p; return s;
}

// the light show: every effect against the value it stands for
async function lights(browser, css) {
  const is = (msg, got, want) => check(msg, JSON.stringify(got) === JSON.stringify(want), got);
  const make = tqs => table(tqs.map((q, i) => row(i + 2, q !== null, q === null ? false : String(i ? 60 : 1.5), q === null ? 'no data' : q + ' of 255, direct', q === null ? 'no data' : '4 on 2.4 GHz, 30 on 5 GHz')).join(''));
  const net = inet(cell(true, '30'), cell(false, ''));
  const s = await open(browser, css, { viewport: { width: 1280, height: 900 } }), p = s.p;
  const bar = (y, x, n) => p.evaluate(([y, x, n]) => { const b = document.querySelectorAll('#nodes tr')[y + 1].cells[x].querySelectorAll('.hm-bar')[n || 0]; return b ? [b.querySelectorAll('.hm-on').length, b.children.length] : null; }, [y, x, n]);
  const sky = () => p.evaluate(() => { const r = document.getElementById('haasmon'), n = r.querySelector('h2 .hm-sky'); return [r.classList.contains('hm-alarm'), n.querySelectorAll('.hm-on').length, n.children.length, r.querySelector('h2 .hm-state').textContent]; });
  await s.load(make([255, 128, 16, 1, 0]), net);
  is('light bar: 255 lights all 16 segments, 128 half, 16 and 1 one, 0 none', [await bar(0, 3), await bar(1, 3), await bar(2, 3), await bar(3, 3), await bar(4, 3)], [[16, 16], [8, 16], [1, 16], [1, 16], [0, 16]]);
  is('client bars: one per band, 4 clients and a full 30', [await bar(0, 4, 0), await bar(0, 4, 1)], [[2, 8], [8, 8]]);
  is('banner: all up lights every horizon line, no alarm, and says so', await sky(), [false, 8, 8, 'All 5 nodes up']);
  await s.refresh(make([200, null, 16, 1, 0]), net);
  is('banner: one of five down', await sky(), [true, 6, 8, '1 of 5 nodes down']);
  is('light bar follows the value, and is absent without data', [await bar(0, 3), await bar(1, 3)], [[13, 16], null]);
  check('only the segments that change are animated', await p.evaluate(() => document.querySelectorAll('#nodes tr')[1].cells[3].querySelectorAll('.hm-out').length) === 3);
  await s.refresh(make([null, null, null, null, null]), net); is('banner: all down', await sky(), [true, 0, 8, '5 of 5 nodes down']);
  await s.refresh(make([200, 200, 200, 200, 200]), net); is('banner: recovered', (await sky()).slice(0, 2), [false, 8]);
  is('the meter shows one column per refresh, a down one marked', await p.evaluate(() => [...document.querySelectorAll('#internet .hm-vu')].map(v => [v.children.length, v.querySelectorAll('.hm-c-lost').length])), [[4, 0], [4, 4]]);
  const pulse = y => p.evaluate(y => { const l = document.querySelectorAll('#nodes tr')[y + 1].cells[2].querySelector('.greendot'); return [parseFloat(l.style.getPropertyValue('--h-t')), parseFloat(l.style.getPropertyValue('--h-a'))]; }, y);
  const [a, b] = [await pulse(0), await pulse(1)]; check('a slow ping pulses slower and heavier than a fast one', a[0] >= 2 && b[0] > a[0] && b[1] > a[1] && b[1] <= 1, [a, b]);
  // every running animation: a loop takes at least 1.5 s, and only transform and opacity change
  const anims = () => p.evaluate(() => document.getAnimations().filter(a => a.animationName).map(a => { const t = a.effect.getTiming(), props = new Set(a.effect.getKeyframes().flatMap(k => Object.keys(k))); ['offset', 'easing', 'composite', 'computedOffset'].forEach(k => props.delete(k)); return { n: a.animationName, loop: t.iterations === Infinity, d: t.duration, p: [...props].join() }; }));
  let all = await anims();
  check('full: loops take 1.5 s or more, and everything animates transform or opacity only', all.some(x => x.loop) && all.every(x => (!x.loop || x.d >= 1500) && /^(transform|opacity)$/.test(x.p)), all.filter(x => (x.loop && x.d < 1500) || !/^(transform|opacity)$/.test(x.p)));
  check('full: the sweep runs once when a table lands', await p.evaluate(() => { const t = document.querySelector('#nodes table'); return document.getAnimations().some(a => a.animationName === 'hm-sweep' && a.effect.target === t && a.effect.getTiming().iterations === 1); }));
  const mode = () => p.evaluate(() => [...document.querySelectorAll('.hm-fx button')].map(b => b.textContent + (b.ariaPressed === 'true' ? '*' : '')).join(' '));
  const click = async t => { await p.click(`.hm-fx button:text-is("${t}")`); await p.waitForTimeout(50); };
  is('the switch starts at full', await mode(), 'full* calm off');
  const reqs = s.sent; await click('calm'); await s.refresh(make([100, 200, 200, 200, 200]), net); all = await anims();
  is('calm: nothing loops, flashes or sweeps; bars stay', [await mode(), all.filter(x => x.loop || /flash|sweep/.test(x.n)).length, await bar(0, 3)], ['full calm* off', 0, [6, 16]]);
  await click('off'); await s.refresh(make([255, 200, 200, 200, 200]), net);
  const vis = q => p.evaluate(q => [...document.querySelectorAll(q)].filter(e => e.getClientRects().length).length, q);
  is('off: no animation, bars or meters', [await mode(), (await anims()).length, await vis('.hm-bar, .hm-vu, .hm-sky')], ['full calm off*', 0, 0]);
  const txt = await p.evaluate(() => document.getElementById('nodes').innerText + document.getElementById('internet').innerText + document.querySelector('.hm-sum').textContent);
  check('off: every value is still there as text', ['1.5 ms', '60 ms', '255 of 255, direct', '4 on 2.4 GHz, 30 on 5 GHz', '30 ms', '5 of 5 nodes up'].every(t => txt.includes(t)), txt);
  check('the switch sends nothing to the node', s.sent === reqs + 4);
  await s.load(make([255, 200, 200, 200, 200]), net); is('the position is remembered', await mode(), 'full calm off*');
  await p.evaluate(() => localStorage.setItem('haasmesh-effects', '"><img src=x onerror=window.PWNED=4>')); await s.load(make([255, 200, 200, 200, 200]), net);
  is('a nonsense stored value means full', [await mode(), s.errors], ['full* calm off', []]);
  const q = await open(browser, css, { reducedMotion: 'reduce' }); await q.load(make([255, 200, 200, 200, 200]), net); await q.refresh(make([100, null, 200, 200, 200]), net);
  is('reduced motion turns full into calm, without any animation', await q.p.evaluate(() => [document.getElementById('haasmon').className, document.getAnimations().length, document.querySelector('.hm-fx').textContent.includes('reduced motion')]), ['hm-calm hm-alarm', 0, true]);
}

async function lamps(browser, css) {
  const is = (msg, got, want) => check(msg, JSON.stringify(got) === JSON.stringify(want), got);
  const first = [table(row(1, true, '0.08', 'this node') + row(2, true, '9.9', '200 of 255, direct', '14 on 2.4 GHz') + row(3, true, '49', '120 of 255, via 192.168.2.2', '9 on 2.4 GHz, 20 on 5 GHz') + row(4, true, false) + row(5, true, '20')), inet(cell(true, '12.3'), cell(true, '60.1'))];
  const second = [table(row(1, true, '0.09', 'this node') + row(2, true, '10', '199 of 255, direct', '0 on 2.4 GHz') + row(3, true, '50', '119 of 255, via 192.168.2.2', '30 on 5 GHz') + row(4, true, '7.25') + row(5, false, false)), inet(cell(true, '149.9'), cell(false, '80.0'))];
  let s = await open(browser, css); await s.load(...first);
  const pick = (l, ...k) => k.map(x => l[x]);
  is('a lamp shows its time: under 10 ms is good', pick(await s.lamp('nodes', 1, 2), 'text', 'step'), ['UP 9.9 ms', 'hm-good']);
  is('under 50 ms is fair', pick(await s.lamp('nodes', 2, 2), 'text', 'step'), ['UP 49 ms', 'hm-fair']);
  is('a down lamp has no time', pick(await s.lamp('nodes', 3, 2), 'text', 'step'), ['DOWN', '']);
  is('the mesh lamp has no time to show and stays up/down', pick(await s.lamp('nodes', 1, 1), 'text', 'step'), ['UP', '']);
  is('internet lamps use the time already on the page', pick(await s.lamp('internet', 0, 1), 'text', 'step'), ['UP 12 ms', 'hm-good']);
  is('with their own steps', pick(await s.lamp('internet', 0, 2), 'text', 'step'), ['UP 60 ms', 'hm-fair']);
  is('nothing is marked as changed on the first load', await s.p.$$eval('.hm-changed, .hm-row, .hm-was', e => e.length), 0);
  const g = async (y, x) => pick(await s.lamp('nodes', y, x), 'text', 'step');
  is('link quality from 200 is good, from 120 fair', [await g(1, 3), await g(2, 3)], [['GOOD', 'hm-lamp,hm-good'], ['FAIR', 'hm-lamp,hm-fair']]);
  is('the number stays next to the lamp', await s.p.evaluate(() => document.querySelectorAll('#nodes tr')[3].cells[3].innerText.replace(/\s+/g, ' ').includes('120 of 255, via 192.168.2.2')), true);
  is('clients: under 15 is ok, under 30 busy (both bands added)', [await g(1, 4), await g(2, 4)], [['OK', 'hm-lamp,hm-good'], ['BUSY', 'hm-lamp,hm-fair']]);
  is('nothing reported is a neutral lamp', [await g(3, 3), await g(3, 4)], [['NO DATA', 'hm-lamp,hm-none'], ['NO DATA', 'hm-lamp,hm-none']]);
  is('the node itself has no link lamp', await s.p.evaluate(() => document.querySelectorAll('#nodes tr')[1].cells[3].innerHTML), 'this node');
  check('the summary counts nodes up, worst time and refresh time', /^4 of 5 nodes up \(down: \.4\) \| worst ping 49 ms \(192\.168\.2\.3\) \| last refresh \d\d:\d\d:\d\d$/.test(await s.sum()), await s.sum());
  const before = s.sent; await s.refresh(...second);
  check('the theme sends no request of its own', s.sent === before + 2, s.sent - before);
  let l = await s.lamp('nodes', 1, 2);
  is('crossing a step marks the lamp and its row, and says what it was', pick(l, 'text', 'step', 'changed', 'row', 'was'), ['UP 10 ms', 'hm-fair', true, true, 'was 9.9 ms']);
  check('and flashes it once', l.anim.filter(a => /^hm-flash 1 /.test(a) && Number(a.split(' ')[2]) >= 1000).length === 1, l.anim);
  is('at the upper limit it is poor', pick(await s.lamp('nodes', 2, 2), 'text', 'step', 'changed'), ['UP 50 ms', 'hm-poor', true]);
  is('coming back up is marked', pick(await s.lamp('nodes', 3, 2), 'text', 'changed', 'was'), ['UP 7.3 ms', true, 'was DOWN']);
  is('going down is marked', pick(await s.lamp('nodes', 4, 2), 'text', 'changed', 'was'), ['DOWN', true, 'was 20 ms']);
  is('so is a mesh lamp', pick(await s.lamp('nodes', 4, 1), 'text', 'changed', 'was'), ['DOWN', true, 'was UP']);
  is('link quality and clients are marked the same way', [pick(await s.lamp('nodes', 1, 3), 'text', 'changed', 'was'), pick(await s.lamp('nodes', 2, 3), 'text', 'was'), pick(await s.lamp('nodes', 1, 4), 'text', 'was', 'step'), pick(await s.lamp('nodes', 2, 4), 'text', 'was')],
    [['FAIR', true, 'was 200'], ['POOR', 'was 120'], ['NONE', 'was 14', 'hm-lamp,hm-none'], ['CROWDED', 'was 29']]);
  is('and have a history, a dot for no data', [[...(await s.lamp('nodes', 1, 3)).hist].length, (await s.lamp('nodes', 3, 4)).hist], [2, '\u00b7\u00b7']);
  is('a small difference is not marked', pick(await s.lamp('nodes', 0, 2), 'text', 'changed', 'row', 'was'), ['UP 0.1 ms', false, false, null]);
  is('a red internet lamp with a time means one of its two pings was lost', pick(await s.lamp('internet', 0, 2), 'text', 'changed'), ['DOWN 1 of 2 lost', true]);
  check('the summary follows', /^4 of 5 nodes up \(down: \.5\) \| worst ping 50 ms \(192\.168\.2\.3\) /.test(await s.sum()), await s.sum());
  is('the history has one mark per refresh, a cross for down', [(await s.lamp('nodes', 3, 2)).hist, (await s.lamp('nodes', 4, 1)).hist], ['\u00d7\u2581', '\u2582\u00d7']);
  await s.refresh(...second);
  is('the marks go away with the next refresh', await s.p.$$eval('.hm-changed, .hm-row, .hm-was', e => e.length), 0);
  for (let i = 0; i < 32; i++) await s.refresh(...second);
  is('the history stops at 30', [...(await s.lamp('nodes', 0, 2)).hist].length, 30);
  check('the page says where the history lives', /last 30 refreshes.*cleared on reload/i.test(await s.p.$eval('.hm-note', e => e.textContent)));
  await s.p.evaluate(() => { document.getElementById('nodes').innerHTML = '<pre>Will remove node 4</pre>'; }); await s.p.waitForTimeout(50);
  check('an answer without a table is left alone', await s.p.$eval('#nodes', e => e.innerHTML) === '<pre>Will remove node 4</pre>');
  await s.load(...second); is('a reload clears the history', [...(await s.lamp('nodes', 0, 2)).hist].length, 1);
  is('no script errors', s.errors, []);

  // malformed and hostile data: lamps stay plain, nothing throws, nothing runs
  const evil = ['&lt;img src=x onerror=window.PWNED=1&gt;', '12abc', 'NaN', '-5', '1e3', '1234567', '', '12 ms', '0x10', 'Infinity', '1.2.3'];
  s = await open(browser, css); await s.load(...first);
  const evilRows = evil.map((v, i) => row(i + 2, true, v)).join('') + '<tr><th>192.168.2.18</th></tr><tr></tr><tr><th>&lt;script&gt;window.PWNED=2&lt;/script&gt;</th><th><span class=greendot data-ms="5"></span></th><th><span class=greendot data-ms="5"></span></th></tr>';
  await s.refresh(table(evilRows), inet(cell(true, '&lt;b&gt;9&lt;/b&gt;'), '<th></th>'));
  const plain = []; for (let i = 0; i < evil.length; i++) plain.push(pick(await s.lamp('nodes', i, 2), 'text', 'step').join('/'));
  is('a value that is not a plain number leaves the lamp at UP', [...new Set(plain)], ['UP/']);
  is('the same for the internet lamps', pick(await s.lamp('internet', 0, 1), 'text', 'step'), ['UP', '']);
  const bad = ['256 of 255, direct', '&lt;img src=x onerror=window.PWNED=3&gt;', '-1 of 255, direct', '1e2 of 255, direct', '200', '200 of 255, direct &lt;b&gt;', ''], badc = ['x on 2.4 GHz', '5 on 6 GHz', '1000 on 5 GHz', '3', '3 on 5 GHz;', '&lt;script&gt;', '-3 on 5 GHz'];
  await s.refresh(table(bad.map((v, i) => row(i + 2, true, '1.0', v, badc[i])).join('')), inet('', ''));
  const nd = []; for (let i = 0; i < bad.length; i++) nd.push((await s.lamp('nodes', i, 3)).text, (await s.lamp('nodes', i, 4)).text);
  is('malformed link or client values give NO DATA', [...new Set(nd)], ['NO DATA']);
  await s.refresh(table(evilRows), inet(cell(true, '&lt;b&gt;9&lt;/b&gt;'), '<th></th>'));
  is('a row that is not a node address is ignored', pick(await s.lamp('nodes', evil.length + 2, 2), 'text', 'hist'), ['UP', null]);
  check('the summary counts only node rows', /^11 of 12 nodes up \(down: \.18\) \| worst ping not known \| /.test(await s.sum()), await s.sum());
  await s.refresh('<table></table>', '<table><tr></tr></table>'); await s.refresh('', 'x'.repeat(10) + '<table><tr><th></th></tr></table>'.repeat(2)).catch(() => {});
  is('hostile data lights no bar', await s.p.$$eval('#nodes .hm-bar', e => e.length), 0);
  is('hostile data: no script errors and nothing ran', [s.errors, await s.p.evaluate(() => window.PWNED === undefined)], [[], true]);

  s = await open(browser, css, { reducedMotion: 'reduce', viewport: { width: 390, height: 800 } }); await s.load(...first); for (let i = 0; i < 30; i++) await s.refresh(...(i % 2 ? first : second));
  await s.refresh(...first); await s.refresh(...second); l = await s.lamp('nodes', 4, 2);
  is('reduced motion: no animation, the static marker remains', [await s.p.evaluate(() => document.getAnimations().length), l.changed, l.was], [0, true, 'was 20 ms']);
  const w = await s.p.evaluate(() => document.documentElement.scrollWidth); check('times, markers and history fit a 390 px phone', w <= 390, w);

  await lights(browser, css);
  s = await open(browser, ''); await s.load(...first); await s.refresh(...second);
  is('theme off: no times, markers, history or summary', [await s.p.$$eval('[class*="hm-"]', e => e.length), await s.p.$$eval('#nodes span', e => e.map(x => x.textContent).join(''))], [0, '']);
}

(async () => {
  const browser = await chromium.launch(), css = read('theme/synth.css');
  const off = await drive(browser, '', 'theme off'), on = await drive(browser, css, 'theme on');
  check('theme on and off: identical requests, questions and page contents throughout', off === on);
  await lamps(browser, css);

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
