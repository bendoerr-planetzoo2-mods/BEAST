// BEAST's data layer: animal data for mods' pages, read once and shared by all mods. Nothing is read until
// a mod asks for it.
//
// The lists in Trading & Storage (datacore.js):
//
//   import { subscribe, rows } from '/js/beast/data.js';
//   const off = subscribe('storage', ['maturity', 'genetics/longevity/value'], ({ epoch, complete, changed }) => {
//       if (!complete) return;
//       const animals = rows('storage').rows;    // in the list's order: { key, slot, context, values }
//   }, 'MyMod');
//
// The function runs when the list starts to change, when all its rows have been read, and when a value has changed
// (checked every 10 s). It doesn't run for rows that were read before you subscribed, so call rows() first.
//
// 'storage'  or 'market': the list
// fields     a property of the row, or of a child context ('genetics/longevity/value'). Values are as the game
//            gives them: names and species are its text keys ("[STRING_LITERAL:Value=|Mablevi|]",
//            "[Animal_Cheetah]"), genes are fractions
// epoch      a number that goes up each time the list changes
// complete   false when the list starts to change, true when all its rows have been read. For a list that stays
//            empty, that is after 3 s
// changed    the keys of the rows that are new, or have new values, since they were last read
// key        stays the same when the list is sorted, but identical twins can swap keys, and a renamed animal
//            gets a new one
// slot       the row's position in the list, from 0
// context    the row's place in the game's data, an array
// rows()     returns { rows, complete, epoch }. While complete is false, it has only the rows read so far. You can
//            sort the array, but not change the rows
// off()      ends the subscription
//
// The park's animals, on the park page (parkdata.js):
//
//   const off = subscribe('park', ['genes', 'parents'], ({ seq, snapshot }) => { ... }, 'MyMod', { watch: true });
//   const { snapshot } = rows('park');           // the last one, or null
//
// fields     the groups to add to each animal's basic values: 'genes', 'parents', 'bonds', 'growth', or [] for none.
//            beast.parkfetch.lua says what each one holds
// snapshot   the one your function gets has at least these groups. The one from rows('park') may not: see
//            snapshot.groups. All mods get the same object, so don't change it: copy what you want to sort or edit
// watch      true (default): get a new snapshot when animals come, go or change habitat. For anything else, call
//            refreshPark('MyMod'). With false you still get those that other mods ask for
// off        null if the subscription was refused
//
// A subscriber that throws 3 times is dropped.

import * as DS from '/js/common/core/DataStore.js';
import { report, onHubGate } from '/js/beast/beast.js';
import { createData } from '/js/beast/datacore.js';
import { createParkData } from '/js/beast/parkdata.js';

const perf = globalThis.performance;
const data = createData({
    ds: {
        getValues: (ctx, names) => DS.getValues(ctx, names),
        getValue: (ctx, prop) => DS.getValue(ctx, prop),
        listen: (ctx, fn) => DS.getContextChildrenListener(ctx, fn),
        release: id => DS.releaseListener(id),
    },
    now: perf && typeof perf.now === 'function' ? () => perf.now() : () => Date.now(),
    requestFrame: fn => globalThis.requestAnimationFrame(fn),
    setInterval: (fn, n) => globalThis.setInterval(fn, n),
    clearInterval: id => globalThis.clearInterval(id),
    report,
});

// The hub page (the main menu, the franchise screens and Trading & Storage) stays loaded in a park, so stop
// reading its lists there
onHubGate(open => data.gate(open));

const engine = globalThis.engine;
const park = createParkData({
    trigger: (name, value) => engine.trigger(name, value),
    report,
    defer: fn => globalThis.setTimeout(fn, 0),
});
if (engine && typeof engine.on === 'function') engine.on('BEAST_ParkChunk', p => park.onChunk(p));

export const subscribe = (screen, fields, fn, mod, opts) => (screen === 'park' ? park.subscribe(fields, fn, mod, opts) : data.subscribe(screen, fields, fn, mod));
export const rows = screen => (screen === 'park' ? park.latest() : data.rows(screen));
// Ask for a new snapshot, for a mod that has subscribed to the park
export const refreshPark = mod => park.refresh(mod);
export const parkStats = () => park.stats();
// For rowcore.js: the row with this context key
export const rowAt = (screen, ctxKey) => data.rowAt(screen, ctxKey);
// For rowcore.js: whether the list's rows are on screen. While they aren't, the list isn't read again.
export const shown = (screen, isShown) => data.shown(screen, isShown);
// For BEAST itself: stop() stops listening to the lists, dataStats() has the counters, and dataState() a
// list's state
export const stop = () => data.stop();
export const dataStats = () => data.stats();
export const dataState = screen => data.state(screen);
