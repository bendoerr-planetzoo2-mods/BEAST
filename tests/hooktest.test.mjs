// Node test of HookTestB's page store probe (lab/p2/HookTest/HookTestB/.../pagestore.js; phase 2 step 4a,
// review point A): with the real page store (storecore.js), it reports the slot at load, writes it once with
// pageWrites one higher and the 64-bit id exact, and reports Lua's answer: ok, or the reason.
// Run from the repo root:  node --test "tests/**/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createStores } from '../packs/BEAST/UI/UIGameface/js/beast/storecore.js';
import { startPageStore } from '../lab/p2/HookTest/HookTestB/UI/UIGameface/js/mods/hooktestb/pagestore.js';

function fake() {
    const sent = [];
    const reports = [];
    const timers = [];
    const stores = createStores({
        trigger: l => sent.push(l),
        // only the page store's own 0 ms steps run here; its 10 s no-answer limit never fires
        setTimeout: (fn, n) => { if (!n) timers.push(fn); return timers.length; },
        clearTimeout: () => {},
        report: (m, s, t) => reports.push(`${m} ${s} ${t}`),
    });
    const run = () => { while (timers.length) timers.shift()(); };
    const settle = () => new Promise(r => setImmediate(r));
    const report = (m, s, t) => reports.push(`${m} ${s} ${t}`);
    return { stores, sent, reports, run, settle, report };
}

const LUA = '{"closes"=0,"fraction"=0.07,"id"=9007199254740993,"last"="none yet","runs"=2}';

test('at load it reports the slot, then writes it once, the id exact, and reports Lua\'s yes', async () => {
    const f = fake();
    startPageStore({ name: 'HookTestB', store: f.stores.handle('HookTestB') }, f.report);
    f.stores.onPush({ mod: 'HookTestB', ready: true, text: LUA });
    f.run();
    assert.equal(f.reports[0], 'HookTestB info page store ready: runs 2, page writes 0, id bigint 9007199254740993, typeof BigInt function');
    assert.equal(f.sent.length, 1);
    assert.equal(f.sent[0], 'HookTestB\t1\t{"closes"=0,"fraction"=0.07,"id"=9007199254740993,"last"="none yet","runs"=2,"pageWrites"=1}');
    f.stores.onPush({ mod: 'HookTestB', id: 1, ok: true, why: '', ready: true, text: LUA.replace('"runs"=2', '"pageWrites"=1,"runs"=2') });
    f.run();
    await f.settle();
    assert.equal(f.reports.at(-1), 'HookTestB info page store write ok: page writes 1');
    // a later push (Lua's own write) brings no second write
    f.stores.onPush({ mod: 'HookTestB', ready: false, text: '{}' });
    f.stores.onPush({ mod: 'HookTestB', ready: true, text: LUA });
    f.run();
    assert.equal(f.sent.length, 1, 'one write per page load');
});

test('a refusal is reported with its reason', async () => {
    const f = fake();
    startPageStore({ name: 'HookTestB', store: f.stores.handle('HookTestB') }, f.report);
    f.stores.onPush({ mod: 'HookTestB', ready: true, text: '{"runs"=1}' });
    f.run();
    f.stores.onPush({ mod: 'HookTestB', id: 1, ok: false, why: 'mods are off (BEAST\'s fail-safe, 4.18)', ready: true, text: '{"runs"=1}' });
    f.run();
    await f.settle();
    assert.equal(f.reports.at(-1), 'HookTestB warn page store write refused: mods are off (BEAST\'s fail-safe, 4.18)');
});

test('a handle without a store is reported, nothing written', () => {
    const f = fake();
    startPageStore({ name: 'HookTestB', store: null }, f.report);
    assert.equal(f.reports[0], 'HookTestB warn page store: the handle has no store');
    assert.equal(f.sent.length, 0);
});
