import { fill } from './hub.js';

export const CHIP = 'PageTest_Zoo';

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

export async function start(mod) {
    if (!mod.pages) throw new Error('no pages on the handle');
    install(globalThis.document, mod.pages);
}
