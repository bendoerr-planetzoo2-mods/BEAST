# BEAST

**Bendo's Extension And Script Toolkit**: lets several Planet Zoo 2 mods share the game's pages and the game code they hook.

Status: phase 1, BEAST 0.1 in development and tested in game, not released yet. Spec: [docs/2026-12-01 Initial Spec.md](docs/2026-12-01%20Initial%20Spec.md). Plan: [docs/2026-12-03 Phase 1 plan.md](docs/2026-12-03%20Phase%201%20plan.md).

## Why

- A Planet Zoo 2 UI mod gets onto a game page (the hub's Animal Trading & Storage screen, the park HUD) by swapping the whole page for its own copy.
- Only one mod can do that per page. With two such mods, the one that hooks in last wins and the other's UI never shows.
- The same happens one layer down: mods that change the game's behaviour each wrap the same game functions to get in.

## What BEAST does

- **Pages (0.1):**
  - BEAST swaps the hub and park pages once.
  - Mods register their scripts and stylesheets with BEAST, and BEAST loads all of them on the page, each on its own, so one broken mod can't stop the others.
  - Mods can badge the game's Trading and Storage rows side by side through BEAST's row helper.
- **Fail-safe (0.1):** if BEAST can't start, or a game update breaks it, the game's own pages stay. BEAST switches its mods off and says so once in a game dialog.
- **Game code (planned):** one shared hook for patching game scripts, a park tick and a hub tick, and a save slot per mod in the player profile, so mods don't each wrap the same game functions.

## Install

1. Put one `BEAST` folder in `<Planet Zoo 2>\Win64\ovldata`, while the game is closed.
2. A newer BEAST replaces the old folder: never keep two copies.
3. Then install the mods that need it. Each says which BEAST it needs, for example "needs BEAST 0.1 or a newer 0.x". A mod written for 0.1 runs on any 0.x from 0.1 on, but not on 1.0. BEAST skips a mod it can't run and says why.

To uninstall, delete the `BEAST` folder while the game is closed; the mods that need it stop loading. BEAST writes nothing to your saves.

BEAST doesn't support mods that swap the same pages themselves, such as PZ2QoL and PZ2Guardian. With one installed, BEAST's mods are off on that page, and BEAST says so (spec 4.5).

## Mods using BEAST

| Mod | What it does |
|---|---|
| [Gene Lens Master](https://github.com/bendoerr/GeneLensMaster) | Shows animal genetics where the game hides them: a score badge on Trading and Storage rows, the best value and a dim on Trading |

BEAST Debug (`packs/BEASTDebug`) is for mod makers: BEAST's log, the loaded packs and each mod's status, with Copy.

For mod makers: a mod's `overlay` must be `<Pack>/UI/<Pack>UI`, the one overlay BEAST's build tool makes, from a loaded pack. BEAST skips any other name, because asking the game for an overlay file that doesn't exist stops it at start-up. A pack registered with an overlay but built without UI files still does: build it with its UI files.

BEAST Console (`packs/BEASTConsole`) is for mod makers too: a JS console on the main menu and hub page, with helpers for the Trading and Storage rows.

## Licence

MIT ([LICENSE](LICENSE)). Credits: [ACKNOWLEDGMENTS.md](ACKNOWLEDGMENTS.md).

Unofficial; not affiliated with Frontier Developments.
