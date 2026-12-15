// ToolbarTest's park script (lab/p4/ToolbarTest; Zoo Breeding Master release 1 plan B7) with BEAST's real toolbar
// (toolbarcore.js), on a small fake DOM: two buttons; Good toggles; Bad is off after MAX_ERRORS, Good kept.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createToolbar, MAX_ERRORS, TOOLS_ROOT } from '../packs/BEAST/UI/UIGameface/js/beast/toolbarcore.js';
import { install } from '../lab/p4/ToolbarTest/UI/UIGameface/js/mods/toolbartest/park.js';

function node() {
    const classes = new Set();
    const listeners = {};
    const n = {
        children: [], textContent: '', style: {}, parentNode: null, box: null,
        get className() { return [...classes].join(' '); },
        set className(v) { classes.clear(); for (const c of String(v).split(/\s+/).filter(Boolean)) classes.add(c); },
        classList: { contains: c => classes.has(c), add: c => classes.add(c), remove: c => classes.delete(c) },
        appendChild(c) { if (c.parentNode) c.parentNode.removeChild(c); n.children.push(c); c.parentNode = n; return c; },
        removeChild(c) { n.children = n.children.filter(x => x !== c); c.parentNode = null; return c; },
        addEventListener(ev, fn) { (listeners[ev] = listeners[ev] || []).push(fn); },
        fire(ev) { for (const fn of listeners[ev] || []) fn({ stopPropagation() {} }); },
        getBoundingClientRect: () => n.box || { left: 0, top: 0, width: 0, height: 0, bottom: 0 },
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

test('TT Good and TT Bad above the column; Good toggles; Bad switched off after MAX_ERRORS, Good kept', () => {
    const body = node();
    const doc = { body, createElement: () => node(), querySelector: sel => body.querySelector(sel) };
    const tools = body.appendChild(node());
    tools.className = TOOLS_ROOT;
    tools.box = { left: 0, top: 700, width: 60, height: 300, bottom: 1000 };
    const reports = [];
    const bar = createToolbar({ document: doc, innerHeight: () => 1080, report: (m, s, t) => reports.push(`${m} ${s} ${t}`),
        setInterval: () => 1, clearInterval: () => {} });
    const tt = install(spec => bar.addToolbarButton(spec));
    assert.equal(typeof tt.good, 'function');
    assert.equal(typeof tt.bad, 'function');
    assert.deepEqual(bar.stats().ids, ['ToolbarTest:good', 'ToolbarTest:bad']);
    const [good, bad] = bar.dock().children;
    good.fire('click');
    assert.equal(tt.isOn(), true);
    assert.ok(good.children[0].classList.contains('toggled'));
    for (let i = 0; i < MAX_ERRORS; i++) bad.fire('click');
    assert.deepEqual(bar.stats().ids, ['ToolbarTest:good']);
    assert.equal(reports.length, 2);
    assert.ok(reports[1].startsWith('ToolbarTest error toolbar button bad switched off'));
    good.fire('click');
    assert.equal(tt.isOn(), false, 'Good still works');
});
