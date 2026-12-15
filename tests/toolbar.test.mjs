// BEAST's buttons in the zoo's left toolbar (js/beast/toolbarcore.js; phase 4 plan 5d E8; Zoo Breeding Master release
// 1 plan B7), on a small fake DOM with boxes: the dock above the tools column, across on its buttons, hidden with it,
// giving way to the alert buttons; the game's round button parts and modifiers (hover, down, toggled, wildArea); each
// mod's code in its own try/catch, a button off for the run after MAX_ERRORS errors in a row, the others kept.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createToolbar, ALERTS_ROOT, HUD_ROOT, LAYERS, MAX_ERRORS, TICK_MS, TOOLS_BUTTONS, TOOLS_ROOT, WILD_AREA, ZOOPEDIA }
    from '../packs/BEAST/UI/UIGameface/js/beast/toolbarcore.js';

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
        insertBefore(c, before) {
            if (c.parentNode) c.parentNode.removeChild(c);
            n.children.splice(n.children.indexOf(before), 0, c);
            c.parentNode = n;
            return c;
        },
        get nextSibling() {
            const all = n.parentNode ? n.parentNode.children : [];
            return all[all.indexOf(n) + 1] || null;
        },
        removeChild(c) {
            n.children = n.children.filter(x => x !== c);
            c.parentNode = null;
            return c;
        },
        addEventListener(ev, fn) { (listeners[ev] = listeners[ev] || []).push(fn); },
        fire(ev, extra) {
            const e = Object.assign({ stopped: false, stopPropagation() { e.stopped = true; } }, extra);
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
    const hud = body.appendChild(node());
    hud.className = HUD_ROOT;
    const tools = hud.appendChild(node());
    tools.className = TOOLS_ROOT;
    tools.box = { left: 0, top: 700, width: 60, height: 300, bottom: 1000 };
    // its buttons' box: the root's left padding (0.5556rem, 10 px here) before them
    const toolButtons = tools.appendChild(node());
    toolButtons.className = TOOLS_BUTTONS;
    toolButtons.box = { left: 10, top: 720, width: 50, height: 260, bottom: 980 };
    const reports = [];
    const timers = new Map();
    const page = { shown: false };
    let next = 1;
    const bar = createToolbar({
        document: doc,
        innerHeight: () => 1080,
        report: (m, s, t) => reports.push(`${m} ${s} ${t}`),
        setInterval: (fn, ms) => { const id = next++; timers.set(id, { fn, ms }); return id; },
        clearInterval: id => timers.delete(id),
        covered: () => page.shown,
    });
    const tick = () => { for (const t of [...timers.values()]) t.fn(); };
    return { body, doc, hud, tools, toolButtons, bar, reports, timers, tick, page };
}

const PARTS = ['Button_root', 'Button_bg', 'Button_bgPattern', 'ButtonOutline_root', 'Button_content', 'Icon_root'];
// each part of a slot's button, by its first class
const parts = slot => {
    const r = slot.children[0];
    const all = [r, ...r.children, ...r.children[3].children];
    return Object.fromEntries(all.map(p => [p.className.split(' ')[0], p]));
};
// the parts carrying a modifier, in PARTS order
const carrying = (slot, name) => PARTS.filter(p => parts(slot)[p].classList.contains(name));
const button = (id, more) => Object.assign({ mod: 'Pt', id, icon: 'img/icons/IconAnimals.svg', label: id, onClick: () => {} }, more);

const slots = s => s.bar.dock().children;
const shown = s => slots(s).filter(c => !c.classList.contains('BEAST_toolOff'));
const label = slot => slot.children[1].textContent;
const root = slot => slot.children[0];

test('two buttons: a dock above the tools column, across on its buttons, the game\'s round tool button parts; lowest order nearest it', () => {
    const s = setup();
    let clicks = 0;
    s.bar.addToolbarButton({ mod: 'Zbm', id: 'main', icon: 'img/icons/Icon_Heart.svg', label: 'Zoo Breeding Master', order: 10, onClick: () => clicks++ });
    s.bar.addToolbarButton({ mod: 'Pt', id: 'a', icon: 'img/icons/IconAnimals.svg', label: 'ToolbarTest A', order: 1, onClick: () => {} });
    const dock = s.bar.dock();
    assert.ok(dock.classList.contains('BEAST_toolDock') && !dock.classList.contains('BEAST_toolDockOff'));
    assert.equal(dock.parentNode, s.body, 'under the page\'s body, not in the game\'s column');
    assert.deepEqual(dock.style, { left: '10px', width: '50px', bottom: '380px' },
        'across on the column\'s buttons (ToolsBar_buttons, past the root\'s left padding); its bottom on the column\'s top (1080 - 700)');
    assert.deepEqual(slots(s).map(label), ['ToolbarTest A', 'Zoo Breeding Master'], 'order 1 first: nearest the column (column-reverse)');
    const r = root(slots(s)[1]);
    assert.equal(r.className, 'Button_root ToolsBar_bigButton round secondary horizontalHover');
    assert.deepEqual(r.children.map(c => c.className.split(' ')[0]), ['Button_bg', 'Button_bgPattern', 'ButtonOutline_root', 'Button_content'],
        'Button.js\'s order: the outline between the pattern and the content');
    assert.equal(r.children[2].className, 'ButtonOutline_root round secondary horizontalHover');
    const icon = r.children[3].children[0];
    assert.equal(icon.className, 'Icon_root Button_icon round secondary horizontalHover');
    assert.equal(icon.style.backgroundImage, 'url(/img/icons/Icon_Heart.svg)');
    slots(s)[1].fire('click');
    assert.equal(clicks, 1);
    assert.equal(s.timers.size, 1);
    assert.equal([...s.timers.values()][0].ms, TICK_MS);
    assert.ok(dock.fire('click').stopped, 'the game under the dock doesn\'t hear its clicks');
    s.tools.removeChild(s.toolButtons);
    s.tick();
    assert.deepEqual(dock.style, { left: '0px', width: '60px', bottom: '380px' }, 'no ToolsBar_buttons (a game update): the root\'s box');
});

test('hover, down and toggled reach every part, the outline too; the label shows on hover', () => {
    const s = setup();
    let on = false;
    s.bar.addToolbarButton({ mod: 'Zbm', id: 'main', icon: 'img/icons/Icon_Heart.svg', label: 'ZBM', onClick: () => { on = !on; }, isOn: () => on });
    const slot = slots(s)[0];
    slot.fire('mouseenter');
    assert.deepEqual(carrying(slot, 'hover'), PARTS);
    assert.ok(slot.classList.contains('BEAST_toolHover'));
    slot.fire('mousedown', { button: 0 });
    assert.deepEqual(carrying(slot, 'down'), PARTS, 'down while the left button is held');
    slot.fire('mouseup', { button: 0 });
    assert.deepEqual(carrying(slot, 'down'), [], 'off at its release');
    slot.fire('mousedown', { button: 2 });
    assert.deepEqual(carrying(slot, 'down'), [], 'the right button: no down (ButtonBehaviour.js isLeftClick)');
    slot.fire('mousedown', { button: 0 });
    slot.fire('mouseleave');
    assert.deepEqual(carrying(slot, 'down'), [], 'off at leaving, the button still held');
    assert.deepEqual(carrying(slot, 'hover'), []);
    assert.ok(!slot.classList.contains('BEAST_toolHover'));
    slot.fire('click');
    assert.deepEqual(carrying(slot, 'toggled'), PARTS, 'toggled at once after a click');
    on = false;
    s.tick();
    assert.deepEqual(carrying(slot, 'toggled'), [], 'and each tick');
});

test('a BEAST page over the dock: no hover, press or label left, at once from a click, on the tick from elsewhere (S37)', () => {
    const s = setup();
    s.bar.addToolbarButton(button('a', { order: 1, onClick: () => { s.page.shown = true; }, isOn: () => s.page.shown }));
    s.bar.addToolbarButton(button('b', { order: 2 }));
    const [a, b] = slots(s);
    const left = slot => [carrying(slot, 'hover'), carrying(slot, 'down'), slot.classList.contains('BEAST_toolHover')];
    // a click that opens no page leaves the hover, as the game's buttons
    b.fire('mouseenter');
    b.fire('click');
    s.tick();
    assert.deepEqual(left(b), [PARTS, [], true]);
    b.fire('mouseleave');
    // the page covers the button: no mouseleave comes
    a.fire('mouseenter');
    a.fire('mousedown', { button: 0 });
    a.fire('mouseup', { button: 0 });
    a.fire('click');
    assert.deepEqual(left(a), [[], [], false]);
    assert.deepEqual(carrying(a, 'toggled'), PARTS, 'its page shows');
    // shown from elsewhere (Lua) while the mouse is on a button, the left button held
    s.page.shown = false;
    b.fire('mouseenter');
    b.fire('mousedown', { button: 0 });
    s.page.shown = true;
    s.tick();
    assert.deepEqual(left(b), [[], [], false]);
    s.page.shown = false;
    s.tick();
    a.fire('mouseenter');
    assert.deepEqual(left(a), [PARTS, [], true], 'the page closed: hover as before');
});

test('wildArea on every part while the HUD is in a Release-to-Wild area (HUD_root RTW), as the game\'s tool buttons', () => {
    const s = setup();
    s.bar.addToolbarButton(button('a', { order: 1 }));
    const a = slots(s)[0];
    assert.deepEqual(carrying(a, 'wildArea'), []);
    s.hud.classList.add(WILD_AREA);
    s.tick();
    assert.deepEqual(carrying(a, 'wildArea'), PARTS);
    s.bar.addToolbarButton(button('b', { order: 2 }));
    assert.deepEqual(carrying(slots(s)[1], 'wildArea'), PARTS, 'a button added there: at once');
    s.hud.classList.remove(WILD_AREA);
    s.tick();
    assert.deepEqual(carrying(a, 'wildArea'), []);
    assert.deepEqual(carrying(slots(s)[1], 'wildArea'), []);
});

test('hidden with the column; the alert buttons keep their room: the highest order goes first, then the dock', () => {
    const s = setup();
    for (const [id, order] of [['a', 1], ['b', 2], ['c', 3]]) {
        s.bar.addToolbarButton({ mod: 'Pt', id, icon: 'img/icons/IconAnimals.svg', label: id, order, onClick: () => {} });
    }
    assert.equal(shown(s).length, 3);
    // hovered and pressed as the column hides (photo mode): no mouseleave comes, so hiding clears them
    const a = slots(s)[0];
    a.fire('mouseenter');
    a.fire('mousedown', { button: 0 });
    s.tools.classList.add('hidden');
    s.tick();
    assert.ok(s.bar.dock().classList.contains('BEAST_toolDockOff'));
    assert.equal(s.bar.stats().hiddenBy, 'no column');
    assert.deepEqual([carrying(a, 'hover'), carrying(a, 'down'), a.classList.contains('BEAST_toolHover')], [[], [], false],
        'no hover, down or label left over');
    s.tools.classList.remove('hidden');
    const c = slots(s)[2];
    c.fire('mouseenter');
    const alerts = s.body.appendChild(node());
    alerts.className = ALERTS_ROOT;
    alerts.box = { left: 0, top: 500, width: 60, height: 96, bottom: 596 };   // room: 700 - 596 - 4 = 100: two slots
    s.tick();
    assert.deepEqual(shown(s).map(label), ['a', 'b'], 'c, the highest order, gives way');
    assert.deepEqual([carrying(c, 'hover'), c.classList.contains('BEAST_toolHover')], [[], false], 'c\'s hover cleared as it goes');
    const b = slots(s)[1];
    b.fire('mouseenter');
    alerts.box = { left: 0, top: 500, width: 60, height: 180, bottom: 680 };   // room 16: none
    s.tick();
    assert.ok(s.bar.dock().classList.contains('BEAST_toolDockOff'));
    assert.equal(s.bar.stats().hiddenBy, 'no room');
    assert.deepEqual([carrying(b, 'hover'), b.classList.contains('BEAST_toolHover')], [[], false], 'and b\'s as the dock goes');
    alerts.box = null;                                                          // no box: not showing
    s.tick();
    assert.equal(shown(s).length, 3);
    assert.ok(!s.bar.dock().classList.contains('BEAST_toolDockOff'));
});

test('each mod\'s code in its own try/catch: a failing button is off after MAX_ERRORS in a row, the other is kept', () => {
    const s = setup();
    let good = 0;
    s.bar.addToolbarButton({ mod: 'Good', id: 'a', icon: 'img/icons/IconAnimals.svg', label: 'A', onClick: () => good++ });
    s.bar.addToolbarButton({ mod: 'Bad', id: 'b', icon: 'img/icons/IconAnimals.svg', label: 'B', onClick: () => { throw new Error('boom'); } });
    const b = slots(s)[1];
    for (let i = 0; i < MAX_ERRORS; i++) b.fire('click');
    assert.deepEqual(s.reports, ['Bad error toolbar button b: onClick: boom',
        `Bad error toolbar button b switched off for the run after ${MAX_ERRORS} errors in a row; last: onClick: boom`]);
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

test('errors count in a row: a call that succeeds starts the count again', () => {
    const s = setup();
    // isOn's calls: x throws, o succeeds; 8 errors in the first 12, never MAX_ERRORS in a row; then MAX_ERRORS in a row
    const plan = 'xxo'.repeat(4) + 'x'.repeat(MAX_ERRORS);
    let calls = 0;
    s.bar.addToolbarButton(button('a', { isOn: () => {
        calls += 1;
        if (plan[calls - 1] === 'x') throw new Error(`no ${calls}`);
        return false;
    } }));
    for (let i = 0; i < 12; i++) s.tick();
    assert.equal(calls, 12);
    assert.deepEqual(s.bar.stats().ids, ['Pt:a'], 'still on');
    assert.equal(s.reports.length, 4, 'one report for each run of errors');
    for (let i = 0; i < MAX_ERRORS; i++) s.tick();
    assert.deepEqual(s.bar.stats().ids, [], 'off after MAX_ERRORS in a row');
    assert.ok(s.reports.at(-1).endsWith(`after ${MAX_ERRORS} errors in a row; last: isOn: no ${plan.length}`), s.reports.at(-1));
});

test('onClick and isOn count apart: a throwing onClick is off after MAX_ERRORS clicks, its isOn working between them', () => {
    const s = setup();
    let isOn = 0;
    s.bar.addToolbarButton(button('a', { onClick: () => { throw new Error('boom'); }, isOn: () => { isOn += 1; return false; } }));
    const a = slots(s)[0];
    for (let i = 0; i < MAX_ERRORS; i++) {
        a.fire('click');
        s.tick();
    }
    assert.ok(isOn >= 2 * (MAX_ERRORS - 1), `isOn ran between the clicks (${isOn})`);
    assert.deepEqual(s.bar.stats().ids, []);
    assert.ok(s.reports.at(-1).endsWith('last: onClick: boom'), s.reports.at(-1));
});

test('adding buttons runs no button\'s isOn; a click runs its own; each tick runs every button\'s', () => {
    const s = setup();
    const ran = { a: 0, b: 0, c: 0 };
    // a's page isn't ready yet: its isOn throws, and so does its onClick
    s.bar.addToolbarButton(button('a', { order: 1, onClick: () => { throw new Error('click'); },
        isOn: () => { ran.a += 1; throw new Error('not ready'); } }));
    s.bar.addToolbarButton(button('b', { order: 2, isOn: () => { ran.b += 1; return false; } }));
    s.bar.addToolbarButton(button('c', { order: 3, isOn: () => { ran.c += 1; return false; } }));
    assert.deepEqual(ran, { a: 0, b: 0, c: 0 }, 'no isOn from an add');
    assert.deepEqual(s.reports, []);
    slots(s)[1].fire('click');
    assert.deepEqual(ran, { a: 0, b: 1, c: 0 }, 'a click: its own button\'s');
    slots(s)[0].fire('click');
    assert.deepEqual(s.bar.stats().ids, ['Pt:a', 'Pt:b', 'Pt:c'], 'a: one onClick error and one isOn error, with no tick elapsed: still on');
    s.tick();
    assert.deepEqual(ran, { a: 2, b: 2, c: 1 }, 'a tick: every button\'s');
});

test('switched off for the run: the same mod and id refused if added again, reported; its remover does nothing', () => {
    const s = setup();
    const bad = button('x', { mod: 'Bad', onClick: () => { throw new Error('boom'); } });
    const remove = s.bar.addToolbarButton(bad);
    for (let i = 0; i < MAX_ERRORS; i++) slots(s)[0].fire('click');
    assert.deepEqual(s.bar.stats().ids, []);
    const n = s.reports.length;
    assert.equal(s.bar.addToolbarButton(bad), null, 'refused');
    assert.equal(s.reports.length, n + 1);
    assert.equal(s.reports.at(-1), `Bad fail toolbar button x: switched off for the run after ${MAX_ERRORS} errors in a row`);
    assert.deepEqual(s.bar.stats().ids, []);
    remove();
    assert.equal(typeof s.bar.addToolbarButton(button('y', { mod: 'Bad' })), 'function', 'another id of the same mod is a button of its own');
    assert.equal(s.bar.addToolbarButton(bad), null, 'still refused');
    assert.deepEqual(s.bar.stats().ids, ['Bad:y']);
});

test('an onClick that removes its button and adds it again, then is switched off: the new button keeps its place', () => {
    const s = setup();
    let clicks = 0;
    let removeOld = null;
    let removeNew = null;
    const spec = button('x', { onClick: () => {
        clicks += 1;
        if (clicks === MAX_ERRORS) {
            removeOld();
            removeNew = s.bar.addToolbarButton(button('x'));
        }
        throw new Error(`boom ${clicks}`);
    } });
    removeOld = s.bar.addToolbarButton(spec);
    const old = slots(s)[0];
    for (let i = 0; i < MAX_ERRORS; i++) old.fire('click');
    assert.ok(s.reports.at(-1).includes('switched off for the run'), 'the old one is off');
    assert.deepEqual(s.bar.stats().ids, ['Pt:x'], 'the new one is still registered');
    assert.equal(slots(s).length, 1);
    assert.notEqual(slots(s)[0], old, 'its slot is in the dock');
    assert.equal(s.timers.size, 1, 'the tick goes on');
    removeNew();
    assert.equal(slots(s).length, 0, 'its remover works');
    assert.equal(s.timers.size, 0);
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

test('under the game\'s layers: before LayerCollection in the body, whichever came first; no z-index (S37b: bright over the pause menu)', () => {
    const order = s => s.body.children.map(c => c.className.split(' ')[0]);
    const s = setup();
    s.bar.addToolbarButton(button('a'));
    assert.deepEqual(order(s), [HUD_ROOT, 'BEAST_toolDock'], 'no layer yet: after the HUD');
    // the game's first layer: its collection goes last in the body
    const layers = s.body.appendChild(node());
    layers.className = LAYERS;
    const dock = s.bar.dock();
    let moves = 0;
    const insert = s.body.insertBefore;
    s.body.insertBefore = (c, b) => { moves += 1; return insert(c, b); };
    s.tick();
    assert.deepEqual(order(s), [HUD_ROOT, 'BEAST_toolDock', LAYERS]);
    assert.equal(moves, 0, 'already before them: not moved');
    // the dock after them (the collection made before the first button)
    s.body.appendChild(dock);
    s.tick();
    assert.deepEqual(order(s), [HUD_ROOT, 'BEAST_toolDock', LAYERS]);
    const late = setup();
    late.body.appendChild(node()).className = LAYERS;
    late.bar.addToolbarButton(button('a'));
    assert.deepEqual(order(late), [HUD_ROOT, 'BEAST_toolDock', LAYERS]);
    const css = readFileSync(new URL('../packs/BEAST/UI/UIGameface/css/beast/fieldkit.css', import.meta.url), 'utf8');
    assert.doesNotMatch(css.match(/\.BEAST_toolDock \{[^}]*\}/)[0], /z-index/);
});

test('hidden while the Zoopedia shows over the column, back when it shuts', () => {
    const s = setup();
    const zoopedia = s.hud.appendChild(node());
    zoopedia.className = `${ZOOPEDIA} hidden`;
    zoopedia.box = { left: 0, top: 0, width: 1920, height: 1080, bottom: 1080 };
    s.bar.addToolbarButton(button('a'));
    const off = () => s.bar.dock().classList.contains('BEAST_toolDockOff');
    assert.equal(off(), false, 'shut: the dock shows');
    zoopedia.classList.remove('hidden');
    s.tick();
    assert.equal(off(), true);
    zoopedia.classList.add('hidden');
    s.tick();
    assert.equal(off(), false);
});
