// The line on the hub page that lists the loaded mods: "BEAST 0.1: GeneLensMaster 0.2, ...".
//
// It sits just above the game's Build label, and shows only while that label does, because the hub page is also
// drawn behind other screens and over a park. If the label isn't found within FALLBACK_MS, for example because
// a game update renamed it, the line shows once at the bottom left, for LINE_MS.

export const LABEL_SELECTOR = '.FrontendModule_connectionLabel';
export const CHECK_MS = 500;
export const FALLBACK_MS = 60000;
export const LINE_MS = 20000;

// env: { document, now, setInterval, clearInterval, setTimeout }
export function createModsLine(env) {
    let el = null;
    let timer = null;
    let seen = false;
    let fellBack = false;
    const t0 = env.now();

    function update() {
        const label = env.document.querySelector(LABEL_SELECTOR);
        if (label) seen = true;
        const on = !!label && !(label.classList && label.classList.contains('hidden'));
        el.style.display = on ? 'flex' : 'none';
        if (!seen && !fellBack && env.now() - t0 >= FALLBACK_MS) {
            fellBack = true;
            env.clearInterval(timer);
            timer = null;
            el.style.bottom = '0.8rem';
            el.style.display = 'flex';
            env.setTimeout(() => { el.style.display = 'none'; }, LINE_MS);
        }
    }

    function show(text) {
        if (el === null) {
            el = env.document.createElement('div');
            el.className = 'BEAST_modsLine';
            // Styled here, so that it needs no stylesheet. It looks like the Build label, but fainter.
            el.style.cssText = 'display:none;position:fixed;left:0.5555555556rem;bottom:2.2rem;z-index:9999;pointer-events:none;'
                + 'font-family:StandardFont,StandardFont_fallback1,StandardFont_fallback2;font-size:1.1111111111em;'
                + 'font-weight:bold;color:var(--white);opacity:0.4;';
            (env.document.body || env.document.documentElement).appendChild(el);
        }
        el.textContent = text;
        update();
        if (timer === null && !fellBack) timer = env.setInterval(update, CHECK_MS);
    }

    return {
        show,
        state: () => ({ shown: !!el && el.style.display !== 'none', seen, fellBack, text: el ? el.textContent : null }),
    };
}
