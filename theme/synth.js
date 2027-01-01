// Monitor page: graded lamps, change marks, history, summary and light show, all from the tables the page itself
// loads. Only the effects switch is stored, in the browser.
(function () {
	'use strict';
	// steps, also in README.md: [good below, fair below] in ms or clients; link quality (0-255): [good from, fair from]
	const LIMITS = {
		nodes: [10, 50],
		internet: [50, 150],
		tq: [200, 120],
		clients: [15, 30]
	};
	const SEGMENTS = 16, BAND = 8, LINES = 8;  // link bar, client bar per band, banner
	const FX = 'haasmesh-effects', MODES = ['full', 'calm', 'off'];
	const KEEP = 30; // refreshes remembered per lamp
	const NODE = /^192\.168\.2\.([1-9]|1[0-9])$/, NUM = /^\d{1,5}(\.\d{1,6})?$/;
	const TQ = /^(\d{1,3}) of 255, (direct|via (another node|[\d.]+))$/;
	const CLIENTS = /^(\d{1,3}) on (2\.4|5) GHz(?:, (\d{1,3}) on 5 GHz)?$/;
	const root = document.getElementById('haasmon');
	if (!root) return;
	const seen = { nodes: new Map(), internet: new Map() };

	const add = (cls, text) => {
		const e = document.createElement('span');
		e.className = 'hm-x ' + cls;
		e.textContent = text;
		return e;
	};
	const num = s => NUM.test(s) ? Number(s) : null;
	const fmt = ms => (ms < 9.95 ? ms.toFixed(1) : Math.round(ms)) + ' ms';
	const step = (v, lim) => v < lim[0] ? 'good' : v < lim[1] ? 'fair' : 'poor';
	const height = n => String.fromCharCode(0x2581 + Math.max(0, Math.min(6, Math.floor(n))));

	// segments, the first `lit` of them on; those that differ from `was` fade one after the other
	function segments(cls, count, lit, was) {
		const e = add(cls, '');
		for (let i = 0; i < count; i++) {
			const s = document.createElement('i');
			if (i < lit) s.className = i < was ? 'hm-on' : 'hm-on hm-in';
			else if (i < was) s.className = 'hm-out';
			s.style.setProperty('--h-i', i < lit ? i - was : was - 1 - i);
			e.appendChild(s);
		}
		return e;
	}

	// change mark, lights, history. now: state (compared), was (its words), bar (one character)
	function mark(id, key, cell, live, now, lights) {
		const past = seen[id].get(key) || [], last = past[past.length - 1];
		live.set(key, past.concat(now).slice(-KEEP));
		const same = (a, b) => a === b || (a === 'up' && b.startsWith('up')) || (b === 'up' && a.startsWith('up'));
		if (last && !same(last.state, now.state)) {
			cell.classList.add('hm-changed');
			cell.parentNode.classList.add('hm-row');
			cell.appendChild(add('hm-was', 'was ' + last.was));
		}
		const row = add('hm-lights', '');
		for (const e of lights ? lights(last, live.get(key)) : []) row.appendChild(e);
		row.appendChild(add('hm-hist', live.get(key).map(s => s.bar).join('')));
		cell.appendChild(row);
	}

	// the up/down lamps the scripts print
	function lamp(id, key, cell, live) {
		const el = cell && cell.querySelector('.greendot, .reddot');
		if (!el) return null;
		const lim = LIMITS[id], up = el.classList.contains('greendot');
		// a node's time is in data-ms; an internet time is the text "12.3 ms" behind the lamp
		const ms = num(id === 'nodes' ? el.dataset.ms || '' : cell.textContent.trim().replace(/\s*ms$/, ''));
		const now = !up ? { state: 'down', was: 'DOWN', bar: '\u00d7', cls: 'lost', v: 1 } : ms === null ? { state: 'up', was: 'UP', bar: '\u2582', cls: 'none', v: .1 } :
			{ state: 'up' + step(ms, lim), was: fmt(ms), bar: height(ms < lim[1] ? ms / lim[1] * 5 : ms < lim[1] * 2 ? 5 : 6),
				cls: step(ms, lim), v: Math.max(.08, Math.min(1, ms / lim[1] / 1.5)).toFixed(2) };
		if (up && ms !== null) {
			el.classList.add('hm-' + step(ms, lim));
			el.appendChild(add('hm-ms', ' ' + fmt(ms)));
			const slow = Math.min(ms / lim[1], 2);   // pulse: 2 s and faint to 6 s and heavy
			el.style.setProperty('--h-t', (2 + slow * 2).toFixed(2) + 's');
			el.style.setProperty('--h-a', (.25 + slow * .35).toFixed(2));
			if (id === 'internet') cell.classList.add('hm-moved');
		}
		// red means "not both pings answered"; a time means one did
		else if (!up && id === 'internet' && ms !== null) el.appendChild(add('hm-ms', ' 1 of 2 lost'));
		// internet: one meter column per remembered refresh
		mark(id, key, cell, live, now, id === 'internet' && ((last, all) => {
			const e = add('hm-vu', '');
			for (const s of all) {
				const c = document.createElement('i');
				c.className = 'hm-c-' + s.cls + (s === now ? ' hm-in' : '');
				c.style.setProperty('--h-v', s.v);
				e.appendChild(c);
			}
			return [e];
		}));
		return { up: up, ms: up ? ms : null };
	}

	// link quality and clients are text: a lamp with a word goes in front
	function grade(kind, key, cell, live) {
		if (!cell || cell.textContent.trim() === 'this node') return;
		const text = cell.textContent.trim(), m = (kind === 'tq' ? TQ : CLIENTS).exec(text), lim = LIMITS[kind];
		let v = m ? Number(m[1]) + (kind === 'tq' ? 0 : Number(m[3] || 0)) : null;
		if (kind === 'tq' ? v > 255 : m && m[2] === '5' && m[3]) v = null;
		const lit = {};
		let cls = 'none', says = 'NO DATA', bar = '\u00b7';
		if (v !== null && kind === 'tq') {
			cls = v >= lim[0] ? 'good' : v >= lim[1] ? 'fair' : 'poor';
			says = cls.toUpperCase();
			bar = height(v / 255 * 6);
			lit.tq = Math.max(v ? 1 : 0, Math.round(v / 255 * SEGMENTS));
		} else if (v !== null) {
			cls = v ? step(v, lim) : 'none';
			says = v ? { good: 'OK', fair: 'BUSY', poor: 'CROWDED' }[cls] : 'NONE';
			bar = height(v / lim[1] * 6);
			const part = n => Math.min(BAND, Math.ceil(n / lim[1] * BAND));
			lit[m[2]] = part(m[1]);
			if (m[3]) lit[5] = part(m[3]);
		}
		if (text === 'no data') cell.classList.add('hm-moved');
		cell.insertBefore(add('hm-lamp hm-' + cls, says), cell.firstChild);
		mark('nodes', key, cell, live, { state: says, was: v === null ? 'no data' : String(v), bar: bar, lit: lit }, last =>
			Object.keys(lit).sort().map(k => {
				const row = segments('hm-bar hm-c-' + cls, k === 'tq' ? SEGMENTS : BAND, lit[k], last && last.lit[k] || 0);
				if (k === 'tq') return row;
				const e = add('hm-band', k + 'G');
				e.appendChild(row);
				return e;
			}));
	}

	// banner: lit horizon lines = share of nodes up; any node down = alarm colours
	const title = root.querySelector('h2'), state = add('hm-state', '');
	let sky = segments('hm-sky', LINES, 0, 0), before = 0;
	function banner(good, total) {
		const lit = good === total ? LINES : good ? Math.max(1, Math.min(LINES - 1, Math.round(LINES * good / total))) : 0;
		const next = segments('hm-sky', LINES, lit, before);
		sky.replaceWith(next);
		sky = next;
		before = lit;
		root.classList.toggle('hm-alarm', good < total);
		state.textContent = good === total ? 'All ' + total + ' nodes up' : (total - good) + ' of ' + total + ' nodes down';
	}

	const sum = add('hm-sum', '');
	function table(id) {
		const t = document.querySelector('#' + id + ' table');
		if (!t || t.classList.contains('hm-done')) return;
		t.classList.add('hm-done');
		const live = new Map();
		let total = 0, good = 0, worst = null, where = '';
		const down = [];
		for (const row of t.rows) {
			const name = row.cells[0] ? row.cells[0].textContent.trim() : '';
			if (row === t.rows[0] || (id === 'nodes' ? !NODE.test(name) : name !== 'Pings')) continue;
			const got = [1, 2].map(i => lamp(id, name + '/' + i, row.cells[i], live));
			if (id !== 'nodes') continue;
			grade('tq', name + '/tq', row.cells[3], live);
			grade('clients', name + '/clients', row.cells[4], live);
			total++;
			if (got.every(s => s && s.up)) good++;
			else down.push(name.slice(name.lastIndexOf('.')));
			const ms = got[1] ? got[1].ms : null;
			if (ms !== null && (worst === null || ms > worst)) { worst = ms; where = name; }
		}
		seen[id] = live;
		if (total) {
			if (title) banner(good, total);
			sum.textContent = good + ' of ' + total + ' nodes up' + (down.length ? ' (down: ' + down.join(', ') + ')' : '') + ' | worst ping ' +
				(worst === null ? 'not known' : fmt(worst) + ' (' + where + ')') +
				' | last refresh ' + new Date().toTimeString().slice(0, 8);
		}
	}

	// effects switch: the CSS does the rest
	const slow = matchMedia('(prefers-reduced-motion: reduce)'), panel = add('hm-fx', 'Effects '), note = add('hm-why', '');
	let fx = MODES[0];
	try { const v = localStorage.getItem(FX); if (MODES.includes(v)) fx = v; } catch (e) {}
	const buttons = MODES.map(m => {
		const b = document.createElement('button');
		b.type = 'button';
		b.textContent = m;
		b.addEventListener('click', () => {
			fx = m;
			try { localStorage.setItem(FX, fx); } catch (e) {}
			show();
		});
		panel.appendChild(b);
		return b;
	});
	function show() {
		const now = slow.matches && fx === 'full' ? 'calm' : fx;
		for (const m of MODES) root.classList.toggle('hm-' + m, m === now);
		for (const b of buttons) { b.ariaPressed = String(b.textContent === fx); b.classList.toggle('hm-sel', b.textContent === fx); }
		note.textContent = now === fx ? '' : 'calm, because this device asks for reduced motion';
	}
	slow.addEventListener('change', show);
	panel.appendChild(note);
	show();
	if (title) {
		title.appendChild(sky);
		title.appendChild(state);
		title.after(panel);
	}

	for (const id of ['nodes', 'internet']) {
		const box = document.getElementById(id);
		if (!box) continue;
		const run = () => { try { table(id); } catch (e) { /* the page's own table stays as it is */ } };
		new MutationObserver(run).observe(box, { childList: true });
		run();
	}
	const nodes = document.getElementById('nodes'), l = LIMITS;
	if (!nodes) return;
	nodes.parentNode.insertBefore(sum, document.getElementById('internet'));
	nodes.after(add('hm-note', 'Good / fair / poor: node ping under ' + l.nodes.join(' / ') + ' ms / more; internet under ' + l.internet.join(' / ') +
		' ms / more; link quality from ' + l.tq.join(' / ') + ' / less. Light bars: link of 255, clients of ' + l.clients[1] + ' per band. Small bars: last ' + KEEP +
		' refreshes, \u00d7 = down, \u00b7 = no data; kept in this page only, cleared on reload.'));
})();
