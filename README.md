# BEAST

**Bendo's Extension And Script Toolkit**: lets several Planet Zoo 2 mods share the game's pages and the game code they hook.

Status: phase 0, experiments. Nothing for players to install yet; `lab/BEASTLab` is test equipment (a results panel for the experiments), and `tools/build_pack.py` builds packs. Spec: [docs/2026-12-01 Initial Spec.md](docs/2026-12-01%20Initial%20Spec.md). Next: [docs/2026-12-01 Phase 0 prep.md](docs/2026-12-01%20Phase%200%20prep.md).

## Why

- A Planet Zoo 2 UI mod gets onto a game page (the hub's Animal Trading & Storage screen, the park HUD) by swapping the whole page for its own copy.
- Only one mod can do that per page. With two such mods, the one that hooks in last wins and the other's UI never shows.
- The same happens one layer down: mods that change the game's behaviour each wrap the same game functions to get in.

## What BEAST does (planned)

- **Pages:** BEAST swaps each page once. Other mods register their scripts and stylesheets with BEAST, and BEAST loads all of them on the page. Each mod can still change any tab or panel it likes.
- **Game code:** BEAST owns one shared hook for patching game scripts, a park tick and a hub tick, and a save slot per mod in the player profile, so mods don't each wrap the same game functions.
- One broken mod can't stop the others from loading.

## Mods using BEAST (planned)

| Mod | What it does |
|---|---|
| [GeneLens](https://github.com/bendoerr/GeneLens) | Shows animal genetics where the game hides them |
| [HistoryColorsFix](https://github.com/bendoerr/HistoryColorsFix) | Makes the History tab's Transaction amounts readable |

## Licence

MIT ([LICENSE](LICENSE)). Credits: [ACKNOWLEDGMENTS.md](ACKNOWLEDGMENTS.md).

Unofficial; not affiliated with Frontier Developments.
