// BEAST page loader (S4 test build: not BEAST). docs/2026-12-01 Initial Spec.md 4.3, 4.4; experiments X3, X4.
//
// BEAST's launchers load the game's own two scripts and then this one. It gets this page's mod list from
// BEAST's Lua (pushed from the page's ready callback, and asked for until it arrives) and imports each mod's
// scripts in list order, each in its own try/catch, so one broken mod can't stop the others.
// It reports to the BEAST lab through the lab's page event (BEASTLab_Report), whose Lua side the lab registers
// in the page's ready callback; reports are sent again for a few seconds in case the first ones came too early.

const VERSION = 'S4';
const ASK_MS = 250;
const GIVE_UP_MS = 30000;
const t0 = Date.now();
const reports = new Map();
let list = null;
let asks = 0;
let askTimer = -1;

function field(v) {
    return String(v == null ? '' : v).replace(/[\t\r\n]/g, ' ').replace(/[^\x20-\x7e]/g, '?').slice(0, 400);
}

function send(name, value) {
    try {
        if (typeof engine === 'undefined' || typeof engine.trigger !== 'function') return false;
        engine.trigger(name, String(value));
        return true;
    } catch (e) {
        return false;
    }
}

// kept and re-sent: the lab's page events may be registered a little after the first report
function report(test, check, status, detail) {
    const line = [test, check, status, detail].map(field).join('\t');
    reports.set(test + '\t' + check, line);
    send('BEASTLab_Report', line);
}

function resendReports() {
    for (const line of reports.values()) send('BEASTLab_Report', line);
}

async function loadMods(payload) {
    const where = payload.where || 'page';
    const mods = Array.isArray(payload.mods) ? payload.mods : [];
    report('X4', `list received (${where})`, 'ok',
        `${mods.length} mods ${Date.now() - t0} ms after beast.js started, via ${payload.via || '?'} (${asks} asks sent): ${mods.map(m => m.name).join(', ')}`);
    const loaded = [];
    for (const mod of mods) {
        for (const script of Array.isArray(mod.scripts) ? mod.scripts : []) {
            try {
                await import('/' + script);
                loaded.push(mod.name);
            } catch (e) {
                report('X3', `script ${mod.name} (${where})`, 'fail', `${script}: ${String((e && e.message) || e)}`);
            }
        }
    }
    // each test mod's script adds its name to window.BEASTMarks when it runs
    setTimeout(() => {
        const marks = Array.isArray(window.BEASTMarks) ? window.BEASTMarks.slice().sort() : [];
        const expected = mods.map(m => m.name).filter(n => n !== 'BEASTLab').sort();
        const missing = expected.filter(n => !marks.includes(n));
        report('X3', `marks (${where})`, missing.length === 0 && expected.length > 0 ? 'ok' : 'fail',
            `page marked by ${marks.join(', ') || 'nobody'}; imported ${loaded.join(', ') || 'nothing'}`
            + (missing.length ? `; missing ${missing.join(', ')}` : ''));
    }, 500);
}

function onList(text) {
    if (list !== null) return;
    try {
        list = JSON.parse(String(text));
    } catch (e) {
        report('X4', 'list', 'fail', 'not JSON: ' + String(text).slice(0, 120));
        return;
    }
    clearInterval(askTimer);
    loadMods(list);
}

function start() {
    if (typeof engine === 'undefined' || typeof engine.on !== 'function') return;
    engine.on('BEAST_Mods', onList);
    // ask until the list arrives (BEAST's page events exist only once the page is ready)
    askTimer = setInterval(() => {
        if (list !== null) return clearInterval(askTimer);
        asks += 1;
        send('BEAST_Hello', VERSION);
        if (Date.now() - t0 > GIVE_UP_MS) {
            clearInterval(askTimer);
            report('X4', 'list', 'fail', `no list from BEAST's Lua within ${GIVE_UP_MS / 1000} s`);
        }
    }, ASK_MS);
    // send the reports again for ten seconds
    let n = 0;
    const resend = setInterval(() => {
        resendReports();
        if (++n >= 5) clearInterval(resend);
    }, 2000);
}

start();
