// BEAST's row-badge helper for mods (spec 4.7; phase 2 plan step 7). The logic and the API's details are in
// rowcore.js; this file wires it to the game's preact, and its rows to BEAST's data layer (data.js).
//
//   import { addRowBadge } from '/js/beast/rows.js';
//   addRowBadge({
//       mod: 'GeneLensMaster', id: 'score', screens: ['market', 'storage'], order: 10,
//       place: 'name-end',                    // a named place (PLACES), or { anchor: '<selector in the row>', at:
//                                             //   'start' | 'end' | 'before' | 'after' }; 'name-end' when left out
//       identity: ['age'],                    // values that should redo the badge when they change
//       fields: ['auctionPrice'],             // values render reads: the data layer reads them with the row
//       render(row) {                         // only when the row's animal changed; may return null
//           const el = document.createElement('div');
//           el.className = 'BEAST_chip';
//           el.textContent = String(row.get('name'));
//           return el;                        // BEAST keeps it in its place through the game's redraws
//       },
//       rowClass(row) {                       // optional: classes BEAST keeps on the row ('GeneLensMaster_dim'); each
//           return null;                      //   must start with the mod's name and "_"
//       },
//   });
//
// Styling: BEAST's field kit gives the badge box and its direct children (each mod's badge) display: flex, and
// nothing deeper. Gameface needs display set on every element, so a badge with elements inside it sets display on
// them in the mod's own stylesheet, by class, never with ` *` (S25: such rules slowed every redraw of the page).
//
// row: { screen: 'market' | 'storage', key (the animal's, from the data layer), slot, context, values,
//        get(prop), getAt(path, prop) }
import { options } from '/js/common/lib/preact.js';
import { getValue } from '/js/common/core/DataStore.js';
import { report, onHubGate } from '/js/beast/beast.js';
import { subscribe, rowAt, rows, shown } from '/js/beast/data.js';
import { createRows, dataSource } from '/js/beast/rowcore.js';

// timing the re-attaches costs a clock read per game update: only in a build made for it (C14, S18)
export const TIME_REATTACH = false;

const perf = globalThis.performance;
const rowsHelper = createRows({
    options,
    source: dataSource({ subscribe, rowAt, rows, shown }, getValue),
    now: perf && typeof perf.now === 'function' ? () => perf.now() : () => Date.now(),
    requestFrame: fn => globalThis.requestAnimationFrame(fn),
    setInterval: (fn, n) => globalThis.setInterval(fn, n),
    setTimeout: (fn, n) => globalThis.setTimeout(fn, n),
    document: globalThis.document,
    report,
    timeReattach: TIME_REATTACH,
});

// Lua's hub-open and hub-close: no scans while the hub page sits hidden in a park (phase 4 plan 5a a)
onHubGate(open => rowsHelper.gate(open));

export const addRowBadge = spec => rowsHelper.addRowBadge(spec);
// every row's badges worked out again soon (spec 4.7): for a badge that depends on more than its row
export const refreshRowBadges = mod => rowsHelper.refresh(mod);
export const setRowSource = source => rowsHelper.setRowSource(source);
export const rowStats = () => rowsHelper.stats();
export const rowPlaces = () => rowsHelper.places();
// S25 (S24 10.8 e): the late repaint's method, from BEAST Console: overlay, opacity or off
export const setRepaint = m => rowsHelper.setRepaint(m);
