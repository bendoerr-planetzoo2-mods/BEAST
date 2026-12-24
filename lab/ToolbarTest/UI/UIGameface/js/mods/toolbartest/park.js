// "TT Bad" always throws: BEAST reports it and switches it off after its third error, while "TT Good" stays.

export function install(addToolbarButton) {
    let on = false;
    const good = addToolbarButton({ mod: 'ToolbarTest', id: 'good', icon: 'img/icons/IconAnimals.svg', label: 'TT Good', order: 1,
        onClick: () => { on = !on; }, isOn: () => on });
    const bad = addToolbarButton({ mod: 'ToolbarTest', id: 'bad', icon: 'img/icons/Icon_Heart.svg', label: 'TT Bad', order: 2,
        onClick: () => { throw new Error('ToolbarTest: Bad always throws'); } });
    return { good, bad, isOn: () => on };
}

export async function start() {
    const { addToolbarButton } = await import('/js/beast/hooks.js');
    install(addToolbarButton);
}
