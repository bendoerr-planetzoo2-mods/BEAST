// Test PanelHookTest's hub script: its chips stay on the panel when the game redraws it.
//
// Usage: node --test tests/panelhooktest.test.mjs

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHooks, MAX_ERRORS } from '../packs/BEAST/UI/UIGameface/js/beast/hookcore.js';
import { install, ROOT, ACTIONS } from '../lab/PanelHookTest/UI/UIGameface/js/mods/panelhooktest/hub.js';

// A small DOM
function node(className = '') {
    const n = {
        className, children: [], textContent: '',
        get classList() { const set = new Set(n.className.split(/\s+/).filter(Boolean)); return { contains: c => set.has(c) }; },
        appendChild(c) { n.children.push(c); c.parentNode = n; return c; },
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
const doc = { createElement: () => node() };

function panel() {
    const root = node(`${ROOT} HUBSubMenuInfoPanel_infoPanel`);
    const actions = root.appendChild(node(ACTIONS.slice(1)));
    actions.appendChild(node('Button'));
    return { root, actions, component: { base: root } };
}

test('the two chips come last on the panel and stay there, even after the failing hook is switched off', () => {
    const options = {};
    const reports = [];
    const h = createHooks({ options, report: (m, s, t) => reports.push(`${m} ${s} ${t}`), now: () => 0 });
    assert.deepEqual(install(h.addComponentHook, doc), [true, true, true]);
    const p = panel();
    for (let i = 0; i < 5; i++) options.afterUpdate(p.component);
    assert.deepEqual(p.actions.children.map(c => c.textContent), ['', 'PH-A', 'PH-B'], "each chip is there once, after the game's buttons");
    assert.deepEqual(h.stats().hooks, ['PanelHookTest:a', 'PanelHookTest:b', 'PanelHookTest:c (off)']);
    assert.equal(reports.length, 2);
    assert.ok(reports[1].startsWith(`PanelHookTest fail component hook c switched off after ${MAX_ERRORS} errors`));
    // A redraw drops the chips, and the next update puts them back
    p.actions.children.splice(1);
    options.afterUpdate(p.component);
    assert.deepEqual(p.actions.children.map(c => c.textContent), ['', 'PH-A', 'PH-B']);
});

test('on a panel without its buttons yet, nothing is added and nothing throws', () => {
    const options = {};
    const h = createHooks({ options, report: () => {}, now: () => 0 });
    install(h.addComponentHook, doc);
    const root = node(ROOT);
    assert.doesNotThrow(() => options.afterUpdate({ base: root }));
    assert.equal(root.children.length, 0);
});
