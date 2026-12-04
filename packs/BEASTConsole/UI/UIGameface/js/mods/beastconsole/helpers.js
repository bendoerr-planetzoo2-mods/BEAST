// BEAST Console's helpers (phase 1 plan 9.18): the names a console line can use, beside the console's own
// (log, copy, help, $_, S). Everything comes from `env`, so Node tests them on a fake page.
//
// Row helpers read the Trading and Storage lists as the game draws them: each row (MarketAnimalListItem),
// its name column (where BEAST's badge box sits, spec 4.7), the box and each mod's badge in it.

export const ROW = '.MarketAnimalListItem_root';
export const HOST = '.ListItem_labelContainer';
export const BOX = '.BEAST_rowBadges';
export const VIEWPORT_CLASS = 'Repeater_root';    // the game's list (Repeater.js): rows outside it aren't shown
export const DUMP_NODES = 400;
export const TEXT_CHARS = 40;
export const STYLE_PROPS = ['display', 'position', 'visibility', 'opacity', 'color', 'font-size', 'width', 'height', 'transform', 'overflow'];
export const LEAF_PROPS = ['color', 'opacity', 'visibility', 'font-size', 'width', 'height'];
export const DEBUG_TOOLS = '/js/common/debug/DebugToolImports.js';
export const INSPECTOR = 'Toggle Div Visualiser';
// Frontier's debug actions the console won't run, and why
export const REFUSED = {
    'Toggle Render Visualiser': 'it sets preact.options.afterUpdate to its own function, and to undefined when hidden, '
        + "so BEAST's row helper loses its hook",
};

export const HELP = {
    '$(sel, root)': 'the first element for a CSS selector',
    '$$(sel, root)': 'every element for a CSS selector, as an array',
    'rect(el)': 'an element\'s place on screen { x, y, w, h }; el may be a selector',
    'text(el)': 'an element\'s text',
    'describe(el)': 'one line: tag, classes, text, size and place',
    'dump(el, depth)': 'the element tree below el, one line a node, text nodes with their values',
    'style(el, ...props)': 'computed style values (a short default list)',
    'rows()': 'every Trading or Storage row, top first: animal id, shown, transform, name column, badge box, badges',
    'first()': 'the first row shown, in detail (its badges\' text elements and their styles); .el is the row element',
    'stats()': "BEAST's row-helper counters (rows.js rowStats)",
    'frames(n)': 'waits n animation frames',
    'wait(ms)': 'waits ms',
    'every(ms, n, fn)': 'runs fn n times, every ms (0: every frame), and returns each result with its time',
    'game(path)': 'imports a game module, e.g. game("common/lib/preact")',
    'actions()': "Frontier's debug actions loaded on this page",
    'action(name)': 'runs one of them (the Render Visualiser is refused)',
    'inspector()': "turns Frontier's DOM inspector (Div Visualiser) on or off",
};

function round(n) {
    return Math.round(Number(n) * 10) / 10;
}

// env: { document, now, requestFrame, setTimeout, importModule(path), getComputedStyle?, source?, rowStats? }
export function createHelpers(env) {
    const doc = env.document;

    function node(x, root) {
        if (typeof x === 'string') return (node(root) || doc).querySelector(x);
        return x || null;
    }

    function $(sel, root) {
        return node(sel, root);
    }

    function $$(sel, root) {
        return Array.from((node(root) || doc).querySelectorAll(sel));
    }

    function classes(e) {
        return String((e && e.className) || '').trim().split(/\s+/).filter(Boolean);
    }

    function rect(x) {
        const e = node(x);
        if (!e || typeof e.getBoundingClientRect !== 'function') return null;
        const r = e.getBoundingClientRect();
        return { x: round(r.left), y: round(r.top), w: round(r.width), h: round(r.height) };
    }

    function text(x) {
        const e = node(x);
        return e ? String(e.textContent || '') : null;
    }

    function short(s) {
        const t = String(s).replace(/\s+/g, ' ').trim();
        return t.length > TEXT_CHARS ? `${t.slice(0, TEXT_CHARS)}…` : t;
    }

    // <div.A.B "text" 120x24 @ 30,40>; a text node as #text "value"
    function describe(x) {
        const e = node(x);
        if (!e) return String(e);
        if (e.nodeType === 3) return `#text ${JSON.stringify(String(e.nodeValue))}`;
        if (e.nodeType !== 1) return `#node ${e.nodeName}`;
        let s = `<${String(e.tagName || e.nodeName).toLowerCase()}`;
        for (const c of classes(e)) s += `.${c}`;
        if (e.id) s += `#${e.id}`;
        const t = e.textContent ? short(e.textContent) : '';
        if (t) s += ` ${JSON.stringify(t)}`;
        const r = rect(e);
        if (r) s += ` ${r.w}x${r.h} @ ${r.x},${r.y}`;
        return `${s}>`;
    }

    // one line a node, two spaces of indent a level (the console turns indent into padding)
    function dump(x, depth = 4) {
        const e = node(x);
        if (!e) return String(e);
        const lines = [];
        let count = 0;
        function walk(n, d, indent) {
            if (count >= DUMP_NODES) return;
            count += 1;
            if (n.nodeType === 3) {
                lines.push(`${indent}"${String(n.nodeValue)}" (${String(n.nodeValue).length} chars)`);
                return;
            }
            const inline = n.style && n.style.cssText ? ` style="${n.style.cssText}"` : '';
            lines.push(indent + describe(n) + inline);
            const kids = Array.from(n.childNodes || []);
            if (d <= 0) {
                if (kids.length) lines.push(`${indent}  … ${kids.length} children`);
                return;
            }
            for (const k of kids) walk(k, d - 1, `${indent}  `);
        }
        walk(e, depth, '');
        if (count >= DUMP_NODES) lines.push(`… stopped at ${DUMP_NODES} nodes`);
        return lines.join('\n');
    }

    function style(x, ...props) {
        const e = node(x);
        if (!e) return null;
        const list = props.length ? props : STYLE_PROPS;
        const out = {};
        let cs = null;
        try {
            cs = env.getComputedStyle ? env.getComputedStyle(e) : null;
        } catch (err) {
            cs = null;
        }
        for (const p of list) {
            const camel = p.replace(/-([a-z])/g, (m, c) => c.toUpperCase());
            let v;
            if (cs) v = typeof cs.getPropertyValue === 'function' ? cs.getPropertyValue(p) : undefined;
            if ((v === undefined || v === '') && cs) v = cs[camel];
            if ((v === undefined || v === '') && e.style) v = e.style[camel];
            out[p] = v === undefined ? '' : String(v);
        }
        return out;
    }

    function animalId(rowEl) {
        const src = env.source;
        if (!src) return null;
        try {
            const ctx = src.contextOf(rowEl);
            return ctx ? src.get(ctx, 'id') : null;
        } catch (err) {
            return null;
        }
    }

    // the Repeater places each row with an inline transform on the row or a parent
    function transformOf(rowEl) {
        for (let n = rowEl, i = 0; n && i < 4; n = n.parentNode, i++) {
            if (n.style && n.style.transform) return n.style.transform;
        }
        return '';
    }

    function viewportOf(rowEl) {
        for (let n = rowEl, i = 0; n && i < 12; n = n.parentNode, i++) {
            if (classes(n).includes(VIEWPORT_CLASS)) return rect(n);
        }
        return null;
    }

    function shownIn(r, vp) {
        if (!r || !vp) return 'unknown';
        if (r.y >= vp.y && r.y + r.h <= vp.y + vp.h) return 'yes';
        if (r.y + r.h > vp.y && r.y < vp.y + vp.h) return 'part';
        return 'no';
    }

    // the elements in a badge that hold text themselves
    function leaves(badge, detail) {
        const out = [];
        const walk = n => {
            const kids = Array.from(n.childNodes || []);
            const own = kids.filter(k => k.nodeType === 3).map(k => String(k.nodeValue)).join('');
            if (own) {
                const l = { cls: classes(n).join('.'), text: own, rect: rect(n) };
                if (detail) {
                    l.textNodes = kids.filter(k => k.nodeType === 3).length;
                    l.style = style(n, ...LEAF_PROPS);
                }
                out.push(l);
            }
            for (const k of kids) if (k.nodeType === 1) walk(k);
        };
        walk(badge);
        return out;
    }

    function rowInfo(rowEl, i, vp, detail) {
        const r = rect(rowEl);
        const host = rowEl.querySelector(HOST);
        const box = host ? host.querySelector(BOX) : null;
        const info = { i, id: animalId(rowEl), shown: shownIn(r, vp), y: r && r.y, h: r && r.h, transform: transformOf(rowEl),
            host: host ? rect(host) : null, box: null, badges: [] };
        if (box) {
            info.box = rect(box);
        } else if (rowEl.querySelector(BOX)) {
            info.box = 'outside its name column';
        }
        for (const b of box ? Array.from(box.childNodes) : []) {
            if (b.nodeType !== 1) continue;
            const badge = { cls: classes(b).join('.'), text: short(b.textContent || ''), rect: rect(b) };
            if (detail) badge.leaves = leaves(b, true);
            info.badges.push(badge);
        }
        Object.defineProperty(info, 'el', { value: rowEl, enumerable: false });
        return info;
    }

    function rowEls() {
        const list = $$(ROW).map(e => ({ e, r: rect(e) })).filter(x => x.r && x.r.h > 0);
        list.sort((a, b) => a.r.y - b.r.y);
        return list.map(x => x.e);
    }

    function rows() {
        const els = rowEls();
        const vp = els.length ? viewportOf(els[0]) : null;
        return els.map((e, i) => rowInfo(e, i, vp, false));
    }

    function first() {
        const els = rowEls();
        const vp = els.length ? viewportOf(els[0]) : null;
        for (let i = 0; i < els.length; i++) {
            const r = rect(els[i]);
            if (shownIn(r, vp) === 'no') continue;
            const info = rowInfo(els[i], i, vp, true);
            info.viewport = vp;
            return info;
        }
        return null;
    }

    function stats() {
        return typeof env.rowStats === 'function' ? env.rowStats() : null;
    }

    function frames(n = 1) {
        return new Promise(resolve => {
            let k = 0;
            const step = () => {
                k += 1;
                if (k >= n) resolve(env.now());
                else env.requestFrame(step);
            };
            env.requestFrame(step);
        });
    }

    function wait(ms) {
        return new Promise(resolve => env.setTimeout(() => resolve(ms), ms));
    }

    async function every(ms, n, fn) {
        const out = [];
        const t0 = env.now();
        for (let i = 0; i < n; i++) {
            const t = round(env.now() - t0);
            try {
                out.push({ t, v: await fn(i) });
            } catch (err) {
                out.push({ t, error: String((err && err.message) || err) });
            }
            if (i < n - 1) await (ms > 0 ? wait(ms) : frames(1));
        }
        return out;
    }

    function game(path) {
        let p = String(path).replace(/^\/+/, '').replace(/^js\//, '');
        if (!p.endsWith('.js')) p += '.js';
        return env.importModule(`/js/${p}`);
    }

    async function actions() {
        const m = await env.importModule(DEBUG_TOOLS);
        return Object.keys(m.debugActionByName || {}).sort();
    }

    async function action(name, ...args) {
        if (REFUSED[name]) throw new Error(`refused: ${name}: ${REFUSED[name]}`);
        const m = await env.importModule(DEBUG_TOOLS);
        const a = m.debugActionByName && m.debugActionByName[name];
        if (!a || typeof a.callback !== 'function') throw new Error(`no debug action "${name}" on this page`);
        a.callback(...args);
        return `ran ${name}`;
    }

    function inspector() {
        return action(INSPECTOR);
    }

    return { $, $$, rect, text, describe, dump, style, rows, first, stats, frames, wait, every, game, actions, action, inspector };
}
