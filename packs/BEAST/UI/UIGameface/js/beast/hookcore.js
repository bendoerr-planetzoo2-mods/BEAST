// BEAST's component hooks: run mods' code after a game component updates. hooks.js connects this to the
// game, and says how a mod uses it. Everything it needs comes in through env, so that Node can test it.
//
// The game's components have no names, so a hook names a class on the component's root element. Preact calls
// options.afterUpdate after every update of every component, about 250 times a game frame on the Market. So a
// component's hooks are looked up once, and again only when its root element changes or a hook is added. A
// class that is added to the element later isn't noticed.
//
// Several components can share one root element, such as a decorator and what it wraps. after() then runs for
// each of them.
//
// What preact does with elements that a mod adds:
// - When it redraws, it only touches elements it made itself, and puts new ones before the mod's. So an element
//   at the end of a container stays until the container itself is replaced. In the middle it can be removed.
// - When a component closes, preact takes out elements made with DOM calls, and their children too. A mod that
//   keeps such an element gets it back empty.
// - An element that the mod drew with the game's preact goes away whole with its panel, and may come back with
//   it. This is from reading preact.js, and hasn't been tried.
//
// The game's Render Visualiser, a debug tool, replaces options.afterUpdate. That stops these hooks and the row
// badges until the page reloads.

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

    // The hooks for a component, kept until its root element changes
    function listFor(component) {
        const base = component && component.base;
        if (!base || !base.classList) return null;
        const kept = lists.get(component);
        if (kept && kept.base === base) return kept.list;
        const list = hooks.filter(h => base.classList.contains(h.root));
        lists.set(component, { base, list });
        return list;
    }

    // A report that throws must not stop the other hooks
    function tell(mod, text) {
        try {
            env.report(mod, 'fail', text);
        } catch (e) {
            // there is no other way to report it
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
                // BEAST's own errors must not reach the game's render either
            }
        };
    }

    // Why a hook can't be added, or null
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

    // Returns true, or false if the hook was refused. The reason is reported.
    function addComponentHook(spec) {
        const why = problem(spec);
        if (why !== null) {
            const mod = spec && typeof spec.mod === 'string' && NAME.test(spec.mod) ? spec.mod : 'BEAST';
            env.report(mod, 'fail', `addComponentHook refused: ${why}`);
            return false;
        }
        hooks.push({ mod: spec.mod, id: spec.id, root: spec.root, order: spec.order || 0, after: spec.after, errors: 0, off: false });
        hooks.sort((a, b) => a.order - b.order || (a.mod < b.mod ? -1 : a.mod > b.mod ? 1 : 0) || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
        // Look up every component's hooks again
        lists = new WeakMap();
        install();
        return true;
    }

    return {
        addComponentHook,
        stats: () => ({ ...stats, hooks: hooks.map(h => `${h.mod}:${h.id}${h.off ? ' (off)' : ''}`) }),
    };
}
