// BEAST's component hooks for mods, the logic (phase 4 plan 5d E8, 3.9; Trade Center Master release 1 plan B3). hooks.js
// wires it to the game's preact; this file takes everything it uses from `env`, so Node can test it. Written new.
//
//   import { addComponentHook } from '/js/beast/hooks.js';
//   addComponentHook({
//       mod: 'TradeCenterMaster', id: 'quicklist',
//       root: 'AnimalStorageInfoPanel_root',   // a class the component's root element carries (its rootClassName)
//       order: 10,                             // a component's hooks run in order, then mod, then id
//       after(el, component) { ... },          // after each update of such a component; el is its root element
//   });
//
// The game's components are anonymous classes (Focusable.decorate(class extends preact.Component ...)), so a hook names
// its component by a class on the component's root element: a static class, as a component's rootClassName is. The
// hooks are matched once per root element, so a class added to an element later isn't seen. The game's preact calls
// options.afterUpdate after every component update, and nothing on mount (preact.js:642-656), so a hook first runs at
// the component's first update. On the Market that is about 250 calls a game frame (spec 2.75): each component's hooks
// are worked out once and kept with it (a WeakMap, done again only when its root element changes or a hook is added), so
// an update of any other component costs one lookup. Several components can share one root element (a decorator and the
// component it wraps), so after() runs on each of their updates: it must be cheap and idempotent.
//
// What after() keeps: the game's differ never touches an element it didn't create. It reuses or removes only children
// carrying preact's own mark, and places new ones before its own (preact.js:286-297, :330-337, :347-350, build
// 27123509). So append a mod's element at the end of a container: there it stays through the game's redraws, and only
// the container itself being replaced drops it. In the middle, the differ's reordering can remove it (:333). When the
// component unmounts (a panel closed, or redrawn as another), preact removes an element built with DOM calls from its
// parent and takes its children apart too (:436-457; the emptied element seen in S26): one kept for the next mount
// comes back empty. One rendered with the game's preact carries the mark, leaves whole with the panel, and may come back
// inside a recycled one (:710-720; read, not measured). Either way after() checks its element and builds it again when
// it is missing or emptied, nothing more.
//
// Each hook runs in its own try/catch: one that throws MAX_ERRORS times in a row is off for the page's life, reported to
// BEAST's log, and the other hooks go on; a call that succeeds starts the count again. Nothing a hook does can throw
// into the game's render. The game's debug Render Visualiser assigns options.afterUpdate outright
// (RenderVisualiser.js:32), which drops BEAST's wrapper, and the row helper's, until a reload: debug only.
export const MAX_ERRORS = 3;

const NAME = /^[A-Za-z]\w*$/;
const ID = /^\w+$/;
const CLASS = /^[A-Za-z][\w-]*$/;

function message(e) {
    return String((e && e.message) || e);
}

// env: { options (preact's), report(mod, status, text), now() }
export function createHooks(env) {
    const hooks = [];                // { mod, id, root, order, after, errors, off }
    let lists = new WeakMap();       // component -> { base, list }
    let installed = false;
    const stats = { calls: 0, ms: 0, errors: 0 };

    // the hooks of the component's root element, kept with the component until its root element changes
    function listFor(component) {
        const base = component && component.base;
        if (!base || !base.classList) return null;
        const kept = lists.get(component);
        if (kept && kept.base === base) return kept.list;
        const list = hooks.filter(h => base.classList.contains(h.root));
        lists.set(component, { base, list });
        return list;
    }

    // a report that throws mustn't stop the other hooks of this update
    function tell(mod, text) {
        try {
            env.report(mod, 'fail', text);
        } catch (e) {
            // nowhere to tell it
        }
    }

    function fail(h, e) {
        h.errors += 1;
        stats.errors += 1;
        if (h.errors === 1) tell(h.mod, `component hook ${h.id}: ${message(e)}`);
        if (h.errors >= MAX_ERRORS) {
            h.off = true;
            tell(h.mod, `component hook ${h.id} switched off after ${MAX_ERRORS} errors in a row; last: ${message(e)}`);
        }
    }

    function run(component) {
        const list = listFor(component);
        if (!list || list.length === 0) return;
        for (const h of list) {
            if (h.off) continue;
            const t = env.now();
            try {
                h.after(component.base, component);
                h.errors = 0;
            } catch (e) {
                fail(h, e);
            }
            stats.calls += 1;
            stats.ms += env.now() - t;
        }
    }

    function install() {
        if (installed) return;
        installed = true;
        const previous = env.options.afterUpdate;
        env.options.afterUpdate = function (component, ...rest) {
            if (previous) previous.call(this, component, ...rest);
            try {
                run(component);
            } catch (e) {
                // BEAST's own: never into the game's render
            }
        };
    }

    // the reason a spec can't be a hook, or null
    function problem(spec) {
        if (!spec || typeof spec !== 'object') return 'a hook is an object';
        if (typeof spec.mod !== 'string' || !NAME.test(spec.mod)) return 'mod must be the mod\'s name';
        if (typeof spec.id !== 'string' || !ID.test(spec.id)) return 'id must be letters, digits and _';
        if (typeof spec.root !== 'string' || !CLASS.test(spec.root)) return 'root must be one class name';
        if (typeof spec.after !== 'function') return 'after must be a function';
        if (spec.order !== undefined && !(typeof spec.order === 'number' && Number.isFinite(spec.order))) return 'order must be a number';
        if (hooks.some(h => h.mod === spec.mod && h.id === spec.id)) return `${spec.mod} already has a hook ${spec.id}`;
        return null;
    }

    // true when added; false, reported, when refused
    function addComponentHook(spec) {
        const why = problem(spec);
        if (why !== null) {
            const mod = spec && typeof spec.mod === 'string' && NAME.test(spec.mod) ? spec.mod : 'BEAST';
            env.report(mod, 'fail', `addComponentHook refused: ${why}`);
            return false;
        }
        hooks.push({ mod: spec.mod, id: spec.id, root: spec.root, order: spec.order || 0, after: spec.after, errors: 0, off: false });
        hooks.sort((a, b) => a.order - b.order || (a.mod < b.mod ? -1 : a.mod > b.mod ? 1 : 0) || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
        // every component's hooks worked out again at its next update
        lists = new WeakMap();
        install();
        return true;
    }

    return {
        addComponentHook,
        stats: () => ({ ...stats, hooks: hooks.map(h => `${h.mod}:${h.id}${h.off ? ' (off)' : ''}`) }),
    };
}
