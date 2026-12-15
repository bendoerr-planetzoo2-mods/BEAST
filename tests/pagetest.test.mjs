// PageTest's hub page (lab/p4/PageTest; Trade Center Master release 1 plan B4) with BEAST's real pages (pages.js) and
// component hooks (hookcore.js), on a small fake DOM: the chips open their pages; Ping goes to Lua; Lua's pong shows.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHooks } from '../packs/BEAST/UI/UIGameface/js/beast/hookcore.js';
import { createPages, TRADE_ROOT } from '../packs/BEAST/UI/UIGameface/js/beast/pages.js';
import { install, ROOT, ACTIONS } from '../lab/p4/PageTest/UI/UIGameface/js/mods/pagetest/hub.js';
import { install as installPark, CHIP } from '../lab/p4/PageTest/UI/UIGameface/js/mods/pagetest/park.js';

function node() {
    const classes = new Set();
    const listeners = {};
    const n = {
        children: [], textContent: '',
        get className() { return [...classes].join(' '); },
        set className(v) { classes.clear(); for (const c of String(v).split(/\s+/).filter(Boolean)) classes.add(c); },
        classList: { contains: c => classes.has(c), add: c => classes.add(c), remove: c => classes.delete(c) },
        appendChild(c) { n.children.push(c); return c; },
        addEventListener(ev, fn) { (listeners[ev] = listeners[ev] || []).push(fn); },
        click() { for (const fn of listeners.click || []) fn({ stopPropagation() {}, preventDefault() {} }); },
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

test('PT-1 and PT-2 open pages One and Two; Ping goes to Lua and the pong shows on the page', () => {
    const body = node();
    const doc = { body, createElement: () => node(), querySelector: sel => body.querySelector(sel) };
    const market = body.appendChild(node());
    market.className = TRADE_ROOT;
    const sent = [];
    const pages = createPages({ document: doc, report: () => {}, trigger: (n, v) => sent.push([n, v]), setInterval: () => 1, clearInterval: () => {} });
    pages.onList([{ name: 'PageTest', pages: [{ name: 'One', title: 'PageTest - One' }, { name: 'Two', title: 'PageTest - Two' }] }]);
    const options = {};
    const h = createHooks({ options, report: () => {}, now: () => 0 });
    assert.deepEqual(install(h.addComponentHook, doc, pages.handle('PageTest')), [true, true]);
    const panel = node();
    panel.className = ROOT;
    const actions = panel.appendChild(node());
    actions.className = ACTIONS.slice(1);
    options.afterUpdate({ base: panel });
    assert.deepEqual(actions.children.map(c => c.textContent), ['PT-1', 'PT-2']);
    actions.children[1].click();
    const two = pages.handle('PageTest').get('Two');
    assert.equal(two.isShown(), true);
    actions.children[0].click();
    assert.equal(two.isShown(), false, 'one page at a time');
    const one = pages.handle('PageTest').get('One');
    assert.equal(one.isShown(), true);
    one.body.children[0].click();
    assert.deepEqual(sent, [['BEAST_PageEvent', 'PageTest\tOne\tping\tOne-1']]);
    pages.onPush({ mod: 'PageTest', page: 'One', op: 'send', event: 'pong', data: 'One-1' });
    assert.equal(one.body.children[1].textContent, 'shown | ping One-1 | pong: One-1');
});

test('PT-Z, on the park page, opens page Zoo with no trade centre; Ping goes to Lua (ZBM plan B6)', () => {
    const body = node();
    const doc = { body, createElement: () => node(), querySelector: sel => body.querySelector(sel) };
    const sent = [];
    const pages = createPages({ document: doc, report: () => {}, trigger: (n, v) => sent.push([n, v]), setInterval: () => 1, clearInterval: () => {} });
    pages.onList([{ name: 'PageTest', pages: [{ name: 'Zoo', title: 'PageTest - Zoo', where: 'park', width: 60 }] }], 'park');
    const zoo = installPark(doc, pages.handle('PageTest'));
    installPark(doc, pages.handle('PageTest'));
    const chips = body.children.filter(c => c.classList.contains(CHIP));
    assert.equal(chips.length, 1, 'one chip, however often installed');
    assert.equal(chips[0].textContent, 'PT-Z');
    chips[0].click();
    assert.equal(zoo.isShown(), true);
    zoo.body.children[0].click();
    assert.deepEqual(sent, [['BEAST_PageEvent', 'PageTest\tZoo\tping\tZoo-1']]);
    const hub = createPages({ document: doc, report: () => {}, trigger: () => {}, setInterval: () => 1, clearInterval: () => {} });
    hub.onList([{ name: 'PageTest', pages: [{ name: 'Zoo', title: 'PageTest - Zoo', where: 'park' }] }], 'hub');
    assert.throws(() => installPark(doc, hub.handle('PageTest')), /no page Zoo/, 'not on the hub page');
});
