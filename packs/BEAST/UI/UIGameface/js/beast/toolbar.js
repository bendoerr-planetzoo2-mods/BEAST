// BEAST's buttons in the zoo's left toolbar (phase 4 plan 5d E8; Zoo Breeding Master release 1 plan B7): toolbarcore.js
// wired to the page. Mods take addToolbarButton from hooks.js; the dock is built when the first button is added.
import { pageShown, report } from '/js/beast/beast.js';
import { createToolbar } from '/js/beast/toolbarcore.js';

let bar = null;

function toolbar() {
    if (!bar) {
        bar = createToolbar({
            document: globalThis.document,
            innerHeight: () => globalThis.innerHeight,
            report,
            setInterval: (fn, n) => globalThis.setInterval(fn, n),
            clearInterval: id => globalThis.clearInterval(id),
            covered: pageShown,
        });
    }
    return bar;
}

export const addToolbarButton = spec => toolbar().addToolbarButton(spec);
// buttons, their ids, ticks, why the dock is hidden: for BEAST Console
export const toolbarStats = () => (bar ? bar.stats() : { buttons: 0, ids: [], placed: 0, hiddenBy: '', ticking: false });
