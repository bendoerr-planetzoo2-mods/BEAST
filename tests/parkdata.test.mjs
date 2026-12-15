// BEAST's park data on the park page (js/beast/parkdata.js; phase 4 plan 5d E5; Zoo Breeding Master release 1 plan B8):
// a subscription asks Lua with the mod's groups; the parts of a snapshot are joined and given to every subscriber,
// after the event's handler; a new seq starts over; a mod's last unsubscribe tells Lua; bad fields and a failing
// subscriber.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createParkData, GROUPS, MAX_ERRORS } from '../packs/BEAST/UI/UIGameface/js/beast/parkdata.js';

function setup() {
    const sent = [];
    const reports = [];
    const queue = [];
    const park = createParkData({
        trigger: (name, value) => sent.push([name, value]),
        report: (m, s, t) => reports.push(`${m} ${s} ${t}`),
        defer: fn => queue.push(fn),
    });
    const flush = () => { while (queue.length) queue.shift()(); };
    return { park, sent, reports, flush };
}

const parts = (seq, text, n) => {
    const size = Math.ceil(text.length / n);
    return Array.from({ length: n }, (_, i) => ({ seq, part: i + 1, parts: n, text: text.slice(i * size, (i + 1) * size) }));
};

test('a subscription asks Lua with the mod\'s groups and watch; the last unsubscribe ends the mod\'s asks', () => {
    const s = setup();
    assert.deepEqual(GROUPS, ['list', 'genes', 'parents', 'bonds', 'growth']);
    const off1 = s.park.subscribe(['genes'], () => {}, 'Zbm');
    const off2 = s.park.subscribe(['parents', 'bonds'], () => {}, 'Zbm', { watch: false });
    assert.deepEqual(s.sent, [['BEAST_ParkAsk', 'Zbm\tlist,genes\t1'], ['BEAST_ParkAsk', 'Zbm\tlist,genes,parents,bonds\t1']]);
    off1();
    assert.deepEqual(s.sent.at(-1), ['BEAST_ParkAsk', 'Zbm\tlist,parents,bonds\t0']);
    off2();
    assert.deepEqual(s.sent.at(-1), ['BEAST_ParkAsk', 'Zbm\t-']);
    off2();
    assert.equal(s.sent.length, 4, 'ending twice says nothing more');
    s.park.subscribe([], () => {}, 'Other');
    s.park.refresh('Other');
    assert.deepEqual(s.sent.slice(-2), [['BEAST_ParkAsk', 'Other\tlist\t1'], ['BEAST_ParkAsk', 'Other\tlist\t1']]);
});

test('a snapshot\'s parts, joined and read, go to every subscriber after the handler; rows has the last', () => {
    const s = setup();
    const got = [];
    s.park.subscribe(['genes'], ({ seq, snapshot }) => got.push(`a ${seq} ${snapshot.animals.length}`), 'Zbm');
    s.park.subscribe([], ({ seq }) => got.push(`b ${seq}`), 'Gl');
    const json = JSON.stringify({ v: 1, seq: 4, scope: 'park', animals: [{ id: '1', name: 'Hondo' }, { id: '2', name: 'Zuri' }] });
    const p = parts(4, json, 3);
    s.park.onChunk(p[2]);
    s.park.onChunk(p[0]);
    assert.equal(got.length, 0, 'not whole yet');
    s.park.onChunk(p[1]);
    assert.equal(got.length, 0, 'whole: given after the event\'s handler, not inside it');
    s.flush();
    assert.deepEqual(got, ['a 4 2', 'b 4']);
    assert.equal(s.park.latest().snapshot.animals[1].name, 'Zuri');
    assert.equal(s.park.latest().seq, 4);
    assert.deepEqual(s.park.stats(), { mods: ['Zbm', 'Gl'], received: 1, seq: 4, animals: 2 });
});

test('a newer seq starts over; an older or a broken one is left; bad parts are ignored', () => {
    const s = setup();
    const got = [];
    s.park.subscribe([], ({ seq }) => got.push(seq), 'Zbm');
    const a = parts(5, JSON.stringify({ seq: 5, animals: [] }), 2);
    const b = parts(6, JSON.stringify({ seq: 6, animals: [] }), 2);
    s.park.onChunk(a[0]);
    s.park.onChunk(b[0]);
    s.park.onChunk(a[1]);
    s.park.onChunk(b[1]);
    s.flush();
    assert.deepEqual(got, [6], 'seq 6 replaced the unfinished 5');
    s.park.onChunk(parts(3, '{}', 1)[0]);
    s.flush();
    assert.deepEqual(got, [6], 'an older seq is left');
    s.park.onChunk({ seq: 7, part: 1, parts: 1, text: '{not json' });
    s.flush();
    assert.ok(s.reports.some(r => r.startsWith('BEAST fail park data: snapshot 7 isn\'t JSON')));
    for (const bad of [null, 'x', { seq: 8, part: 2, parts: 1, text: '' }, { seq: 8, part: 1, parts: 0, text: '' }, { seq: 8.5, part: 1, parts: 1, text: '{}' }]) s.park.onChunk(bad);
    s.flush();
    assert.deepEqual(got, [6]);
});

test('bad subscriptions are refused, reported; a failing subscriber is dropped after MAX_ERRORS, the others kept', () => {
    const s = setup();
    assert.equal(s.park.subscribe(['genes', 'teeth'], () => {}, 'Zbm'), null);
    assert.ok(s.reports.at(-1).includes('no such field group: teeth'));
    assert.equal(s.park.subscribe(['genes'], 'fn', 'Zbm'), null);
    assert.equal(s.park.subscribe(['genes'], () => {}, ''), null);
    assert.equal(s.sent.length, 0, 'nothing asked');
    let good = 0;
    s.park.subscribe([], () => { throw new Error('bad'); }, 'Bad');
    s.park.subscribe([], () => { good += 1; }, 'Good');
    for (let seq = 1; seq <= MAX_ERRORS + 1; seq++) {
        s.park.onChunk({ seq, part: 1, parts: 1, text: JSON.stringify({ seq, animals: [] }) });
        s.flush();
    }
    assert.equal(good, MAX_ERRORS + 1);
    assert.deepEqual(s.reports.slice(-2), ['Bad error park data subscriber: bad', `Bad error park data subscriber dropped after ${MAX_ERRORS} errors; last: bad`]);
});
