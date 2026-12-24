// Mods' own pages: panels over the hub page or the park page. BEAST draws the dimmed background and a card with
// a header, and the mod fills the card's body.
//
// A mod declares its pages in Lua (beast.modpages.lua) and gets them in start(mod):
//
//   export function start(mod) {
//       const desk = mod.pages.get('SalesDesk');   // null if the mod didn't declare it for this page
//       desk.body.appendChild(...);
//       button.addEventListener('click', () => desk.show());
//   }
//
// show(data)                     returns false if the page can't show: a hub page needs Trading & Storage open
// hide()                         returns false if the page wasn't open
// isShown()
// onShow(data => ...)            runs on each show(), also if the page is already open
// onHide(why => ...)             why: 'x', 'esc', 'mod' (hide()), 'lua' (Hide() from Lua), 'another' (another
//                                page opened), 'closed' (Trading & Storage closed) or 'world' (the hub or the
//                                park closed)
// onEvent((event, data) => ...)  hears what Lua sends with Send(event, data)
// send(event, text)              reaches the page's OnEvent listeners in Lua. Returns false if it couldn't be sent
// Each on... function returns a function that removes the listener. A listener that throws MAX_ERRORS times is
// switched off. mod.pages.names() gives the names of the mod's pages here.
//
// - Only one of the mods' hub pages is open at a time, and only one of their park pages: opening one closes the
//   other. BEAST's settings page opens over a mod's page, and closes before it.
// - A hub page closes with Trading & Storage. A park page closes with the park, but stays open while the player
//   is in Trading & Storage or the main menu and the park stays loaded.
// - The mouse wheel doesn't scroll a page by itself. Scroll lists by script, as the game's ScrollPane does.
// - If BEAST's fail-safe (beast.failsafe.lua) switches the mods off, an open page stays until the player closes
//   it, but Lua no longer answers it.
//
// While a page is open, BEAST blocks all game input through the game's onShouldBlockInput, so that keys such as
// Quick Buy don't act on the game behind the page. Esc closes the page. The page's own clicks and typing still
// work, because they are DOM events.
// - Esc is UI_Cancel in Trading & Storage and UI_PauseMenu in a park. Trading & Storage gets both from one press,
//   so ESC_GAP_MS makes sure that one press closes one page and does nothing else in the game.
// - On a controller, B is UI_Cancel. The game doesn't ask for it in a park, so there Start closes the page.
// - The game's own messages, such as "Quit Planet Zoo 2?", show over a page, and get the input while they do.
// - In a text box, Esc first leaves the box. The next Esc closes the page. To drop what was typed as well, do it in
//   the box's own keydown listener, which runs first.

export const OPEN_CHECK_MS = 250;                        // while a page is open: how often to check that Trading & Storage still is
export const TRADE_ROOT = 'AnimalMarketModule_root';     // the root of Trading & Storage. Has the class 'hidden' while it is closed
export const CANCEL = 'UI_Cancel';                       // Esc in Trading & Storage, and B on a controller
export const PAUSE = 'UI_PauseMenu';                     // Esc in a park, and Start on a controller
export const LAYERS = 'LayerCollection';                 // holds the game's messages, pop-ups and tooltips
export const DARKEN = 'darken';                          // the background of a message or a pop-up
export const ESC_GAP_MS = 200;                           // one press of Esc can send two inputs, this close together
export const MAX_ERRORS = 3;                             // then a listener is switched off
export const WIDTH_MIN = 40;                             // in rem, as in beast.modpages.lua
export const WIDTH_MAX = 200;

const listOf = v => (Array.isArray(v) ? v : (v && typeof v === 'object' ? Object.values(v) : []));
const clean = v => String(v == null ? '' : v).replace(/[\t\r\n]+/g, ' ');
const message = e => String((e && e.message) || e);

// env: { document, report(mod, status, text), trigger(name, value), setInterval, clearInterval, loadInput(),
//        openSettings(mod), now() }
// loadInput     gives the game's Input.js, for its onShouldBlockInput
// openSettings  opens BEAST's settings page, for the gear in a page's header
// now           optional, in ms. Default: Date.now
export function createPages(env) {
    const declared = new Map();   // mod -> Map(name -> { title, icon, width })
    const pages = new Map();      // "mod\tname" -> page
    let shown = null;             // the mods' page that is open
    let top = null;               // BEAST's own page that is open, over the mods' page if there is one
    let timer = null;
    let inputHooked = false;
    let inputAsked = false;
    let here = 'hub';             // the page this runs on: 'hub' or 'park'

    const errors = new Map();     // listener -> how often it has thrown

    function call(mod, fns, args, what) {
        for (const fn of [...fns]) {
            try {
                fn(...args);
            } catch (e) {
                const n = (errors.get(fn) || 0) + 1;
                errors.set(fn, n);
                if (n === 1) env.report(mod, 'error', `page ${what} listener: ${message(e)}`);
                if (n >= MAX_ERRORS) {
                    fns.delete(fn);
                    env.report(mod, 'error', `page ${what} listener switched off after ${MAX_ERRORS} errors; last: ${message(e)}`);
                }
            }
        }
    }

    // Whether Trading & Storage is open. This looks only at the first root on the page, so a game update that adds
    // a second one would break it.
    function tradeOpen() {
        const root = env.document.querySelector(`.${TRADE_ROOT}`);
        return !!root && !root.classList.contains('hidden');
    }

    // BEAST's own page first, because it is on top
    function closeAll(why) {
        if (top) top.close(why);
        if (shown) shown.close(why);
    }

    // Close hub pages when Trading & Storage closes
    function watch() {
        const on = here === 'hub' && !!(shown || top);
        if (on && timer === null) {
            timer = env.setInterval(() => {
                if ((shown || top) && !tradeOpen()) closeAll('closed');
            }, OPEN_CHECK_MS);
        } else if (!on && timer !== null) {
            env.clearInterval(timer);
            timer = null;
        }
    }

    function element(tag, className, text) {
        const el = env.document.createElement(tag);
        el.className = className;
        if (text != null) el.textContent = text;
        return el;
    }

    // Keep the mouse from the game below. The wheel's default is cancelled too, as the game itself does, because
    // Gameface would otherwise scroll the page behind the card.
    function keep(el, prevent) {
        for (const ev of ['mousedown', 'click', 'wheel']) {
            el.addEventListener(ev, e => {
                if (prevent || ev === 'wheel') e.preventDefault();
                e.stopPropagation();
            });
        }
    }

    // Esc in a text box leaves the box, and the page stays open. The game reports no input while a text box has the
    // focus, so blockInput doesn't see this Esc.
    function leaveTextBox(el) {
        el.addEventListener('keydown', e => {
            const box = e.target;
            if ((e.key !== 'Escape' && e.keyCode !== 27) || !box || !/^(INPUT|TEXTAREA)$/i.test(String(box.tagName))) return;
            e.stopPropagation();
            box.blur();
        });
    }

    // Whether one of the game's messages or pop-ups is open
    function messageOpen() {
        const layers = env.document.querySelector(`.${LAYERS}`);
        return !!layers && !layers.classList.contains('hideAllLayers') && !!layers.querySelector(`.${DARKEN}`);
    }

    // A round button like the game's. fieldkit.css has the icons.
    function roundButton(className, icon) {
        const button = element('div', `BEAST_round ${className}`);
        button.appendChild(element('div', `BEAST_icon ${icon}`));
        return button;
    }

    // over   for BEAST's own page, which opens over a mod's page and has no gear
    // icon   one of the game's icons, shown before the title, or null
    // width  the widest the card may be, in rem, or null for the stylesheet's width (92% of the screen for a mod's page)
    function build(mod, name, title, over = false, icon = null, width = null) {
        const layer = over ? ' BEAST_pageOver' : '';
        const scrim = element('div', `BEAST_pageScrim${layer} BEAST_pageOff`);
        const root = element('div', `BEAST_page${layer} BEAST_pageOff`);
        const head = element('div', 'BEAST_pageHead');
        const close = roundButton('BEAST_pageClose', 'BEAST_iconClose');
        const body = element('div', 'BEAST_pageBody');
        if (width && root.style) {
            root.style.maxWidth = `${width}rem`;
            root.style.left = '50%';
            root.style.transform = 'translateX(-50%)';
        }
        head.appendChild(element('div', 'BEAST_pageSplatter'));
        if (icon) {
            const img = element('div', 'BEAST_pageIcon');
            if (img.style) img.style.backgroundImage = `url(/${icon})`;
            head.appendChild(img);
        }
        head.appendChild(element('div', 'BEAST_pageTitle', title));
        if (!over && typeof env.openSettings === 'function') {
            const gear = roundButton('BEAST_pageGear', 'BEAST_iconSettings');
            gear.addEventListener('click', () => {
                try {
                    env.openSettings(mod);
                } catch (e) {
                    env.report('BEAST', 'fail', `the settings page: ${message(e)}`);
                }
            });
            head.appendChild(gear);
        }
        head.appendChild(close);
        root.appendChild(head);
        root.appendChild(body);
        keep(scrim, true);
        keep(root, false);
        leaveTextBox(root);
        const fns = { show: new Set(), hide: new Set(), event: new Set() };
        const page = {
            mod, name, title, body, element: root,
            isShown: () => (over ? top : shown) === page,
            // Returns false for a hub page while Trading & Storage is closed
            show(data) {
                if (here === 'hub' && !tradeOpen()) {
                    env.report(mod, 'info', `page ${name}: not shown, Animal Trading & Storage is closed`);
                    return false;
                }
                if (over) {
                    if (top && top !== page) top.close('another');
                } else {
                    if (top) top.close('another');
                    if (shown && shown !== page) shown.close('another');
                }
                if (!page.isShown()) {
                    scrim.classList.remove('BEAST_pageOff');
                    root.classList.remove('BEAST_pageOff');
                    if (over) top = page;
                    else shown = page;
                    watch();
                }
                call(mod, fns.show, [data], 'show');
                return true;
            },
            hide() {
                return page.close('mod');
            },
            // Closing a mod's page first closes BEAST's page over it, with the same reason
            close(why) {
                if (!page.isShown()) return false;
                if (!over && top) top.close(why);
                scrim.classList.add('BEAST_pageOff');
                root.classList.add('BEAST_pageOff');
                if (over) top = null;
                else shown = null;
                watch();
                call(mod, fns.hide, [why], 'hide');
                return true;
            },
            onShow: fn => add(fns.show, fn),
            onHide: fn => add(fns.hide, fn),
            onEvent: fn => add(fns.event, fn),
            // Send to the page's OnEvent listeners in Lua. They get the text as a string.
            send(event, text) {
                try {
                    env.trigger('BEAST_PageEvent', [mod, name, event].map(clean).join('\t') + '\t' + String(text == null ? '' : text));
                    return true;
                } catch (e) {
                    env.report(mod, 'fail', `page ${name}: send ${clean(event)}: ${message(e)}`);
                    return false;
                }
            },
            fire: (event, data) => call(mod, fns.event, [event, data], 'event'),
        };
        close.addEventListener('click', () => page.close('x'));
        env.document.body.appendChild(scrim);
        env.document.body.appendChild(root);
        return page;
    }

    function add(set, fn) {
        if (typeof fn !== 'function') return () => {};
        set.add(fn);
        return () => set.delete(fn);
    }

    // Build a page when the mod first asks for it. Returns null if the mod didn't declare it.
    function get(mod, name) {
        const titles = declared.get(mod);
        if (!titles || !titles.has(name)) return null;
        const key = `${mod}\t${name}`;
        if (!pages.has(key)) {
            const d = titles.get(name);
            pages.set(key, build(mod, name, d.title, false, d.icon, d.width));
            hookInput();
        }
        return pages.get(key);
    }

    // Load the game's Input.js, once, with the first page
    function hookInput() {
        if (inputHooked || inputAsked || typeof env.loadInput !== 'function') return;
        inputAsked = true;
        Promise.resolve()
            .then(() => env.loadInput())
            .then(m => {
                if (!useInput(m && m.onShouldBlockInput)) {
                    env.report('BEAST', 'fail', 'pages: the game\'s onShouldBlockInput is missing; Esc closes the trade centre');
                }
            })
            .catch(e => env.report('BEAST', 'fail', `pages: the game's Input.js: ${message(e)}`));
    }

    // Note which declared pages belong here. beast.js calls this once, with the page's mod list.
    function onList(mods, where = 'hub') {
        here = where === 'park' ? 'park' : 'hub';
        for (const m of listOf(mods)) {
            const list = listOf(m && m.pages);
            if (!list.length) continue;
            const titles = new Map();
            for (const p of list) {
                if (!p || typeof p.name !== 'string') continue;
                if ((p.where === 'park' ? 'park' : 'hub') !== here) continue;
                const icon = typeof p.icon === 'string' && /^img\/icons\/[\w-]+\.svg$/.test(p.icon) ? p.icon : null;
                const width = typeof p.width === 'number' && p.width >= WIDTH_MIN && p.width <= WIDTH_MAX ? p.width : null;
                titles.set(p.name, { title: String(p.title == null ? p.name : p.title), icon, width });
            }
            if (titles.size) declared.set(String(m.name), titles);
        }
    }

    // Handle BEAST_Page { mod, page, op, event, data }: Show, Hide or Send from Lua
    function onPush(arg) {
        let p = arg;
        if (typeof p === 'string') {
            try {
                p = JSON.parse(p);
            } catch (e) {
                return;
            }
        }
        if (!p || typeof p.mod !== 'string' || typeof p.page !== 'string') return;
        const page = get(p.mod, p.page);
        if (!page) return;
        if (p.op === 'show') page.show(p.data);
        else if (p.op === 'hide') page.close('lua');
        else if (p.op === 'send') page.fire(p.event, p.data);
    }

    // The hub page stays loaded when the hub closes, so its mods' pages have to be closed
    function onHub(open) {
        if (here === 'hub' && !open) closeAll('world');
    }

    // Close the mods' pages with the park
    function onPark(open) {
        if (here === 'park' && !open) closeAll('world');
    }

    // The game asks this about every input, and true blocks it. While a page is open everything is blocked, and
    // Esc closes the top one.
    const ESC_INPUTS = new Set([CANCEL, PAUSE]);
    let lastEsc = -Infinity;
    const now = () => (typeof env.now === 'function' ? env.now() : Date.now());
    function blockInput(e) {
        if (!e) return false;
        const active = top || shown;
        // The second input from the press that closed the last page must not reach the game
        if (!active) return ESC_INPUTS.has(e.inputName) && now() - lastEsc < ESC_GAP_MS;
        if (messageOpen()) return false;
        if (ESC_INPUTS.has(e.inputName)) {
            try {
                if (e.button && e.button.isPressed()) {
                    if (now() - lastEsc >= ESC_GAP_MS) {
                        try {
                            active.close('esc');
                        } finally {
                            // set after closing, so that a slow onHide doesn't let the second input through
                            lastEsc = now();
                        }
                    }
                }
            } catch (err) {
                env.report('BEAST', 'fail', `a page's Esc: ${message(err)}`);
            }
        }
        return true;
    }

    // BEAST's own page (the settings page), built once
    const own = new Map();
    function beastPage(name, title) {
        if (!own.has(name)) {
            own.set(name, build('BEAST', name, title, true));
            hookInput();
        }
        return own.get(name);
    }

    function useInput(signal) {
        if (inputHooked || !signal || typeof signal.add !== 'function') return false;
        signal.add(blockInput);
        inputHooked = true;
        return true;
    }

    function handle(mod) {
        return {
            get: name => get(mod, name),
            names: () => [...(declared.get(mod) || new Map()).keys()],
        };
    }

    return { onList, onPush, onHub, onPark, blockInput, useInput, handle, beastPage, shown: () => shown, top: () => top, tradeOpen,
        where: () => here };
}
