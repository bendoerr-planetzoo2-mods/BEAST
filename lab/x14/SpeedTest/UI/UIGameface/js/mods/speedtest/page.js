// SpeedTest page script (session S9, experiments X14 and X15; lab/x14/SpeedTest).
//
// Imported by the lab's panel (BEASTLab 0.5.0) on the hub and park pages. The panel button
// "X14/X15: run the speed tests" makes the pack's Lua send SpeedTest_Start here; this script
// then works through the cases and reports each one back (SpeedTest_Case), and the Lua adds its
// own numbers and stores one line per case:
//   screen-each N   Lua writes N made-up animals into a DataStore list (SpeedTest_Write); the
//                   page reads every field of every row with DataStore.getValue
//   screen-batch N  the same list, one DataStore.getValues per row (genes still one by one)
//   json N          the page asks (SpeedTest_Ask); Lua sends one JSON string; the page parses it
//   chunks N        the same JSON in 12,000-character events; the page joins and parses
//   table N         Lua sends its table; the page takes what arrives
// Every way ends with the same page object (an array of animals) and the same check (ids, field
// count). Times are on the page clock: from the read or the ask to the data being ready. The
// longest page frame is the longest gap between animation frames, against a quiet time before.
// With no run going, it also reads the game's own Storage, Market and park Animals lists when they
// have rows, the way PZ2QoL does (game.js readAnimal, readZooAnimal), and reports those times.

import * as DS from '/js/common/core/DataStore.js';
import { DataStoreCollection } from '/js/common/data/DataStoreCollection.js';

const VERSION = '0.1.1';
const ROOT = 'beastSpeedTest';
const SIZES = [50, 250, 1000, 2500];
const REPEATS = n => (n >= 2500 ? 5 : 20);
const QUIET_FRAMES = 30;
const GAP_FRAMES = 2;
const ANSWER_MS = 20000;
const LIST_FRAMES = 300;
const FIELDS = ['id', 'name', 'species', 'gender', 'maturity', 'isShoal', 'isExhibit', 'isPregnant', 'isAlpha', 'storageTag',
    'auctionPrice', 'auctionIsConservationCredits', 'auctionTimerSeconds', 'isMoving', 'ratings', 'colormorphLabel', 'source'];
const GENES = ['size', 'longevity', 'fertility', 'immunity'];
const ZOO_FIELDS = ['id', 'name', 'species', 'gender', 'maturity', 'isPregnant', 'isAlpha', 'contracepted', 'welfareProgress', 'location'];
const ZOO_GENES = ['Size', 'Longevity', 'Fertility', 'Immunity'];
const GAME_LISTS = {
    hub: [
        { name: 'storage', context: ['hubAnimalsData', 'animalStorageData', 'list'], fields: FIELDS, genes: c => GENES.map(g => c.concat(['genetics', g])) },
        { name: 'market', context: ['hubAnimalsData', 'animalMarketData', 'list'], fields: FIELDS, genes: c => GENES.map(g => c.concat(['genetics', g])) },
    ],
    park: [
        { name: 'park animals', context: ['management', 'animals', 'animals', 'list'], fields: ZOO_FIELDS, genes: c => ZOO_GENES.map(g => c.concat(['geneticsTooltip', 'list', g])) },
    ],
};
const LIST_EVERY_MS = 2000;
const LIST_AGAIN_MS = 30000;
const LIST_REPEATS = 5;

const clock = (typeof performance !== 'undefined' && performance.now) ? () => performance.now() : () => Date.now();

function where() {
    try {
        const href = String(window.location.href || '');
        if (/BEAST(Lab)?HUD/i.test(href)) return 'park';
        if (/BEAST(Lab)?Frontend/i.test(href)) return 'hub';
        return 'page';
    } catch (e) {
        return 'page';
    }
}

function field(v) {
    return String(v == null ? '' : v).replace(/[\t\r\n|]/g, ' ').replace(/[^\x20-\x7e]/g, '?');
}

function send(name, value) {
    try {
        if (typeof engine === 'undefined' || typeof engine.trigger !== 'function') return false;
        engine.trigger(name, String(value));
        return true;
    } catch (e) {
        return false;
    }
}

function report(test, check, status, detail) {
    if (window.BEASTLab && typeof window.BEASTLab.report === 'function') return window.BEASTLab.report(test, check, status, detail);
    return send('BEASTLab_Report', [test, check, status, detail].map(v => String(v == null ? '' : v).replace(/[\t\r\n]/g, ' ')).join('\t'));
}

// ---------------------------------------------------------------------------------------------
// Frames: every animation frame's gap, a window's longest gap, waiting a number of frames
// ---------------------------------------------------------------------------------------------
let frameCount = 0;
let lastFrameAt = 0;
let windowMax = 0;
const frameWaiters = [];

function onFrame() {
    const t = clock();
    if (lastFrameAt) {
        const gap = t - lastFrameAt;
        if (gap > windowMax) windowMax = gap;
    }
    lastFrameAt = t;
    frameCount++;
    for (let i = frameWaiters.length - 1; i >= 0; i--) {
        if (frameCount >= frameWaiters[i].at) {
            const w = frameWaiters[i];
            frameWaiters.splice(i, 1);
            w.resolve();
        }
    }
    requestAnimationFrame(onFrame);
}

function frames(n) {
    return new Promise(resolve => frameWaiters.push({ at: frameCount + n, resolve }));
}

function windowStart() {
    windowMax = 0;
}

// ---------------------------------------------------------------------------------------------
// Answers from Lua, matched by run or trial; a wait gives up after a while
// ---------------------------------------------------------------------------------------------
const waiters = new Map();

function waitFor(key, ms) {
    return new Promise(resolve => {
        const timer = setTimeout(() => {
            waiters.delete(key);
            resolve(null);
        }, ms);
        waiters.set(key, value => {
            clearTimeout(timer);
            waiters.delete(key);
            resolve(value);
        });
    });
}

function answer(key, value) {
    const fn = waiters.get(key);
    if (fn) fn(value);
}

const chunks = new Map();

// the payload as a page array of animals, whatever shape the table arrived in
function asArray(v) {
    if (Array.isArray(v)) return { list: v, shape: 'array' };
    if (v && typeof v === 'object') {
        const keys = Object.keys(v).filter(k => /^\d+$/.test(k)).sort((a, b) => a - b);
        return { list: keys.map(k => v[k]), shape: keys.length ? 'object with number keys' : 'object' };
    }
    return { list: [], shape: typeof v };
}

// the same check for every way: ids add up, every field and gene present
function check(list, expectSum) {
    let sum = 0;
    let found = 0;
    for (const a of list) {
        if (!a) continue;
        sum += Number(a.id) || 0;
        for (const f of FIELDS) if (a[f] !== undefined) found++;
        const g = a.genetics;
        if (g) for (const x of GENES) if (typeof g[x] === 'number') found++;
    }
    return { ok: sum === Number(expectSum) && found === list.length * (FIELDS.length + GENES.length), sum, found };
}

function listen() {
    engine.on('SpeedTest_Start', run => startRun(String(run)));
    engine.on('SpeedTest_Stop', run => {
        if (current && String(current.run) === String(run)) current.stopped = true;
    });
    engine.on('SpeedTest_Written', (run, n, ms, err) => answer('written|' + run, { n: Number(n), ms: Number(ms), err }));
    engine.on('SpeedTest_Json', (trial, sum, text) => {
        const t0 = clock();
        let data = null;
        let err = '';
        try {
            data = JSON.parse(String(text));
        } catch (e) {
            err = 'JSON.parse: ' + String((e && e.message) || e);
        }
        const t1 = clock();
        answer('data|' + trial, { at: t1, firstAt: t0, decodeMs: t1 - t0, data, sum, err, bytes: String(text).length });
    });
    engine.on('SpeedTest_Chunk', (trial, sum, i, n, text) => {
        const t0 = clock();
        let c = chunks.get(trial);
        if (!c) {
            c = { parts: [], got: 0, firstAt: t0, joinMs: 0 };
            chunks.set(trial, c);
        }
        if (c.parts[i - 1] === undefined) c.got++;
        c.parts[i - 1] = String(text);
        if (c.got < Number(n)) return;
        chunks.delete(trial);
        let data = null;
        let err = '';
        const tJoin = clock();
        const whole = c.parts.join('');
        try {
            data = JSON.parse(whole);
        } catch (e) {
            err = 'JSON.parse: ' + String((e && e.message) || e);
        }
        const t1 = clock();
        answer('data|' + trial, { at: t1, firstAt: c.firstAt, decodeMs: t1 - tJoin, data, sum, err, bytes: whole.length, parts: Number(n) });
    });
    engine.on('SpeedTest_Table', (trial, sum, table) => {
        const t0 = clock();
        answer('data|' + trial, { at: t0, firstAt: t0, decodeMs: 0, data: table, sum, err: '' });
    });
}

// ---------------------------------------------------------------------------------------------
// Numbers
// ---------------------------------------------------------------------------------------------
function median(list) {
    if (!list.length) return NaN;
    const c = list.slice().sort((a, b) => a - b);
    return c[(c.length - 1) >> 1];
}

function max(list) {
    return list.length ? Math.max(...list) : NaN;
}

function ms(v) {
    return Number.isFinite(v) ? (v < 10 ? v.toFixed(2) : v.toFixed(1)) : '-';
}

function spread(list) {
    return `${ms(median(list))}/${ms(max(list))}`;
}

// ---------------------------------------------------------------------------------------------
// Reading rows from the DataStore, as a mod on the page would
// ---------------------------------------------------------------------------------------------
function get(context, prop) {
    try {
        return DS.getValue(context, prop);
    } catch (e) {
        return undefined;
    }
}

function readEach(rows, fields, genesOf) {
    const out = new Array(rows.length);
    let found = 0;
    for (let r = 0; r < rows.length; r++) {
        const c = rows[r];
        const a = {};
        for (const f of fields) {
            const v = get(c, f);
            a[f] = v;
            if (v !== undefined) found++;
        }
        const g = {};
        const gc = genesOf(c);
        for (let i = 0; i < gc.length; i++) {
            const v = get(gc[i], 'value');
            g[i] = v;
            if (v !== undefined) found++;
        }
        a.genetics = g;
        out[r] = a;
    }
    return { out, found };
}

function readBatch(rows, fields, genesOf) {
    const out = new Array(rows.length);
    let found = 0;
    let shape = '';
    for (let r = 0; r < rows.length; r++) {
        const c = rows[r];
        let vals;
        try {
            vals = DS.getValues(c, fields);
        } catch (e) {
            vals = undefined;
        }
        if (!shape) shape = Array.isArray(vals) ? 'array' : typeof vals;
        const a = {};
        for (let i = 0; i < fields.length; i++) {
            const v = Array.isArray(vals) ? vals[i] : (vals ? vals[fields[i]] : undefined);
            a[fields[i]] = v;
            if (v !== undefined) found++;
        }
        const g = {};
        const gc = genesOf(c);
        for (let i = 0; i < gc.length; i++) {
            const v = get(gc[i], 'value');
            g[i] = v;
            if (v !== undefined) found++;
        }
        a.genetics = g;
        out[r] = a;
    }
    return { out, found, shape };
}

// the rows of a list context, through the game's own collection class (one per run)
async function rowsOf(me, context, n, maxFrames) {
    if (me.collection) {
        try {
            me.collection.dispose();
        } catch (e) { /* gone */ }
    }
    me.collection = new DataStoreCollection(context);
    for (let i = 0; i <= maxFrames; i++) {
        const rows = me.collection._source.slice();
        if (rows.length >= n) return { rows, frames: i };
        await frames(1);
    }
    return { rows: me.collection._source.slice(), frames: -1 };
}

// ---------------------------------------------------------------------------------------------
// One run: the cases in order of size, the biggest last (copied to the clipboard first). Each run
// keeps its own state (me): a stopped run may still be waiting for an answer when the next run
// starts, and must then report nothing more.
// ---------------------------------------------------------------------------------------------
let current = null;

async function quietThen(me, caseName) {
    send('SpeedTest_Win', `${me.run}|${caseName}|quiet`);
    windowStart();
    await frames(QUIET_FRAMES);
    const quiet = windowMax;
    if (!me.stopped) send('SpeedTest_Win', `${me.run}|${caseName}|case`);
    windowStart();
    return quiet;
}

function caseDone(me, caseName, ok, text) {
    if (me.stopped) return;
    send('SpeedTest_Case', `${me.run}|${caseName}|${ok ? 'ok' : 'fail'}|${field(text)}`);
    me.done++;
    if (!ok) me.failed++;
}

async function screenCases(me, n) {
    const each = `screen-each ${n}`;
    const batch = `screen-batch ${n}`;
    send('SpeedTest_Write', `${me.run}|${n}|${each}`);
    const w = await waitFor('written|' + me.run, ANSWER_MS);
    if (me.stopped) return;
    if (!w || w.ms < 0) {
        caseDone(me, each, false, w ? `Lua could not write the list: ${w.err}` : `no answer to the write in ${ANSWER_MS / 1000} s`);
        caseDone(me, batch, false, 'skipped: no list');
        return;
    }
    const got = await rowsOf(me, [ROOT, 'list'], n, LIST_FRAMES);
    if (me.stopped) return;
    if (got.rows.length !== n) {
        caseDone(me, each, false, `the list showed ${got.rows.length} of ${n} rows after ${LIST_FRAMES} frames`);
        caseDone(me, batch, false, 'skipped: list incomplete');
        return;
    }
    const genesOf = c => GENES.map(g => c.concat(['genetics', g]));
    for (const [name, read] of [[each, readEach], [batch, readBatch]]) {
        const quiet = await quietThen(me, name);
        const times = [];
        let found = 0;
        let shape = '';
        let ids = 0;
        for (let r = 0; r < REPEATS(n) && !me.stopped; r++) {
            await frames(GAP_FRAMES);
            const t0 = clock();
            const res = read(got.rows, FIELDS, genesOf);
            times.push(clock() - t0);
            found = res.found;
            shape = res.shape || shape;
            ids = res.out.reduce((sum, x) => sum + (Number(x.id) || 0), 0);
        }
        await frames(1);
        if (me.stopped) return;
        const expect = n * (FIELDS.length + GENES.length);
        const ok = found === expect && ids === 100000 * n + n * (n + 1) / 2;
        caseDone(me, name, ok, `${n} rows: read ${spread(times)} ms (median/max of ${times.length}); `
            + `${found}/${expect} values found${shape ? `; getValues gives ${shape}` : ''}; list showed ${got.frames} frame(s) after the write; `
            + `longest page frame ${ms(windowMax)} ms (quiet ${ms(quiet)} ms)`);
    }
}

async function luaCase(me, format, n) {
    const name = `${format} ${n}`;
    const quiet = await quietThen(me, name);
    const total = [];
    const decode = [];
    const spreadMs = [];
    const frameCounts = [];
    let checked = 0;
    let shape = '';
    let fail = '';
    for (let r = 0; r < REPEATS(n) && !me.stopped; r++) {
        await frames(GAP_FRAMES);
        const trial = `${me.run}.${format}.${n}.${r}`;
        const f0 = frameCount;
        const t0 = clock();
        send('SpeedTest_Ask', `${me.run}|${trial}|${n}|${format}|${name}`);
        const a = await waitFor('data|' + trial, ANSWER_MS);
        if (me.stopped) return;
        if (!a) {
            fail = `no answer in ${ANSWER_MS / 1000} s (trial ${r + 1})`;
            break;
        }
        const { list, shape: arrived } = asArray(a.data);
        const c = check(list, a.sum);
        const t1 = clock();
        total.push(t1 - t0);
        decode.push(a.decodeMs + (t1 - a.at));
        spreadMs.push(a.at - a.firstAt);
        frameCounts.push(frameCount - f0);
        if (c.ok) checked++;
        shape = arrived;
        if (a.err) fail = a.err;
        if (!c.ok && !fail) fail = `check failed: ids ${c.sum} (want ${a.sum}), ${c.found} of ${list.length * (FIELDS.length + GENES.length)} values`;
    }
    await frames(1);
    if (me.stopped) return;
    const ok = !fail && checked === total.length && total.length === REPEATS(n);
    caseDone(me, name, ok, `${n} animals: to data ${spread(total)} ms (median/max of ${total.length}); page decode ${spread(decode)} ms`
        + (format === 'chunks' ? `, first to last chunk ${spread(spreadMs)} ms` : '')
        + `; ${frameCounts.length ? median(frameCounts) : '-'} frame(s) to data (median); checked ${checked}/${total.length}`
        + (format === 'table' && shape ? `; arrived as ${shape}` : '')
        + `; longest page frame ${ms(windowMax)} ms (quiet ${ms(quiet)} ms)` + (fail ? `; ${fail}` : ''));
}

async function startRun(run) {
    if (current && !current.stopped && !current.finished) return;
    const me = { run, done: 0, failed: 0, stopped: false, finished: false, startedAt: clock(), collection: null };
    current = me;
    try {
        for (const n of SIZES) {
            if (n === SIZES[SIZES.length - 1]) send('SpeedTest_Copy', `before size ${n}`);
            await screenCases(me, n);
            for (const format of ['json', 'chunks', 'table']) {
                if (me.stopped) break;
                if (format === 'table' && n === SIZES[SIZES.length - 1]) send('SpeedTest_Copy', `before table ${n}`);
                await luaCase(me, format, n);
            }
            if (me.stopped) break;
        }
    } catch (e) {
        me.failed++;
        report('X14', `page (${where()})`, 'fail', `run ${run} stopped by an error: ${String((e && e.message) || e)}`);
    }
    if (me.collection) {
        try {
            me.collection.dispose();
        } catch (e) { /* gone */ }
        me.collection = null;
    }
    me.finished = true;
    if (!me.stopped) {
        send('SpeedTest_Done', `${run}|${me.failed ? 'fail' : 'ok'}|${me.done} cases, ${me.failed} failed, `
            + `${((clock() - me.startedAt) / 1000).toFixed(0)} s on the page clock`);
    }
}

// ---------------------------------------------------------------------------------------------
// The game's own lists, read when they show and no run is going
// ---------------------------------------------------------------------------------------------
const gameLists = [];

function watchLists() {
    for (const l of GAME_LISTS[where()] || []) {
        try {
            gameLists.push({ ...l, col: new DataStoreCollection(l.context), lastN: -1, lastAt: 0, busy: false });
        } catch (e) {
            report('X14', `screen list ${l.name} (${where()})`, 'fail', `could not watch the list: ${String((e && e.message) || e)}`);
        }
    }
    setInterval(checkLists, LIST_EVERY_MS);
}

// a run started while a read waited for frames: the read stops, so it
// doesn't add its frames to the run's (0.1.1, review of PR #9)
const runGoing = () => current && !current.finished;

async function checkLists() {
    if (runGoing()) return;
    for (const l of gameLists) {
        if (l.busy) continue;
        const rows = l.col._source.slice();
        if (!rows.length) continue;
        if (rows.length === l.lastN && clock() - l.lastAt < LIST_AGAIN_MS) continue;
        l.busy = true;
        try {
            const times = [];
            let found = 0;
            for (let r = 0; r < LIST_REPEATS; r++) {
                await frames(GAP_FRAMES);
                if (runGoing()) return;
                const t0 = clock();
                const res = readEach(rows, l.fields, l.genes);
                times.push(clock() - t0);
                found = res.found;
            }
            await frames(1);
            if (runGoing()) return;
            const per = l.fields.length + 4;
            l.lastN = rows.length;
            l.lastAt = clock();
            report('X14', `screen list ${l.name} (${where()})`, 'info', `${rows.length} rows of the game's own list: read ${spread(times)} ms `
                + `(median/max of ${times.length}, getValue per field); ${found}/${rows.length * per} values found; `
                + `${ms(median(times) / rows.length * 1000)} us a row`);
        } catch (e) {
            report('X14', `screen list ${l.name} (${where()})`, 'fail', `read failed: ${String((e && e.message) || e)}`);
        } finally {
            l.busy = false;
        }
    }
}

// ---------------------------------------------------------------------------------------------
function start() {
    if (typeof engine === 'undefined' || typeof engine.on !== 'function') return;
    listen();
    requestAnimationFrame(onFrame);
    watchLists();
    report('X14', `page (${where()})`, 'ok', `SpeedTest page ${VERSION} running; clock ${typeof performance !== 'undefined' && performance.now ? 'performance.now' : 'Date.now'}`);
}

start();
