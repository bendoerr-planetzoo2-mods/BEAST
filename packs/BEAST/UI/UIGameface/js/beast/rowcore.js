// BEAST's row-badge helper, the logic (spec 4.7; phase 1 plan step 8). rows.js wires it to the game's
// preact and DataStore; this file takes everything it uses from `env`, so Node can test it.
// Ported from PZ2QoL badges.js at 4b1a3b4 (Mike's Studios and contributors; credited in ACKNOWLEDGMENTS.md, spec decision 7d).
//
// The game's Repeater recycles its rows, and preact drops foreign children whenever it re-renders one.
// The Market updates its rows' components about 250 times a game frame (spec 2.75), and preact calls
// options.afterUpdate after every update. So the helper keeps two paths apart:
//  - afterUpdate, attach only: for an updated component inside a row, put BEAST's badge box back if
//    preact dropped it. No DataStore reads, no mod code: one DOM property read. An update outside any row
//    (a list re-sorted or paged, a menu) searches nothing: it asks for a scan within SCAN_SOON_MS. While
//    the last scan found no rows, the hook returns at once. S18 D1: searching each updated component's
//    subtree for rows cost 7-11 ms per Storage sort, inside the game's re-render, and 0.25-1.65 ms a game
//    frame on the franchise screens, where there are no rows;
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
// After a box's badges change, or the box moves to a new host, the helper repaints its place on screen
// REPAINT_MS later: a near-transparent element over the changed boxes for REPAINT_HOLD_MS. Gameface lays
// the new text out but sometimes doesn't draw it (the first Market row, most list changes) until that
// region is repainted at least about 2 s later; nothing repaints it by itself (spec 2.78, S18 runbook 9.8).

export const ROW_SELECTOR = '.MarketAnimalListItem_root';
// the box goes in the row's name column (the game's ListItem label container, position: relative), at its
// right end and inside the row. S18: astride the row's top edge, PZ2QoL's place, the list's top edge cut the
// first row's badge through its text.
export const HOST_SELECTOR = '.ListItem_labelContainer';
export const BOX_CLASS = 'BEAST_rowBadges';
export const PASS_MS = 16;          // at most one pass over the updated rows this often
export const SCAN_MS = 500;         // a scan of the whole page for rows this often (rows mounted without an update)
export const SCAN_SOON_MS = 100;    // after an update outside a row, a scan no sooner than this after the last one
const PARENT_STEPS = 8;             // how far up from an updated component's element a row is looked for
const HOST_STEPS = 12;              // how far up from a row's host its row is looked for (hostInRow)
export const REWORK_MS = 10000;     // every row worked out again this often
export const STATS_MS = 10000;      // timing reported this often (C14)
// A pass or scan stops working rows out after this long; the rest wait for the next pass, PASS_MS later.
// S18: Gene Lens building 15-20 badges at once took one pass to 5.7 ms, over spec 5.4b's 5 ms.
export const PASS_BUDGET_MS = 2;
export const MAX_ERRORS = 3;        // a mod's badge is switched off after this many errors
export const SAME_DEPTH = 8;        // levels compared when a rebuilt badge may equal the one on the row
// the late repaint (spec 2.78): at 2 s and 5 s it drew the text in game, at 0.3 s and 1 s it didn't
export const REPAINT_MS = [2500, 5000];
export const REPAINT_HOLD_MS = 100;
export const REPAINT_SLACK_MS = 50;   // repaints due this close together go in one overlay
export const REPAINT_MAX = 400;       // queued repaints kept at most (the newest)
export const REPAINT_CLASS = 'BEAST_repaint';
export const REPAINT_STYLE = 'display:flex;position:absolute;z-index:9000;pointer-events:none;'
    + 'background-color:rgba(0,0,0,0.02);';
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

// env: { options (preact's), source, now, requestFrame, setInterval, setTimeout (the late repaint; optional), document, report(mod, status, text), timeReattach }
export function createRows(env) {
    let source = env.source;
    const badges = [];
    const rows = new WeakMap();            // row element -> entry
    const rowOfComponent = new WeakMap();  // component -> { base, row }: the row its element is in, or null
    const ROW_CLASS = ROW_SELECTOR.slice(1);
    const identity = [...DEFAULT_IDENTITY];
    const identityAt = [...DEFAULT_IDENTITY_AT];
    const extraIdentity = [];              // fields mods asked for, read beside the id
    let generation = 0;
    let installed = false;
    let lastPass = -Infinity;
    let lastScan = -Infinity;
    let lastRework = 0;
    let dirty = new Set();                 // rows whose components updated since the last pass
    let rowsSeen = 0;                      // rows the last scan found
    let scanSoon = false;                  // a component outside any row updated since the last scan
    let repaintQueue = [];                 // { due, box }: boxes to repaint (spec 2.78)
    let repaintTimer = null;
    const stats = { since: 0, passes: 0, passMs: 0, passMax: 0, scans: 0, scanMs: 0, scanMax: 0, calls: 0, callMs: 0, reattach: 0,
        reattachMs: 0, repaints: 0, repaintMs: 0 };

    function key(b) {
        return `${b.mod}/${b.id}`;
    }

    // ----- attach only (afterUpdate) -----
    // the row the component's element is in, or null. Remembered per component while its element stays the
    // same; "in no row" only once the walk went PARENT_STEPS up (an element not yet in the page may join a row)
    function rowOf(component) {
        const base = component.base;
        if (!base) return null;
        const known = rowOfComponent.get(component);
        if (known !== undefined && known.base === base) return known.row;
        let n = base;
        for (let i = 0; n && i < PARENT_STEPS; n = n.parentNode, i++) {
            if (n.classList && n.classList.contains(ROW_CLASS)) {
                rowOfComponent.set(component, { base, row: n });
                return n;
            }
        }
        if (n) rowOfComponent.set(component, { base, row: null });
        return null;
    }

    // ----- the late repaint (spec 2.78) -----
    function queueRepaint(box) {
        if (typeof env.setTimeout !== 'function' || !env.document.body) return;
        const t = env.now();
        for (const d of REPAINT_MS) repaintQueue.push({ due: t + d, box });
        if (repaintQueue.length > REPAINT_MAX) repaintQueue.splice(0, repaintQueue.length - REPAINT_MAX);
        armRepaint();
    }

    function armRepaint() {
        if (repaintTimer !== null || repaintQueue.length === 0) return;
        let due = Infinity;
        for (const q of repaintQueue) if (q.due < due) due = q.due;
        repaintTimer = env.setTimeout(repaint, Math.max(0, due - env.now()));
    }

    // still in the page: its parents reach the body
    function inPage(n) {
        const body = env.document.body;
        for (let i = 0; n && i < 40; n = n.parentNode, i++) {
            if (n === body) return true;
        }
        return false;
    }

    function repaint() {
        repaintTimer = null;
        const t = env.now();
        const boxes = new Set();
        const keep = [];
        for (const q of repaintQueue) {
            if (q.due <= t + REPAINT_SLACK_MS) boxes.add(q.box);
            else keep.push(q);
        }
        repaintQueue = keep;
        try {
            let x0 = Infinity;
            let y0 = Infinity;
            let x1 = -Infinity;
            let y1 = -Infinity;
            for (const box of boxes) {
                if (!box.childNodes.length || !inPage(box) || typeof box.getBoundingClientRect !== 'function') continue;
                const r = box.getBoundingClientRect();
                if (!(r.width > 0 && r.height > 0)) continue;
                x0 = Math.min(x0, r.left);
                y0 = Math.min(y0, r.top);
                x1 = Math.max(x1, r.left + r.width);
                y1 = Math.max(y1, r.top + r.height);
            }
            if (x1 > x0 && y1 > y0) {
                const o = env.document.createElement('div');
                o.className = REPAINT_CLASS;
                o.style.cssText = `${REPAINT_STYLE}left:${x0}px;top:${y0}px;width:${x1 - x0}px;height:${y1 - y0}px;`;
                env.document.body.appendChild(o);
                env.setTimeout(() => {
                    if (o.parentNode) o.parentNode.removeChild(o);
                }, REPAINT_HOLD_MS);
                stats.repaints += 1;
            }
        } catch (err) {
            env.report('BEAST', 'fail', `row badges repaint: ${String((err && err.message) || err)}`);
        }
        // its own figure, apart from passes and scans (review C); Lua adds it to the frame's work (C14)
        stats.repaintMs += env.now() - t;
        armRepaint();
    }

    function reattach(component) {
        if (!component) return;
        const rowEl = rowOf(component);
        if (rowEl === null) {
            // a list re-sorted or paged, or any other component: the next pass scans (SCAN_SOON_MS)
            scanSoon = true;
            return;
        }
        dirty.add(rowEl);
        const e = rows.get(rowEl);
        if (e !== undefined && e.box.parentNode !== e.host && e.box.childNodes.length) {
            e.host.appendChild(e.box);
            stats.reattach += 1;
            queueRepaint(e.box);
        }
    }

    function afterUpdate(component) {
        // no rows at the last scan (menus, the park): nothing to keep; the scan finds rows that mount
        if (rowsSeen === 0) return;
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

    // every attribute's name and value alike, or null when the DOM can't list them (then class, title and style
    // are compared as properties instead). Review C: an icon's src or a data-* change must count
    function sameAttributes(a, b) {
        const aa = a.attributes;
        const ba = b.attributes;
        if (!aa || !ba || typeof aa.length !== 'number' || typeof b.getAttribute !== 'function') return null;
        if (aa.length !== ba.length) return false;
        for (let i = 0; i < aa.length; i++) {
            const at = typeof aa.item === 'function' ? aa.item(i) : aa[i];
            if (!at || typeof at.name !== 'string') return null;
            if (b.getAttribute(at.name) !== at.value) return false;
        }
        return true;
    }

    // two element trees alike: tags, attributes (or classes, titles and inline styles), text (at most SAME_DEPTH levels)
    function sameTree(a, b, depth) {
        if (!a || !b || a.nodeType !== b.nodeType) return false;
        if (a.nodeType === 3) return a.nodeValue === b.nodeValue;
        if (a.nodeType !== 1 || depth > SAME_DEPTH) return false;
        if (a.tagName !== b.tagName) return false;
        const attrs = sameAttributes(a, b);
        if (attrs === false) return false;
        if (a.className !== b.className || (a.title || '') !== (b.title || '')) return false;
        if (((a.style && a.style.cssText) || '') !== ((b.style && b.style.cssText) || '')) return false;
        const ka = a.childNodes;
        const kb = b.childNodes;
        if (ka.length !== kb.length) return false;
        if (ka.length === 0) return (a.textContent || '') === (b.textContent || '');
        for (let i = 0; i < ka.length; i++) {
            if (!sameTree(ka[i], kb[i], depth + 1)) return false;
        }
        return true;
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
        // the same badges as on the row (the 10 s rework, mostly): keep the elements there, so nothing changes on
        // screen and nothing needs repainting (a new first-row badge stays blank until its repaint, spec 2.78)
        const kids = e.box.childNodes;
        if (kids.length === els.length && els.every((el, i) => sameTree(el, kids[i], 0))) return false;
        while (e.box.firstChild) e.box.removeChild(e.box.firstChild);
        for (const el of els) e.box.appendChild(el);
        return true;
    }

    // the host is still in this row. The game can replace the label container, or the list item around it;
    // the old one then sits in a detached part of the page that still has parents of its own, and a box left
    // there never shows (S18 B4: the first visible row lost its badge)
    function hostInRow(rowEl, host) {
        for (let n = host, i = 0; n && i < HOST_STEPS; n = n.parentNode, i++) {
            if (n === rowEl) return true;
        }
        return false;
    }

    function lookRow(rowEl) {
        let e = rows.get(rowEl);
        const ctx = source.contextOf(rowEl);
        if (!ctx) return clearRow(rowEl, e);
        const ctxKey = e !== undefined && e.ctx === ctx ? e.ctxKey : source.keyOf(ctx);
        const screen = source.screenOf(ctxKey);
        if (!screen) return clearRow(rowEl, e);
        if (e === undefined || !e.host || !hostInRow(rowEl, e.host)) {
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
        let changed = false;
        if (e.ctxKey !== ctxKey || e.ident !== ident || e.gen !== generation) {
            e.ctx = ctx;
            e.ctxKey = ctxKey;
            e.screen = screen;
            e.ident = ident;
            e.gen = generation;
            changed = work(e);
        }
        e.ctx = ctx;
        if (e.box.childNodes.length) {
            if (e.box.parentNode !== e.host) {
                e.host.appendChild(e.box);
                changed = true;
            }
            if (changed) queueRepaint(e.box);
        } else if (e.box.parentNode) {
            e.box.parentNode.removeChild(e.box);
        }
    }

    function report() {
        const window = env.now() - stats.since;
        env.report('BEAST', 'timing', `window=${window.toFixed(0)} passes=${stats.passes} passMs=${stats.passMs.toFixed(3)}`
            + ` passMax=${stats.passMax.toFixed(3)} scans=${stats.scans} scanMs=${stats.scanMs.toFixed(3)} scanMax=${stats.scanMax.toFixed(3)}`
            + ` calls=${stats.calls} callMs=${stats.callMs.toFixed(3)}`
            + ` reattach=${stats.reattach} reattachMs=${env.timeReattach ? stats.reattachMs.toFixed(3) : '-1'}`
            + ` repaints=${stats.repaints} repaintMs=${stats.repaintMs.toFixed(3)}`);
        Object.assign(stats, { since: env.now(), passes: 0, passMs: 0, passMax: 0, scans: 0, scanMs: 0, scanMax: 0, calls: 0, callMs: 0,
            reattach: 0, reattachMs: 0, repaints: 0, repaintMs: 0 });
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
            // over the budget, the rest wait for the next pass (5.4b)
            if (env.now() - t >= PASS_BUDGET_MS) {
                dirty.add(rowEl);
                continue;
            }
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
        scanSoon = false;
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
        rowsSeen = list.length;
        for (let i = 0; i < list.length; i++) {
            // over the budget, the rest wait for the next pass (5.4b)
            if (env.now() - t >= PASS_BUDGET_MS) {
                dirty.add(list[i]);
                continue;
            }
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
        const since = t - lastScan;
        if (since >= SCAN_MS || (scanSoon && since >= SCAN_SOON_MS && t - lastPass >= PASS_MS)) scan();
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
        _repaintsQueued: () => repaintQueue.length,
    };
}
