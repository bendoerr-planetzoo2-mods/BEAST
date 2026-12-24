// Connects toolbarcore.js to the page. Mods import addToolbarButton from hooks.js. Nothing is built until the
// first button is added.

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
// For BEAST Console
export const toolbarStats = () => (bar ? bar.stats() : { buttons: 0, ids: [], placed: 0, hiddenBy: '', ticking: false });
