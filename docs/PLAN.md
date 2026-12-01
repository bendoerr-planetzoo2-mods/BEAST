# BEAST: plan

Status: planning. Nothing built. Updated: 2026-12-01 (ideas from ACSE folded in: 3.1, 4).

## 1. Bottom line

1.1. Today only one mod can add code to a game page (the hub's `Frontend.html`, the park's `HUD.html`). Each UI mod swaps the whole page for its own copy, and the last one to hook in wins (2.3).

1.2. BEAST owns the page swap. Other mods register their scripts and stylesheets with it, and it loads all of them. Each mod still changes whichever tab or panel it likes.

1.3. BEAST follows ACSE, the shared extender for Planet Zoo 1 and other Frontier games (3.1):
- mods register by defining named functions, which BEAST collects from every installed mod through the game's own loader, so load order does not matter (4.1);
- BEAST also owns the shared patch points for game code, so mods don't each wrap the same game functions (4.7);
- a version check, a loaded-mods line and a separate BEAST Debug pack for development (4.6, 4.8).

1.4. A mod that finds no BEAST may swap the page itself, as today (4.5). This keeps BEAST optional for other authors' mods.

1.5. First mods: HistoryColorsFix (style only, the simplest test), then GeneLens (gene badges on Trading and Storage rows).

1.6. PZ2QoL is uninstalled while it is split into separate mods (owner, 2026-12-01). It swaps the same hub page, so BEAST can't be tested in game beside it anyway.

1.7. Next step: the experiments in section 5, before any design is fixed.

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
| 2.9 | A plain stylesheet fix works when loaded on the hub page | proven (History colors, 2026-12-01) | PZ2QoL a2f0f56 |
| 2.10 | No Planet Zoo 2 mod loader found (two web searches, thin) | web | Nexus Planet Zoo pages |
| 2.11 | ACSE (Advanced Cobra Script Extender, OpenNaja/Inaki; GPL-3.0) supports Jurassic World Evolution 1 and 2, Planet Coaster and Planet Zoo, not Planet Zoo 2. It extends game Lua only; those games' UI was not Gameface | web (repo read 2026-12-01) | github.com/OpenNaja/ACSE |
| 2.12 | ACSE's registration: each mod's LuaDatabase defines functions with agreed names (`AddLuaHooks`, `AddParkManagers`, `AddLuaPrefabs`, `AddLuaCommands`…); ACSE calls `Main.CallOnContent("<name>", fnAdd)` and collects what every mod adds | web (code read) | ACSE `database.acseluadatabase.lua` |
| 2.13 | Planet Zoo 2's `Database.Main` has the same routines: `CallOnContent`, `CallOnContentEx`, `AddContentToCall`, `InitContentToCall`, and `GetLoadedContentPackDebugNames` | offline (names in the compiled `database.main.lua`, game unpacked 2026-12-01); how they behave is to confirm (X7) | GameMain `Main.ovl` |
| 2.14 | The kit's template mod wraps `require`, `Environment._LoadManagerModule` and `GameHelpers.ModeHelper.SetModes` itself ("ACSE style"). Two mods built from it each wrap the same functions | offline (code read) | Kit `template/MyMod/Main/mymod.core.lua` |
| 2.15 | The kit's UI unpack tool fails on the current cobra-tools (UI files stored as base64); the same bug stops PZ2QoL's build check | proven (PZ2QoL builds 2026-11-30, 2026-12-01) | Kit `tools/ppuipkg_unpack.py` |

## 3. Options (decided: A)

| Option | How | For | Against |
|---|---|---|---|
| A. Loader mod (chosen) | A separate pack owns the page swaps; mods register; BEAST `import()`s each script and loads each stylesheet | One owner of the page; one place for the overlay shutdown fix; mods stay small. ACSE shows players accept a required shared mod | Players install one more mod |
| B. Embedded loader | Each mod carries the same loader code; the first to start owns the page | Nothing extra to install | Copies drift apart; the oldest copy decides; hard to debug |
| C. Replace single game files | A mod's overlay ships a fixed copy of one game file | No page swap | Unknown if it works (X5); two mods can't fix one file; breaks when the game changes the file |

### 3.1. Ideas taken from ACSE

| ACSE | BEAST | Where |
|---|---|---|
| Mods define named functions; ACSE collects them from every mod with `CallOnContent` | Same: `AddBEASTMod` (pages, overlay), later `AddBEASTHooks` (game code) | 4.1, 4.7 |
| One shared `require` hook applies every mod's patches once, when a game module loads | BEAST owns the patch points the kit's template wraps per mod (2.14) | 4.7 |
| Manager injection points (`AddManagers`, `AddParkManagers`, `AddStartScreenManagers`) | Same idea, for PZ2 park managers and modes | 4.7 |
| Version API (`api.acse.versionNumber`) and mods listed in the game's version string | `api.beast.version`; mods name a minimum version; a loaded-mods line | 4.6 |
| ACSEDebug: a separate pack with a debug window, shell commands and tweakables | BEAST Debug: a separate pack for us, never needed by players | 4.8 |
| One folder; a new version replaces the old; a player page "a mod asked you to install ACSE" | Same install rule and page | 4.9 |

3.2. Licence: ACSE is GPL-3.0. BEAST takes ideas only; no ACSE code is copied (BEAST is MIT).

## 4. Design sketch

4.1. Registration (Lua), ACSE style. Each mod's LuaDatabase defines one function:

```lua
HistoryColorsFixLuaDatabase.AddBEASTMod = function(fnAdd)
    fnAdd({
        name = "HistoryColorsFix",
        version = "0.1.0",
        needsBEAST = "0.1",
        overlay = "HistoryColorsFix/UI/HistoryColorsFixUI",
        hub = { css = { "css/mods/historycolorsfix" } },
    })
end
```

BEAST calls `Main.CallOnContent("AddBEASTMod", fnAdd)` once every pack's database is loaded (when: X7), so load order does not matter.

4.2. Overlays. BEAST loads and maps each registered overlay, probes it, and unmaps all of them at shutdown (2.6). A mod whose overlay fails is skipped and logged; the others still load.

4.3. Pages. BEAST swaps `Frontend.html` and `HUD.html` for its own copies: the game's bundle plus `beast.js`.

4.4. `beast.js` gets the list from Lua (one event), then for each mod loads its stylesheets and `import()`s its script, each in its own try/catch.

4.5. Fallback for other authors' mods. A mod checks for BEAST at `AddContentToCall`: present, it registers; absent, it swaps the page itself.

4.6. Versions and diagnostics.
- `api.beast.version`. A mod that needs a newer BEAST is skipped, with the reason in the log and on screen.
- A loaded-mods line, e.g. "BEAST 0.1: GeneLens 0.1, HistoryColorsFix 0.1", in the hub (where: guess; the game's version-string spot is to find).
- The log lists each mod: loaded, skipped (why) or failed (error).

4.7. Shared patch points (phase 3, for the game-code side of PZ2QoL's features). A mod defines `AddBEASTHooks(fnAdd)` and adds `{ module = "Managers.XManager", patch = fn }` or a park-manager or mode patch. BEAST alone wraps `require`, `Environment._LoadManagerModule` and `GameHelpers.ModeHelper.SetModes` (2.14), and runs each mod's patch in its own `pcall`.

4.8. BEAST Debug. A separate pack, installed only while developing: the kit's checkpoint log (`dbg\trace.log`), the full mod list from `GetLoadedContentPackDebugNames` (2.13), and later a small in-game panel. Players never need it.

4.9. Install rule (readme and Nexus page). One `BEAST` folder in `ovldata`; a newer BEAST replaces the old one; never two copies. Mods say "needs BEAST 0.1 or newer".

## 5. Experiments before building

| # | Question | How | Pass |
|---|---|---|---|
| X1 | Can two mod overlays be mapped at once? | Two dummy packs, each with one file; both probed | Both files serve |
| X2 | In what order do packs' Lua files start? Is it stable? | Each dummy pack logs a checkpoint | Order logged over 3 starts |
| X3 | Can one page load two mods' scripts with `import()`? | BEAST page plus two dummy scripts that each mark the page | Both marks present |
| X4 | Does the mod list reach the page before it is needed? | Lua to JS event at the view's ready callback | List received on every start |
| X5 | Can an overlay replace a game file (option C)? | A dummy pack ships a changed `MarketPriceTag.css` | The change shows in game |
| X6 | Exit to menu and quit with two mapped mod overlays | Both dummy packs installed | No crash over 3 exits |
| X7 | Does `Main.CallOnContent("AddBEASTMod", …)` reach every pack's database, and from when (BEAST's `Init`, `AddContentToCall`)? | Decompile `database.main.lua` (offline); then two dummy packs each define `AddBEASTMod` | Both registrations arrive on every start |

5.1. Installs only with the owner's approval, game closed, after backing up the mods already in `ovldata` (AGENTS.md 2.1). PZ2QoL out first (1.6).

5.2. X2, X7 and X1 can share the same two dummy packs and one install.

## 6. Phases

| Phase | Output | Done when |
|---|---|---|
| 0 | Experiments X1–X7 | Results written here |
| 1 | BEAST v0 (registration 4.1, pages, overlays, versions 4.6) and BEAST Debug (4.8); HistoryColorsFix as its first mod | Both load beside a dummy third mod |
| 2 | GeneLens: gene badges on Trading and Storage rows | Badges show with HistoryColorsFix also loaded |
| 3 | Shared patch points (4.7); more PZ2QoL features split into their own mods | Owner's choice, one at a time |
| 4 | Share | Owner's call (Nexus; tell Mike) |

## 7. Decisions

| # | Decision | Answer |
|---|---|---|
| a | Separate loader or embedded copies | Separate (option A), owner 2026-12-01 |
| b | Names | BEAST (Bendo's Extension And Script Toolkit), GeneLens, HistoryColorsFix; repo = mod name |
| c | Where they live | Own repos: `bendoerr/BEAST`, `bendoerr/GeneLens`, `bendoerr/HistoryColorsFix` (private to start) |
| d | Licence | MIT, with `ACKNOWLEDGMENTS.md` crediting Mike's Studios; PZ2QoL code may be copied or rewritten; if Mike objects, the mod comes down |
| e | Follow ACSE's design (3.1) | Owner 2026-12-01: fold the ideas in |
