# BEAST

**Bendo's Extension And Script Toolkit**: lets several Planet Zoo 2 UI mods share one game page.

Status: planning. Nothing to install yet. Plan: [docs/PLAN.md](docs/PLAN.md).

## Why

- A Planet Zoo 2 UI mod gets onto a game page (the hub's Animal Trading & Storage screen, the park HUD) by swapping the whole page for its own copy.
- Only one mod can do that per page. With two such mods, the one that hooks in last wins and the other's UI never shows.

## What BEAST does (planned)

- BEAST swaps each page once.
- Other mods register their scripts and stylesheets with BEAST, and BEAST loads all of them on the page.
- Each mod can still change any tab or panel it likes.
- One broken mod can't stop the others from loading.

## Mods using BEAST (planned)

| Mod | What it does |
|---|---|
| [GeneLens](https://github.com/bendoerr/GeneLens) | Shows animal genetics where the game hides them |
| [HistoryColorsFix](https://github.com/bendoerr/HistoryColorsFix) | Makes the History tab's Transaction amounts readable |

## Licence

MIT ([LICENSE](LICENSE)). Credits: [ACKNOWLEDGMENTS.md](ACKNOWLEDGMENTS.md).

Unofficial; not affiliated with Frontier Developments.
