// BEAST's park data on the park page: js/beast/parkdata.js (phase 4 plan 5d E5; Zoo Breeding Master release 1 plan
// B8). The logic; data.js wires it, and mods take it from there:
//
//   import { subscribe, rows } from '/js/beast/data.js';
//   const off = subscribe('park', ['genes', 'parents', 'bonds'], ({ seq, snapshot }) => { ... }, 'ZooBreedingMaster');
//   const { snapshot } = rows('park');          // the last one, or null
//
// Lua (BEAST.ParkFetch) reads the park's animals and sends one snapshot as JSON in parts (BEAST_ParkChunk { seq, part,
// parts, text }); this joins them and gives each subscriber the whole snapshot (PZ2QoL's park scan's shape: see
// beast.parkfetch.lua). fields: the groups a mod needs, of GROUPS ('list' always comes). A subscription asks Lua for a
// fetch (BEAST_ParkAsk "mod\tgroups\twatch"); watch (the default) also asks Lua to fetch again when the park's animals
// change. A mod's last unsubscribe tells Lua it no longer asks ("mod\t-"). refresh(mod) asks for a fresh fetch.
// A snapshot names the groups it holds (snapshot.groups) and goes only to the subscribers whose groups it holds; one
// that asked more gets the next, which its ask started. The snapshot is one object, shared: every subscriber and
// latest() get the same one, so it is read-only (a subscriber that sorts or edits it changes it for every other mod;
// copy first). Subscribers run in their own try/catch; one is dropped after MAX_ERRORS errors, and its mod's ask is
// sent again (Lua stops fetching for a mod with no subscriber left). They run after the event's handler (env.defer),
// not inside it: triggers started inside an engine.on handler were lost in Gameface (beast.js). A subscription made or
// ended inside a subscriber takes effect from the next snapshot.

export const GROUPS = Object.freeze(['list', 'genes', 'parents', 'bonds', 'growth']);
export const MAX_ERRORS = 3;
export const MAX_PARTS = 400;            // a snapshot's parts at most (12,000 characters each)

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

    // -> the function that ends it, or null when refused (reported)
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

    // whether a snapshot holds every group a subscriber asked for ('list' it always holds)
    function covers(snap, groups) {
        const held = snap && Array.isArray(snap.groups) ? snap.groups : [];
        for (const g of groups) if (g !== 'list' && !held.includes(g)) return false;
        return true;
    }

    // to the subscribers of the moment it starts: a copy, so one that unsubscribes and subscribes again inside its
    // callback isn't called twice; one ended by an earlier callback isn't called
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
                        // as an unsubscribe: an empty mod goes, and Lua hears the mod's groups now, or that it stopped
                        if (!set.size && subs.get(mod) === set) subs.delete(mod);
                        ask(mod);
                    }
                }
            }
        }
    }

    // one part (BEAST_ParkChunk); a new seq starts over; a snapshot whole and read is delivered
    function onChunk(arg) {
        const p = arg && typeof arg === 'object' ? arg : null;
        if (!p || !Number.isInteger(p.seq) || !Number.isInteger(p.part) || !Number.isInteger(p.parts) || typeof p.text !== 'string') return;
        if (p.parts < 1 || p.parts > MAX_PARTS || p.part < 1 || p.part > p.parts) return;
        if (!pending || pending.seq !== p.seq) {
            // an older snapshot's late part never displaces a newer one being joined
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
