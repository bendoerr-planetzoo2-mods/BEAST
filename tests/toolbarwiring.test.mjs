// toolbar.js wired to the page (Zoo Breeding Master release 1 plan B7): the real toolbar.js and beast.js, loaded
// as the game loads them, on a small fake page. toolbar.test.mjs tests the toolbar's logic with its own page flag; here
// the flag is beast.js's pageShown(): a mod's page, or BEAST's settings page, clears the hover of the button under it.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { after, test } from 'node:test';
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';

const BEAST = new URL('../packs/BEAST/UI/UIGameface/js/beast/', import.meta.url);
registerHooks({
    resolve: (specifier, context, next) => (specifier.startsWith('/js/beast/')
        ? { url: new URL(specifier.slice('/js/beast/'.length), BEAST).href, shortCircuit: true } : next(specifier, context)),
});

function node(tag = 'div') {
    const classes = new Set();
    const listeners = {};
    const n = {
        tag, children: [], textContent: '', style: {}, parentNode: null, box: null,
        get className() { return [...classes].join(' '); },
        set className(v) { classes.clear(); for (const c of String(v).split(/\s+/).filter(Boolean)) classes.add(c); },
        classList: { contains: c => classes.has(c), add: c => classes.add(c), remove: c => classes.delete(c) },
        get firstChild() { return n.children[0] || null; },
        get nextSibling() { const all = n.parentNode ? n.parentNode.children : []; return all[all.indexOf(n) + 1] || null; },
        appendChild(c) { if (c.parentNode) c.parentNode.removeChild(c); n.children.push(c); c.parentNode = n; return c; },
        removeChild(c) { n.children = n.children.filter(x => x !== c); c.parentNode = null; return c; },
        addEventListener(ev, fn) { (listeners[ev] = listeners[ev] || []).push(fn); },
        fire(ev) { for (const fn of listeners[ev] || []) fn({ button: 0, stopPropagation() {}, preventDefault() {} }); },
        getBoundingClientRect: () => n.box || { left: 0, top: 0, width: 0, height: 0, bottom: 0 },
        querySelector(sel) {
            for (const c of n.children) {
                const found = c.classList.contains(sel.replace(/^\./, '')) ? c : c.querySelector(sel);
                if (found) return found;
            }
            return null;
        },
    };
    return n;
}

const kept = { setInterval: globalThis.setInterval, clearInterval: globalThis.clearInterval };
after(() => Object.assign(globalThis, kept));

test('a page in the zoo, a mod\'s or BEAST\'s settings page: pageShown() follows it, and the button under it loses its hover', async () => {
    const body = node('body');
    const handlers = {};
    const ticks = new Map();
    let id = 0;
    Object.assign(globalThis, {
        engine: { on: (name, fn) => { handlers[name] = fn; }, trigger() {} },
        document: { body, head: node('head'), createElement: node, querySelector: sel => body.querySelector(sel) },
        innerHeight: 1080,
        setInterval: fn => { ticks.set(id += 1, fn); return id; },
        clearInterval: i => ticks.delete(i),
    });
    const column = body.appendChild(node());
    column.className = 'ToolsBar_root';
    column.box = { left: 0, top: 700, width: 60, height: 300, bottom: 1000 };
    const { pageShown } = await import('/js/beast/beast.js');
    const { addToolbarButton } = await import('/js/beast/toolbar.js');
    const { openSettings } = await import('/js/beast/settings.js');
    handlers.BEAST_List({ where: 'park', via: 'push', mods: [{ name: 'Zbm', version: '1', settings: true,
        pages: [{ name: 'Main', title: 'Zoo Breeding Master', where: 'park' }] }] });
    const page = op => handlers.BEAST_Page({ mod: 'Zbm', page: 'Main', op });
    addToolbarButton({ mod: 'Zbm', id: 'main', icon: 'img/icons/Icon_Heart.svg', label: 'Zoo Breeding Master', onClick: () => page('show') });
    const slot = body.querySelector('.BEAST_toolSlot');
    const labelled = () => slot.classList.contains('BEAST_toolHover');

    assert.equal(pageShown(), false);
    slot.fire('mouseenter');
    assert.equal(labelled(), true);
    slot.fire('click');
    assert.deepEqual([pageShown(), labelled()], [true, false], 'the click that opens the mod\'s page');
    page('hide');
    assert.equal(pageShown(), false);

    slot.fire('mouseenter');
    openSettings('Zbm');
    for (const fn of [...ticks.values()]) fn();
    assert.deepEqual([pageShown(), labelled()], [true, false], 'the settings page alone');
});
