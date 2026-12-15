// BEAST Debug's panel, the logic (spec 4.8; phase 1 plan step 9). panel.js wires it to the page; this file
// takes everything it uses from `env`, so Node can test it.
//
// A "BEAST" chip at the top right opens the panel: BEAST's log a page at a time (the game's UI never
// scrolls by itself, so pages and buttons, like the lab's panel), the loaded packs, the mods and their
// status, the profiler (phase 2 step 8: each mod's hook and tick code per game frame, slowest first, with
// Start, Stop and Reset), and Copy (everything to the clipboard, through Lua). While the panel is open it asks Lua every
// ASK_MS for log lines newer than the last it has; while closed it does nothing.

export const VERSION = '0.2.2';
export const ASK_MS = 1000;
export const PAGE_LINES = 12;
export const KEEP = 500;          // log lines kept on the page (BEAST keeps 500 too)
export const COPY_SHOW_MS = 4000;
export const PROFILE_LINES = 16;   // profiler rows shown

const COLORS = { info: '#9fb3c8', warn: '#f0c060', error: '#ff6b6b' };
const BOX = 'display:flex;position:absolute;right:1.5rem;top:9rem;z-index:9998;border-radius:0.4rem;'
    + 'background-color:rgba(18,28,38,0.92);color:#dfe7ef;font-size:0.85rem;';
const PANEL = BOX + 'width:46rem;flex-direction:column;padding:0.8rem 1rem;';
const CHIP = BOX + 'flex-direction:row;align-items:center;padding:0.3rem 0.7rem;';
const ROW = 'display:flex;flex-direction:row;align-items:center;flex-wrap:wrap;margin-top:0.4rem;';
const BUTTON = 'display:flex;margin-right:0.4rem;padding:0.25rem 0.7rem;background-color:#24384a;border-radius:0.3rem;';
const LINE = 'display:flex;flex-direction:row;margin-top:0.2rem;';

function list(v) {
    return Array.isArray(v) ? v : (v && typeof v === 'object' ? Object.values(v) : []);
}

// env: { engine, document, setInterval, clearInterval, setTimeout, clearTimeout }
export function createDebugPanel(env) {
    const state = { open: false, view: 'log', page: 0, entries: [], seq: 0, dropped: 0, packs: [], mods: [], beast: '?', copy: '', copyData: '',
        profile: null, guard: '', fetch: '' };
    let chip = null;
    let root = null;
    let timer = null;
    let copyTimer = null;
    let copyDataTimer = null;

    function el(tag, style, text) {
        const e = env.document.createElement(tag);
        e.style.cssText = style;
        if (text != null) e.textContent = String(text);
        return e;
    }

    function button(label, fn, on) {
        const b = el('div', BUTTON + (on ? 'background-color:#3d6080;' : ''), label);
        b.addEventListener('click', fn);
        return b;
    }

    function ask() {
        try {
            env.engine.trigger('BEASTDebug_Get', String(state.seq));
            if (state.view === 'profile') env.engine.trigger('BEASTDebug_Profile', 'get');
        } catch (e) {
            // asked again in ASK_MS
        }
    }

    // the profiler: 'on', 'off', 'reset' or 'get'; Lua answers BEAST_Profile
    function profile(cmd) {
        try {
            env.engine.trigger('BEASTDebug_Profile', cmd);
        } catch (e) {
            // asked again in ASK_MS
        }
    }

    function pages() {
        return Math.max(1, Math.ceil(state.entries.length / PAGE_LINES));
    }

    function setView(v) {
        state.view = v;
        state.page = 0;
        if (v === 'profile') profile('get');
        render();
    }

    function render() {
        if (!root || !state.open) return;
        while (root.firstChild) root.removeChild(root.firstChild);
        const head = `BEAST ${state.beast} · BEAST Debug ${VERSION} · ${state.entries.length} log lines`
            + (state.dropped ? `, ${state.dropped} dropped` : '');
        root.appendChild(el('div', 'display:flex;font-weight:bold;', head));
        const buttons = el('div', ROW);
        buttons.appendChild(button('Log', () => setView('log'), state.view === 'log'));
        buttons.appendChild(button(`Packs (${state.packs.length})`, () => setView('packs'), state.view === 'packs'));
        buttons.appendChild(button(`Mods (${state.mods.length})`, () => setView('mods'), state.view === 'mods'));
        buttons.appendChild(button('Profile', () => setView('profile'), state.view === 'profile'));
        if (state.view === 'profile') {
            const on = !!(state.profile && state.profile.on);
            buttons.appendChild(button(on ? 'Stop' : 'Start', () => profile(on ? 'off' : 'on')));
            buttons.appendChild(button('Reset', () => profile('reset')));
        }
        if (state.view === 'log') {
            buttons.appendChild(button('Older', () => { state.page = Math.min(state.page + 1, pages() - 1); render(); }));
            buttons.appendChild(button('Newer', () => { state.page = Math.max(state.page - 1, 0); render(); }));
            buttons.appendChild(el('div', 'display:flex;margin-right:0.4rem;', `page ${state.page + 1} of ${pages()}`));
        }
        buttons.appendChild(button(state.copy || 'Copy', copy));
        buttons.appendChild(button(state.copyData || 'Copy BEAST data', copyData));
        buttons.appendChild(button('Close', close));
        root.appendChild(buttons);
        const body = el('div', 'display:flex;flex-direction:column;margin-top:0.4rem;');
        if (state.view === 'log') {
            const end = state.entries.length - state.page * PAGE_LINES;
            for (const e of state.entries.slice(Math.max(0, end - PAGE_LINES), end)) {
                const line = el('div', LINE + `color:${COLORS[e.level] || COLORS.info};`, `${e.n}  ${e.t}  ${e.source}: ${e.text}`);
                body.appendChild(line);
            }
        } else if (state.view === 'packs') {
            body.appendChild(el('div', LINE, state.packs.join(', ') || 'no packs listed'));
            // BEAST's park guard (phase 4 plan 3.12): its last answer and what it stands on
            if (state.guard) body.appendChild(el('div', LINE, state.guard));
            // BEAST's park animal fetch (5d E5): what it did and its slowest frame
            if (state.fetch) body.appendChild(el('div', LINE, state.fetch));
        } else if (state.view === 'profile') {
            for (const text of profileLines(state.profile)) body.appendChild(el('div', LINE, text));
        } else {
            for (const m of state.mods) {
                body.appendChild(el('div', LINE + `color:${m.status === 'skipped' ? COLORS.warn : COLORS.info};`,
                    `${m.name} ${m.version}: ${m.status}${m.why ? ` (${m.why})` : ''}${m.pages ? `; pages: ${m.pages}` : ''}${m.hooks ? `; hooks: ${m.hooks}` : ''}${m.tick ? `; tick: ${m.tick}` : ''}${m.store ? `; store: ${m.store}` : ''}`));
            }
            if (!state.mods.length) body.appendChild(el('div', LINE, 'no mods'));
        }
        root.appendChild(body);
    }

    // the profiler's report, as lines: per game frame (the page's own figures too, from its timing reports)
    function profileLines(p) {
        if (!p) return ['asking BEAST for the profiler...'];
        if (p.missing) return ['this BEAST has no profiler'];
        const ms = n => (typeof n === 'number' ? n.toFixed(3) : '?');
        const out = [`profiler ${p.on ? 'on' : 'off'} · ${p.frames} game frames · mods ${ms(p.mods)} ms a game frame on average · BEAST ${ms(p.beast)} ms`
            + ` · open regions ${p.open || 0}`];
        for (const w of ['hub', 'park']) {
            if (typeof p[w] === 'number') out.push(`page work on the ${w} page: ${ms(p[w])} ms a game frame (its last timing report)`);
        }
        const rows = list(p.rows);
        for (const r of rows.slice(0, PROFILE_LINES)) {
            out.push(`${r.mod} ${r.what}: ${ms(r.perFrame)} ms a game frame on average · ${r.calls} calls · slowest call ${ms(r.max)} ms`);
        }
        const more = Math.max(0, rows.length - PROFILE_LINES) + (p.more || 0);
        if (more > 0) out.push(`${more} more (Copy has them all)`);
        if (!rows.length) out.push(p.on ? 'no mod code ran yet' : 'Start times each mod\'s hooks and ticks per game frame');
        return out;
    }

    function onProfile(p) {
        if (!p || typeof p !== 'object') return;
        state.profile = p;
        render();
    }

    // Lua's answer to BEASTDebug_Get: only lines newer than the last kept are added
    function onLog(p) {
        if (!p || typeof p !== 'object') return;
        const last = state.entries.length ? state.entries[state.entries.length - 1].n : 0;
        for (const e of list(p.entries)) {
            if (e && e.n > last) state.entries.push(e);
        }
        if (state.entries.length > KEEP) state.entries.splice(0, state.entries.length - KEEP);
        if (typeof p.seq === 'number' && p.seq > state.seq) state.seq = p.seq;
        if (typeof p.dropped === 'number') state.dropped = p.dropped;
        state.packs = list(p.packs).map(String);
        state.mods = list(p.mods);
        if (p.beast) state.beast = String(p.beast);
        if (typeof p.guard === 'string') state.guard = p.guard;
        if (typeof p.fetch === 'string') state.fetch = p.fetch;
        render();
    }

    function copy() {
        try {
            env.engine.trigger('BEASTDebug_Copy', 'copy');
            state.copy = 'Copying...';
        } catch (e) {
            state.copy = 'copy failed';
        }
        render();
    }

    function onCopyResult(text) {
        state.copy = String(text);
        render();
        env.clearTimeout(copyTimer);
        copyTimer = env.setTimeout(() => { state.copy = ''; render(); }, COPY_SHOW_MS);
    }

    // Copy BEAST data: everything under tData.BEAST, through Lua (phase 2 plan 3.5)
    function copyData() {
        try {
            env.engine.trigger('BEASTDebug_CopyData', 'data');
            state.copyData = 'Copying...';
        } catch (e) {
            state.copyData = 'copy failed';
        }
        render();
    }

    function onCopyDataResult(text) {
        state.copyData = String(text);
        render();
        env.clearTimeout(copyDataTimer);
        copyDataTimer = env.setTimeout(() => { state.copyData = ''; render(); }, COPY_SHOW_MS);
    }

    function open() {
        state.open = true;
        chip.style.display = 'none';
        root.style.display = 'flex';
        render();
        ask();
        if (timer === null) timer = env.setInterval(ask, ASK_MS);
    }

    function close() {
        state.open = false;
        env.clearInterval(timer);
        timer = null;
        root.style.display = 'none';
        chip.style.display = 'flex';
    }

    function start() {
        chip = el('div', CHIP, 'BEAST');
        chip.addEventListener('click', open);
        root = el('div', PANEL);
        root.style.display = 'none';
        const host = env.document.body || env.document.documentElement;
        host.appendChild(chip);
        host.appendChild(root);
        env.engine.on('BEAST_Log', onLog);
        env.engine.on('BEASTDebug_CopyResult', onCopyResult);
        env.engine.on('BEASTDebug_CopyDataResult', onCopyDataResult);
        env.engine.on('BEAST_Profile', onProfile);
    }

    return { start, open, close, state, chip: () => chip, root: () => root, _onLog: onLog, _onCopyResult: onCopyResult, _onCopyDataResult: onCopyDataResult,
        _onProfile: onProfile, _profileLines: profileLines };
}
