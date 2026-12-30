import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHooks, MAX_ERRORS } from '../packs/BEAST/UI/UIGameface/js/beast/hookcore.js';
import { install, POPUP, ROOT, ACTIONS } from '../lab/PanelHookTest/UI/UIGameface/js/mods/panelhooktest/hub.js';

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
    assert.deepEqual(install(h.addComponentHook, doc), [true, true, true, true, true, true]);
    const p = panel();
    for (let i = 0; i < 5; i++) options.afterUpdate(p.component);
    assert.deepEqual(p.actions.children.map(c => c.textContent), ['', 'PH-A', 'PH-B'], "each chip is there once, after the game's buttons");
    assert.deepEqual(h.stats().hooks, ['PanelHookTest:a', 'PanelHookTest:d', 'PanelHookTest:b', 'PanelHookTest:e', 'PanelHookTest:c (off)', 'PanelHookTest:f']);
    assert.equal(reports.length, 2);
    assert.ok(reports[1].startsWith(`PanelHookTest fail component hook c switched off after ${MAX_ERRORS} errors`));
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

test('the Genealogy screen gets two drawn chips, and the change that returns false leaves none', () => {
    const options = {};
    const reports = [];
    const hooks = createHooks({ options, report: (m, s, t) => reports.push(t), now: () => 0 });
    const h = (nodeName, attributes, ...children) => ({ nodeName, attributes, children });
    install(hooks.addComponentHook, doc, h);
    class Popup {
        _geneticsContext = ['genealogy', 'genetics'];
        enqueueForceUpdate() {}
        render() { return h('modal', { rootClassName: POPUP }, h('div', { className: 'GenealogyPopup_left' }, 'genes')); }
    }
    options.afterUpdate(Object.assign(new Popup(), { base: node(POPUP) }));
    for (let i = 0; i < 2; i++) {
        const [, ...chips] = new Popup().render().children[0].children;
        assert.deepEqual(chips.map(c => c.children[0]), ['PH-D', 'PH-E']);
    }
    assert.deepEqual(reports, ['component hook f switched off: its change returned false']);
});
