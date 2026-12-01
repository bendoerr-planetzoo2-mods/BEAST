# BEAST: plan

Status: planning. Nothing built. Updated: 2026-12-01.

## 1. Bottom line

1.1. Today only one mod can add code to a game page (the hub's `Frontend.html`, the park's `HUD.html`). Each UI mod swaps the whole page for its own copy, and the last one to hook in wins (2.3).

1.2. BEAST owns the page swap. Other mods register their scripts and stylesheets with it, and it loads all of them. Each mod still changes whichever tab or panel it likes.

1.3. A mod that finds no BEAST may swap the page itself, as today (4.5). This keeps BEAST optional for other authors' mods.

1.4. First mods: HistoryColorsFix (style only, the simplest test), then GeneLens (gene badges on Trading and Storage rows).

1.5. PZ2QoL is uninstalled while it is split into separate mods (owner, 2026-12-01). It swaps the same hub page, so BEAST can't be tested in game beside it anyway.

1.6. Next step: the experiments in section 5, before any design is fixed.

## 2. Facts

| # | Fact | Grade | Source |
|---|---|---|---|
| 2.1 | Every content pack's Lua starts from `Database.<Pack>LuaDatabase`; `AddContentToCall` runs on the startup coroutine and can yield | proven | Modding Kit `GUIDE.md` 3 |
| 2.2 | A mod's UI files reach the game through its overlay: `api.ui2.LoadOverlay`, then `MapResources`; the files appear under `coui://UIGameface/` | proven | Kit `GUIDE.md` 4; PZ2QoL `pz2qol.hub.lua` |
| 2.3 | A mod gets its script onto a page by wrapping the view's `Init` and rewriting `sViewAddress` only when it equals the vanilla page. A second mod then sees the first mod's address, does nothing, and its UI never loads | offline (code read: PZ2QoL `pz2qol.hub.lua`, HelixStorage, kit `GUIDE.md` 4 step 4); not tried in game | |
| 2.4 | Dynamic `import()` works in Gameface | proven (PZ2QoL loads the Breeding window and the board this way) | PZ2QoL `hudlauncher.js`, `breedwin.js` |
| 2.5 | Several UI overlays are mapped at once in normal play (the game's Content0 UI overlays; PZ2QoL loads its own the same way) | offline | `pz2qol.hub.lua` |
| 2.6 | A mod overlay still mapped at shutdown crashed the game; unmap before `OnPrepareToShutdown` | proven | Kit `GUIDE.md` 4 step 5 |
| 2.7 | Lua cannot write files (no `io`; the file API is stubbed) | proven | Kit `GUIDE.md` 3 |
| 2.8 | Inside a page each tab is its own component; several scripts can patch different tabs | proven (PZ2QoL patches Trading, Storage and others separately) | PZ2QoL |
| 2.9 | A plain stylesheet fix works when loaded on the hub page | proven (History colors, 2026-12-01) | PZ2QoL e7ac8d3 |
| 2.10 | No Planet Zoo 2 mod loader found (two web searches, thin). Prior art on Planet Zoo 1: ACSE, a shared script extender | web | Nexus Planet Zoo pages |

## 3. Options (decided: A)

| Option | How | For | Against |
|---|---|---|---|
| A. Loader mod (chosen) | A separate pack owns the page swaps; mods register; BEAST `import()`s each script and loads each stylesheet | One owner of the page; one place for the overlay shutdown fix; mods stay small | Players install one more mod |
| B. Embedded loader | Each mod carries the same loader code; the first to start owns the page | Nothing extra to install | Copies drift apart; the oldest copy decides; hard to debug |
| C. Replace single game files | A mod's overlay ships a fixed copy of one game file | No page swap | Unknown if it works (X5); two mods can't fix one file; breaks when the game changes the file |

## 4. Design sketch

4.1. Registration (Lua). A mod adds itself to a shared queue whether or not BEAST has started, for example:
`_G.BEASTQueue = _G.BEASTQueue or {}`, then insert
`{ name = "HistoryColorsFix", overlay = "HistoryColorsFix/UI/HistoryColorsFixUI", hub = { css = {"css/mods/historycolorsfix"} } }`.
BEAST reads the queue when it starts and again at `AddContentToCall`, so load order does not matter.

4.2. Overlays. BEAST loads and maps each registered overlay, probes it, and unmaps all of them at shutdown (2.6). A mod whose overlay fails is skipped and logged; the others still load.

4.3. Pages. BEAST swaps `Frontend.html` and `HUD.html` for its own copies: the game's bundle plus `beast.js`.

4.4. `beast.js` gets the list from Lua (one event), then for each mod loads its stylesheets and `import()`s its script, each in its own try/catch.

4.5. Fallback for other authors' mods. A mod checks for BEAST at `AddContentToCall`: present, it registers; absent, it swaps the page itself.

4.6. Diagnostics. BEAST logs which mods loaded and which failed, and can show it in game.

## 5. Experiments before building

| # | Question | How | Pass |
|---|---|---|---|
| X1 | Can two mod overlays be mapped at once? | Two dummy packs, each with one file; both probed | Both files serve |
| X2 | In what order do packs' Lua files start? Is it stable? | Each dummy pack logs a checkpoint | Order logged over 3 starts |
| X3 | Can one page load two mods' scripts with `import()`? | BEAST page plus two dummy scripts that each mark the page | Both marks present |
| X4 | Does the mod list reach the page before it is needed? | Lua to JS event at the view's ready callback | List received on every start |
| X5 | Can an overlay replace a game file (option C)? | A dummy pack ships a changed `MarketPriceTag.css` | The change shows in game |
| X6 | Exit to menu and quit with two mapped mod overlays | Both dummy packs installed | No crash over 3 exits |

5.1. Installs only with the owner's approval, game closed, after backing up the mods already in `ovldata` (AGENTS.md 2.1). PZ2QoL out first (1.5).

## 6. Phases

| Phase | Output | Done when |
|---|---|---|
| 0 | Experiments X1–X6 | Results written here |
| 1 | BEAST v0; HistoryColorsFix as its first mod | Both load beside a dummy third mod |
| 2 | GeneLens: gene badges on Trading and Storage rows | Badges show with HistoryColorsFix also loaded |
| 3 | More PZ2QoL features split into their own mods | Owner's choice, one at a time |
| 4 | Share | Owner's call (Nexus; tell Mike) |

## 7. Decisions

| # | Decision | Answer |
|---|---|---|
| a | Separate loader or embedded copies | Separate (option A), owner 2026-12-01 |
| b | Names | BEAST (Bendo's Extension And Script Toolkit), GeneLens, HistoryColorsFix; repo = mod name |
| c | Where they live | Own repos: `bendoerr/BEAST`, `bendoerr/GeneLens`, `bendoerr/HistoryColorsFix` (private to start) |
| d | Licence | MIT, with `ACKNOWLEDGMENTS.md` crediting Mike's Studios; PZ2QoL code may be copied or rewritten; if Mike objects, the mod comes down |
