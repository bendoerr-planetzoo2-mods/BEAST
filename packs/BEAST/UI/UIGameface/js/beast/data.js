// BEAST's data layer for the hub lists (spec 4.17; phase 2 plan step 5). The logic and the API's details are in
// datacore.js; this file wires it to the game's DataStore and the page's frames. Nothing listens until a mod asks
// for a list.
//
//   import { subscribe, rows } from '/js/beast/data.js';
//   subscribe('market', ['auctionPrice', 'genetics/longevity/value'], ({ epoch, complete, changed }) => { ... }, 'MyMod');
//   const { rows: list, complete, epoch } = rows('market');   // list: [{ key, slot, context, values }]
//
// In a zoo, the park's animals (phase 4 plan 5d E5; ZBM plan B8; parkdata.js): fields are groups ('genes', 'parents',
// 'bonds', 'growth'; 'list' always comes), and the subscriber gets the whole snapshot, one that holds its groups
// (snapshot.groups):
//
//   subscribe('park', ['genes', 'parents'], ({ seq, snapshot }) => { ... }, 'ZooBreedingMaster');
//   const { snapshot } = rows('park');
//
// The snapshot is read-only: every subscriber, of every mod, and rows('park') get the same object. Sorting
// snapshot.animals in place or deleting a field changes it for the others; copy what you change.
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

// Lua's hub-open and hub-close gate the lists (phase 4 plan 5a a): the hub page stays loaded in a park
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
// a fresh fetch of the park's animals for a mod that subscribed (E5)
export const refreshPark = mod => park.refresh(mod);
export const parkStats = () => park.stats();
// the row in a slot, by its context key (the row helper's source, step 7)
export const rowAt = (screen, ctxKey) => data.rowAt(screen, ctxKey);
// whether a list's screen has rows on screen (the row helper says): a list not shown isn't re-read (plan 12.3 d)
export const shown = (screen, isShown) => data.shown(screen, isShown);
// BEAST's own: release every listener (a page end, when one is found; plan 9.8 c), the counters, a list's state
export const stop = () => data.stop();
export const dataStats = () => data.stats();
export const dataState = screen => data.state(screen);
