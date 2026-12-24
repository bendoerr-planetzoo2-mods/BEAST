// Hook "c" throws on every call: BEAST switches it off after three errors, while "a" and "b" keep their chips.
export const ROOT = 'AnimalStorageInfoPanel_root';
export const ACTIONS = '.AnimalStorageInfoPanel_actionButtonsContainer';

// The game's redraw can drop the chip
export function keepChip(doc, el, id, text) {
    const host = el.querySelector(ACTIONS);
    if (!host || host.querySelector(`.PanelHookTest_${id}`)) return;
    const c = doc.createElement('div');
    c.className = `BEAST_chip PanelHookTest_${id}`;
    c.textContent = text;
    host.appendChild(c);
}

export function install(addComponentHook, doc) {
    return [
        addComponentHook({ mod: 'PanelHookTest', id: 'a', root: ROOT, order: 1, after: el => keepChip(doc, el, 'a', 'PH-A') }),
        addComponentHook({ mod: 'PanelHookTest', id: 'b', root: ROOT, order: 2, after: el => keepChip(doc, el, 'b', 'PH-B') }),
        addComponentHook({ mod: 'PanelHookTest', id: 'c', root: ROOT, order: 3, after: () => { throw new Error('PanelHookTest c fails on purpose'); } }),
    ];
}

export async function start() {
    const { addComponentHook } = await import('/js/beast/hooks.js');
    install(addComponentHook, globalThis.document);
}
