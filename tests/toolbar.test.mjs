// BEAST's buttons in the zoo's left toolbar (js/beast/toolbarcore.js; phase 4 plan 5d E8; Zoo Breeding Master release
// 1 plan B7), on a small fake DOM with boxes: the dock above the tools column, hidden with it, giving way to the alert
// buttons; the game's round button parts; each mod's code in its own try/catch, a button off after MAX_ERRORS errors,
// the others kept.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createToolbar, ALERTS_ROOT, MAX_ERRORS, TICK_MS, TOOLS_ROOT } from '../packs/BEAST/UI/UIGameface/js/beast/toolbarcore.js';

const SLOT_PX = 50;

function node(tag = 'div') {
    const classes = new Set();
    const listeners = {};
    const n = {
        tag, children: [], textContent: '', style: {}, parentNode: null, box: null,
        get className() { return [...classes].join(' '); },
        set className(v) { classes.clear(); for (const c of String(v).split(/\s+/).filter(Boolean)) classes.add(c); },
        classList: { contains: c => classes.has(c), add: c => classes.add(c), remove: c => classes.delete(c) },
        appendChild(c) {
            if (c.parentNode) c.parentNode.removeChild(c);
            n.children.push(c);
            c.parentNode = n;
            return c;
        },
        removeChild(c) {
            n.children = n.children.filter(x => x !== c);
            c.parentNode = null;
            return c;
        },
        addEventListener(ev, fn) { (listeners[ev] = listeners[ev] || []).push(fn); },
        fire(ev) {
            const e = { stopped: false, stopPropagation() { e.stopped = true; } };
            for (const fn of listeners[ev] || []) fn(e);
            return e;
        },
        // a box: set by the test, or for the dock its shown slots stacked
        getBoundingClientRect() {
            if (n.box) return n.box;
            if (classes.has('BEAST_toolDock')) {
                const shown = n.children.filter(c => !c.classList.contains('BEAST_toolOff')).length;
                return { left: 0, top: 0, width: 60, height: shown * SLOT_PX, bottom: shown * SLOT_PX };
            }
            return { left: 0, top: 0, width: 0, height: 0, bottom: 0 };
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

function setup() {
    const body = node('body');
    const doc = { body, createElement: tag => node(tag), querySelector: sel => body.querySelector(sel) };
    const tools = body.appendChild(node());
    tools.className = TOOLS_ROOT;
    tools.box = { left: 0, top: 700, width: 60, height: 300, bottom: 1000 };
    const reports = [];
    const timers = new Map();
    let next = 1;
    const bar = createToolbar({
        document: doc,
        innerHeight: () => 1080,
        report: (m, s, t) => reports.push(`${m} ${s} ${t}`),
        setInterval: (fn, ms) => { const id = next++; timers.set(id, { fn, ms }); return id; },
        clearInterval: id => timers.delete(id),
    });
    const tick = () => { for (const t of [...timers.values()]) t.fn(); };
    return { body, doc, tools, bar, reports, timers, tick };
}

const slots = s => s.bar.dock().children;
const shown = s => slots(s).filter(c => !c.classList.contains('BEAST_toolOff'));
const label = slot => slot.children[1].textContent;
const root = slot => slot.children[0];

test('two buttons: a dock above the tools column, as wide, the game\'s round tool button parts; lowest order nearest it', () => {
    const s = setup();
    let clicks = 0;
    s.bar.addToolbarButton({ mod: 'Zbm', id: 'main', icon: 'img/icons/Icon_Heart.svg', label: 'Zoo Breeding Master', order: 10, onClick: () => clicks++ });
    s.bar.addToolbarButton({ mod: 'Pt', id: 'a', icon: 'img/icons/IconAnimals.svg', label: 'ToolbarTest A', order: 1, onClick: () => {} });
    const dock = s.bar.dock();
    assert.ok(dock.classList.contains('BEAST_toolDock') && !dock.classList.contains('BEAST_toolDockOff'));
    assert.equal(dock.parentNode, s.body, 'under the page\'s body, not in the game\'s column');
    assert.deepEqual(dock.style, { left: '0px', width: '60px', bottom: '380px' }, 'its bottom on the column\'s top (1080 - 700)');
    assert.deepEqual(slots(s).map(label), ['ToolbarTest A', 'Zoo Breeding Master'], 'order 1 first: nearest the column (column-reverse)');
    const r = root(slots(s)[1]);
    assert.equal(r.className, 'Button_root ToolsBar_bigButton round secondary horizontalHover');
    assert.deepEqual(r.children.map(c => c.className.split(' ')[0]), ['Button_bg', 'Button_bgPattern', 'Button_content']);
    const icon = r.children[2].children[0];
    assert.equal(icon.className, 'Icon_root Button_icon round secondary horizontalHover');
    assert.equal(icon.style.backgroundImage, 'url(/img/icons/Icon_Heart.svg)');
    slots(s)[1].fire('click');
    assert.equal(clicks, 1);
    assert.equal(s.timers.size, 1);
    assert.equal([...s.timers.values()][0].ms, TICK_MS);
    assert.ok(dock.fire('click').stopped, 'the game under the dock doesn\'t hear its clicks');
});

test('hover marks every part and shows the label; isOn marks it toggled', () => {
    const s = setup();
    let on = false;
    s.bar.addToolbarButton({ mod: 'Zbm', id: 'main', icon: 'img/icons/Icon_Heart.svg', label: 'ZBM', onClick: () => { on = !on; }, isOn: () => on });
    const slot = slots(s)[0];
    slot.fire('mouseenter');
    assert.ok(root(slot).classList.contains('hover') && root(slot).children[0].classList.contains('hover'));
    assert.ok(slot.classList.contains('BEAST_toolHover'));
    slot.fire('mouseleave');
    assert.ok(!root(slot).classList.contains('hover') && !slot.classList.contains('BEAST_toolHover'));
    slot.fire('click');
    assert.ok(root(slot).classList.contains('toggled'), 'toggled at once after a click');
    on = false;
    s.tick();
    assert.ok(!root(slot).classList.contains('toggled'), 'and each tick');
});

test('hidden with the column; the alert buttons keep their room: the highest order goes first, then the dock', () => {
    const s = setup();
    for (const [id, order] of [['a', 1], ['b', 2], ['c', 3]]) {
        s.bar.addToolbarButton({ mod: 'Pt', id, icon: 'img/icons/IconAnimals.svg', label: id, order, onClick: () => {} });
    }
    assert.equal(shown(s).length, 3);
    s.tools.classList.add('hidden');
    s.tick();
    assert.ok(s.bar.dock().classList.contains('BEAST_toolDockOff'));
    assert.equal(s.bar.stats().hiddenBy, 'no column');
    s.tools.classList.remove('hidden');
    const alerts = s.body.appendChild(node());
    alerts.className = ALERTS_ROOT;
    alerts.box = { left: 0, top: 500, width: 60, height: 96, bottom: 596 };   // room: 700 - 596 - 4 = 100: two slots
    s.tick();
    assert.deepEqual(shown(s).map(label), ['a', 'b'], 'c, the highest order, gives way');
    alerts.box = { left: 0, top: 500, width: 60, height: 180, bottom: 680 };   // room 16: none
    s.tick();
    assert.ok(s.bar.dock().classList.contains('BEAST_toolDockOff'));
    assert.equal(s.bar.stats().hiddenBy, 'no room');
    alerts.box = null;                                                          // no box: not showing
    s.tick();
    assert.equal(shown(s).length, 3);
    assert.ok(!s.bar.dock().classList.contains('BEAST_toolDockOff'));
});

test('each mod\'s code in its own try/catch: a failing button is off after MAX_ERRORS, the other is kept', () => {
    const s = setup();
    let good = 0;
    s.bar.addToolbarButton({ mod: 'Good', id: 'a', icon: 'img/icons/IconAnimals.svg', label: 'A', onClick: () => good++ });
    s.bar.addToolbarButton({ mod: 'Bad', id: 'b', icon: 'img/icons/IconAnimals.svg', label: 'B', onClick: () => { throw new Error('boom'); } });
    const b = slots(s)[1];
    for (let i = 0; i < MAX_ERRORS; i++) b.fire('click');
    assert.deepEqual(s.reports, ['Bad error toolbar button b: onClick: boom', `Bad error toolbar button b switched off after ${MAX_ERRORS} errors; last: boom`]);
    assert.deepEqual(slots(s).map(label), ['A'], 'removed from the dock');
    b.fire('click');
    assert.equal(s.reports.length, 2, 'off: its code no longer runs');
    slots(s)[0].fire('click');
    assert.equal(good, 1, 'the other is kept');
    // isOn that throws: the same rule, on the ticks
    const s2 = setup();
    s2.bar.addToolbarButton({ mod: 'Bad', id: 'c', icon: 'img/icons/IconAnimals.svg', label: 'C', onClick: () => {}, isOn: () => { throw new Error('nope'); } });
    for (let i = 0; i < MAX_ERRORS; i++) s2.tick();
    assert.equal(slots(s2).length, 0);
    assert.ok(s2.reports.some(r => r.includes('toolbar button c: isOn: nope')));
    assert.equal(s2.timers.size, 0, 'no buttons: the tick stops');
});

test('what a button needs, refused for its mod; added twice refused; the remover', () => {
    const s = setup();
    const base = { mod: 'Zbm', id: 'main', icon: 'img/icons/Icon_Heart.svg', label: 'ZBM', onClick: () => {} };
    const bad = [
        [{ icon: '../x.svg' }, 'icon must be one of the game\'s'],
        [{ icon: 'img/icons/a b.svg' }, 'icon must be one of the game\'s'],
        [{ label: '' }, 'label must be text'],
        [{ label: 'x'.repeat(61) }, 'label must be text'],
        [{ onClick: 'go' }, 'onClick must be a function'],
        [{ isOn: true }, 'isOn must be a function'],
        [{ order: 'first' }, 'order must be a number'],
        [{ id: 'a b' }, 'id must be letters'],
        [{ mod: '' }, 'mod must be'],
    ];
    for (const [over, why] of bad) {
        assert.equal(s.bar.addToolbarButton(Object.assign({}, base, over)), null, why);
        assert.ok(s.reports.at(-1).includes(why), `${why}: ${s.reports.at(-1)}`);
    }
    assert.equal(s.bar.addToolbarButton(null), null);
    const remove = s.bar.addToolbarButton(base);
    assert.equal(typeof remove, 'function');
    assert.equal(s.bar.addToolbarButton(base), null);
    assert.ok(s.reports.at(-1).endsWith('added twice'));
    remove();
    assert.equal(slots(s).length, 0);
    assert.equal(s.timers.size, 0);
    assert.ok(s.bar.dock().classList.contains('BEAST_toolDockOff'));
    assert.equal(typeof s.bar.addToolbarButton(base), 'function', 'added again after its removal');
    assert.deepEqual(s.bar.stats().ids, ['Zbm:main']);
});
