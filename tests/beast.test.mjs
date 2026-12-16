// Test js/beast/beast.js: loading mods' scripts on a page, and reporting to Lua.
//
// Usage: node --test tests/beast.test.mjs

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createPage, modsLine, ASK_MS, GIVE_UP_MS, LOAD_MS, LINE_MS, VERSION, report as moduleReport, page as modulePage } from '../packs/BEAST/UI/UIGameface/js/beast/beast.js';

// A page whose clock moves only with advance()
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
    // Moves the clock 1 ms at a time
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

test('when Lua sends the list, beast.js reports that it started, then loads the mods in order', async () => {
    const f = fakePage();
    f.p.start();
    f.p.report('Early', 'info', 'before the list');
    await f.advance(10);
    assert.equal(f.reports().length, 0, 'nothing is sent before a list arrives, because Lua may not be listening yet');
    f.deliver('BEAST_List', LIST);
    assert.equal(f.imported.length, 0, "nothing loads while the engine's event is being handled");
    await f.advance(ASK_MS + 50);
    const r = f.reports();
    assert.match(r[0], /^Early\tinfo\tbefore the list$/, 'waiting reports are sent first');
    assert.match(r[1], new RegExp(`^BEAST\tstarted\tbeast.js ${VERSION} on the hub page: 2 mods via push`));
    assert.deepEqual(f.imported, ['js/mods/alpha/a.js', 'js/mods/alpha/b.js', 'js/mods/zulu/z.js']);
    assert.deepEqual(f.styles, ['css/beast/fieldkit.css', 'css/mods/alpha.css'], "BEAST's stylesheet loads first, then each mod's");
    assert.match(r[2], /^AlphaMod\tloaded\t0\.1\.0: 3 files in /);
    assert.match(r[3], /^ZuluMod\tloaded\t0\.2\.0: 1 files in /);
    assert.match(r[4], /^BEAST\tloaded\t2 of 2 mods loaded on the hub page; imports took .* ms, BEAST's own page work .* ms$/);
    assert.equal(f.p.page().where, 'hub');
    assert.equal(f.p.page().status.get('ZuluMod'), 'loaded');
});

test('beast.js asks Lua for the list every ASK_MS until it comes', async () => {
    const f = fakePage();
    f.p.start();
    await f.advance(ASK_MS * 3);
    assert.equal(f.asks(), 3);
    assert.equal(f.sent.find(e => e[0] === 'BEAST_Hello')[1], VERSION);
    f.deliver('BEAST_List', { ...LIST, via: 'ask' });
    await f.advance(ASK_MS * 4);
    assert.equal(f.asks(), 3, 'it stops asking once the list is in');
    assert.match(f.reports()[0], /via ask .* 3 asks$/);
    assert.equal(f.imported.length, 3);
});

test('a second list loads nothing again', async () => {
    const f = fakePage();
    f.p.start();
    f.deliver('BEAST_List', LIST);
    f.deliver('BEAST_List', { ...LIST, via: 'ask' });
    await f.advance(ASK_MS + 50);
    f.deliver('BEAST_List', LIST);
    await f.advance(100);
    assert.deepEqual(f.imported, ['js/mods/alpha/a.js', 'js/mods/alpha/b.js', 'js/mods/zulu/z.js'], 'each script is imported once');
    assert.deepEqual(f.styles, ['css/beast/fieldkit.css', 'css/mods/alpha.css'], 'each stylesheet is added once');
    assert.equal(f.p.page().extraLists, 2);
    assert.equal(f.reports().filter(l => l.startsWith('BEAST\tstarted')).length, 1);
});

test("if a mod's script fails to load, the next mod still loads", async () => {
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

test('a script that never finishes loading is given up after LOAD_MS, and the next mod loads', async () => {
    const f = fakePage({ 'js/mods/alpha/b.js': { never: true } });
    f.p.start();
    f.deliver('BEAST_List', LIST);
    await f.advance(ASK_MS + LOAD_MS - 100);
    assert.ok(!f.imported.includes('js/mods/zulu/z.js'), 'the stuck script holds up the next mod');
    await f.advance(200);
    assert.ok(f.imported.includes('js/mods/zulu/z.js'), 'the next mod loads after the limit');
    await f.advance(50);
    assert.match(f.reports().find(l => l.startsWith('AlphaMod')), new RegExp(`js/mods/alpha/b\\.js timed out after ${LOAD_MS} ms`));
    assert.match(f.reports().find(l => l.startsWith('ZuluMod')), /^ZuluMod\tloaded/);
});

test('a missing stylesheet is reported, and everything else still loads', async () => {
    const f = fakePage();
    f.p.start();
    f.deliver('BEAST_List', { where: 'park', via: 'push', mods: [{ name: 'Styled', version: '1', css: ['css/mods/missing.css'], scripts: ['js/mods/s/s.js'] }] });
    await f.advance(ASK_MS + 50);
    assert.ok(f.reports().some(l => /^Styled\tfail\tstylesheet css\/mods\/missing\.css: failed to load$/.test(l)));
    assert.deepEqual(f.imported, ['js/mods/s/s.js']);
});

test('beast.js stops asking after GIVE_UP_MS, but a late list still loads', async () => {
    const f = fakePage();
    f.p.start();
    await f.advance(GIVE_UP_MS + ASK_MS * 2);
    const nAsks = f.asks();
    await f.advance(ASK_MS * 4);
    assert.equal(f.asks(), nAsks, "it doesn't ask again after giving up");
    assert.equal(f.reports().length, 0, 'the report about giving up waits until Lua listens');
    f.deliver('BEAST_List', LIST);
    await f.advance(ASK_MS + 50);
    const r = f.reports();
    assert.match(r[0], /^BEAST\tfail\tno list from BEAST's Lua within 30 s; still listening$/);
    assert.match(r[1], /^BEAST\tstarted/);
    assert.equal(f.imported.length, 3);
});

test('a bad list is reported and ignored, and a list sent as JSON text still works', async () => {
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

test('tabs and newlines in a report become spaces, and long text is cut', async () => {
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

test('the hub page shows a line with the loaded, failed and skipped mods', async () => {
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
    assert.equal(g.lines.length, 0, 'the park page has no such line');
    assert.equal(modsLine({ beast: '1.0.0', mods: [], skipped: [] }, new Map()), 'BEAST 1: no mods');
    assert.equal(modsLine({ beast: '0.10.0', mods: [{ name: 'A', version: '2.3.1' }], skipped: [] }, new Map()), 'BEAST 0.10: A 2.3.1');
});

test("without the game's engine, beast.js does nothing and its functions are safe to call", () => {
    assert.equal(globalThis.engine, undefined);
    moduleReport('X', 'info', 'nobody listens');
    assert.equal(modulePage().where, null);
    assert.equal(modulePage().version, VERSION);
});

test("the line with the loaded mods shows while the game's Build label does, or if there is no label", async () => {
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
    assert.equal(line.state().shown, false, 'hidden while there is no label yet');
    label = { classList: { contains: c => c === 'hidden' && label.hidden }, hidden: false };
    tick();
    assert.equal(line.state().shown, true, 'shown while the Build label shows');
    assert.equal(body.children[0].style.cssText.includes('bottom:2.2rem'), true, 'it sits above the label');
    label.hidden = true;
    tick();
    assert.equal(line.state().shown, false, 'hidden when the label is, as in a park');
    label.hidden = false;
    tick();
    assert.equal(line.state().shown, true, 'shown again on the main menu');
    // If the Build label never appears, the line shows after FALLBACK_MS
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

test("each script's start(mod) runs once, with the mod's page handle and store", async () => {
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
    assert.deepEqual(calls[0].store.get(), { dim: true }, 'a store value that came before the list is kept for the mod');
    assert.equal(calls[1].store, null, 'a mod without a store gets store: null');
    const r = f.reports();
    assert.ok(r.some(l => /^Paged\tloaded\t/.test(l)));
    assert.ok(r.some(l => /^Broken\tfail\tjs\/mods\/broken\/main\.js: start threw: start boom$/.test(l)), r.join('\n'));
    const write = calls[0].store.set({ dim: false });
    assert.deepEqual(f.sent.at(-1), ['BEAST_StoreSet', 'Paged\t1\t{"dim"=false}'], "a page's write goes to Lua as BEAST_StoreSet");
    f.deliver('BEAST_Store', { mod: 'Paged', id: 1, ok: true, why: '', ready: true, text: '{"dim"=false}' });
    await f.advance(5);
    await write;
    assert.deepEqual(calls[0].store.get(), { dim: false });
});

test("BEAST's page code is told whether the hub is open, when it starts listening and on each change", async () => {
    const f = fakePage();
    f.p.start();
    const heard = [];
    const off = f.p.onHubGate(open => heard.push(open));
    assert.equal(f.p.hubOpen(), null, "Lua hasn't said yet, which counts as open");
    assert.deepEqual(heard, [], 'there is nothing to tell yet');
    f.deliver('BEAST_List', { ...LIST, hubOpen: false });
    assert.deepEqual(heard, [false], 'the list says the hub is closed');
    f.deliver('BEAST_World', { event: 'hub-open', hubOpen: true });
    f.deliver('BEAST_World', { event: 'hub-open', hubOpen: true });
    f.deliver('BEAST_World', JSON.stringify({ event: 'hub-close' }));
    assert.deepEqual(heard, [false, true, false], "each change is told once, even when it comes as text with only the event's name");
    const late = [];
    f.p.onHubGate(open => late.push(open));
    assert.deepEqual(late, [false], 'a listener added later is told at once');
    off();
    f.deliver('BEAST_World', { event: 'hub-open', hubOpen: true });
    assert.deepEqual(heard, [false, true, false], 'a removed listener hears nothing more');
    assert.deepEqual(late, [false, true]);
    assert.equal(f.p.page().worldEvents, 4);
    f.p.onHubGate(() => { throw new Error('boom'); });
    f.deliver('BEAST_World', { event: 'hub-close', hubOpen: false });
    await f.advance(ASK_MS + 50);
    assert.ok(f.reports().some(r => /^BEAST\tfail\tthe hub gate's listener: boom$/.test(r)), 'a listener that throws is reported');
    assert.deepEqual(late, [false, true, false], 'the other listeners still hear');
});

test("each notice from Lua shows once in the page's banner", async () => {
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

test("if the list doesn't say whether the hub is open, that stays unknown; an empty notices table works", () => {
    const f = fakePage();
    f.p.start();
    f.deliver('BEAST_List', { ...LIST, notices: {} });
    assert.equal(f.p.hubOpen(), null);
});

// Mods' own pages
test('on the hub page, only a mod that declared pages gets mod.pages', async () => {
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

// Mods' own pages in the zoo
test("on the park page, mod.pages has the mod's park pages but not its hub pages", async () => {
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
    assert.equal(park.p.page().hubOpen, null, "closing the park doesn't change whether the hub is open");
});

// A small DOM for pages.js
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

test('when the park closes, its open page closes with the reason "world"', async () => {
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
    assert.equal(page.isShown(), true, 'closing the hub leaves a park page open');
    park.deliver('BEAST_World', { event: 'park-close' });
    assert.equal(page.isShown(), false);
    assert.deepEqual(why, ['world']);
});
