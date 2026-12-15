// BEAST's settings page: js/beast/settingspage.js (phase 4 plan 5d E4; Trade Center Master release 1 plan B5, its 3.4).
//
// One page for the declared settings (BEAST.Settings, settings.js). It shows over a mod's page, opened from the gear in
// that page's header (pages.js), or by a mod's page code: import { openSettings } from '/js/beast/settings.js';
// openSettings('TradeCenterMaster'). First BEAST's own settings (the global action pause), then the mod's.
// - A number is a text box: Enter or leaving it sends the value; a choice is a chip per option; a boolean, a chip that
//   toggles. Lua checks and keeps the value and pushes it back (BEAST_Settings), so the page shows what Lua holds: a
//   number past its min or max comes back held to it.
// - Per section: Copy (the owner's settings on the clipboard, through Lua), a box to paste them into and Paste, and
//   Forget (every value back to its default). Lua answers each (BEAST_SettingsDone); the section shows the result.
// - Labels are the fields' help text, else their keys. No other text (TCM spec 1.3).

export const PAGE = 'Settings';
export const TITLE = 'BEAST - Settings';
export const BEAST_OWNER = 'BEAST';
const DONE_WORDS = { Copy: 'Copied', Paste: 'Pasted', Forget: 'Forgotten' };

// a value as Lua reads it (BEAST.Settings textValue): a choice escapes %, ;, CR and LF
export function valueText(field, v) {
    if (field.type === 'number') return String(v);
    if (field.type === 'boolean') return v ? 'true' : 'false';
    return String(v).replace(/[%;\r\n]/g, c => `%${c.charCodeAt(0).toString(16).toUpperCase().padStart(2, '0')}`);
}

// a number typed in a box: digits with an optional sign and a decimal point; commas only as thousands separators
// ("1,500"; "1,5" is refused); or null
export function parseNumber(s) {
    const t = String(s == null ? '' : s).trim().replace(/[\s_]/g, '');
    if (!/^[+-]?(\d{1,3}(,\d{3})+|\d+)?([.]\d+)?$/.test(t) || !/\d/.test(t)) return null;
    const n = Number(t.replace(/,/g, ''));
    return Number.isFinite(n) ? n : null;
}

// env: { document, pages (createPages), settings (createSettings), trigger(name, value), report(mod, status, text) }
export function createSettingsPage(env) {
    let page = null;
    let owners = [];                   // the owners shown now
    const views = new Map();           // owner -> { fields: Map(key -> update(value)), result }
    let stops = [];

    function element(tag, className, text) {
        const el = env.document.createElement(tag);
        el.className = className;
        if (text != null) el.textContent = text;
        return el;
    }

    function send(name, line) {
        try {
            env.trigger(name, line);
        } catch (e) {
            env.report(BEAST_OWNER, 'fail', `the settings page: ${name}: ${(e && e.message) || e}`);
        }
    }

    function set(owner, field, v) {
        send('BEAST_SettingsSet', `${owner}\t${field.key}\t${valueText(field, v)}`);
    }

    // a field's control; returns its update(value)
    function control(owner, field, row) {
        const value = () => env.settings.get(owner, field.key);
        if (field.type === 'number') {
            const box = element('input', 'BEAST_setNumber');
            box.type = 'text';
            const show = v => { box.value = v == null ? '' : String(v); };
            const commit = () => {
                const n = parseNumber(box.value);
                if (n === null || n === value()) show(value());
                else set(owner, field, n);
            };
            box.addEventListener('keydown', e => {
                if (e.key === 'Enter' || e.keyCode === 13) commit();
                // Esc drops what was typed, as the game's text boxes do; the page (pages.js) then takes the caret out
                if (e.key === 'Escape' || e.keyCode === 27) show(value());
            });
            box.addEventListener('blur', commit);
            row.appendChild(box);
            if (field.min != null || field.max != null) {
                row.appendChild(element('div', 'BEAST_setRange', `${field.min ?? ''}–${field.max ?? ''}`));
            }
            show(value());
            return show;
        }
        if (field.type === 'boolean') {
            const chip = element('div', 'BEAST_setChip');
            chip.addEventListener('click', () => set(owner, field, !value()));
            row.appendChild(chip);
            const show = v => {
                chip.textContent = v ? 'On' : 'Off';
                chip.classList[v ? 'add' : 'remove']('BEAST_setOn');
            };
            show(value());
            return show;
        }
        const chips = new Map();
        for (const option of Array.isArray(field.options) ? field.options : Object.values(field.options || {})) {
            const chip = element('div', 'BEAST_setChip', String(option));
            chip.addEventListener('click', () => set(owner, field, option));
            chips.set(option, chip);
            row.appendChild(chip);
        }
        const show = v => {
            for (const [option, chip] of chips) chip.classList[option === v ? 'add' : 'remove']('BEAST_setOn');
        };
        show(value());
        return show;
    }

    function section(owner) {
        const fields = env.settings.handle(owner).fields();
        const box = element('div', 'BEAST_setSection');
        box.appendChild(element('div', 'BEAST_setOwner', owner));
        const updates = new Map();
        for (const field of fields) {
            const row = element('div', 'BEAST_setRow');
            row.appendChild(element('div', 'BEAST_setLabel', field.help || field.key));
            updates.set(field.key, control(owner, field, row));
            box.appendChild(row);
        }
        const tools = element('div', 'BEAST_setRow');
        const copy = element('div', 'BEAST_setChip', 'Copy');
        copy.addEventListener('click', () => send('BEAST_SettingsCopy', owner));
        const paste = element('input', 'BEAST_setPaste');
        paste.type = 'text';
        const pasteGo = element('div', 'BEAST_setChip', 'Paste');
        pasteGo.addEventListener('click', () => {
            if (String(paste.value).trim() === '') return;
            send('BEAST_SettingsPaste', `${owner}\t${String(paste.value).replace(/[\r\n]+/g, ' ')}`);
        });
        const forget = element('div', 'BEAST_setChip', 'Forget');
        forget.addEventListener('click', () => send('BEAST_SettingsForget', owner));
        const result = element('div', 'BEAST_setResult');
        for (const el of [copy, paste, pasteGo, forget, result]) tools.appendChild(el);
        box.appendChild(tools);
        views.set(owner, { updates, result, paste });
        return box;
    }

    // a value pushed from Lua, for an owner shown now
    function onValue(owner, key, value) {
        const view = views.get(owner);
        const update = view && view.updates.get(key);
        if (update) update(value);
    }

    // Lua's answer to Copy, Paste, Forget or a write
    function onDone(arg) {
        let d = arg;
        if (typeof d === 'string') {
            try {
                d = JSON.parse(d);
            } catch (e) {
                return;
            }
        }
        if (!d || typeof d.owner !== 'string') return;
        const view = views.get(d.owner);
        if (!view) return;
        // a write: the boxes show what Lua holds, even when its fitted value was the one it held, so no push came
        // (Old Man, Kitten on #77)
        if (d.op === 'Set') {
            for (const [key, update] of view.updates) update(env.settings.get(d.owner, key));
            // a refused write says why, so it isn't taken for a value held to its limit (the reviewers on #77)
            view.result.textContent = d.ok ? '' : String(d.why || '');
            return;
        }
        if (d.ok) {
            view.result.textContent = DONE_WORDS[d.op] || '';
            if (d.op === 'Paste') view.paste.value = '';
            if (d.why) view.result.textContent += ` (${d.why})`;
        } else {
            view.result.textContent = String(d.why || '');
        }
    }

    function render(mod) {
        for (const stop of stops) stop();
        stops = [];
        views.clear();
        while (page.body.firstChild) page.body.removeChild(page.body.firstChild);
        owners = [BEAST_OWNER];
        if (mod && mod !== BEAST_OWNER && env.settings.owners().includes(mod)) owners.push(mod);
        for (const owner of owners) {
            page.body.appendChild(section(owner));
            stops.push(env.settings.handle(owner).onChange((key, value) => onValue(owner, key, value)));
        }
    }

    // the page over mod's page: BEAST's settings, then mod's when it declared some
    function open(mod) {
        if (!page) page = env.pages.beastPage(PAGE, TITLE);
        render(mod);
        return page.show();
    }

    return { open, onDone, owners: () => [...owners], page: () => page };
}
