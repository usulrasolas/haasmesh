// Monitor page: graded status lamps with change marks, a short history and a summary.
// Everything is worked out from the tables the page itself loads: nothing is requested, invented or stored.
(function () {
	'use strict';
	// Steps, also stated in README.md ("Look"). Pings in ms and client counts: [good below, fair below];
	// link quality (batman TQ, 0-255): [good from, fair from].
	const LIMITS = {
		nodes: [10, 50],
		internet: [50, 150],
		tq: [200, 120],
		clients: [15, 30]
	};
	const KEEP = 30;                          // refreshes remembered per lamp, in this page only
	const NODE = /^192\.168\.2\.([1-9]|1[0-9])$/, NUM = /^\d{1,5}(\.\d{1,6})?$/;
	const TQ = /^(\d{1,3}) of 255, (direct|via (another node|[\d.]+))$/;
	const CLIENTS = /^(\d{1,3}) on (?:2\.4|5) GHz(?:, (\d{1,3}) on 5 GHz)?$/;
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

	// change mark and history. now: state (compared), was (its words), bar (one character)
	function mark(id, key, cell, live, now) {
		const past = seen[id].get(key) || [], last = past[past.length - 1];
		live.set(key, past.concat(now).slice(-KEEP));
		// "up" without a time is the same as up at any speed
		const same = (a, b) => a === b || (a === 'up' && b.startsWith('up')) || (b === 'up' && a.startsWith('up'));
		if (last && !same(last.state, now.state)) {
			cell.classList.add('hm-changed');
			cell.parentNode.classList.add('hm-row');
			cell.appendChild(add('hm-was', 'was ' + last.was));
		}
		cell.appendChild(add('hm-hist', live.get(key).map(s => s.bar).join('')));
	}

	// the up/down lamps the scripts print
	function lamp(id, key, cell, live) {
		const el = cell && cell.querySelector('.greendot, .reddot');
		if (!el) return null;
		const lim = LIMITS[id], up = el.classList.contains('greendot');
		// a node's time is in data-ms; an internet time is the text "12.3 ms" behind the lamp
		const ms = num(id === 'nodes' ? el.dataset.ms || '' : cell.textContent.trim().replace(/\s*ms$/, ''));
		const now = !up ? { state: 'down', was: 'DOWN', bar: '\u00d7' } : ms === null ? { state: 'up', was: 'UP', bar: '\u2582' } :
			{ state: 'up' + step(ms, lim), was: fmt(ms), bar: height(ms < lim[1] ? ms / lim[1] * 5 : ms < lim[1] * 2 ? 5 : 6) };
		if (up && ms !== null) {
			el.classList.add('hm-' + step(ms, lim));
			el.appendChild(add('hm-ms', ' ' + fmt(ms)));
			if (id === 'internet') cell.classList.add('hm-moved');   // it is in the lamp now
		}
		// internethtml.sh: red means "not both of the 2 pings answered"; a time means one did
		else if (!up && id === 'internet' && ms !== null) el.appendChild(add('hm-ms', ' 1 of 2 lost'));
		mark(id, key, cell, live, now);
		return { up: up, ms: up ? ms : null };
	}

	// link quality and clients are text: a lamp with a word goes in front
	function grade(kind, key, cell, live) {
		if (!cell || cell.textContent.trim() === 'this node') return;
		const text = cell.textContent.trim(), m = (kind === 'tq' ? TQ : CLIENTS).exec(text), lim = LIMITS[kind];
		let v = m ? Number(m[1]) + (kind === 'tq' ? 0 : Number(m[2] || 0)) : null;
		if (kind === 'tq' && v > 255) v = null;
		let cls = 'none', says = 'NO DATA', bar = '\u00b7';
		if (v !== null && kind === 'tq') {
			cls = v >= lim[0] ? 'good' : v >= lim[1] ? 'fair' : 'poor';
			says = cls.toUpperCase();
			bar = height(v / 255 * 6);
		} else if (v !== null) {
			cls = v ? step(v, lim) : 'none';
			says = v ? { good: 'OK', fair: 'BUSY', poor: 'CROWDED' }[cls] : 'NONE';
			bar = height(v / lim[1] * 6);
		}
		if (text === 'no data') cell.classList.add('hm-moved');
		cell.insertBefore(add('hm-lamp hm-' + cls, says), cell.firstChild);
		mark('nodes', key, cell, live, { state: says, was: v === null ? 'no data' : String(v), bar: bar });
	}

	const sum = add('hm-sum', '');
	function table(id) {
		const t = document.querySelector('#' + id + ' table');
		if (!t || t.classList.contains('hm-done')) return;
		t.classList.add('hm-done');
		const live = new Map();                 // forgotten nodes drop out
		let total = 0, good = 0, worst = null, where = '';
		for (const row of t.rows) {
			const name = row.cells[0] ? row.cells[0].textContent.trim() : '';
			if (row === t.rows[0] || (id === 'nodes' ? !NODE.test(name) : name !== 'Pings')) continue;
			const got = [1, 2].map(i => lamp(id, name + '/' + i, row.cells[i], live));
			if (id !== 'nodes') continue;
			grade('tq', name + '/tq', row.cells[3], live);
			grade('clients', name + '/clients', row.cells[4], live);
			total++;
			if (got.every(s => s && s.up)) good++;
			const ms = got[1] ? got[1].ms : null;
			if (ms !== null && (worst === null || ms > worst)) { worst = ms; where = name; }
		}
		seen[id] = live;
		if (total)
			sum.textContent = good + ' of ' + total + ' nodes up | worst ping ' +
				(worst === null ? 'not known' : fmt(worst) + ' (' + where + ')') +
				' | last refresh ' + new Date().toTimeString().slice(0, 8);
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
		' ms / more; link quality from ' + l.tq.join(' / ') + ' / less. Bars: last ' + KEEP +
		' refreshes, taller = slower ping, better link, more clients; \u00d7 = down, \u00b7 = no data. Kept in this page only, cleared on reload.'));
})();
