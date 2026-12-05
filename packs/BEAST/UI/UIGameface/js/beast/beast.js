// BEAST page loader: js/beast/beast.js. Spec 4.3, 4.4; phase 1 plan step 5. From the S4 prototype (X3, X4).
//
// BEAST's launchers load the game's own two scripts, then this one as a separate module script, so a
// broken beast.js can't stop the game's page. It gets the page's mod list from BEAST's Lua (pushed from
// the page's ready callback, and asked for with BEAST_Hello until it arrives), then loads each mod's
// stylesheets and scripts in list order. Each script import runs in its own try/catch and is raced
// against LOAD_MS, so one broken mod, or one whose import never settles, can't stop the others.
//
// Reports go to Lua's log as BEAST_Report "mod<TAB>status<TAB>text". Lua listens only from the page's
// ready callback (spec 2.53), the same moment it pushes the list, so reports wait in a queue until a list
// has arrived. The first one is "BEAST started": Lua's fail-safe expects it after the push (stage e).
// Work is driven from the page's own interval, not from inside the engine.on handler (Gameface pitfall
// seen in the browser harness: triggers started inside a handler were lost).
//
// Mods may import this module ('/js/beast/beast.js') for report() and page(): the same URL gives the
// same module instance as the launcher's.
//
// A mod script may export start(mod) (phase 2 plan step 4): once the script has imported, beast.js calls
// it with the mod's page handle { name, version, where, store }, once per script and page. store is the
// mod's slot on the page (storecore.js) when the mod registered a store in Lua, else null. A start that
// throws fails the mod like a script that doesn't import.

export const VERSION = '0.1.0';
export const ASK_MS = 250;        // how often to ask for the list until it arrives
export const GIVE_UP_MS = 30000;  // stop asking after this long (the list may still come)
export const LOAD_MS = 10000;     // one script's import may take this long; then the next one loads
import { createModsLine, LINE_MS } from './modsline.js';
import { createStores } from './storecore.js';

export { LINE_MS };               // the loaded-mods line's fallback time (modsline.js)
let modsLineCtl = null;
export const FIELD_KIT = 'css/beast/fieldkit.css';   // BEAST's shared classes (4.7), before the mods' stylesheets
const FIELD_MAX = 400;

// "0.1.0" -> "0.1", as the line shows versions (4.6: "BEAST 0.1: GeneLens 0.1")
function shortVersion(v) {
    const s = String(v == null ? '?' : v);
    const t = s.replace(/(\.0)+$/, '');
    return t === '' || t === '0' ? s : t;
}

// the loaded-mods line (4.6): every mod in the list, then the skipped ones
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

// env: { engine, now, setInterval, clearInterval, setTimeout, clearTimeout, importScript(path), addStyle(path, onError), showLine(text, ms) }
export function createPage(env) {
    const t0 = env.now();
    const queue = [];
    const added = new Set();   // stylesheets and scripts added on this page: each once
    const status = new Map();  // mod name -> 'loading' | 'loaded' | 'failed'
    let listening = false;     // a list arrived, so Lua listens for reports
    let pending = null;
    let list = null;
    let extraLists = 0;
    let asks = 0;
    let gaveUp = false;
    let timer = null;
    let workMs = 0;            // BEAST's own page work, for C14 (plan 9a)

    function send(line) {
        try {
            env.engine.trigger('BEAST_Report', line);
        } catch (e) {
            // nothing to tell: the report itself is what failed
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

    // the mods' store slots on this page (storecore.js); Lua's pushes come from the start
    const stores = createStores({
        trigger: line => env.engine.trigger('BEAST_StoreSet', line),
        setTimeout: (fn, n) => env.setTimeout(fn, n),
        clearTimeout: id => env.clearTimeout(id),
        report,
    });
    const handles = new Map();   // mod name -> the page handle start(mod) gets

    function handleFor(mod, where) {
        const name = String(mod && mod.name);
        if (!handles.has(name)) {
            handles.set(name, { name, version: mod.version, where, store: mod.store === true ? stores.handle(name) : null });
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
            // stylesheets don't block the scripts: a failure is reported when it happens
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
        // the hub page carries the loaded-mods line, above the game's Build label and
        // only while that label shows (modsline.js; S17 8.3)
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
        // Lua's empty table may arrive as an object, not an array
        const list = v => (Array.isArray(v) ? v : (v && typeof v === 'object' ? Object.values(v) : []));
        return { where: l.where, via: l.via, beast: l.beast, mods: list(l.mods), skipped: list(l.skipped) };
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
            // asked again on the next tick
        }
        if (env.now() - t0 > GIVE_UP_MS) {
            gaveUp = true;
            report('BEAST', 'fail', `no list from BEAST's Lua within ${GIVE_UP_MS / 1000} s; still listening`);
        }
    }

    function start() {
        env.engine.on('BEAST_List', onList);
        env.engine.on('BEAST_Store', p => stores.onPush(p));
        timer = env.setInterval(tick, ASK_MS);
    }

    return {
        start,
        report,
        stores,
        page: () => ({ version: VERSION, where: list ? list.where : null, status: new Map(status), extraLists }),
    };
}

function gameEnv() {
    const perf = globalThis.performance;
    return {
        engine: globalThis.engine,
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
    };
}

let current = null;

// for mods: report to BEAST's log, and what page this is
export function report(mod, status, text) {
    if (current) current.report(mod, status, text);
}

export function page() {
    return current ? current.page() : { version: VERSION, where: null, status: new Map(), extraLists: 0 };
}

if (globalThis.engine && typeof globalThis.engine.on === 'function' && typeof globalThis.engine.trigger === 'function') {
    current = createPage(gameEnv());
    current.start();
}
