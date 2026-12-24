// BEAST's hooks into the game's page components, and buttons in the zoo's left toolbar. How they work is in
// hookcore.js and toolbarcore.js. Use these instead of wrapping preact's options yourself.
//
// Run code after a component updates:
//
//   import { addComponentHook } from '/js/beast/hooks.js';
//   addComponentHook({ mod: 'TradeCenterMaster', id: 'quicklist', root: 'AnimalStorageInfoPanel_root',
//       after(el, component) { ... } });
//
// mod    your mod's name
// id     letters, digits and _, different for each of your hooks
// root   a class on the component's root element, such as its rootClassName
// after  runs after each update of such a component, but not when it first appears. el is the root element.
//        It runs often, so it must be fast, and must check whether its work is already done
// order  lowest first, default 0, then by mod and id
//
// Append your elements at the end of a container: there the game leaves them alone when it redraws. When a
// panel closes they are taken out and emptied, so after() has to check for that and build them again.
//
// addComponentHook returns false if the hook was refused, and the log says why. A hook that throws 3 times in a
// row is switched off until the page reloads.
//
// Add a button to the zoo's left toolbar:
//
//   import { addToolbarButton } from '/js/beast/hooks.js';
//   const remove = addToolbarButton({ mod: 'ZooBreedingMaster', id: 'main', icon: 'img/icons/Icon_Heart.svg',
//       label: 'Zoo Breeding Master', onClick: () => page.show(), isOn: () => page.isShown() });
//
// id      letters, digits, _ or -, at most 40 characters, different for each of your buttons
// icon    one of the game's icons, img/icons/<name>.svg
// label   shows beside the button while the mouse is on it. At most 60 characters
// isOn    optional: returns true while the button should look switched on. Runs every 250 ms. While it can't
//         tell, it should return false, not throw
// order   the lowest is nearest to the game's own buttons, default 0
// remove  takes the button away. null if the button was refused
//
// A button is switched off until the page reloads if its onClick or isOn throws 3 times in a row.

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
// For BEAST Console: calls, ms, errors, and each hook as "mod:id", with "(off)" if it is switched off
export const hookStats = () => hooksHelper.stats();
