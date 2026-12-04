// BEAST's row-badge helper, the logic (spec 4.7; phase 1 plan step 8). rows.js wires it to the game's
// preact and DataStore; this file takes everything it uses from `env`, so Node can test it.
// Ported from PZ2QoL badges.js at 4b1a3b4 (Mike's Studios and contributors; credited in ACKNOWLEDGMENTS.md, spec decision 7d).
//
// The game's Repeater recycles its rows, and preact drops foreign children whenever it re-renders one.
// The Market updates its rows' components about 250 times a game frame (spec 2.75), and preact calls
// options.afterUpdate after every update. So the helper keeps two paths apart:
//  - afterUpdate, attach only: for the rows under the updated component, put BEAST's badge box back
//    if preact dropped it. No DataStore reads, no mod code: one DOM property read per row.
//  - a pass, at most once every PASS_MS (the page draws at its own rate, often faster than the game,
//    spec 2.76), over the rows that updated since the last one: each row's identity read once for all
//    mods (its animal's id), and a mod's render() called only when the row's animal changed;
//  - a scan of the whole page every SCAN_MS, for rows mounted without an update, and to work every row
//    out again every REWORK_MS (ages and other values outside the identity).
// S17 (runbook 8.4): a page-wide row search and five identity reads on every pass cost 0.35-0.83 ms a
// game frame on Trading and Storage; hence passes over updated rows only, one id read, and the scan
// twice a second.
// Each row gets one box (.BEAST_rowBadges, placed by fieldkit.css), and every mod's element goes inside
// it in a stated order (order, then mod name), so several mods badge the same row without overlap.
// Where the row's data comes from is the source, replaceable (plan 3.6): phase 2's data layer plugs in
// with setRowSource().

export const ROW_SELECTOR = '.MarketAnimalListItem_root';
export const HOST_SELECTOR = '.MarketAnimalListItem_listRoot';
export const BOX_CLASS = 'BEAST_rowBadges';
export const PASS_MS = 16;          // at most one pass over the updated rows this often
export const SCAN_MS = 500;         // a scan of the whole page for rows this often (rows mounted without an update)
export const REWORK_MS = 10000;     // every row worked out again this often
export const STATS_MS = 10000;      // timing reported this often (C14)
export const MAX_ERRORS = 3;        // a mod's badge is switched off after this many errors
// a row's identity: its animal's id (the game's selection events use it), else these values
export const ID_FIELD = 'id';
export const DEFAULT_IDENTITY = ['name', 'species', 'auctionPrice', 'auctionIsConservationCredits'];
export const DEFAULT_IDENTITY_AT = [[['genetics', 'longevity'], 'value']];

const MARKET_KEY = 'hubAnimalsData/animalMarketData/list/';
const STORAGE_KEY = 'hubAnimalsData/animalStorageData/list/';

// the row on screen: its context from preact's component, its values from the DataStore
export function screenSource(getValue) {
    return {
        name: 'screen',
        contextOf(rowEl) {
            for (let node = rowEl, depth = 0; node && depth < 5; node = node.parentNode, depth++) {
                let c = node._component;
                while (c) {
                    const ctx = c.props && c.props.context;
                    if (Array.isArray(ctx)) return ctx;
                    c = c._component;
                }
            }
            return null;
        },
        keyOf: ctx => ctx.join('/'),
        screenOf: key => (key.startsWith(MARKET_KEY) ? 'market' : key.startsWith(STORAGE_KEY) ? 'storage' : null),
        get(ctx, prop) {
            try {
                return getValue(ctx, prop);
            } catch (e) {
                return undefined;
            }
        },
    };
}

// env: { options (preact's), source, now, requestFrame, setInterval, document, report(mod, status, text), timeReattach }
export function createRows(env) {
    let source = env.source;
    const badges = [];
    const rows = new WeakMap();            // row element -> entry
    const rowOfComponent = new WeakMap();  // component -> { base, list }
    const NO_ROWS = [];
    const identity = [...DEFAULT_IDENTITY];
    const identityAt = [...DEFAULT_IDENTITY_AT];
    const extraIdentity = [];              // fields mods asked for, read beside the id
    let generation = 0;
    let installed = false;
    let lastPass = -Infinity;
    let lastScan = -Infinity;
    let lastRework = 0;
    let dirty = new Set();                 // rows whose components updated since the last pass
    const stats = { since: 0, passes: 0, passMs: 0, passMax: 0, scans: 0, scanMs: 0, scanMax: 0, calls: 0, callMs: 0, reattach: 0, reattachMs: 0 };

    function key(b) {
        return `${b.mod}/${b.id}`;
    }

    // ----- attach only (afterUpdate) -----
    function rowsUnder(component) {
        if (!component) return NO_ROWS;
        const base = component.base;
        const known = rowOfComponent.get(component);
        if (known !== undefined && known.base === base) return known.list;
        if (!base || !base.querySelectorAll) return NO_ROWS;
        for (let n = base, i = 0; n && i < 8; n = n.parentNode, i++) {
            if (n.classList && n.classList.contains(ROW_SELECTOR.slice(1))) {
                const list = [n];
                rowOfComponent.set(component, { base, list });
                return list;
            }
        }
        if (base.childElementCount === 0) {
            rowOfComponent.set(component, { base, list: NO_ROWS });
            return NO_ROWS;
        }
        return base.querySelectorAll(ROW_SELECTOR);
    }

    function reattach(component) {
        const list = rowsUnder(component);
        for (let i = 0; i < list.length; i++) {
            const rowEl = list[i];
            dirty.add(rowEl);
            const e = rows.get(rowEl);
            if (e !== undefined && e.box.parentNode !== e.host && e.box.childNodes.length) {
                e.host.appendChild(e.box);
                stats.reattach += 1;
            }
        }
    }

    function afterUpdate(component) {
        if (!env.timeReattach) {
            reattach(component);
            return;
        }
        const t = env.now();
        reattach(component);
        stats.reattachMs += env.now() - t;
    }

    // ----- the pass -----
    function clearRow(rowEl, e) {
        if (e !== undefined) {
            if (e.box.parentNode) e.box.parentNode.removeChild(e.box);
            rows.delete(rowEl);
        }
    }

    function identityOf(ctx) {
        let s = '';
        const id = source.get(ctx, ID_FIELD);
        if (id !== undefined && id !== null && id !== '') {
            s = `id:${id}|`;
            for (const f of extraIdentity) s += `${source.get(ctx, f)}|`;
            return s;
        }
        for (const f of identity) s += `${source.get(ctx, f)}|`;
        for (const [path, f] of identityAt) s += `${source.get(ctx.concat(path), f)}|`;
        return s;
    }

    function rowView(ctx, ctxKey, screen) {
        return {
            screen,
            key: ctxKey,
            context: ctx,
            get: prop => source.get(ctx, prop),
            getAt: (path, prop) => source.get(ctx.concat(path), prop),
        };
    }

    function work(e) {
        const row = rowView(e.ctx, e.ctxKey, e.screen);
        const els = [];
        for (const b of badges) {
            if (b.off || !b.screens.has(e.screen)) continue;
            const t = env.now();
            let el = null;
            try {
                el = b.render(row) || null;
            } catch (err) {
                b.errors += 1;
                if (b.errors === 1) env.report(b.mod, 'fail', `badge ${b.id}: ${String((err && err.message) || err)}`);
                if (b.errors >= MAX_ERRORS) {
                    b.off = true;
                    env.report(b.mod, 'fail', `badge ${b.id} switched off after ${MAX_ERRORS} errors`);
                }
            }
            stats.calls += 1;
            stats.callMs += env.now() - t;
            if (el) els.push(el);
        }
        while (e.box.firstChild) e.box.removeChild(e.box.firstChild);
        for (const el of els) e.box.appendChild(el);
    }

    function lookRow(rowEl) {
        let e = rows.get(rowEl);
        const ctx = source.contextOf(rowEl);
        if (!ctx) return clearRow(rowEl, e);
        const ctxKey = e !== undefined && e.ctx === ctx ? e.ctxKey : source.keyOf(ctx);
        const screen = source.screenOf(ctxKey);
        if (!screen) return clearRow(rowEl, e);
        if (e === undefined || !e.host || e.host.parentNode === null) {
            const host = rowEl.querySelector(HOST_SELECTOR);
            if (!host) return clearRow(rowEl, e);
            if (e === undefined) {
                const box = env.document.createElement('div');
                box.className = BOX_CLASS;
                e = { host, box, ctx: null, ctxKey: '', screen: null, ident: null, gen: -1 };
                rows.set(rowEl, e);
            }
            e.host = host;
        }
        const ident = identityOf(ctx);
        if (e.ctxKey !== ctxKey || e.ident !== ident || e.gen !== generation) {
            e.ctx = ctx;
            e.ctxKey = ctxKey;
            e.screen = screen;
            e.ident = ident;
            e.gen = generation;
            work(e);
        }
        e.ctx = ctx;
        if (e.box.childNodes.length) {
            if (e.box.parentNode !== e.host) e.host.appendChild(e.box);
        } else if (e.box.parentNode) {
            e.box.parentNode.removeChild(e.box);
        }
    }

    function report() {
        const window = env.now() - stats.since;
        env.report('BEAST', 'timing', `window=${window.toFixed(0)} passes=${stats.passes} passMs=${stats.passMs.toFixed(3)}`
            + ` passMax=${stats.passMax.toFixed(3)} scans=${stats.scans} scanMs=${stats.scanMs.toFixed(3)} scanMax=${stats.scanMax.toFixed(3)}`
            + ` calls=${stats.calls} callMs=${stats.callMs.toFixed(3)}`
            + ` reattach=${stats.reattach} reattachMs=${env.timeReattach ? stats.reattachMs.toFixed(3) : '-1'}`);
        Object.assign(stats, { since: env.now(), passes: 0, passMs: 0, passMax: 0, scans: 0, scanMs: 0, scanMax: 0, calls: 0, callMs: 0,
            reattach: 0, reattachMs: 0 });
    }

    function timed(t, isScan) {
        // the work's own time; the mods' calls inside it are also counted apart (calls, callMs)
        const ms = env.now() - t;
        // passes and scans apart: a full-page scan is the expected worst case (review B)
        if (isScan) {
            stats.scans += 1;
            stats.scanMs += ms;
            if (ms > stats.scanMax) stats.scanMax = ms;
        } else {
            stats.passes += 1;
            stats.passMs += ms;
            if (ms > stats.passMax) stats.passMax = ms;
        }
        if (t - stats.since >= STATS_MS) report();
    }

    // the rows that updated since the last pass
    function pass() {
        const t = env.now();
        lastPass = t;
        const list = dirty;
        dirty = new Set();
        let failed = false;
        for (const rowEl of list) {
            // one row that throws doesn't drop the rest of the pass (review B)
            try {
                if (rowEl.parentNode) lookRow(rowEl);
            } catch (err) {
                if (!failed) env.report('BEAST', 'fail', `row badges: ${String((err && err.message) || err)}`);
                failed = true;
            }
        }
        timed(t, false);
    }

    // every row on the page
    function scan() {
        const t = env.now();
        if (t - lastRework >= REWORK_MS) {
            lastRework = t;
            generation += 1;
        }
        lastScan = t;
        lastPass = t;
        dirty = new Set();
        let failed = false;
        const fail = err => {
            if (!failed) env.report('BEAST', 'fail', `row badges: ${String((err && err.message) || err)}`);
            failed = true;
        };
        let list = [];
        try {
            list = env.document.querySelectorAll(ROW_SELECTOR);
        } catch (err) {
            fail(err);
        }
        for (let i = 0; i < list.length; i++) {
            try {
                lookRow(list[i]);
            } catch (err) {
                fail(err);
            }
        }
        timed(t, true);
    }

    function maybePass() {
        const t = env.now();
        if (t - lastScan >= SCAN_MS) scan();
        else if (dirty.size > 0 && t - lastPass >= PASS_MS) pass();
    }

    function frame() {
        maybePass();
        env.requestFrame(frame);
    }

    function install() {
        if (installed) return;
        installed = true;
        stats.since = env.now();
        lastRework = env.now();
        const previous = env.options.afterUpdate;
        env.options.afterUpdate = function (component, ...rest) {
            if (previous) previous.call(this, component, ...rest);
            try {
                afterUpdate(component);
            } catch (e) {
                // the scan puts boxes back too
            }
        };
        env.requestFrame(frame);
        // in case animation frames stall (a hidden page)
        env.setInterval(() => {
            if (env.now() - lastScan >= SCAN_MS) scan();
        }, SCAN_MS);
    }

    // spec 4.7: { mod, id, screens: ['market', 'storage'], order, identity: [field], render(row) -> Element|null }
    function addRowBadge(spec) {
        const ok = spec && typeof spec.mod === 'string' && typeof spec.id === 'string' && typeof spec.render === 'function'
            && Array.isArray(spec.screens) && spec.screens.every(s => s === 'market' || s === 'storage');
        if (!ok) {
            env.report(spec && typeof spec.mod === 'string' ? spec.mod : '?', 'fail',
                'addRowBadge needs { mod, id, screens: ["market"|"storage"], render(row) }');
            return false;
        }
        const b = { mod: spec.mod, id: spec.id, screens: new Set(spec.screens), order: Number(spec.order) || 0,
            render: spec.render, errors: 0, off: false };
        if (badges.some(x => key(x) === key(b))) {
            env.report(b.mod, 'fail', `badge ${b.id} added twice; the second is ignored`);
            return false;
        }
        badges.push(b);
        badges.sort((x, y) => x.order - y.order || (x.mod < y.mod ? -1 : x.mod > y.mod ? 1 : 0) || (x.id < y.id ? -1 : 1));
        for (const f of Array.isArray(spec.identity) ? spec.identity : []) {
            if (typeof f === 'string' && !identity.includes(f)) identity.push(f);
            if (typeof f === 'string' && !extraIdentity.includes(f)) extraIdentity.push(f);
        }
        generation += 1;
        install();
        return true;
    }

    return {
        addRowBadge,
        setRowSource(s) {
            source = s;
            generation += 1;
        },
        rowSource: () => source,
        stats: () => ({ ...stats }),
        identityFields: () => [...identity],
        // for tests
        _pass: pass,
        _scan: scan,
        _maybePass: maybePass,
        _afterUpdate: c => env.options.afterUpdate(c),
    };
}
