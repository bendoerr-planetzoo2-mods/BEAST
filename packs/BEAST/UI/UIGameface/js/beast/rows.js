// BEAST's row-badge helper for mods (spec 4.7). The logic and the API's details are in rowcore.js;
// this file wires it to the game's preact (options.afterUpdate) and DataStore.
//
//   import { addRowBadge } from '/js/beast/rows.js';
//   addRowBadge({
//       mod: 'GeneLens', id: 'score', screens: ['market', 'storage'], order: 10,
//       identity: ['age'],                    // extra values that should redo the badge when they change
//       render(row) {                         // only when the row's animal changed; may return null
//           const el = document.createElement('div');
//           el.className = 'BEAST_chip';
//           el.textContent = String(row.get('name'));
//           return el;                        // BEAST keeps it on the row through the game's redraws
//       },
//   });
//
// row: { screen: 'market' | 'storage', key, context, get(prop), getAt(path, prop) }
import { options } from '/js/common/lib/preact.js';
import { getValue } from '/js/common/core/DataStore.js';
import { report } from '/js/beast/beast.js';
import { createRows, screenSource } from '/js/beast/rowcore.js';

// timing the re-attaches costs a clock read per game update: only in a build made for it (C14, S18)
export const TIME_REATTACH = false;

const perf = globalThis.performance;
const rowsHelper = createRows({
    options,
    source: screenSource(getValue),
    now: perf && typeof perf.now === 'function' ? () => perf.now() : () => Date.now(),
    requestFrame: fn => globalThis.requestAnimationFrame(fn),
    setInterval: (fn, n) => globalThis.setInterval(fn, n),
    setTimeout: (fn, n) => globalThis.setTimeout(fn, n),
    document: globalThis.document,
    report,
    timeReattach: TIME_REATTACH,
});

export const addRowBadge = spec => rowsHelper.addRowBadge(spec);
export const setRowSource = source => rowsHelper.setRowSource(source);
export const rowStats = () => rowsHelper.stats();
