// BEAST's page store: js/beast/storecore.js. Phase 2 plan step 4 (D3, Lilith B3, Old Man 4 on draft 2).
//
// A mod's page script may export start(mod); beast.js calls it once per page with the mod's page handle.
// When the mod registered a store in Lua, mod.store is its slot on the page:
// - get(): the slot's value, a fresh copy (null until Lua says the slot has loaded). Right after set(t)
//   it gives t, before Lua answers.
// - set(t): sends t to Lua and returns a promise. It resolves when Lua has taken the write, and rejects
//   with Lua's reason when Lua refuses it (over budget, not loaded, a value that can't be stored); get()
//   then gives Lua's value again (Old Man on draft 2). A value the page can't write is rejected at once.
// - onReady(fn): fn(value) after each load of the slot, and at once when it has loaded already.
// Lua owns the data (BEAST.Store): the page sends a write as BEAST_StoreSet "mod<TAB>id<TAB>text", and Lua
// answers on BEAST_Store { mod, id, ok, why, ready, text }; it also pushes { mod, ready, text } when the
// slot loads, when Lua code changes it, and when the page asks for the mod list again.
//
// The text is BEAST's form (BEAST.StoreText): { key=value,... }, strings in double quotes with \\, \" and
// every byte outside 32..126 as \ and three digits (UTF-8 bytes), so the text is printable ASCII. Page
// values: plain objects (string keys), arrays (stored with keys 1..n), strings, numbers, booleans.
// Refused: null, undefined in an array, functions, other objects (a Map, a Date), NaN, infinities, a
// value inside itself, nesting deeper than MAX_DEPTH. A key left undefined in an object is left out.
// Read back: a table whose keys are exactly 1..n is an array, any other an object (number keys as
// strings), {} an empty object.
// Number keys (Kitten on #25): an object parse() gives remembers, out of sight (a WeakMap), which of its
// keys were Lua number keys and Lua's own text for each; write() sends those back bare, so Lua's t[12]
// stays t[12], never t["12"], and a big id key stays exact with or without BigInt. Keys the page adds
// are strings. A copy the mod makes (a spread, JSON) doesn't carry the memory: change the object get()
// gave, or its keys go to Lua as strings.
// Numbers (Kitten on #25): Lua's 64-bit integers past 2^53 read as BigInt where the page has it, and a
// BigInt is written back as its digits, so an id stays exact both ways. A JS number that is a whole
// number past 2^53 (and below 2^63) is refused, never written rounded: without BigInt, a slot holding
// such an id can be read on the page but not written whole; keep big ids as strings. The page is
// type-blind otherwise: a whole number written from the page is an integer, so a Lua float like 3.0
// comes back to Lua as 3 after a page write. A Lua float of 2^53 or more (1e16, say) reads on the page as
// a whole JS number past 2^53, so writing the unchanged object back is refused too (Old Man on #27).
// Lua's answers are applied from a timer, not inside the engine's handler (triggers started inside a
// handler were lost in the browser harness, beast.js).

export const MAX_DEPTH = 32;
export const SET_MS = 10000;   // a write Lua never answers is rejected after this

const TOO_BIG = 2 ** 63;

// object -> Map(key -> Lua's text for that number key): parse() fills it, write() writes those keys bare
const LUA_NUMBER_KEYS = new WeakMap();

// UTF-8 bytes of a JS string (lone surrogates as U+FFFD)
function utf8(s) {
    const out = [];
    for (let i = 0; i < s.length; i++) {
        let c = s.charCodeAt(i);
        if (c >= 0xd800 && c <= 0xdbff && i + 1 < s.length) {
            const d = s.charCodeAt(i + 1);
            if (d >= 0xdc00 && d <= 0xdfff) {
                c = 0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00);
                i += 1;
            } else {
                c = 0xfffd;
            }
        } else if (c >= 0xd800 && c <= 0xdfff) {
            c = 0xfffd;
        }
        if (c < 0x80) out.push(c);
        else if (c < 0x800) out.push(0xc0 | (c >> 6), 0x80 | (c & 63));
        else if (c < 0x10000) out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
        else out.push(0xf0 | (c >> 18), 0x80 | ((c >> 12) & 63), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
    }
    return out;
}

// a JS string from UTF-8 bytes (a bad sequence as U+FFFD)
function fromUtf8(bytes) {
    let s = '';
    for (let i = 0; i < bytes.length;) {
        const b = bytes[i];
        let n = 0;
        let c = 0xfffd;
        if (b < 0x80) { c = b; n = 1; }
        else if (b >= 0xc2 && b < 0xe0) n = 2;
        else if (b >= 0xe0 && b < 0xf0) n = 3;
        else if (b >= 0xf0 && b < 0xf5) n = 4;
        if (n > 1) {
            let v = b & (0xff >> (n + 1));
            let ok = i + n <= bytes.length;
            for (let k = 1; ok && k < n; k++) {
                const x = bytes[i + k];
                if ((x & 0xc0) !== 0x80) ok = false;
                else v = (v << 6) | (x & 63);
            }
            if (ok && v >= [0, 0, 0x80, 0x800, 0x10000][n] && v <= 0x10ffff && !(v >= 0xd800 && v <= 0xdfff)) c = v;
            else n = 1;
        } else if (n === 0) {
            n = 1;
        }
        s += String.fromCodePoint(c);
        i += n;
    }
    return s;
}

function quote(s) {
    let out = '"';
    for (const b of utf8(s)) {
        if (b === 92) out += '\\\\';
        else if (b === 34) out += '\\"';
        else if (b >= 32 && b <= 126) out += String.fromCharCode(b);
        else out += '\\' + ('00' + b).slice(-3);
    }
    return out + '"';
}

function numberText(n, where) {
    if (!Number.isFinite(n)) throw new Error(`${Number.isNaN(n) ? 'NaN' : 'an infinite number'} can't be stored${where}`);
    // past Lua's 64-bit integers, a float (Lua reads %d text as an integer)
    if (Number.isInteger(n) && Math.abs(n) >= TOO_BIG) return n.toExponential();
    // a whole number JS can't hold exactly: written, it would be a different, valid Lua integer (Kitten on #25)
    if (Number.isInteger(n) && !Number.isSafeInteger(n)) {
        throw new Error(`an integer past 2^53 can't be written exactly from the page${where}; keep it as a string, or as the BigInt get() gives`);
    }
    return String(n);
}

// a BigInt as Lua's integer digits; only reached where the page has BigInt (no BigInt literals in this
// file: a page without BigInt must still load it)
function bigText(b, where) {
    if (b > BigInt('9223372036854775807') || b < BigInt('-9223372036854775808')) {
        throw new Error(`a BigInt past Lua's 64-bit integers can't be stored${where}`);
    }
    return b.toString();
}

// Lua's integer text past 2^53 as a BigInt, where the page has it (Kitten on #25)
function hasBigInt() {
    return typeof BigInt === 'function';
}

function at(path) {
    return path.length ? ` (at ${path.join('.')})` : '';
}

function write(v, out, onPath, path, depth) {
    const where = at(path);
    if (typeof v === 'string') {
        out.push(quote(v));
    } else if (typeof v === 'number') {
        out.push(numberText(v, where));
    } else if (typeof v === 'bigint') {
        out.push(bigText(v, where));
    } else if (typeof v === 'boolean') {
        out.push(v ? 'true' : 'false');
    } else if (v === null) {
        throw new Error(`null can't be stored${where}; leave the key out`);
    } else if (typeof v === 'object') {
        const proto = Object.getPrototypeOf(v);
        const isArray = Array.isArray(v);
        if (!isArray && proto !== Object.prototype && proto !== null) {
            throw new Error(`a ${(v.constructor && v.constructor.name) || 'non-plain object'} can't be stored${where}`);
        }
        if (onPath.has(v)) throw new Error(`a value inside itself${where}`);
        if (depth >= MAX_DEPTH) throw new Error(`values nested deeper than ${MAX_DEPTH}${where}`);
        onPath.add(v);
        const parts = [];
        if (isArray) {
            for (let i = 0; i < v.length; i++) {
                if (v[i] === undefined) throw new Error(`an array with a hole at ${i}${where}`);
                const item = [];
                path.push(String(i));
                write(v[i], item, onPath, path, depth + 1);
                path.pop();
                parts.push(`${i + 1}=${item.join('')}`);
            }
        } else {
            const numberKeys = LUA_NUMBER_KEYS.get(v);
            for (const k of Object.keys(v)) {
                if (v[k] === undefined) continue;
                const item = [];
                path.push(k);
                write(v[k], item, onPath, path, depth + 1);
                path.pop();
                // a key that was a Lua number goes back as one, in Lua's own text (Kitten on #25)
                const keyText = numberKeys ? numberKeys.get(k) : undefined;
                parts.push(`${keyText !== undefined ? keyText : quote(k)}=${item.join('')}`);
            }
        }
        onPath.delete(v);
        out.push(`{${parts.join(',')}}`);
    } else {
        throw new Error(`a ${typeof v} can't be stored${where}`);
    }
}

// a plain object or array as BEAST's text; throws an Error saying why it can't be stored
export function serialise(v) {
    if (v === null || typeof v !== 'object') throw new Error(`a store slot holds an object, not ${v === null ? 'null' : `a ${typeof v}`}`);
    const out = [];
    write(v, out, new Set(), [], 0);
    return out.join('');
}

// BEAST's text as a value; throws on text that isn't BEAST's form. opts.bigint: read integers past 2^53
// as BigInt (default: when the page has BigInt)
export function parse(text, opts = {}) {
    const s = String(text);
    const big = 'bigint' in opts ? opts.bigint === true : hasBigInt();
    let i = 0;
    const fail = why => { throw new Error(`the store text doesn't read: ${why} at character ${i + 1}`); };
    function str() {
        const bytes = [];
        i += 1;
        for (;;) {
            if (i >= s.length) fail('a string that never ends');
            const c = s.charCodeAt(i);
            if (c === 34) { i += 1; return fromUtf8(bytes); }
            if (c === 92) {
                const d = s[i + 1];
                if (d === '\\' || d === '"') { bytes.push(d.charCodeAt(0)); i += 2; continue; }
                const m = /^\d{3}/.exec(s.slice(i + 1, i + 4));
                if (!m || Number(m[0]) > 255) fail('a bad escape');
                bytes.push(Number(m[0]));
                i += 4;
                continue;
            }
            bytes.push(c);
            i += 1;
        }
    }
    function num() {
        const m = /^-?[\d.]+[eE]?[+-]?\d*/.exec(s.slice(i));
        if (!m || Number.isNaN(Number(m[0]))) fail('a bad value');
        i += m[0].length;
        // an integer JS can't hold exactly: a BigInt, so it goes back to Lua unchanged (Kitten on #25)
        if (big && /^-?\d+$/.test(m[0]) && !Number.isSafeInteger(Number(m[0]))) return BigInt(m[0]);
        return Number(m[0]);
    }
    function value(depth) {
        const c = s[i];
        if (c === '{') return table(depth);
        if (c === '"') return str();
        if (s.startsWith('true', i)) { i += 4; return true; }
        if (s.startsWith('false', i)) { i += 5; return false; }
        if (c === undefined) fail('the text ends where a value should be');
        return num();
    }
    function table(depth) {
        if (depth >= MAX_DEPTH) fail(`tables nested deeper than ${MAX_DEPTH}`);
        i += 1;
        const entries = [];
        if (s[i] === '}') { i += 1; return {}; }
        for (;;) {
            let key;
            let keyText = null;   // Lua's text for a number key
            if (s[i] === '"') {
                key = str();
            } else {
                const at = i;
                key = num();
                keyText = s.slice(at, i);
            }
            if (s[i] !== '=') fail('= expected');
            i += 1;
            entries.push([key, value(depth + 1), keyText]);
            if (s[i] === '}') { i += 1; break; }
            if (s[i] !== ',') fail(', or } expected');
            i += 1;
        }
        // keys exactly 1..n: an array
        if (entries.every(([k]) => typeof k === 'number')) {
            const sorted = entries.slice().sort((a, b) => a[0] - b[0]);
            if (sorted.every(([k], n) => k === n + 1)) return sorted.map(([, v]) => v);
        }
        const o = {};
        const numberKeys = new Map();
        for (const [k, v, keyText] of entries) {
            const key = String(k);
            if (Object.prototype.hasOwnProperty.call(o, key)) fail('a key twice');
            o[key] = v;
            if (keyText !== null) numberKeys.set(key, keyText);
        }
        if (numberKeys.size) LUA_NUMBER_KEYS.set(o, numberKeys);
        return o;
    }
    if (s[0] !== '{') fail("the text doesn't start with {");
    const v = table(0);
    if (i < s.length) fail('more text after the table');
    return v;
}

// env: { trigger(line), setTimeout, clearTimeout, report(mod, status, text) }
export function createStores(env) {
    const slots = new Map();   // mod name -> { ready, text, pending: id -> { resolve, reject, timer }, lastId, readyFns, handle }
    let nextId = 1;
    let pushes = 0;

    function slot(name) {
        let s = slots.get(name);
        if (!s) {
            s = { name, ready: false, text: '{}', pending: new Map(), lastId: 0, readyFns: [], handle: null };
            slots.set(name, s);
        }
        return s;
    }

    function get(s) {
        if (!s.ready) return null;
        try {
            return parse(s.text);
        } catch (e) {
            env.report(s.name, 'fail', `store: ${e.message}`);
            return null;
        }
    }

    function ready(s, fn) {
        try {
            fn(get(s));
        } catch (e) {
            env.report(s.name, 'fail', `store onReady threw: ${(e && e.message) || e}`);
        }
    }

    function set(s, value) {
        let text;
        try {
            text = serialise(value);
        } catch (e) {
            return Promise.reject(e);
        }
        const id = nextId++;
        s.text = text;
        s.lastId = id;
        return new Promise((resolve, reject) => {
            const timer = env.setTimeout(() => {
                if (s.pending.delete(id)) reject(new Error(`no answer from BEAST's Lua within ${SET_MS / 1000} s`));
            }, SET_MS);
            s.pending.set(id, { resolve, reject, timer });
            try {
                env.trigger(`${s.name}\t${id}\t${text}`);
            } catch (e) {
                s.pending.delete(id);
                env.clearTimeout(timer);
                reject(e);
            }
        });
    }

    // a mod's page handle's store
    function handle(name) {
        const s = slot(String(name));
        if (!s.handle) {
            s.handle = {
                get: () => get(s),
                set: value => set(s, value),
                onReady: fn => {
                    if (typeof fn !== 'function') return;
                    s.readyFns.push(fn);
                    if (s.ready) env.setTimeout(() => ready(s, fn), 0);
                },
            };
        }
        return s.handle;
    }

    function apply(p) {
        if (!p || typeof p !== 'object' || p.mod == null) return;
        const s = slot(String(p.mod));
        const wasReady = s.ready;
        s.ready = p.ready === true;
        const text = typeof p.text === 'string' ? p.text : '{}';
        if (typeof p.id === 'number') {
            const w = s.pending.get(p.id);
            if (w) {
                s.pending.delete(p.id);
                env.clearTimeout(w.timer);
                if (p.ok === true) w.resolve();
                else w.reject(new Error(String(p.why || 'refused')));
            }
            // the newest write's answer carries Lua's value: confirmed, or put back after a refusal
            if (p.id === s.lastId) s.text = text;
        } else if (s.pending.size === 0) {
            // a push between writes; one during a write waits for that write's answer
            s.text = text;
        }
        if (s.ready && !wasReady) {
            for (const fn of s.readyFns) ready(s, fn);
        }
    }

    // BEAST_Store from Lua: applied from a timer, outside the engine's handler
    function onPush(p) {
        pushes += 1;
        env.setTimeout(() => apply(p), 0);
    }

    return { handle, onPush, _slots: slots, pushes: () => pushes };
}
