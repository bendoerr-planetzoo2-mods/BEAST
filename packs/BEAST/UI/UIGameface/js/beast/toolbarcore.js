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
// - just above the column, at the left of its buttons' box (ToolsBar_buttons, inside the root's left padding) and as
//   wide, so its buttons are centred on the column's; the lowest order nearest the column;
// - hidden while the column is (its 'hidden' class: the management screens, photo and camera modes, hidden UI), and
//   while the Zoopedia shows (it covers the column without hiding it);
// - under the game's layers (Layer.js: the pause menu, dialogs, pop-ups): no z-index, and before the game's
//   LayerCollection in the body, so a layer darkens it and takes its clicks as it does the column's (S37b);
// - the game's alert buttons above (NotificationsModule_buttons) keep their room: when the dock would reach them, the
//   buttons of the highest order go first, then the dock;
// - each button is the game's own round tool button, its parts in Button.js's order: Button_root (round secondary
//   horizontalHover, and ToolsBar_bigButton, whose bottom margin is the gap between buttons), Button_bg,
//   Button_bgPattern, ButtonOutline_root (the light ring), Button_content with Icon_root Button_icon; so the game's
//   Button.css and ButtonOutline.css draw it. Every part carries the game's modifiers as Button.js puts them: 'hover'
//   while the mouse is over it, with its label to its right; 'down' while the left button is held on it (off at its
//   release or leaving, as ButtonBehaviour.js); 'toggled' while isOn() says so; 'wildArea' while the HUD is in a
//   Release-to-Wild area (HUD_root's 'RTW', HUDModule.js), as ToolsBar.js gives the game's own tool buttons;
// - when the dock or a button hides, or a BEAST page covers the dock, its hover, down and label are cleared: no
//   mouseleave may come then (photo mode; a button that opens its mod's page, S37).
// Each mod's code (onClick, isOn) runs in its own try/catch; an error is reported for its mod. When onClick or isOn
// throws MAX_ERRORS times in a row (each counts its own; a call that succeeds starts its count again), that button is
// switched off for the run: removed, reported, and its mod and id refused if added again. The other buttons keep
// running. Adding a button places the dock and runs no button's isOn; each tick runs every button's. So isOn runs
// every TICK_MS from the first tick: one that throws until its page is ready is switched off in under a second. An
// isOn that can't answer yet returns false; it doesn't throw.

export const TOOLS_ROOT = 'ToolsBar_root';
export const TOOLS_BUTTONS = 'ToolsBar_buttons';
export const LAYERS = 'LayerCollection';            // Layer.js: the game keeps it last in the body
export const ZOOPEDIA = 'ZoopediaModule_root';      // ZoopediaModule.js: 'hidden' while it is shut
export const ALERTS_ROOT = 'NotificationsModule_buttons';
export const HUD_ROOT = 'HUD_root';
export const WILD_AREA = 'RTW';              // HUD_root's class in a Release-to-Wild area
export const TICK_MS = 250;
export const MAX_ERRORS = 3;
export const LABEL_MAX = 60;
export const ROOM_GAP_PX = 4;                // kept clear under the alert buttons
const ICON = /^img\/icons\/[\w-]+\.svg$/;
const NAME = /^[\w-]{1,40}$/;
const MODIFIERS = 'round secondary horizontalHover';

const message = e => String((e && e.message) || e);

// env: { document, innerHeight(), report(mod, status, text), setInterval, clearInterval, covered() (a BEAST page shows
// over the dock; left out: never) }
export function createToolbar(env) {
    const buttons = new Map();     // "mod\tid" -> button
    const switchedOff = new Set(); // "mod\tid" of the buttons switched off: refused for the run
    let dock = null;
    let timer = null;
    let placed = 0;
    let hiddenBy = '';             // why the dock is hidden now: '', 'no column', 'zoopedia', 'no room'

    function element(tag, className, text) {
        const el = env.document.createElement(tag);
        el.className = className;
        if (text != null) el.textContent = text;
        return el;
    }

    // only a change is written: the ticks set the same classes again and again
    function setClass(el, name, on) {
        if (el.classList.contains(name) === Boolean(on)) return;
        if (on) el.classList.add(name);
        else el.classList.remove(name);
    }

    // the element's box when it shows; null while it, or a parent, is hidden
    function visibleBox(el) {
        if (!el) return null;
        for (let n = el; n && n !== env.document.body; n = n.parentNode) {
            if (n.classList && (n.classList.contains('hidden') || n.classList.contains('displayNone'))) return null;
        }
        const r = typeof el.getBoundingClientRect === 'function' ? el.getBoundingClientRect() : null;
        return r && r.width > 0 && r.height > 0 ? r : null;
    }

    // a mod's code, in its own try/catch; MAX_ERRORS errors in a row from one function switch the button off
    function guard(b, what, fn, fallback) {
        try {
            const value = fn();
            b.errors[what] = 0;
            return value;
        } catch (e) {
            b.errors[what] += 1;
            if (b.errors[what] === 1) env.report(b.mod, 'error', `toolbar button ${b.id}: ${what}: ${message(e)}`);
            if (b.errors[what] >= MAX_ERRORS) switchOff(b, what, e);
            return fallback;
        }
    }

    function switchOff(b, what, e) {
        if (b.off) return;
        b.off = true;
        switchedOff.add(b.key);
        remove(b);
        env.report(b.mod, 'error', `toolbar button ${b.id} switched off for the run after ${MAX_ERRORS} errors in a row; last: ${what}: ${message(e)}`);
    }

    // its slot out of the dock; its key freed only while it is still this button's (its onClick may have removed it
    // and added another with the same id)
    function remove(b) {
        if (b.slot.parentNode && typeof b.slot.parentNode.removeChild === 'function') b.slot.parentNode.removeChild(b.slot);
        if (buttons.get(b.key) === b) buttons.delete(b.key);
        if (!buttons.size) stop();
    }

    function ensureDock() {
        if (dock) return dock;
        dock = element('div', 'BEAST_toolDock BEAST_toolDockOff');
        // the game under the dock doesn't hear its clicks
        for (const ev of ['mousedown', 'click']) dock.addEventListener(ev, e => e.stopPropagation());
        env.document.body.appendChild(dock);
        underLayers();
        return dock;
    }

    // the dock before the game's layers in the body; moved only when it is after them
    function underLayers() {
        const body = env.document.body;
        const layers = env.document.querySelector(`.${LAYERS}`);
        if (!layers || layers.parentNode !== body) return;
        for (let n = layers.nextSibling; n; n = n.nextSibling) {
            if (n === dock) {
                body.insertBefore(dock, layers);
                return;
            }
        }
    }

    // the game's round tool button, its parts carrying the modifiers as Button.js puts them
    function build(b) {
        const slot = element('div', 'BEAST_toolSlot');
        const root = element('div', `Button_root ToolsBar_bigButton ${MODIFIERS}`);
        const bg = element('div', `Button_bg ${MODIFIERS}`);
        const pattern = element('div', `Button_bgPattern ${MODIFIERS}`);
        const outline = element('div', `ButtonOutline_root ${MODIFIERS}`);
        const content = element('div', `Button_content ${MODIFIERS}`);
        const icon = element('div', `Icon_root Button_icon ${MODIFIERS}`);
        if (icon.style) icon.style.backgroundImage = `url(/${b.icon})`;
        for (const p of [bg, pattern, outline, content]) root.appendChild(p);
        content.appendChild(icon);
        const parts = [root, bg, pattern, outline, content, icon];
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
        slot.addEventListener('mouseleave', () => calm(b));
        // the left button only (button 0: ButtonBehaviour.js's isLeftClick)
        slot.addEventListener('mousedown', e => {
            if (!(e && e.button)) mark('down', true);
        });
        slot.addEventListener('mouseup', () => mark('down', false));
        slot.addEventListener('click', () => {
            if (b.off) return;
            guard(b, 'onClick', () => b.onClick(), undefined);
            calmCovered();
            sync(b);
        });
        b.slot = slot;
        b.mark = mark;
    }

    // no hover, press or label: on leaving, and when the button or the dock hides
    function calm(b) {
        b.mark('hover', false);
        b.mark('down', false);
        setClass(b.slot, 'BEAST_toolHover', false);
    }

    // under a page every button: the mouse can't be on one
    function calmCovered() {
        if (typeof env.covered === 'function' && env.covered()) for (const b of buttons.values()) calm(b);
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

    function hide(why) {
        setClass(dock, 'BEAST_toolDockOff', true);
        hiddenBy = why;
        for (const b of buttons.values()) calm(b);
    }

    // the dock above the column, the buttons that fit, their wildArea; true when it shows
    function layout() {
        if (!dock) return false;
        placed += 1;
        const column = env.document.querySelector(`.${TOOLS_ROOT}`);
        const tools = visibleBox(column);
        if (!tools || !buttons.size) {
            hide(buttons.size ? 'no column' : '');
            return false;
        }
        if (visibleBox(env.document.querySelector(`.${ZOOPEDIA}`))) {
            hide('zoopedia');
            return false;
        }
        underLayers();
        const hud = env.document.querySelector(`.${HUD_ROOT}`);
        const wild = Boolean(hud && hud.classList && hud.classList.contains(WILD_AREA));
        const list = ordered();
        // the dock's children in order; a button already in place stays where it is
        list.forEach((b, i) => {
            if (dock.children[i] !== b.slot) dock.appendChild(b.slot);
            setClass(b.slot, 'BEAST_toolOff', false);
            b.mark('wildArea', wild);
        });
        setClass(dock, 'BEAST_toolDockOff', false);
        // across: the column's buttons, so the dock's are centred on theirs (the root's box, should a game update drop
        // the class); up: the dock's bottom on the column's top
        const across = visibleBox(column.querySelector(`.${TOOLS_BUTTONS}`)) || tools;
        if (dock.style) {
            dock.style.left = `${Math.round(across.left)}px`;
            dock.style.width = `${Math.round(across.width)}px`;
            dock.style.bottom = `${Math.round(env.innerHeight() - tools.top)}px`;
        }
        const alerts = visibleBox(env.document.querySelector(`.${ALERTS_ROOT}`));
        const room = alerts ? tools.top - alerts.bottom - ROOM_GAP_PX : Infinity;
        const height = () => {
            const r = typeof dock.getBoundingClientRect === 'function' ? dock.getBoundingClientRect() : null;
            return r ? r.height : 0;
        };
        let fit = list.length;
        for (let i = list.length - 1; i >= 0 && height() > room; i--) {
            setClass(list[i].slot, 'BEAST_toolOff', true);
            calm(list[i]);
            fit = i;
        }
        // no button fits (an empty dock measures nothing): the dock goes
        if (!fit || height() > room) {
            hide('no room');
            return false;
        }
        hiddenBy = '';
        return true;
    }

    // one tick: the dock placed, then each button's toggled state
    function place() {
        if (layout()) for (const b of ordered()) sync(b);
        calmCovered();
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
        if (switchedOff.has(key)) return refuse(`switched off for the run after ${MAX_ERRORS} errors in a row`);
        if (buttons.has(key)) return refuse('added twice');
        const b = { key, mod: s.mod, id: s.id, icon: s.icon, label: s.label, order: s.order || 0, seq: seq++,
            onClick: s.onClick, isOn: s.isOn || null, errors: { onClick: 0, isOn: 0 }, off: false };
        ensureDock();
        build(b);
        buttons.set(key, b);
        start();
        layout();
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
