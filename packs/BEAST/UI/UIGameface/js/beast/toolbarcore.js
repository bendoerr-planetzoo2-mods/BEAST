// BEAST's buttons in the zoo's left toolbar: js/beast/toolbarcore.js (phase 4 plan 5d E8; Zoo Breeding Master release 1
// plan B7). The logic; toolbar.js wires it to the page, and mods take it from hooks.js:
//
//   import { addToolbarButton } from '/js/beast/hooks.js';
//   const remove = addToolbarButton({ mod: 'ZooBreedingMaster', id: 'main', icon: 'img/icons/Icon_Heart.svg',
//       label: 'Zoo Breeding Master', order: 10, onClick: () => page.show(), isOn: () => page.isShown() });
//
// The game's tools column (ToolsBar.js, root ToolsBar_root: Foliage, Terrain, Barriers, Paths, then Demolish and
// Multi-select) is the game's own preact tree, which it redraws; nothing is put in it. BEAST keeps one dock of its own
// under the page's body, placed every TICK_MS from the column's box, as PZ2QoL's launcher was in daily play:
// - just above the column, as wide, its buttons centred as the column's are; the lowest order nearest the column;
// - hidden while the column is (its 'hidden' class: the management screens, photo and camera modes, hidden UI);
// - the game's alert buttons above (NotificationsModule_buttons) keep their room: when the dock would reach them, the
//   buttons of the highest order go first, then the dock;
// - each button is the game's own round tool button (Button.js classes: Button_root round secondary horizontalHover,
//   its background, pattern, content and Icon_root), so the game's Button.css draws it; 'hover' while the mouse is
//   over it, with its label to its right, and 'toggled' while isOn() says so.
// Each mod's code (onClick, isOn) runs in its own try/catch; an error is reported for its mod, and after MAX_ERRORS
// errors that button is switched off for the run (removed, reported). The other buttons keep running.

export const TOOLS_ROOT = 'ToolsBar_root';
export const ALERTS_ROOT = 'NotificationsModule_buttons';
export const TICK_MS = 250;
export const MAX_ERRORS = 3;
export const LABEL_MAX = 60;
export const ROOM_GAP_PX = 4;                // kept clear under the alert buttons
const ICON = /^img\/icons\/[\w-]+\.svg$/;
const NAME = /^[\w-]{1,40}$/;
const MODIFIERS = 'round secondary horizontalHover';

const message = e => String((e && e.message) || e);

// env: { document, innerHeight(), report(mod, status, text), setInterval, clearInterval }
export function createToolbar(env) {
    const buttons = new Map();     // "mod\tid" -> button
    let dock = null;
    let timer = null;
    let placed = 0;
    let hiddenBy = '';             // why the dock is hidden now: '', 'no column', 'no room'

    function element(tag, className, text) {
        const el = env.document.createElement(tag);
        el.className = className;
        if (text != null) el.textContent = text;
        return el;
    }

    function setClass(el, name, on) {
        if (on) el.classList.add(name);
        else el.classList.remove(name);
    }

    // the column's box when it shows; null while it, or a parent, is hidden
    function visibleBox(el) {
        if (!el) return null;
        for (let n = el; n && n !== env.document.body; n = n.parentNode) {
            if (n.classList && (n.classList.contains('hidden') || n.classList.contains('displayNone'))) return null;
        }
        const r = typeof el.getBoundingClientRect === 'function' ? el.getBoundingClientRect() : null;
        return r && r.width > 0 && r.height > 0 ? r : null;
    }

    // a mod's code, in its own try/catch; MAX_ERRORS errors switch the button off
    function guard(b, what, fn, fallback) {
        try {
            return fn();
        } catch (e) {
            b.errors += 1;
            if (b.errors === 1) env.report(b.mod, 'error', `toolbar button ${b.id}: ${what}: ${message(e)}`);
            if (b.errors >= MAX_ERRORS) switchOff(b, e);
            return fallback;
        }
    }

    function switchOff(b, e) {
        if (b.off) return;
        b.off = true;
        remove(b);
        env.report(b.mod, 'error', `toolbar button ${b.id} switched off after ${MAX_ERRORS} errors; last: ${message(e)}`);
    }

    function remove(b) {
        if (b.slot.parentNode && typeof b.slot.parentNode.removeChild === 'function') b.slot.parentNode.removeChild(b.slot);
        buttons.delete(b.key);
        if (!buttons.size) stop();
    }

    function ensureDock() {
        if (dock) return dock;
        dock = element('div', 'BEAST_toolDock BEAST_toolDockOff');
        // the game under the dock doesn't hear its clicks
        for (const ev of ['mousedown', 'click']) dock.addEventListener(ev, e => e.stopPropagation());
        env.document.body.appendChild(dock);
        return dock;
    }

    // the game's round tool button, its parts carrying the modifiers as Button.js puts them
    function build(b) {
        const slot = element('div', 'BEAST_toolSlot');
        const root = element('div', `Button_root ToolsBar_bigButton ${MODIFIERS}`);
        const parts = [root, element('div', `Button_bg ${MODIFIERS}`), element('div', `Button_bgPattern ${MODIFIERS}`)];
        const content = element('div', `Button_content ${MODIFIERS}`);
        const icon = element('div', `Icon_root Button_icon ${MODIFIERS}`);
        if (icon.style) icon.style.backgroundImage = `url(/${b.icon})`;
        parts.push(content, icon);
        root.appendChild(parts[1]);
        root.appendChild(parts[2]);
        content.appendChild(icon);
        root.appendChild(content);
        const tip = element('div', 'BEAST_chip BEAST_toolTip', b.label);
        slot.appendChild(root);
        slot.appendChild(tip);
        const mark = (name, on) => {
            for (const p of parts) setClass(p, name, on);
        };
        slot.addEventListener('mouseenter', () => {
            mark('hover', true);
            setClass(slot, 'BEAST_toolHover', true);
        });
        slot.addEventListener('mouseleave', () => {
            mark('hover', false);
            setClass(slot, 'BEAST_toolHover', false);
        });
        slot.addEventListener('click', () => {
            if (b.off) return;
            guard(b, 'onClick', () => b.onClick(), undefined);
            sync(b);
        });
        b.slot = slot;
        b.mark = mark;
    }

    function sync(b) {
        if (b.off || typeof b.isOn !== 'function') return;
        const on = guard(b, 'isOn', () => b.isOn() === true, false);
        if (!b.off) b.mark('toggled', on);
    }

    // the dock's buttons, lowest order first (nearest the column), then in the order they came
    function ordered() {
        return [...buttons.values()].sort((x, y) => x.order - y.order || x.seq - y.seq);
    }

    // one tick: the dock above the column, the buttons that fit, each one's toggled state
    function place() {
        if (!dock) return;
        placed += 1;
        const tools = visibleBox(env.document.querySelector(`.${TOOLS_ROOT}`));
        if (!tools || !buttons.size) {
            setClass(dock, 'BEAST_toolDockOff', true);
            hiddenBy = buttons.size ? 'no column' : '';
            return;
        }
        const list = ordered();
        // the dock's children in order; a button already in place stays where it is
        list.forEach((b, i) => {
            if (dock.children[i] !== b.slot) dock.appendChild(b.slot);
            setClass(b.slot, 'BEAST_toolOff', false);
        });
        setClass(dock, 'BEAST_toolDockOff', false);
        if (dock.style) {
            dock.style.left = `${Math.round(tools.left)}px`;
            dock.style.width = `${Math.round(tools.width)}px`;
            dock.style.bottom = `${Math.round(env.innerHeight() - tools.top)}px`;
        }
        const alerts = visibleBox(env.document.querySelector(`.${ALERTS_ROOT}`));
        const room = alerts ? tools.top - alerts.bottom - ROOM_GAP_PX : Infinity;
        const height = () => {
            const r = typeof dock.getBoundingClientRect === 'function' ? dock.getBoundingClientRect() : null;
            return r ? r.height : 0;
        };
        hiddenBy = '';
        let fit = list.length;
        for (let i = list.length - 1; i >= 0 && height() > room; i--) {
            setClass(list[i].slot, 'BEAST_toolOff', true);
            fit = i;
        }
        // no button fits (an empty dock measures nothing): the dock goes
        if (!fit || height() > room) {
            setClass(dock, 'BEAST_toolDockOff', true);
            hiddenBy = 'no room';
            return;
        }
        for (const b of list) sync(b);
    }

    function start() {
        if (timer === null) timer = env.setInterval(place, TICK_MS);
    }

    function stop() {
        if (timer !== null) {
            env.clearInterval(timer);
            timer = null;
        }
        if (dock) setClass(dock, 'BEAST_toolDockOff', true);
    }

    let seq = 0;
    // -> the function that removes the button, or null when it can't be added (reported for its mod)
    function addToolbarButton(spec) {
        const s = spec || {};
        const mod = typeof s.mod === 'string' && s.mod ? s.mod : 'unknown';
        const refuse = why => {
            env.report(mod, 'fail', `toolbar button ${s.id == null ? '?' : String(s.id)}: ${why}`);
            return null;
        };
        if (!NAME.test(String(s.mod || ''))) return refuse('mod must be the mod\'s name');
        if (!NAME.test(String(s.id || ''))) return refuse('id must be letters, digits, _ or -, at most 40');
        if (typeof s.icon !== 'string' || !ICON.test(s.icon)) return refuse('icon must be one of the game\'s, "img/icons/<name>.svg"');
        if (typeof s.label !== 'string' || !s.label || s.label.length > LABEL_MAX) return refuse(`label must be text of 1 to ${LABEL_MAX} characters`);
        if (typeof s.onClick !== 'function') return refuse('onClick must be a function');
        if (s.isOn != null && typeof s.isOn !== 'function') return refuse('isOn must be a function or left out');
        if (s.order != null && (typeof s.order !== 'number' || !isFinite(s.order))) return refuse('order must be a number or left out');
        const key = `${s.mod}\t${s.id}`;
        if (buttons.has(key)) return refuse('added twice');
        const b = { key, mod: s.mod, id: s.id, icon: s.icon, label: s.label, order: s.order || 0, seq: seq++,
            onClick: s.onClick, isOn: s.isOn || null, errors: 0, off: false };
        ensureDock();
        build(b);
        buttons.set(key, b);
        start();
        place();
        return () => {
            if (buttons.get(key) === b) remove(b);
        };
    }

    // for BEAST Console and tests
    function stats() {
        return { buttons: buttons.size, ids: ordered().map(b => `${b.mod}:${b.id}`), placed, hiddenBy, ticking: timer !== null };
    }

    return { addToolbarButton, place, stats, dock: () => dock };
}
