// PanelHookTest's hub page (lab/p4; phase 4 plan 5d E8; Trade Center Master release 1 plan B3). Test equipment, not a
// product. Three hooks on the game's storage info panel through BEAST's component hooks: "a" and "b" each keep a chip at
// the end of the panel's action buttons, the place Trade Center Master's Quick List takes; "c" throws on every call, so
// BEAST switches it off after three and the chips stay. No game imports at the top, so Node tests it.
export const ROOT = 'AnimalStorageInfoPanel_root';
export const ACTIONS = '.AnimalStorageInfoPanel_actionButtonsContainer';

// the chip at the end of the panel's actions, put back if the game's redraw dropped it; nothing else
export function keepChip(doc, el, id, text) {
    const host = el.querySelector(ACTIONS);
    if (!host || host.querySelector(`.PanelHookTest_${id}`)) return;
    const c = doc.createElement('div');
    c.className = `BEAST_chip PanelHookTest_${id}`;
    c.textContent = text;
    host.appendChild(c);
}

// the three hooks, through BEAST's addComponentHook
export function install(addComponentHook, doc) {
    return [
        addComponentHook({ mod: 'PanelHookTest', id: 'a', root: ROOT, order: 1, after: el => keepChip(doc, el, 'a', 'PH-A') }),
        addComponentHook({ mod: 'PanelHookTest', id: 'b', root: ROOT, order: 2, after: el => keepChip(doc, el, 'b', 'PH-B') }),
        addComponentHook({ mod: 'PanelHookTest', id: 'c', root: ROOT, order: 3, after: () => { throw new Error('PanelHookTest c fails on purpose'); } }),
    ];
}

// BEAST calls it once the script has imported (beast.js)
export async function start() {
    const { addComponentHook } = await import('/js/beast/hooks.js');
    install(addComponentHook, globalThis.document);
}
