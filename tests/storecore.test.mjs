// Node test of js/beast/storecore.js (phase 2 plan step 4, D3): BEAST's text form on the page (the same
// form BEAST.StoreText reads and writes), and each mod's page slot: get() right after set() gives the new
// value (Old Man 4 on draft 2); set() resolves when Lua takes the write and rejects with Lua's reason when
// Lua refuses it, get() then giving Lua's value again (Old Man on draft 2); onReady after each load.
// Run from the repo root:  node --test tests/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { serialise, parse, createStores, MAX_DEPTH, SET_MS } from '../packs/BEAST/UI/UIGameface/js/beast/storecore.js';

test('values round-trip through the text, which is printable ASCII', () => {
    const v = { dim: true, n: 2.5, neg: -1.25, tiny: 1e-7, name: 'Fola é 😀 "q" \\ \n\t', list: [1, 'a', { x: 1 }], nested: { a: { b: {} } }, off: false };
    const text = serialise(v);
    assert.match(text, /^[\x20-\x7e]*$/, text);
    assert.deepEqual(parse(text), v);
});

test('the page reads the text Lua writes: arrays for keys 1..n, objects otherwise; byte escapes as UTF-8', () => {
    assert.deepEqual(parse('{1="a",2="b"}'), ['a', 'b']);
    assert.deepEqual(parse('{1="a",3="c","k"=true}'), { 1: 'a', 3: 'c', k: true });
    assert.deepEqual(parse('{"a"=1,"b"={1=true},"c"=3.0,"d"=1e+20}'), { a: 1, b: [true], c: 3, d: 1e20 });
    assert.equal(parse('{"s"="\\195\\169\\"\\\\"}').s, 'é"\\');
    assert.equal(parse('{"s"="\\255"}').s, '�', 'a byte that is not UTF-8 reads as U+FFFD');
    assert.deepEqual(parse('{}'), {});
    assert.equal(serialise({ s: 'é' }), '{"s"="\\195\\169"}', 'UTF-8 bytes, three digits each, as Lua writes them');
});

test('numbers: safe integers as digits; past 2^63 as a float Lua reads exactly as JS wrote it', () => {
    assert.equal(serialise({ i: 2 ** 53 - 1 }), '{"i"=9007199254740991}');
    assert.equal(serialise({ b: 2 ** 64 }), '{"b"=1.8446744073709552e+19}');
    assert.equal(serialise({ f: 0.07 }), '{"f"=0.07}');
    assert.equal(serialise({ w: 3.0 }), '{"w"=3}', 'the page is type-blind: a whole number goes to Lua as an integer');
});

test('Lua\'s 64-bit ids survive a page round trip: BigInt where the page has it, else a refusal (Kitten on #25)', () => {
    const lua = '{"f"=3.0,"id"=9007199254740993,"name"="x","neg"=-9223372036854775808}';
    const v = parse(lua);
    assert.equal(typeof v.id, 'bigint');
    assert.equal(v.id, BigInt('9007199254740993'));
    assert.equal(v.neg, BigInt('-9223372036854775808'));
    assert.equal(typeof parse('{"small"=9007199254740991}').small, 'number', 'a safe integer stays a number');
    v.name = 'y';
    assert.equal(serialise(v), '{"f"=3,"id"=9007199254740993,"name"="y","neg"=-9223372036854775808}', 'the id goes back to Lua unchanged');
    assert.throws(() => serialise({ id: BigInt('9223372036854775808') }), /a BigInt past Lua's 64-bit integers can't be stored \(at id\)/);
    // a page without BigInt: the id reads rounded, and writing it is refused rather than corrupting Lua's copy
    const rounded = parse(lua, { bigint: false });
    assert.equal(rounded.id, 9007199254740992);
    rounded.name = 'y';
    assert.throws(() => serialise(rounded), /an integer past 2\^53 can't be written exactly from the page \(at id\); keep it as a string/);
    assert.throws(() => serialise({ n: 2 ** 53 }), /past 2\^53/, '2^53 itself isn\'t safe');
});

test('Lua\'s number keys stay number keys through a page round trip (Kitten on #25)', () => {
    const five = parse('{5="five",9="nine"}');
    assert.deepEqual(five, { 5: 'five', 9: 'nine' });
    five[5] = 'FIVE';
    assert.equal(serialise(five), '{5="FIVE",9="nine"}', 'written bare, not quoted');
    const ids = parse('{"byId"={9007199254740993="Fola",12="Zed"},"n"=1}');
    ids.n = 2;
    ids.byId['12'] = 'Zed2';
    assert.equal(serialise(ids), '{"byId"={12="Zed2",9007199254740993="Fola"},"n"=2}', 'a big id key stays exact, in Lua\'s own text');
    const noBig = parse('{"byId"={9007199254740993="Fola"}}', { bigint: false });
    assert.equal(serialise(noBig), '{"byId"={9007199254740993="Fola"}}', 'exact without BigInt too: the key goes back as Lua wrote it');
    const floatKey = parse('{1.5="half",-3="neg"}');
    floatKey.added = true;
    floatKey['7'] = 'page key';
    const keys = serialise(floatKey);
    assert.ok(keys.includes('1.5="half"') && keys.includes('-3="neg"'), `float and negative keys bare: ${keys}`);
    assert.ok(keys.includes('"7"="page key"') && keys.includes('"added"=true'), `keys the page adds are strings: ${keys}`);
    assert.equal(serialise({ ...parse('{12="a"}') }), '{"12"="a"}', 'a copy the mod makes loses the memory (documented)');
});

test('a page write of a slot holding a big id keeps it exact, through the handle', async () => {
    const sent = [];
    const timers = [];
    const stores = createStores({ trigger: l => sent.push(l), setTimeout: fn => { timers.push(fn); return timers.length; }, clearTimeout: () => {}, report: () => {} });
    const h = stores.handle('Ids');
    stores.onPush({ mod: 'Ids', ready: true, text: '{"id"=9007199254740993,"n"=1}' });
    timers.splice(0).forEach(fn => fn());
    const v = h.get();
    v.n = 2;
    h.set(v);
    assert.equal(sent.at(-1), 'Ids\t1\t{"id"=9007199254740993,"n"=2}');
});

test('what the page refuses, with why', () => {
    const refused = (v, re) => assert.throws(() => serialise(v), re);
    const self = {};
    self.me = { back: self };
    refused({ a: null }, /null can't be stored \(at a\); leave the key out/);
    refused({ n: NaN }, /NaN can't be stored/);
    refused({ n: Infinity }, /an infinite number can't be stored/);
    refused({ f() {} }, /a function can't be stored/);
    refused({ m: new Map() }, /a Map can't be stored/);
    refused({ d: new Date(0) }, /a Date can't be stored/);
    refused(self, /a value inside itself \(at me\.back\)/);
    refused({ l: [1, undefined, 3] }, /an array with a hole at 1/);
    refused('text', /a store slot holds an object, not a string/);
    refused(null, /not null/);
    let deep = {};
    const top = deep;
    for (let i = 0; i < MAX_DEPTH; i++) { deep.d = {}; deep = deep.d; }
    refused(top, /nested deeper than 32/);
    assert.equal(serialise({ a: 1, gone: undefined }), '{"a"=1}', 'a key left undefined is left out');
    for (const bad of ['x', '{', '{"a"=1,}', '{1=1,1=2}', '{"a"=1}x', '{"a=1}', '{"\\9"=1}']) {
        assert.throws(() => parse(bad), /the store text doesn't read/, bad);
    }
});

// a stores object with a fake engine and timers that run when told
function fakeStores() {
    const sent = [];
    const reports = [];
    let nextId = 1;
    const timers = new Map();
    const stores = createStores({
        trigger: line => sent.push(line),
        setTimeout: (fn, n) => { const id = nextId++; timers.set(id, { fn, n }); return id; },
        clearTimeout: id => timers.delete(id),
        report: (mod, st, text) => reports.push([mod, st, text]),
    });
    const run = (upTo = 0) => {
        for (const [id, t] of [...timers]) {
            if (t.n <= upTo) { timers.delete(id); t.fn(); }
        }
    };
    const settle = () => new Promise(r => setImmediate(r));
    return { stores, sent, reports, run, settle, timers };
}

test('get() waits for the load; onReady runs after it, and at once when registered later', async () => {
    const f = fakeStores();
    const h = f.stores.handle('Paged');
    const seen = [];
    h.onReady(v => seen.push(['early', v]));
    assert.equal(h.get(), null, 'null until Lua says the slot has loaded');
    f.stores.onPush({ mod: 'Paged', ready: true, text: '{"dim"=true}' });
    assert.equal(h.get(), null, 'a push is applied from a timer, not inside the engine handler');
    f.run();
    assert.deepEqual(h.get(), { dim: true });
    assert.deepEqual(seen, [['early', { dim: true }]]);
    h.onReady(v => seen.push(['late', v]));
    f.run();
    assert.deepEqual(seen.at(-1), ['late', { dim: true }]);
    const a = h.get();
    a.dim = 'changed';
    assert.deepEqual(h.get(), { dim: true }, 'get() gives a fresh copy');
    f.stores.onPush({ mod: 'Paged', ready: false, text: '{}' });
    f.run();
    assert.equal(h.get(), null, 'the slot dropped (RemovePlayer): null again');
    f.stores.onPush({ mod: 'Paged', ready: true, text: '{"dim"=false}' });
    f.run();
    assert.equal(seen.filter(s => s[0] === 'early').length, 2, 'onReady runs again after the next load');
    h.onReady(() => { throw new Error('ready boom'); });
    f.run();
    assert.match(f.reports.at(-1).join(' '), /^Paged fail store onReady threw: ready boom$/);
    assert.equal(f.stores.handle('Paged'), h, 'one handle a mod');
});

test('set(): the new value at once; resolves when Lua takes it; a refusal rejects with Lua\'s reason and puts Lua\'s value back', async () => {
    const f = fakeStores();
    const h = f.stores.handle('Paged');
    f.stores.onPush({ mod: 'Paged', ready: true, text: '{"dim"=true}' });
    f.run();
    const ok = h.set({ dim: false });
    assert.deepEqual(f.sent.at(-1), 'Paged\t1\t{"dim"=false}', 'the write goes to Lua as mod, id, text');
    assert.deepEqual(h.get(), { dim: false }, 'get() right after set() gives the new value (Old Man 4)');
    f.stores.onPush({ mod: 'Paged', id: 1, ok: true, why: '', ready: true, text: '{"dim"=false}' });
    f.run();
    await ok;

    const refusedWrite = h.set({ long: 'x'.repeat(60) });
    assert.equal(h.get().long.length, 60);
    f.stores.onPush({ mod: 'Paged', id: 2, ok: false, why: 'over budget: 70 characters, the budget is 50', ready: true, text: '{"dim"=false}' });
    f.run();
    await assert.rejects(refusedWrite, /^Error: over budget: 70 characters, the budget is 50$/);
    assert.deepEqual(h.get(), { dim: false }, 'Lua\'s value again after the refusal');

    const before = f.sent.length;
    await assert.rejects(h.set({ f: () => 1 }), /a function can't be stored/);
    assert.equal(f.sent.length, before, 'a value the page can\'t write never goes to Lua');
    assert.deepEqual(h.get(), { dim: false });
});

test('two writes in flight: the first answer doesn\'t undo the second; a push waits for the answers', async () => {
    const f = fakeStores();
    const h = f.stores.handle('Paged');
    f.stores.onPush({ mod: 'Paged', ready: true, text: '{}' });
    f.run();
    const a = h.set({ v: 'a' });
    const b = h.set({ v: 'b' });
    f.stores.onPush({ mod: 'Paged', ready: true, text: '{"v"="lua"}' });
    f.stores.onPush({ mod: 'Paged', id: 1, ok: true, why: '', ready: true, text: '{"v"="a"}' });
    f.run();
    await a;
    assert.deepEqual(h.get(), { v: 'b' }, 'the newest write still shows');
    f.stores.onPush({ mod: 'Paged', id: 2, ok: true, why: '', ready: true, text: '{"v"="b"}' });
    f.run();
    await b;
    assert.deepEqual(h.get(), { v: 'b' });
    f.stores.onPush({ mod: 'Paged', ready: true, text: '{"v"="lua"}' });
    f.run();
    assert.deepEqual(h.get(), { v: 'lua' }, 'a push with no write waiting is applied');
});

test('a write Lua never answers is rejected after SET_MS', async () => {
    const f = fakeStores();
    const h = f.stores.handle('Paged');
    const p = h.set({ a: 1 });
    f.run(SET_MS);
    await assert.rejects(p, /no answer from BEAST's Lua within 10 s/);
    f.stores.onPush({ mod: 'Paged', id: 1, ok: true, why: '', ready: true, text: '{"a"=1}' });
    f.run();
    assert.equal(f.stores.pushes(), 1, 'a late answer is harmless');
});
