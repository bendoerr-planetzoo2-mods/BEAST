// Node test of BEAST Debug's panel (packs/BEASTDebug .../debugcore.js; phase 1 plan step 9; spec 4.8):
// closed it does nothing; open it asks Lua for newer log lines every ASK_MS; the log a page at a time;
// the packs and the mods; Copy goes through Lua and its result shows on the button.
// Run from the repo root:  node --test tests/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createDebugPanel, ASK_MS, PAGE_LINES, KEEP, COPY_SHOW_MS } from '../packs/BEASTDebug/UI/UIGameface/js/mods/beastdebug/debugcore.js';

class El {
    constructor() { this.childNodes = []; this.parentNode = null; this.style = {}; this.textContent = ''; this.listeners = {}; }
    appendChild(c) { c.parentNode = this; this.childNodes.push(c); return c; }
    removeChild(c) { this.childNodes.splice(this.childNodes.indexOf(c), 1); c.parentNode = null; return c; }
    get firstChild() { return this.childNodes[0] || null; }
    addEventListener(n, fn) { this.listeners[n] = fn; }
    click() { this.listeners.click(); }
    // every text below this element, depth first
    texts() { return [this.textContent, ...this.childNodes.flatMap(c => c.texts())].filter(Boolean); }
    find(text) {
        if (this.textContent.startsWith(text)) return this;
        for (const c of this.childNodes) { const f = c.find(text); if (f) return f; }
        return null;
    }
}

function fake() {
    const body = new El();
    const sent = [];
    const handlers = {};
    const intervals = new Map();
    const timeouts = new Map();
    let id = 0;
    const env = {
        engine: { on: (n, fn) => { handlers[n] = fn; }, trigger: (n, a) => sent.push([n, a]) },
        document: { createElement: () => new El(), body },
        setInterval: fn => { intervals.set(++id, fn); return id; },
        clearInterval: i => intervals.delete(i),
        setTimeout: fn => { timeouts.set(++id, fn); return id; },
        clearTimeout: i => timeouts.delete(i),
    };
    const p = createDebugPanel(env);
    p.start();
    return { p, body, sent, handlers, intervals, tick: () => [...intervals.values()].forEach(fn => fn()), fireTimeouts: () => { const t = [...timeouts.values()]; timeouts.clear(); t.forEach(fn => fn()); } };
}

function entries(from, to, level = 'info') {
    const out = [];
    for (let n = from; n <= to; n++) out.push({ n, t: `${n}.00`, level, source: 'BEAST', text: `line ${n}` });
    return out;
}

test('closed: a BEAST chip, no asks; open: asks now and every ASK_MS; closed again: stops', () => {
    const f = fake();
    assert.equal(f.p.chip().textContent, 'BEAST');
    assert.equal(f.p.root().style.display, 'none');
    assert.equal(f.intervals.size, 0, 'closed: no timer');
    f.p.chip().click();
    assert.equal(f.p.root().style.display, 'flex');
    assert.deepEqual(f.sent, [['BEASTDebug_Get', '0']]);
    f.tick();
    assert.equal(f.sent.length, 2);
    assert.equal(ASK_MS, 1000);
    f.p.root().find('Close').click();
    assert.equal(f.intervals.size, 0, 'closed again: the timer is gone');
    assert.equal(f.p.chip().style.display, 'flex');
});

test('the log a page at a time, newest first; only newer lines added; the next ask from the last number', () => {
    const f = fake();
    f.p.open();
    f.handlers.BEAST_Log({ beast: '0.1.0', seq: 30, dropped: 0, entries: entries(1, 30), packs: ['BEAST'], mods: [] });
    let texts = f.p.root().texts();
    assert.ok(texts[0].startsWith('BEAST 0.1.0 · BEAST Debug 0.1.0 · 30 log lines'));
    assert.ok(texts.includes(`30  30.00  BEAST: line 30`), 'the newest line on page 1');
    assert.ok(!texts.includes(`${30 - PAGE_LINES}  ${30 - PAGE_LINES}.00  BEAST: line ${30 - PAGE_LINES}`), 'older lines on later pages');
    assert.ok(texts.includes('page 1 of 3'));
    f.p.root().find('Older').click();
    texts = f.p.root().texts();
    assert.ok(texts.includes(`${30 - PAGE_LINES}  ${30 - PAGE_LINES}.00  BEAST: line ${30 - PAGE_LINES}`));
    f.tick();
    assert.deepEqual(f.sent.at(-1), ['BEASTDebug_Get', '30'], 'asks from the last number it has');
    f.handlers.BEAST_Log({ seq: 32, dropped: 0, entries: entries(25, 32), packs: ['BEAST'], mods: [] });
    assert.equal(f.p.state.entries.length, 32, 'lines it already had are not added twice');
    f.handlers.BEAST_Log({ seq: 2000, dropped: 1500, entries: entries(33, 2000), packs: [], mods: [] });
    assert.equal(f.p.state.entries.length, KEEP, `at most ${KEEP} kept`);
    assert.equal(f.p.state.entries.at(-1).n, 2000);
});

test('levels are coloured; packs and mods have their own views; a Lua object for an empty table is a list', () => {
    const f = fake();
    f.p.open();
    f.handlers.BEAST_Log({ beast: '0.1.0', seq: 2, dropped: 0, entries: [...entries(1, 1, 'error'), ...entries(2, 2, 'warn')],
        packs: ['BEAST', 'BEASTDebug', 'Content0'], mods: [{ name: 'GeneLens', version: '0.1.0', status: 'ready', why: '', pages: 'hub loaded' },
            { name: 'Old', version: '', status: 'skipped', why: 'needs BEAST 0.9.0', pages: '' }] });
    const err = f.p.root().find('1  1.00');
    assert.match(err.style.cssText, /color:#ff6b6b/);
    f.p.root().find('Packs (3)').click();
    assert.ok(f.p.root().texts().includes('BEAST, BEASTDebug, Content0'));
    f.p.root().find('Mods (2)').click();
    const texts = f.p.root().texts();
    assert.ok(texts.includes('GeneLens 0.1.0: ready; pages: hub loaded'));
    assert.ok(texts.includes('Old : skipped (needs BEAST 0.9.0)'));
    f.handlers.BEAST_Log({ seq: 2, dropped: 0, entries: {}, packs: {}, mods: {} });
    assert.equal(f.p.state.packs.length, 0);
});

test('Copy goes through Lua; the result shows on the button for a while', () => {
    const f = fake();
    f.p.open();
    f.p.root().find('Copy').click();
    assert.deepEqual(f.sent.at(-1), ['BEASTDebug_Copy', 'copy']);
    assert.ok(f.p.root().find('Copying...'));
    f.handlers.BEASTDebug_CopyResult('copied 42 lines (5000 characters)');
    assert.ok(f.p.root().find('copied 42 lines'));
    f.fireTimeouts();
    assert.ok(f.p.root().find('Copy'), `back to Copy after ${COPY_SHOW_MS} ms`);
});

test('Copy BEAST data goes through Lua on its own button; the Mods view shows each store slot (phase 2 step 4)', () => {
    const f = fake();
    f.p.open();
    f.p.root().find('Copy BEAST data').click();
    assert.deepEqual(f.sent.at(-1), ['BEASTDebug_CopyData', 'data']);
    assert.ok(f.p.root().texts().includes('Copying...'));
    assert.ok(f.p.root().texts().includes('Copy'), 'the log Copy keeps its own label');
    f.handlers.BEASTDebug_CopyDataResult('copied BEAST data (120 characters)');
    assert.ok(f.p.root().find('copied BEAST data (120 characters)'));
    f.fireTimeouts();
    assert.ok(f.p.root().texts().includes('Copy BEAST data'), `back to Copy BEAST data after ${COPY_SHOW_MS} ms`);
    f.handlers.BEAST_Log({ beast: '0.1.0', seq: 0, dropped: 0, entries: [], packs: [],
        mods: [{ name: 'Keeper', version: '0.1.0', status: 'ready', why: '', pages: '', store: 'v1, 13 of 100 characters; at load: empty; 1 sets' }] });
    f.p.root().find('Mods (1)').click();
    assert.ok(f.p.root().texts().includes('Keeper 0.1.0: ready; store: v1, 13 of 100 characters; at load: empty; 1 sets'));
});
