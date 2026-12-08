// BEAST's row-badge helper, the logic (spec 4.7; phase 1 plan step 8; phase 2 plan step 7). rows.js wires it to
// the game's preact and to BEAST's data layer; this file takes everything it uses from `env`, so Node can test it.
// Ported from PZ2QoL badges.js at 4b1a3b4 (Mike's Studios and contributors; credited in ACKNOWLEDGMENTS.md, spec decision 7d).
//
// The game's Repeater recycles its rows, and preact drops foreign children whenever it re-renders one.
// The Market updates its rows' components about 250 times a game frame (spec 2.75), and preact calls
// options.afterUpdate after every update. So the helper keeps two paths apart:
//  - afterUpdate, attach only: for an updated component inside a row, put BEAST's boxes back if preact
//    dropped them, and the row's classes. No data reads, no mod code: a few DOM property reads. An update
//    outside any row (a list re-sorted or paged, a menu) searches nothing: it asks for a scan within
//    SCAN_SOON_MS. While the last scan found no rows, the hook returns at once. S18 D1: searching each updated
//    component's subtree for rows cost 7-11 ms per Storage sort, inside the game's re-render, and 0.25-1.65 ms
//    a game frame on the franchise screens, where there are no rows;
//  - a pass, at most once every PASS_MS (the page draws at its own rate, often faster than the game,
//    spec 2.76), over the rows that updated since the last one: each row's identity worked out once for all
//    mods, and a mod's render() and rowClass() called only when the row's animal changed;
//  - a scan of the whole page every SCAN_MS, for rows mounted without an update, and to work every row
//    out again every REWORK_MS (ages and other values outside the identity);
//  - refresh(mod): every row worked out again at the next scan, within SCAN_SOON_MS, for a badge that
//    depends on more than its own row (a page-wide best, a setting; Gene Lens 0.2, S21 build 2.1).
// S17 (runbook 8.4): a page-wide row search and five identity reads on every pass cost 0.35-0.83 ms a
// game frame on Trading and Storage; hence passes over updated rows only, and the scan twice a second.
//
// Where the row's data comes from is the source (plan 3.6). Phase 2 (step 7): the data layer's (dataSource;
// data.js, step 5). A row element knows only its slot (its context, `…/list/animal_<slot>`), and step 6's
// survey found the row's `id` is that slot too, so after a sort a recycled row would keep the last animal's
// badges. The data layer keys each slot's row by the animal's values; that key is the row's identity, so a
// row whose slot now holds another animal is worked out again, and a row the data layer hasn't read yet shows
// nothing. screenSource (phase 1: values read on screen, the `id` taken as the animal's) stays for tests.
//
// Places (plan 10.1, D1: A and B as one mechanism). A badge goes in a place: an anchor in the row and a
// position there (`start`, `end`, `before`, `after`). BEAST names places from step 6's survey (PLACES); a mod
// may give its own anchor instead, `{ anchor: '<selector in the row>', at }`. Each row has one box per place,
// and every mod's element for that place goes inside it in a stated order (order, then mod name), so several
// mods share a place without overlap. A place missing in a row is skipped, and reported once.
// Row classes (D1 C): a badge's rowClass(row) returns classes BEAST keeps on the row element through the
// game's redraws (a dimmed or highlighted row); each must start with the mod's name and "_".
//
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
// a pass or scan judges the next row by the slowest of the last ROW_WINDOW rows (phase 4 plan 5a c)
export const ROW_WINDOW = 4;
export const MAX_ERRORS = 3;        // a mod's badge is switched off after this many errors
export const SAME_DEPTH = 8;        // levels compared when a rebuilt badge may equal the one on the row
export const MISS_SCANS = 2;        // scans in a row with no row matching a complete data layer list before it is told
// the late repaint (spec 2.78): at 2 s and 5 s it drew the text in game, at 0.3 s and 1 s it didn't
export const REPAINT_MS = [2500, 5000];
export const REPAINT_HOLD_MS = 100;
export const REPAINT_SLACK_MS = 50;   // repaints due this close together go in one overlay
export const REPAINT_MAX = 400;       // queued repaints kept at most (the newest)
export const REPAINT_CLASS = 'BEAST_repaint';
// how the repaint is made (S24 10.8 e; X21): the overlay (today's), the row's opacity at 0.99 for REPAINT_HOLD_MS, or
// none. Set from BEAST Console: (await game('beast/rows.js')).setRepaint('off'). S25: a class on the row didn't draw a
// first row's missing text through two pokes, so it was dropped; opacity is not yet shown to draw it
export const REPAINT_METHODS = ['overlay', 'opacity', 'off'];
export const REPAINT_STYLE = 'display:flex;position:absolute;z-index:9000;pointer-events:none;'
    + 'background-color:rgba(0,0,0,0.02);';
// a row's identity: its animal's id (the game's selection events use it), else these values
export const ID_FIELD = 'id';
export const DEFAULT_IDENTITY = ['name', 'species', 'auctionPrice', 'auctionIsConservationCredits'];
export const DEFAULT_IDENTITY_AT = [[['genetics', 'longevity'], 'value']];

// The named places (step 6 survey 3.6). Both screens draw rows with one component; each column is a
// `.MarketAnimalListItem_container` (position: relative) with its column's class. The price column is the
// buy button: no place covers it. The genes' four columns wait until it's known which gene each one is.
export const DEFAULT_PLACE = 'name-end';
export const PLACES = {
    'name-end': { anchor: HOST_SELECTOR, at: 'end' },                       // the name column's right end (phase 1)
    portrait: { anchor: '.MarketAnimalListItem_portrait', at: 'end' },     // over the animal's picture
    gender: { anchor: '.MarketAnimalListItem_container.gender', at: 'end' },
    maturity: { anchor: '.MarketAnimalListItem_container.maturity', at: 'end' },
    ratings: { anchor: '.MarketAnimalListItem_container.ratings', at: 'end' },
    appeal: { anchor: '.MarketAnimalListItem_container.appeal', at: 'end' },
    time: { anchor: '.MarketAnimalListItem_container.time', at: 'end' },    // Trading only
    location: { anchor: '.MarketAnimalListItem_container.location', at: 'end' },        // Storage only
    'storage-tag': { anchor: '.MarketAnimalListItem_container.storageTag', at: 'end' }, // Storage only
};
export const AT = ['start', 'end', 'before', 'after'];
export const PLACE_CLASS = 'BEAST_at_';     // a named place's box: BOX_CLASS and PLACE_CLASS + its name; a mod's
export const OWN_PLACE = 'own';             // own anchor's: PLACE_CLASS + OWN_PLACE

const MARKET_KEY = 'hubAnimalsData/animalMarketData/list/';
const STORAGE_KEY = 'hubAnimalsData/animalStorageData/list/';

// the row on screen: its context from preact's component, its values from the DataStore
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

// the row as BEAST's data layer read it (step 5): the element's slot, looked up in the data layer's rows. The
// identity is the data layer's key (the animal's values) and the mods' identity fields; null while the slot
// hasn't been read (then the row shows nothing). get() and getAt() take the data layer's value when it read the
// field, else read the DataStore directly. data: { subscribe(screen, fields, fn, mod), rowAt(screen, ctxKey) }
export function dataSource(data, getValue) {
    const screen = screenSource(getValue);
    return {
        name: 'data',
        contextOf: screen.contextOf,
        keyOf: screen.keyOf,
        screenOf: screen.screenOf,
        get: screen.get,
        record: (screenName, ctxKey) => data.rowAt(screenName, ctxKey),
        identity(ctx, ctxKey, screenName, extra) {
            const r = data.rowAt(screenName, ctxKey);
            if (!r) return null;
            let s = `${r.key}|`;
            for (const f of extra) s += `${String(f in r.values ? r.values[f] : screen.get(ctx, f))}|`;
            return s;
        },
        // the helper's fields for a screen, and a call when the data layer's rows change; returns an unsubscribe
        watch(screenName, fields, onChange) {
            return data.subscribe(screenName, fields, onChange, 'BEAST');
        },
        // the scan's word on whether a screen has rows on screen: a list not shown isn't re-read (plan 12.3 d)
        shown(screenName, isShown) {
            if (typeof data.shown === 'function') data.shown(screenName, isShown);
        },
        // the data layer's list: complete or not, its rows, and one row's slot (the miss guard, Kitten on #34)
        health(screenName) {
            if (typeof data.rows !== 'function') return null;
            const r = data.rows(screenName);
            const first = r.rows.length ? r.rows[0].context : null;
            return { complete: r.complete, rows: r.rows.length, sample: Array.isArray(first) ? first.join('/') : String(first) };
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
    const told = new Set();                // problems reported once (a missing place, a class without the mod's name)
    const watched = new Map();             // screen -> { want: the fields the data source was given, off: its unsubscribe }
    const missed = new Map();              // screen -> scans in a row where no row on screen matched the data layer
    const shownLast = new Map();           // screen -> whether the last scan looked at rows of it (tellShown)
    let generation = 0;
    let installed = false;
    let lastPass = -Infinity;
    let lastScan = -Infinity;
    let lastRework = 0;
    let dirty = new Set();                 // rows whose components updated since the last pass
    let rowsSeen = 0;                      // rows the last scan found
    let scanSoon = false;                  // a component outside any row updated, or the data changed, since the last scan
    let repaintQueue = [];                 // { due, box }: boxes to repaint (spec 2.78)
    let repaintTimer = null;
    let seen = null;                       // what the last lookRow saw of its row (lookTimed)
    // the last ROW_WINDOW rows' times: a pass or scan stops before a row that would pass PASS_BUDGET_MS, judged by
    // the slowest of them (phase 4 plan 5a c: judged by the last row alone, a row slower than the one before it took
    // passes to 2.9 ms, S23 4c), but looks at one row at least (plan 12.3 a; Old Man on #46)
    const recentLooks = [];
    let looking = 'pass';                  // what lookRow runs inside: 'pass' or 'scan' (its put-backs are counted apart)
    let repaintMethod = 'overlay';         // REPAINT_METHODS (S24 10.8 e)
    let hubOpen = true;                    // Lua's hub-open / hub-close (phase 4 plan 5a a): closed, no pass or scan
    const fresh = () => ({ since: env.now(), passes: 0, passMs: 0, passMax: 0, scans: 0, scanMs: 0, scanMax: 0, queryMs: 0,
        queryMax: 0, rowMax: 0, rowMod: '-', calls: 0, callMs: 0, reattach: 0, reattachMs: 0, repaints: 0, repaintMs: 0,
        refreshes: 0, refreshMod: '-', putBackMs: 0, putBackMax: 0, scanPutBacks: 0, passPutBacks: 0, rowParts: '' });
    const stats = fresh();

    function noteLook(ms) {
        recentLooks.push(ms);
        if (recentLooks.length > ROW_WINDOW) recentLooks.shift();
    }

    function lookEstimate() {
        let m = 0;
        for (const v of recentLooks) if (v > m) m = v;
        return m;
    }

    function key(b) {
        return `${b.mod}/${b.id}`;
    }

    function tellOnce(id, mod, text) {
        if (told.has(id)) return;
        told.add(id);
        env.report(mod, 'fail', text);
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
    // Queued when a box's badges change or it moves to a new host, never for the afterUpdate hook's put-back: that
    // one happens inside the game's own redraw, so no frame is drawn without the box. S21: a `before` badge's
    // put-backs (about 11 a game frame) flooded REPAINT_MAX and evicted every mod's repaint (Kitten on #43); S23:
    // deduped, they repainted every 2.5 s, and each overlay cost the game a 50-60 ms frame. A hook put-back draws
    // right without one (S21 B, S23b). A box the scan or a pass puts back (lookRow) still queues its pair: a frame
    // was drawn without it, so it is a change on screen (Kitten on #48)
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

    // the box's row: the list item around it, else the box's parent
    function rowAround(box) {
        const cls = ROW_SELECTOR.slice(1);
        for (let n = box.parentNode, i = 0; n && i < HOST_STEPS + 4; n = n.parentNode, i++) {
            if (n.classList && n.classList.contains(cls)) return n;
        }
        return box.parentNode;
    }

    // X21's opacity method on each due box's row (S24 10.6: no frame of 50 ms or more). The row's own inline opacity
    // is put back after the last poke still holding it, so overlapping pokes keep the first value (Kitten on #58)
    const poked = new Map();               // row -> { was: its inline opacity before the first poke, n: pokes held }
    function pokeRows(boxes) {
        const rowsDue = new Set();
        for (const box of boxes) {
            if (!box.childNodes.length || !inPage(box)) continue;
            const r = rowAround(box);
            if (r) rowsDue.add(r);
        }
        if (!rowsDue.size) return;
        for (const r of rowsDue) {
            const p = poked.get(r) || { was: r.style.opacity, n: 0 };
            p.n += 1;
            poked.set(r, p);
            r.style.opacity = '0.99';
        }
        env.setTimeout(() => {
            for (const r of rowsDue) {
                const p = poked.get(r);
                if (!p || --p.n > 0) continue;
                poked.delete(r);
                r.style.opacity = p.was;
            }
        }, REPAINT_HOLD_MS);
        stats.repaints += 1;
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
        if (repaintMethod !== 'overlay') {
            try {
                if (repaintMethod !== 'off') pokeRows(boxes);
            } catch (err) {
                env.report('BEAST', 'fail', `row badges repaint (${repaintMethod}): ${String((err && err.message) || err)}`);
            }
            stats.repaintMs += env.now() - t;
            armRepaint();
            return;
        }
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

    // ----- places -----
    // a place's key: a named place's name, or an own anchor's selector and position
    function placeKey(place) {
        return typeof place === 'string' ? place : `${place.anchor}|${place.at}`;
    }

    function placeOf(place) {
        return typeof place === 'string' ? PLACES[place] : place;
    }

    // the box sits where its place says: at the anchor's end (its parent is enough: phase 1's proven place), first
    // in the anchor, or right before or after it. A position, not only a parent, so a sibling the game inserts
    // can't push the box out of place (Lilith on #37)
    function inPlace(b) {
        const a = b.anchor;
        if (b.at === 'end') return b.box.parentNode === a;
        if (b.at === 'start') return b.box.parentNode === a && a.firstChild === b.box;
        if (b.at === 'before') return !!a.parentNode && b.box.parentNode === a.parentNode && b.box.nextSibling === a;
        return !!a.parentNode && b.box.parentNode === a.parentNode && a.nextSibling === b.box;
    }

    function putBox(b) {
        const a = b.anchor;
        if (b.at === 'end') a.appendChild(b.box);
        else if (b.at === 'start') a.insertBefore(b.box, a.firstChild || null);
        else if (a.parentNode && b.at === 'before') a.parentNode.insertBefore(b.box, a);
        else if (a.parentNode) a.parentNode.insertBefore(b.box, a.nextSibling || null);
    }

    function dropBox(b) {
        if (b.box.parentNode) b.box.parentNode.removeChild(b.box);
    }

    function keepClasses(rowEl, e) {
        for (const c of e.classes) if (!rowEl.classList.contains(c)) rowEl.classList.add(c);
    }

    // S25: the hook cost 76-127 ms per 10 s on Trading, inside the game's own redraws (a click's frame): a row has
    // many components, and each one's update checked every box and class of the row through the page engine. Now an
    // update only notes its row, and each noted row is checked once, in a microtask after the game's render and
    // before the frame is drawn, so a dropped box is still back in the same frame. Without queueMicrotask (Node
    // tests), each update checks at once, as before
    const pendingRows = new Set();
    let flushQueued = false;

    function reattach(component) {
        if (!component) return;
        const rowEl = rowOf(component);
        if (rowEl === null) {
            // a list re-sorted or paged, or any other component: the next pass scans (SCAN_SOON_MS)
            scanSoon = true;
            return;
        }
        dirty.add(rowEl);
        if (!rows.has(rowEl)) return;
        if (typeof env.queueMicrotask !== 'function') {
            checkRow(rowEl);
            return;
        }
        pendingRows.add(rowEl);
        if (flushQueued) return;
        flushQueued = true;
        env.queueMicrotask(flushRows);
    }

    function flushRows() {
        flushQueued = false;
        const t = env.timeReattach ? env.now() : 0;
        for (const rowEl of pendingRows) {
            try {
                checkRow(rowEl);
            } catch (e) {
                // the scan puts boxes back too
            }
        }
        pendingRows.clear();
        if (env.timeReattach) stats.reattachMs += env.now() - t;
    }

    // a row's boxes back in place and its classes kept
    function checkRow(rowEl) {
        const e = rows.get(rowEl);
        if (e === undefined) return;
        for (const b of e.boxes.values()) {
            if (!b.anchor || !b.box.childNodes.length || inPlace(b)) continue;
            // the put-back is timed in every build, around putBox only: about 11 clock reads a game frame with a
            // `before` badge, none with `end` (TIME_REATTACH times the whole hook; plan 12.3 c, Kitten on #46)
            const tPut = env.now();
            putBox(b);
            const msPut = env.now() - tPut;
            stats.putBackMs += msPut;
            if (msPut > stats.putBackMax) stats.putBackMax = msPut;
            stats.reattach += 1;
        }
        if (e.classes.size) keepClasses(rowEl, e);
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
            for (const b of e.boxes.values()) dropBox(b);
            for (const c of e.classes) rowEl.classList.remove(c);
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
        const r = typeof source.record === 'function' ? source.record(screen, ctxKey) : null;
        const values = r ? r.values : {};
        return {
            screen,
            key: r ? r.key : ctxKey,
            slot: ctxKey,
            context: ctx,
            values,
            get: prop => (prop in values ? values[prop] : source.get(ctx, prop)),
            getAt: (path, prop) => {
                const f = `${path.join('/')}/${prop}`;
                return f in values ? values[f] : source.get(ctx.concat(path), prop);
            },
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

    function call(b, fn, row, what) {
        try {
            return fn(row);
        } catch (err) {
            b.errors += 1;
            if (b.errors === 1) env.report(b.mod, 'fail', `badge ${b.id}${what === 'render' ? '' : ` ${what}`}: ${String((err && err.message) || err)}`);
            if (b.errors >= MAX_ERRORS) {
                b.off = true;
                env.report(b.mod, 'fail', `badge ${b.id} switched off after ${MAX_ERRORS} errors`);
            }
            return null;
        }
    }

    // a mod's classes for the row: its own only (MOD_), told once otherwise
    function classesOf(b, v) {
        const list = v == null || v === false ? [] : Array.isArray(v) ? v : String(v).split(/\s+/);
        const out = [];
        for (const c of list) {
            if (typeof c !== 'string' || c === '') continue;
            if (!c.startsWith(`${b.mod}_`)) {
                tellOnce(`class:${b.mod}/${b.id}`, b.mod, `badge ${b.id}: row class "${c}" ignored: a row class must start with "${b.mod}_"`);
                continue;
            }
            out.push(c);
        }
        return out;
    }

    // every mod's badges and classes for the row; true when a box's content changed. slow: the row's slowest mod
    function work(rowEl, e, slow) {
        const row = rowView(e.ctx, e.ctxKey, e.screen);
        const byPlace = new Map();          // place key -> { place, els }
        const classes = new Set();
        for (const b of badges) {
            if (b.off || !b.screens.has(e.screen)) continue;
            const t = env.now();
            if (b.render) {
                const el = call(b, b.render, row, 'render') || null;
                if (el) {
                    const k = b.placeKey;
                    if (!byPlace.has(k)) byPlace.set(k, { place: b.place, els: [] });
                    byPlace.get(k).els.push(el);
                }
            }
            if (b.rowClass && !b.off) for (const c of classesOf(b, call(b, b.rowClass, row, 'rowClass'))) classes.add(c);
            const ms = env.now() - t;
            stats.calls += 1;
            stats.callMs += ms;
            if (ms > slow.ms) {
                slow.ms = ms;
                slow.mod = b.mod;
            }
        }
        // the row's classes: what the mods return now, nothing else of theirs
        for (const c of e.classes) if (!classes.has(c)) rowEl.classList.remove(c);
        e.classes = classes;
        keepClasses(rowEl, e);
        let changed = false;
        for (const [k, b] of e.boxes) {
            if (byPlace.has(k)) continue;
            if (b.box.childNodes.length) {
                while (b.box.firstChild) b.box.removeChild(b.box.firstChild);
                dropBox(b);
            }
        }
        for (const [k, p] of byPlace) {
            let b = e.boxes.get(k);
            if (b === undefined) {
                const box = env.document.createElement('div');
                box.className = k === DEFAULT_PLACE ? BOX_CLASS
                    : `${BOX_CLASS} ${PLACE_CLASS}${typeof p.place === 'string' ? p.place : OWN_PLACE}`;
                const where = placeOf(p.place);
                b = { key: k, selector: where.anchor, at: where.at, anchor: null, box };
                e.boxes.set(k, b);
            }
            // the same badges as on the row (the 10 s rework, mostly): keep the elements there, so nothing changes
            // on screen and nothing needs repainting (a new first-row badge stays blank until its repaint, 2.78)
            const kids = b.box.childNodes;
            if (kids.length === p.els.length && p.els.every((el, i) => sameTree(el, kids[i], 0))) continue;
            while (b.box.firstChild) b.box.removeChild(b.box.firstChild);
            for (const el of p.els) b.box.appendChild(el);
            b.dirty = true;
            changed = true;
        }
        return changed;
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

    // the row's place anchors, found again when the game replaced them; a place missing in the row is skipped,
    // told once for each place and screen
    function findAnchors(rowEl, e) {
        for (const b of e.boxes.values()) {
            if (b.anchor && hostInRow(rowEl, b.anchor)) continue;
            b.anchor = rowEl.querySelector(b.selector) || null;
            if (!b.anchor && b.box.childNodes.length) {
                const mods = badges.filter(x => x.placeKey === b.key && x.screens.has(e.screen)).map(x => x.mod);
                tellOnce(`place:${b.key}:${e.screen}`, mods[0] || 'BEAST', `row badges: place "${b.key}" not found in a ${e.screen} row; `
                    + `skipped there (${[...new Set(mods)].join(', ')})`);
            }
        }
    }

    function lookRow(rowEl, slow) {
        let e = rows.get(rowEl);
        const ctx = source.contextOf(rowEl);
        if (!ctx) return clearRow(rowEl, e);
        const ctxKey = e !== undefined && e.ctx === ctx ? e.ctxKey : source.keyOf(ctx);
        const screen = source.screenOf(ctxKey);
        if (!screen) return clearRow(rowEl, e);
        seen = { screen, ctxKey, hit: false };
        if (e === undefined) {
            e = { boxes: new Map(), classes: new Set(), ctx: null, ctxKey: '', screen: null, ident: null, gen: -1 };
            rows.set(rowEl, e);
        }
        const tIdent = env.now();
        const ident = typeof source.identity === 'function' ? source.identity(ctx, ctxKey, screen, extraIdentity) : identityOf(ctx);
        slow.identMs = env.now() - tIdent;
        // the element's slot is stored before the unread-slot return below: an element moved to another slot
        // while that slot is unread would otherwise keep the old slot's key, and show that slot's animal once
        // it is read (Old Man on #37)
        const moved = e.ctxKey !== ctxKey;
        e.ctx = ctx;
        e.ctxKey = ctxKey;
        e.screen = screen;
        seen.hit = ident !== null;
        if (ident === null) {
            // the data layer hasn't read this slot (a new epoch): show nothing rather than the last animal's badges
            if (e.ident !== null) {
                for (const b of e.boxes.values()) {
                    while (b.box.firstChild) b.box.removeChild(b.box.firstChild);
                    dropBox(b);
                }
                for (const c of e.classes) rowEl.classList.remove(c);
                e.classes = new Set();
                e.ident = null;
            }
            return;
        }
        if (moved || e.ident !== ident || e.gen !== generation) {
            e.ident = ident;
            e.gen = generation;
            const tWork = env.now();
            work(rowEl, e, slow);
            slow.workMs = env.now() - tWork;
        }
        const tPlace = env.now();
        findAnchors(rowEl, e);
        for (const b of e.boxes.values()) {
            if (!b.box.childNodes.length) {
                dropBox(b);
                b.dirty = false;
                continue;
            }
            if (!b.anchor) continue;
            if (!inPlace(b)) {
                // a box whose badges didn't change this time, out of its place: a put-back (a new or changed box is
                // placed, not put back). Each queues a repaint pair; counted apart from the hook's put-backs (phase 4
                // plan 5a g, Kitten on #48): a box that missed the hook would be put back every scan, a 50-60 ms
                // frame each, and show here
                if (!b.dirty) {
                    if (looking === 'scan') stats.scanPutBacks += 1;
                    else stats.passPutBacks += 1;
                }
                putBox(b);
                b.dirty = true;
            }
            if (b.dirty) queueRepaint(b.box);
            b.dirty = false;
        }
        slow.placeMs = env.now() - tPlace;
    }

    // one row, timed: the slowest row of the window and the mod slowest in it go into the timing line (S18 9.10 b).
    // Returns what lookRow saw of it ({ screen, ctxKey, hit }), or null
    function lookTimed(rowEl) {
        const t = env.now();
        const slow = { ms: 0, mod: '-', identMs: 0, workMs: 0, placeMs: 0 };
        seen = null;
        lookRow(rowEl, slow);
        const ms = env.now() - t;
        noteLook(ms);
        if (ms > stats.rowMax) {
            stats.rowMax = ms;
            // the slowest badge's name when its time is at least half the row's; otherwise BEAST, whose own row work
            // (or a stall: GC, a layout flush) took the time. S21's 16 ms row read `-` (plan 12.3 c; Kitten on #43)
            stats.rowMod = slow.mod !== '-' && slow.ms * 2 >= ms ? slow.mod : 'BEAST';
            // the slowest row split (S24 10.8 c): the data layer's identity, the mods' work with the slowest mod's
            // call, finding the anchors and placing the boxes; the rest is lookRow's own
            stats.rowParts = `ms=${ms.toFixed(3)} screen=${seen ? seen.screen : '-'} identMs=${slow.identMs.toFixed(3)}`
                + ` workMs=${slow.workMs.toFixed(3)} modMs=${slow.ms.toFixed(3)} mod=${slow.mod} placeMs=${slow.placeMs.toFixed(3)}`
                + ` looking=${looking}`;
        }
        return seen;
    }

    // after a scan: a screen whose rows on screen all missed the data layer, while its list is complete with rows,
    // for MISS_SCANS scans in a row, is told once with both keys. An unread epoch is a passing miss; a key shape
    // that never matches would hide every badge silently (Kitten on #34)
    function checkMisses(tally) {
        for (const [screen, n] of tally) {
            if (n.hits > 0) {
                missed.set(screen, 0);
                continue;
            }
            const h = typeof source.health === 'function' ? source.health(screen) : null;
            if (!h || !h.complete || !h.rows) {
                missed.set(screen, 0);
                continue;
            }
            const c = (missed.get(screen) || 0) + 1;
            missed.set(screen, c);
            if (c >= MISS_SCANS) {
                tellOnce(`miss:${screen}`, 'BEAST', `row badges: no ${screen} row on screen matched the data layer's ${h.rows} rows in ${c} scans `
                    + `(a row's slot "${n.ctxKey}", the data layer's first "${h.sample}"); badges stay hidden there`);
            }
        }
    }

    function report() {
        const window = env.now() - stats.since;
        env.report('BEAST', 'timing', `window=${window.toFixed(0)} passes=${stats.passes} passMs=${stats.passMs.toFixed(3)}`
            + ` passMax=${stats.passMax.toFixed(3)} scans=${stats.scans} scanMs=${stats.scanMs.toFixed(3)} scanMax=${stats.scanMax.toFixed(3)}`
            + ` queryMs=${stats.queryMs.toFixed(3)} queryMax=${stats.queryMax.toFixed(3)} rowMax=${stats.rowMax.toFixed(3)} rowMod=${stats.rowMod}`
            + ` calls=${stats.calls} callMs=${stats.callMs.toFixed(3)}`
            + ` reattach=${stats.reattach} reattachMs=${env.timeReattach ? stats.reattachMs.toFixed(3) : '-1'}`
            + ` repaints=${stats.repaints} repaintMs=${stats.repaintMs.toFixed(3)}`
            + ` refreshes=${stats.refreshes} refreshMod=${stats.refreshMod}`
            + ` putBackMs=${stats.putBackMs.toFixed(3)} putBackMax=${stats.putBackMax.toFixed(3)}`
            + ` scanPutBacks=${stats.scanPutBacks} passPutBacks=${stats.passPutBacks}`);
        // on a line of its own: the timing line is near the 400-character field limit (S24 10.8 c, d)
        if (stats.rowParts) env.report('BEAST', 'rowtiming', `slowest row ${stats.rowParts}`);
        Object.assign(stats, fresh());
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
        looking = 'pass';
        const list = dirty;
        dirty = new Set();
        let failed = false;
        let looked = 0;
        for (const rowEl of list) {
            // over the budget, the rest wait for the next pass (5.4b): judged before the row, by the slowest of the
            // last ROW_WINDOW rows' times (5a c)
            if (looked > 0 && env.now() - t + lookEstimate() > PASS_BUDGET_MS) {
                dirty.add(rowEl);
                continue;
            }
            // one row that throws doesn't drop the rest of the pass (review B)
            try {
                looked += 1;
                if (rowEl.parentNode) lookTimed(rowEl);
            } catch (err) {
                if (!failed) env.report('BEAST', 'fail', `row badges: ${String((err && err.message) || err)}`);
                failed = true;
            }
        }
        timed(t, false);
    }

    // every row on the page; the page query timed apart from the rows (S18 runbook 9.10 b: 17.6 ms once)
    function scan() {
        const t = env.now();
        if (t - lastRework >= REWORK_MS) {
            lastRework = t;
            generation += 1;
        }
        lastScan = t;
        lastPass = t;
        looking = 'scan';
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
        const tRows = env.now();
        const q = tRows - t;
        stats.queryMs += q;
        if (q > stats.queryMax) stats.queryMax = q;
        rowsSeen = list.length;
        const tally = new Map();           // screen -> { hits, ctxKey }: rows looked at and found in the data layer
        for (let i = 0; i < list.length; i++) {
            // over the budget, the rest wait for the next pass (5.4b). The budget is the rows', counted after the
            // page query: a slow query would otherwise leave every row to the passes, and the miss guard blind
            // on the big lists it is for (Lilith on #37)
            if (i > 0 && env.now() - tRows + lookEstimate() > PASS_BUDGET_MS) {
                dirty.add(list[i]);
                continue;
            }
            try {
                const r = lookTimed(list[i]);
                if (r) {
                    const n = tally.get(r.screen) || { hits: 0, ctxKey: r.ctxKey };
                    if (r.hit) n.hits += 1;
                    tally.set(r.screen, n);
                }
            } catch (err) {
                fail(err);
            }
        }
        checkMisses(tally);
        tellShown(tally);
        timed(t, true);
    }

    // after a scan: each watched screen shown or not (rows of it looked at), told to the source on a change only
    function tellShown(tally) {
        if (typeof source.shown !== 'function') return;
        for (const screen of watched.keys()) {
            const isShown = tally.has(screen);
            if (shownLast.get(screen) === isShown) continue;
            shownLast.set(screen, isShown);
            try {
                source.shown(screen, isShown);
            } catch (err) {
                env.report('BEAST', 'fail', `row badges: the data layer (shown): ${String((err && err.message) || err)}`);
            }
        }
    }

    // Lua's hub-open (true) and hub-close (false), through beast.js (phase 4 plan 5a a): the hub page stays loaded,
    // rows and all, while the player is in a park, so its scans would go on there. Open again, a scan comes soon
    function gate(open) {
        const next = open !== false;
        if (next === hubOpen) return;
        hubOpen = next;
        if (hubOpen) scanSoon = true;
    }

    function maybePass() {
        if (!hubOpen) return;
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
        // in case animation frames stall (a hidden page); closed by the hub gate too (S24 10.8 a)
        env.setInterval(() => {
            if (hubOpen && env.now() - lastScan >= SCAN_MS) scan();
        }, SCAN_MS);
    }

    function unwatch(w) {
        if (typeof w.off !== 'function') return;
        try {
            w.off();
        } catch (err) { /* the old source's */ }
    }

    // the data source: the helper's fields for each screen its badges use; any change of the data layer's rows
    // (a new epoch, a read complete, values changed) brings the next scan forward
    function watch() {
        if (typeof source.watch !== 'function') return;
        const fields = [...extraIdentity, ...new Set(badges.flatMap(b => b.fields))];
        for (const screen of ['market', 'storage']) {
            if (!badges.some(b => b.screens.has(screen))) continue;
            const want = fields.join('\n');
            const w = watched.get(screen);
            if (w && w.want === want) continue;
            // one subscription a screen: the old one goes before the new one comes (Kitten on #34)
            if (w) unwatch(w);
            let off = null;
            try {
                off = source.watch(screen, fields, () => {
                    scanSoon = true;
                });
            } catch (err) {
                env.report('BEAST', 'fail', `row badges: the data layer: ${String((err && err.message) || err)}`);
            }
            watched.set(screen, { want, off });
        }
    }

    // spec 4.7, v2 (plan 5a): { mod, id, screens: ['market', 'storage'], order, place, identity: [field],
    // fields: [field], render(row) -> Element|null, rowClass(row) -> 'Mod_class' | [..] | null }. A v1 badge
    // (no place) goes to 'name-end', as before
    function addRowBadge(spec) {
        const ok = spec && typeof spec.mod === 'string' && typeof spec.id === 'string'
            && (typeof spec.render === 'function' || typeof spec.rowClass === 'function')
            && Array.isArray(spec.screens) && spec.screens.every(s => s === 'market' || s === 'storage');
        if (!ok) {
            env.report(spec && typeof spec.mod === 'string' ? spec.mod : '?', 'fail',
                'addRowBadge needs { mod, id, screens: ["market"|"storage"], render(row) or rowClass(row) }');
            return false;
        }
        let place = spec.place === undefined ? DEFAULT_PLACE : spec.place;
        if (typeof place === 'string' ? !PLACES[place]
            : !(place && typeof place.anchor === 'string' && place.anchor !== '' && AT.includes(place.at))) {
            env.report(spec.mod, 'fail', `badge ${spec.id}: place must be one of ${Object.keys(PLACES).join(', ')}, `
                + `or { anchor: '<selector>', at: ${AT.map(a => `'${a}'`).join(' | ')} }`);
            return false;
        }
        if (typeof place !== 'string') place = { anchor: place.anchor, at: place.at };
        const b = { mod: spec.mod, id: spec.id, screens: new Set(spec.screens), order: Number(spec.order) || 0, place,
            placeKey: placeKey(place), render: typeof spec.render === 'function' ? spec.render : null,
            rowClass: typeof spec.rowClass === 'function' ? spec.rowClass : null,
            fields: (Array.isArray(spec.fields) ? spec.fields : []).filter(f => typeof f === 'string' && f !== ''), errors: 0, off: false };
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
        watch();
        install();
        return true;
    }

    // a mod's render() and rowClass() called again on every row at the next scan, for a badge that depends on
    // more than its row: a page-wide best, a setting. Every mod's badges are worked out again (one generation);
    // a rebuild equal to the badge on the row keeps that element, so nothing else changes on screen. Counted on
    // the timing line with the last mod that asked, so refresh churn shows apart from a costly scan (Kitten on #42)
    function refresh(mod) {
        if (!badges.some(b => b.mod === mod)) {
            tellOnce(`refresh:${String(mod)}`, String(mod || '?'), 'refreshRowBadges: this mod has no row badge');
            return false;
        }
        generation += 1;
        scanSoon = true;
        stats.refreshes += 1;
        stats.refreshMod = String(mod).replace(/\s/g, '_');
        return true;
    }

    return {
        addRowBadge,
        refresh,
        setRowSource(s) {
            for (const w of watched.values()) unwatch(w);
            source = s;
            watched.clear();
            missed.clear();
            shownLast.clear();
            watch();
            generation += 1;
        },
        rowSource: () => source,
        gate,
        hubOpen: () => hubOpen,
        stats: () => ({ ...stats }),
        identityFields: () => [...identity],
        places: () => Object.keys(PLACES),
        // for tests
        _pass: pass,
        _scan: scan,
        _maybePass: maybePass,
        _afterUpdate: c => env.options.afterUpdate(c),
        _repaintsQueued: () => repaintQueue.length,
        // S25 (S24 10.8 e): the repaint's method; an unknown one is refused. Returns the method now
        setRepaint(m) {
            if (REPAINT_METHODS.includes(m)) repaintMethod = m;
            return repaintMethod;
        },
    };
}
