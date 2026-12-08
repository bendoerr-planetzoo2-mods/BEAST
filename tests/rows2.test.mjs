// Node test of the row helper's phase 2 parts (js/beast/rowcore.js; phase 2 plan step 7): rows from the data
// layer (a row's identity is the data layer's key for its slot, so a recycled slot is worked out again), places
// (named ones from the step 6 survey and a mod's own anchor), row classes kept through redraws, the scan's page
// query timed apart, and a v1 badge still working unchanged (one move for mods).
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRows, dataSource, ROW_SELECTOR, HOST_SELECTOR, BOX_CLASS, PLACE_CLASS, PASS_MS, SCAN_MS, SCAN_SOON_MS, STATS_MS, REPAINT_MS, REPAINT_MAX,
    PASS_BUDGET_MS }
    from '../packs/BEAST/UI/UIGameface/js/beast/rowcore.js';

class El {
    constructor(className = '') {
        this.nodeType = 1;
        this.tagName = 'DIV';
        this.className = className;
        this.childNodes = [];
        this.parentNode = null;
        this.textContent = '';
        this.style = {};
        const self = this;
        this.classList = {
            contains: c => self.className.split(' ').includes(c),
            add: c => { if (!self.classList.contains(c)) self.className = `${self.className} ${c}`.trim(); },
            remove: c => { self.className = self.className.split(' ').filter(x => x && x !== c).join(' '); },
        };
    }
    getBoundingClientRect() { return { left: 0, top: 0, width: 0, height: 0 }; }
    appendChild(c) {
        if (c.parentNode) c.parentNode.removeChild(c);
        c.parentNode = this;
        this.childNodes.push(c);
        return c;
    }
    insertBefore(c, ref) {
        if (ref === null || ref === undefined) return this.appendChild(c);
        if (c.parentNode) c.parentNode.removeChild(c);
        const i = this.childNodes.indexOf(ref);
        if (i < 0) throw new Error('not a child');
        c.parentNode = this;
        this.childNodes.splice(i, 0, c);
        return c;
    }
    removeChild(c) {
        const i = this.childNodes.indexOf(c);
        if (i < 0) throw new Error('not a child');
        this.childNodes.splice(i, 1);
        c.parentNode = null;
        return c;
    }
    get firstChild() { return this.childNodes[0] || null; }
    get nextSibling() {
        if (!this.parentNode) return null;
        const k = this.parentNode.childNodes;
        return k[k.indexOf(this) + 1] || null;
    }
    // compound class selectors only (".A.B")
    querySelectorAll(sel) {
        const want = sel.split('.').filter(Boolean);
        const out = [];
        const walk = n => {
            for (const c of n.childNodes) {
                if (c.classList && want.every(w => c.classList.contains(w))) out.push(c);
                if (c.childNodes) walk(c);
            }
        };
        walk(this);
        return out;
    }
    querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
}

const MARKET = ['hubAnimalsData', 'animalMarketData', 'list'];
const STORAGE = ['hubAnimalsData', 'animalStorageData', 'list'];

function fakeData() {
    const rows = new Map();
    const subs = [];
    const d = {
        subs,
        calls: { subscribe: 0, off: 0 },
        complete: true,
        keyShape: k => k,               // how the data layer spells a slot (the miss guard's test changes it)
        subscribe(screen, fields, fn) {
            d.calls.subscribe += 1;
            const sub = { screen, fields, fn };
            subs.push(sub);
            return () => { d.calls.off += 1; const i = subs.indexOf(sub); if (i >= 0) subs.splice(i, 1); };
        },
        rowAt: (screen, ctxKey) => rows.get(d.keyShape(ctxKey)) || null,
        rows: screen => ({ complete: d.complete, rows: [...rows.entries()].filter(([k]) => k.includes(screen === 'market' ? 'animalMarketData' : 'animalStorageData'))
            .map(([k, r]) => ({ ...r, context: k.split('/') })) }),
        set: (ctxKey, key, values) => rows.set(ctxKey, { key, values }),
        drop: ctxKey => rows.delete(ctxKey),
        notify: info => { for (const x of [...subs]) x.fn(info); },
        shownCalls: [],
        shown: (screen, isShown) => { d.shownCalls.push(`${screen} ${isShown}`); },
    };
    return d;
}

// a page of n rows, each with the name column, a portrait and the maturity column (the survey's anchors)
function fakePage(n = 2, list = MARKET, extra = {}) {
    let now = 1000;
    const frames = [];
    const reports = [];
    const root = new El('Page');
    const rowEls = [];
    const data = fakeData();
    let reads = 0;
    for (let i = 0; i < n; i++) {
        const row = new El(ROW_SELECTOR.slice(1));
        row._component = { props: { context: [...list, `animal_${i}`] } };
        const fill = new El('ListItem_fill');
        const host = new El(HOST_SELECTOR.slice(1));
        host.appendChild(new El('ListItem_label'));
        host.appendChild(new El('ListItem_subLabel'));
        fill.appendChild(host);
        fill.appendChild(new El('MarketAnimalListItem_portrait'));
        fill.appendChild(new El('MarketAnimalListItem_container maturity'));
        row.appendChild(fill);
        root.appendChild(row);
        rowEls.push(row);
        data.set([...list, `animal_${i}`].join('/'), `Warthog|A${i}`, { name: `A${i}`, age: 3 });
    }
    const options = {};
    const env = {
        options,
        source: dataSource(data, (ctx, prop) => { reads += 1; return `read:${prop}`; }),
        now: () => now,
        requestFrame: fn => frames.push(fn),
        setInterval: () => 0,
        document: { createElement: () => new El(), querySelectorAll: sel => root.querySelectorAll(sel), body: root },
        report: (mod, status, text) => reports.push(`${mod} ${status} ${text}`),
        timeReattach: false,
        ...extra,
    };
    const helper = createRows(env);
    function frame(ms = PASS_MS) {
        now += ms;
        for (const fn of frames.splice(0)) fn();
    }
    const ctxKey = i => [...list, `animal_${i}`].join('/');
    const q = (i, sel) => rowEls[i].querySelector(sel);
    return { helper, env, options, data, rowEls, reports, frame, ctxKey, q, root, reads: () => reads, advance: ms => { now += ms; } };
}

function chip(text) {
    const el = new El('BEAST_chip');
    el.textContent = text;
    return el;
}

const boxIn = (parent, place) => parent.childNodes.find(c => c.className === (place ? `${BOX_CLASS} ${PLACE_CLASS}${place}` : BOX_CLASS)) || null;

test('one move for mods: a v1 badge (no place) works unchanged, in the name column, from the data layer\'s values', () => {
    const p = fakePage(2);
    const seen = [];
    assert.equal(p.helper.addRowBadge({ mod: 'Gene', id: 'score', screens: ['market'], identity: ['age'],
        render: row => { seen.push([row.key, row.get('name'), row.get('auctionPrice')]); return chip(row.get('name')); } }), true);
    p.frame(SCAN_MS);
    const box = boxIn(p.q(0, HOST_SELECTOR));
    assert.ok(box, 'the box sits in the name column, as in phase 1');
    assert.equal(box.childNodes[0].textContent, 'A0');
    assert.deepEqual(seen[0], ['Warthog|A0', 'A0', 'read:auctionPrice'], 'row.key is the animal\'s; a field the data layer didn\'t read is read directly');
    assert.ok(p.data.subs.some(s => s.screen === 'market' && s.fields.includes('age')), 'identity fields go to the data layer');
});

test('a slot that now holds another animal is worked out again; a slot not yet read shows nothing', () => {
    const p = fakePage(2);
    p.helper.addRowBadge({ mod: 'Gene', id: 'score', screens: ['market'], render: row => chip(row.get('name')) });
    p.frame(SCAN_MS);
    assert.equal(boxIn(p.q(0, HOST_SELECTOR)).childNodes[0].textContent, 'A0');
    // a sort: a new epoch, the slot not read yet
    p.data.drop(p.ctxKey(0));
    p.data.notify({ epoch: 2, complete: false, changed: [] });
    p.frame(SCAN_MS);
    assert.equal(boxIn(p.q(0, HOST_SELECTOR)), null, 'unread: the last animal\'s badge is gone');
    // read: another animal in slot 0 (its id would still be "0")
    p.data.set(p.ctxKey(0), 'Warthog|A7', { name: 'A7' });
    p.data.notify({ epoch: 2, complete: true, changed: ['Warthog|A7'] });
    p.frame(SCAN_MS);
    assert.equal(boxIn(p.q(0, HOST_SELECTOR)).childNodes[0].textContent, 'A7');
});

test('two mods in two places on one row; two mods in one place in order', () => {
    const p = fakePage(1);
    p.helper.addRowBadge({ mod: 'Zed', id: 'z', screens: ['market'], order: 5, render: () => chip('Z') });
    p.helper.addRowBadge({ mod: 'Gene', id: 'score', screens: ['market'], order: 5, render: () => chip('G') });
    p.helper.addRowBadge({ mod: 'Age', id: 'a', screens: ['market'], place: 'maturity', render: () => chip('M') });
    p.frame(SCAN_MS);
    const name = boxIn(p.q(0, HOST_SELECTOR));
    assert.deepEqual(name.childNodes.map(c => c.textContent), ['G', 'Z'], 'same order: by mod name');
    const mat = p.q(0, '.MarketAnimalListItem_container.maturity');
    const box = boxIn(mat, 'maturity');
    assert.ok(box, 'the maturity column has its own box');
    assert.equal(mat.childNodes[mat.childNodes.length - 1], box, 'at its end');
    assert.deepEqual(box.childNodes.map(c => c.textContent), ['M']);
});

test('a place missing in a row is skipped there and reported once', () => {
    const p = fakePage(3);
    p.helper.addRowBadge({ mod: 'Loc', id: 'l', screens: ['market'], place: 'location', render: () => chip('L') });
    p.frame(SCAN_MS);
    p.frame(SCAN_MS);
    p.frame(SCAN_MS * 30);
    const told = p.reports.filter(r => r.includes('place "location" not found in a market row'));
    assert.equal(told.length, 1, told.join('\n'));
    assert.match(told[0], /^Loc fail/);
    assert.equal(p.root.querySelectorAll(`.${PLACE_CLASS}location`).length, 0);
});

test('a mod\'s own anchor: placed as asked and kept there through the game\'s redraws', () => {
    const p = fakePage(1);
    assert.equal(p.helper.addRowBadge({ mod: 'Own', id: 'o', screens: ['market'], place: { anchor: '.ListItem_subLabel', at: 'after' },
        render: () => chip('O') }), true);
    p.frame(SCAN_MS);
    const host = p.q(0, HOST_SELECTOR);
    const sub = p.q(0, '.ListItem_subLabel');
    const box = sub.nextSibling;
    assert.equal(box && box.className, `${BOX_CLASS} ${PLACE_CLASS}own`, 'right after the anchor');
    // preact re-renders the name column: its foreign children are dropped
    host.removeChild(box);
    p.options.afterUpdate({ base: sub });
    assert.equal(sub.nextSibling, box, 'put back in the same update, without the mod\'s code');
});

test('a row class survives a re-render and goes when the mod returns none; only the mod\'s own classes', () => {
    const p = fakePage(1);
    let dim = true;
    p.helper.addRowBadge({ mod: 'Gene', id: 'dim', screens: ['market'], identity: ['age'],
        rowClass: () => (dim ? ['Gene_dim', 'selected'] : null) });
    p.frame(SCAN_MS);
    const row = p.rowEls[0];
    assert.ok(row.classList.contains('Gene_dim'));
    assert.ok(!row.classList.contains('selected'), 'a class without the mod\'s name is not added');
    assert.equal(p.reports.filter(r => r.includes('row class "selected" ignored')).length, 1);
    // preact writes the row's className again
    row.className = ROW_SELECTOR.slice(1);
    p.options.afterUpdate({ base: p.q(0, HOST_SELECTOR) });
    assert.ok(row.classList.contains('Gene_dim'), 'put back on the next update');
    dim = false;
    p.data.set(p.ctxKey(0), 'Warthog|A0', { name: 'A0', age: 4 });
    p.frame(SCAN_MS);
    assert.ok(!row.classList.contains('Gene_dim'), 'gone when the mod returns none');
    assert.equal(p.reports.filter(r => r.includes('row class "selected" ignored')).length, 1, 'told once');
});

test('a bad place is refused with the list of places', () => {
    const p = fakePage(1);
    assert.equal(p.helper.addRowBadge({ mod: 'X', id: 'x', screens: ['market'], place: 'price', render: () => chip('x') }), false);
    assert.equal(p.helper.addRowBadge({ mod: 'X', id: 'y', screens: ['market'], place: { anchor: '.a', at: 'middle' }, render: () => chip('x') }), false);
    assert.ok(p.reports.some(r => r.includes('place must be one of name-end, portrait')));
});

test('the timing line has the scan\'s page query apart and the slowest row with its mod', () => {
    const p = fakePage(2);
    p.helper.addRowBadge({ mod: 'Slow', id: 's', screens: ['market'], render: () => { p.advance(0.4); return chip('s'); } });
    p.frame(SCAN_MS);
    p.frame(STATS_MS);
    const line = p.reports.find(r => r.startsWith('BEAST timing'));
    assert.ok(line, p.reports.join('\n'));
    assert.match(line, / queryMs=[\d.]+ queryMax=[\d.]+ rowMax=0\.4\d* rowMod=Slow /);
    assert.match(line, / refreshes=0 refreshMod=- putBackMs=0\.000 putBackMax=0\.000 scanPutBacks=0 passPutBacks=0$/);
    // S24 10.8 c: the slowest row split, on a line of its own
    const parts = p.reports.find(r => r.startsWith('BEAST rowtiming'));
    assert.match(parts || '', /^BEAST rowtiming slowest row ms=0\.4\d* screen=market identMs=[\d.]+ workMs=0\.4\d* modMs=0\.4\d* mod=Slow placeMs=[\d.]+ looking=(scan|pass)$/,
        p.reports.join(' | '));
    // refreshes are counted with the last mod that asked (Kitten on #42)
    p.helper.refresh('Slow');
    p.helper.refresh('Slow');
    p.frame(STATS_MS);
    const next = p.reports.filter(r => r.startsWith('BEAST timing')).at(-1);
    assert.match(next, / refreshes=2 refreshMod=Slow putBackMs=[\d.]+ putBackMax=[\d.]+ scanPutBacks=\d+ passPutBacks=\d+$/);
});

test('one data layer subscription a screen: the old one goes when the fields change or the source does (Kitten on #34)', () => {
    const p = fakePage(1);
    p.helper.addRowBadge({ mod: 'A', id: 'a', screens: ['market', 'storage'], fields: ['x'], render: () => chip('a') });
    p.helper.addRowBadge({ mod: 'B', id: 'b', screens: ['market', 'storage'], fields: ['y'], render: () => chip('b') });
    p.helper.addRowBadge({ mod: 'C', id: 'c', screens: ['market', 'storage'], identity: ['z'], render: () => chip('c') });
    assert.equal(p.data.subs.length, 2, 'one a screen');
    assert.equal(p.data.calls.subscribe - p.data.calls.off, 2);
    assert.deepEqual(p.data.subs.find(x => x.screen === 'market').fields.sort(), ['x', 'y', 'z']);
    const other = fakeData();
    p.helper.setRowSource(dataSource(other, () => undefined));
    assert.equal(p.data.subs.length, 0, 'the old source\'s subscriptions are gone');
    assert.equal(other.subs.length, 2);
});

test('rows on screen that never match a complete data layer list are told once, with both keys (Kitten on #34)', () => {
    const p = fakePage(2);
    p.helper.addRowBadge({ mod: 'Gene', id: 'score', screens: ['market'], render: row => chip(row.get('name')) });
    p.data.keyShape = k => k.replace(/\//g, '.');     // the data layer spells slots another way
    p.frame(SCAN_MS);
    p.frame(SCAN_MS);
    p.frame(SCAN_MS);
    const told = p.reports.filter(r => r.includes('matched the data layer'));
    assert.equal(told.length, 1, p.reports.join('\n'));
    assert.match(told[0], /^BEAST fail row badges: no market row on screen matched the data layer's 2 rows in 2 scans \(a row's slot "hubAnimalsData\/animalMarketData\/list\/animal_\d", the data layer's first "hubAnimalsData\/animalMarketData\/list\/animal_0"\)/);
});

test('an unread epoch is a passing miss, not told', () => {
    const p = fakePage(2);
    p.helper.addRowBadge({ mod: 'Gene', id: 'score', screens: ['market'], render: row => chip(row.get('name')) });
    p.frame(SCAN_MS);
    p.data.drop(p.ctxKey(0));
    p.data.drop(p.ctxKey(1));
    p.data.complete = false;
    for (let i = 0; i < 5; i++) p.frame(SCAN_MS);
    assert.equal(p.reports.filter(r => r.includes('matched the data layer')).length, 0);
});

test('start and before keep their position when the game inserts a sibling, not only their parent (Lilith on #37)', () => {
    const p = fakePage(1);
    p.helper.addRowBadge({ mod: 'S', id: 's', screens: ['market'], place: { anchor: HOST_SELECTOR, at: 'start' }, render: () => chip('S') });
    p.helper.addRowBadge({ mod: 'B', id: 'b', screens: ['market'], place: { anchor: '.ListItem_subLabel', at: 'before' }, render: () => chip('B') });
    p.frame(SCAN_MS);
    const host = p.q(0, HOST_SELECTOR);
    const sub = p.q(0, '.ListItem_subLabel');
    const startBox = host.firstChild;
    assert.equal(startBox.childNodes[0].textContent, 'S', 'start: first in the name column');
    const beforeBox = host.childNodes[host.childNodes.indexOf(sub) - 1];
    assert.equal(beforeBox.childNodes[0].textContent, 'B', 'before: right before the sub-label');
    // the game inserts a new first child, and a sibling between the box and its anchor
    host.insertBefore(new El('MarketAnimalListItem_newTag'), host.firstChild);
    host.insertBefore(new El('Game_inserted'), sub);
    p.options.afterUpdate({ base: sub });
    assert.equal(host.firstChild, startBox, 'start: first again');
    assert.equal(host.childNodes[host.childNodes.indexOf(sub) - 1], beforeBox, 'before: right before its anchor again');
});

test('the miss guard still looks when the page query is slow (the row budget starts after it; Lilith on #37)', () => {
    const p = fakePage(2);
    p.helper.addRowBadge({ mod: 'Gene', id: 'score', screens: ['market'], render: row => chip(row.get('name')) });
    p.data.keyShape = k => k.split('/').join('.');
    const query = p.env.document.querySelectorAll;
    p.env.document.querySelectorAll = sel => { p.advance(5); return query(sel); };
    p.frame(SCAN_MS);
    p.frame(SCAN_MS);
    p.frame(SCAN_MS);
    assert.equal(p.reports.filter(r => r.includes('matched the data layer')).length, 1, p.reports.join('\n'));
});

test('refresh(mod): every row worked out again within SCAN_SOON_MS, for a badge that depends on more than its row (S21 build 2.1)', () => {
    const p = fakePage(2);
    let best = 'A0';
    let dim = false;
    p.helper.addRowBadge({ mod: 'Gene', id: 'star', screens: ['market'],
        render: row => chip(row.get('name') === best ? `${row.get('name')} *` : row.get('name')),
        rowClass: () => (dim ? 'Gene_dim' : null) });
    p.frame(SCAN_MS);
    const text = i => { const b = boxIn(p.q(i, HOST_SELECTOR)); return b ? b.childNodes[0].textContent : null; };
    assert.deepEqual([text(0), text(1)], ['A0 *', 'A1']);
    best = 'A1';
    dim = true;
    p.frame(SCAN_MS);
    assert.deepEqual([text(0), text(1)], ['A0 *', 'A1'], 'without a refresh: nothing changes before the 10 s rework');
    assert.equal(p.helper.refresh('Gene'), true);
    p.frame(SCAN_SOON_MS);
    assert.deepEqual([text(0), text(1)], ['A0', 'A1 *'], 'worked out again at the next scan');
    assert.ok(p.rowEls[0].classList.contains('Gene_dim') && p.rowEls[1].classList.contains('Gene_dim'), 'row classes too');
    best = 'none';
    p.helper.refresh('Gene');
    p.frame(SCAN_SOON_MS);
    assert.equal(text(1), 'A1');
    assert.equal(p.helper.refresh('Nobody'), false, 'a mod with no badge');
    p.helper.refresh('Nobody');
    assert.equal(p.reports.filter(r => r.startsWith('Nobody fail refreshRowBadges')).length, 1, 'told once');
});

test('a put-back queues no repaint, so a box preact drops on every redraw neither floods the queue nor repaints forever (S21, S23)', () => {
    const timers = [];
    const p = fakePage(1, MARKET, { setTimeout: (fn, ms) => { timers.push({ fn, ms }); return timers.length; } });
    p.helper.addRowBadge({ mod: 'E', id: 'e', screens: ['market'], render: () => chip('E') });
    p.helper.addRowBadge({ mod: 'B', id: 'b', screens: ['market'], place: { anchor: '.ListItem_subLabel', at: 'before' }, render: () => chip('B') });
    p.frame(SCAN_MS);
    const host = p.q(0, HOST_SELECTOR);
    const sub = p.q(0, '.ListItem_subLabel');
    const queuedAtRender = p.helper._repaintsQueued();
    assert.equal(queuedAtRender, 2 * REPAINT_MS.length, 'both new boxes queued once');
    // preact drops the before box on every redraw, and BEAST puts it back: far more than REPAINT_MAX entries' worth
    for (let i = 0; i < REPAINT_MAX; i++) {
        const box = host.childNodes[host.childNodes.indexOf(sub) - 1];
        host.removeChild(box);
        p.options.afterUpdate({ base: sub });
    }
    assert.equal(p.helper.stats().reattach, REPAINT_MAX, 'put back every time');
    assert.equal(p.helper._repaintsQueued(), queuedAtRender, 'no new entries; the end box\'s entries stay');
    // once the render's repaints have run, put-backs still queue nothing (S23: a re-queue every 2.5 s cost a slow frame each)
    p.advance(REPAINT_MS[REPAINT_MS.length - 1] + 100);
    for (let k = 0; k < 10 && p.helper._repaintsQueued() > 0; k++) for (const t of timers.splice(0)) t.fn();
    assert.equal(p.helper._repaintsQueued(), 0, 'the render\'s repaints ran');
    for (let i = 0; i < 50; i++) {
        const box = host.childNodes[host.childNodes.indexOf(sub) - 1];
        host.removeChild(box);
        p.options.afterUpdate({ base: sub });
    }
    assert.equal(p.helper._repaintsQueued(), 0, 'put-backs queue no repaint');
});

test('the scan tells the data layer whether a screen has rows on screen, on a change only (plan 12.3 d)', () => {
    const p = fakePage(2);
    p.helper.addRowBadge({ mod: 'G', id: 'g', screens: ['market', 'storage'], render: () => chip('G') });
    p.frame(SCAN_MS);
    p.frame(SCAN_MS);
    assert.deepEqual(p.data.shownCalls, ['market true', 'storage false'], 'told once each, after the first scan');
    for (const el of p.rowEls) p.root.removeChild(el);
    p.frame(SCAN_MS);
    p.frame(SCAN_MS);
    assert.deepEqual(p.data.shownCalls.slice(2), ['market false'], 'the list closed: told once');
});

// ----- phase 4 A0 -----

test('the hub gate: no scan or pass while the hub is closed; open again, a scan comes soon (phase 4 plan 5a a)', () => {
    const p = fakePage(2);
    p.helper.addRowBadge({ mod: 'G', id: 'g', screens: ['market'], render: () => chip('G') });
    p.frame(SCAN_MS);
    assert.equal(p.helper.hubOpen(), true, 'open until Lua says');
    const scans = p.helper.stats().scans;
    p.helper.gate(false);
    for (let i = 0; i < 5; i++) p.frame(SCAN_MS);
    assert.equal(p.helper.stats().scans, scans, 'no scan while closed (the hidden hub page keeps its rows)');
    p.helper.gate(true);
    p.frame(SCAN_SOON_MS);
    assert.equal(p.helper.stats().scans, scans + 1, 'a scan within SCAN_SOON_MS of hub-open');
});

test('the hub gate closes the stalled-frame interval too: no scan from it while the hub is closed (S24 10.8 a)', () => {
    const intervals = [];
    const p = fakePage(2, MARKET, { setInterval: fn => { intervals.push(fn); return intervals.length; } });
    p.helper.addRowBadge({ mod: 'G', id: 'g', screens: ['market'], render: () => chip('G') });
    p.frame(SCAN_MS);
    assert.equal(intervals.length, 1, 'one interval, set at install');
    const scans = p.helper.stats().scans;
    p.helper.gate(false);
    for (let i = 0; i < 5; i++) {
        p.advance(SCAN_MS);
        intervals[0]();
    }
    assert.equal(p.helper.stats().scans, scans, 'no scan from the interval while closed');
    p.helper.gate(true);
    p.advance(SCAN_MS);
    intervals[0]();
    assert.equal(p.helper.stats().scans, scans + 1, 'open again, the interval scans');
});

test('scan and pass put-backs are counted on the timing line; a new or changed box is placed, not counted (phase 4 plan 5a g)', () => {
    const p = fakePage(1);
    p.helper.addRowBadge({ mod: 'E', id: 'e', screens: ['market'], render: () => chip('E') });
    p.frame(SCAN_MS);
    assert.equal(p.helper.stats().scanPutBacks, 0, 'the first placement is no put-back');
    const host = p.q(0, HOST_SELECTOR);
    const box = boxIn(host);
    host.removeChild(box);                           // the game drops the box and the hook misses it
    p.frame(SCAN_MS);
    assert.equal(boxIn(host), box, 'the scan put it back');
    assert.equal(p.helper.stats().scanPutBacks, 1);
    assert.equal(p.helper.stats().passPutBacks, 0);
    p.frame(STATS_MS);
    const line = p.reports.filter(r => r.startsWith('BEAST timing')).at(-1);
    assert.match(line, / scanPutBacks=1 passPutBacks=0$/);
});

test('a scan judges the next row by the slowest of the last ROW_WINDOW rows, not the last alone (phase 4 plan 5a c; S23 4c)', () => {
    const p = fakePage(9);
    // slow, fast, fast, slow...: judged by the last row, a fast row let a slow one in and the scan reached 2.2 ms
    p.helper.addRowBadge({ mod: 'S', id: 's', screens: ['market'], render: row => {
        p.advance(Number(String(row.slot).split('_').at(-1)) % 3 === 0 ? 0.9 : 0.2);
        return chip('s');
    } });
    p.frame(SCAN_MS);
    assert.ok(p.helper.stats().scanMax <= PASS_BUDGET_MS, `scanMax ${p.helper.stats().scanMax.toFixed(3)} ms`);
});
