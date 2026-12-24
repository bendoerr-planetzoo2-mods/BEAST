// BEAST's park data: give mods the animals that beast.parkfetch.lua reads. data.js connects this to the page, and
// says how a mod uses it.
//
// - BEAST_ParkAsk tells Lua which groups a mod needs, for all its subscriptions together. When its last one ends,
//   Lua is told that the mod needs nothing more.
// - A snapshot comes as JSON in parts, BEAST_ParkChunk { seq, part, parts, text }. It goes only to subscribers
//   whose groups are all in it. Others get the next one, which their own request has started.
// - Subscribers run after the event's handler has finished (env.defer), because triggers sent from inside an
//   engine.on handler were lost.

export const GROUPS = Object.freeze(['list', 'genes', 'parents', 'bonds', 'growth']);
export const MAX_ERRORS = 3;
export const MAX_PARTS = 400;            // the most parts a snapshot can have, of 12,000 characters each

const message = e => String((e && e.message) || e);

// env: { trigger(name, value), report(mod, status, text), defer(fn) }
export function createParkData(env) {
    const subs = new Map();      // mod -> Set of { groups, fn, watch, errors }
    let pending = null;          // { seq, parts, got: [] }
    let latest = null;
    let seqLatest = 0;
    let received = 0;

    function ask(mod) {
        const list = subs.get(mod);
        if (!list || !list.size) {
            env.trigger('BEAST_ParkAsk', `${mod}\t-`);
            return;
        }
        const groups = new Set(['list']);
        let watch = false;
        for (const s of list) {
            for (const g of s.groups) groups.add(g);
            watch = watch || s.watch;
        }
        env.trigger('BEAST_ParkAsk', `${mod}\t${[...groups].join(',')}\t${watch ? 1 : 0}`);
    }

    // Returns the function that ends it, or null if it was refused. The reason is reported.
    function subscribe(fields, fn, mod, { watch = true } = {}) {
        const name = typeof mod === 'string' && mod ? mod : null;
        if (!name) {
            env.report('BEAST', 'fail', 'park data: subscribe needs the mod\'s name');
            return null;
        }
        if (typeof fn !== 'function') {
            env.report(name, 'fail', 'park data: subscribe needs a function');
            return null;
        }
        const list = Array.isArray(fields) ? fields : [];
        const bad = list.filter(f => !GROUPS.includes(f));
        if (bad.length) {
            env.report(name, 'fail', `park data: no such field group: ${bad.join(', ')} (groups: ${GROUPS.join(', ')})`);
            return null;
        }
        const s = { groups: new Set(list), fn, watch: watch !== false, errors: 0 };
        if (!subs.has(name)) subs.set(name, new Set());
        subs.get(name).add(s);
        ask(name);
        return () => {
            const set = subs.get(name);
            if (!set || !set.delete(s)) return;
            if (!set.size) subs.delete(name);
            ask(name);
        };
    }

    // Whether a snapshot has every group a subscriber asked for. It always has 'list'.
    function covers(snap, groups) {
        const held = snap && Array.isArray(snap.groups) ? snap.groups : [];
        for (const g of groups) if (g !== 'list' && !held.includes(g)) return false;
        return true;
    }

    // Goes through copies, so that a subscription made by a subscriber waits for the next snapshot. One that has
    // just been ended isn't called any more.
    function deliver() {
        const snap = latest;
        const seq = seqLatest;
        for (const [mod, set] of [...subs]) {
            for (const s of [...set]) {
                if (!set.has(s) || !covers(snap, s.groups)) continue;
                try {
                    s.fn({ seq, snapshot: snap });
                } catch (e) {
                    s.errors += 1;
                    if (s.errors === 1) env.report(mod, 'error', `park data subscriber: ${message(e)}`);
                    if (s.errors >= MAX_ERRORS && set.delete(s)) {
                        env.report(mod, 'error', `park data subscriber dropped after ${MAX_ERRORS} errors; last: ${message(e)}`);
                        // As when it unsubscribes: tell Lua which groups the mod still needs, or that it has stopped
                        if (!set.size && subs.get(mod) === set) subs.delete(mod);
                        ask(mod);
                    }
                }
            }
        }
    }

    // Collect the parts of a snapshot, and deliver it when it is complete
    function onChunk(arg) {
        const p = arg && typeof arg === 'object' ? arg : null;
        if (!p || !Number.isInteger(p.seq) || !Number.isInteger(p.part) || !Number.isInteger(p.parts) || typeof p.text !== 'string') return;
        if (p.parts < 1 || p.parts > MAX_PARTS || p.part < 1 || p.part > p.parts) return;
        if (!pending || pending.seq !== p.seq) {
            // Ignore late parts of an older snapshot
            if (p.seq <= seqLatest || (pending && p.seq < pending.seq)) return;
            pending = { seq: p.seq, parts: p.parts, got: new Array(p.parts) };
        }
        pending.got[p.part - 1] = p.text;
        for (let i = 0; i < pending.parts; i++) if (pending.got[i] === undefined) return;
        const text = pending.got.join('');
        const seq = pending.seq;
        pending = null;
        let snap;
        try {
            snap = JSON.parse(text);
        } catch (e) {
            env.report('BEAST', 'fail', `park data: snapshot ${seq} isn't JSON: ${message(e)}`);
            return;
        }
        latest = snap;
        seqLatest = seq;
        received += 1;
        if (typeof env.defer === 'function') env.defer(deliver);
        else deliver();
    }

    return {
        subscribe,
        onChunk,
        refresh: mod => ask(String(mod)),
        latest: () => ({ seq: seqLatest, snapshot: latest }),
        stats: () => ({ mods: [...subs.keys()], received, seq: seqLatest, animals: latest && Array.isArray(latest.animals) ? latest.animals.length : 0 }),
    };
}
