// BEAST's settings on the page: js/beast/settings.js (phase 4 plan 5d E4; Trade Center Master release 1 plan B2).
//
// Lua owns the settings (BEAST.Settings). Each page's list carries every owner's fields and values
// (settings: [{ owner, fields, values }], BEAST's first), and Lua pushes each change as
// BEAST_Settings { owner, key, value }.
// - A mod that declared settings gets them on its page handle: mod.settings = { get(key), onChange(fn), fields() }.
// - Every mod's page code reads BEAST's own (the global action pause, actionPause, in seconds) through
//   beastSettings: import { beastSettings } from '/js/beast/settings.js'; beastSettings.get('actionPause').
// get(key) is undefined until the page's list has come; the list comes before any mod's start(mod), so a mod
// reads its starting values with get. onChange(fn) calls fn(key, value) on each change after it is added (and,
// for BEAST's own code added before the list, on each value the list brings); it returns the function that
// removes fn. A listener that throws is reported and the others still run. Writes come from BEAST's settings
// page (settingspage.js, step B5): a mod's page code opens it with openSettings(modName), as the gear in its page's
// header does.

export const BEAST_OWNER = 'BEAST';

// Lua's empty table may arrive as an object, not an array
const listOf = v => (Array.isArray(v) ? v : (v && typeof v === 'object' ? Object.values(v) : []));
const asObject = v => (v && typeof v === 'object' ? v : {});

// env: { report(mod, status, text) }
export function createSettings(env = {}) {
    const owners = new Map();      // owner -> { fields: [...], values: Map(key -> value) }
    const listeners = new Map();   // owner -> Set(fn)

    function tell(owner, key, value) {
        for (const fn of [...(listeners.get(owner) || [])]) {
            try {
                fn(key, value);
            } catch (e) {
                if (typeof env.report === 'function') {
                    env.report(owner, 'fail', `a settings listener: ${e && e.message ? e.message : String(e)}`);
                }
            }
        }
    }

    function set(owner, key, value) {
        let o = owners.get(owner);
        if (!o) {
            o = { fields: [], values: new Map() };
            owners.set(owner, o);
        }
        if (o.values.has(key) && o.values.get(key) === value) return;
        o.values.set(key, value);
        tell(owner, key, value);
    }

    // the list's settings
    function onList(settings) {
        for (const s of listOf(settings)) {
            if (!s || typeof s.owner !== 'string') continue;
            const o = owners.get(s.owner) || { fields: [], values: new Map() };
            o.fields = listOf(s.fields).map(f => ({ ...f }));
            owners.set(s.owner, o);
            for (const [key, value] of Object.entries(asObject(s.values))) set(s.owner, key, value);
        }
    }

    // a change from Lua
    function onPush(arg) {
        let p = arg;
        if (typeof p === 'string') {
            try {
                p = JSON.parse(p);
            } catch (e) {
                return;
            }
        }
        if (!p || typeof p.owner !== 'string' || typeof p.key !== 'string') return;
        set(p.owner, p.key, p.value);
    }

    function get(owner, key) {
        const o = owners.get(owner);
        return o ? o.values.get(key) : undefined;
    }

    function onChange(owner, fn) {
        if (typeof fn !== 'function') return () => {};
        if (!listeners.has(owner)) listeners.set(owner, new Set());
        listeners.get(owner).add(fn);
        return () => listeners.get(owner).delete(fn);
    }

    // the reader for one owner's settings
    function handle(owner) {
        return {
            get: key => get(owner, key),
            onChange: fn => onChange(owner, fn),
            fields: () => (owners.get(owner) ? owners.get(owner).fields.map(f => ({ ...f })) : []),
        };
    }

    return { onList, onPush, get, handle, owners: () => [...owners.keys()] };
}

// the page's settings (beast.js sets it), for beastSettings
let active = null;
export function setActive(settings) {
    active = settings;
}

// BEAST's settings page (beast.js sets the opener): BEAST's settings, then mod's; true when it shows
let opener = null;
export function setOpener(fn) {
    opener = fn;
}
export function openSettings(mod) {
    return opener ? opener(mod) : false;
}

// BEAST's own settings, for every mod's page code
export const beastSettings = {
    get: key => (active ? active.get(BEAST_OWNER, key) : undefined),
    onChange: fn => (active ? active.handle(BEAST_OWNER).onChange(fn) : () => {}),
};
