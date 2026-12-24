// BEAST's row badges: keep mods' elements on the rows in Trading & Storage. rows.js connects this to the game, and
// says how a mod uses it. Everything it needs comes in through env, so that Node can test it.
//
// Ported from PZ2QoL's badges.js (Mike's Studios and contributors, credited in ACKNOWLEDGMENTS.md).
//
// The game uses its row elements again for other animals, and preact drops elements that it didn't make when it
// redraws a row. Preact calls options.afterUpdate after every update of every component, about 250 times a game frame
// on the Market. So there are three steps:
// - afterUpdate only puts the boxes and classes back on the updated component's row. It reads no data and runs no
//   mod code. An update outside the rows only asks for an early scan.
// - A pass, at most every PASS_MS, looks at the rows that were updated. A mod's render() and rowClass() run only if
//   the row shows another animal, a value in identity has changed, or refresh() or a scan wants all of them to run.
// - A scan, every SCAN_MS, looks at every row on the page, because a row can appear without an update. Every
//   REWORK_MS it runs all render() and rowClass() again, for values that aren't in identity.
//
// A row element only knows its position in the list, and after a sort that is another animal. So the animal's key
// comes from BEAST's data layer (dataSource). A row that the data layer hasn't read yet shows no badges.
// screenSource, which reads the screen instead, is for BEAST Console and the tests.
//
// A row has one box for each place that is in use, and all mods' badges for that place go into it. A place is one
// of PLACES or a mod's own anchor.
//
// Gameface sometimes doesn't draw new text in a row until that part of the screen is painted again, at least
// about 2 s later. So after a change, BEAST lays an almost transparent element over the box for REPAINT_HOLD_MS, at
// each of REPAINT_MS.

export const ROW_SELECTOR = '.MarketAnimalListItem_root';
// A row's name column. The box goes inside it, because the list cuts off what sticks out of its first row.
export const HOST_SELECTOR = '.ListItem_labelContainer';
export const BOX_CLASS = 'BEAST_rowBadges';
export const PASS_MS = 16;          // the least time between two passes
export const SCAN_MS = 500;         // how often to scan the whole page for rows
export const SCAN_SOON_MS = 100;    // the least time between two scans when an early one is wanted
const PARENT_STEPS = 8;             // how many parents to try, from an updated component up to its row
const HOST_STEPS = 12;              // how many parents to try, from a box's anchor up to its row
export const REWORK_MS = 10000;     // how often to run every render() again
export const STATS_MS = 10000;      // how often the timing is reported
// A pass or scan stops looking at rows after this long, and the rest wait for the next pass. Otherwise many new
// badges at once could take over 5 ms.
export const PASS_BUDGET_MS = 2;
// How many rows' times to remember
export const ROW_WINDOW = 4;
export const MAX_ERRORS = 3;        // then a badge is switched off
export const SAME_DEPTH = 8;        // how many levels to compare, to see if a new badge equals the one on the row
export const MISS_SCANS = 2;        // after this many scans in a row that matched no row, that is reported (checkMisses)
// In the game, a repaint 2 s and 5 s after the change drew the text. After 0.3 s and 1 s it didn't.
export const REPAINT_MS = [2500, 5000];
export const REPAINT_HOLD_MS = 100;
export const REPAINT_SLACK_MS = 50;   // repaints due within this time share one overlay
export const REPAINT_MAX = 400;       // how many repaints can wait. The oldest are dropped
export const REPAINT_CLASS = 'BEAST_repaint';
// How to repaint: an overlay, the row's opacity at 0.99 (not known to work), or nothing. To try one in BEAST
// Console: (await game('beast/rows.js')).setRepaint('off')
export const REPAINT_METHODS = ['overlay', 'opacity', 'off'];
export const REPAINT_STYLE = 'display:flex;position:absolute;z-index:9000;pointer-events:none;'
    + 'background-color:rgba(0,0,0,0.02);';
// For screenSource: what identifies a row. Its id, or these values if it has none
export const ID_FIELD = 'id';
export const DEFAULT_IDENTITY = ['name', 'species', 'auctionPrice', 'auctionIsConservationCredits'];
export const DEFAULT_IDENTITY_AT = [[['genetics', 'longevity'], 'value']];

// The named places. The price column isn't one, because it is the buy button. The four gene columns aren't
// either, because it isn't known which gene each one shows.
export const DEFAULT_PLACE = 'name-end';
export const PLACES = {
    'name-end': { anchor: HOST_SELECTOR, at: 'end' },                       // the right end of the name column
    portrait: { anchor: '.MarketAnimalListItem_portrait', at: 'end' },     // over the animal's picture
    gender: { anchor: '.MarketAnimalListItem_container.gender', at: 'end' },
    maturity: { anchor: '.MarketAnimalListItem_container.maturity', at: 'end' },
    ratings: { anchor: '.MarketAnimalListItem_container.ratings', at: 'end' },
    appeal: { anchor: '.MarketAnimalListItem_container.appeal', at: 'end' },
    time: { anchor: '.MarketAnimalListItem_container.time', at: 'end' },    // only on the Market
    location: { anchor: '.MarketAnimalListItem_container.location', at: 'end' },        // only in Storage
    'storage-tag': { anchor: '.MarketAnimalListItem_container.storageTag', at: 'end' }, // only in Storage
};
export const AT = ['start', 'end', 'before', 'after'];
export const PLACE_CLASS = 'BEAST_at_';     // outside DEFAULT_PLACE, a box has BOX_CLASS and this class with its place's name,
export const OWN_PLACE = 'own';             // or with this, for a mod's own anchor

const MARKET_KEY = 'hubAnimalsData/animalMarketData/list/';
const STORAGE_KEY = 'hubAnimalsData/animalStorageData/list/';

// Reads a row from the screen: its context from preact's component, and its values from the DataStore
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

// Reads a row from BEAST's data layer. What identifies it is the animal's key and the mods' identity fields, or
// null until the row has been read. Fields that the data layer didn't read come from the DataStore.
// data: { subscribe(screen, fields, fn, mod), rowAt(screen, ctxKey), rows(screen), shown(screen, isShown) }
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
        // Subscribe to the fields that the badges need. Returns the function that ends it.
        watch(screenName, fields, onChange) {
            return data.subscribe(screenName, fields, onChange, 'BEAST');
        },
        // Tell the data layer whether a list's rows are on the screen
        shown(screenName, isShown) {
            if (typeof data.shown === 'function') data.shown(screenName, isShown);
        },
        // For checkMisses: whether the list is complete, how many rows it has, and one row's context key
        health(screenName) {
            if (typeof data.rows !== 'function') return null;
            const r = data.rows(screenName);
            const first = r.rows.length ? r.rows[0].context : null;
            return { complete: r.complete, rows: r.rows.length, sample: Array.isArray(first) ? first.join('/') : String(first) };
        },
    };
}

// env: { options (preact's), source, now, requestFrame, setInterval, setTimeout (optional, for repaints), document,
//        report(mod, status, text), timeReattach }
export function createRows(env) {
    let source = env.source;
    const badges = [];
    const rows = new WeakMap();            // row element -> entry
    const rowOfComponent = new WeakMap();  // component -> { base, row }: the row it is in, or null
    const ROW_CLASS = ROW_SELECTOR.slice(1);
    const identity = [...DEFAULT_IDENTITY];
    const identityAt = [...DEFAULT_IDENTITY_AT];
    const extraIdentity = [];              // the fields in the badges' identity
    const told = new Set();                // problems that were already reported
    const watched = new Map();             // screen -> { want: the fields subscribed to, off: the function that ends it }
    const missed = new Map();              // screen -> how many scans in a row matched no row (checkMisses)
    const shownLast = new Map();           // screen -> whether the last scan found rows of it
    let generation = 0;
    let installed = false;
    let lastPass = -Infinity;
    let lastScan = -Infinity;
    let lastRework = 0;
    let dirty = new Set();                 // rows that were updated since the last pass
    let rowsSeen = 0;                      // how many rows the last scan found
    let scanSoon = false;                  // something has changed that only a scan can find
    let repaintQueue = [];                 // { due, box }
    let repaintTimer = null;
    let seen = null;                       // what lookRow found out about its row, for lookTimed
    // The times of the last ROW_WINDOW rows. The next row is expected to take as long as the slowest of them, so that
    // a pass or scan can stop before it passes PASS_BUDGET_MS. It always looks at one row at least.
    const recentLooks = [];
    let looking = 'pass';                  // whether lookRow runs for a 'pass' or a 'scan'
    let repaintMethod = 'overlay';         // one of REPAINT_METHODS
    let hubOpen = true;                    // set by gate(). While it is false there are no passes and no scans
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

    // The row a component is in, or null. Kept until the component's element changes. "No row" is kept only if there
    // were enough parents to try, because an element that isn't on the page yet may still get into a row.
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

    // Repaint a box later, as described at the top. Not when afterUpdate puts a box back: that happens during the
    // game's own redraw, so the box was never missing on the screen, and each overlay costs the game a frame of 50 to
    // 60 ms.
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

    // Whether an element is on the page
    function inPage(n) {
        const body = env.document.body;
        for (let i = 0; n && i < 40; n = n.parentNode, i++) {
            if (n === body) return true;
        }
        return false;
    }

    // The row around a box, or else the box's parent
    function rowAround(box) {
        const cls = ROW_SELECTOR.slice(1);
        for (let n = box.parentNode, i = 0; n && i < HOST_STEPS + 4; n = n.parentNode, i++) {
            if (n.classList && n.classList.contains(cls)) return n;
        }
        return box.parentNode;
    }

    // The 'opacity' method: change the opacity of each box's row for REPAINT_HOLD_MS. When changes overlap, the row
    // gets its own value back after the last one.
    const poked = new Map();               // row -> { was: its own opacity, n: how many changes are active }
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
        // Not part of passes and scans. Lua adds it to them.
        stats.repaintMs += env.now() - t;
        armRepaint();
    }

    // A place's key: its name, or the anchor and position that a mod gave
    function placeKey(place) {
        return typeof place === 'string' ? place : `${place.anchor}|${place.at}`;
    }

    function placeOf(place) {
        return typeof place === 'string' ? PLACES[place] : place;
    }

    // Whether the box is where its place says. For 'end' the parent is enough. For the others the position counts too,
    // because the game can insert elements beside the box.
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

    function reattach(component) {
        if (!component) return;
        const rowEl = rowOf(component);
        if (rowEl === null) {
            // Not in a row. The list may have changed, so scan soon.
            scanSoon = true;
            return;
        }
        dirty.add(rowEl);
        const e = rows.get(rowEl);
        if (e === undefined) return;
        for (const b of e.boxes.values()) {
            if (!b.anchor || !b.box.childNodes.length || inPlace(b)) continue;
            // Time only this, so that most updates don't read the clock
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
        // There were no rows at the last scan (menus, a park), so there is nothing to put back
        if (rowsSeen === 0) return;
        if (!env.timeReattach) {
            reattach(component);
            return;
        }
        const t = env.now();
        reattach(component);
        stats.reattachMs += env.now() - t;
    }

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

    // Whether two elements have the same attributes, or null if the page can't list them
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

    // Whether two elements are the same, with everything in them: tags, attributes, styles and text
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

    // The classes that rowClass() returned. Those without the mod's name are left out, and reported once.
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

    // Run every badge's render() and rowClass() for a row. Returns true if a box got new badges. slow gets the slowest mod.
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
        // Take away the classes that the mods no longer return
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
            // If the new badges equal those on the row, keep the old elements, so that nothing has to be repainted
            const kids = b.box.childNodes;
            if (kids.length === p.els.length && p.els.every((el, i) => sameTree(el, kids[i], 0))) continue;
            while (b.box.firstChild) b.box.removeChild(b.box.firstChild);
            for (const el of p.els) b.box.appendChild(el);
            b.dirty = true;
            changed = true;
        }
        return changed;
    }

    // Whether an anchor is still in this row. When the game replaces it, a box in the old one never shows. The old one
    // can still have parents, in a part that has left the page, so look for the row and not just for a parent.
    function hostInRow(rowEl, host) {
        for (let n = host, i = 0; n && i < HOST_STEPS; n = n.parentNode, i++) {
            if (n === rowEl) return true;
        }
        return false;
    }

    // Find the boxes' anchors again if the game has replaced them. A place that the row doesn't have is skipped, and
    // reported once for each screen.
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
        // Store the position before the return below. Otherwise an element that has moved keeps its old position, and
        // shows that animal's badges once the list is read.
        const moved = e.ctxKey !== ctxKey;
        e.ctx = ctx;
        e.ctxKey = ctxKey;
        e.screen = screen;
        seen.hit = ident !== null;
        if (ident === null) {
            // The data layer hasn't read this row yet. Show nothing, rather than the last animal's badges.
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
                // This box didn't change, but the game has moved or dropped it. Count it, because each one costs a repaint: a
                // high number shows that afterUpdate misses something.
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

    // Look at one row, and keep the timing of the slowest. Returns { screen, ctxKey, hit }, or null.
    function lookTimed(rowEl) {
        const t = env.now();
        const slow = { ms: 0, mod: '-', identMs: 0, workMs: 0, placeMs: 0 };
        seen = null;
        lookRow(rowEl, slow);
        const ms = env.now() - t;
        noteLook(ms);
        if (ms > stats.rowMax) {
            stats.rowMax = ms;
            // Name the slowest mod only if it took at least half of the time. Otherwise BEAST's own work took it, or a pause
            // such as garbage collection.
            stats.rowMod = slow.mod !== '-' && slow.ms * 2 >= ms ? slow.mod : 'BEAST';
            // Where the time went: finding out which animal it is, the mods' code, and placing the boxes
            stats.rowParts = `ms=${ms.toFixed(3)} screen=${seen ? seen.screen : '-'} identMs=${slow.identMs.toFixed(3)}`
                + ` workMs=${slow.workMs.toFixed(3)} modMs=${slow.ms.toFixed(3)} mod=${slow.mod} placeMs=${slow.placeMs.toFixed(3)}`
                + ` looking=${looking}`;
        }
        return seen;
    }

    // Report, once, a complete list that has matched no row on the screen in MISS_SCANS scans. Otherwise all badges
    // would stay hidden, and nobody would know why.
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
        // On its own line, because a report is cut at 400 characters
        if (stats.rowParts) env.report('BEAST', 'rowtiming', `slowest row ${stats.rowParts}`);
        Object.assign(stats, fresh());
    }

    function timed(t, isScan) {
        // This includes the mods' code, which callMs counts by itself
        const ms = env.now() - t;
        // Scans are counted apart, because they look at the whole page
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

    // Look at the rows that were updated since the last pass
    function pass() {
        const t = env.now();
        lastPass = t;
        looking = 'pass';
        const list = dirty;
        dirty = new Set();
        let failed = false;
        let looked = 0;
        for (const rowEl of list) {
            // No time left: the rest wait for the next pass
            if (looked > 0 && env.now() - t + lookEstimate() > PASS_BUDGET_MS) {
                dirty.add(rowEl);
                continue;
            }
            // A row that throws doesn't stop the others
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

    // Look at every row on the page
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
        const tally = new Map();           // screen -> { hits, ctxKey }: how many of its rows the data layer knew
        for (let i = 0; i < list.length; i++) {
            // No time left: the rest wait for the next pass. The time counts from after the page query, because a slow query
            // would otherwise leave only one row for checkMisses.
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

    // Tell the data layer when a list's rows appear on the screen or are gone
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

    // Lua's hub-open (true) and hub-close (false), through beast.js. The hub page stays loaded in a park and keeps its
    // rows, so without this the scans would go on there.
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
                // the next scan puts the boxes back
            }
        };
        env.requestFrame(frame);
        // In case the animation frames stop, as on a hidden page
        env.setInterval(() => {
            if (hubOpen && env.now() - lastScan >= SCAN_MS) scan();
        }, SCAN_MS);
    }

    function unwatch(w) {
        if (typeof w.off !== 'function') return;
        try {
            w.off();
        } catch (err) { /* the old subscription isn't used any more */ }
    }

    // Subscribe to each list that has badges, with the fields they need. A change there brings the next scan forward.
    function watch() {
        if (typeof source.watch !== 'function') return;
        const fields = [...extraIdentity, ...new Set(badges.flatMap(b => b.fields))];
        for (const screen of ['market', 'storage']) {
            if (!badges.some(b => b.screens.has(screen))) continue;
            const want = fields.join('\n');
            const w = watched.get(screen);
            if (w && w.want === want) continue;
            // End the old subscription first, so that there is only one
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

    // rows.js describes spec. Returns true, or false if the badge was refused.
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

    // Run every badge's render() again at the next scan, because mod's badge depends on more than its row. A badge that
    // comes out the same keeps its element. The timing report names the last mod that asked.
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
        // for the tests
        _pass: pass,
        _scan: scan,
        _maybePass: maybePass,
        _afterUpdate: c => env.options.afterUpdate(c),
        _repaintsQueued: () => repaintQueue.length,
        // Set the repaint method, if it is a known one. Returns the current one.
        setRepaint(m) {
            if (REPAINT_METHODS.includes(m)) repaintMethod = m;
            return repaintMethod;
        },
    };
}
