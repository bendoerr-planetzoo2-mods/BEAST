// BEAST's component hooks: run mods' code after a game component updates, or on what it draws. hooks.js connects this to
// the game, and says how a mod uses it.
//
// The game's components have no names, so a hook names a class on the component's root element. Preact calls
// options.afterUpdate after every update of every component, about 250 times a game frame on the Market. So a
// component's hooks are looked up once, and again only when its root element changes or a hook is added. A
// class that is added to the element later isn't noticed.
//
// Several components can share one root element, such as a decorator and what it wraps. A hook runs for each of
// them, unless its sees() picks one.
//
// Preact calls nothing before a component draws, so change() needs the class's render wrapped. A class is found when
// one of its components first updates. Function components have no class, so change() can't reach them.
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
    const hooks = [];                // { mod, id, root, order, sees, after, change, errors: { after, change }, off }
    let lists = new WeakMap();       // component -> { base, list }
    const wrapped = new WeakSet();   // prototypes. A mark on render itself would be hidden by another mod's wrapper
    let installed = false;
    const stats = { calls: 0, ms: 0, errors: 0 };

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

    function fail(h, part, e) {
        h.errors[part] += 1;
        stats.errors += 1;
        if (h.errors[part] === 1) tell(h.mod, `component hook ${h.id}: ${message(e)}`);
        if (h.errors[part] >= MAX_ERRORS) {
            h.off = true;
            tell(h.mod, `component hook ${h.id} switched off after ${MAX_ERRORS} errors in a row; last: ${message(e)}`);
        }
    }

    // part: 'after' or 'change', whose errors are counted apart. Returns what work() does, undefined if it didn't run
    // or threw. Only the mod's own after() or change() ends a row of errors, not a component that sees() turns down
    function attempt(h, part, component, work) {
        let result;
        const t = env.now();
        try {
            if (!h.sees || h.sees(component)) result = work();
        } catch (e) {
            fail(h, part, e);
        }
        stats.calls += 1;
        stats.ms += env.now() - t;
        return result;
    }

    // Each change gets a copy, so one that fails leaves nothing behind, and nodes the game draws again, such as children a
    // component was given, come without the last change. All nodes without children share one array. childless
    // collects their copies: a change may push to one, and the others get the shared array back, because preact
    // redraws a component whose array is new
    function copy(node, childless) {
        if (!node || typeof node !== 'object') return node;
        const mine = { ...node, attributes: node.attributes && { ...node.attributes }, children: node.children.map(n => copy(n, childless)) };
        if (!mine.children.length) childless.push([mine, node.children]);
        return mine;
    }

    // At its first draw a component has no element yet, only the class it gives to what it draws
    function draws(node, root) {
        const { className, rootClassName } = node.attributes || {};
        return `${className || ''} ${rootClassName || ''}`.split(/\s+/).includes(root);
    }

    function changed(component, drawn) {
        if (!drawn || typeof drawn !== 'object') return drawn;
        const list = component.base ? listFor(component) || [] : hooks.filter(h => draws(drawn, h.root));
        for (const h of list) {
            if (h.off || !h.change) continue;
            const next = attempt(h, 'change', component, () => {
                const childless = [];
                const mine = copy(drawn, childless);
                if (h.change(mine, component) === false) {
                    h.off = true;
                    stats.errors += 1;
                    tell(h.mod, `component hook ${h.id} switched off: its change returned false`);
                    return undefined;
                }
                for (const [node, shared] of childless) if (!node.children.length) node.children = shared;
                h.errors.change = 0;
                return mine;
            });
            if (next) drawn = next;
        }
        return drawn;
    }

    function wrap(h, component) {
        const type = Object.getPrototypeOf(component);
        const { render } = type;
        if (typeof render !== 'function') {
            if (!h.toldFunction) tell(h.mod, `component hook ${h.id}: change works only on components that are classes`);
            h.toldFunction = true;
            return;
        }
        wrapped.add(type);
        type.render = function (...args) {
            const drawn = render.apply(this, args);
            try {
                return changed(this, drawn);
            } catch (e) {
                return drawn;
            }
        };
        // setState({}) wouldn't do: preact skips a redraw whose props and state are the same
        component.enqueueForceUpdate();
    }

    function run(component) {
        const list = listFor(component);
        if (!list || list.length === 0) return;
        for (const h of list) {
            if (h.change && !h.off && !wrapped.has(Object.getPrototypeOf(component))) attempt(h, 'change', component, () => wrap(h, component));
            if (h.after && !h.off) attempt(h, 'after', component, () => { h.after(component.base, component); h.errors.after = 0; });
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

    function problem(spec) {
        if (!spec || typeof spec !== 'object') return 'a hook is an object';
        if (typeof spec.mod !== 'string' || !NAME.test(spec.mod)) return 'mod must be the mod\'s name';
        if (typeof spec.id !== 'string' || !ID.test(spec.id)) return 'id must be letters, digits and _';
        if (typeof spec.root !== 'string' || !CLASS.test(spec.root)) return 'root must be one class name';
        if (!spec.after && !spec.change) return 'it needs after or change';
        for (const part of ['sees', 'after', 'change']) {
            if (spec[part] !== undefined && typeof spec[part] !== 'function') return `${part} must be a function`;
        }
        if (spec.order !== undefined && !(typeof spec.order === 'number' && Number.isFinite(spec.order))) return 'order must be a number';
        if (hooks.some(h => h.mod === spec.mod && h.id === spec.id)) return `${spec.mod} already has a hook ${spec.id}`;
        return null;
    }

    function addComponentHook(spec) {
        const why = problem(spec);
        if (why !== null) {
            const mod = spec && typeof spec.mod === 'string' && NAME.test(spec.mod) ? spec.mod : 'BEAST';
            env.report(mod, 'fail', `addComponentHook refused: ${why}`);
            return false;
        }
        const { mod, id, root, order = 0, sees, after, change } = spec;
        hooks.push({ mod, id, root, order, sees, after, change, errors: { after: 0, change: 0 }, off: false });
        hooks.sort((a, b) => a.order - b.order || (a.mod < b.mod ? -1 : a.mod > b.mod ? 1 : 0) || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
        lists = new WeakMap();
        install();
        return true;
    }

    return {
        addComponentHook,
        stats: () => ({ ...stats, hooks: hooks.map(h => `${h.mod}:${h.id}${h.off ? ' (off)' : ''}`) }),
    };
}
