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
    const update = component => options.afterUpdate && options.afterUpdate(component, {}, {}, {});
    return { h, options, reports, earlier, update };
}

test("a hook runs after each update of a component whose root element has the hook's class", () => {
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

test('hooks on one panel run by order, then mod, then ID, and an earlier afterUpdate still runs', () => {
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

test('a hook that throws MAX_ERRORS times in a row is switched off, and the others go on', () => {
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
        [{ mod: 'TCM', id: 'b', root: 'R' }, 'TCM', 'it needs after or change'],
        [{ mod: 'TCM', id: 'b', root: 'R', after: 'x' }, 'TCM', 'after must be a function'],
        [{ mod: 'TCM', id: 'b', root: 'R', change: {} }, 'TCM', 'change must be a function'],
        [{ mod: 'TCM', id: 'b', root: 'R', sees: true, after() {} }, 'TCM', 'sees must be a function'],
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

const NO_CHILDREN = [];
const node = (nodeName, attributes, ...children) => ({ nodeName, attributes, children: children.length ? children : NO_CHILDREN, key: undefined });
const texts = drawn => drawn.children.map(c => (typeof c === 'string' ? c : c.children.join()));
const add = text => drawn => { drawn.children = [...drawn.children, text]; };

// What the game's preact does for a component: its first draw gives it an element and tells nobody, each later one ends
// in afterUpdate
function screen(f) {
    const queue = [];
    const draw = c => {
        const first = !c.base;
        c.drawn = c.render(c.props, c.state, {});
        if (first) c.base = el('Panel_root');
        else f.update(c);
        while (queue.length) draw(queue.shift());
        return c.drawn;
    };
    class Panel {
        constructor(props = {}) { this.props = props; }
        enqueueForceUpdate() { queue.push(this); }
        render() { return node('div', { className: 'Panel_root show' }, 'game'); }
    }
    return { draw, Panel };
}

test('a change reaches the first component at its first update, and later ones from their first draw', () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    f.h.addComponentHook({ mod: 'GLM', id: 'row', root: 'Panel_root', change: add('GLM') });
    const one = new Panel();
    assert.deepEqual(texts(draw(one)), ['game'], "nothing tells BEAST of a class's first draw");
    draw(one);
    assert.deepEqual(texts(one.drawn), ['game', 'GLM']);
    draw(one);
    assert.deepEqual(texts(one.drawn), ['game', 'GLM']);
    assert.deepEqual(texts(draw(new Panel())), ['game', 'GLM']);
    assert.deepEqual(f.reports, []);
});

test("two mods change one component in order, also with another mod's own wrapper on top", () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    const seen = [];
    f.h.addComponentHook({ mod: 'Zed', id: 'row', root: 'Panel_root', order: -1, change: add('Zed') });
    f.h.addComponentHook({ mod: 'GLM', id: 'row', root: 'Panel_root', change: (drawn, c) => { seen.push(texts(drawn), c); add('GLM')(drawn); } });
    const panel = new Panel();
    draw(panel);
    draw(panel);
    assert.deepEqual(texts(panel.drawn), ['game', 'Zed', 'GLM']);
    assert.deepEqual(seen, [['game', 'Zed'], panel]);
    const ours = Panel.prototype.render;
    Panel.prototype.render = function (...args) { const drawn = ours.apply(this, args); drawn.children.push('other'); return drawn; };
    draw(panel);
    draw(panel);
    assert.deepEqual(texts(panel.drawn), ['game', 'Zed', 'GLM', 'other']);
    f.h.addComponentHook({ mod: 'TCM', id: 'late', root: 'Panel_root', change: add('TCM') });
    draw(panel);
    assert.deepEqual(texts(panel.drawn), ['game', 'Zed', 'GLM', 'TCM', 'other'], 'a hook added later joins the same wrapper');
});

test('a change that fails leaves nothing behind and spares the others: false switches it off at once, errors after three', () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    let no = 0;
    let bad = 0;
    f.h.addComponentHook({ mod: 'A', id: 'no', root: 'Panel_root', change: drawn => { no += 1; add('no')(drawn); drawn.attributes.className = 'x'; return false; } });
    f.h.addComponentHook({ mod: 'B', id: 'bad', root: 'Panel_root', change: drawn => { bad += 1; add('bad')(drawn); throw new Error('boom'); } });
    f.h.addComponentHook({ mod: 'C', id: 'good', root: 'Panel_root', change: add('good') });
    const panel = new Panel();
    for (let i = 0; i < 7; i++) {
        draw(panel);
        assert.equal(panel.drawn.attributes.className, 'Panel_root show');
        assert.deepEqual(texts(panel.drawn), i ? ['game', 'good'] : ['game']);
    }
    assert.equal(no, 1);
    assert.equal(bad, MAX_ERRORS);
    assert.deepEqual(f.reports, [
        'A fail component hook no switched off: its change returned false',
        'B fail component hook bad: boom',
        'B fail component hook bad switched off after 3 errors in a row; last: boom',
    ]);
    assert.deepEqual(f.h.stats().hooks, ['A:no (off)', 'B:bad (off)', 'C:good']);
    assert.equal(f.h.stats().errors, 4);
});

test('sees picks one of the components that share a root element, and the others end no row of errors', () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    class Decorator extends Panel { render() { return node(Panel, { rootClassName: 'Panel_root' }); } }
    const after = [];
    const sees = c => c.isPanel === true;
    f.h.addComponentHook({ mod: 'GLM', id: 'row', root: 'Panel_root', sees, after: (e, c) => after.push(c), change: add('GLM') });
    f.h.addComponentHook({ mod: 'TCM', id: 'bad', root: 'Panel_root', sees, change: () => { throw new Error('boom'); } });
    const decorator = new Decorator();
    const panel = Object.assign(new Panel(), { isPanel: true });
    for (let i = 0; i < 5; i++) {
        draw(panel);
        draw(decorator);
    }
    assert.deepEqual(texts(panel.drawn), ['game', 'GLM']);
    assert.equal(decorator.drawn.children, NO_CHILDREN);
    assert.ok(after.length > 0 && after.every(c => c === panel));
    assert.deepEqual(f.h.stats().hooks, ['GLM:row', 'TCM:bad (off)']);
});

test('a change stays off components of the same class with another root class', () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    Panel.prototype.render = function () { return node('div', { className: this.props.root }, 'game'); };
    f.h.addComponentHook({ mod: 'GLM', id: 'row', root: 'Panel_root', change: add('GLM') });
    const mine = new Panel({ root: 'Panel_root' });
    draw(mine);
    draw(mine);
    assert.deepEqual(texts(mine.drawn), ['game', 'GLM']);
    const other = new Panel({ root: 'Other_Panel_root' });
    assert.deepEqual(texts(draw(other)), ['game']);
    other.base = el('Other_Panel_root');
    assert.deepEqual(texts(draw(other)), ['game']);
});

test('nodes that the game draws again come without the last change', () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    const given = node('div', { className: 'given' }, 'game');
    Panel.prototype.render = () => node('div', { className: 'Panel_root' }, given);
    f.h.addComponentHook({ mod: 'GLM', id: 'row', root: 'Panel_root', change: drawn => { add('GLM')(drawn.children[0]); drawn.children[0].attributes.className += ' on'; } });
    const panel = new Panel();
    for (let i = 0; i < 4; i++) draw(panel);
    assert.deepEqual(panel.drawn.children[0].children, ['game', 'GLM']);
    assert.equal(panel.drawn.children[0].attributes.className, 'given on');
    assert.deepEqual(given, node('div', { className: 'given' }, 'game'));
});

test('a change can push to a node without children, and the others keep the array they share', () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    Panel.prototype.render = () => node('div', { className: 'Panel_root' }, node('div', null), node(Panel, null));
    f.h.addComponentHook({ mod: 'GLM', id: 'push', root: 'Panel_root', change: drawn => { drawn.children[0].children.push('GLM'); } });
    f.h.addComponentHook({ mod: 'TCM', id: 'pushAndFail', root: 'Panel_root', change: drawn => { drawn.children[1].children.push('TCM'); throw new Error('boom'); } });
    const panel = new Panel();
    for (let i = 0; i < 3; i++) draw(panel);
    assert.deepEqual(panel.drawn.children[0].children, ['GLM']);
    assert.equal(panel.drawn.children[1].children, NO_CHILDREN);
    assert.deepEqual(NO_CHILDREN, []);
});

test('a function component on the same root element is reported once for each hook, and ends no row of errors', () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    f.h.addComponentHook({ mod: 'GLM', id: 'row', root: 'Panel_root', change: add('GLM') });
    f.h.addComponentHook({ mod: 'TCM', id: 'bad', root: 'Panel_root', change: () => { throw new Error('boom'); } });
    const modal = { base: el('Panel_root'), render: () => null };
    const panel = new Panel();
    for (let i = 0; i < 20; i++) {
        f.update(modal);
        draw(panel);
    }
    assert.deepEqual(texts(panel.drawn), ['game', 'GLM']);
    assert.deepEqual(f.reports, [
        'GLM fail component hook row: change works only on components that are classes',
        'TCM fail component hook bad: change works only on components that are classes',
        'TCM fail component hook bad: boom',
        'TCM fail component hook bad switched off after 3 errors in a row; last: boom',
    ]);
});

test('a component that draws nothing is left alone', () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    let calls = 0;
    f.h.addComponentHook({ mod: 'GLM', id: 'row', root: 'Panel_root', change: () => { calls += 1; } });
    const panel = new Panel();
    draw(panel);
    draw(panel);
    assert.equal(calls, 1);
    class Empty extends Panel { render() { return null; } }
    const none = new Empty();
    draw(none);
    assert.equal(draw(none), null);
    assert.equal(calls, 1);
    assert.deepEqual(f.reports, []);
});

test("a hook's after and change have their own rows of errors", () => {
    const f = fake();
    const { draw, Panel } = screen(f);
    let after = 0;
    f.h.addComponentHook({ mod: 'GLM', id: 'both', root: 'Panel_root', after: () => { after += 1; }, change: () => { throw new Error('boom'); } });
    const panel = new Panel();
    for (let i = 0; i < 6; i++) draw(panel);
    assert.deepEqual(f.h.stats().hooks, ['GLM:both (off)']);
    assert.ok(after >= 1 && after < 6, 'off is off for both');
});
