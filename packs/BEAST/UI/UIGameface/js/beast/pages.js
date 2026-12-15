// BEAST's mod pages: js/beast/pages.js (phase 4 plan 5d E1; Trade Center Master release 1 plan B4; Zoo Breeding Master
// release 1 plan B6: pages in the zoo).
//
// A mod declares its pages in AddBEASTMod (pages = { { name, title, icon, width, where } }, BEAST.ModPages) and its
// script on the page they live on draws them: a hub page (where "hub" or left out) on the hub page, a park page (where
// "park") on the park page. Each of BEAST's pages builds only its own kind.
// A page is a panel in the page it lives on (TCM plan 3.2, ZBM plan 3.4): BEAST draws the frame, a dim layer over the
// game and a card with a header (the page's icon, its title and an X), and the mod fills the card's body. The page
// handle carries them:
//
//   export function start(mod) {
//       const desk = mod.pages.get('SalesDesk');     // null for a page the mod didn't declare
//       desk.body.appendChild(...);                  // the mod's own elements and styles
//       desk.onShow(data => ...); desk.onHide(why => ...); desk.onEvent((event, data) => ...);
//       button.addEventListener('click', () => desk.show());
//   }
//
// - A hub page belongs to Animal Trading & Storage (owner, 2026-12-09): show() does nothing while it is closed, and
//   the page closes with it. A park page shows in a zoo, over its HUD, and closes when the park ends (Lua's
//   park-close). A kept park (Trading & Storage, Exit to Main Menu) has no park-close: a Lua Show then shows the page
//   when the player is back in the zoo, as intended (only the player's own clicks open ZBM's page). One page of a kind
//   shows at a time: showing one closes another. A hub page and a park page could show at once only if Lua showed a
//   park page while a hub page is open over the trade centre; ZBM never does.
// - The X and Esc close the page only. While a page shows, BEAST blocks every game input through the game's own
//   onShouldBlockInput and closes the page on Esc's input instead. Which input Esc is: in the trade centre the game's
//   Cancel (UI_Cancel; the trade centre claims it); in a zoo with nothing open its PauseMenu (UI_PauseMenu; the HUD
//   claims Cancel only while a browser or panel is open). The trade centre hears both from one press: PauseMenu first,
//   which it ignores on a keyboard (HUBModule.js), then Cancel, its Back. Either closes a page, one page per press, and
//   the press that closed the last page stays blocked whole, so the game doesn't go Back as well (S37b). On a pad: B is
//   Cancel, which the trade centre hears; in an idle zoo nothing polls Cancel, so B doesn't reach a park page and
//   Start (PauseMenu) closes it instead. Gamepad play isn't supported further (ZBM plan B6).
//   The game's buttons act on the press, so the press is the one that closes. Every other game input is blocked too
//   while a page shows (keys and the pad: the trade centre's Quick Buy, rename, Select, its tabs and Reset
//   All Filters act on what it has focused under the card; Kitten on #76). The page's own clicks and typing are DOM
//   events, which that signal doesn't carry.
// - The game's own messages (Dialog.js: "Quit Planet Zoo 2?") show over a page, not behind it (fieldkit.css puts the
//   game's layers above BEAST's; S37). While one shows, the game has its inputs: Esc and Enter answer the message, and
//   the page stays.
// - Esc with the caret in a text box of a page takes the caret out, as in the game's own (InputFieldBase.js); the next
//   Esc closes the page. The game sends BEAST no input while a text box has the caret, so Esc did nothing (S37). A box
//   that shall drop what was typed does so in its own keydown, before this.
// - onHide(why): 'x', 'esc', 'mod' (hide()), 'lua' (Lua's Hide), 'another' (another page showed), 'closed' (the trade
//   centre closed), 'world' (Lua's hub-close for a hub page, park-close for a park page).
// - BEAST's own page (the settings page, TCM plan B5) shows over a mod's page, from the gear in that page's header: Esc
//   and its X close it first, then the mod's page; the mod's page closing closes it too. Showing a mod's page closes it.
// - Lua's side: handle.page(name):Show(tData), Hide(), Send(event, data) arrive here (BEAST_Page); the page's
//   send(event, text) goes to its Lua OnEvent listeners (BEAST_PageEvent "mod\tpage\tevent\ttext").
// Listeners run in their own try/catch; one that throws is reported as an error and the others still run. After
// MAX_ERRORS errors it is switched off, as on the Lua side (Kitten on #76). An error doesn't mark the mod failed: it
// loaded and still runs.
// - When BEAST's fail-safe switches the mods off, Lua stops pushing to pages and stops passing their events on; a page
//   already open stays until its X or Esc closes it, and its send() goes nowhere (Old Man on #76).
// - onList runs once a page: beast.js loads only the page's first list, so the declared pages don't change after it.

export const OPEN_CHECK_MS = 250;                        // while a page shows, how often the trade centre is checked
export const TRADE_ROOT = 'AnimalMarketModule_root';     // the trade centre's root (AnimalMarketModule.js), 'hidden' when closed
export const CANCEL = 'UI_Cancel';                       // InputName.Cancel (InputTypes.js): Esc in the trade centre, the pad's B there
export const PAUSE = 'UI_PauseMenu';                     // ProjectInput.PauseMenu (ProjectInput.js): Esc in a zoo (S37a)
export const LAYERS = 'LayerCollection';                 // the game's layers (Layer.js): its messages, pop-ups and tooltips
export const DARKEN = 'darken';                          // the background of a layer that takes the screen: a message or a pop-up
export const ESC_GAP_MS = 200;                           // one Esc press closes one page, whichever of its inputs comes
export const MAX_ERRORS = 3;                             // a listener's errors before it is switched off
export const WIDTH_MIN = 40;                             // a page's width in rem, as BEAST.ModPages checks it
export const WIDTH_MAX = 200;

const listOf = v => (Array.isArray(v) ? v : (v && typeof v === 'object' ? Object.values(v) : []));
const clean = v => String(v == null ? '' : v).replace(/[\t\r\n]+/g, ' ');
const message = e => String((e && e.message) || e);

// env: { document, report(mod, status, text), trigger(name, value), setInterval, clearInterval, loadInput(),
//        openSettings(mod), now() (ms; Date.now when left out) }
// loadInput: the game's Input.js (a promise of the module), for its onShouldBlockInput. openSettings: the gear in a
// page's header (BEAST's settings page, settingspage.js; TCM plan B5, its 3.4)
export function createPages(env) {
    const declared = new Map();   // mod -> Map(name -> { title, icon, width }), from the list
    const pages = new Map();      // "mod\tname" -> page
    let shown = null;             // the mod's page showing now
    let top = null;               // BEAST's own page over it (the settings page), or alone
    let timer = null;
    let inputHooked = false;
    let inputAsked = false;
    let here = 'hub';             // the page BEAST runs on: its list says (onList), 'hub' or 'park'

    const errors = new Map();     // listener -> its errors so far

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

    // the trade centre is open: its root is on the page and not hidden. The first root: S27a saw one on the hub page,
    // with the trade centre opened from a park; a game update that keeps a second, hidden copy would make this wrong
    // (Old Man on #76; AnimalMarketModule.js is in BEAST.Pages' update check)
    function tradeOpen() {
        const root = env.document.querySelector(`.${TRADE_ROOT}`);
        return !!root && !root.classList.contains('hidden');
    }

    // BEAST's own page first: it is over the mod's
    function closeAll(why) {
        if (top) top.close(why);
        if (shown) shown.close(why);
    }

    // the trade centre's watch: hub pages only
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

    // mouse input on BEAST's layers stays there, so the game under them doesn't react. The wheel's default is cancelled
    // on both layers, as the game's Input.js cancels it on the whole document: stopped here, the wheel never reached
    // that, and Gameface scrolled the hub page behind the card (TCM UI list item 5). A page's lists scroll by script,
    // as the game's ScrollPane does, so cancelling the default leaves them working
    function keep(el, prevent) {
        for (const ev of ['mousedown', 'click', 'wheel']) {
            el.addEventListener(ev, e => {
                if (prevent || ev === 'wheel') e.preventDefault();
                e.stopPropagation();
            });
        }
    }

    // Esc in a text box: the caret out, the page stays
    function leaveTextBox(el) {
        el.addEventListener('keydown', e => {
            const box = e.target;
            if ((e.key !== 'Escape' && e.keyCode !== 27) || !box || !/^(INPUT|TEXTAREA)$/i.test(String(box.tagName))) return;
            e.stopPropagation();
            box.blur();
        });
    }

    // one of the game's messages or pop-ups is open, over the page
    function messageOpen() {
        const layers = env.document.querySelector(`.${LAYERS}`);
        return !!layers && !layers.classList.contains('hideAllLayers') && !!layers.querySelector(`.${DARKEN}`);
    }

    // the game's round button (Button.css round32, white): a circle, its icon (fieldkit.css) inside it, recoloured by
    // the game's filter
    function roundButton(className, icon) {
        const button = element('div', `BEAST_round ${className}`);
        button.appendChild(element('div', `BEAST_icon ${icon}`));
        return button;
    }

    // over: BEAST's own page, shown over a mod's page. A mod's page has the gear for the settings page
    // icon: one of the game's icons ("img/icons/<name>.svg", checked by BEAST.ModPages), drawn before the title as the
    // game's card header draws its icon (Container.css .Container_headerIcon), or none
    // width: the most the card may be wide, in rem (BEAST.ModPages: WIDTH_MIN to WIDTH_MAX), centred; or none, 92% of the
    // screen. A rem grows with the screen's shorter side (the game's UIScale.js), so a card as wide as a wide screen
    // gives its contents room they weren't made for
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
            // true when it shows; false for a hub page while the trade centre is closed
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
            // a mod's page closing closes BEAST's page over it first, for the same reason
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
            // to the page's Lua OnEvent listeners; the text as a string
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

    // the page, built the first time a mod asks for it; null when the mod didn't declare it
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

    // the game's Input.js, once, when the first page is built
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

    // the list's mods: each one's declared pages that live on this page (where: the list's, 'hub' or 'park'; Lua
    // sends only those, checked here too)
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

    // Lua's Show, Hide and Send (BEAST_Page { mod, page, op, event, data })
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

    // Lua's hub-close: the hub page stays loaded in a park, its pages closed. Hub pages only
    function onHub(open) {
        if (here === 'hub' && !open) closeAll('world');
    }

    // Lua's park-close: the park's pages closed with it. Park pages only
    function onPark(open) {
        if (here === 'park' && !open) closeAll('world');
    }

    // the game's onShouldBlockInput (Input.js): while a page shows, no game input goes further; Esc's press closes the
    // top one (BEAST's own over a mod's). Esc is the game's Cancel input in the trade centre and its PauseMenu input in
    // a zoo (ProjectInput.js; S37a: a park page blocked Esc but didn't close on Cancel); either closes a page, and one
    // press closes one page, if both come
    const ESC_INPUTS = new Set([CANCEL, PAUSE]);
    let lastEsc = -Infinity;
    const now = () => (typeof env.now === 'function' ? env.now() : Date.now());
    function blockInput(e) {
        if (!e) return false;
        const active = top || shown;
        // no page now: only the other input of the press that just closed the last one is kept from the game
        if (!active) return ESC_INPUTS.has(e.inputName) && now() - lastEsc < ESC_GAP_MS;
        if (messageOpen()) return false;
        if (ESC_INPUTS.has(e.inputName)) {
            try {
                if (e.button && e.button.isPressed()) {
                    if (now() - lastEsc >= ESC_GAP_MS) {
                        try {
                            active.close('esc');
                        } finally {
                            // from the close's end: a slow onHide doesn't let the press's other input through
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

    // BEAST's own page, shown over a mod's page (the settings page): built once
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
