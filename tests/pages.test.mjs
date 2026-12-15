// BEAST's mod pages on the hub page (js/beast/pages.js; phase 4 plan 5d E1; Trade Center Master release 1 plan B4), on a
// small fake DOM: a page is built when its mod asks for it; it shows only while the trade centre is open and closes
// with it; one at a time; the X and Esc (the game's Cancel input, blocked) close it only; Lua's Show, Hide and Send;
// the page's send to Lua; Lua's hub-close.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createPages, CANCEL, DARKEN, ESC_GAP_MS, LAYERS, MAX_ERRORS, OPEN_CHECK_MS, PAUSE, TRADE_ROOT } from '../packs/BEAST/UI/UIGameface/js/beast/pages.js';

// elements with classes, children, text and listeners; querySelector by one class
function node(tag = 'div') {
    const classes = new Set();
    const listeners = {};
    const n = {
        tag, children: [], textContent: '', style: {},
        get className() { return [...classes].join(' '); },
        set className(v) { classes.clear(); for (const c of String(v).split(/\s+/).filter(Boolean)) classes.add(c); },
        classList: { contains: c => classes.has(c), add: c => classes.add(c), remove: c => classes.delete(c) },
        appendChild(c) { n.children.push(c); c.parentNode = n; return c; },
        addEventListener(ev, fn) { (listeners[ev] = listeners[ev] || []).push(fn); },
        dispatch(ev, extra = {}) {
            const e = { ...extra, stopped: false, prevented: false, stopPropagation() { e.stopped = true; }, preventDefault() { e.prevented = true; } };
            for (const fn of listeners[ev] || []) fn(e);
            return e;
        },
        querySelector(sel) {
            const cls = sel.replace(/^\./, '');
            for (const c of n.children) {
                if (c.classList.contains(cls)) return c;
                const deep = c.querySelector(sel);
                if (deep) return deep;
            }
            return null;
        },
    };
    return n;
}

function fakeDoc() {
    const body = node('body');
    const doc = { body, createElement: tag => node(tag), querySelector: sel => body.querySelector(sel) };
    const market = node();
    market.className = `HUBSubMenu_root ${TRADE_ROOT} hidden`;
    body.appendChild(market);
    return { doc, market, open: () => market.classList.remove('hidden'), close: () => market.classList.add('hidden') };
}

const MODS = [
    { name: 'Tcm', pages: [{ name: 'SalesDesk', title: 'Trade Center Master - Sales Desk', icon: 'img/icons/IconTrade.svg', width: 98 },
        { name: 'TradesDesk', title: 'Trade Center Master - Trades Desk', icon: '../../x.svg', width: 500 }] },
    { name: 'Plain' },
];

function setup(extra = {}) {
    const d = fakeDoc();
    const reports = [];
    const sent = [];
    const timers = new Map();
    let nextId = 1;
    const env = {
        document: d.doc,
        report: (m, s, t) => reports.push(`${m} ${s} ${t}`),
        trigger: (name, value) => sent.push([name, value]),
        setInterval: (fn, n) => { const id = nextId++; timers.set(id, { fn, n }); return id; },
        clearInterval: id => timers.delete(id),
        ...extra,
    };
    const pages = createPages(env);
    pages.onList(MODS);
    const tick = () => { for (const t of [...timers.values()]) t.fn(); };
    return { d, pages, reports, sent, timers, tick };
}

// a Cancel input as the game's Input.js dispatches it
const cancel = (pressed = true) => ({ inputName: CANCEL, button: { isPressed: () => pressed } });

test('a page is built when its mod asks for it: the frame in the page, hidden; null for a page not declared', () => {
    const s = setup();
    assert.equal(s.d.doc.body.children.length, 1, 'nothing built before a mod asks');
    const h = s.pages.handle('Tcm');
    assert.deepEqual(h.names(), ['SalesDesk', 'TradesDesk']);
    const p = h.get('SalesDesk');
    assert.equal(h.get('SalesDesk'), p, 'the same page each time');
    assert.equal(s.d.doc.body.children.length, 3, 'a dim layer and the card');
    const [scrim, root] = s.d.doc.body.children.slice(1);
    assert.ok(scrim.classList.contains('BEAST_pageScrim') && scrim.classList.contains('BEAST_pageOff'));
    assert.ok(root.classList.contains('BEAST_page') && root.classList.contains('BEAST_pageOff'));
    assert.equal(root.querySelector('.BEAST_pageTitle').textContent, 'Trade Center Master - Sales Desk');
    const x = root.querySelector('.BEAST_pageClose');
    assert.ok(x.classList.contains('BEAST_round'), 'the X is the game\'s round button');
    assert.ok(x.querySelector('.BEAST_iconClose'), 'with the game\'s close icon');
    assert.ok(root.querySelector('.BEAST_pageHead').querySelector('.BEAST_pageSplatter'), 'the game\'s header splatter');
    assert.equal(root.querySelector('.BEAST_pageBody'), p.body, 'the mod fills the body');
    assert.equal(h.get('Nope'), null);
    assert.deepEqual(s.pages.handle('Plain').names(), []);
    assert.equal(s.pages.handle('Plain').get('SalesDesk'), null, 'another mod\'s page is not this mod\'s');
});

test('a page\'s icon, as the game\'s card header draws one: before the title; none when left out or not one of the game\'s', () => {
    const s = setup();
    const h = s.pages.handle('Tcm');
    const head = h.get('SalesDesk').element.querySelector('.BEAST_pageHead');
    const icon = head.querySelector('.BEAST_pageIcon');
    assert.ok(icon, 'drawn');
    assert.equal(icon.style.backgroundImage, 'url(/img/icons/IconTrade.svg)');
    const order = head.children.map(c => c.className);
    assert.ok(order.indexOf('BEAST_pageIcon') < order.indexOf('BEAST_pageTitle'), 'before the title');
    assert.equal(h.get('TradesDesk').element.querySelector('.BEAST_pageIcon'), null, 'a path outside the game\'s icons: none');
});

test('a page\'s width: the card at most that many rem wide, centred; none when left out or out of range (UI list item 34)', () => {
    const s = setup();
    const h = s.pages.handle('Tcm');
    const style = h.get('SalesDesk').element.style;
    assert.equal(style.maxWidth, '98rem');
    assert.equal(style.left, '50%');
    assert.equal(style.transform, 'translateX(-50%)');
    assert.ok(!h.get('TradesDesk').element.style.maxWidth, '500 rem is past WIDTH_MAX: the 92% card');
});

test('show only while the trade centre is open; the page closes with it ("closed")', () => {
    const s = setup();
    const p = s.pages.handle('Tcm').get('SalesDesk');
    const seen = [];
    p.onShow(data => seen.push(['show', data]));
    p.onHide(why => seen.push(['hide', why]));
    assert.equal(p.show(), false, 'closed: not shown');
    assert.ok(s.reports.some(r => r.includes('not shown, Animal Trading & Storage is closed')));
    assert.equal(p.isShown(), false);
    s.d.open();
    assert.equal(p.show({ species: 'Cheetah' }), true);
    assert.equal(p.isShown(), true);
    assert.equal(p.element.classList.contains('BEAST_pageOff'), false);
    assert.equal(s.timers.size, 1, 'the trade centre is watched while it shows');
    assert.equal([...s.timers.values()][0].n, OPEN_CHECK_MS);
    s.tick();
    assert.equal(p.isShown(), true, 'still open: still shown');
    s.d.close();
    s.tick();
    assert.equal(p.isShown(), false);
    assert.equal(p.element.classList.contains('BEAST_pageOff'), true);
    assert.equal(s.timers.size, 0, 'not watched once closed');
    assert.deepEqual(seen, [['show', { species: 'Cheetah' }], ['hide', 'closed']]);
});

test('one page at a time: showing one closes the other ("another"); hide() and the X close it', () => {
    const s = setup();
    s.d.open();
    const a = s.pages.handle('Tcm').get('SalesDesk');
    const b = s.pages.handle('Tcm').get('TradesDesk');
    const why = [];
    a.onHide(w => why.push(`a:${w}`));
    b.onHide(w => why.push(`b:${w}`));
    a.show();
    b.show();
    assert.equal(a.isShown(), false);
    assert.equal(b.isShown(), true);
    assert.equal(s.pages.shown(), b);
    assert.equal(b.hide(), true);
    assert.equal(b.hide(), false, 'already hidden');
    a.show();
    a.element.querySelector('.BEAST_pageClose').dispatch('click');
    assert.equal(a.isShown(), false);
    assert.deepEqual(why, ['a:another', 'b:mod', 'a:x']);
    // the card keeps its clicks, and the dim layer its clicks and wheel, from the game under them
    assert.equal(a.element.dispatch('click').stopped, true);
    const w = s.d.doc.body.children[1].dispatch('wheel');
    assert.equal(w.stopped && w.prevented, true);
    // the card's wheel: kept, and its default cancelled, as the game's Input.js cancels it on the document, so the hub
    // page behind doesn't scroll (TCM UI list item 5); its clicks and presses keep their default (its text boxes)
    const cw = a.element.dispatch('wheel');
    assert.equal(cw.stopped && cw.prevented, true, 'the card\'s wheel scrolls nothing behind it');
    const cc = a.element.dispatch('click');
    const cd = a.element.dispatch('mousedown');
    assert.equal(cc.prevented || cd.prevented, false, 'the card\'s clicks and presses keep their default');
});

test('Esc: while a page shows, the Cancel input closes it and every game input is blocked; otherwise the game has them', () => {
    let now = 1000;
    const s = setup({ now: () => now });
    s.d.open();
    const p = s.pages.handle('Tcm').get('SalesDesk');
    const why = [];
    p.onHide(w => why.push(w));
    assert.equal(s.pages.blockInput(cancel()), false, 'no page shown: the game closes the trade centre');
    p.show();
    assert.equal(s.pages.blockInput({ inputName: 'UI_Select', button: { isPressed: () => true } }), true, 'other game inputs are blocked too (Kitten on #76)');
    assert.equal(s.pages.blockInput({ inputName: 'UI_Tab_Next', axis: {} }), true);
    assert.equal(p.isShown(), true, 'and close nothing');
    assert.equal(s.pages.blockInput(cancel(false)), true, 'a Cancel that isn\'t the press is blocked too');
    assert.equal(p.isShown(), true, 'and closes nothing');
    assert.equal(s.pages.blockInput(cancel(true)), true, 'the press is blocked');
    assert.equal(p.isShown(), false, 'and closes the page');
    assert.deepEqual(why, ['esc']);
    now += ESC_GAP_MS;
    assert.equal(s.pages.blockInput(cancel(true)), false, 'the next Esc is the game\'s: it closes the trade centre');
    assert.equal(s.pages.blockInput(null), false);
});

test('Esc in a text box of a page takes the caret out; other keys, and Esc elsewhere, are left alone (S37)', () => {
    const s = setup();
    s.d.open();
    const p = s.pages.handle('Tcm').get('SalesDesk');
    p.show();
    const box = tagName => ({ tagName, blurs: 0, blur() { this.blurs += 1; } });
    const input = box('INPUT'), area = box('textarea'), div = box('DIV');
    for (const [target, key, keyCode, blurs] of [[input, 'a', 65, 0], [input, 'Enter', 13, 0], [input, 'Escape', 27, 1], [area, undefined, 27, 1], [div, 'Escape', 27, 0]]) {
        const e = p.element.dispatch('keydown', { target, key, keyCode });
        assert.deepEqual([target.blurs, e.stopped], [blurs, blurs === 1], `${target.tagName} ${key}`);
    }
    assert.equal(p.isShown(), true, 'the page stays; the next Esc closes it');
});

test('a message of the game over a page: it has the game\'s inputs, and it is drawn above the page (S37: "Quit Planet Zoo 2?" behind it)', () => {
    let now = 1000;
    const s = setup({ now: () => now });
    s.d.open();
    const p = s.pages.handle('Tcm').get('SalesDesk');
    p.show();
    const body = s.d.doc.body;
    const layers = body.appendChild(node()), tooltip = layers.appendChild(node());
    layers.className = LAYERS;
    tooltip.className = 'Layer_background';
    assert.equal(s.pages.blockInput({ inputName: 'UI_Select' }), true, 'a tooltip or the saving sign: the page keeps the inputs');
    const message = layers.appendChild(node());
    message.className = `Layer_background ${DARKEN}`;
    assert.equal(s.pages.blockInput({ inputName: 'UI_Select' }), false);
    assert.equal(s.pages.blockInput(cancel()), false, 'Esc answers the message');
    assert.equal(p.isShown(), true, 'and leaves the page');
    layers.classList.add('hideAllLayers');
    assert.equal(s.pages.blockInput({ inputName: 'UI_Select' }), true, 'the game hides its layers');
    const css = readFileSync(new URL('../packs/BEAST/UI/UIGameface/css/beast/fieldkit.css', import.meta.url), 'utf8');
    const z = rule => Number(css.match(new RegExp(`\\n${rule.replace(/\./g, '\\.')} \\{[^}]*z-index: (\\d+)`))[1]);
    assert.ok(z('.LayerCollection') > z('.BEAST_page.BEAST_pageOver') && z('.BEAST_page.BEAST_pageOver') > z('.BEAST_page'));
});

test('the game\'s onShouldBlockInput is hooked once, when the first page is built', async () => {
    const added = [];
    let loads = 0;
    const s = setup({ loadInput: async () => { loads += 1; return { onShouldBlockInput: { add: fn => added.push(fn) } }; } });
    await new Promise(r => setImmediate(r));
    assert.equal(loads, 0, 'no page, no import');
    s.pages.handle('Tcm').get('SalesDesk');
    s.pages.handle('Tcm').get('TradesDesk');
    await new Promise(r => setImmediate(r));
    assert.equal(loads, 1);
    assert.equal(added.length, 1);
    assert.equal(added[0], s.pages.blockInput);
    assert.equal(s.pages.useInput({ add: fn => added.push(fn) }), false, 'once');
    // Input.js without the signal: reported
    const t = setup({ loadInput: async () => ({}) });
    t.pages.handle('Tcm').get('SalesDesk');
    await new Promise(r => setImmediate(r));
    assert.ok(t.reports.some(r => r.includes('onShouldBlockInput is missing')));
});

test('Lua\'s Show, Hide and Send (BEAST_Page); the page\'s send to Lua (BEAST_PageEvent)', () => {
    const s = setup();
    s.d.open();
    const p = s.pages.handle('Tcm').get('SalesDesk');
    const seen = [];
    p.onShow(d => seen.push(`show:${JSON.stringify(d)}`));
    p.onHide(w => seen.push(`hide:${w}`));
    p.onEvent((ev, d) => seen.push(`event:${ev}:${JSON.stringify(d)}`));
    s.pages.onPush({ mod: 'Tcm', page: 'SalesDesk', op: 'show', data: { n: 1 } });
    s.pages.onPush(JSON.stringify({ mod: 'Tcm', page: 'SalesDesk', op: 'send', event: 'prices', data: [1, 2] }));
    s.pages.onPush({ mod: 'Tcm', page: 'SalesDesk', op: 'hide' });
    s.pages.onPush({ mod: 'Tcm', page: 'Nope', op: 'show' });
    s.pages.onPush('not json');
    assert.deepEqual(seen, ['show:{"n":1}', 'event:prices:[1,2]', 'hide:lua']);
    assert.equal(p.send('list', 12), true);
    p.send('a\tb', 'text\twith a tab');
    assert.deepEqual(s.sent, [['BEAST_PageEvent', 'Tcm\tSalesDesk\tlist\t12'], ['BEAST_PageEvent', 'Tcm\tSalesDesk\ta b\ttext\twith a tab']]);
});

test('Lua\'s hub-close closes the page ("world"); a listener that throws is reported and the others run', () => {
    const s = setup();
    s.d.open();
    const p = s.pages.handle('Tcm').get('SalesDesk');
    const why = [];
    p.onHide(() => { throw new Error('boom'); });
    const stop = p.onHide(w => why.push(w));
    p.show();
    s.pages.onHub(true);
    assert.equal(p.isShown(), true, 'hub-open changes nothing');
    s.pages.onHub(false);
    assert.equal(p.isShown(), false);
    assert.deepEqual(why, ['world']);
    assert.ok(s.reports.some(r => r === 'Tcm error page hide listener: boom'), 'an error, not a fail: the mod still runs');
    stop();
    p.show();
    p.hide();
    assert.deepEqual(why, ['world'], 'a removed listener hears nothing');
});

test('a listener that throws is switched off after MAX_ERRORS errors, reported twice; the others keep running', () => {
    const s = setup();
    s.d.open();
    const p = s.pages.handle('Tcm').get('SalesDesk');
    let calls = 0;
    const heard = [];
    p.onEvent(() => { calls += 1; throw new Error('bad'); });
    p.onEvent(ev => heard.push(ev));
    for (let i = 0; i < 5; i++) s.pages.onPush({ mod: 'Tcm', page: 'SalesDesk', op: 'send', event: `e${i}` });
    assert.equal(calls, MAX_ERRORS);
    assert.equal(heard.length, 5);
    assert.deepEqual(s.reports, ['Tcm error page event listener: bad',
        `Tcm error page event listener switched off after ${MAX_ERRORS} errors; last: bad`]);
});

// ----- ZBM plan B6: park pages -----
const PARK_MODS = [
    { name: 'Zbm', pages: [{ name: 'Main', title: 'Zoo Breeding Master', where: 'park', width: 98 }, { name: 'Desk', title: 'A hub page' }] },
];

function parkSetup() {
    const s = setup();
    s.pages.onList(PARK_MODS, 'park');
    return s;
}

test('on the park page: only park pages are built; on the hub page, only hub pages', () => {
    const s = parkSetup();
    assert.equal(s.pages.where(), 'park');
    const h = s.pages.handle('Zbm');
    assert.deepEqual(h.names(), ['Main']);
    assert.equal(h.get('Desk'), null, 'a hub page is not built on the park page');
    assert.ok(h.get('Main'));
    const hub = setup();
    hub.pages.onList(PARK_MODS, 'hub');
    assert.deepEqual(hub.pages.handle('Zbm').names(), ['Desk']);
    assert.equal(hub.pages.handle('Zbm').get('Main'), null, 'a park page is not built on the hub page');
});

test('a park page shows with no trade centre, needs no watch, and closes on X, Esc, park-close; the hub gate leaves it', () => {
    const s = parkSetup();
    const p = s.pages.handle('Zbm').get('Main');
    const why = [];
    p.onHide(w => why.push(w));
    assert.equal(s.pages.tradeOpen(), false);
    assert.equal(p.show({ species: 'Cheetah' }), true, 'shows in the zoo');
    assert.equal(p.isShown(), true);
    assert.equal(s.timers.size, 0, 'no trade-centre watch');
    s.tick();
    s.pages.onHub(false);
    assert.equal(p.isShown(), true, 'hub-close is not the park\'s');
    assert.equal(s.pages.blockInput(cancel()), true, 'Esc is blocked from the game');
    assert.equal(p.isShown(), false);
    p.show();
    s.pages.onPark(false);
    assert.equal(p.isShown(), false);
    p.show();
    p.element.children[0].children.find(c => c.classList.contains('BEAST_pageClose')).dispatch('click');
    assert.deepEqual(why, ['esc', 'world', 'x']);
    assert.equal(p.element.style.maxWidth, '98rem');
});

test('park-close leaves a hub page alone; Lua\'s pushes reach a park page', () => {
    const hub = setup();
    hub.d.open();
    const desk = hub.pages.handle('Tcm').get('SalesDesk');
    desk.show();
    hub.pages.onPark(false);
    assert.equal(desk.isShown(), true, 'park-close is not the hub\'s');
    const s = parkSetup();
    const p = s.pages.handle('Zbm').get('Main');
    const seen = [];
    p.onShow(d => seen.push(`show ${d && d.n}`));
    p.onEvent((e, d) => seen.push(`${e} ${d}`));
    s.pages.onPush({ mod: 'Zbm', page: 'Main', op: 'show', data: { n: 1 } });
    s.pages.onPush({ mod: 'Zbm', page: 'Main', op: 'send', event: 'plan', data: 'x' });
    s.pages.onPush({ mod: 'Zbm', page: 'Desk', op: 'show' });
    s.pages.onPush({ mod: 'Zbm', page: 'Main', op: 'hide' });
    assert.deepEqual(seen, ['show 1', 'plan x']);
    assert.equal(p.isShown(), false);
    p.send('run', 'Cheetah');
    assert.deepEqual(s.sent.at(-1), ['BEAST_PageEvent', 'Zbm\tMain\trun\tCheetah']);
});

test('Esc in a zoo is the game\'s PauseMenu input: it closes a park page; one press closes one page (S37a)', () => {
    let now = 1000;
    const s = setup({ now: () => now });
    s.pages.onList(PARK_MODS, 'park');
    const p = s.pages.handle('Zbm').get('Main');
    const why = [];
    p.onHide(w => why.push(w));
    p.show();
    const pause = { inputName: PAUSE, button: { isPressed: () => true } };
    assert.equal(s.pages.blockInput(pause), true, 'blocked: no pause menu');
    assert.equal(p.isShown(), false);
    assert.deepEqual(why, ['esc']);
    // the settings page over the mod's page: Cancel and PauseMenu from one press close the top one only
    p.show();
    const over = s.pages.beastPage('Settings', 'BEAST settings');
    over.show();
    now += ESC_GAP_MS;
    s.pages.blockInput(cancel());
    s.pages.blockInput(pause);
    assert.equal(over.isShown(), false);
    assert.equal(p.isShown(), true, 'the second input of the same press closes nothing');
    now += ESC_GAP_MS;
    s.pages.blockInput(pause);
    assert.equal(p.isShown(), false, 'the next press closes the mod\'s page');
    now += ESC_GAP_MS;
    assert.equal(s.pages.blockInput({ inputName: PAUSE, button: { isPressed: () => false } }), false, 'no page: the game\'s own');
});

test('Esc in the trade centre sends PauseMenu then Cancel: the press that closes the page doesn\'t go Back as well (S37b)', () => {
    let now = 1000;
    const s = setup({ now: () => now });
    s.d.open();
    const p = s.pages.handle('Tcm').get('SalesDesk');
    // a slow onHide: the gap counts from the end of the close
    p.onHide(() => { now += ESC_GAP_MS + 50; });
    const pause = () => ({ inputName: PAUSE, button: { isPressed: () => true } });
    for (const [first, second] of [[pause, cancel], [cancel, pause]]) {
        p.show();
        assert.equal(s.pages.blockInput(first()), true);
        assert.equal(p.isShown(), false, 'the first closes the page');
        now += 1;
        assert.equal(s.pages.blockInput(second()), true, 'the second of the same press stays blocked');
        assert.equal(s.pages.blockInput({ inputName: 'UI_Select', button: { isPressed: () => true } }), false, 'other inputs are the game\'s again');
        now += ESC_GAP_MS;
        assert.equal(s.pages.blockInput(second()), false, 'the next press is the game\'s');
    }
    // a page closed another way blocks nothing
    p.show();
    p.hide();
    assert.equal(s.pages.blockInput(cancel()), false);
});
