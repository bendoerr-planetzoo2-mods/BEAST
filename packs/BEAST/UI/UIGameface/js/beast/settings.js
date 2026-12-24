// BEAST's settings on the page. Lua keeps them (beast.settings.lua) and sends every change here.
//
// A mod that declared settings gets them in start(mod), already with their values:
//   mod.settings.get(key)
//   mod.settings.onChange((key, value) => { ... })   runs on each later change. Returns a function that removes
//                                                    the listener
//   mod.settings.fields()                            the settings as the mod declared them
// Until the player profile loads, the values are the defaults.
//
// BEAST's own settings, for every mod:
//   import { beastSettings, openSettings } from '/js/beast/settings.js';
//   beastSettings.get('actionPause')                 seconds your mod should wait between actions that reach the
//                                                    game's servers. BEAST doesn't enforce it
//   beastSettings.onChange((key, value) => { ... })
//
// Only BEAST's settings page can change values. openSettings('MyMod') opens it. It returns false if
// the page can't show: the hub page needs Trading & Storage open.

export const BEAST_OWNER = 'BEAST';

// Lua's empty table can arrive as an object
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

    // The settings that come with the page's mod list
    function onList(settings) {
        for (const s of listOf(settings)) {
            if (!s || typeof s.owner !== 'string') continue;
            const o = owners.get(s.owner) || { fields: [], values: new Map() };
            o.fields = listOf(s.fields).map(f => ({ ...f }));
            owners.set(s.owner, o);
            for (const [key, value] of Object.entries(asObject(s.values))) set(s.owner, key, value);
        }
    }

    // Handle BEAST_Settings, a change from Lua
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

    // What a mod gets as mod.settings
    function handle(owner) {
        return {
            get: key => get(owner, key),
            onChange: fn => onChange(owner, fn),
            fields: () => (owners.get(owner) ? owners.get(owner).fields.map(f => ({ ...f })) : []),
        };
    }

    return { onList, onPush, get, handle, owners: () => [...owners.keys()] };
}

// This page's settings, set by beast.js
let active = null;
export function setActive(settings) {
    active = settings;
}

// What opens BEAST's settings page, set by beast.js
let opener = null;
export function setOpener(fn) {
    opener = fn;
}
export function openSettings(mod) {
    return opener ? opener(mod) : false;
}

// BEAST's own settings, for every mod
export const beastSettings = {
    get: key => (active ? active.get(BEAST_OWNER, key) : undefined),
    onChange: fn => (active ? active.handle(BEAST_OWNER).onChange(fn) : () => {}),
};
