// BEAST's component hooks for mods (phase 4 plan 5d E8, 3.9; Trade Center Master release 1 plan B3). The logic and the
// API's details are in hookcore.js; this file wires it to the game's preact, through BEAST's own wrapper on
// options.afterUpdate, chained with the row helper's (rows.js), so no mod wraps preact's options itself.
//
//   import { addComponentHook } from '/js/beast/hooks.js';
//   addComponentHook({ mod: 'TradeCenterMaster', id: 'quicklist', root: 'AnimalStorageInfoPanel_root',
//       after(el, component) { ... } });
//
// In the zoo, a button in the left toolbar (Zoo Breeding Master release 1 plan B7; toolbarcore.js):
//
//   import { addToolbarButton } from '/js/beast/hooks.js';
//   addToolbarButton({ mod: 'ZooBreedingMaster', id: 'main', icon: 'img/icons/Icon_Heart.svg', label: 'Zoo Breeding Master',
//       onClick: () => page.show(), isOn: () => page.isShown() });
import { options } from '/js/common/lib/preact.js';
import { report } from '/js/beast/beast.js';
import { createHooks } from '/js/beast/hookcore.js';

const perf = globalThis.performance;
const hooksHelper = createHooks({
    options,
    report,
    now: perf && typeof perf.now === 'function' ? () => perf.now() : () => Date.now(),
});

export const addComponentHook = spec => hooksHelper.addComponentHook(spec);
export { addToolbarButton, toolbarStats } from '/js/beast/toolbar.js';
// calls, ms, errors, and each hook ("mod:id", "(off)" when switched off): for BEAST Console and S26's measure (plan 8.4)
export const hookStats = () => hooksHelper.stats();
