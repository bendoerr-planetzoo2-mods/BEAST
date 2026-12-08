// Node test of BEAST's row-badge helper (js/beast/rowcore.js; phase 1 plan step 8; spec 4.7), on a small
// fake DOM with recycled rows: a row re-rendered with its children dropped gets its badges back in the same
// update, without the mods' code or a data read; one identity read per row per pass; two mods on one row.
// Run from the repo root:  node --test tests/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRows, screenSource, ROW_SELECTOR, HOST_SELECTOR, BOX_CLASS, PASS_MS, SCAN_MS, REWORK_MS, STATS_MS, MAX_ERRORS,
    REPAINT_MS, REPAINT_HOLD_MS, REPAINT_CLASS }
    from '../packs/BEAST/UI/UIGameface/js/beast/rowcore.js';
import { createBanner, MAX_LINES } from '../packs/BEAST/UI/UIGameface/js/beast/banner.js';

class El {
    constructor(className = '') {
        this.nodeType = 1;
        this.tagName = 'DIV';
        this.className = className;
        this.childNodes = [];
        this.parentNode = null;
        this.textContent = '';
        this.listeners = {};
        this.style = {};
        this._rect = null;
        this.classList = {
            contains: c => this.className.split(' ').includes(c),
            add: c => { if (!this.classList.contains(c)) this.className = `${this.className} ${c}`.trim(); },
            remove: c => { this.className = this.className.split(' ').filter(x => x !== c).join(' '); },
        };
    }
    getBoundingClientRect() {
        const r = this._rect || { x: 0, y: 0, w: 0, h: 0 };
        return { left: r.x, top: r.y, width: r.w, height: r.h };
    }
    appendChild(c) {
        if (c.parentNode) c.parentNode.removeChild(c);
        c.parentNode = this;
        this.childNodes.push(c);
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
    get childElementCount() { return this.childNodes.length; }
    addEventListener(name, fn) { this.listeners[name] = fn; }
    querySelectorAll(sel) {
        const cls = sel.slice(1);
        const out = [];
        const walk = n => {
            for (const c of n.childNodes) {
                if (c.classList.contains(cls)) out.push(c);
                walk(c);
            }
        };
        walk(this);
        return out;
    }
    querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
}

const MARKET = ['hubAnimalsData', 'animalMarketData', 'list'];
const STORAGE = ['hubAnimalsData', 'animalStorageData', 'list'];

// a page with n rows on one list; data: key "ctx/joined|prop" -> value
function fakePage(n = 3, list = MARKET) {
    let now = 1000;
    const frames = [];
    const data = new Map();
    let reads = 0;
    const reports = [];
    const root = new El('Page');
    const rowEls = [];
    for (let i = 0; i < n; i++) {
        const row = new El(ROW_SELECTOR.slice(1));
        row._component = { props: { context: [...list, i] } };
        const host = new El(HOST_SELECTOR.slice(1));
        host.appendChild(new El('Game_text'));
        row.appendChild(host);
        root.appendChild(row);
        rowEls.push(row);
        setAnimal(i, `Animal${i}`, list);
    }
    function setAnimal(i, name, l = list) {
        const k = [...l, i].join('/');
        data.set(`${k}|id`, `${name}#${i}`);
        data.set(`${k}|name`, name);
        data.set(`${k}|species`, 'Warthog');
        data.set(`${k}|auctionPrice`, 1000 + i);
        data.set(`${k}|auctionIsConservationCredits`, false);
        data.set(`${k}/genetics/longevity|value`, 50);
        data.set(`${k}|age`, 3);
    }
    const getValue = (ctx, prop) => {
        reads += 1;
        return data.get(`${ctx.join('/')}|${prop}`);
    };
    const options = {};
    const env = {
        options,
        source: screenSource(getValue),
        now: () => now,
        requestFrame: fn => frames.push(fn),
        setInterval: () => 0,
        document: { createElement: () => new El(), querySelectorAll: sel => root.querySelectorAll(sel), body: root },
        report: (mod, status, text) => reports.push([mod, status, text]),
        timeReattach: false,
    };
    const helper = createRows(env);
    // one animation frame, ms after the last
    function frame(ms = PASS_MS) {
        now += ms;
        const run = frames.splice(0);
        for (const fn of run) fn();
    }
    // the game re-renders a row (its data changed): afterUpdate for a component inside it
    const update = i => options.afterUpdate({ base: rowEls[i].querySelector(HOST_SELECTOR) });
    return {
        helper, env, options, data, rowEls, reports, frame, setAnimal, update,
        reads: () => reads,
        resetReads: () => { reads = 0; },
        box: i => rowEls[i].querySelector(HOST_SELECTOR).childNodes.find(c => c.className === BOX_CLASS) || null,
        host: i => rowEls[i].querySelector(HOST_SELECTOR),
        advance: ms => { now += ms; },
        root,
    };
}

// timers for the late repaint: run every one due by now
function timers(p) {
    const list = [];
    p.env.setTimeout = (fn, ms) => { list.push({ at: p.env.now() + ms, fn }); return list.length; };
    return {
        list,
        run() {
            let ran = 0;
            for (;;) {
                const due = list.filter(t => !t.done && t.at <= p.env.now());
                if (!due.length) return ran;
                for (const t of due) { t.done = true; t.fn(); ran += 1; }
            }
        },
    };
}

function badge(mod, id, order, counter, screens = ['market', 'storage'], extra = {}) {
    return {
        mod, id, order, screens, ...extra,
        render(row) {
            counter.n += 1;
            const el = new El(`${mod}_badge`);
            el.textContent = `${mod}:${row.get('name')}`;
            return el;
        },
    };
}

test('two mods on one row: one box, both badges in order, each mod called once per row', () => {
    const p = fakePage();
    const a = { n: 0 };
    const z = { n: 0 };
    assert.equal(p.helper.addRowBadge(badge('ZuluMod', 'z', 5, z)), true);
    assert.equal(p.helper.addRowBadge(badge('AlphaMod', 'a', 5, a)), true);
    p.frame();
    for (let i = 0; i < 3; i++) {
        const box = p.box(i);
        assert.ok(box, `row ${i} has BEAST's box`);
        assert.deepEqual(box.childNodes.map(c => c.textContent), [`AlphaMod:Animal${i}`, `ZuluMod:Animal${i}`], 'same order: order, then name');
    }
    assert.equal(a.n, 3);
    assert.equal(z.n, 3);
    assert.equal(p.host(0).childNodes[0].className, 'Game_text', "the game's own children untouched");
});

test('a re-render that drops the box gets it back in the same update, with no data read and no mod code', () => {
    const p = fakePage();
    const a = { n: 0 };
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a));
    p.frame();
    const box = p.box(1);
    p.host(1).removeChild(box);                    // preact re-renders the row and drops foreign children
    assert.equal(p.box(1), null);
    p.resetReads();
    p.options.afterUpdate({ base: p.host(1) });    // the same update's afterUpdate
    assert.equal(p.box(1), box, 'the cached box is back');
    assert.equal(p.reads(), 0, 'no DataStore read');
    assert.equal(a.n, 3, 'no mod code');
    // the game updates rows about 250 times a game frame (2.75): still nothing
    for (let k = 0; k < 250; k++) p.options.afterUpdate({ base: p.host(k % 3) });
    p.options.afterUpdate({ base: p.rowEls[0].parentNode });   // an update of the whole list
    assert.equal(p.reads(), 0);
    assert.equal(a.n, 3);
    assert.equal(p.helper.stats().reattach, 1);
});

test('with a microtask queue, updates only note their rows; each row is checked once, after the render (S25)', () => {
    const p = fakePage();
    const tasks = [];
    p.env.queueMicrotask = fn => tasks.push(fn);
    const a = { n: 0 };
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a));
    p.frame();
    const box = p.box(1);
    p.host(1).removeChild(box);                    // preact re-renders the row and drops foreign children
    for (let k = 0; k < 50; k++) p.options.afterUpdate({ base: p.host(k % 3) });
    assert.equal(tasks.length, 1, 'one microtask for the whole render');
    assert.equal(p.box(1), null, 'not yet: the rows are checked when the render ends');
    tasks.shift()();
    assert.equal(p.box(1), box, 'back after the render, before the frame is drawn');
    assert.equal(p.helper.stats().reattach, 1);
    assert.equal(a.n, 3, 'no mod code');
    p.options.afterUpdate({ base: p.host(0) });
    assert.equal(tasks.length, 1, 'the next render queues again');
});

test('a pass reads only the rows that updated, one id each; mod code only when the animal changes', () => {
    const p = fakePage();
    const a = { n: 0 };
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a));
    p.frame();                                     // the first scan: every row
    assert.equal(a.n, 3);
    p.resetReads();
    p.frame();
    p.frame();
    assert.equal(p.reads(), 0, 'no updates, no scan due: nothing read');
    p.update(0);
    p.update(2);
    p.frame();
    assert.equal(p.reads(), 2, 'two rows updated: one id read each');
    assert.equal(a.n, 3, 'same animals: no mod code');
    p.setAnimal(1, 'Recycled');                    // the Repeater puts another animal in row 1, and re-renders it
    p.update(1);
    p.resetReads();
    p.frame();
    assert.equal(p.reads(), 2, "its id, and the mod's own read of the name");
    assert.equal(a.n, 4, 'only the changed row is worked out');
    assert.equal(p.box(1).childNodes[0].textContent, 'AlphaMod:Recycled');
});

test('a scan every SCAN_MS finds rows that never updated; an empty page costs two scans a second', () => {
    const p = fakePage(2);
    const a = { n: 0 };
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a));
    p.frame();
    p.setAnimal(1, 'Quiet');                       // changed with no update (as a row mounted without one)
    p.frame();
    assert.equal(a.n, 2, 'not seen before the scan');
    p.advance(SCAN_MS);
    p.frame();
    assert.equal(a.n, 3, 'the scan sees it');
    const q = fakePage(0);
    q.helper.addRowBadge(badge('AlphaMod', 'a', 0, { n: 0 }));
    for (let k = 0; k < 125; k++) q.frame(8);      // one second of page frames at 125 fps
    const st = q.helper.stats();
    assert.equal(st.passes, 0, 'no updated rows: no passes');
    assert.ok(st.scans >= 2 && st.scans <= 3, `scans in a second: ${st.scans}`);
});

test('passes are capped at one every PASS_MS, however fast the page draws (2.76)', () => {
    const p = fakePage();
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, { n: 0 }));
    p.frame();
    const n0 = p.helper.stats().passes;
    for (let k = 0; k < 10; k++) {                 // a page at 250 fps whose rows update every frame (the Market, 2.75)
        p.update(k % 3);
        p.frame(4);
    }
    assert.equal(p.helper.stats().passes - n0, 2, '40 ms of page frames: 2 passes');
});

test('screens: a storage-only badge stays off market rows; rows on other lists get nothing', () => {
    const p = fakePage(2, MARKET);
    const s = { n: 0 };
    p.helper.addRowBadge(badge('StoreMod', 's', 0, s, ['storage']));
    p.frame();
    assert.equal(s.n, 0);
    assert.equal(p.box(0), null, 'no empty box on the row');
    const q = fakePage(2, ['hubAnimalsData', 'animalHistoryData', 'list']);
    q.helper.addRowBadge(badge('AlphaMod', 'a', 0, s));
    q.frame();
    assert.equal(q.box(0), null, 'a list that is neither Trading nor Storage');
    const r = fakePage(2, STORAGE);
    r.helper.addRowBadge(badge('StoreMod', 's', 0, s, ['storage']));
    r.frame();
    assert.ok(r.box(0), 'storage rows get it');
    r.rowEls[0]._component.props.context = ['hubAnimalsData', 'animalHistoryData', 'list', 0];
    r.update(0);
    r.frame();
    assert.equal(r.box(0), null, 'a row moved to another list loses the box');
});

test("a mod's badge that throws: reported, off after MAX_ERRORS; the other mod's badge stays", () => {
    const p = fakePage(1);
    const a = { n: 0 };
    p.helper.addRowBadge({ mod: 'BadMod', id: 'b', screens: ['market'], render() { throw new Error('bad render'); } });
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a));
    for (let k = 0; k < MAX_ERRORS + 2; k++) {
        p.setAnimal(0, `Animal${k}x`);
        p.update(0);
        p.frame();
    }
    const bad = p.reports.filter(r => r[0] === 'BadMod');
    assert.equal(bad.length, 2, 'the first error and the switch-off');
    assert.match(bad[0][2], /badge b: bad render/);
    assert.match(bad[1][2], /switched off after 3 errors/);
    assert.equal(p.box(0).childNodes.length, 1);
    assert.match(p.box(0).childNodes[0].textContent, /^AlphaMod:/);
});

test('every REWORK_MS every row is worked out again; a mod can add identity values', () => {
    const p = fakePage(2);
    const a = { n: 0 };
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a, ['market'], { identity: ['age'] }));
    assert.ok(p.helper.identityFields().includes('age'));
    p.frame();
    assert.equal(a.n, 2);
    p.data.set(`${[...MARKET, 0].join('/')}|age`, 4);
    p.update(0);
    p.frame();
    assert.equal(a.n, 3, "a change in a mod's identity value redoes the row");
    p.advance(REWORK_MS);
    p.frame();
    assert.equal(a.n, 5, 'all rows after REWORK_MS');
});

test('timing is reported every STATS_MS through BEAST_Report (C14)', () => {
    const p = fakePage(2);
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, { n: 0 }));
    p.frame();
    p.host(0).removeChild(p.box(0));
    p.options.afterUpdate({ base: p.host(0) });
    p.advance(STATS_MS);
    p.frame();
    const t = p.reports.find(r => r[1] === 'timing');
    assert.ok(t, 'a timing report');
    assert.equal(t[0], 'BEAST');
    assert.match(t[2], /^window=\d+ passes=\d+ passMs=[\d.]+ passMax=[\d.]+ scans=\d+ scanMs=[\d.]+ scanMax=[\d.]+ queryMs=[\d.]+ queryMax=[\d.]+ rowMax=[\d.]+ rowMod=\S+ calls=\d+ callMs=[\d.]+ reattach=1 reattachMs=-1 repaints=\d+ repaintMs=[\d.]+ refreshes=\d+ refreshMod=\S+ putBackMs=[\d.]+ putBackMax=[\d.]+ scanPutBacks=\d+ passPutBacks=\d+$/);
});

test('the source is replaceable (plan 3.6)', () => {
    const p = fakePage(1);
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, { n: 0 }));
    const base = p.helper.rowSource();
    p.helper.setRowSource({ ...base, name: 'layer', get: (ctx, prop) => (prop === 'name' ? 'FromLayer' : base.get(ctx, prop)) });
    p.frame();
    assert.equal(p.box(0).childNodes[0].textContent, 'AlphaMod:FromLayer');
});

test('bad registrations are refused and reported', () => {
    const p = fakePage(1);
    assert.equal(p.helper.addRowBadge({ mod: 'X', id: 'x', screens: ['zoo'], render() {} }), false);
    assert.equal(p.helper.addRowBadge({ mod: 'X', id: 'x', screens: ['market'] }), false);
    assert.equal(p.helper.addRowBadge(badge('X', 'x', 0, { n: 0 })), true);
    assert.equal(p.helper.addRowBadge(badge('X', 'x', 0, { n: 0 })), false);
    assert.equal(p.reports.filter(r => r[1] === 'fail').length, 3);
});

test('the error banner keeps the last MAX_LINES messages; a click closes it', () => {
    const body = new El('body');
    let fn = null;
    const b = createBanner({
        document: { createElement: () => new El(), body },
        setTimeout: f => { fn = f; return 1; },
        clearTimeout: () => {},
    });
    for (let k = 0; k < MAX_LINES + 2; k++) b.show('GeneLensMaster', `problem ${k}`);
    const el = body.childNodes[0];
    assert.equal(el.className, 'BEAST_banner');
    assert.equal(el.childNodes.length, MAX_LINES);
    assert.equal(el.childNodes[MAX_LINES - 1].textContent, `GeneLensMaster: problem ${MAX_LINES + 1}`);
    el.listeners.click();
    assert.equal(body.childNodes.length, 0);
    b.show('GeneLensMaster', 'again');
    fn();
    assert.equal(body.childNodes.length, 0, 'closes itself after BANNER_MS');
});

test('a pass stops working rows out after PASS_BUDGET_MS; the rest follow in the next passes (5.4b)', async () => {
    const { PASS_BUDGET_MS } = await import('../packs/BEAST/UI/UIGameface/js/beast/rowcore.js');
    const p = fakePage(10);
    const a = { n: 0 };
    // each render costs 1 ms of the page's time (Gene Lens's badges, now Gene Lens Master's, cost about 0.25 ms in S18)
    p.helper.addRowBadge({ mod: 'SlowMod', id: 's', screens: ['market'], render(row) { a.n += 1; p.advance(1); const el = new El('Slow'); el.textContent = String(row.get('name')); return el; } });
    p.frame();
    assert.equal(a.n, PASS_BUDGET_MS, 'the first scan works out as many rows as fit in the budget');
    let frames = 0;
    while (a.n < 10 && frames < 20) { p.frame(); frames += 1; }
    assert.equal(a.n, 10, 'the rest follow in the next passes');
    assert.ok(frames <= 5, `in ${frames} more frames`);
    assert.ok(p.helper.stats().passMax <= PASS_BUDGET_MS, `no pass longer than the budget (plan 12.3 a): ${p.helper.stats().passMax}`);
    for (let i = 0; i < 10; i++) assert.ok(p.box(i), `row ${i} has its badge`);
});

test('an update outside a row searches nothing; a scan follows within SCAN_SOON_MS (S18 D1)', async () => {
    const { SCAN_SOON_MS } = await import('../packs/BEAST/UI/UIGameface/js/beast/rowcore.js');
    const p = fakePage();
    const a = { n: 0 };
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a));
    p.frame();                                     // the first scan: every row
    const list = p.rowEls[0].parentNode;
    let searches = 0;
    const search = list.querySelectorAll.bind(list);
    list.querySelectorAll = sel => { searches += 1; return search(sel); };
    p.setAnimal(1, 'Sorted');                      // the list re-sorted: new animals, rows not updated one by one
    for (let k = 0; k < 50; k++) p.options.afterUpdate({ base: list });   // the list and its parents update
    assert.equal(searches, 0, 'no search for rows in the hook');
    p.frame();
    assert.equal(a.n, 3, 'not before SCAN_SOON_MS');
    p.advance(SCAN_SOON_MS);
    p.frame();
    assert.equal(searches, 1, 'one scan');
    assert.equal(a.n, 4, 'the scan sees the new animal');
    assert.equal(p.box(1).childNodes[0].textContent, 'AlphaMod:Sorted');
    p.advance(SCAN_SOON_MS);
    p.frame();
    assert.equal(searches, 1, 'no update since: no early scan');
});

test('no rows at the last scan: the hook returns at once (S18 D1: the franchise screens)', () => {
    const q = fakePage(0);
    q.helper.addRowBadge(badge('AlphaMod', 'a', 0, { n: 0 }));
    q.frame();                                     // the first scan: no rows
    let touched = 0;
    const menu = { get base() { touched += 1; return new El('Menu'); } };
    for (let k = 0; k < 1000; k++) q.options.afterUpdate(menu);
    assert.equal(touched, 0, 'not even the component read');
    q.frame();
    assert.equal(q.helper.stats().scans, 1, 'no extra scan');
});

test('a component inside a row is looked up once; an element not yet in the page is looked up again', () => {
    const p = fakePage();
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, { n: 0 }));
    p.frame();
    let walks = 0;
    const host = p.host(0);
    const timer = new El('Timer');
    const parent = { get parentNode() { walks += 1; return host; }, classList: { contains: () => false } };
    timer.parentNode = parent;                     // a timer label inside row 0, one level down
    const component = { base: timer };
    for (let k = 0; k < 100; k++) p.options.afterUpdate(component);
    assert.equal(walks, 1, 'the row is remembered for the component');
    p.frame();                                     // the pass over row 0
    const loose = new El('Loose');                 // rendered, not yet in the page
    const later = { base: loose };
    p.options.afterUpdate(later);
    p.host(1).appendChild(loose);                  // then mounted into row 1
    p.resetReads();
    p.options.afterUpdate(later);
    p.frame();
    assert.equal(p.reads(), 1, "row 1 marked for the next pass: one id read");
});

test('a host the game replaced (left in a detached part that still has a parent) is found anew in its row (S18 B4)', () => {
    const p = fakePage(2);
    const a = { n: 0 };
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a));
    p.frame();
    const row = p.rowEls[0];
    const oldHost = p.host(0);
    const box = p.box(0);
    assert.ok(box, 'the badge is in the first host');
    const detached = new El('ListItem_content');   // the game re-renders the list item: the old part leaves the row
    detached.appendChild(oldHost);
    const newHost = new El(HOST_SELECTOR.slice(1));
    row.appendChild(newHost);
    assert.equal(oldHost.parentNode, detached, 'the old host still has a parent');
    p.update(0);                                   // the row's own update
    p.frame();
    assert.equal(box.parentNode, newHost, 'the box moved to the host now in the row');
    assert.equal(a.n, 2, 'same animal: no mod code');
});

test('a box whose badges changed is repainted REPAINT_MS later: one overlay over the changed boxes, gone after REPAINT_HOLD_MS (spec 2.78)', () => {
    const p = fakePage();
    const t = timers(p);
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, { n: 0 }));
    p.frame();
    [[300, 327, 157, 84], [300, 420, 165, 84], [300, 513, 160, 84]].forEach(([x, y, w, h], i) => { p.box(i)._rect = { x, y, w, h }; });
    const overlays = () => p.root.childNodes.filter(c => c.className === REPAINT_CLASS);
    p.advance(REPAINT_MS[0] - 1);
    t.run();
    assert.equal(overlays().length, 0, 'nothing before REPAINT_MS');
    p.advance(1);
    t.run();
    assert.equal(overlays().length, 1, 'one overlay for all three boxes');
    const o = overlays()[0];
    assert.ok(o.style.cssText.includes('left:300px;top:327px;width:165px;height:270px;'), o.style.cssText);
    assert.ok(o.style.cssText.includes('pointer-events:none') && o.style.cssText.includes('rgba(0,0,0,0.02)'));
    p.advance(REPAINT_HOLD_MS);
    t.run();
    assert.equal(overlays().length, 0, 'removed after REPAINT_HOLD_MS');
    p.advance(REPAINT_MS[1] - REPAINT_MS[0] - REPAINT_HOLD_MS);
    t.run();
    assert.equal(overlays().length, 1, 'and again at the second REPAINT_MS');
    assert.equal(p.helper.stats().repaints, 2);
});

test('the repaint method (S24 10.8 e): off makes none; opacity for REPAINT_HOLD_MS, the row\'s own value put back; no overlay', () => {
    const p = fakePage();
    const t = timers(p);
    const overlays = () => p.root.childNodes.filter(c => c.className === REPAINT_CLASS);
    assert.equal(p.helper.setRepaint('bogus'), 'overlay', 'an unknown method is refused');
    assert.equal(p.helper.setRepaint('class'), 'overlay', 'class is gone: S25 showed it did not draw the missing text');
    assert.equal(p.helper.setRepaint('off'), 'off');
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, { n: 0 }));
    p.frame();
    [0, 1, 2].forEach(i => { p.box(i)._rect = { x: 10, y: 10 + 90 * i, w: 100, h: 80 }; });
    p.advance(REPAINT_MS[1]);
    t.run();
    assert.equal(overlays().length, 0, 'off: no overlay');
    assert.equal(p.helper.stats().repaints, 0, 'off: no repaint');
    assert.equal(p.helper._repaintsQueued(), 0, 'off: the queue is spent');

    p.helper.setRepaint('opacity');
    p.rowEls[1].style.opacity = '0.5';             // the row's own inline value (Kitten on #58)
    p.setAnimal(1, 'Third');
    p.update(1);
    p.frame();
    p.advance(REPAINT_MS[0]);
    t.run();
    assert.equal(p.rowEls[1].style.opacity, '0.99', 'opacity: on the changed row');
    assert.equal(p.rowEls[0].style.opacity, undefined, 'opacity: not on an unchanged row');
    p.advance(REPAINT_HOLD_MS);
    t.run();
    assert.equal(p.rowEls[1].style.opacity, '0.5', "opacity: the row's own value back after REPAINT_HOLD_MS");
    assert.equal(overlays().length, 0, 'opacity: no overlay');
    assert.ok(p.helper.stats().repaints >= 1, 'opacity counts as a repaint');
});

test('no change, no repaint; a box gone from the page or without a size is skipped', () => {
    const p = fakePage();
    const t = timers(p);
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, { n: 0 }));
    p.frame();
    p.box(0)._rect = { x: 10, y: 20, w: 100, h: 50 };
    p.rowEls[1].querySelector(HOST_SELECTOR).removeChild(p.box(1));    // gone before the repaint
    p.advance(REPAINT_MS[0]);
    t.run();
    p.advance(REPAINT_MS[1] - REPAINT_MS[0] + REPAINT_HOLD_MS);
    t.run();
    assert.equal(p.helper.stats().repaints, 2, 'row 0 only (row 2 has no size), at both times');
    p.advance(REPAINT_HOLD_MS);
    t.run();
    assert.ok(p.root.childNodes.every(c => c.className !== REPAINT_CLASS), 'no overlay left');
    let queued = p.helper._repaintsQueued();
    p.frame(SCAN_MS);
    assert.ok(p.box(1) && p.helper._repaintsQueued() > queued, "the scan puts row 1's box back, and that move queues a repaint");
    queued = p.helper._repaintsQueued();
    p.update(0);
    p.frame();
    assert.equal(p.helper._repaintsQueued(), queued, 'a re-render with the same animal queues nothing');
    p.setAnimal(0, 'Other');
    p.update(0);
    p.frame();
    assert.ok(p.helper._repaintsQueued() > queued, 'a new animal on the row queues a repaint');
});

test('a rework that gives the same badge keeps the element on the row and queues no repaint; a changed value replaces it', () => {
    const p = fakePage();
    const t = timers(p);
    p.helper.addRowBadge({
        mod: 'AlphaMod', id: 'a', screens: ['market'],
        render(row) {
            const el = new El('AlphaMod_badge');
            el.textContent = `${row.get('name')} age ${row.get('age')}`;
            return el;
        },
    });
    p.frame();
    const first = p.box(0).childNodes[0];
    const queued = p.helper._repaintsQueued();
    p.frame(REWORK_MS);
    assert.equal(p.box(0).childNodes[0], first, 'the same element stays');
    assert.equal(p.helper._repaintsQueued(), queued, 'nothing changed on screen: no repaint');
    t.run();                                   // the first render's repaints, long due, ran
    const after = p.helper._repaintsQueued();
    p.data.set(`${['hubAnimalsData', 'animalMarketData', 'list', 0].join('/')}|age`, 4);
    p.frame(REWORK_MS);
    assert.notEqual(p.box(0).childNodes[0], first, 'a changed value: a new element');
    assert.equal(p.box(0).childNodes[0].textContent, 'Animal0 age 4');
    assert.ok(p.helper._repaintsQueued() > after, 'and its repaint queued');
    assert.ok(t.list.length > 0);
});

test('a row that throws in a pass is reported once and the pass goes on to the other rows (review B)', () => {
    const p = fakePage(3);
    const a = { n: 0 };
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a));
    p.frame();
    const before = a.n;
    Object.defineProperty(p.rowEls[0], '_component', { get() { throw new Error('row 0 is broken'); } });
    p.setAnimal(0, 'New0');
    p.setAnimal(2, 'New2');
    p.update(0);
    p.update(2);
    p.frame();
    assert.equal(p.reports.filter(r => r[1] === 'fail' && r[2].includes('row 0 is broken')).length, 1, 'reported once');
    assert.ok(p.box(2).childNodes[0].textContent === 'AlphaMod:New2' && a.n > before, 'row 2 still worked out in the same pass');
});

// an element whose DOM lists its attributes, as a browser's does
function withAttrs(el, attrs) {
    const list = Object.entries(attrs).map(([name, value]) => ({ name, value }));
    el.attributes = { length: list.length, item: i => list[i] };
    el.getAttribute = n => (n in attrs ? attrs[n] : null);
    return el;
}

test('a rebuilt badge that differs only in an attribute replaces the old one; equal attributes keep it (review C)', () => {
    const p = fakePage(1);
    let tier = '3';
    p.helper.addRowBadge({
        mod: 'AlphaMod', id: 'a', screens: ['market'],
        render() {
            const el = new El('AlphaMod_badge');
            el.textContent = 'same text';
            return withAttrs(el, { class: 'AlphaMod_badge', 'data-tier': tier });
        },
    });
    p.frame();
    const first = p.box(0).childNodes[0];
    p.frame(REWORK_MS);
    assert.equal(p.box(0).childNodes[0], first, 'equal attributes: the element stays');
    tier = '4';
    p.frame(REWORK_MS);
    assert.notEqual(p.box(0).childNodes[0], first, 'data-tier changed: a new element, though class and text are the same');
    assert.equal(p.box(0).childNodes[0].getAttribute('data-tier'), '4');
});

test('passes and scans stop before a row that would pass PASS_BUDGET_MS, judged by the last row (plan 12.3 a; Old Man on #46)', async () => {
    const { PASS_BUDGET_MS } = await import('../packs/BEAST/UI/UIGameface/js/beast/rowcore.js');
    const p = fakePage(10);
    const a = { n: 0 };
    // 0.8 ms a row: the old check (before each row, on the time spent) looked at 3 rows, 2.4 ms
    p.helper.addRowBadge({ mod: 'SlowMod', id: 's', screens: ['market'], render(row) { a.n += 1; p.advance(0.8); const el = new El('Slow'); el.textContent = String(row.get('name')); return el; } });
    let frames = 0;
    while (a.n < 10 && frames < 30) { p.frame(); frames += 1; }
    assert.equal(a.n, 10, 'every row worked out');
    const st = p.helper.stats();
    assert.ok(st.passMax <= PASS_BUDGET_MS, `no pass over the budget: ${st.passMax}`);
    assert.ok(st.scanMax <= PASS_BUDGET_MS, `no scan over the budget: ${st.scanMax}`);
});

test('a content change while the box waits for an older set still gets its own repaints about 2.5 s later (Kitten on #47)', () => {
    const p = fakePage();
    const t = timers(p);
    const a = { n: 0 };
    p.helper.addRowBadge(badge('AlphaMod', 'a', 0, a));
    p.frame();
    p.box(0)._rect = { x: 10, y: 20, w: 100, h: 50 };
    const overlays = () => p.root.childNodes.filter(c => c.className === REPAINT_CLASS);
    p.advance(REPAINT_MS[0]);
    t.run();                                  // the first set's 2.5 s repaint; its 5 s entry still pending
    const first = p.helper.stats().repaints;
    p.advance(4000 - REPAINT_MS[0]);          // 4 s after the first queue: the row's animal changes
    p.setAnimal(0, 'Other');
    p.update(0);
    p.frame();
    p.box(0)._rect = { x: 10, y: 20, w: 100, h: 50 };
    p.advance(REPAINT_MS[1] - 4000);          // the old set's 5 s entry: 1 s after the change
    t.run();
    p.advance(REPAINT_MS[0] - (REPAINT_MS[1] - 4000));   // 2.5 s after the change
    t.run();
    assert.ok(p.helper.stats().repaints >= first + 2, `a repaint about 2.5 s after the change too: ${p.helper.stats().repaints - first}`);
    assert.ok(overlays().length >= 1, 'its overlay is up');
});
