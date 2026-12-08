// BEAST's data layer for the hub lists, the logic (spec 4.17; phase 2 plan step 5, deviation 9.8). data.js wires it
// to the game's DataStore and the page's frames; this file takes everything it uses from `env`, so Node can test it.
//
// One read of each hub list (Trading's Market list, Storage), shared by every mod, so the game is asked once, not
// once per mod (4.17):
//  - BEAST listens to each list's children (one DataStore listener a list) from the first time a mod asks for it.
//    Step 6's survey (2026-12-05) found how the lists change. No single change event comes after the first: every
//    sort, filter, page and refresh removes every row, then adds every row, the Market's adds 0.5-1.3 s after its
//    removes. Values that change in place (an age, a countdown) fire nothing. Only the shown tab's list has rows.
//  - So any burst of events is one list change. A new epoch starts at the burst's first event. A list with rows is
//    read once a page frame has passed with no event. An empty list counts as closed (read as no rows) only after
//    EMPTY_MS with no event: the Market's list is empty for up to 1.27 s in every redraw (5 samples), and until
//    then nothing read before is dropped (Kitten on #32). Each burst of adds came within 1 ms on the Market and
//    4 ms on Storage, so one frame (Kitten on #33). A change during a read starts a new epoch and a new
//    read: a list's rows are never a mix of two orders.
//  - The read goes in slices of at most SLICE_MS a page frame (plan 3.7), one getValues a row (lab x14, 2.66),
//    plus one getValue per path field (a gene's value is in a child context).
//  - A row is keyed by its values, not its `id`. The survey found `id` is the row's slot ("0", "1", ...: it stays
//    with the position after a sort), and the row has no animal id. The key is species, name, gender, the four
//    gene values, the colour morph and the source (KEY_FIELDS); a repeat within one read gets "#2", "#3", ... in
//    read order. So a row keeps its key when a sort moves it. Known limits (plan 9.8 a): true twins can swap
//    ordinals when a sort swaps them, and a rename reads as one animal gone and one new. Unreadable rows and key
//    fields the game doesn't give are reported once; a list none of whose rows can be keyed is not used (no
//    `complete`; tried again REREAD_MS later), since keys made of nothing would follow the slot again.
//  - Every list with rows is read again every REREAD_MS (values that change in place; phase 1's REWORK_MS), the
//    whole list, in slices. That costs about 11 ms every 10 s for 250 rows (2.66), spread over frames.
//  - The page gets no event when it ends, and the hub page outlives a trip to the park (survey A5). So the
//    listeners live as long as the page; stop() releases each once, guarded (the game's releaseListener throws
//    on an unknown id).
//
//   import { subscribe, rows } from '/js/beast/data.js';
//   const off = subscribe('storage', ['maturity', 'genetics/longevity/value'], ({ epoch, complete, changed }) => {
//       if (!complete) return;                 // a new epoch has begun: the rows so far are this epoch's, not all
//       const { rows: list } = rows('storage'); // every row, in list order: { key, slot, context, values }
//       ...                                     // changed: the keys whose values are new since their last read
//   }, 'GeneLensMaster');
//
// A field is a property of the row (`maturity`), or a path to a child context's property (`genetics/longevity/
// value`). Values are as the game gives them: names and species are the game's text tokens
// ("[STRING_LITERAL:Value=|Mablevi|]", "[Animal_Cheetah]"), genes are fractions.

export const SCREENS = {
    market: ['hubAnimalsData', 'animalMarketData', 'list'],
    storage: ['hubAnimalsData', 'animalStorageData', 'list'],
};
export const SLICE_MS = 3;            // plan 3.7: the data layer's slice of a page frame
export const EMPTY_MS = 3000;         // an empty list counts as closed after this long with no event (plan 9.8 b)
export const REREAD_MS = 10000;       // a list with rows is read again this often (values that change in place)
export const CHECK_MS = 1000;         // how often a re-read is looked for
export const MAX_ERRORS = 3;          // a subscriber is dropped after this many errors
export const STATS_MS = 10000;        // its timing reported this often (C14; S21 runbook 2.3)
export const ROW_WINDOW = 4;          // a slice judges the next row by the slowest of the last this many (phase 4 5a c)
const GENE_FIELDS = ['genetics/size/value', 'genetics/longevity/value', 'genetics/fertility/value', 'genetics/immunity/value'];
// the values a row's key is made of, per list (plan 9.8 a): the source has a different name on each
export const KEY_FIELDS = {
    market: ['species', 'name', 'gender', ...GENE_FIELDS, 'colormorphLabel', 'auctionSource'],
    storage: ['species', 'name', 'gender', ...GENE_FIELDS, 'colormorphLabel', 'source'],
};

function message(e) {
    return String((e && e.message) || e);
}

function contextKey(ctx) {
    return Array.isArray(ctx) ? ctx.join('/') : String(ctx);
}

// a field as read: a property of the row, or a path to a child context's property
function parseField(f) {
    const parts = String(f).split('/');
    if (parts.length === 1) return { name: f, plain: true };
    return { name: f, plain: false, path: parts.slice(0, -1), prop: parts[parts.length - 1] };
}

function same(a, b) {
    if (a === b) return true;
    if (typeof a === 'number' && typeof b === 'number' && Number.isNaN(a) && Number.isNaN(b)) return true;
    return false;
}

// env: { ds: { getValues(ctx, names), getValue(ctx, prop), listen(ctx, fn(kind, childOrChildren, index)) -> id,
//        release(id) }, now, requestFrame, setInterval, clearInterval, report(mod, status, text) }
export function createData(env) {
    const lists = new Map();          // screen -> its state, from the first time it is asked for
    const stats = { epochs: 0, reads: 0, rereads: 0, rows: 0, slices: 0, sliceMs: 0, sliceMax: 0, readMs: 0, errors: 0,
        unreadable: 0, unkeyed: 0, subMs: 0, gates: 0 };
    let frameAsked = false;
    let checkTimer = null;
    let stopped = false;
    // the 10 s timing window, reported to Lua under its own status (BEAST datatiming), so its frame count stays
    // apart from the row helper's (Lilith on #37)
    // Subscribers (mods' code) are timed apart from the slices: a slice is the data layer's own work and its 3 ms
    // budget (Kitten on #39)
    const fresh = () => ({ since: env.now(), reads: 0, rereads: 0, rows: 0, sliceMs: 0, sliceMax: 0, subMs: 0, subMax: 0, subMod: '',
        rowReadMax: 0, sliceMaxRows: 0, sliceMaxReadMs: 0 });
    let win = fresh();
    let subInFrame = 0;                // subscriber time inside this frame's slices, taken out of the slice
    let frameRows = 0;                 // rows read in this frame's slices, and their reads' time (S24 10.8 b)
    let frameReadMs = 0;
    // The slice stops before a row that would pass SLICE_MS, judged by the slowest of the last ROW_WINDOW rows' read
    // times (not a mean, so one slow row doesn't hold the budget down for the rest of the read, only for ROW_WINDOW
    // rows); each slice reads at least one row, so a slow row can't stall the read. S21 saw slices of 3.0-3.8 ms
    // against 3, because the check came only before each row (plan 12.3 a; Kitten on #43, #46); S23 saw 3.3-4.0 ms
    // when a row was slower than the last one alone (phase 4 plan 5a c)
    const recentRows = [];             // the last ROW_WINDOW rows' read times
    // Lua's hub-open / hub-close (phase 4 plan 5a a): while the hub is closed every list idles. The hub page stays
    // loaded in a park and keeps its rows (S23 4a, spec 2.88), so row presence alone kept Storage being re-read there
    let hubOpen = true;

    function noteRow(ms) {
        recentRows.push(ms);
        if (recentRows.length > ROW_WINDOW) recentRows.shift();
    }

    function rowEstimate() {
        let m = 0;
        for (const v of recentRows) if (v > m) m = v;
        return m;
    }

    function list(screen) {
        if (stopped) return null;
        let st = lists.get(screen);
        if (st) return st;
        const ctx = SCREENS[screen];
        if (!ctx) return null;
        st = {
            screen,
            context: ctx,
            listener: null,
            children: [],             // the list's child contexts, kept from its events (as DataStoreCollection does)
            epoch: 0,
            pending: false,           // a change came; the read waits for a frame with no event
            eventSeen: false,         // an event came since the last frame
            eventAt: -Infinity,       // when the last event came
            keyFields: KEY_FIELDS[screen],
            reading: null,            // { epoch, reread, i, rows, seen, changed, t0 }
            rows: [],                 // this epoch's rows, in list order (complete or not)
            byContext: new Map(),     // a row's context key (its slot) -> that row, in this epoch (rowAt)
            complete: false,
            byKey: new Map(),         // key -> the row as last read (rows in the list now)
            readAt: -Infinity,        // when the last read of this list ended
            retry: false,             // the last read couldn't be keyed: read again REREAD_MS later
            problem: null,            // the last problem told (tellProblems)
            fields: new Map(),        // field name -> parsed; the key's fields always
            subs: new Set(),
        };
        for (const f of st.keyFields) st.fields.set(f, parseField(f));
        lists.set(screen, st);
        attach(st);
        if (checkTimer === null) {
            win = fresh();                 // the first window starts with the first list, not at import (Kitten on #39)
            checkTimer = env.setInterval(checkRereads, CHECK_MS);
        }
        return st;
    }

    function attach(st) {
        try {
            st.listener = env.ds.listen(st.context, (kind, children, index) => onChildren(st, kind, children, index));
        } catch (e) {
            st.listener = null;
            env.report('BEAST', 'fail', `data layer: can't listen to the ${st.screen} list: ${message(e)}`);
        }
    }

    // ----- the list's events -----
    function onChildren(st, kind, children, index) {
        if (stopped) return;
        try {
            if (kind === 'Complete') {
                st.children = Array.isArray(children) ? children.slice() : [];
            } else if (kind === 'Added') {
                if (typeof index === 'number' && index >= 0 && index <= st.children.length) st.children.splice(index, 0, children);
                else st.children.push(children);
            } else if (kind === 'Removed') {
                let at = typeof index === 'number' ? index : -1;
                if (at < 0 || at >= st.children.length || contextKey(st.children[at]) !== contextKey(children)) {
                    // the survey's removes come highest slot first with index -1, so look from the end: one
                    // compare each, not a walk of the list (Kitten on #33)
                    const k = contextKey(children);
                    at = -1;
                    for (let i = st.children.length - 1; i >= 0; i--) {
                        if (contextKey(st.children[i]) === k) {
                            at = i;
                            break;
                        }
                    }
                }
                if (at >= 0) st.children.splice(at, 1);
            } else {
                return;
            }
        } catch (e) {
            env.report('BEAST', 'fail', `data layer: a ${st.screen} list event (${kind}): ${message(e)}`);
        }
        st.eventSeen = true;
        st.eventAt = env.now();
        newEpoch(st);
        askFrame();
    }

    // a new epoch, and this epoch's rows start empty (byKey stays: a row read before and read again in this epoch
    // counts as changed only if its values did); once per burst of list events
    function newEpoch(st) {
        if (st.pending) return;
        st.pending = true;
        st.epoch += 1;
        stats.epochs += 1;
        st.reading = null;
        st.rows = [];
        st.byContext = new Map();
        st.complete = false;
        notify(st, { epoch: st.epoch, complete: false, changed: [] });
    }

    // whether the list's screen has rows on screen (the row helper says, after its scans). A list not shown isn't
    // re-read every REREAD_MS: in a park the hub page kept re-reading Storage's 104 rows (S21 9.3). Shown again, it
    // starts a new epoch and reads afresh, so subscribers see it incomplete until rows read now land, and Gene Lens's
    // star and dim never act on rows from before (plan 12.3 d; Kitten on #46)
    function shown(screen, isShown) {
        const st = lists.get(screen);
        if (!st || stopped) return;
        const was = st.shown !== false;
        st.shown = isShown !== false;
        if (was || !st.shown || !st.children.length) return;
        newEpoch(st);
        askFrame();
    }

    // ----- reading, in slices -----
    function askFrame() {
        if (frameAsked || stopped) return;
        frameAsked = true;
        env.requestFrame(frame);
    }

    // Lua's hub-open (true) and hub-close (false), through beast.js (phase 4 plan 5a a). Closed: no read or re-read
    // runs, and a read under way is dropped (list events still keep the children and start epochs). Open again: each
    // list with rows that is shown starts a new epoch and reads afresh, as shown() does, so subscribers never act on
    // rows from before the park. hub-open also comes at the main menu, at start-up and on Exit to Main Menu over a
    // kept park, where no list has rows: row presence still idles them inside the gate
    function gate(open) {
        if (stopped) return;
        const next = open !== false;
        if (next === hubOpen) return;
        hubOpen = next;
        stats.gates += 1;
        if (!hubOpen) {
            for (const st of lists.values()) st.reading = null;
            return;
        }
        let any = false;
        for (const st of lists.values()) {
            if (st.shown === false || !st.children.length) continue;
            newEpoch(st);
            any = true;
        }
        if (any) askFrame();
    }

    function frame() {
        frameAsked = false;
        if (stopped || !hubOpen) return;
        let more = false;
        subInFrame = 0;
        frameRows = 0;
        frameReadMs = 0;
        const t0 = env.now();
        for (const st of lists.values()) {
            if (st.pending) {
                if (st.eventSeen) {
                    st.eventSeen = false;          // still changing: wait for a frame with no event
                    more = true;
                    continue;
                }
                // empty: maybe mid-redraw (the Market's adds come up to 1.27 s after its removes), so it counts
                // as closed only after EMPTY_MS with no event
                if (!st.children.length && t0 - st.eventAt < EMPTY_MS) {
                    more = true;
                    continue;
                }
                st.pending = false;
                startRead(st, false);
            }
            if (st.reading) {
                if (readSlice(st, t0)) more = true;
            }
        }
        const ms = env.now() - t0 - subInFrame;
        subInFrame = 0;
        if (ms > 0) {
            stats.slices += 1;
            stats.sliceMs += ms;
            if (ms > stats.sliceMax) stats.sliceMax = ms;
            win.sliceMs += ms;
            if (ms > win.sliceMax) {
                // the slowest slice split: its rows and their reads; the rest is the slice's own work (S24 10.8 b)
                win.sliceMax = ms;
                win.sliceMaxRows = frameRows;
                win.sliceMaxReadMs = frameReadMs;
            }
        }
        if (more) askFrame();
    }

    function startRead(st, reread) {
        st.reading = { epoch: st.epoch, reread, i: 0, rows: [], seen: new Map(), changed: [], t0: env.now(), ms: 0,
            failed: 0, failNote: '', missing: new Map(), keyless: 0, nRead: 0 };
        if (reread) {
            stats.rereads += 1;
            win.rereads += 1;
        } else {
            stats.reads += 1;
            win.reads += 1;
        }
    }

    // reads rows until the slice is spent; true while rows are left
    function readSlice(st, frameStart) {
        const r = st.reading;
        const plain = [];
        const paths = [];
        for (const f of st.fields.values()) (f.plain ? plain : paths).push(f);
        const sliceStart = env.now();
        // the one-row guarantee is per list, while frameStart is the frame's: a second list reading in the same frame
        // still gets its row past the budget. Accepted: only the shown tab's list has rows (2.36; Kitten on #47)
        let sliceRows = 0;
        while (r.i < st.children.length) {
            if (sliceRows > 0 && env.now() - frameStart + rowEstimate() > SLICE_MS) break;
            const ctx = st.children[r.i];
            const tRow = env.now();
            const row = readRow(st, r, ctx, r.i, plain, paths);
            const rowMs = env.now() - tRow;
            noteRow(rowMs);
            if (rowMs > win.rowReadMax) win.rowReadMax = rowMs;
            frameRows += 1;
            frameReadMs += rowMs;
            sliceRows += 1;
            r.nRead += 1;
            r.i += 1;
            // a row with no key field is never handed out: its key would be its slot again (Lilith on #37)
            if (row === null) continue;
            r.rows.push(row);
            const old = st.byKey.get(row.key);
            if (!old || !sameValues(old.values, row.values)) r.changed.push(row.key);
            if (!r.reread) {
                st.rows = r.rows;                    // the epoch's rows grow as they are read
                st.byContext.set(contextKey(ctx), row);
            }
        }
        r.ms += env.now() - sliceStart;
        if (r.i < st.children.length) return true;
        finishRead(st);
        return false;
    }

    // a failed read, or a key field the game didn't give, is counted on the read (finishRead tells it): a row
    // with no key field would otherwise be keyed by its slot through the "#n" ordinal (Kitten on #33)
    function readRow(st, r, ctx, slot, plain, paths) {
        const values = {};
        let got;
        try {
            got = env.ds.getValues(ctx, plain.map(f => f.name));
        } catch (e) {
            got = undefined;
            r.failed += 1;
            if (!r.failNote) r.failNote = message(e);
        }
        for (let i = 0; i < plain.length; i++) {
            const name = plain[i].name;
            values[name] = Array.isArray(got) ? got[i] : (got ? got[name] : undefined);
        }
        for (const f of paths) {
            try {
                values[f.name] = env.ds.getValue(ctx.concat(f.path), f.prop);
            } catch (e) {
                values[f.name] = undefined;
            }
        }
        stats.rows += 1;
        win.rows += 1;
        let missing = 0;
        for (const f of st.keyFields) {
            if (values[f] !== undefined && values[f] !== null) continue;
            missing += 1;
            r.missing.set(f, (r.missing.get(f) || 0) + 1);
        }
        if (missing === st.keyFields.length) {
            r.keyless += 1;
            return null;
        }
        const base = st.keyFields.map(f => String(values[f])).join('|');
        const n = (r.seen.get(base) || 0) + 1;
        r.seen.set(base, n);
        // frozen: every mod reads the same record, so none may write it (Lilith on #37). The context is a frozen
        // copy: the list's own array keys its slots (Kitten on #37)
        return Object.freeze({ key: n === 1 ? base : `${base}#${n}`, slot, context: Object.freeze(ctx.slice()), values: Object.freeze(values) });
    }

    // a read's problems, told once until they change (a re-read every 10 s would repeat them)
    function tellProblems(st, r) {
        const names = [...r.missing.keys()].sort();
        const sig = `${r.failed ? 'unreadable' : ''}|${names.join(',')}`;
        if (!r.failed && !names.length) {
            st.problem = null;
            return;
        }
        if (sig === st.problem) return;
        st.problem = sig;
        const parts = [];
        if (r.failed) parts.push(`${r.failed} of ${r.nRead} rows unreadable (${r.failNote})`);
        if (names.length) parts.push(`key field(s) missing: ${names.map(f => `${f} in ${r.missing.get(f)} rows`).join(', ')}`);
        const unkeyed = r.nRead && r.keyless === r.nRead ? '; no row could be keyed, so the read is not used'
            : r.keyless ? `; ${r.keyless} rows with no key field left out` : '';
        env.report('BEAST', 'warn', `data layer, ${st.screen} list: ${parts.join('; ')}${unkeyed}`);
    }

    function sameValues(a, b) {
        for (const k of Object.keys(b)) if (!same(a[k], b[k])) return false;
        for (const k of Object.keys(a)) if (!(k in b)) return false;
        return true;
    }

    function finishRead(st) {
        const r = st.reading;
        st.reading = null;
        st.readAt = env.now();
        stats.readMs += r.ms;
        if (r.failed) stats.unreadable += r.failed;
        tellProblems(st, r);
        if (r.nRead && r.keyless === r.nRead) {
            // a list BEAST can't key is not a list it has read (Kitten on #33): no notice, and the keyed state
            // stays. A new epoch's read is tried again REREAD_MS later, or at the list's next change
            stats.unkeyed += 1;
            if (!r.reread) {
                st.rows = [];
                st.byContext = new Map();
                st.complete = false;
                st.retry = true;
            }
            return;
        }
        st.retry = false;
        st.rows = r.rows;
        st.byContext = new Map(r.rows.map(row => [contextKey(row.context), row]));
        st.complete = true;
        const byKey = new Map();
        for (const row of r.rows) byKey.set(row.key, row);
        st.byKey = byKey;
        // a re-read tells only when something changed; a new epoch's read always ends with a notice
        if (!r.reread || r.changed.length) notify(st, { epoch: st.epoch, complete: true, changed: r.changed });
    }

    // every CHECK_MS: a list with rows, read REREAD_MS ago and quiet since, is read again; so is one whose last
    // read couldn't be keyed (then as a new epoch's read)
    function checkRereads() {
        if (stopped) return;
        const t = env.now();
        // a quiet window isn't reported: it stays open, so the next report covers the game frames since the last one
        if (t - win.since >= STATS_MS && (win.reads || win.rereads || win.sliceMs > 0 || win.subMs > 0)) {
            env.report('BEAST', 'datatiming', `window=${(t - win.since).toFixed(0)} reads=${win.reads} rereads=${win.rereads}`
                + ` rows=${win.rows} sliceMs=${win.sliceMs.toFixed(3)} sliceMax=${win.sliceMax.toFixed(3)}`
                + ` subMs=${win.subMs.toFixed(3)} subMax=${win.subMax.toFixed(3)} subMod=${win.subMod || '-'}`
                + ` rowReadMax=${win.rowReadMax.toFixed(3)}`
                + ` sliceMaxRows=${win.sliceMaxRows} sliceMaxReadMs=${win.sliceMaxReadMs.toFixed(3)}`);
            win = fresh();
        }
        for (const st of lists.values()) {
            if (st.shown === false || !hubOpen) continue;
            if (st.pending || st.reading || !st.children.length || !(st.complete || st.retry)) continue;
            if (t - st.readAt < REREAD_MS) continue;
            startRead(st, st.complete);
            askFrame();
        }
    }

    // ----- subscribers -----
    function notify(st, info) {
        for (const s of [...st.subs]) {
            if (!st.subs.has(s)) continue;
            const ts = env.now();
            try {
                s.fn({ epoch: info.epoch, complete: info.complete, changed: info.changed.slice() });
            } catch (e) {
                s.errors += 1;
                stats.errors += 1;
                if (s.errors === 1) env.report(s.mod, 'fail', `data layer (${st.screen}) subscriber: ${message(e)}`);
                if (s.errors >= MAX_ERRORS) {
                    st.subs.delete(s);
                    env.report(s.mod, 'fail', `data layer (${st.screen}) subscriber dropped after ${MAX_ERRORS} errors`);
                }
            }
            // the subscriber's time, the mod's own, apart from the slice it ran in
            const d = env.now() - ts;
            if (d > 0) {
                subInFrame += d;
                stats.subMs += d;
                win.subMs += d;
                if (d > win.subMax) {
                    win.subMax = d;
                    win.subMod = s.mod.replace(/\s/g, '_');
                }
            }
        }
    }

    function addFields(st, fields) {
        let added = false;
        for (const f of Array.isArray(fields) ? fields : []) {
            if (typeof f !== 'string' || f === '' || st.fields.has(f)) continue;
            st.fields.set(f, parseField(f));
            added = true;
        }
        // rows already read lack the new field: read the list again (same epoch; every row then counts as changed)
        if (added && (st.complete || st.reading) && !st.pending) {
            startRead(st, st.complete);
            askFrame();
        }
    }

    function subscribe(screen, fields, fn, mod) {
        const st = list(screen);
        if (!st || typeof fn !== 'function') {
            if (!stopped) env.report(String(mod || '?'), 'fail', `data layer: subscribe to ${String(screen)}: ${st ? 'no function' : 'no such list'}`);
            return () => {};
        }
        const s = { fn, mod: String(mod || '?'), errors: 0 };
        st.subs.add(s);
        addFields(st, fields);
        return () => { st.subs.delete(s); };
    }

    // the row in a slot (its context key, `…/list/animal_<slot>`), as this epoch read it; null before it is read.
    // The row helper asks this for each row element (step 7): the slot is all the element knows
    function rowAt(screen, ctxKey) {
        const st = lists.get(screen);
        if (!st || stopped) return null;
        return st.byContext.get(ctxKey) || null;
    }

    function rows(screen) {
        const st = list(screen);
        if (!st) return { rows: [], complete: false, epoch: 0 };
        // a copy of the list: a mod may sort or filter its own, and the records themselves are frozen
        return { rows: st.rows.slice(), complete: st.complete, epoch: st.epoch };
    }

    // the page's end, or BEAST switching the layer off: every listener released once, guarded
    function stop() {
        if (stopped) return 0;
        stopped = true;
        let n = 0;
        for (const st of lists.values()) {
            if (st.listener === null) continue;
            const id = st.listener;
            st.listener = null;
            try {
                env.ds.release(id);
                n += 1;
            } catch (e) {
                env.report('BEAST', 'warn', `data layer: releasing the ${st.screen} list's listener: ${message(e)}`);
            }
            st.subs.clear();
            st.reading = null;
        }
        if (checkTimer !== null) {
            try {
                env.clearInterval(checkTimer);
            } catch (e) { /* gone with the page */ }
            checkTimer = null;
        }
        return n;
    }

    function state(screen) {
        const st = lists.get(screen);
        if (!st) return null;
        return { epoch: st.epoch, pending: st.pending, reading: !!st.reading, complete: st.complete, children: st.children.length,
            rows: st.rows.length, fields: [...st.fields.keys()], subs: st.subs.size, listening: st.listener !== null, retry: st.retry,
            problem: st.problem, hubOpen };
    }

    return { subscribe, rows, rowAt, shown, gate, hubOpen: () => hubOpen, stop, stats: () => ({ ...stats }), state };
}
