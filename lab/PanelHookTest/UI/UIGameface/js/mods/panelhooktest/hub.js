// Hook "c" throws on every call: BEAST switches it off after three errors, while "a" and "b" keep their chips.
// "d", "e" and "f" do the same to what the Genealogy screen draws, which opens only in a zoo. "f" returns false, so it is
// off at once.
export const ROOT = 'AnimalStorageInfoPanel_root';
export const POPUP = 'GenealogyPopup_root';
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

function find(node, className) {
    if (!node || !node.children) return null;
    if (node.attributes && node.attributes.className === className) return node;
    for (const child of node.children) {
        const hit = find(child, className);
        if (hit) return hit;
    }
    return null;
}

export function drawChip(h, drawn, id, text) {
    const left = find(drawn, 'GenealogyPopup_left');
    if (!left) return false;
    left.children = [...left.children, h('div', { className: `BEAST_chip PanelHookTest_${id}` }, text)];
}

export function install(addComponentHook, doc, h) {
    const sees = component => !!component._geneticsContext;
    return [
        addComponentHook({ mod: 'PanelHookTest', id: 'a', root: ROOT, order: 1, after: el => keepChip(doc, el, 'a', 'PH-A') }),
        addComponentHook({ mod: 'PanelHookTest', id: 'b', root: ROOT, order: 2, after: el => keepChip(doc, el, 'b', 'PH-B') }),
        addComponentHook({ mod: 'PanelHookTest', id: 'c', root: ROOT, order: 3, after: () => { throw new Error('PanelHookTest c fails on purpose'); } }),
        addComponentHook({ mod: 'PanelHookTest', id: 'd', root: POPUP, order: 1, sees, change: drawn => drawChip(h, drawn, 'd', 'PH-D') }),
        addComponentHook({ mod: 'PanelHookTest', id: 'e', root: POPUP, order: 2, sees, change: drawn => drawChip(h, drawn, 'e', 'PH-E') }),
        addComponentHook({ mod: 'PanelHookTest', id: 'f', root: POPUP, order: 3, sees, change: drawn => { drawChip(h, drawn, 'f', 'PH-F'); return false; } }),
    ];
}

export async function start() {
    const { addComponentHook } = await import('/js/beast/hooks.js');
    const { h } = await import('/js/common/lib/preact.js');
    install(addComponentHook, globalThis.document, h);
}
