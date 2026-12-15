// PageTest's park page (lab/p4; phase 4 plan 5d E1; Zoo Breeding Master release 1 plan B6). Test equipment, not a
// product. A chip at the zoo's lower left, "PT-Z", opens BEAST page Zoo, a park page: the same Ping and log lines as the
// hub pages (hub.js fill). No game imports at the top, so Node tests it.
import { fill } from './hub.js';

export const CHIP = 'PageTest_Zoo';

// the chip, once, on the page's body: fixed at the lower left, over the HUD
export function install(doc, pages) {
    const zoo = pages.get('Zoo');
    if (!zoo) throw new Error('no page Zoo');
    fill(doc, zoo);
    if (doc.querySelector(`.${CHIP}`)) return zoo;
    const c = doc.createElement('div');
    c.className = `BEAST_chip ${CHIP}`;
    c.textContent = 'PT-Z';
    if (c.style) {
        c.style.position = 'fixed';
        c.style.left = '1rem';
        c.style.bottom = '14rem';
        c.style.zIndex = '20';
    }
    c.addEventListener('click', () => zoo.show());
    doc.body.appendChild(c);
    return zoo;
}

// BEAST calls it once the script has imported (beast.js)
export async function start(mod) {
    if (!mod.pages) throw new Error('no pages on the handle');
    install(globalThis.document, mod.pages);
}
