// Test BEAST Console: running typed lines, and its helpers.
//
// Usage: node --test tests/console.test.mjs

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createConsole, format, lastSemicolon, VERSION, SHOW_LINES, SHOW_CHARS, RUN_MS, COPY_SHOW_MS, KEY }
    from '../packs/BEASTConsole/UI/UIGameface/js/mods/beastconsole/consolecore.js';
import { createHelpers, ROW, HOST, BOX, HELP, REFUSED, INSPECTOR }
    from '../packs/BEASTConsole/UI/UIGameface/js/mods/beastconsole/helpers.js';

class Text {
    constructor(v) { this.nodeType = 3; this.nodeName = '#text'; this.nodeValue = v; this.parentNode = null; this.childNodes = []; }
    get textContent() { return this.nodeValue; }
}

class El {
    constructor(tag = 'div', className = '') {
        this.nodeType = 1;
        this.nodeName = tag.toUpperCase();
        this.tagName = this.nodeName;
        this.className = className;
        this.childNodes = [];
        this.parentNode = null;
        this.style = { cssText: '' };
        this.listeners = {};
        this.value = '';
        this.focused = false;
        this._rect = null;
    }
    get classList() { return { contains: c => this.className.split(/\s+/).includes(c) }; }
    appendChild(c) {
        if (c.parentNode) c.parentNode.removeChild(c);
        c.parentNode = this;
        this.childNodes.push(c);
        return c;
    }
    removeChild(c) {
        this.childNodes.splice(this.childNodes.indexOf(c), 1);
        c.parentNode = null;
        return c;
    }
    get firstChild() { return this.childNodes[0] || null; }
    get textContent() { return this.childNodes.map(c => c.textContent).join(''); }
    set textContent(v) {
        this.childNodes = [];
        if (v !== '') this.appendChild(new Text(String(v)));
    }
    addEventListener(n, fn) { (this.listeners[n] = this.listeners[n] || []).push(fn); }
    fire(n, e = {}) { for (const fn of this.listeners[n] || []) fn(e); }
    matches(sel) { return sel.startsWith('.') ? this.classList.contains(sel.slice(1)) : this.tagName === sel.toUpperCase(); }
    querySelectorAll(sel) {
        const out = [];
        const walk = n => {
            for (const c of n.childNodes) {
                if (c.nodeType !== 1) continue;
                if (c.matches(sel)) out.push(c);
                walk(c);
            }
        };
        walk(this);
        return out;
    }
    querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
    getBoundingClientRect() {
        const r = this._rect || { x: 0, y: 0, w: 0, h: 0 };
        return { left: r.x, top: r.y, width: r.w, height: r.h };
    }
    focus() { this.focused = true; }
    blur() { this.focused = false; }
}

function el(tag, cls, rect, text) {
    const e = new El(tag, cls);
    if (rect) e._rect = rect;
    if (text != null) e.textContent = text;
    return e;
}

// blocked: the page can't build code from text
function fake({ blocked = false, helpers = {} } = {}) {
    const body = new El('body');
    const sent = [];
    const handlers = {};
    const timeouts = new Map();
    let id = 0;
    let now = 5000;
    const env = {
        engine: { on: (n, fn) => { handlers[n] = fn; }, trigger: (n, a) => sent.push([n, a]) },
        document: { createElement: tag => new El(tag), body },
        now: () => now,
        compile: blocked
            ? () => { const e = new Error('Code generation from strings disallowed for this context'); e.name = 'EvalError'; throw e; }
            : (names, src) => new Function(...names, src),
        setTimeout: fn => { timeouts.set(++id, fn); return id; },
        clearTimeout: i => timeouts.delete(i),
        helpers,
        help: { 'first()': 'the first row' },
    };
    const c = createConsole(env);
    c.start();
    return {
        c, body, sent, handlers,
        tick: ms => { now += ms; },
        fireTimeouts: () => { const t = [...timeouts.values()]; timeouts.clear(); t.forEach(fn => fn()); },
        timeouts,
        lines: () => c.state.lines.map(l => (l.kind === 'in' ? '> ' : l.kind === 'err' ? '! ' : '') + l.text),
        shown: () => c.root().childNodes[3].childNodes.map(n => n.textContent),
        type: async (text, key = KEY.ENTER) => {
            c.input().value = text;
            const e = { keyCode: key, stopped: false, prevented: false, stopPropagation() { this.stopped = true; }, preventDefault() { this.prevented = true; } };
            c._onKey(e);
            await new Promise(r => setImmediate(r));
            await new Promise(r => setImmediate(r));
            return e;
        },
    };
}

test('the console starts as a button, and opening it puts the cursor in its box', () => {
    const f = fake();
    assert.equal(f.c.chip().textContent, 'JS');
    assert.equal(f.c.root().style.display, 'none');
    assert.equal(f.c.state.mode, 'Function');
    assert.equal(f.timeouts.size, 0, 'nothing runs while it is closed');
    f.c.open();
    assert.equal(f.c.root().style.display, 'flex');
    assert.equal(f.c.chip().style.display, 'none');
    assert.ok(f.c.input().focused, 'the box has the cursor');
    assert.ok(f.c.root().childNodes[0].textContent.startsWith(`BEAST Console ${VERSION} · eval: Function · `));
    f.c.close();
    assert.equal(f.c.root().style.display, 'none');
    assert.equal(f.c.input().focused, false);
});

test('Enter runs the line, empties the box and shows the result', async () => {
    const f = fake();
    f.c.open();
    const e = await f.type('1+1');
    assert.ok(e.stopped && e.prevented, "the game doesn't see the Enter");
    assert.equal(f.c.input().value, '');
    assert.deepEqual(f.lines().slice(-2), ['> 1+1', '2']);
    assert.deepEqual(f.shown().slice(-2), ['> 1+1', '2']);
});

test('statements and await work, S is kept between lines, and $_ is the last result', async () => {
    const f = fake();
    f.c.open();
    await f.type('let a = 2; return a * 3');
    assert.equal(f.lines().at(-1), '6');
    await f.type('$_ + 1');
    assert.equal(f.lines().at(-1), '7');
    await f.type('S.x = 5;');
    await f.type('S.x * 2');
    assert.equal(f.lines().at(-1), '10');
    await f.type('await Promise.resolve("done")');
    assert.equal(f.lines().at(-1), 'done', 'a text result shows without quotes');
    await f.type('const t = await Promise.resolve(4); t + 1');
    assert.equal(f.lines().at(-1), '5', 'the part after the last ; is the result');
    await f.type('const u = "a;b"; u.split(";").length');
    assert.equal(f.lines().at(-1), '2', "a ; inside text or brackets doesn't split the line");
    await f.type('S.y = 1;');
    assert.equal(f.lines().at(-1), 'undefined', 'a line that ends in ; has no result');
});

test('errors show with their name, and the console goes on', async () => {
    const f = fake();
    f.c.open();
    await f.type('nope()');
    assert.ok(f.lines().some(l => l.startsWith('! ReferenceError: nope is not defined')));
    await f.type('(');
    assert.ok(f.lines().some(l => l.startsWith('! SyntaxError')));
    assert.equal(f.c.state.busy, false);
    await f.type('3');
    assert.equal(f.lines().at(-1), '3');
});

test('log() prints while the line runs, and help() lists every helper', async () => {
    const f = fake({ helpers: { first: () => 1 } });
    f.c.open();
    await f.type('log("a", { b: 1 }); 9');
    assert.deepEqual(f.lines().slice(-3), ['> log("a", { b: 1 }); 9', 'a {b: 1}', '9']);
    await f.type('help()');
    const text = f.lines().join('\n');
    assert.ok(text.includes('first()  the first row') && text.includes('copy(x)') && text.includes('$_'));
});

test('the last ; is found outside text, brackets and comments', () => {
    assert.equal(lastSemicolon('a; b'), 1);
    assert.equal(lastSemicolon('f("x;y")'), -1);
    assert.equal(lastSemicolon('for (let i = 0; i < 2; i++) {}'), -1);
    assert.equal(lastSemicolon("a; 'b;c'"), 1);
    assert.equal(lastSemicolon('a; b // c; d'), 1);
    assert.equal(lastSemicolon('a; "q\\";"; b'), 9, "an escaped quote doesn't end the text");
});

test('elements, nested values, cycles, long arrays, maps and functions print readably', () => {
    const d = el('div', 'A B');
    assert.equal(format(d), '<div.A.B>');
    assert.equal(format(new Text('hi')), '#text "hi"');
    const o = { a: 1, s: 'x', n: null, u: undefined, f: function named() {}, d: { e: { f: { g: 1 } } } };
    o.self = o;
    assert.equal(format(o), '{a: 1, s: "x", n: null, u: undefined, f: ƒ named(), d: {e: {f: {…}}}, self: [cycle]}');
    const long = format(Array.from({ length: 60 }, (x, i) => i));
    assert.ok(long.endsWith(', 49, … 10 more]'));
    assert.equal(format(new Map([['k', 1]])), 'Map(1) {"k" => 1}');
    assert.equal(format(new Set([1])), 'Set(1) {1}');
    class Thing { constructor() { this.v = 1; } }
    assert.equal(format(new Thing()), 'Thing {v: 1}');
    assert.equal(format(new TypeError('bad')), 'TypeError: bad');
    assert.equal(format({ get x() { throw new Error('no'); } }), '{x: (throws no)}');
});

test('a long result is cut on the screen, but Copy has all of it and the time each typed line ran', async () => {
    const f = fake();
    f.c.open();
    await f.type('"x".repeat(500)');
    assert.equal(f.shown().at(-1).length, SHOW_CHARS + 1, 'cut on the screen with …');
    await f.type('Array.from({ length: 40 }, (x, i) => "line " + i).join("\\n")');
    assert.equal(f.shown().length, SHOW_LINES);
    assert.equal(f.shown().at(-1), 'line 39');
    const text = f.c.copyText();
    assert.ok(text.startsWith(`BEAST Console ${VERSION}: `) && text.includes('eval: Function') && text.includes('copied at page time 5.00 s'));
    assert.ok(text.includes('\nline 0\n') || text.includes('\tline 0\n'));
    assert.ok(text.includes('x'.repeat(500)), 'the whole result');
    assert.ok(text.includes('5.00\t> 1+1') === false && text.includes('5.00\t> "x".repeat(500)'), 'each typed line has the time it ran');
});

test('Copy sends the output to Lua and shows the result on its button; copy(x) copies one value', async () => {
    const f = fake();
    f.c.open();
    await f.type('1+1');
    const copyButton = f.c.root().childNodes[2].childNodes[1];
    copyButton.fire('click');
    const [name, text] = f.sent.at(-1);
    assert.equal(name, 'BEASTConsole_Copy');
    assert.ok(text.includes('\t> 1+1\n\t2'));
    assert.equal(copyButton.textContent, 'Copying...');
    f.handlers.BEASTConsole_CopyResult('copied 120 characters');
    assert.equal(copyButton.textContent, 'copied 120 characters');
    f.fireTimeouts();
    assert.equal(copyButton.textContent, 'Copy', `the button goes back after ${COPY_SHOW_MS} ms`);
    await f.type('copy({ a: [1, 2] })');
    assert.deepEqual(f.sent.at(-1), ['BEASTConsole_Copy', '{a: [1, 2]}']);
    assert.equal(f.lines().at(-1), 'copying 11 characters');
});

test('Up and Down bring back earlier lines, and Escape leaves the box', async () => {
    const f = fake();
    f.c.open();
    await f.type('1');
    await f.type('2');
    await f.type('', KEY.UP);
    assert.equal(f.c.input().value, '2');
    f.c._onKey({ keyCode: KEY.UP });
    assert.equal(f.c.input().value, '1');
    f.c._onKey({ keyCode: KEY.UP });
    assert.equal(f.c.input().value, '1', 'it stops at the oldest line');
    f.c._onKey({ keyCode: KEY.DOWN });
    assert.equal(f.c.input().value, '2');
    f.c._onKey({ keyCode: KEY.DOWN });
    assert.equal(f.c.input().value, '');
    const letter = { keyCode: 65, stopped: false, prevented: false, stopPropagation() { this.stopped = true; }, preventDefault() { this.prevented = true; } };
    f.c._onKey(letter);
    assert.ok(letter.stopped && !letter.prevented, "a typed letter doesn't reach the game");
    f.c._onKey({ keyCode: KEY.ESCAPE });
    assert.equal(f.c.input().focused, false);
});

test('a line that runs longer than RUN_MS is dropped, and only one runs at a time', async () => {
    const f = fake();
    f.c.open();
    const p = f.c.run('new Promise(() => {})');
    await f.type('1');
    assert.ok(f.lines().some(l => l === '! the last line is still running; not run: 1'));
    f.fireTimeouts();
    await p;
    assert.ok(f.lines().some(l => l.startsWith(`! Error: still running after ${RUN_MS / 1000} s`)));
    assert.equal(f.c.state.busy, false);
});

test("if the page can't build code from text, only helper commands run", async () => {
    let got = null;
    const f = fake({ blocked: true, helpers: { dump: (sel, depth) => { got = [sel, depth]; return 'tree'; }, first: () => ({ i: 0 }) } });
    f.c.open();
    assert.equal(f.c.state.mode, 'commands');
    assert.ok(f.lines().some(l => l.startsWith('! code from text is blocked (EvalError: Code generation')));
    await f.type('dump .BEAST_rowBadges 3');
    assert.deepEqual(got, ['.BEAST_rowBadges', 3]);
    assert.equal(f.lines().at(-1), 'tree');
    await f.type('first');
    assert.equal(f.lines().at(-1), '{i: 0}');
    await f.type('nothing here');
    assert.ok(f.lines().some(l => l.startsWith('! Error: no helper "nothing" (commands only: dump, first, log, copy, help, $_, S)')));
});

// A Trading list with its first row half scrolled out of view
function page() {
    const body = new El('body');
    const repeater = el('div', 'Repeater_root', { x: 0, y: 100, w: 800, h: 300 });
    const container = el('div', 'Repeater_container', { x: 0, y: 100, w: 800, h: 300 });
    repeater.appendChild(container);
    body.appendChild(repeater);
    const rows = [];
    const tops = [190, 70, 130, 400, 250];   // out of order, as in the game
    tops.forEach((y, i) => {
        const renderer = el('div', 'renderer', { x: 0, y, w: 800, h: 60 });
        renderer.style.transform = `translate(0px,${y - 100}px)`;
        const row = el('div', ROW.slice(1), { x: 0, y, w: 800, h: 60 });
        row._ctx = ['hubAnimalsData', 'animalMarketData', 'list', i];
        const host = el('div', HOST.slice(1), { x: 100, y, w: 300, h: 60 });
        host.appendChild(el('div', 'Name', { x: 100, y, w: 100, h: 20 }, `Animal ${i}`));
        const box = el('div', BOX.slice(1), { x: 340, y: y + 10, w: 50, h: 40 });
        const badge = el('div', 'GeneLensMaster_badge tier_3', { x: 340, y: y + 10, w: 50, h: 20 });
        badge.appendChild(el('div', 'GeneLensMaster_score', { x: 340, y: y + 10, w: 0, h: 20 }, String(60 + i)));
        const stat = el('div', 'GeneLensMaster_stat', { x: 360, y: y + 10, w: 20, h: 20 });
        stat.appendChild(el('div', 'GeneLensMaster_key', { x: 360, y: y + 10, w: 8, h: 20 }, 'B'));
        badge.appendChild(stat);
        box.appendChild(badge);
        host.appendChild(box);
        row.appendChild(host);
        renderer.appendChild(row);
        container.appendChild(renderer);
        rows.push(row);
    });
    const imports = [];
    let ran = [];
    const debugTools = {
        debugActionByName: {
            [INSPECTOR]: { callback: () => ran.push(INSPECTOR) },
            'Toggle Render Visualiser': { callback: () => ran.push('render') },
        },
    };
    let frame = 0;
    let now = 0;
    const h = createHelpers({
        document: { querySelector: s => body.querySelector(s), querySelectorAll: s => body.querySelectorAll(s) },
        now: () => now,
        requestFrame: fn => { frame += 1; now += 16; fn(); },
        setTimeout: (fn, ms) => { now += ms; fn(); },
        importModule: async path => { imports.push(path); return path.endsWith('DebugToolImports.js') ? debugTools : { path }; },
        getComputedStyle: e => ({ getPropertyValue: p => (p === 'color' ? 'rgb(1, 2, 3)' : p === 'width' ? `${e._rect ? e._rect.w : 0}px` : '') }),
        source: { contextOf: r => r._ctx || null, get: (ctx, p) => (p === 'id' ? `id${ctx[3]}` : undefined) },
        rowStats: () => ({ passes: 3 }),
    });
    return { h, body, rows, imports, ran: () => ran, frames: () => frame };
}

test('the helpers $, $$, rect, text, describe, dump and style work', () => {
    const { h, rows } = page();
    assert.equal(h.$$(ROW).length, 5);
    assert.equal(h.$('.GeneLensMaster_score').textContent, '60');
    assert.deepEqual(h.rect(rows[0]), { x: 0, y: 190, w: 800, h: 60 });
    assert.equal(h.rect('.missing'), null);
    assert.equal(h.text(h.$('.Name')), 'Animal 0');
    assert.equal(h.describe('.GeneLensMaster_score'), '<div.GeneLensMaster_score "60" 0x20 @ 340,200>');
    const tree = h.dump(h.$(BOX), 3).split('\n');
    assert.equal(tree[0], '<div.BEAST_rowBadges "60B" 50x40 @ 340,200>');
    assert.ok(tree.includes('      "60" (2 chars)'), 'text nodes show their values, indented');
    assert.deepEqual(h.style('.GeneLensMaster_score', 'color', 'width'), { color: 'rgb(1, 2, 3)', width: '0px' });
    assert.ok(HELP['rows()'] && HELP['first()'] && HELP['inspector()']);
});

test('rows() lists the rows from the top, with their animal, position, box and badges', () => {
    const { h } = page();
    const r = h.rows();
    assert.deepEqual(r.map(x => x.id), ['id1', 'id2', 'id0', 'id4', 'id3']);
    assert.deepEqual(r.map(x => x.shown), ['part', 'yes', 'yes', 'yes', 'no']);
    assert.equal(r[0].transform, 'translate(0px,-30px)');
    assert.deepEqual(r[1].box, { x: 340, y: 140, w: 50, h: 40 });
    assert.deepEqual(r[1].badges, [{ cls: 'GeneLensMaster_badge.tier_3', text: '62B', rect: { x: 340, y: 140, w: 50, h: 20 } }]);
    assert.ok(r[0].el && !Object.keys(r[0]).includes('el'), "the row element is there but isn't printed");
    assert.ok(!format(r[0]).includes('MarketAnimalListItem_root'));
});

test("first() gives the first visible row, with its badges' text and styles", () => {
    const { h, rows } = page();
    const f = h.first();
    assert.equal(f.id, 'id1');
    assert.equal(f.shown, 'part');
    assert.deepEqual(f.viewport, { x: 0, y: 100, w: 800, h: 300 });
    const leaves = f.badges[0].leaves;
    assert.deepEqual(leaves.map(l => [l.cls, l.text, l.rect.w]), [['GeneLensMaster_score', '61', 0], ['GeneLensMaster_key', 'B', 8]]);
    assert.equal(leaves[0].textNodes, 1);
    assert.equal(leaves[0].style.color, 'rgb(1, 2, 3)');
    // A badge box outside the name column
    const row = rows[1];
    const box = row.querySelector(BOX);
    row.querySelector(HOST).removeChild(box);
    row.appendChild(box);
    assert.equal(h.first().box, 'outside its name column');
});

test('frames() and wait() wait as long as asked, and every() takes samples at the time asked', async () => {
    const p = page();
    await p.h.frames(3);
    assert.equal(p.frames(), 3);
    assert.equal(await p.h.wait(50), 50);
    let n = 0;
    const s = await p.h.every(0, 3, i => { n += 1; return i * 2; });
    assert.deepEqual(s.map(x => x.v), [0, 2, 4]);
    assert.equal(p.frames(), 5, 'every(0, …) waits a frame between samples');
    const t = await p.h.every(100, 2, () => { throw new Error('boom'); });
    assert.deepEqual(t.map(x => x.error), ['boom', 'boom']);
    assert.equal(t[1].t, 100);
});

test("the helpers reach the game's modules and debug actions, but refuse the Render Visualiser", async () => {
    const p = page();
    assert.deepEqual(await p.h.game('common/lib/preact'), { path: '/js/common/lib/preact.js' });
    await p.h.game('/js/common/core/DataStore.js');
    assert.equal(p.imports.at(-1), '/js/common/core/DataStore.js');
    assert.deepEqual(await p.h.actions(), ['Toggle Div Visualiser', 'Toggle Render Visualiser']);
    assert.equal(await p.h.inspector(), `ran ${INSPECTOR}`);
    await assert.rejects(p.h.action('Toggle Render Visualiser'), /refused: .*afterUpdate/);
    await assert.rejects(p.h.action('Nope'), /no debug action "Nope"/);
    assert.deepEqual(p.ran(), [INSPECTOR]);
    assert.ok(REFUSED['Toggle Render Visualiser']);
    assert.deepEqual(p.h.stats(), { passes: 3 });
});
