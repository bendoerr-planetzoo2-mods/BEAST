// BEAST's settings page, with a section for BEAST and one for a mod. It opens from the gear in the header of a
// mod's page, or with openSettings('MyMod') from settings.js.
//
// Lua checks and keeps each value, and sends it back. So the page shows what Lua has: a number beyond its min or
// max comes back as that limit.
//
// In each section, Reset puts back the defaults. Lua answers Reset and each new value with BEAST_SettingsDone, and
// the section says why if one was refused. Lua sends that only to the hub page, so in a park no reason shows.

export const PAGE = 'Settings';
export const TITLE = 'BEAST - Settings';
export const BEAST_OWNER = 'BEAST';

// A value as text, as beast.settings.lua reads it
export function valueText(field, v) {
    if (field.type === 'number') return String(v);
    if (field.type === 'boolean') return v ? 'true' : 'false';
    return String(v).replace(/[%;\r\n]/g, c => `%${c.charCodeAt(0).toString(16).toUpperCase().padStart(2, '0')}`);
}

// The number typed in a box, or null. Commas are only for thousands: "1,500" is a number, "1,5" isn't.
export function parseNumber(s) {
    const t = String(s == null ? '' : s).trim().replace(/[\s_]/g, '');
    if (!/^[+-]?(\d{1,3}(,\d{3})+|\d+)?([.]\d+)?$/.test(t) || !/\d/.test(t)) return null;
    const n = Number(t.replace(/,/g, ''));
    return Number.isFinite(n) ? n : null;
}

// env: { document, pages (createPages), settings (createSettings), trigger(name, value), report(mod, status, text) }
export function createSettingsPage(env) {
    let page = null;
    let owners = [];                   // whose settings are on the page: BEAST, and maybe a mod
    const views = new Map();           // owner -> { updates: Map(key -> update(value)), result, paste }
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

    // Add the control for one setting to its row. Returns a function that shows a value in it.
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
                // Esc drops what was typed, as in the game's own text boxes. pages.js then leaves the box.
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
        const reset = element('div', 'BEAST_setChip', 'Reset');
        reset.addEventListener('click', () => send('BEAST_SettingsReset', owner));
        const result = element('div', 'BEAST_setResult');
        tools.appendChild(reset);
        tools.appendChild(result);
        box.appendChild(tools);
        views.set(owner, { updates, result });
        return box;
    }

    // Lua sent a value
    function onValue(owner, key, value) {
        const view = views.get(owner);
        const update = view && view.updates.get(key);
        if (update) update(value);
    }

    // Handle BEAST_SettingsDone, Lua's answer to a new value or Reset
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
        // Show what Lua has. If the limited value is the one it had before, Lua sent no change.
        if (d.op === 'Set') {
            for (const [key, update] of view.updates) update(env.settings.get(d.owner, key));
        }
        // Say why it was refused, so that it doesn't look like a limited value
        view.result.textContent = d.ok ? '' : String(d.why || '');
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

    // Open the page with BEAST's settings, and those of mod if it declared any
    function open(mod) {
        if (!page) page = env.pages.beastPage(PAGE, TITLE);
        render(mod);
        return page.show();
    }

    return { open, onDone, owners: () => [...owners], page: () => page };
}
