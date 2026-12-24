// BEAST's page loader: load the mods' stylesheets and scripts on this page, and connect them to BEAST's Lua.
//
// A mod's script can export start(mod). It runs once per page, after the script has loaded:
//
//   export function start(mod) { ... }
//
// start can be async: the next script waits for it. If it throws, or takes longer than LOAD_MS, the mod is marked
// as failed.
//
// mod.name, mod.version
// mod.where     'hub' (the main menu, the franchise screens and Trading & Storage) or 'park'
// mod.store     the mod's saved data (storecore.js), or null if it declared none
// mod.settings  its settings (settings.js), or null if it declared none
// mod.pages     its own pages on this page (pages.js), or null if it declared none for it
//
// Any script can write to BEAST's log:
//
//   import { report } from '/js/beast/beast.js';
//   report('MyMod', 'warn', 'text');   // or 'info' or 'error'. 'fail' also marks the mod as failed in Lua
//
// Import BEAST's files by exactly these paths. Any other URL gives a second copy of the file.
//
// page(), from the same file, says what has loaded: page().status is a Map of mod name -> 'loading', 'loaded' or
// 'failed'. A report of 'fail' doesn't change it.
//
// How the page loads: BEAST's page runs the game's own two scripts, and this one apart from them, so an error
// here can't stop the game's page. Lua sends the mod list when the page is ready. The mods then load in the
// list's order. A script that fails, or takes longer than LOAD_MS, doesn't stop the others.
//
// Lua listens for reports only once it has sent the list, so they wait until then. After them comes "started",
// which BEAST's fail-safe (beast.failsafe.lua) waits for.
//
// The mods load from a timer and not in the BEAST_List handler, because triggers sent from inside a handler were
// lost.

export const VERSION = '0.1.0';
export const ASK_MS = 250;        // how often to ask Lua for the mod list, until it arrives
export const GIVE_UP_MS = 30000;  // when to stop asking. The list can still arrive
export const LOAD_MS = 10000;     // how long a script may take to load, and then how long its start(mod) may take
import { createModsLine, LINE_MS } from './modsline.js';
import { createStores } from './storecore.js';
import { createSettings, setActive as setActiveSettings, setOpener as setSettingsOpener } from './settings.js';
import { bannerLine } from './banner.js';
import { createPages } from './pages.js';
import { createSettingsPage } from './settingspage.js';

export { LINE_MS };               // how long the line of loaded mods shows if it can't find its place (modsline.js)
let modsLineCtl = null;
export const FIELD_KIT = 'css/beast/fieldkit.css';   // BEAST's shared classes, loaded before the mods' stylesheets
const FIELD_MAX = 400;

// "0.1.0" -> "0.1", for the line of loaded mods
function shortVersion(v) {
    const s = String(v == null ? '?' : v);
    const t = s.replace(/(\.0)+$/, '');
    return t === '' || t === '0' ? s : t;
}

// The line of loaded mods: every mod in the list, then the skipped ones
export function modsLine(l, status) {
    const parts = l.mods.map(m => `${m.name} ${shortVersion(m.version)}` + (status.get(String(m.name)) === 'failed' ? ' (failed)' : ''));
    for (const s of l.skipped) {
        const why = String(s && s.why || '');
        parts.push(`${s && s.name} (skipped: ${why.length > 60 ? why.slice(0, 57) + '...' : why})`);
    }
    return `BEAST ${shortVersion(l.beast)}: ${parts.length ? parts.join(', ') : 'no mods'}`;
}

function field(v) {
    return String(v == null ? '' : v).replace(/[\t\r\n]+/g, ' ').slice(0, FIELD_MAX);
}

function message(e) {
    return String((e && e.message) || e);
}

function ms(n) {
    return n.toFixed(1);
}

// env: { engine, document, now, setInterval, clearInterval, setTimeout, clearTimeout, importScript(path),
//        addStyle(path, onError), loadInput(), showLine(text, ms), showBanner(mod, text) }
export function createPage(env) {
    const t0 = env.now();
    const queue = [];
    const added = new Set();   // stylesheets and scripts already added
    const status = new Map();  // mod name -> 'loading' | 'loaded' | 'failed'
    let listening = false;     // the list has arrived, so Lua listens for reports
    let pending = null;
    let list = null;
    let extraLists = 0;
    let asks = 0;
    let gaveUp = false;
    let timer = null;
    let workMs = 0;            // ms spent on adding the mods' stylesheets
    let hubOpen = null;        // from Lua's hub-open and hub-close. null: not known yet, which counts as open
    const hubFns = new Set();  // onHubGate's listeners
    const noticed = new Set(); // notices already shown ("mod\ttext")
    let worldEvents = 0;

    function send(line) {
        try {
            env.engine.trigger('BEAST_Report', line);
        } catch (e) {
            // the report itself failed, so there is no way to report this
        }
    }

    function flush() {
        while (queue.length) send(queue.shift());
    }

    function report(mod, st, text) {
        const line = [mod, st, text].map(field).join('\t');
        if (listening) send(line);
        else queue.push(line);
    }

    // The mods' saved data
    const stores = createStores({
        trigger: line => env.engine.trigger('BEAST_StoreSet', line),
        setTimeout: (fn, n) => env.setTimeout(fn, n),
        clearTimeout: id => env.clearTimeout(id),
        report,
    });
    const handles = new Map();   // mod name -> what its start(mod) gets
    const settings = createSettings({ report });
    const pages = createPages({
        document: env.document,
        report,
        trigger: (name, value) => env.engine.trigger(name, value),
        setInterval: (fn, n) => env.setInterval(fn, n),
        clearInterval: id => env.clearInterval(id),
        loadInput: env.loadInput,
        openSettings: mod => settingsPage.open(mod),
    });
    const settingsPage = createSettingsPage({
        document: env.document,
        pages,
        settings,
        trigger: (name, value) => env.engine.trigger(name, value),
        report,
    });

    function handleFor(mod, where) {
        const name = String(mod && mod.name);
        if (!handles.has(name)) {
            const hasPages = pages.handle(name).names().length > 0;
            handles.set(name, { name, version: mod.version, where, store: mod.store === true ? stores.handle(name) : null,
                settings: mod.settings === true ? settings.handle(name) : null, pages: hasPages ? pages.handle(name) : null });
        }
        return handles.get(name);
    }

    function race(promise, what) {
        let limit = null;
        const timeout = new Promise((_, reject) => {
            limit = env.setTimeout(() => reject(new Error(`${what} timed out after ${LOAD_MS} ms`)), LOAD_MS);
        });
        return Promise.race([promise, timeout]).finally(() => env.clearTimeout(limit));
    }

    async function loadMods(l) {
        const mods = l.mods;
        report('BEAST', 'started', `beast.js ${VERSION} on the ${l.where} page: ${mods.length} mods via ${l.via || '?'}`
            + ` ${ms(env.now() - t0)} ms after start, ${asks} asks`);
        added.add(FIELD_KIT);
        env.addStyle(FIELD_KIT, e => report('BEAST', 'fail', `stylesheet ${FIELD_KIT}: ${message(e)}`));
        let nLoaded = 0;
        let tScripts = 0;
        for (const mod of mods) {
            const name = String(mod && mod.name);
            status.set(name, 'loading');
            const errors = [];
            let nFiles = 0;
            const t = env.now();
            // The scripts don't wait for the stylesheets. A stylesheet that fails is reported when it does.
            for (const css of Array.isArray(mod.css) ? mod.css : []) {
                if (added.has(css)) continue;
                added.add(css);
                nFiles += 1;
                try {
                    env.addStyle(css, e => report(name, 'fail', `stylesheet ${css}: ${message(e)}`));
                } catch (e) {
                    errors.push(`stylesheet ${css}: ${message(e)}`);
                }
            }
            const tWork = env.now() - t;
            workMs += tWork;
            for (const js of Array.isArray(mod.scripts) ? mod.scripts : []) {
                if (added.has(js)) continue;
                added.add(js);
                nFiles += 1;
                let m = null;
                try {
                    m = await race(env.importScript(js), js);
                } catch (e) {
                    errors.push(`${js}: ${message(e)}`);
                    continue;
                }
                if (m && typeof m.start === 'function') {
                    try {
                        await race(Promise.resolve(m.start(handleFor(mod, l.where))), `${js} start`);
                    } catch (e) {
                        errors.push(`${js}: start threw: ${message(e)}`);
                    }
                }
            }
            const tMod = env.now() - t;
            tScripts += tMod - tWork;
            if (errors.length) {
                status.set(name, 'failed');
                report(name, 'fail', errors.join('; '));
            } else {
                status.set(name, 'loaded');
                nLoaded += 1;
                report(name, 'loaded', `${mod.version || '?'}: ${nFiles} files in ${ms(tMod)} ms`);
            }
        }
        report('BEAST', 'loaded', `${nLoaded} of ${mods.length} mods loaded on the ${l.where} page; imports took ${ms(tScripts)} ms`
            + `, BEAST's own page work ${ms(workMs)} ms`);
        if (l.where === 'hub') {
            try {
                env.showLine(modsLine(l, status), LINE_MS);
            } catch (e) {
                report('BEAST', 'fail', `the loaded-mods line: ${message(e)}`);
            }
        }
    }

    function parse(arg) {
        let l = arg;
        if (typeof l === 'string') {
            try {
                l = JSON.parse(l);
            } catch (e) {
                return null;
            }
        }
        if (!l || typeof l !== 'object' || typeof l.where !== 'string') return null;
        // Lua's empty table can arrive as an object
        const list = v => (Array.isArray(v) ? v : (v && typeof v === 'object' ? Object.values(v) : []));
        return { where: l.where, via: l.via, beast: l.beast, mods: list(l.mods), skipped: list(l.skipped),
            hubOpen: typeof l.hubOpen === 'boolean' ? l.hubOpen : null, notices: list(l.notices), settings: list(l.settings) };
    }

    // The hub opened or closed. Listeners hear each change, and the current state when they are added.
    function setHub(open) {
        if (hubOpen === open) return;
        hubOpen = open;
        pages.onHub(open);
        for (const fn of [...hubFns]) {
            try {
                fn(open);
            } catch (e) {
                report('BEAST', 'fail', `the hub gate's listener: ${message(e)}`);
            }
        }
    }

    function onHubGate(fn) {
        if (typeof fn !== 'function') return () => {};
        hubFns.add(fn);
        if (hubOpen !== null) {
            try {
                fn(hubOpen);
            } catch (e) {
                report('BEAST', 'fail', `the hub gate's listener: ${message(e)}`);
            }
        }
        return () => hubFns.delete(fn);
    }

    function asObject(arg) {
        if (typeof arg === 'string') {
            try {
                return JSON.parse(arg);
            } catch (e) {
                return null;
            }
        }
        return arg && typeof arg === 'object' ? arg : null;
    }

    function onWorld(arg) {
        const w = asObject(arg);
        if (!w) return;
        worldEvents += 1;
        if (w.event === 'park-close') pages.onPark(false);
        else if (typeof w.hubOpen === 'boolean') setHub(w.hubOpen);
        else if (w.event === 'hub-open' || w.event === 'hub-close') setHub(w.event === 'hub-open');
    }

    // Show a text in the banner, once per page
    function notice(mod, text) {
        const key = `${mod}\t${text}`;
        if (noticed.has(key)) return;
        noticed.add(key);
        if (typeof env.showBanner !== 'function') return;
        try {
            env.showBanner(String(mod), String(text));
        } catch (e) {
            report('BEAST', 'fail', `the banner: ${message(e)}`);
        }
    }

    function onNotice(arg) {
        const n = asObject(arg);
        if (n && n.text != null) notice(n.mod == null ? 'BEAST' : n.mod, n.text);
    }

    function onList(arg) {
        if (list !== null || pending !== null) {
            extraLists += 1;
            return;
        }
        const l = parse(arg);
        if (l === null) {
            report('BEAST', 'fail', `a list that isn't one: ${field(typeof arg === 'string' ? arg : typeof arg).slice(0, 120)}`);
            return;
        }
        // Do these now and not in tick(), because a BEAST_World that comes after the list is newer than it
        if (l.hubOpen !== null) setHub(l.hubOpen);
        for (const n of l.notices) if (n && n.text != null) notice(n.mod == null ? 'BEAST' : n.mod, n.text);
        // Before any mod starts, so that start(mod) has them
        settings.onList(l.settings);
        if (l.where === 'hub' || l.where === 'park') pages.onList(l.mods, l.where);
        pending = l;
    }

    function tick() {
        if (pending !== null) {
            list = pending;
            pending = null;
            env.clearInterval(timer);
            timer = null;
            listening = true;
            flush();
            loadMods(list).catch(e => report('BEAST', 'fail', `loading the mods stopped: ${message(e)}`));
            return;
        }
        if (gaveUp) return;
        asks += 1;
        try {
            env.engine.trigger('BEAST_Hello', VERSION);
        } catch (e) {
            // the next tick asks again
        }
        if (env.now() - t0 > GIVE_UP_MS) {
            gaveUp = true;
            report('BEAST', 'fail', `no list from BEAST's Lua within ${GIVE_UP_MS / 1000} s; still listening`);
        }
    }

    function start() {
        env.engine.on('BEAST_List', onList);
        env.engine.on('BEAST_Store', p => stores.onPush(p));
        env.engine.on('BEAST_World', onWorld);
        env.engine.on('BEAST_Notice', onNotice);
        env.engine.on('BEAST_Settings', p => settings.onPush(p));
        env.engine.on('BEAST_Page', p => pages.onPush(p));
        env.engine.on('BEAST_SettingsDone', d => settingsPage.onDone(d));
        timer = env.setInterval(tick, ASK_MS);
    }

    return {
        start,
        report,
        stores,
        settings,
        pages,
        settingsPage,
        onHubGate,
        hubOpen: () => hubOpen,
        page: () => ({ version: VERSION, where: list ? list.where : null, status: new Map(status), extraLists, hubOpen, worldEvents,
            notices: noticed.size, shownPage: pages.shown() ? `${pages.shown().mod}:${pages.shown().name}` : null }),
    };
}

function gameEnv() {
    const perf = globalThis.performance;
    return {
        engine: globalThis.engine,
        document: globalThis.document,
        loadInput: () => import('/js/common/core/Input.js'),
        now: perf && typeof perf.now === 'function' ? () => perf.now() : () => Date.now(),
        setInterval: (fn, n) => globalThis.setInterval(fn, n),
        clearInterval: id => globalThis.clearInterval(id),
        setTimeout: (fn, n) => globalThis.setTimeout(fn, n),
        clearTimeout: id => globalThis.clearTimeout(id),
        importScript: path => import('/' + path),
        addStyle: (path, onError) => {
            const link = document.createElement('link');
            link.type = 'text/css';
            link.rel = 'stylesheet';
            link.href = path;
            link.onerror = () => onError(new Error('failed to load'));
            (document.head || document.body || document.documentElement).appendChild(link);
        },
        showLine: text => {
            if (modsLineCtl === null) {
                modsLineCtl = createModsLine({
                    document,
                    now: () => Date.now(),
                    setInterval: (fn, n) => globalThis.setInterval(fn, n),
                    clearInterval: id => globalThis.clearInterval(id),
                    setTimeout: (fn, n) => globalThis.setTimeout(fn, n),
                });
            }
            modsLineCtl.show(text);
        },
        showBanner: (mod, text) => bannerLine(mod, text),
    };
}

let current = null;

// For mods: write to BEAST's log, and find out what has loaded on this page
export function report(mod, status, text) {
    if (current) current.report(mod, status, text);
}

export function page() {
    return current ? current.page() : { version: VERSION, where: null, status: new Map(), extraLists: 0 };
}

// For toolbar.js: whether a mod's page or BEAST's settings page is open
export function pageShown() {
    return current ? !!(current.pages.shown() || current.pages.top()) : false;
}

// For data.js and rows.js: calls fn(open) when the hub opens or closes, and at once if BEAST already
// knows which it is. Returns a function that stops it.
export function onHubGate(fn) {
    return current ? current.onHubGate(fn) : () => {};
}

if (globalThis.engine && typeof globalThis.engine.on === 'function' && typeof globalThis.engine.trigger === 'function') {
    current = createPage(gameEnv());
    setActiveSettings(current.settings);
    setSettingsOpener(mod => current.settingsPage.open(mod));
    current.start();
}
