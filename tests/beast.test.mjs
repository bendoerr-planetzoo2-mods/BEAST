// Node test of js/beast/beast.js (phase 1 plan step 5; spec 4.4): the list by push and by ask; a second
// list (ready firing twice, 2.58) imports nothing again; a failing import; an import that never settles;
// reports held until Lua listens, "BEAST started" first (stage e).
// Run from the repo root:  node --test tests/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createPage, modsLine, ASK_MS, GIVE_UP_MS, LOAD_MS, LINE_MS, VERSION, report as moduleReport, page as modulePage } from '../packs/BEAST/UI/UIGameface/js/beast/beast.js';

// a page with a fake engine and a clock that moves only when told
function fakePage(scripts = {}, extra = {}) {
    let now = 0;
    let nextId = 1;
    const timers = new Map(); // id -> { at, fn, every }
    const handlers = {};
    const sent = [];
    const imported = [];
    const styles = [];
    const env = {
        engine: {
            on: (name, fn) => { handlers[name] = fn; },
            trigger: (name, arg) => { sent.push([name, arg]); },
        },
        now: () => now,
        setInterval: (fn, n) => { const id = nextId++; timers.set(id, { at: now + n, fn, every: n }); return id; },
        clearInterval: id => timers.delete(id),
        setTimeout: (fn, n) => { const id = nextId++; timers.set(id, { at: now + n, fn }); return id; },
        clearTimeout: id => timers.delete(id),
        importScript: path => {
            imported.push(path);
            const s = scripts[path] || { ms: 5 };
            if (s.never) return new Promise(() => {});
            return new Promise((resolve, reject) => {
                env.setTimeout(() => (s.fail ? reject(new Error(s.fail)) : resolve(s.module || {})), s.ms);
            });
        },
        addStyle: (path, onError) => {
            styles.push(path);
            if (path.includes('missing')) onError(new Error('failed to load'));
        },
        showLine: (text, n) => { lines.push([text, n]); },
    };
    const lines = [];
    const settle = () => new Promise(r => setImmediate(r));
    // move the clock in 1 ms steps, running due timers and letting promises settle
    async function advance(n) {
        for (let i = 0; i < n; i++) {
            now += 1;
            for (const [id, t] of [...timers]) {
                if (timers.has(id) && t.at <= now) {
                    if (t.every) t.at += t.every;
                    else timers.delete(id);
                    t.fn();
                }
            }
            await settle();
        }
        await settle();
    }
    Object.assign(env, extra);
    const p = createPage(env);
    return {
        p, env, sent, imported, styles, advance, lines,
        deliver: (name, arg) => handlers[name](arg),
        reports: () => sent.filter(e => e[0] === 'BEAST_Report').map(e => e[1]),
        asks: () => sent.filter(e => e[0] === 'BEAST_Hello').length,
    };
}

const LIST = {
    where: 'hub', via: 'push', beast: '0.1.0',
    mods: [
        { name: 'AlphaMod', version: '0.1.0', css: ['css/mods/alpha.css'], scripts: ['js/mods/alpha/a.js', 'js/mods/alpha/b.js'] },
        { name: 'ZuluMod', version: '0.2.0', css: [], scripts: ['js/mods/zulu/z.js'] },
    ],
};

test('the list by push: reports wait for it, "BEAST started" first, mods load in order', async () => {
    const f = fakePage();
    f.p.start();
    f.p.report('Early', 'info', 'before the list');
    await f.advance(10);
    assert.equal(f.reports().length, 0, 'nothing is sent before a list arrives (Lua not listening yet)');
    f.deliver('BEAST_List', LIST);
    assert.equal(f.imported.length, 0, 'nothing loads inside the engine.on handler');
    await f.advance(ASK_MS + 50);
    const r = f.reports();
    assert.match(r[0], /^Early\tinfo\tbefore the list$/, 'queued reports are flushed first');
    assert.match(r[1], new RegExp(`^BEAST\tstarted\tbeast.js ${VERSION} on the hub page: 2 mods via push`));
    assert.deepEqual(f.imported, ['js/mods/alpha/a.js', 'js/mods/alpha/b.js', 'js/mods/zulu/z.js']);
    assert.deepEqual(f.styles, ['css/beast/fieldkit.css', 'css/mods/alpha.css'], 'the field kit first, then each mod stylesheet');
    assert.match(r[2], /^AlphaMod\tloaded\t0\.1\.0: 3 files in /);
    assert.match(r[3], /^ZuluMod\tloaded\t0\.2\.0: 1 files in /);
    assert.match(r[4], /^BEAST\tloaded\t2 of 2 mods loaded on the hub page; imports took .* ms, BEAST's own page work .* ms$/);
    assert.equal(f.p.page().where, 'hub');
    assert.equal(f.p.page().status.get('ZuluMod'), 'loaded');
});

test('the list by ask: BEAST_Hello every ASK_MS until it arrives', async () => {
    const f = fakePage();
    f.p.start();
    await f.advance(ASK_MS * 3);
    assert.equal(f.asks(), 3);
    assert.equal(f.sent.find(e => e[0] === 'BEAST_Hello')[1], VERSION);
    f.deliver('BEAST_List', { ...LIST, via: 'ask' });
    await f.advance(ASK_MS * 4);
    assert.equal(f.asks(), 3, 'no more asks once the list is in');
    assert.match(f.reports()[0], /via ask .* 3 asks$/);
    assert.equal(f.imported.length, 3);
});

test('a second list (ready firing again, 2.58) loads nothing again', async () => {
    const f = fakePage();
    f.p.start();
    f.deliver('BEAST_List', LIST);
    f.deliver('BEAST_List', { ...LIST, via: 'ask' });
    await f.advance(ASK_MS + 50);
    f.deliver('BEAST_List', LIST);
    await f.advance(100);
    assert.deepEqual(f.imported, ['js/mods/alpha/a.js', 'js/mods/alpha/b.js', 'js/mods/zulu/z.js'], 'each script imported once');
    assert.deepEqual(f.styles, ['css/beast/fieldkit.css', 'css/mods/alpha.css'], 'each stylesheet added once');
    assert.equal(f.p.page().extraLists, 2);
    assert.equal(f.reports().filter(l => l.startsWith('BEAST\tstarted')).length, 1);
});

test('a failing import: that mod fails, the next one loads', async () => {
    const f = fakePage({ 'js/mods/alpha/a.js': { ms: 3, fail: 'SyntaxError: bad token' } });
    f.p.start();
    f.deliver('BEAST_List', LIST);
    await f.advance(ASK_MS + 100);
    const r = f.reports();
    assert.match(r.find(l => l.startsWith('AlphaMod')), /^AlphaMod\tfail\tjs\/mods\/alpha\/a\.js: SyntaxError: bad token$/);
    assert.ok(f.imported.includes('js/mods/alpha/b.js'), "the mod's other script still loads");
    assert.match(r.find(l => l.startsWith('ZuluMod')), /^ZuluMod\tloaded/);
    assert.match(r.at(-1), /1 of 2 mods loaded/);
    assert.equal(f.p.page().status.get('AlphaMod'), 'failed');
});

test('an import that never settles is given up after LOAD_MS; the next mod then loads', async () => {
    const f = fakePage({ 'js/mods/alpha/b.js': { never: true } });
    f.p.start();
    f.deliver('BEAST_List', LIST);
    await f.advance(ASK_MS + LOAD_MS - 100);
    assert.ok(!f.imported.includes('js/mods/zulu/z.js'), 'waiting on the stuck import');
    await f.advance(200);
    assert.ok(f.imported.includes('js/mods/zulu/z.js'), 'the next mod loads after the limit');
    await f.advance(50);
    assert.match(f.reports().find(l => l.startsWith('AlphaMod')), new RegExp(`js/mods/alpha/b\\.js timed out after ${LOAD_MS} ms`));
    assert.match(f.reports().find(l => l.startsWith('ZuluMod')), /^ZuluMod\tloaded/);
});

test('a missing stylesheet is reported and blocks nothing', async () => {
    const f = fakePage();
    f.p.start();
    f.deliver('BEAST_List', { where: 'park', via: 'push', mods: [{ name: 'Styled', version: '1', css: ['css/mods/missing.css'], scripts: ['js/mods/s/s.js'] }] });
    await f.advance(ASK_MS + 50);
    assert.ok(f.reports().some(l => /^Styled\tfail\tstylesheet css\/mods\/missing\.css: failed to load$/.test(l)));
    assert.deepEqual(f.imported, ['js/mods/s/s.js']);
});

test('no list within GIVE_UP_MS: asking stops, a late list still loads', async () => {
    const f = fakePage();
    f.p.start();
    await f.advance(GIVE_UP_MS + ASK_MS * 2);
    const nAsks = f.asks();
    await f.advance(ASK_MS * 4);
    assert.equal(f.asks(), nAsks, 'no asks after giving up');
    assert.equal(f.reports().length, 0, 'the give-up report waits for Lua to listen');
    f.deliver('BEAST_List', LIST);
    await f.advance(ASK_MS + 50);
    const r = f.reports();
    assert.match(r[0], /^BEAST\tfail\tno list from BEAST's Lua within 30 s; still listening$/);
    assert.match(r[1], /^BEAST\tstarted/);
    assert.equal(f.imported.length, 3);
});

test('lists that aren\'t one are reported and ignored; a JSON string and an object for an empty table work', async () => {
    const f = fakePage();
    f.p.start();
    f.deliver('BEAST_List', 42);
    f.deliver('BEAST_List', 'not json');
    f.deliver('BEAST_List', JSON.stringify({ where: 'park', via: 'ask', mods: {} }));
    await f.advance(ASK_MS + 50);
    const r = f.reports();
    assert.match(r[0], /^BEAST\tfail\ta list that isn't one: number$/);
    assert.match(r[1], /^BEAST\tfail\ta list that isn't one: not json$/);
    assert.match(r[2], /^BEAST\tstarted\tbeast\.js .* on the park page: 0 mods via ask/);
    assert.match(r[3], /0 of 0 mods loaded on the park page/);
});

test('report fields: tabs and newlines become spaces, long text is cut', async () => {
    const f = fakePage();
    f.p.start();
    f.deliver('BEAST_List', { where: 'hub', mods: [] });
    await f.advance(ASK_MS + 10);
    f.p.report('Mod\tName', 'info', 'a\tb\nc' + 'x'.repeat(1000));
    const line = f.reports().at(-1).split('\t');
    assert.equal(line.length, 3);
    assert.equal(line[0], 'Mod Name');
    assert.equal(line[2].slice(0, 5), 'a b c');
    assert.equal(line[2].length, 400);
});

test('the loaded-mods line (4.6): on the hub page only, with failed and skipped mods', async () => {
    const f = fakePage({ 'js/mods/zulu/z.js': { ms: 2, fail: 'boom' } });
    f.p.start();
    f.deliver('BEAST_List', { ...LIST, skipped: [{ name: 'GoneMod', why: 'its overlay Gone/UI/GoneUI failed: LoadOverlay failed: no such overlay Gone/UI/GoneUI' }] });
    await f.advance(ASK_MS + 50);
    assert.equal(f.lines.length, 1);
    assert.equal(f.lines[0][0], 'BEAST 0.1: AlphaMod 0.1, ZuluMod 0.2 (failed), GoneMod (skipped: its overlay Gone/UI/GoneUI failed: LoadOverlay failed: no...)');
    assert.equal(f.lines[0][1], LINE_MS);
    const g = fakePage();
    g.p.start();
    g.deliver('BEAST_List', { ...LIST, where: 'park' });
    await g.advance(ASK_MS + 50);
    assert.equal(g.lines.length, 0, 'no line on the park page');
    assert.equal(modsLine({ beast: '1.0.0', mods: [], skipped: [] }, new Map()), 'BEAST 1: no mods');
    assert.equal(modsLine({ beast: '0.10.0', mods: [{ name: 'A', version: '2.3.1' }], skipped: [] }, new Map()), 'BEAST 0.10: A 2.3.1');
});

test('without the game\'s engine the module starts nothing; its exports are safe to call', () => {
    assert.equal(globalThis.engine, undefined);
    moduleReport('X', 'info', 'nobody listens');
    assert.equal(modulePage().where, null);
    assert.equal(modulePage().version, VERSION);
});

test('the loaded-mods line follows the game\'s Build label (S17 8.3)', async () => {
    const { createModsLine, LABEL_SELECTOR, FALLBACK_MS, LINE_MS: FALLBACK_LINE_MS } = await import('../packs/BEAST/UI/UIGameface/js/beast/modsline.js');
    let now = 0;
    const timers = [];
    let label = null;
    const body = { children: [], appendChild(c) { this.children.push(c); } };
    const mk = () => ({ style: {}, classList: { contains: () => false } });
    const doc = { body, createElement: () => mk(), querySelector: sel => (sel === LABEL_SELECTOR ? label : null) };
    const env = { document: doc, now: () => now, setInterval: fn => { timers.push(fn); return timers.length; }, clearInterval: () => { timers.length = 0; }, setTimeout: (fn, n) => { timers.push(() => { if (now >= n) fn(); }); } };
    const tick = () => timers.slice().forEach(fn => fn());
    const line = createModsLine(env);
    line.show('BEAST 0.1: ThirdTest 0.1');
    assert.equal(line.state().shown, false, 'no label yet (loading): hidden');
    label = { classList: { contains: c => c === 'hidden' && label.hidden }, hidden: false };
    tick();
    assert.equal(line.state().shown, true, 'shown while the Build label shows');
    assert.equal(body.children[0].style.cssText.includes('bottom:2.2rem'), true, 'above the label');
    label.hidden = true;
    tick();
    assert.equal(line.state().shown, false, 'hidden with the label (hub screens, a park)');
    label.hidden = false;
    tick();
    assert.equal(line.state().shown, true, 'back on the main menu');
    // a label never seen: bottom left once
    label = null;
    const line2 = createModsLine({ ...env, setInterval: fn => { timers.push(fn); return 1; } });
    timers.length = 0;
    line2.show('BEAST 0.1: no mods');
    now = FALLBACK_MS;
    tick();
    assert.equal(line2.state().fellBack, true);
    assert.equal(line2.state().shown, true);
    assert.equal(FALLBACK_LINE_MS, 20000);
});

test('start(mod): called once per script after its import, with the mod\'s page handle and store (phase 2 step 4)', async () => {
    const calls = [];
    const f = fakePage({
        'js/mods/paged/main.js': { ms: 5, module: { start: mod => { calls.push(mod); } } },
        'js/mods/plain/main.js': { ms: 5, module: { start: mod => { calls.push(mod); } } },
        'js/mods/broken/main.js': { ms: 5, module: { start: () => { throw new Error('start boom'); } } },
    });
    f.p.start();
    f.deliver('BEAST_Store', { mod: 'Paged', ready: true, text: '{"dim"=true}' });
    f.deliver('BEAST_List', {
        where: 'hub', via: 'push', beast: '0.1.0',
        mods: [
            { name: 'Paged', version: '0.2.0', css: [], scripts: ['js/mods/paged/main.js'], store: true },
            { name: 'Plain', version: '0.1.0', css: [], scripts: ['js/mods/plain/main.js'], store: false },
            { name: 'Broken', version: '0.1.0', css: [], scripts: ['js/mods/broken/main.js'] },
        ],
    });
    await f.advance(ASK_MS + 50);
    assert.equal(calls.length, 2);
    assert.equal(calls[0].name, 'Paged');
    assert.equal(calls[0].version, '0.2.0');
    assert.equal(calls[0].where, 'hub');
    assert.deepEqual(calls[0].store.get(), { dim: true }, 'a push that came before the list is kept for the mod');
    assert.equal(calls[1].store, null, 'a mod without a store gets store: null');
    const r = f.reports();
    assert.ok(r.some(l => /^Paged\tloaded\t/.test(l)));
    assert.ok(r.some(l => /^Broken\tfail\tjs\/mods\/broken\/main\.js: start threw: start boom$/.test(l)), r.join('\n'));
    const write = calls[0].store.set({ dim: false });
    assert.deepEqual(f.sent.at(-1), ['BEAST_StoreSet', 'Paged\t1\t{"dim"=false}'], 'a page write goes to Lua as BEAST_StoreSet');
    f.deliver('BEAST_Store', { mod: 'Paged', id: 1, ok: true, why: '', ready: true, text: '{"dim"=false}' });
    await f.advance(5);
    await write;
    assert.deepEqual(calls[0].store.get(), { dim: false });
});

// ----- phase 4 A0 -----

test('the hub gate: the list\'s hubOpen, then BEAST_World; listeners hear each change and at once when they register (5a a)', async () => {
    const f = fakePage();
    f.p.start();
    const heard = [];
    const off = f.p.onHubGate(open => heard.push(open));
    assert.equal(f.p.hubOpen(), null, 'not said yet (counts as open)');
    assert.deepEqual(heard, [], 'nothing to tell yet');
    f.deliver('BEAST_List', { ...LIST, hubOpen: false });
    assert.deepEqual(heard, [false], 'the list says closed, at once (event order)');
    f.deliver('BEAST_World', { event: 'hub-open', hubOpen: true });
    f.deliver('BEAST_World', { event: 'hub-open', hubOpen: true });
    f.deliver('BEAST_World', JSON.stringify({ event: 'hub-close' }));
    assert.deepEqual(heard, [false, true, false], 'each change once; a JSON string and an event name alone work');
    const late = [];
    f.p.onHubGate(open => late.push(open));
    assert.deepEqual(late, [false], 'a listener registered later hears the state at once');
    off();
    f.deliver('BEAST_World', { event: 'hub-open', hubOpen: true });
    assert.deepEqual(heard, [false, true, false], 'a stopped listener hears nothing more');
    assert.deepEqual(late, [false, true]);
    assert.equal(f.p.page().worldEvents, 4);
    f.p.onHubGate(() => { throw new Error('boom'); });
    f.deliver('BEAST_World', { event: 'hub-close', hubOpen: false });
    await f.advance(ASK_MS + 50);
    assert.ok(f.reports().some(r => /^BEAST\tfail\tthe hub gate's listener: boom$/.test(r)), 'a listener that throws is reported');
    assert.deepEqual(late, [false, true, false], 'and the others still hear');
});

test('notices: the list\'s and BEAST_Notice go to the banner, each once a page (park guard, 3.12)', async () => {
    const f = fakePage();
    const banners = [];
    f.env.showBanner = (mod, text) => banners.push(`${mod}: ${text}`);
    f.p.start();
    f.deliver('BEAST_List', { ...LIST, notices: [{ mod: 'BEAST', text: 'park features are off: X is missing' }] });
    f.deliver('BEAST_Notice', { mod: 'BEAST', text: 'park features are off: X is missing' });
    f.deliver('BEAST_Notice', { mod: 'BEAST', text: 'park features are off: Y is missing' });
    f.deliver('BEAST_Notice', { text: 'no mod named' });
    assert.deepEqual(banners, ['BEAST: park features are off: X is missing', 'BEAST: park features are off: Y is missing',
        'BEAST: no mod named']);
    assert.equal(f.p.page().notices, 3);
});

test('a list with no hubOpen leaves the gate unsaid; Lua\'s empty notices table as an object works', () => {
    const f = fakePage();
    f.p.start();
    f.deliver('BEAST_List', { ...LIST, notices: {} });
    assert.equal(f.p.hubOpen(), null);
});

// ----- B4: mods' own pages -----
test('start(mod): mod.pages on the hub page for a mod that declared pages (Lua\'s empty-table forms too), null otherwise', async () => {
    const calls = [];
    const f = fakePage({
        'js/mods/tcm/hub.js': { ms: 5, module: { start: mod => { calls.push(mod); } } },
        'js/mods/plain/hub.js': { ms: 5, module: { start: mod => { calls.push(mod); } } },
    });
    f.p.start();
    f.deliver('BEAST_List', {
        where: 'hub', via: 'push', beast: '0.1.0',
        mods: [
            { name: 'Tcm', version: '0.1.0', css: [], scripts: ['js/mods/tcm/hub.js'], pages: { 1: { name: 'SalesDesk', title: 'Sales' } } },
            { name: 'Plain', version: '0.1.0', css: [], scripts: ['js/mods/plain/hub.js'] },
        ],
    });
    await f.advance(ASK_MS + 50);
    assert.equal(calls.length, 2);
    assert.deepEqual(calls[0].pages.names(), ['SalesDesk']);
    assert.equal(calls[1].pages, null);
    assert.equal(f.p.page().shownPage, null);
    const park = fakePage({ 'js/mods/tcm/park.js': { ms: 5, module: { start: mod => { calls.push(mod); } } } });
    park.p.start();
    park.deliver('BEAST_List', { where: 'park', via: 'push', beast: '0.1.0',
        mods: [{ name: 'Tcm', version: '0.1.0', css: [], scripts: ['js/mods/tcm/park.js'], pages: [{ name: 'SalesDesk', title: 'Sales' }] }] });
    await park.advance(ASK_MS + 50);
    assert.equal(calls[2].pages, null, 'no pages on the park page');
});

// ----- ZBM B6: pages in the zoo -----
test('start(mod): mod.pages on the park page for a mod with park pages; its hub pages stay off it', async () => {
    const calls = [];
    const park = fakePage({ 'js/mods/zbm/park.js': { ms: 5, module: { start: mod => { calls.push(mod); } } } });
    park.p.start();
    park.deliver('BEAST_List', { where: 'park', via: 'push', beast: '0.1.0',
        mods: [{ name: 'Zbm', version: '0.1.0', css: [], scripts: ['js/mods/zbm/park.js'],
            pages: [{ name: 'Main', title: 'Zoo Breeding Master', where: 'park' }, { name: 'Desk', title: 'Hub', where: 'hub' }] }] });
    await park.advance(ASK_MS + 50);
    assert.equal(calls.length, 1);
    assert.deepEqual(calls[0].pages.names(), ['Main']);
    park.deliver('BEAST_World', { event: 'park-close' });
    assert.equal(park.p.page().hubOpen, null, 'park-close is not the hub gate');
});

// a small DOM for pages.js: elements with classes, children, style and listeners
function pageDoc() {
    const node = () => {
        const classes = new Set();
        const n = {
            children: [], style: {}, textContent: '',
            get className() { return [...classes].join(' '); },
            set className(v) { classes.clear(); for (const c of String(v).split(/\s+/).filter(Boolean)) classes.add(c); },
            classList: { contains: c => classes.has(c), add: c => classes.add(c), remove: c => classes.delete(c) },
            appendChild(c) { n.children.push(c); return c; },
            addEventListener() {},
            querySelector: () => null,
        };
        return n;
    };
    const body = node();
    return { body, createElement: () => node(), querySelector: () => null };
}

test('park-close from Lua closes an open park page, why world (ZBM B6: the wiring in beast.js)', async () => {
    let mod = null;
    const park = fakePage({ 'js/mods/zbm/park.js': { ms: 5, module: { start: m => { mod = m; } } } }, { document: pageDoc() });
    park.p.start();
    park.deliver('BEAST_List', { where: 'park', via: 'push', beast: '0.1.0',
        mods: [{ name: 'Zbm', version: '0.1.0', css: [], scripts: ['js/mods/zbm/park.js'], pages: [{ name: 'Main', title: 'ZBM', where: 'park' }] }] });
    await park.advance(ASK_MS + 50);
    const page = mod.pages.get('Main');
    const why = [];
    page.onHide(w => why.push(w));
    assert.equal(page.show(), true);
    park.deliver('BEAST_World', { event: 'hub-close', hubOpen: false });
    assert.equal(page.isShown(), true, 'the hub gate leaves a park page');
    park.deliver('BEAST_World', { event: 'park-close' });
    assert.equal(page.isShown(), false);
    assert.deepEqual(why, ['world']);
});
