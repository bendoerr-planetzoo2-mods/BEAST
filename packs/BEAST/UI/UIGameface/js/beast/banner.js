// BEAST's error banner (spec 4.7): a mod tells the player something went wrong, top centre, in the field
// kit's look (.BEAST_banner). The last MAX_LINES messages show; a click closes it; it closes itself after
// BANNER_MS. Each message also goes to BEAST's log.
//
//   import { showBanner } from '/js/beast/banner.js';
//   showBanner('GeneLensMaster', 'score badges failed and were switched off');
import { report } from './beast.js';

export const BANNER_MS = 15000;
export const MAX_LINES = 3;

// env: { document, setTimeout, clearTimeout }
export function createBanner(env) {
    let el = null;
    let lines = [];
    let timer = null;

    function close() {
        if (el && el.parentNode) el.parentNode.removeChild(el);
        el = null;
        lines = [];
        env.clearTimeout(timer);
        timer = null;
    }

    function show(mod, text) {
        lines.push(`${mod}: ${text}`);
        if (lines.length > MAX_LINES) lines = lines.slice(-MAX_LINES);
        if (!el) {
            el = env.document.createElement('div');
            el.className = 'BEAST_banner';
            el.addEventListener('click', close);
            (env.document.body || env.document.documentElement).appendChild(el);
        }
        while (el.firstChild) el.removeChild(el.firstChild);
        for (const line of lines) {
            const d = env.document.createElement('div');
            d.className = 'BEAST_bannerLine';
            d.textContent = line;
            el.appendChild(d);
        }
        env.clearTimeout(timer);
        timer = env.setTimeout(close, BANNER_MS);
    }

    return { show, close, lines: () => [...lines] };
}

const banner = typeof document !== 'undefined'
    ? createBanner({ document, setTimeout: (fn, n) => setTimeout(fn, n), clearTimeout: id => clearTimeout(id) })
    : null;

export function showBanner(mod, text) {
    report(mod, 'fail', `banner: ${text}`);
    bannerLine(mod, text);
}

// a line on the page's one banner without a report: BEAST's own notices, which Lua has logged already
// (beast.js; phase 4 plan 3.12)
export function bannerLine(mod, text) {
    if (banner) banner.show(String(mod), String(text));
}
