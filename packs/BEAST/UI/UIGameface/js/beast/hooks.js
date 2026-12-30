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
// sees   optional: gets the component, returns whether it is yours. Needed if others share its root element, as the
//        game's decorators do with what they wrap
//
// Append your elements at the end of a container: there the game leaves them alone when it redraws. When a
// panel closes they are taken out and emptied, so after() has to check for that and build them again.
//
// Change what a component draws, before it is on the page:
//
//   import { h } from '/js/common/lib/preact.js';
//   addComponentHook({ mod: 'GeneLensMaster', id: 'genealogy', root: 'GenealogyPopup_root',
//       sees: component => !!component._geneticsContext,
//       change(drawn, component) {
//           const left = find(drawn, 'GenealogyPopup_left');     // your own search through the children
//           if (!left) return false;
//           left.children = [...left.children, h(SourceRow)];
//       } });
//
// change  runs each time such a component draws. The first one is reached at its first update, later ones from their
//         first draw. drawn is a copy of what the game's h() made, { nodeName, attributes, children }, with the
//         changes of the hooks before yours: edit it in place. Give a node that you make its children in h(), and
//         don't push to them: all nodes without any share one array. Return false if drawn isn't what you expect,
//         such as after a game update: the hook is switched off until the page reloads
//
// change works only on the game's components that are classes, not on functions. A hook can have after, change or both.
// change and sees need BEAST 1.1, so your mod's needsBEAST = "1.1".
//
// addComponentHook returns false if the hook was refused, and the log says why. A hook that throws 3 times in a
// row is switched off until the page reloads. What a failed change did to drawn is dropped, but not what it did
// inside an attribute: replace a style object, don't edit it.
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
