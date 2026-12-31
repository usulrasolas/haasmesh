// Rebuilds the preview: node docs/theme-preview/make.js   (needs Playwright for the pictures)
// index.html = the real monitor_tab.htm + theme/synth.css and synth.js + invented sample answers instead of a node.
// The page frame is a small stand-in for LuCI's, not a copy of it.
const fs = require('fs'), path = require('path');
const here = __dirname, repo = path.join(here, '../..'), read = f => fs.readFileSync(path.join(repo, f), 'utf8');
const frame = `:root{--font-sans:Helvetica,Arial,sans-serif}*,*::before,*::after{margin:0;padding:0;border:0;box-sizing:border-box}
body{font:13px/18px var(--font-sans);color:var(--text-color-high);padding:5px}table{border-collapse:collapse}
header{display:flex;flex-wrap:wrap;gap:4px 18px;align-items:center;padding:8px 12px;margin-bottom:12px}header .brand{font-size:20px}header a{text-decoration:none}
.container{max-width:1180px;margin:auto}input{display:inline-block;width:210px;padding:4px}input[type=button]{width:auto;cursor:pointer}pre{white-space:pre-wrap;word-wrap:break-word}
#sample{position:sticky;top:0;z-index:9;padding:6px;text-align:center;font:bold 14px/1.4 monospace;color:#130826;background:#ffe15a}`;
// ---- sample data, invented
const rooms = ['hub', 'kitchen', 'study', 'hall', 'attic', 'cellar', 'den', 'porch', 'barn', 'loft', 'shed', 'garage', 'garden', 'studio', 'gate'];
// answers of refresh number i, in the form script/nodeshtml.sh and internethtml.sh print
const nodesAt = String(function (i) {
  var none = 'no data', out = '<table><tr> <th>Node IP</th> <th>Mesh</th> <th>Ping</th> <th>Link quality</th> <th>Wi-Fi clients</th> </tr>';
  for (var n = 1; n <= 15; n++) {
    var far = n === 9 || n === 11 || n === 12, wob = (i * 7 + n * 5) % 6, up = !(n === 11 && i % 9 > 6), ping = up && !(n === 14 && i % 11 === 5);
    var ms = n === 1 ? 0.1 : far ? 14 + wob * 3 : 0.6 + wob * 0.4; if (n === 12) ms = i % 12 > 8 ? 88 + wob : 31 + wob; if (n === 6 && i === 19) ms = 13.4;
    var lamp = function (on, t) { return on ? '<span class=greendot' + t + ' onclick="flashNode(' + n + ')"></span>' : '<span class=reddot onclick="removeNode(' + n + ')"></span>'; };
    var tq = n === 1 ? 'this node' : !up ? none : n === 12 ? (104 + wob) + ' of 255, via 192.168.2.9' : far ? (168 + wob * 4) + ' of 255, direct' : (250 + wob % 6) + ' of 255, direct';
    var cl = n === 1 || n === 15 || !ping ? none : (n === 13 ? 0 : (n * 3) % 7) + ' on 2.4 GHz, ' + (n === 4 ? 17 : n === 13 ? 0 : (n * 5) % 9) + ' on 5 GHz';
    out += '<tr><th>' + (n === 1 ? '192.168.2.1' : '<a href="#">192.168.2.' + n + '</a>') + '</th><th>' + lamp(up, '') + '</th><th>' + lamp(ping, ' data-ms="' + ms.toFixed(3) + '"') + '</th><th>' + tq + '</th><th>' + cl + '</th></tr>';
  }
  return out + '</table>Status as of (sample), script code version 1.01, firmware built on 202601010000<br>Click on a red mesh or ping dot to remove the node from the list.<br>Click on a green mesh or ping dot to flash the LED on that node.<br><a href="#">Failed pings history: 3 failed pings</a>';
});
const inetAt = String(function (i) { var w = (i * 5) % 7; return '<table><tr> <th>Location</th> <th>Google</th> <th>OpenWRT</th> </tr><tr><th>Pings</th><th><span class="greendot"></span> &nbsp ' + (11.8 + w) + ' ms</th><th><span class="greendot"></span> &nbsp ' + (i % 8 > 5 ? 170 : 92.5 + w) + ' ms</th></tr></table>'; });
const trace = rooms.slice(1).map((r, i) => `192.168.2.${i + 2} (${r})  1 hop`).join('\n');
const sample = [['getapssid', 'SampleWifi'], ['getmeshname', 'SampleMesh'], ['makebatmap', '<h4><a href="#">Click to view map</a></h4>'],
  ['traceall', trace], ['', 'Sample output. On a node this is what the command printed.']];
const top = `<!DOCTYPE html>
<html lang="en" data-darkmode="true"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>HaasMesh monitor - SAMPLE DATA</title>
<style>${frame}</style>
<style>
${read('theme/synth.css')}</style></head><body><div id="sample">SAMPLE DATA - preview only</div>
<header><a class="brand" href="#">SampleNode</a><a href="#">Status</a><a href="#">System</a><a href="#">Network</a><a href="#">HaasMesh</a></header><div id="maincontent" class="container">
<script>/* stands in for the node: answers every command from this list */
var SAMPLE=${JSON.stringify(sample).replace(/</g, '\\u003c')};
var nodesAt=${nodesAt},inetAt=${inetAt},N=0,I=0;
function XHR(){} XHR.prototype.post=function(u,d,cb){var a=d.cmd.indexOf('nodeshtml')>-1?nodesAt(N++):d.cmd.indexOf('internethtml')>-1?inetAt(I++):SAMPLE.find(function(s){return d.cmd.indexOf(s[0])>-1})[1];setTimeout(function(){cb({response:a})},0)};
</script>
`;
const html = read('monitor_tab.htm').replace('<%+header%>', () => top).replace('<%+footer%>', () => `</div>
<script>
${read('theme/synth.js')}</script>
<script>/* preview only: 19 sample refreshes at once, so the history has something to show; the page then goes on every 30 s */
for (var k = 0; k < 19; k++) myNodes();
</script></body></html>`)
  .replace(/<%:([^%]*)%>/g, '$1').replace(/<%=luci\.dispatcher\.build_url\([^%]*\)%>/g, '#').replace(/[ \t]+$/gm, '').trimEnd() + '\n';
fs.writeFileSync(path.join(here, 'index.html'), html);

(async () => {
  const b = await require('playwright').chromium.launch();
  for (const [name, width, height] of [['monitor-1600x1000', 1600, 1000], ['monitor-390x800', 390, 800]]) {
    const p = await b.newPage({ viewport: { width, height }, reducedMotion: 'reduce' });
    await p.goto('file://' + path.join(here, 'index.html')); await p.waitForFunction(() => document.querySelector('.hm-hist') && document.querySelector('.hm-hist').textContent.length === 20);
    await p.screenshot({ path: path.join(here, name + '.png') });
    if (width === 1600) {   // the rows around a change mark and a degraded lamp, close up
      const box = async n => (await p.locator('#nodes tr').nth(n).boundingBox()), top = await box(5), end = await box(12);
      await p.screenshot({ path: path.join(here, 'lamps-changed.png'), fullPage: true, clip: { x: top.x - 14, y: top.y - 8, width: top.width + 28, height: end.y + end.height - top.y + 16 } });
    }
    if (process.env.FULL) await p.screenshot({ path: path.join(process.env.FULL, name + '-full.png'), fullPage: true });
  }
  // the ssh login: the real theme/shell.sh in BusyBox ash on a terminal, below sample release lines
  const run = require('child_process').spawnSync('script', ['-qec', `busybox ash -i -c '. ${repo}/theme/shell.sh'`, '/dev/null'],
    { env: { ...process.env, TERM: 'xterm-256color', NO_COLOR: '' }, encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] });
  const banner = run.stdout.replace(/\r/g, '').replace(/^[\s\S]*?built-in commands\.\n\n/, '');
  const c = n => `\x1b[38;5;${n}m`, line = ' ' + '-'.repeat(53), rule = `${line}\n OpenWrt 25.12.7, r00000-sample\n${line}\n`;
  const prompt = (path, cmd) => `${c(87)}root${c(205)}@SampleNode ${c(221)}${path} ${c(205)}# \x1b[0m${cmd}\n`;
  const text = rule + banner + prompt('~', 'cd /etc/config') + prompt('/etc/config', '');
  fs.writeFileSync(path.join(here, 'terminal.txt'), 'SAMPLE DATA - preview only\n\n' + text.replace(/\x1b\[[0-9;]*m/g, '').replace(/[ \t]+$/gm, ''));
  const rgb = { 87: '#5fffff', 205: '#ff5faf', 221: '#ffd75f', 141: '#af87ff' };
  const body = text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/\x1b\[38;5;(\d+)m/g, (m, n) => `</span><span style="color:${rgb[n]}">`).replace(/\x1b\[0m/g, '</span><span>');
  const t = await b.newPage({ viewport: { width: 760, height: 430 } });
  await t.setContent(`<body style="margin:0;padding:14px;background:#130826;color:#ece4ff"><b style="font:bold 13px monospace;color:#ffe15a">SAMPLE DATA - preview only</b><pre style="font:15px/1.25 'DejaVu Sans Mono',monospace"><span>${body}</span></pre>`);
  await t.screenshot({ path: path.join(here, 'terminal.png') });
  await b.close();
})();
