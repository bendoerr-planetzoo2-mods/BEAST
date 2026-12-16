// Test js/beast/hookcore.js: mods' hooks on the page's components.
//
// Usage: node --test tests/hooks.test.mjs

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHooks, MAX_ERRORS } from '../packs/BEAST/UI/UIGameface/js/beast/hookcore.js';

function el(...classes) {
    const set = new Set(classes);
    return { classList: { contains: c => set.has(c) }, reads: 0 };
}

function fake(opts = {}) {
    const options = {};
    const reports = [];
    let t = 0;
    const earlier = [];
    if (opts.previous) options.afterUpdate = c => earlier.push(c);
    const h = createHooks({ options, report: (m, s, x) => reports.push(`${m} ${s} ${x}`), now: () => (t += 1) });
    // preact's call after an update
    const update = component => options.afterUpdate && options.afterUpdate(component, {}, {}, {});
    return { h, options, reports, earlier, update };
}

test('a hook runs after each update of a component with its class, and gets the root element', () => {
    const f = fake();
    const calls = [];
    assert.equal(f.h.addComponentHook({ mod: 'TCM', id: 'quick', root: 'Panel_root', after: (e, c) => calls.push([e, c]) }), true);
    const panel = { base: el('Panel_root', 'show') };
    const other = { base: el('Other_root') };
    f.update(panel);
    f.update(other);
    f.update(panel);
    assert.equal(calls.length, 2);
    assert.equal(calls[0][0], panel.base);
    assert.equal(calls[0][1], panel);
    assert.deepEqual(f.reports, []);
});

test("preact isn't touched until a hook is added, and a component without a root element is skipped", () => {
    const f = fake();
    assert.equal(f.options.afterUpdate, undefined, "preact isn't touched until a hook is added");
    let n = 0;
    f.h.addComponentHook({ mod: 'TCM', id: 'quick', root: 'Panel_root', after: () => { n += 1; } });
    f.update({ base: null });
    f.update({});
    f.update(null);
    assert.equal(n, 0);
});

test('hooks on one panel run by order, then mod, then ID, after any earlier afterUpdate', () => {
    const f = fake({ previous: true });
    const order = [];
    f.h.addComponentHook({ mod: 'Zed', id: 'b', root: 'Panel_root', order: 5, after: () => order.push('Zed:b') });
    f.h.addComponentHook({ mod: 'Ann', id: 'a', root: 'Panel_root', order: 5, after: () => order.push('Ann:a') });
    f.h.addComponentHook({ mod: 'Bob', id: 'c', root: 'Panel_root', order: 1, after: () => order.push('Bob:c') });
    f.h.addComponentHook({ mod: 'Ann', id: 'x', root: 'Panel_root', order: 5, after: () => order.push('Ann:x') });
    const panel = { base: el('Panel_root') };
    f.update(panel);
    assert.deepEqual(order, ['Bob:c', 'Ann:a', 'Ann:x', 'Zed:b']);
    assert.deepEqual(f.earlier, [panel], 'the earlier afterUpdate still sees every update');
});

test('a hook that throws is reported once and switched off after MAX_ERRORS errors; the others go on', () => {
    const f = fake();
    let good = 0;
    let bad = 0;
    f.h.addComponentHook({ mod: 'PanelHookTest', id: 'good', root: 'Panel_root', after: () => { good += 1; } });
    f.h.addComponentHook({ mod: 'PanelHookTest', id: 'bad', root: 'Panel_root', after: () => { bad += 1; throw new Error('boom'); } });
    const panel = { base: el('Panel_root') };
    for (let i = 0; i < MAX_ERRORS + 2; i++) f.update(panel);
    assert.equal(MAX_ERRORS, 3);
    assert.equal(bad, MAX_ERRORS, "it isn't called once it is off");
    assert.equal(good, MAX_ERRORS + 2);
    assert.deepEqual(f.reports, [
        'PanelHookTest fail component hook bad: boom',
        'PanelHookTest fail component hook bad switched off after 3 errors in a row; last: boom',
    ]);
    const s = f.h.stats();
    assert.equal(s.errors, 3);
    assert.deepEqual(s.hooks, ['PanelHookTest:bad (off)', 'PanelHookTest:good']);
});

test('a hook that fails only now and then is never switched off', () => {
    const f = fake();
    let n = 0;
    f.h.addComponentHook({ mod: 'TCM', id: 'flaky', root: 'Panel_root', after: () => { n += 1; if (n % 3 !== 0) throw new Error('now and then'); } });
    const panel = { base: el('Panel_root') };
    for (let i = 0; i < 30; i++) f.update(panel);
    assert.equal(n, 30, 'two failures, then a success, ten times: never three in a row');
    assert.deepEqual(f.h.stats().hooks, ['TCM:flaky']);
});

test('if reporting an error throws, the next hook still runs', () => {
    const options = {};
    let after = 0;
    const h = createHooks({ options, report: () => { throw new Error('no log'); }, now: () => 0 });
    h.addComponentHook({ mod: 'A', id: 'bad', root: 'Panel_root', order: 1, after: () => { throw new Error('boom'); } });
    h.addComponentHook({ mod: 'B', id: 'good', root: 'Panel_root', order: 2, after: () => { after += 1; } });
    const panel = { base: el('Panel_root') };
    for (let i = 0; i < 4; i++) options.afterUpdate(panel);
    assert.equal(after, 4);
    assert.deepEqual(h.stats().hooks, ['A:bad (off)', 'B:good']);
});

test("a hook never throws into the game's redraw, even if reporting the error fails", () => {
    const options = {};
    const h = createHooks({ options, report: () => { throw new Error('no log'); }, now: () => 0 });
    h.addComponentHook({ mod: 'TCM', id: 'quick', root: 'Panel_root', after: () => { throw new Error('boom'); } });
    assert.doesNotThrow(() => options.afterUpdate({ base: el('Panel_root') }));
});

test("a component's hooks are looked up once, and again when its root element changes or a hook is added", () => {
    const f = fake();
    let reads = 0;
    const counted = cls => ({ classList: { contains: c => { reads += 1; return c === cls; } } });
    f.h.addComponentHook({ mod: 'TCM', id: 'quick', root: 'Panel_root', after: () => {} });
    const panel = { base: counted('Panel_root') };
    for (let i = 0; i < 50; i++) f.update(panel);
    assert.equal(reads, 1, 'one class check for 50 updates');
    panel.base = counted('Panel_root');
    f.update(panel);
    assert.equal(reads, 2, 'a new root element is looked up again');
    let late = 0;
    f.h.addComponentHook({ mod: 'GLM', id: 'late', root: 'Panel_root', after: () => { late += 1; } });
    f.update(panel);
    assert.equal(late, 1, 'a hook added later reaches a component already seen');
});

test("the stats have the hooks' calls and times", () => {
    const f = fake();
    f.h.addComponentHook({ mod: 'TCM', id: 'quick', root: 'Panel_root', after: () => {} });
    const panel = { base: el('Panel_root') };
    f.update(panel);
    f.update(panel);
    f.update({ base: el('Other') });
    const s = f.h.stats();
    assert.equal(s.calls, 2);
    assert.ok(s.ms > 0);
    assert.deepEqual(s.hooks, ['TCM:quick']);
});

test('a bad hook is refused and reported, and the earlier hooks go on', () => {
    const f = fake();
    let n = 0;
    f.h.addComponentHook({ mod: 'TCM', id: 'quick', root: 'Panel_root', after: () => { n += 1; } });
    const bad = [
        [null, 'BEAST', 'a hook is an object'],
        [{ mod: '1x', id: 'a', root: 'R', after() {} }, 'BEAST', 'mod must be'],
        [{ mod: 'TCM', id: 'a b', root: 'R', after() {} }, 'TCM', 'id must be'],
        [{ mod: 'TCM', id: 'b', root: '.R', after() {} }, 'TCM', 'root must be one class name'],
        [{ mod: 'TCM', id: 'b', root: 'R x', after() {} }, 'TCM', 'root must be one class name'],
        [{ mod: 'TCM', id: 'b', root: 'R' }, 'TCM', 'after must be a function'],
        [{ mod: 'TCM', id: 'b', root: 'R', order: '1', after() {} }, 'TCM', 'order must be a number'],
        [{ mod: 'TCM', id: 'quick', root: 'R', after() {} }, 'TCM', 'TCM already has a hook quick'],
    ];
    for (const [spec, mod, why] of bad) {
        f.reports.length = 0;
        assert.equal(f.h.addComponentHook(spec), false, JSON.stringify(spec));
        assert.equal(f.reports.length, 1);
        assert.ok(f.reports[0].startsWith(`${mod} fail addComponentHook refused: ${why}`), f.reports[0]);
    }
    f.update({ base: el('Panel_root') });
    assert.equal(n, 1);
    assert.deepEqual(f.h.stats().hooks, ['TCM:quick']);
});
