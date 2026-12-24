// A mod's saved data on the page. Lua keeps it (beast.store.lua). A mod that declared a store gets it in
// start(mod) (beast.js):
//
//   mod.store.get()        a new copy of the data, or null until it has loaded
//   mod.store.set(t)       sends t to Lua. Returns a promise that resolves when Lua has taken it, or rejects with
//                          the reason. get() gives t at once, and Lua's data again if t was refused
//   mod.store.onReady(fn)  calls fn(data) each time the data loads, and also if it already has
//
// t can hold plain objects, arrays, strings, numbers and booleans. A key whose value is undefined is left out.
// Not possible: null, undefined in an array, functions, other objects (a Map, a Date), NaN, infinity, an object
// inside itself, and more than MAX_DEPTH levels.
//
// Lua's tables and numbers are different from JavaScript's:
// - A table with the keys 1 to n becomes an array, and any other table an object. An empty one becomes {}.
// - Number keys become strings. BEAST remembers which ones were numbers, but only in the object that get()
//   returned. So change that object: from a copy of it, all keys go to Lua as strings. A key that the page adds is
//   always a string in Lua.
// - An integer beyond 2^53 becomes a BigInt, if the page has that, and goes back exactly. As a JavaScript number
//   it is refused, because it may not be exact. It is safer to keep large IDs as strings.
// - 3.0 goes back to Lua as the integer 3. A float from 2^53 up to 2^63 can be read but not written back.
//
// The page sends BEAST_StoreSet "mod<TAB>id<TAB>text", and Lua answers with BEAST_Store { mod, id, ok, why, ready,
// text }. Lua also sends { mod, ready, text } when the page is ready or asks for its mod list again, when the
// data loads, and when it changes. beast.storetext.lua explains the text.

export const MAX_DEPTH = 32;
export const SET_MS = 10000;   // a set() that Lua doesn't answer is rejected after this

const TOO_BIG = 2 ** 63;

// object -> Map(key -> Lua's text for it), for keys that were numbers in Lua. parse() fills it, write() uses it.
const LUA_NUMBER_KEYS = new WeakMap();

// A string as UTF-8 bytes. Half of a surrogate pair becomes U+FFFD.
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

// UTF-8 bytes as a string. Invalid bytes become U+FFFD.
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
    // Too large for Lua's 64-bit integers, so write it as a float
    if (Number.isInteger(n) && Math.abs(n) >= TOO_BIG) return n.toExponential();
    // JavaScript can't hold this exactly, so Lua could get a different number
    if (Number.isInteger(n) && !Number.isSafeInteger(n)) {
        throw new Error(`an integer past 2^53 can't be written exactly from the page${where}; keep it as a string, or as the BigInt get() gives`);
    }
    return String(n);
}

// A BigInt as digits. There are no BigInt literals in this file, so that it also loads on a page without BigInt.
function bigText(b, where) {
    if (b > BigInt('9223372036854775807') || b < BigInt('-9223372036854775808')) {
        throw new Error(`a BigInt past Lua's 64-bit integers can't be stored${where}`);
    }
    return b.toString();
}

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
                // A key that was a number in Lua goes back as Lua wrote it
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

// An object or array as BEAST's text. Throws the reason if it can't be stored.
export function serialise(v) {
    if (v === null || typeof v !== 'object') throw new Error(`a store slot holds an object, not ${v === null ? 'null' : `a ${typeof v}`}`);
    const out = [];
    write(v, out, new Set(), [], 0);
    return out.join('');
}

// BEAST's text as an object or array. Throws if the text isn't valid.
// opts.bigint: read integers beyond 2^53 as BigInt. Default: true if the page has it.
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
        // JavaScript can't hold this exactly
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
            let keyText = null;   // Lua's text for a key that is a number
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
        // If the keys are 1 to n, it is an array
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
    const slots = new Map();   // mod name -> its slot, as slot() makes it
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

    // What a mod gets as mod.store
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
            // The answer to the newest set() has Lua's data: the new data, or the old if it was refused
            if (p.id === s.lastId) s.text = text;
        } else if (s.pending.size === 0) {
            // Not an answer to a set(). If one is still waiting, its answer decides.
            s.text = text;
        }
        if (s.ready && !wasReady) {
            for (const fn of s.readyFns) ready(s, fn);
        }
    }

    // Handle BEAST_Store. From a timer, because triggers sent from inside an engine.on handler were lost.
    function onPush(p) {
        pushes += 1;
        env.setTimeout(() => apply(p), 0);
    }

    return { handle, onPush, _slots: slots, pushes: () => pushes };
}
