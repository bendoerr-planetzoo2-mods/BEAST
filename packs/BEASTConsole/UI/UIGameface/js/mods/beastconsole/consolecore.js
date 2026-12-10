// BEAST Console's panel and runner (phase 1 plan 9.18), a developer pack. console.js wires it to the page;
// this file takes everything it uses from `env`, so Node can test it.
//
// A "JS" chip at the top right (left of BEAST Debug's) opens a panel at the bottom right, clear of the
// Trading and Storage lists: a text box that runs a line of JS in the page (Enter or Run; Up and Down recall
// earlier lines), the last lines of output, and Copy, which sends the whole output to Lua for the clipboard.
// A line runs as an expression first, then as statements, inside an async function, so `await` works; the
// helpers (helpers.js) and the console's own names are its parameters. If the page can't build code from
// text, the console falls back to commands: a helper's name and its arguments ("dump .BEAST_rowBadges 3").
// Closed, it runs nothing.

export const VERSION = '0.1.0';
export const SHOW_LINES = 24;      // output lines on screen
export const SHOW_CHARS = 300;     // one line on screen at most this long
export const KEEP_LINES = 3000;    // output lines kept for Copy
export const KEEP_CHARS = 20000;   // one result kept at most this long
export const COPY_MAX = 200000;    // characters in one copy, the newest kept
export const RUN_MS = 10000;       // a line's promise is awaited this long
export const HISTORY = 50;
export const COPY_SHOW_MS = 4000;
export const MAX_ITEMS = 50;       // array items and object keys shown
export const DEPTH = 3;            // object levels shown
export const KEY = { ENTER: 13, ESCAPE: 27, UP: 38, DOWN: 40 };

export const OWN_HELP = {
    'log(...x)': 'prints values as the line runs',
    'copy(x)': 'puts one value on the clipboard (through Lua)',
    'help()': 'this list',
    '$_': 'the last result',
    'S': 'an object kept between lines, for your own values',
};

const COLORS = { in: '#9fd0ff', out: '#dfe7ef', log: '#b8c7d6', err: '#ff6b6b' };
const PREFIX = { in: '> ', out: '', log: '', err: '! ' };
const BOX = 'display:flex;position:absolute;z-index:9999;border-radius:0.4rem;'
    + 'background-color:rgba(18,28,38,0.94);color:#dfe7ef;font-size:0.8rem;';
// under BEAST Debug's chip (right 1.5rem, top 9rem), outside a mod page's card (92vw wide, centred): at 7.5rem it sat over
// the page's top-right corner (the TCM actions pane critique, F16). One layer under BEAST Debug's (9998): its open
// panel, at the same place, draws over the chip, so its buttons stay pressable (Kitten on #90)
const CHIP = `${BOX}z-index:9997;right:1.5rem;top:11rem;flex-direction:row;align-items:center;padding:0.3rem 0.7rem;`;
const PANEL = `${BOX}right:1.5rem;bottom:3rem;width:52rem;flex-direction:column;padding:0.7rem 0.9rem;`;
const ROW = 'display:flex;flex-direction:row;align-items:center;margin-top:0.4rem;';
const BUTTON = 'display:flex;margin-right:0.4rem;padding:0.25rem 0.7rem;background-color:#24384a;border-radius:0.3rem;';
const INPUT = 'display:flex;flex-grow:1;width:48rem;padding:0.3rem 0.5rem;background-color:#0c141c;color:#ffffff;'
    + 'border-width:0.1rem;border-style:solid;border-color:#3d6080;font-size:0.9rem;';
const LINE = 'display:flex;flex-direction:row;margin-top:0.1rem;';

function isNode(x) {
    return typeof x.nodeType === 'number' && typeof x.nodeName === 'string';
}

function isError(x) {
    return x instanceof Error || (typeof x.name === 'string' && typeof x.message === 'string' && 'stack' in x);
}

function defaultDescribe(n) {
    if (n.nodeType === 3) return `#text ${JSON.stringify(String(n.nodeValue))}`;
    const cls = String(n.className || '').trim().split(/\s+/).filter(Boolean).map(c => `.${c}`).join('');
    return `<${String(n.tagName || n.nodeName).toLowerCase()}${cls}>`;
}

// a value as text: strings as they are at the top, elements in one line, objects a few levels deep
export function format(v, opt = {}) {
    const describeNode = opt.describeNode || defaultDescribe;
    const seen = new Set();
    function f(x, depth, top) {
        if (x === undefined) return 'undefined';
        if (x === null) return 'null';
        const t = typeof x;
        if (t === 'string') return top ? x : JSON.stringify(x);
        if (t === 'number' || t === 'boolean' || t === 'bigint') return String(x);
        if (t === 'symbol') return x.toString();
        if (t === 'function') return `ƒ ${x.name || 'anonymous'}()`;
        if (isNode(x)) {
            try {
                return describeNode(x);
            } catch (e) {
                return defaultDescribe(x);
            }
        }
        if (isError(x)) return `${x.name}: ${x.message}`;
        if (typeof x.then === 'function') return 'Promise';
        if (seen.has(x)) return '[cycle]';
        const isList = Array.isArray(x) || (typeof x.length === 'number' && typeof x.item === 'function');
        if (depth <= 0) return isList ? `[… ${x.length}]` : '{…}';
        seen.add(x);
        try {
            if (x instanceof Map) {
                const items = [...x.entries()].slice(0, MAX_ITEMS).map(([k, val]) => `${f(k, depth - 1)} => ${f(val, depth - 1)}`);
                return `Map(${x.size}) {${items.join(', ')}${x.size > MAX_ITEMS ? ', …' : ''}}`;
            }
            if (x instanceof Set) {
                const items = [...x].slice(0, MAX_ITEMS).map(val => f(val, depth - 1));
                return `Set(${x.size}) {${items.join(', ')}${x.size > MAX_ITEMS ? ', …' : ''}}`;
            }
            if (isList) {
                const all = Array.from(x);
                const items = all.slice(0, MAX_ITEMS).map(val => f(val, depth - 1));
                return `[${items.join(', ')}${all.length > MAX_ITEMS ? `, … ${all.length - MAX_ITEMS} more` : ''}]`;
            }
            let keys = [];
            try {
                keys = Object.keys(x);
            } catch (e) {
                keys = [];
            }
            const items = keys.slice(0, MAX_ITEMS).map(k => {
                let val;
                try {
                    val = f(x[k], depth - 1);
                } catch (e) {
                    val = `(throws ${e && e.message})`;
                }
                return `${k}: ${val}`;
            });
            let name = '';
            try {
                const c = Object.getPrototypeOf(x) && Object.getPrototypeOf(x).constructor;
                if (c && c.name && c.name !== 'Object') name = `${c.name} `;
            } catch (e) {
                name = '';
            }
            return `${name}{${items.join(', ')}${keys.length > MAX_ITEMS ? `, … ${keys.length - MAX_ITEMS} more` : ''}}`;
        } finally {
            seen.delete(x);
        }
    }
    return f(v, DEPTH, true);
}

function errorText(e) {
    if (!e || typeof e !== 'object') return String(e);
    let s = e.name ? `${e.name}: ${e.message}` : String(e.message || e);
    if (typeof e.stack === 'string') {
        const at = e.stack.split('\n').filter(l => /^\s*at /.test(l)).slice(0, 2).map(l => l.trim());
        if (at.length) s += `\n  ${at.join('\n  ')}`;
    }
    return s;
}

function isSyntax(e) {
    return !!e && e.name === 'SyntaxError';
}

// the last ";" outside strings, comments and brackets, or -1 (a rough scan: a wrong cut only fails to compile,
// and the line then runs as plain statements)
export function lastSemicolon(code) {
    let last = -1;
    let depth = 0;
    let quote = '';
    for (let i = 0; i < code.length; i++) {
        const c = code[i];
        if (quote) {
            if (c === '\\') i += 1;
            else if (c === quote) quote = '';
            continue;
        }
        if (c === '"' || c === "'" || c === '`') quote = c;
        else if (c === '/' && code[i + 1] === '/') break;
        else if (c === '(' || c === '[' || c === '{') depth += 1;
        else if (c === ')' || c === ']' || c === '}') depth -= 1;
        else if (c === ';' && depth === 0) last = i;
    }
    return last;
}

function arg(w) {
    if (/^-?\d+(\.\d+)?$/.test(w)) return Number(w);
    if (w === 'true') return true;
    if (w === 'false') return false;
    if (w === 'null') return null;
    return w;
}

// env: { engine, document, now, compile(names, body) -> function, setTimeout, clearTimeout, helpers, help? }
export function createConsole(env) {
    const helpers = env.helpers || {};
    const describeNode = typeof helpers.describe === 'function' ? n => helpers.describe(n) : undefined;
    const state = { open: false, mode: '?', modeWhy: '', lines: [], history: [], histPos: 0, last: undefined, S: {},
        busy: false, copy: '', runs: 0 };
    let chip = null;
    let root = null;
    let head = null;
    let input = null;
    let out = null;
    let copyButton = null;
    let copyTimer = null;

    function el(tag, style, text) {
        const e = env.document.createElement(tag);
        e.style.cssText = style;
        if (text != null) e.textContent = String(text);
        return e;
    }

    function button(label, fn) {
        const b = el('div', BUTTON, label);
        b.addEventListener('click', fn);
        return b;
    }

    function secs(ms) {
        return (ms / 1000).toFixed(2);
    }

    function show(v) {
        let s = format(v, { describeNode });
        if (s.length > KEEP_CHARS) s = `${s.slice(0, KEEP_CHARS)} … (${s.length} characters, cut)`;
        return s;
    }

    function add(kind, text) {
        const t = env.now();
        for (const line of String(text).split('\n')) state.lines.push({ kind, text: line, t });
        if (state.lines.length > KEEP_LINES) state.lines.splice(0, state.lines.length - KEEP_LINES);
        render();
    }

    function render() {
        if (!root || !state.open) return;
        head.textContent = `BEAST Console ${VERSION} · eval: ${state.mode} · ${state.lines.length} lines${state.busy ? ' · running' : ''}`;
        copyButton.textContent = state.copy || 'Copy';
        while (out.firstChild) out.removeChild(out.firstChild);
        for (const l of state.lines.slice(-SHOW_LINES)) {
            const indent = /^ */.exec(l.text)[0].length;
            let t = PREFIX[l.kind] + l.text.slice(indent);
            if (t.length > SHOW_CHARS) t = `${t.slice(0, SHOW_CHARS)}…`;
            out.appendChild(el('div', `${LINE}color:${COLORS[l.kind]};${indent ? `padding-left:${indent * 0.4}rem;` : ''}`, t));
        }
    }

    // everything, oldest first; each line run carries the page time it ran at
    function copyText() {
        const head0 = `BEAST Console ${VERSION}: ${state.lines.length} lines, eval: ${state.mode}, copied at page time ${secs(env.now())} s`;
        const body = state.lines.map(l => `${l.kind === 'in' ? secs(l.t) : ''}\t${PREFIX[l.kind]}${l.text}`);
        let text = [head0, ...body].join('\n');
        if (text.length > COPY_MAX) text = `${head0}\n(older lines dropped)\n${text.slice(text.length - COPY_MAX)}`;
        return text;
    }

    function send(text) {
        try {
            env.engine.trigger('BEASTConsole_Copy', text);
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
        copyTimer = env.setTimeout(() => {
            state.copy = '';
            render();
        }, COPY_SHOW_MS);
    }

    function log(...xs) {
        add('log', xs.map(x => (typeof x === 'string' ? x : show(x))).join(' '));
    }

    function copy(x) {
        const s = show(x);
        send(s);
        return `copying ${s.length} characters`;
    }

    function help() {
        const all = { ...(env.help || {}), ...OWN_HELP };
        return Object.keys(all).map(k => `${k}  ${all[k]}`).join('\n');
    }

    function scope() {
        return { ...helpers, log, copy, help, $_: state.last, S: state.S };
    }

    // an expression; else statements returning the part after the last ";" ("S.r = first().el; dump(S.r)");
    // else plain statements
    function compileLine(names, code) {
        const forms = [`return (async () => (${code}\n))();`];
        const cut = lastSemicolon(code);
        if (cut >= 0 && code.slice(cut + 1).trim()) {
            forms.push(`return (async () => {${code.slice(0, cut + 1)}\nreturn (${code.slice(cut + 1)}\n);})();`);
        }
        forms.push(`return (async () => {${code}\n})();`);
        for (let i = 0; i < forms.length - 1; i++) {
            try {
                return env.compile(names, forms[i]);
            } catch (e) {
                if (!isSyntax(e)) throw e;
            }
        }
        return env.compile(names, forms[forms.length - 1]);
    }

    function command(code) {
        const words = code.split(/\s+/);
        const s = scope();
        const name = words[0];
        if (!Object.prototype.hasOwnProperty.call(s, name)) {
            throw new Error(`no helper "${name}" (commands only: ${Object.keys(s).join(', ')})`);
        }
        const v = s[name];
        return typeof v === 'function' ? v(...words.slice(1).map(arg)) : v;
    }

    function evaluate(code) {
        if (state.mode === 'commands') return Promise.resolve().then(() => command(code));
        const s = scope();
        const names = Object.keys(s);
        let fn;
        try {
            fn = compileLine(names, code);
        } catch (e) {
            if (isSyntax(e)) throw e;
            state.mode = 'commands';
            state.modeWhy = errorText(e);
            add('err', `code from text is blocked (${state.modeWhy}): commands only, e.g. "first" or "dump .BEAST_rowBadges 3"`);
            return Promise.resolve().then(() => command(code));
        }
        return fn(...names.map(n => s[n]));
    }

    function race(p, ms) {
        let id = null;
        const timeout = new Promise((resolve, reject) => {
            id = env.setTimeout(() => reject(new Error(`still running after ${ms / 1000} s; its result is dropped`)), ms);
        });
        return Promise.race([Promise.resolve(p), timeout]).finally(() => env.clearTimeout(id));
    }

    async function run(line) {
        const code = String(line == null ? '' : line).trim();
        if (!code) return undefined;
        if (state.busy) {
            add('err', `the last line is still running; not run: ${code}`);
            return undefined;
        }
        state.history.push(code);
        if (state.history.length > HISTORY) state.history.shift();
        state.histPos = state.history.length;
        state.busy = true;
        state.runs += 1;
        add('in', code);
        try {
            const v = await race(evaluate(code), RUN_MS);
            state.last = v;
            add('out', show(v));
            return v;
        } catch (e) {
            add('err', errorText(e));
            return undefined;
        } finally {
            state.busy = false;
            render();
        }
    }

    function submit() {
        const code = input ? String(input.value || '') : '';
        if (input) input.value = '';
        return run(code);
    }

    function recall(step) {
        const n = state.history.length;
        state.histPos = Math.max(0, Math.min(n, state.histPos + step));
        input.value = state.histPos < n ? state.history[state.histPos] : '';
    }

    // keys typed into the box stay there: the game's own key handlers listen on the window
    function onKey(e) {
        const k = e.keyCode;
        if (k === KEY.ENTER || k === KEY.UP || k === KEY.DOWN || k === KEY.ESCAPE) {
            if (typeof e.preventDefault === 'function') e.preventDefault();
        }
        if (typeof e.stopPropagation === 'function') e.stopPropagation();
        if (k === KEY.ENTER) submit();
        else if (k === KEY.UP) recall(-1);
        else if (k === KEY.DOWN) recall(1);
        else if (k === KEY.ESCAPE) input.blur();
    }

    function stop(e) {
        if (e && typeof e.stopPropagation === 'function') e.stopPropagation();
    }

    function clear() {
        state.lines = [];
        render();
    }

    function open() {
        state.open = true;
        chip.style.display = 'none';
        root.style.display = 'flex';
        render();
        try {
            input.focus();
        } catch (e) {
            // clicking the box focuses it
        }
    }

    function close() {
        state.open = false;
        try {
            input.blur();
        } catch (e) {
            // nothing to do
        }
        root.style.display = 'none';
        chip.style.display = 'flex';
    }

    // can the page build code from text (new Function)? If not, commands only
    function detect() {
        try {
            state.mode = env.compile([], 'return 1')() === 1 ? 'Function' : 'commands';
        } catch (e) {
            state.mode = 'commands';
            state.modeWhy = errorText(e);
        }
    }

    function start() {
        detect();
        chip = el('div', CHIP, 'JS');
        chip.addEventListener('click', open);
        root = el('div', PANEL);
        root.style.display = 'none';
        root.addEventListener('mousedown', stop);
        head = el('div', 'display:flex;font-weight:bold;');
        input = env.document.createElement('input');
        input.type = 'text';
        input.style.cssText = INPUT;
        input.addEventListener('keydown', onKey);
        input.addEventListener('keyup', stop);
        input.addEventListener('keypress', stop);
        input.addEventListener('mousedown', stop);
        input.addEventListener('click', () => {
            try {
                input.focus();
            } catch (e) {
                // the click focuses it anyway
            }
        });
        const line = el('div', ROW);
        line.appendChild(input);
        const buttons = el('div', ROW);
        buttons.appendChild(button('Run', submit));
        copyButton = button('Copy', () => send(copyText()));
        buttons.appendChild(copyButton);
        buttons.appendChild(button('Clear', clear));
        buttons.appendChild(button('Close', close));
        out = el('div', 'display:flex;flex-direction:column;margin-top:0.4rem;');
        root.appendChild(head);
        root.appendChild(line);
        root.appendChild(buttons);
        root.appendChild(out);
        const host = env.document.body || env.document.documentElement;
        host.appendChild(chip);
        host.appendChild(root);
        env.engine.on('BEASTConsole_CopyResult', onCopyResult);
        add('log', `BEAST Console ${VERSION}: type JS and press Enter; help() lists the helpers`);
        if (state.mode === 'commands') add('err', `code from text is blocked (${state.modeWhy || 'new Function failed'}): commands only`);
    }

    return { start, open, close, run, submit, clear, copyText, state, chip: () => chip, root: () => root, input: () => input,
        _onKey: onKey, _onCopyResult: onCopyResult };
}
