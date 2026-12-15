// ToolbarTest's park script (lab/p4; phase 4 plan 5d E8; Zoo Breeding Master release 1 plan B7). Test equipment, not a
// product. Two buttons above the zoo's tools column: "TT Good" turns on and off with each click; "TT Bad" always throws,
// so BEAST reports it and switches it off after its third error, keeping Good. No game imports at the top, so Node
// tests it.

export function install(addToolbarButton) {
    let on = false;
    const good = addToolbarButton({ mod: 'ToolbarTest', id: 'good', icon: 'img/icons/IconAnimals.svg', label: 'TT Good', order: 1,
        onClick: () => { on = !on; }, isOn: () => on });
    const bad = addToolbarButton({ mod: 'ToolbarTest', id: 'bad', icon: 'img/icons/Icon_Heart.svg', label: 'TT Bad', order: 2,
        onClick: () => { throw new Error('ToolbarTest: Bad always throws'); } });
    return { good, bad, isOn: () => on };
}

// BEAST calls it once the script has imported (beast.js)
export async function start() {
    const { addToolbarButton } = await import('/js/beast/hooks.js');
    install(addToolbarButton);
}
