// BEAST lab: the results panel (docs/2026-12-01 Phase 0 prep.md 2.1).
//
// Plain DOM in its own root under <body>, outside the game's preact tree, styled inline.
// Once a second the page asks the lab's Lua for the results (BEASTLab_Query) and shows them.
// "Copy results" asks the Lua to copy them to the Windows clipboard (BEASTLab_Copy): the page
// has no clipboard that is known to work, the Lua does (api.input.CopyToClipboard).
// Page scripts of test packs report with window.BEASTLab.report(test, check, status, detail).
// Buttons test packs registered (Results.AddAction) show in a row under the header; a click
// sends BEASTLab_Action with the button's id, and the lab's Lua runs it on the next frame.
// Since 0.5.0 the query also says how many test-pack page scripts this page has imported;
// the Lua answers with the list (BEASTLab_Scripts) when it has more, and the panel imports
// each new one once (Results.AddPageScript).

const VERSION = '0.5.0';
const PAGE_LINES = 10;
const ANSWER_MS = 10000;
const QUERY_MS = 1000;

const COLORS = { ok: '#5fd38d', fail: '#ff6b6b', info: '#9fb3c8' };
const ROOT = 'position:absolute; right:1.5rem; top:9rem; width:38rem; flex-direction:column; padding:0.8rem 1rem;'
    + ' background-color:rgba(8,18,28,0.94); border:0.15rem solid #4fd1c5; border-radius:0.5rem; z-index:100000;'
    + ' color:#ffffff; font-size:1.2rem;';
const CHIP = 'position:absolute; right:1.5rem; top:9rem; flex-direction:row; align-items:center; padding:0.4rem 0.8rem;'
    + ' background-color:rgba(8,18,28,0.94); border:0.15rem solid #4fd1c5; border-radius:0.5rem; z-index:100000;'
    + ' color:#ffffff; font-size:1.2rem;';
const ROW = 'display:flex; flex-direction:row; align-items:center;';
const BUTTON = 'display:flex; margin-left:0.5rem; padding:0.3rem 0.8rem; background-color:#24384a;'
    + ' border:0.1rem solid #4fd1c5; border-radius:0.3rem; color:#ffffff;';

let root = null;
let chip = null;
let countsEl = null;
let noteEl = null;
let listEl = null;
let pagerEl = null;
let olderBtn = null;
let newerBtn = null;
let copyBtn = null;
let chipText = null;
let open = true;
let busy = false;
let busyTimer = -1;
let message = '';
let known = '-1';
let entries = [];
let actions = [];
let actionsEl = null;
let actionsKey = '';
let offset = 0;
let answered = false;
let scriptsKnown = 0;
const imported = new Set();
const startedAt = Date.now();

function el(tag, style, text) {
    const e = document.createElement(tag);
    e.setAttribute('style', style || '');
    if (text !== undefined) e.textContent = text;
    return e;
}

function button(label, onClick) {
    const b = el('div', BUTTON, label);
    b.addEventListener('click', e => {
        e.stopPropagation();
        try {
            onClick();
        } catch (err) {
            message = 'Panel error: ' + String((err && err.message) || err);
            render();
        }
    });
    return b;
}

// one field of a report: printable ASCII, no tabs or line ends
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

export function report(test, check, status, detail) {
    return send('BEASTLab_Report', [test, check, status, detail].map(field).join('\t'));
}

function where() {
    try {
        const href = String(window.location.href || '');
        if (/BEAST(Lab)?HUD/i.test(href)) return 'park';
        if (/BEAST(Lab)?Frontend/i.test(href)) return 'hub';
        return href.split('/').pop() || 'page';
    } catch (e) {
        return 'page';
    }
}

function parse(text) {
    const lines = String(text).split('\n');
    const version = lines.shift();
    const list = [];
    const acts = [];
    for (const line of lines) {
        if (!line) continue;
        if (line.startsWith('#action\t')) {
            const [, id, label] = line.split('\t');
            acts.push({ id, label: label || id });
            continue;
        }
        const [time, test, check, status, repeats, detail] = line.split('\t');
        list.push({ time, test, check, status, repeats: Number(repeats) || 1, detail: detail || '' });
    }
    return { version, list, acts };
}

// the buttons test packs registered; rebuilt only when they change
function renderActions() {
    const key = actions.map(a => a.id + '\t' + a.label).join('\n');
    actionsEl.setAttribute('style', ROW + ' flex-wrap:wrap; margin-top:0.4rem;' + (actions.length ? ' display:flex;' : ' display:none;'));
    if (key === actionsKey) return;
    actionsKey = key;
    while (actionsEl.firstChild) actionsEl.removeChild(actionsEl.firstChild);
    for (const a of actions) {
        const b = button(a.label, () => {
            message = send('BEASTLab_Action', a.id) ? `Sent: ${a.label}` : 'Send failed: no connection to the game.';
            render();
        });
        b.setAttribute('style', BUTTON + ' margin-left:0; margin-right:0.5rem; margin-top:0.2rem; border-color:#f6c445;');
        actionsEl.appendChild(b);
    }
}

function counts() {
    const c = { ok: 0, fail: 0, info: 0 };
    for (const e of entries) c[e.status in c ? e.status : 'info']++;
    return c;
}

function countsText() {
    const c = counts();
    return `${c.ok} ok · ${c.fail} fail · ${c.info} info`;
}

// one line per entry: status, "test · check: detail" (wraps when long), time
function lineEl(e) {
    const row = el('div', ROW + ' margin-top:0.2rem; align-items:flex-start;');
    const color = COLORS[e.status] || COLORS.info;
    row.appendChild(el('div', `display:flex; width:3.4rem; color:${color};`, e.status));
    const head = `${e.test} · ${e.check}` + (e.repeats > 1 ? ` (x${e.repeats})` : '');
    row.appendChild(el('div', 'display:flex; flex:1; font-size:1.1rem; color:#ffffff;', head + (e.detail ? ': ' + e.detail : '')));
    row.appendChild(el('div', 'display:flex; margin-left:0.5rem; color:#6f8496; font-size:1rem;', e.time));
    return row;
}

function render() {
    if (!root) return;
    root.setAttribute('style', ROOT + (open ? ' display:flex;' : ' display:none;'));
    chip.setAttribute('style', CHIP + (open ? ' display:none;' : ' display:flex;'));
    countsEl.textContent = countsText();
    chipText.textContent = `BEAST lab · ${countsText()}`;
    renderActions();
    copyBtn.setAttribute('style', BUTTON + (busy ? ' opacity:0.5;' : ''));
    let note = message;
    if (!note) {
        if (!answered) {
            note = Date.now() - startedAt > ANSWER_MS
                ? "No answer from the lab's Lua: its page events are not registered."
                : "Waiting for the lab's Lua…";
        } else {
            note = 'Copy results, then paste them into chat.';
        }
    }
    noteEl.textContent = note;
    while (listEl.firstChild) listEl.removeChild(listEl.firstChild);
    const end = Math.max(0, entries.length - offset);
    const start = Math.max(0, end - PAGE_LINES);
    for (const e of entries.slice(start, end)) listEl.appendChild(lineEl(e));
    const paged = entries.length > PAGE_LINES;
    pagerEl.setAttribute('style', ROW + ' margin-top:0.5rem;' + (paged ? ' display:flex;' : ' display:none;'));
    olderBtn.setAttribute('style', BUTTON + (start > 0 ? '' : ' opacity:0.4;'));
    newerBtn.setAttribute('style', BUTTON + (offset > 0 ? '' : ' opacity:0.4;'));
}

function copy() {
    if (busy) return;
    busy = true;
    message = 'Copying…';
    render();
    if (!send('BEASTLab_Copy', new Date().toISOString())) {
        busy = false;
        message = 'Copy failed: no connection to the game.';
        return render();
    }
    clearTimeout(busyTimer);
    busyTimer = setTimeout(() => {
        if (!busy) return;
        busy = false;
        message = "Copy failed: no answer from the lab's Lua.";
        render();
    }, ANSWER_MS);
}

function build() {
    root = el('div', ROOT);
    const head = el('div', ROW);
    head.appendChild(el('div', 'display:flex; font-size:1.4rem; color:#4fd1c5;', 'BEAST lab'));
    countsEl = el('div', 'display:flex; flex:1; margin-left:0.8rem; color:#c9d3dc;', '');
    head.appendChild(countsEl);
    copyBtn = button('Copy results', copy);
    head.appendChild(copyBtn);
    head.appendChild(button('Hide', () => {
        open = false;
        render();
    }));
    root.appendChild(head);
    actionsEl = el('div', ROW);
    root.appendChild(actionsEl);
    noteEl = el('div', 'display:flex; margin-top:0.4rem; color:#c9d3dc;', '');
    root.appendChild(noteEl);
    listEl = el('div', 'display:flex; flex-direction:column; margin-top:0.3rem;');
    root.appendChild(listEl);
    pagerEl = el('div', ROW);
    pagerEl.appendChild(el('div', 'display:flex; flex:1;'));
    olderBtn = button('Older', () => {
        offset = Math.min(offset + PAGE_LINES, Math.max(0, entries.length - PAGE_LINES));
        render();
    });
    newerBtn = button('Newer', () => {
        offset = Math.max(0, offset - PAGE_LINES);
        render();
    });
    pagerEl.appendChild(olderBtn);
    pagerEl.appendChild(newerBtn);
    root.appendChild(pagerEl);
    chip = el('div', CHIP);
    chipText = el('div', 'display:flex;', '');
    chip.appendChild(chipText);
    chip.addEventListener('click', e => {
        e.stopPropagation();
        open = true;
        render();
    });
    document.body.appendChild(root);
    document.body.appendChild(chip);
}

function start() {
    if (typeof engine === 'undefined' || typeof engine.on !== 'function') return;
    if (!document.body) return setTimeout(start, 250);
    window.BEASTLab = { version: VERSION, report };
    engine.on('BEASTLab_Results', text => {
        try {
            const { version, list, acts } = parse(text);
            known = version;
            entries = list;
            actions = acts;
            const first = !answered;
            answered = true;
            // the first answer is the proof that page-to-Lua events work: the
            // lab's Lua listeners exist only from the view's ready callback,
            // which comes up to 4 s after this script starts in a park (spec 2.53)
            if (first) report('lab', `panel (${where()})`, 'ok', `panel ${VERSION} shown; page-to-Lua events work`);
            render();
        } catch (e) {
            message = 'Bad results from Lua: ' + String((e && e.message) || e);
            render();
        }
    });
    engine.on('BEASTLab_Scripts', text => {
        const paths = String(text).split('\n').filter(p => p);
        scriptsKnown = paths.length;
        for (const path of paths) {
            if (imported.has(path)) continue;
            imported.add(path);
            const name = path.split('/').slice(-2).join('/');
            import(path).then(
                () => report('lab', `page script ${name} (${where()})`, 'ok', `imported ${path}`),
                err => report('lab', `page script ${name} (${where()})`, 'fail', `import ${path} failed: ${String((err && err.message) || err)}`));
        }
    });
    engine.on('BEASTLab_CopyResult', result => {
        clearTimeout(busyTimer);
        busy = false;
        const text = String(result);
        message = /^ok/.test(text) ? 'Copied: ' + text.replace(/^ok:\s*/, '') + '. Paste into chat.' : 'Copy failed: ' + text.replace(/^fail:\s*/, '');
        render();
    });
    build();
    render();
    setInterval(() => {
        // the game's UI may re-render the body: put the panel back if it was removed
        if (document.body && !root.parentNode) document.body.appendChild(root);
        if (document.body && !chip.parentNode) document.body.appendChild(chip);
        send('BEASTLab_Query', `${known}|${scriptsKnown}`);
        if (!answered) render();
    }, QUERY_MS);
}

// let the game's own UI mount first
setTimeout(start, 1500);
