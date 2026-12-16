// Test js/beast/storecore.js: the store's text form, and each mod's slot on the page.
//
// Usage: node --test tests/storecore.test.mjs

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { serialise, parse, createStores, MAX_DEPTH, SET_MS } from '../packs/BEAST/UI/UIGameface/js/beast/storecore.js';

test('values turn into printable ASCII text and back', () => {
    const v = { dim: true, n: 2.5, neg: -1.25, tiny: 1e-7, name: 'Fola é 😀 "q" \\ \n\t', list: [1, 'a', { x: 1 }], nested: { a: { b: {} } }, off: false };
    const text = serialise(v);
    assert.match(text, /^[\x20-\x7e]*$/, text);
    assert.deepEqual(parse(text), v);
});

test('the page reads what Lua writes: lists, objects and UTF-8 text', () => {
    assert.deepEqual(parse('{1="a",2="b"}'), ['a', 'b']);
    assert.deepEqual(parse('{1="a",3="c","k"=true}'), { 1: 'a', 3: 'c', k: true });
    assert.deepEqual(parse('{"a"=1,"b"={1=true},"c"=3.0,"d"=1e+20}'), { a: 1, b: [true], c: 3, d: 1e20 });
    assert.equal(parse('{"s"="\\195\\169\\"\\\\"}').s, 'é"\\');
    assert.equal(parse('{"s"="\\255"}').s, '�', "a byte that isn't UTF-8 reads as U+FFFD");
    assert.deepEqual(parse('{}'), {});
    assert.equal(serialise({ s: 'é' }), '{"s"="\\195\\169"}', 'UTF-8 is written as bytes of three digits each, as Lua does');
});

test('whole numbers are written as integers, and very large ones as floats', () => {
    assert.equal(serialise({ i: 2 ** 53 - 1 }), '{"i"=9007199254740991}');
    assert.equal(serialise({ b: 2 ** 64 }), '{"b"=1.8446744073709552e+19}');
    assert.equal(serialise({ f: 0.07 }), '{"f"=0.07}');
    assert.equal(serialise({ w: 3.0 }), '{"w"=3}', "3.0 goes to Lua as the integer 3, because the page can't tell them apart");
});

test('a 64-bit ID from Lua goes back unchanged, or is refused if the page has no BigInt', () => {
    const lua = '{"f"=3.0,"id"=9007199254740993,"name"="x","neg"=-9223372036854775808}';
    const v = parse(lua);
    assert.equal(typeof v.id, 'bigint');
    assert.equal(v.id, BigInt('9007199254740993'));
    assert.equal(v.neg, BigInt('-9223372036854775808'));
    assert.equal(typeof parse('{"small"=9007199254740991}').small, 'number', 'an integer the page can hold exactly stays a number');
    v.name = 'y';
    assert.equal(serialise(v), '{"f"=3,"id"=9007199254740993,"name"="y","neg"=-9223372036854775808}', 'the ID goes back unchanged');
    assert.throws(() => serialise({ id: BigInt('9223372036854775808') }), /a BigInt past Lua's 64-bit integers can't be stored \(at id\)/);
    // Without BigInt the ID is rounded, so writing it must fail
    const rounded = parse(lua, { bigint: false });
    assert.equal(rounded.id, 9007199254740992);
    rounded.name = 'y';
    assert.throws(() => serialise(rounded), /an integer past 2\^53 can't be written exactly from the page \(at id\); keep it as a string/);
    assert.throws(() => serialise({ n: 2 ** 53 }), /past 2\^53/, "2^53 can't be trusted to be exact");
});

test("Lua's number keys go back as number keys", () => {
    const five = parse('{5="five",9="nine"}');
    assert.deepEqual(five, { 5: 'five', 9: 'nine' });
    five[5] = 'FIVE';
    assert.equal(serialise(five), '{5="FIVE",9="nine"}', 'written without quotes');
    const ids = parse('{"byId"={9007199254740993="Fola",12="Zed"},"n"=1}');
    ids.n = 2;
    ids.byId['12'] = 'Zed2';
    assert.equal(serialise(ids), '{"byId"={12="Zed2",9007199254740993="Fola"},"n"=2}', 'a large ID used as a key stays exact');
    const noBig = parse('{"byId"={9007199254740993="Fola"}}', { bigint: false });
    assert.equal(serialise(noBig), '{"byId"={9007199254740993="Fola"}}', 'also without BigInt');
    const floatKey = parse('{1.5="half",-3="neg"}');
    floatKey.added = true;
    floatKey['7'] = 'page key';
    const keys = serialise(floatKey);
    assert.ok(keys.includes('1.5="half"') && keys.includes('-3="neg"'), `fractional and negative keys have no quotes: ${keys}`);
    assert.ok(keys.includes('"7"="page key"') && keys.includes('"added"=true'), `keys the page adds are text: ${keys}`);
    assert.equal(serialise({ ...parse('{12="a"}') }), '{"12"="a"}', 'a copy the mod makes loses this');
});

test('a page can write a slot that holds a large ID, and the ID stays exact', async () => {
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

test("a value the page can't write is refused, with the reason", () => {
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
    assert.equal(serialise({ a: 1, gone: undefined }), '{"a"=1}', 'a key that is undefined is left out');
    for (const bad of ['x', '{', '{"a"=1,}', '{1=1,1=2}', '{"a"=1}x', '{"a=1}', '{"\\9"=1}']) {
        assert.throws(() => parse(bad), /the store text doesn't read/, bad);
    }
});

// Stores with a fake engine and timers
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

test('get() is null until the slot loads, and onReady runs after each load', async () => {
    const f = fakeStores();
    const h = f.stores.handle('Paged');
    const seen = [];
    h.onReady(v => seen.push(['early', v]));
    assert.equal(h.get(), null, 'null until Lua says the slot has loaded');
    f.stores.onPush({ mod: 'Paged', ready: true, text: '{"dim"=true}' });
    assert.equal(h.get(), null, "a value from Lua is applied after the engine's event, not inside it");
    f.run();
    assert.deepEqual(h.get(), { dim: true });
    assert.deepEqual(seen, [['early', { dim: true }]]);
    h.onReady(v => seen.push(['late', v]));
    f.run();
    assert.deepEqual(seen.at(-1), ['late', { dim: true }]);
    const a = h.get();
    a.dim = 'changed';
    assert.deepEqual(h.get(), { dim: true }, 'get() returns a new copy each time');
    f.stores.onPush({ mod: 'Paged', ready: false, text: '{}' });
    f.run();
    assert.equal(h.get(), null, 'null again after the profile is removed');
    f.stores.onPush({ mod: 'Paged', ready: true, text: '{"dim"=false}' });
    f.run();
    assert.equal(seen.filter(s => s[0] === 'early').length, 2, 'onReady runs again after the next load');
    h.onReady(() => { throw new Error('ready boom'); });
    f.run();
    assert.match(f.reports.at(-1).join(' '), /^Paged fail store onReady threw: ready boom$/);
    assert.equal(f.stores.handle('Paged'), h, 'each mod has one handle');
});

test('after set(), get() gives the new value at once; if Lua refuses it, the old value comes back', async () => {
    const f = fakeStores();
    const h = f.stores.handle('Paged');
    f.stores.onPush({ mod: 'Paged', ready: true, text: '{"dim"=true}' });
    f.run();
    const ok = h.set({ dim: false });
    assert.deepEqual(f.sent.at(-1), 'Paged\t1\t{"dim"=false}', "Lua gets the mod, the write's number and the text");
    assert.deepEqual(h.get(), { dim: false }, 'get() right after set() gives the new value');
    f.stores.onPush({ mod: 'Paged', id: 1, ok: true, why: '', ready: true, text: '{"dim"=false}' });
    f.run();
    await ok;

    const refusedWrite = h.set({ long: 'x'.repeat(60) });
    assert.equal(h.get().long.length, 60);
    f.stores.onPush({ mod: 'Paged', id: 2, ok: false, why: 'over budget: 70 characters, the budget is 50', ready: true, text: '{"dim"=false}' });
    f.run();
    await assert.rejects(refusedWrite, /^Error: over budget: 70 characters, the budget is 50$/);
    assert.deepEqual(h.get(), { dim: false }, "Lua's value is back after the refusal");

    const before = f.sent.length;
    await assert.rejects(h.set({ f: () => 1 }), /a function can't be stored/);
    assert.equal(f.sent.length, before, "a value the page can't write never goes to Lua");
    assert.deepEqual(h.get(), { dim: false });
});

test("with two writes waiting, the first answer doesn't undo the second", async () => {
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
    assert.deepEqual(h.get(), { v: 'lua' }, "with no write waiting, Lua's value is applied");
});

test('a write Lua never answers is refused after SET_MS', async () => {
    const f = fakeStores();
    const h = f.stores.handle('Paged');
    const p = h.set({ a: 1 });
    f.run(SET_MS);
    await assert.rejects(p, /no answer from BEAST's Lua within 10 s/);
    f.stores.onPush({ mod: 'Paged', id: 1, ok: true, why: '', ready: true, text: '{"a"=1}' });
    f.run();
    assert.equal(f.stores.pushes(), 1, 'a late answer does no harm');
});
