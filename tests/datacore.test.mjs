// Test js/beast/datacore.js: one shared read of the Market and Storage lists.
//
// As in the game, a change removes every row, then adds every row; a row's id is its slot; and
// values can change without an event. ROW_MS and VALUE_MS were measured in the game.
//
// Usage: node --test tests/datacore.test.mjs

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createData, SCREENS, SLICE_MS, EMPTY_MS, REREAD_MS, MAX_ERRORS, KEY_FIELDS, STATS_MS } from '../packs/BEAST/UI/UIGameface/js/beast/datacore.js';

const FRAME_MS = 16;
const ROW_MS = 0.044;
const VALUE_MS = 0.003;

function animal(n, over = {}) {
    return {
        species: `[Animal_S${n % 7}]`, name: `[STRING_LITERAL:Value=|A${n}|]`, gender: n % 2, maturity: 2, age: `[Age:${n}]`,
        colormorphLabel: '', auctionSource: 'Frontier Zoo', source: 'Halcyon', auctionPrice: 100 + n,
        genes: { size: 0.5, longevity: (n % 12) / 12, fertility: 1, immunity: 0.75 }, ...over,
    };
}

function fakeGame() {
    let t = 0;
    const g = {
        frames: [], intervals: [], listeners: new Map(), nextId: 5272, released: [], reports: [],
        data: new Map(), lists: { market: [], storage: [] }, calls: { getValues: 0, getValue: 0, listen: 0 },
        frameCount: 0, frameMs: [],
    };
    g.now = () => t;
    g.burn = ms => { t += ms; };   // time a subscriber takes
    g.env = {
        ds: {
            getValues(ctx, names) {
                g.calls.getValues += 1;
                t += ROW_MS + (g.rowCost ? g.rowCost(ctx[ctx.length - 1]) : 0);   // a slow row, when a test asks
                const a = g.data.get(ctx.join('/'));
                const out = {};
                for (const n of names) out[n] = a ? (n === 'id' ? String(a.slot) : a[n]) : null;
                return out;
            },
            getValue(ctx, prop) {
                g.calls.getValue += 1;
                t += VALUE_MS;
                const gene = ctx[ctx.length - 1];
                const a = g.data.get(ctx.slice(0, -2).join('/'));
                return a && prop === 'value' ? a.genes[gene] : null;
            },
            listen(ctx, fn) {
                g.calls.listen += 1;
                const id = g.nextId++;
                g.listeners.set(id, { ctx, fn });
                return id;
            },
            release(id) {
                if (!g.listeners.has(id)) throw new Error(`Attempting to release an unknown DataStoreListener with ListenerID :${id}`);
                g.listeners.delete(id);
                g.released.push(id);
            },
        },
        now: () => t,
        requestFrame: fn => { g.frames.push(fn); },
        setInterval: (fn, n) => { g.intervals.push({ fn, n, next: t + n }); return g.intervals.length; },
        clearInterval: id => { g.intervals[id - 1] = null; },
        report: (mod, status, text) => { g.reports.push(`${mod} ${status} ${text}`); },
    };
    function fire(screen, kind, child, index) {
        for (const l of [...g.listeners.values()]) if (l.ctx.join('/') === SCREENS[screen].join('/')) l.fn(kind, child, index);
    }
    // Removes every row, last first
    g.clear = screen => {
        const list = g.lists[screen];
        for (let i = list.length - 1; i >= 0; i--) {
            const ctx = list[i];
            g.data.delete(ctx.join('/'));
            fire(screen, 'Removed', ctx, -1);
        }
        g.lists[screen] = [];
    };
    // Adds every row
    g.fill = (screen, animals) => {
        g.lists[screen] = [];
        animals.forEach((a, i) => {
            const ctx = SCREENS[screen].concat([`animal_${i}`]);
            g.data.set(ctx.join('/'), { ...a, slot: i });
            g.lists[screen].push(ctx);
            fire(screen, 'Added', ctx, -1);
        });
    };
    g.redraw = (screen, animals) => { g.clear(screen); g.fill(screen, animals); };
    g.setValue = (screen, slot, field, v) => { g.data.get(SCREENS[screen].concat([`animal_${slot}`]).join('/'))[field] = v; };
    // Runs the frames and intervals due in this time
    g.advance = ms => {
        const end = t + ms;
        while (t < end) {
            t += FRAME_MS;
            const due = g.frames;
            g.frames = [];
            for (const fn of due) {
                const t0 = t;
                fn();
                g.frameMs.push(t - t0);
                g.frameCount += 1;
            }
            for (const iv of g.intervals) {
                if (iv && t >= iv.next) {
                    iv.next = t + iv.n;
                    iv.fn();
                }
            }
        }
    };
    return g;
}

function setup() {
    const g = fakeGame();
    const d = createData(g.env);
    const notices = [];
    return { g, d, notices, on: (screen, fields = []) => d.subscribe(screen, fields, n => notices.push({ screen, ...n }), 'Test') };
}

const animals = n => Array.from({ length: n }, (_, i) => animal(i));

test('nothing listens to the game until a mod asks, then one listener for each list', () => {
    const { g, d } = setup();
    assert.equal(g.calls.listen, 0);
    d.rows('market');
    d.rows('market');
    assert.equal(g.calls.listen, 1);
    d.subscribe('storage', [], () => {}, 'Test');
    assert.equal(g.calls.listen, 2);
});

test('reading 250 rows is spread over frames, each at most one row over SLICE_MS, and finishes once', () => {
    const { g, d, notices, on } = setup();
    on('storage');
    g.fill('storage', animals(250));
    g.advance(2000);
    const done = notices.filter(n => n.complete);
    assert.equal(done.length, 1, 'one notice says the read finished');
    assert.equal(notices.filter(n => !n.complete).length, 1, 'one notice says it began');
    const r = d.rows('storage');
    assert.equal(r.complete, true);
    assert.equal(r.rows.length, 250);
    const reading = g.frameMs.filter(ms => ms > 0);
    assert.ok(reading.length >= 4, `the read took ${reading.length} frames`);
    const oneRow = ROW_MS + 4 * VALUE_MS;
    for (const ms of reading) assert.ok(ms <= SLICE_MS + oneRow + 1e-9, `one frame read for ${ms.toFixed(3)} ms`);
    assert.equal(g.calls.getValues, 250, 'one getValues for each row');
    assert.deepEqual(done[0].changed.length, 250, 'every row is new');
});

test('an animal keeps its key when a sort moves it to another slot', () => {
    const { g, d, on } = setup();
    on('storage', ['id']);
    const list = animals(5);
    g.fill('storage', list);
    g.advance(200);
    const before = new Map(d.rows('storage').rows.map(r => [r.values.name, r]));
    g.redraw('storage', [...list].reverse());
    g.advance(200);
    const after = d.rows('storage').rows;
    assert.equal(after[0].values.id, '0', 'slot 0 still has the ID "0"');
    assert.equal(after[0].values.name, list[4].name, 'it holds another animal');
    for (const row of after) {
        const old = before.get(row.values.name);
        assert.equal(row.key, old.key, `${row.values.name} keeps its key`);
    }
    assert.equal(after.filter(row => row.slot !== before.get(row.values.name).slot).length, 4, 'four animals moved');
    assert.ok(after[0].key.startsWith('[Animal_S4]|[STRING_LITERAL:Value=|A4|]|'), 'the key comes from the values');
});

test('if the list changes during a read, the read starts again, so two orders never mix', () => {
    const { g, d, notices, on } = setup();
    on('storage');
    const list = animals(250);
    g.fill('storage', list);
    g.advance(3 * FRAME_MS);
    const partial = d.rows('storage');
    assert.equal(partial.complete, false);
    assert.ok(partial.rows.length > 0 && partial.rows.length < 250, `partly read: ${partial.rows.length} rows`);
    const epoch = partial.epoch;
    const sorted = [...list].reverse();
    g.redraw('storage', sorted);
    const mid = d.rows('storage');
    assert.equal(mid.epoch, epoch + 1, 'the change starts a new read');
    assert.equal(mid.rows.length, 0, "the old order's rows are gone at once");
    g.advance(2000);
    const r = d.rows('storage');
    assert.equal(r.complete, true);
    assert.deepEqual(r.rows.map(x => x.values.name), sorted.map(a => a.name), 'every row is in the new order');
    assert.equal(notices.filter(n => n.complete).length, 1, 'only the new read finishes');
});

test('when the Market empties and refills 1.3 s later, that counts as one change', () => {
    const { g, d, notices, on } = setup();
    on('market');
    const list = animals(12);
    g.fill('market', list);
    g.advance(200);
    const epoch = d.rows('market').epoch;
    notices.length = 0;
    g.clear('market');
    g.advance(1300);
    assert.equal(notices.filter(n => n.complete).length, 0, "the empty list isn't reported as finished");
    assert.equal(d.rows('market').complete, false);
    g.fill('market', [...list].reverse());
    g.advance(200);
    assert.equal(d.rows('market').epoch, epoch + 1, 'the removes and the adds are one change');
    const done = notices.filter(n => n.complete);
    assert.equal(done.length, 1);
    assert.deepEqual(done[0].changed, [], "the same animals in a new order aren't changes");
});

test('a list that stays empty for EMPTY_MS counts as closed, and its rows count as new when it opens again', () => {
    const { g, d, notices, on } = setup();
    on('market');
    const list = animals(12);
    g.fill('market', list);
    g.advance(200);
    notices.length = 0;
    g.clear('market');
    g.advance(EMPTY_MS - 200);
    assert.equal(notices.filter(n => n.complete).length, 0);
    g.advance(400);
    const done = notices.filter(n => n.complete);
    assert.equal(done.length, 1, 'one notice says the closed list is finished');
    assert.equal(d.rows('market').rows.length, 0);
    g.fill('market', list);
    g.advance(200);
    assert.equal(notices.filter(n => n.complete).pop().changed.length, 12, 'every row is new when it opens again');
});

test("a list that doesn't change is read again only every 10 s, and that finds changes without an event", () => {
    const { g, d, notices, on } = setup();
    on('storage', ['age']);
    g.fill('storage', animals(40));
    g.advance(500);
    const calls = g.calls.getValues;
    notices.length = 0;
    g.advance(2 * REREAD_MS + 5000);
    assert.equal(d.stats().rereads, 2, 'read again every REREAD_MS');
    assert.equal(g.calls.getValues - calls, 80, 'nothing else is read');
    assert.equal(notices.length, 0, 'no notice when nothing changed');
    g.setValue('storage', 3, 'age', '[Age:99]');
    g.advance(REREAD_MS + 1500);
    const n = notices.pop();
    assert.equal(n.complete, true);
    assert.equal(n.changed.length, 1, 'the next read reports the changed row');
    assert.equal(n.changed[0], d.rows('storage').rows[3].key);
    assert.equal(d.rows('storage').rows[3].values.age, '[Age:99]');
});

test("the key includes the list's source field, and identical animals are numbered #2 and up", () => {
    assert.ok(KEY_FIELDS.market.includes('auctionSource') && KEY_FIELDS.storage.includes('source'));
    const { g, d, on } = setup();
    on('storage');
    const twin = animal(1);
    const other = animal(2);
    g.fill('storage', [twin, other, { ...twin }]);
    g.advance(200);
    const keys = d.rows('storage').rows.map(r => r.key);
    assert.equal(keys[2], `${keys[0]}#2`);
    assert.notEqual(keys[1], keys[0]);
});

test('a field inside another value can be read, and adding a field reads the list again', () => {
    const { g, d, notices, on } = setup();
    on('market', ['genetics/longevity/value']);
    g.fill('market', animals(6));
    g.advance(200);
    assert.equal(d.rows('market').rows[5].values['genetics/longevity/value'], 5 / 12);
    notices.length = 0;
    on('market', ['auctionPrice']);
    g.advance(200);
    const n = notices.pop();
    assert.equal(n.complete, true);
    assert.equal(n.changed.length, 6, 'every row gained a value');
    assert.equal(d.rows('market').rows[2].values.auctionPrice, 102);
});

test('a subscriber that throws is dropped after MAX_ERRORS errors, and the others still hear', () => {
    const { g, d, notices, on } = setup();
    let calls = 0;
    d.subscribe('market', [], () => { calls += 1; throw new Error('boom'); }, 'Bad');
    on('market');
    for (let i = 0; i < MAX_ERRORS + 1; i++) {
        g.redraw('market', animals(3 + i));
        g.advance(200);
    }
    assert.equal(calls, MAX_ERRORS);
    assert.equal(g.reports.filter(r => r.startsWith('Bad fail')).length, 2, 'the first error and the drop are reported');
    assert.equal(notices.filter(n => n.complete).length, MAX_ERRORS + 1);
});

test('stop() releases each listener once, and a release that throws is reported', () => {
    const { g, d } = setup();
    d.rows('market');
    d.rows('storage');
    assert.equal(d.stop(), 2);
    assert.equal(g.released.length, 2);
    assert.equal(d.stop(), 0);
    assert.equal(g.released.length, 2);
    assert.deepEqual(d.rows('market'), { rows: [], complete: false, epoch: 0 }, 'nothing more comes after stop()');

    const h = setup();
    h.d.rows('market');
    h.g.listeners.clear();                 // releasing it now throws
    assert.doesNotThrow(() => h.d.stop());
    assert.ok(h.g.reports.some(r => r.includes('unknown DataStoreListener')));
});

test('an unknown list is reported, and nothing throws', () => {
    const { g, d } = setup();
    const off = d.subscribe('zoo', [], () => {}, 'Test');
    assert.equal(typeof off, 'function');
    assert.ok(g.reports.some(r => r.includes('no such list')));
    assert.deepEqual(d.rows('zoo'), { rows: [], complete: false, epoch: 0 });
});

test("a list that can't be read is reported once, and the same rows don't count as changed afterwards", () => {
    const { g, d, notices, on } = setup();
    on('market');
    const list = animals(3);
    g.fill('market', list);
    g.advance(200);
    const keys = d.rows('market').rows.map(r => r.key);
    notices.length = 0;
    const real = g.env.ds.getValues;
    g.env.ds.getValues = () => { throw new Error('no data store'); };
    const realValue = g.env.ds.getValue;
    g.env.ds.getValue = () => { throw new Error('no data store'); };
    g.redraw('market', list);
    g.advance(200);
    assert.equal(notices.filter(n => n.complete).length, 0, 'a list without keys is never reported as finished');
    assert.equal(d.rows('market').complete, false);
    assert.equal(d.rows('market').rows.length, 0, 'no rows are handed out without a key');
    const warn = g.reports.filter(r => r.includes('rows unreadable'));
    assert.equal(warn.length, 1);
    assert.match(warn[0], /3 of 3 rows unreadable \(no data store\).*no row could be keyed/);
    g.advance(REREAD_MS + 1500);
    assert.equal(g.reports.filter(r => r.includes('rows unreadable')).length, 1, 'it tries again but reports it once');
    assert.equal(d.state('market').retry, true);
    g.env.ds.getValues = real;
    g.env.ds.getValue = realValue;
    g.advance(REREAD_MS + 1500);
    const done = notices.filter(n => n.complete);
    assert.equal(done.length, 1, 'the list finishes once it can be read again');
    assert.deepEqual(d.rows('market').rows.map(r => r.key), keys, "the rows have the animals' own keys");
    assert.deepEqual(done[0].changed, [], 'nothing counts as changed, because the old keys were kept');
});

test('a key field the game no longer gives is reported once, and the list still reads', () => {
    const { g, d, notices, on } = setup();
    on('market');
    g.fill('market', animals(4).map(a => ({ ...a, auctionSource: undefined })));
    g.advance(200);
    assert.equal(notices.filter(n => n.complete).length, 1);
    assert.equal(new Set(d.rows('market').rows.map(r => r.key)).size, 4, 'the other fields still tell the animals apart');
    const warn = g.reports.filter(r => r.includes('key field(s) missing'));
    assert.equal(warn.length, 1);
    assert.match(warn[0], /market list: key field\(s\) missing: auctionSource in 4 rows/);
    g.advance(REREAD_MS + 1500);
    assert.equal(g.reports.filter(r => r.includes('key field(s) missing')).length, 1, "the next read doesn't report it again");
});

test('rows without any key field are never handed out, not even during a read', () => {
    const { g, d, notices, on } = setup();
    on('market');
    const blank = { species: undefined, name: undefined, gender: undefined, colormorphLabel: undefined, auctionSource: undefined,
        genes: { size: undefined, longevity: undefined, fertility: undefined, immunity: undefined } };
    g.fill('market', Array.from({ length: 250 }, () => ({ ...blank })));
    g.advance(2 * FRAME_MS);
    assert.equal(d.rows('market').rows.length, 0, 'nothing is handed out during the read');
    assert.equal(d.rowAt('market', SCREENS.market.concat(['animal_0']).join('/')), null);
    g.advance(2000);
    assert.equal(notices.filter(n => n.complete).length, 0);
    assert.equal(d.rows('market').rows.length, 0);
    assert.ok(g.reports.some(r => r.includes('no row could be keyed')));
});

test("one mod can't change the rows another mod reads", () => {
    const { g, d, notices, on } = setup();
    on('market');
    g.fill('market', animals(3));
    g.advance(200);
    const r = d.rows('market');
    assert.throws(() => { r.rows[0].values.name = 'X'; }, TypeError, 'writing to a row throws');
    r.rows.reverse();
    assert.equal(d.rows('market').rows[0].values.name, animals(3)[0].name, "changing the returned list doesn't change BEAST's");
    notices.length = 0;
    g.advance(REREAD_MS + 1500);
    assert.equal(notices.length, 0, 'the next read finds nothing changed');
});

test('read times go to Lua every STATS_MS, and a quiet period is added to the next report', () => {
    const { g, on } = setup();
    on('market');
    g.fill('market', animals(100));
    g.advance(STATS_MS + 1000);
    const lines = () => g.reports.filter(r => r.startsWith('BEAST datatiming '));
    assert.equal(lines().length, 1, lines().join(' | '));
    const m = lines()[0].match(/^BEAST datatiming window=(\d+) reads=(\d+) rereads=(\d+) rows=(\d+) sliceMs=([\d.]+) sliceMax=([\d.]+) subMs=([\d.]+) subMax=([\d.]+) subMod=(\S+) rowReadMax=([\d.]+) sliceMaxRows=(\d+) sliceMaxReadMs=([\d.]+)$/);
    assert.ok(m, lines()[0]);
    assert.ok(Number(m[1]) >= STATS_MS);
    assert.equal(Number(m[2]), 1, 'one read');
    assert.equal(Number(m[4]), 100, '100 rows read');
    assert.ok(Number(m[5]) > 0 && Number(m[6]) > 0 && Number(m[6]) <= Number(m[5]));
    // The re-read falls in the next window
    g.advance(STATS_MS + 1000);
    assert.equal(lines().length, 2);
    assert.match(lines()[1], / reads=0 rereads=1 rows=100 /);
    // No rows, so no line
    g.clear('market');
    g.advance(STATS_MS);
    const n = lines().length;
    g.advance(3 * STATS_MS);
    assert.equal(lines().length, n, 'no report while nothing is read: ' + lines().slice(2).join(' | '));
    g.fill('market', animals(10));
    g.advance(2000);
    assert.equal(lines().length, n + 1, 'the next read is reported');
    assert.match(lines().at(-1), / reads=1 rereads=0 rows=10 /);
    assert.ok(Number(lines().at(-1).match(/window=(\d+)/)[1]) > 3 * STATS_MS, 'its period includes the quiet time: ' + lines().at(-1));
});

test("a subscriber's time counts for its mod, not for the read", () => {
    const g = fakeGame();
    const d = createData(g.env);
    let tBurn = 0;
    d.subscribe('market', [], n => { if (n.complete) g.burn(3); tBurn += 1; }, 'Slow Mod');
    g.fill('market', animals(50));
    g.advance(STATS_MS + 1000);
    const line = g.reports.find(r => r.startsWith('BEAST datatiming '));
    assert.ok(line, g.reports.join(' | '));
    const num = k => Number(line.match(new RegExp(` ${k}=([0-9.]+)`))[1]);
    assert.ok(num('sliceMax') < 3, `the subscriber's 3 ms isn't in the read's time: ${line}`);
    assert.ok(num('subMs') >= 3 && num('subMax') >= 3, line);
    assert.match(line, / subMod=Slow_Mod rowReadMax=[\d.]+ sliceMaxRows=\d+ sliceMaxReadMs=[\d.]+$/);
    assert.ok(tBurn > 0);
});

test("the first report's period starts with the first list, not when the script loads", () => {
    const g = fakeGame();
    const d = createData(g.env);
    g.advance(60000);                  // a minute before any mod asks
    d.subscribe('market', [], () => {}, 'Test');
    g.fill('market', animals(5));
    g.advance(STATS_MS + 1000);
    const line = g.reports.find(r => r.startsWith('BEAST datatiming '));
    assert.ok(line && Number(line.match(/window=(\d+)/)[1]) < STATS_MS + 1100, line);
});

test('a frame stops reading before the next row would take it past SLICE_MS', () => {
    const { g, notices, on } = setup();
    on('market');
    g.rowCost = () => 1.2;                       // two rows fit in SLICE_MS
    g.fill('market', animals(30));
    g.advance(2000);
    assert.ok(notices.some(n => n.complete), 'the read finished');
    const worst = Math.max(...g.frameMs);
    assert.ok(worst < SLICE_MS, `every frame is within SLICE_MS; the slowest took ${worst.toFixed(3)} ms`);
    // The report has the slowest frame's rows and read time
    g.advance(STATS_MS);
    const line = g.reports.find(r => r.startsWith('BEAST datatiming '));
    const num = k => Number(line.match(new RegExp(` ${k}=([0-9.]+)`))[1]);
    assert.equal(num('sliceMaxRows'), 2, line);
    assert.ok(num('sliceMaxReadMs') >= 2.4 && num('sliceMaxReadMs') <= num('sliceMax'), line);
});

test("one very slow row doesn't stop the read, and the report has its time", () => {
    const { g, notices, on } = setup();
    on('market');
    g.rowCost = slot => (slot === 'animal_3' ? 20 : 0);
    g.fill('market', animals(40));
    g.advance(2000);
    assert.ok(notices.some(n => n.complete), 'the read got past the 20 ms row');
    const over = g.frameMs.filter(ms => ms >= SLICE_MS);
    assert.equal(over.length, 1, `only the slow row's frame goes over SLICE_MS: ${over.map(x => x.toFixed(1)).join(', ')}`);
    g.advance(STATS_MS);
    const line = g.reports.find(r => r.startsWith('BEAST datatiming '));
    assert.ok(Number(line.match(/rowReadMax=([0-9.]+)/)[1]) >= 20, line);
});

test("a list that isn't on screen isn't read again until it shows", () => {
    const { g, d, notices, on } = setup();
    on('market');
    g.fill('market', animals(5));
    g.advance(1000);
    assert.equal(d.rows('market').complete, true);
    const reads = d.stats().reads;
    d.shown('market', false);
    g.advance(3 * REREAD_MS);
    assert.equal(d.stats().rereads, 0, "no reads every 10 s while it isn't on screen");
    g.setValue('market', 0, 'name', '[STRING_LITERAL:Value=|Changed|]');   // no event
    notices.length = 0;
    d.shown('market', true);
    assert.equal(d.rows('market').complete, false, 'the list is unfinished until it is read again');
    assert.deepEqual(notices.map(n => n.complete), [false], 'subscribers hear that it is unfinished');
    g.advance(500);
    assert.equal(d.rows('market').complete, true);
    assert.equal(d.stats().reads, reads + 1, 'the list is read once more');
    assert.equal(d.rows('market').rows[0].values.name, '[STRING_LITERAL:Value=|Changed|]', 'the value that changed meanwhile is read');
    d.shown('market', true);
    assert.equal(d.rows('market').complete, true, 'showing it twice changes nothing');
});

test('nothing is read while the hub is closed, and the list is read again when it opens', () => {
    const { g, d, notices, on } = setup();
    on('market');
    assert.equal(d.hubOpen(), true, 'the hub counts as open until Lua says otherwise');
    g.fill('market', animals(5));
    g.advance(1000);
    assert.equal(d.rows('market').complete, true);
    const reads = d.stats().reads;
    d.gate(false);
    assert.equal(d.state('market').hubOpen, false);
    g.advance(3 * REREAD_MS);
    assert.equal(d.stats().rereads, 0, 'no reads every 10 s while the hub is closed');
    g.redraw('market', animals(6));                 // a change while the page is hidden
    g.advance(2000);
    assert.equal(d.stats().reads, reads, 'nothing is read while the hub is closed');
    assert.equal(d.rows('market').complete, false, 'the change waits for the hub');
    notices.length = 0;
    d.gate(true);
    g.advance(500);
    assert.equal(d.rows('market').complete, true, 'the list is read once the hub opens');
    assert.equal(d.rows('market').rows.length, 6);
    assert.equal(d.stats().reads, reads + 1, 'it is read once');
    assert.equal(d.stats().gates, 2);
    d.gate(true);
    assert.equal(d.stats().gates, 2, 'opening it twice changes nothing');
});

test('closing the hub drops a read halfway, and opening it reads the list from the start', () => {
    const { g, d, notices, on } = setup();
    on('market');
    g.rowCost = () => 0.5;                          // 40 rows take about 8 frames
    g.fill('market', animals(40));
    g.advance(48);
    assert.equal(d.state('market').reading, true, 'a read is halfway');
    d.gate(false);
    assert.equal(d.state('market').reading, false, 'the read is dropped');
    g.advance(2000);
    assert.equal(d.rows('market').complete, false, "it doesn't finish while the hub is closed");
    const epoch = d.rows('market').epoch;
    d.gate(true);
    assert.equal(d.rows('market').epoch, epoch + 1, 'opening the hub starts a new read');
    g.advance(2000);
    assert.equal(d.rows('market').complete, true);
    assert.equal(notices.filter(n => n.complete).length, 1, 'it finishes once');
});

test('a frame stays within SLICE_MS even when slow and fast rows alternate', () => {
    const { g, notices, on } = setup();
    on('market');
    // Every third row is slow
    g.rowCost = slot => (Number(String(slot).split('_')[1]) % 3 === 0 ? 1.4 : 0.4);
    g.fill('market', animals(30));
    g.advance(2000);
    assert.ok(notices.some(n => n.complete), 'the read finished');
    const worst = Math.max(...g.frameMs);
    assert.ok(worst < SLICE_MS, `every frame is within SLICE_MS; the slowest took ${worst.toFixed(3)} ms`);
});
