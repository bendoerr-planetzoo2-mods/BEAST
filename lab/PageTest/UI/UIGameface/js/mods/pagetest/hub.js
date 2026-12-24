export const ROOT = 'AnimalStorageInfoPanel_root';
export const ACTIONS = '.AnimalStorageInfoPanel_actionButtonsContainer';
const MAX_LINES = 12;

export function fill(doc, page) {
    const log = doc.createElement('div');
    log.className = 'BEAST_chip';
    const lines = [];
    const say = text => {
        lines.push(text);
        if (lines.length > MAX_LINES) lines.shift();
        log.textContent = lines.join(' | ');
    };
    let n = 0;
    const ping = doc.createElement('div');
    ping.className = 'BEAST_chip';
    ping.textContent = 'Ping';
    ping.addEventListener('click', () => {
        n += 1;
        page.send('ping', `${page.name}-${n}`);
        say(`ping ${page.name}-${n}`);
    });
    page.body.appendChild(ping);
    page.body.appendChild(log);
    page.onShow(() => say('shown'));
    page.onHide(why => say(`hidden: ${why}`));
    page.onEvent((event, data) => say(`${event}: ${data}`));
    return say;
}

// The game's redraw can drop the chip
export function keepChip(doc, el, page, text) {
    const host = el.querySelector(ACTIONS);
    if (!host || host.querySelector(`.PageTest_${page.name}`)) return;
    const c = doc.createElement('div');
    c.className = `BEAST_chip PageTest_${page.name}`;
    c.textContent = text;
    c.addEventListener('click', () => page.show());
    host.appendChild(c);
}

export function install(addComponentHook, doc, pages) {
    const one = pages.get('One');
    const two = pages.get('Two');
    fill(doc, one);
    fill(doc, two);
    return [
        addComponentHook({ mod: 'PageTest', id: 'one', root: ROOT, order: 1, after: el => keepChip(doc, el, one, 'PT-1') }),
        addComponentHook({ mod: 'PageTest', id: 'two', root: ROOT, order: 2, after: el => keepChip(doc, el, two, 'PT-2') }),
    ];
}

export async function start(mod) {
    if (!mod.pages) throw new Error('no pages on the handle');
    const { addComponentHook } = await import('/js/beast/hooks.js');
    install(addComponentHook, globalThis.document, mod.pages);
}
