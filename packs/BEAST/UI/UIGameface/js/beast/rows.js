// BEAST's row badges: put a mod's own elements on the animal rows in Trading & Storage. How it works
// is in rowcore.js.
//
//   import { addRowBadge } from '/js/beast/rows.js';
//   addRowBadge({
//       mod: 'GeneLensMaster', id: 'score', screens: ['market', 'storage'],
//       render(row) {
//           const el = document.createElement('div');
//           el.className = 'BEAST_chip';
//           el.textContent = String(row.get('name'));
//           return el;
//       },
//   });
//
// screens   a list: 'market', 'storage' or both
// render    returns the badge for a row, or null for none. Runs when the row shows another animal, when a value in
//           identity changes, after refreshRowBadges, and about every 10 s. BEAST keeps the badge on the row
// rowClass  (row) => classes for the row itself: one, a list, or null. Runs when render does. Each class must
//           start with the mod's name and "_", such as 'GeneLensMaster_dim'. A badge needs render, rowClass or both
// place     where the badge goes: a name from PLACES in rowcore.js (default 'name-end'), or
//           { anchor: '<selector in the row>', at: 'start', 'end', 'before' or 'after' }. A row without that place
//           shows no badge, and the log says so once
// order     sorts the badges in one place: lowest first, default 0, then by mod name
// identity  a list of fields that run render again when they change. BEAST notices a change in place, such as an
//           age, within about 10 s
// fields    a list of fields that BEAST should read together with the row
//
// row       { screen, key, slot, context, values, get(prop), getAt(path, prop) }. data.js explains keys and fields.
//           context is the row's place in the game's data, an array, and slot is the same as one string. values has
//           only the fields that BEAST read. get and getAt can read any: getAt(['genetics', 'longevity'], 'value')
//
// addRowBadge returns false if the badge was refused, and the log says why. A badge that throws 3 times is
// switched off until the page reloads.
//
// refreshRowBadges('MyMod') runs every render again soon, for a badge that depends on more than its row, such as a
// setting. It returns false if the mod has no badge.
//
// Gameface needs `display` set on every element. BEAST sets it on the badge. Set it on the elements inside
// the badge in your own stylesheet, by class: a rule like `.MyMod_badge *` slows down the whole page.

import { options } from '/js/common/lib/preact.js';
import { getValue } from '/js/common/core/DataStore.js';
import { report, onHubGate } from '/js/beast/beast.js';
import { subscribe, rowAt, rows, shown } from '/js/beast/data.js';
import { createRows, dataSource } from '/js/beast/rowcore.js';

// Whether to time all of afterUpdate (rowcore.js). That reads the clock for every component the game updates, so
// turn it on only to measure.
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

// Don't look for rows while the hub (the main menu, the franchise screens and Trading & Storage) is closed
onHubGate(open => rowsHelper.gate(open));

export const addRowBadge = spec => rowsHelper.addRowBadge(spec);
export const refreshRowBadges = mod => rowsHelper.refresh(mod);
export const setRowSource = source => rowsHelper.setRowSource(source);
export const rowStats = () => rowsHelper.stats();
export const rowPlaces = () => rowsHelper.places();
// For BEAST Console: one of REPAINT_METHODS in rowcore.js
export const setRepaint = m => rowsHelper.setRepaint(m);
