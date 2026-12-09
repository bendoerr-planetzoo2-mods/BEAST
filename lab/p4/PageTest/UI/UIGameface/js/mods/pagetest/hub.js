// PageTest's hub page (lab/p4; phase 4 plan 5d E1; Trade Center Master release 1 plan B4). Test equipment, not a
// product. Two chips at the end of the storage panel's actions, "PT-1" and "PT-2", open BEAST pages One and Two. Each
// page shows a line per show, hide, event and pong, and a Ping button whose text Lua sends back as "pong". No game
// imports at the top, so Node tests it.
export const ROOT = 'AnimalStorageInfoPanel_root';
export const ACTIONS = '.AnimalStorageInfoPanel_actionButtonsContainer';
const MAX_LINES = 12;

// a page's body: a Ping button and its log lines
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

// the chip that opens a page, put back if the game's redraw dropped it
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

// BEAST calls it once the script has imported (beast.js)
export async function start(mod) {
    if (!mod.pages) throw new Error('no pages on the handle');
    const { addComponentHook } = await import('/js/beast/hooks.js');
    install(addComponentHook, globalThis.document, mod.pages);
}
