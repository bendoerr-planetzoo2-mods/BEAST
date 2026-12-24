// BEAST's data layer: read the animal lists in Trading & Storage once, for all mods. data.js connects
// it to the game, and says how a mod uses it. Everything it needs comes in through env, so that Node can
// test it.
//
// How the game's lists work:
// - Every sort, filter, new page or refresh removes all rows and then adds all rows, on the Market up to
//   1.3 s later. So a list is read when a page frame has passed without an event, a change during a read
//   starts it again, and an empty list is read as having no rows only after EMPTY_MS.
// - Values that change in place, such as an age, send no event. So a list is also read again every
//   REREAD_MS.
// - A row has no animal ID: its `id` is its position. So a row's key is made of KEY_FIELDS, with "#2",
//   "#3" and so on for equal rows. A row keeps its key when the list is sorted, but identical twins can
//   swap keys, and a renamed animal counts as a new one.

export const SCREENS = {
    market: ['hubAnimalsData', 'animalMarketData', 'list'],
    storage: ['hubAnimalsData', 'animalStorageData', 'list'],
};
export const SLICE_MS = 3;            // ms of reading per page frame
export const EMPTY_MS = 3000;         // an empty list is read as having no rows after this long without an event
export const REREAD_MS = 10000;       // a list with rows is read again this often
export const CHECK_MS = 1000;         // how often to check whether a list is due
export const MAX_ERRORS = 3;          // then a subscriber is dropped
export const STATS_MS = 10000;        // how often the timing is reported
export const ROW_WINDOW = 4;          // how many rows' read times to remember
const GENE_FIELDS = ['genetics/size/value', 'genetics/longevity/value', 'genetics/fertility/value', 'genetics/immunity/value'];
// What a row's key is made of. The source has a different name in each list.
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

// A field is a property of the row, or a path to a property of a child context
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
    const lists = new Map();          // 'market' or 'storage' -> its state
    const stats = { epochs: 0, reads: 0, rereads: 0, rows: 0, slices: 0, sliceMs: 0, sliceMax: 0, readMs: 0, errors: 0,
        unreadable: 0, unkeyed: 0, subMs: 0, gates: 0 };
    let frameAsked = false;
    let checkTimer = null;
    let stopped = false;
    // The timing since the last report. It has its own status (datatiming), because Lua counts the game
    // frames between two reports of one status, and rowcore.js reports too. subMs is the mods' own code, and
    // isn't part of sliceMs.
    const fresh = () => ({ since: env.now(), reads: 0, rereads: 0, rows: 0, sliceMs: 0, sliceMax: 0, subMs: 0, subMax: 0, subMod: '',
        rowReadMax: 0, sliceMaxRows: 0, sliceMaxReadMs: 0 });
    let win = fresh();
    let subInFrame = 0;                // ms that mods' code took during this frame's reading
    let frameRows = 0;                 // rows read in this frame, and the ms that took
    let frameReadMs = 0;
    // The read times of the last ROW_WINDOW rows. The next row is expected to take as long as the slowest of
    // them, so that a slice can stop before it passes SLICE_MS.
    const recentRows = [];
    // Set by gate(). The hub page stays loaded in a park and keeps its rows, so without this BEAST would keep
    // reading them there.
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
            children: [],             // the rows' contexts, kept up to date from the list's events
            epoch: 0,
            pending: false,           // the list has changed, and waits for a frame without an event
            eventSeen: false,         // an event came since the last frame
            eventAt: -Infinity,
            keyFields: KEY_FIELDS[screen],
            reading: null,            // the read under way (startRead)
            rows: [],                 // this epoch's rows so far, in the list's order
            byContext: new Map(),     // context key -> row, for rowAt
            complete: false,
            byKey: new Map(),         // key -> row, from the last finished read
            readAt: -Infinity,        // when the last read ended
            retry: false,             // no row of the last read had a key: try again after REREAD_MS
            problem: null,            // the last problem reported, so that it isn't repeated
            fields: new Map(),        // field name -> parsed field. Always has the key's fields
            subs: new Set(),
        };
        for (const f of st.keyFields) st.fields.set(f, parseField(f));
        lists.set(screen, st);
        attach(st);
        if (checkTimer === null) {
            win = fresh();                 // start timing with the first list, not when the page loads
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
                    // The game removes the last row first and gives index -1, so search from the end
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

    // The list has changed: start a new epoch without rows, once for each burst of events. byKey stays, so
    // that a row counts as changed only if its values are different.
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

    // rowcore.js says whether the list's rows are on screen. While they aren't, the list isn't read again
    // every REREAD_MS. Shown again, it starts a new epoch, so that mods don't act on old rows.
    function shown(screen, isShown) {
        const st = lists.get(screen);
        if (!st || stopped) return;
        const was = st.shown !== false;
        st.shown = isShown !== false;
        if (was || !st.shown || !st.children.length) return;
        newEpoch(st);
        askFrame();
    }

    function askFrame() {
        if (frameAsked || stopped) return;
        frameAsked = true;
        env.requestFrame(frame);
    }

    // Lua's hub-open (true) and hub-close (false), through beast.js. While the hub is closed nothing is read.
    // When it opens, each list with rows that is shown starts a new epoch. hub-open also comes at the main menu, where
    // no list has rows, so nothing is read there either.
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
                    st.eventSeen = false;          // still changing
                    more = true;
                    continue;
                }
                // The game may have removed the rows and not added them yet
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
                // How much of the slowest slice was spent reading its rows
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

    // Read rows until the slice's time is used up. Returns true while rows are left.
    function readSlice(st, frameStart) {
        const r = st.reading;
        const plain = [];
        const paths = [];
        for (const f of st.fields.values()) (f.plain ? plain : paths).push(f);
        const sliceStart = env.now();
        // Read at least one row, so that a slow row can't stop the list. With two lists in one frame that can
        // pass SLICE_MS, but only the open tab's list has rows.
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
            // The row has no key field, so its key would only be its position
            if (row === null) continue;
            r.rows.push(row);
            const old = st.byKey.get(row.key);
            if (!old || !sameValues(old.values, row.values)) r.changed.push(row.key);
            if (!r.reread) {
                st.rows = r.rows;                    // rows() gives these while the read goes on
                st.byContext.set(contextKey(ctx), row);
            }
        }
        r.ms += env.now() - sliceStart;
        if (r.i < st.children.length) return true;
        finishRead(st);
        return false;
    }

    // Read one row. Returns null if the game gave none of its key fields. Counts problems for tellProblems.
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
        // Frozen, because all mods get the same object. The context is a copy, so that the game's own array
        // isn't frozen.
        return Object.freeze({ key: n === 1 ? base : `${base}#${n}`, slot, context: Object.freeze(ctx.slice()), values: Object.freeze(values) });
    }

    // Report a read's problems, once until they change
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
            // No row had a key, so don't use this read or tell the mods. The list is read again after REREAD_MS, or
            // when it changes.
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
        // After reading a list again, tell the mods only if something changed
        if (!r.reread || r.changed.length) notify(st, { epoch: st.epoch, complete: true, changed: r.changed });
    }

    // Every CHECK_MS: report the timing if it is due, and read lists again that were read REREAD_MS ago
    function checkRereads() {
        if (stopped) return;
        const t = env.now();
        // With nothing to report, keep the window open, so that the next report covers all game frames since the
        // last one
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
            // The mod's own time, not the slice's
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
        // The rows read so far don't have the new fields, so read the list again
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

    // The row with this context key in this epoch, or null if it hasn't been read yet. For rowcore.js, which
    // knows only the context key of a row on the page.
    function rowAt(screen, ctxKey) {
        const st = lists.get(screen);
        if (!st || stopped) return null;
        return st.byContext.get(ctxKey) || null;
    }

    function rows(screen) {
        const st = list(screen);
        if (!st) return { rows: [], complete: false, epoch: 0 };
        // A copy, so that a mod can sort or filter it
        return { rows: st.rows.slice(), complete: st.complete, epoch: st.epoch };
    }

    // Stop reading, and release each listener once: the game throws on an unknown ID. Returns how many were
    // released.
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
            } catch (e) { /* the page is gone */ }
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
