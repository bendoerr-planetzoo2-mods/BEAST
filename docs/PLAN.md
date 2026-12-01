# BEAST: plan

Status: planning. Nothing built. Updated: 2026-12-01 (ACSE ideas, 3.1; game-code layer brought forward after the PZ2QoL inventory, 2.16–2.20 and section 4B; storage design, 2.21–2.24 and 4.12; PZ2Guardian as evidence only, 2.25, 1.3a; unsupported page-swapping mods, 1.3b, 4.5).

## 1. Bottom line

1.1. Today only one mod can add code to a game page (the hub's `Frontend.html`, the park's `HUD.html`). Each UI mod swaps the whole page for its own copy, and the last one to hook in wins (2.3).

1.2. The same problem exists one layer down. PZ2QoL patches about a dozen game scripts through its own copy of ACSE's patch hook, and borrows the same game functions several times for per-frame work (2.16–2.18). Split into separate mods, each would carry its own hook and wrap the same functions.

1.3. BEAST owns both layers:
- **Pages** (4A): one page swap; mods register scripts and stylesheets; BEAST loads them all.
- **Game code** (4B): one patch hook for game scripts, a park tick and a hub tick, and shared save storage in the player profile: a slot and budget per mod, crash-safe writes and copy/paste backup (4.12).

1.3a. Other authors already work around 1.1 by hand: PZ2Guardian keeps a fixed list of five neighbour mods whose HUD pages it may replace and whose scripts it loads, and fakes its page's address for one of them (2.25). It is a kludge: it works only for mods that know each other, every new mod means updating every other mod's list, and it depends on other mods' private details. It shows the problem is real; BEAST takes nothing else from it.

1.3b. BEAST is the integration point, not one more page-swapper to make peace with. Two mods that both take a page can only share it if one integrates the other, so BEAST does not try to work beside mods that swap pages themselves (owner, 2026-12-01; 4.5). Mods that want to share a page register with BEAST.

1.4. BEAST follows ACSE, the shared extender for Planet Zoo 1 and other Frontier games (3.1): mods register by defining named functions that BEAST collects from every installed mod, so load order does not matter.

1.5. The game-code layer is needed early. Only HistoryColorsFix and Gene Lens's first badges are page-only; every other PZ2QoL feature needs 4B before it can stand alone (section 8).

1.6. PZ2QoL leaves while it is split into separate mods (owner, 2026-12-01). It swaps the same hub page, so BEAST can't be tested in game beside it. Proposed: take it out only for BEAST test sessions and put it back between them, so Auto mode keeps running until the breeding mod replaces it (7g).

1.7. Next step: the experiments in section 5.

## 2. Facts

| # | Fact | Grade | Source |
|---|---|---|---|
| 2.1 | Every content pack's Lua starts from `Database.<Pack>LuaDatabase`; `AddContentToCall` runs on the startup coroutine and can yield | proven | Modding Kit `GUIDE.md` 3 |
| 2.2 | A mod's UI files reach the game through its overlay: `api.ui2.LoadOverlay`, then `MapResources`; the files appear under `coui://UIGameface/` | proven | Kit `GUIDE.md` 4; PZ2QoL `pz2qol.hub.lua` |
| 2.3 | A mod gets its script onto a page by wrapping the view's `Init` and rewriting `sViewAddress` only when it equals the vanilla page. A second mod then sees the first mod's address, does nothing, and its UI never loads, unless the mods know each other (2.25) | offline (code read: PZ2QoL `pz2qol.hub.lua`, HelixStorage, kit `GUIDE.md` 4 step 4); not tried in game | |
| 2.4 | Dynamic `import()` works in Gameface | proven (PZ2QoL loads the Breeding window and the board this way) | PZ2QoL `hudlauncher.js`, `breedwin.js` |
| 2.5 | Several UI overlays are mapped at once in normal play (the game's Content0 UI overlays; PZ2QoL loads its own the same way) | offline | `pz2qol.hub.lua` |
| 2.6 | A mod overlay still mapped at shutdown crashed the game; unmap before `OnPrepareToShutdown` | proven | Kit `GUIDE.md` 4 step 5 |
| 2.7 | Lua cannot write files (no `io`; the file API is stubbed) | proven | Kit `GUIDE.md` 3 |
| 2.8 | Inside a page each tab is its own component; several scripts can patch different tabs | proven (PZ2QoL patches Trading, Storage and others separately) | PZ2QoL |
| 2.9 | A plain stylesheet fix works when loaded on the hub page | proven (History colors, 2026-12-01) | PZ2QoL a2f0f56 |
| 2.10 | No Planet Zoo 2 mod loader found (two web searches, thin) | web | Nexus Planet Zoo pages |
| 2.11 | ACSE (Advanced Cobra Script Extender, OpenNaja/Inaki; GPL-3.0) supports Jurassic World Evolution 1 and 2, Planet Coaster and Planet Zoo, not Planet Zoo 2. It extends game Lua only; those games' UI was not Gameface | web (repo read 2026-12-01) | github.com/OpenNaja/ACSE |
| 2.12 | ACSE's registration: each mod's LuaDatabase defines functions with agreed names (`AddLuaHooks`, `AddParkManagers`, `AddLuaPrefabs`, `AddLuaCommands`…); ACSE calls `Main.CallOnContent("<name>", fnAdd)` and collects what every mod adds | web (code read) | ACSE `database.acseluadatabase.lua` |
| 2.13 | Planet Zoo 2's `Database.Main` has the same routines: `CallOnContent`, `CallOnContentEx`, `AddContentToCall`, `InitContentToCall`, and `GetLoadedContentPackDebugNames` | offline (names in the compiled `database.main.lua`, game unpacked 2026-12-01); behaviour to confirm (X7) | GameMain `Main.ovl` |
| 2.14 | The kit's template mod wraps `require`, `Environment._LoadManagerModule` and `GameHelpers.ModeHelper.SetModes` itself ("ACSE style"). Two mods built from it each wrap the same functions | offline (code read) | Kit `template/MyMod/Main/mymod.core.lua` |
| 2.15 | The kit's UI unpack tool fails on the current cobra-tools (UI files stored as base64); the same bug stops PZ2QoL's build check | proven (PZ2QoL builds 2026-11-30, 2026-12-01) | Kit `tools/ppuipkg_unpack.py` |
| 2.16 | PZ2QoL's core wraps `require`, `tryrequire`, `Environment._LoadManagerModule` and `ModeHelper.SetModes` to patch game scripts as they load (`Core:AddModulePatch`), as in 2.14 | offline (code read) | PZ2QoL `pz2qol.core.lua` |
| 2.17 | PZ2QoL patches these game scripts: `Managers.HeatMapManager`, `Managers.ParkLoadSaveManager`, `Worlds.DarwinWorld`, `Editors.Select.SelectMode`, `Editors.Shared.BaseUIMode`, `Editors.Animal.AnimalMovementEditMode`, `StartScreen.Globe.AnimalStorageHubMode`, `StartScreen.Shared.StartScreenHUD`, `Windows.SaveAgent`, `Game.GameScript`, `UI.Controllers.FrontEndUI`, `UI.Controllers.HUDUI` | offline (code read) | PZ2QoL `Main/*.lua` |
| 2.18 | It has no tick of its own. In parks it wraps `HeatMapManager.Advance` (runs every frame) three times (Autosave, Kin, a debug trace); in the hub it wraps `AnimalStorageHubMode.Advance` three times (Kin, the lister, market prices); `SelectMode.Advance` twice | offline (code read) | PZ2QoL `autosave`, `kin`, `boxtrace`, `lister`, `marketpeek`, `boxrelease`, `storagesend` |
| 2.19 | PZ2QoL keeps its data in its own entry of the player profile save (`Saves\player`, `tData.PZ2QoL`, size-capped), Franchise included; nothing goes into park or online saves. A park-save client stays registered only to read data old builds left in offline parks | proven (player store, 2026-10-16); offline (code read) | PZ2QoL `pz2qol.playerstore.lua`, `pz2qol.kin.lua`, README "Uninstall" |
| 2.20 | PZ2QoL changes the game's behaviour, not only its screens: extra autosaves, unboxing stuck aquarium animals, a crash guard on the Move screen, a changed Send to Zoo flow, moving animals and sending them to the trade centre (Auto mode), listing animals on the Franchise market | offline (code read) | PZ2QoL `Main/*.lua` headers |
| 2.21 | Places a mod could keep data, tried 2026-10-16/17: `api.debug.WriteStringToFile` returns false for every path tried (`/run/`, `/tmp/`, OS paths) and writes nothing; the page's `localStorage` is memory only; the UI layer has no network access; the clipboard works (copy out). Untried: the writable game paths named in the exe, `/usr/save/<id>/`, `/usr/data/Config_Local/`, `/usr/docs/` (X10). The park save works in offline parks; untested in Franchise and after a mod is removed. A native DLL was rejected (no way back into Lua; antivirus, Nexus, crash reports) | proven, except as stated | pz2-modding `lua-runtime.md`; `RESEARCH-native-helper.md`; Helix `docs/experiments/2026-10-17_probe-localhost-plan.md` 1.5 |
| 2.22 | PZ2QoL's caps in the player profile are its own guesses, not game limits: 64 KB over all zoos (oldest zoos dropped first), 60 KB a zoo, 4,000-character parts, 4,000 characters of player-wide settings, and Auto mode's saved history 12,000 characters (`kinautoledger.js` `SAVE_BUDGET`) | offline (code read) | pz2-modding `lua-runtime.md`; PZ2QoL |
| 2.23 | The caps cost data: on 2026-10-28 a reload lost a wild dog run's moves and an animal's cooldown; the store held 61 of 64 KB, 37 KB of it habitat assignments, and Auto mode's log went first | proven (owner) | pz2-modding `changelog.md` 2026-10-28 |
| 2.24 | Steam Auto-Cloud syncs the whole `Saves` folder (app 3219030: 50 files, 261 MB, zoo saves 7–11 MB each), so Steam is not the limit. The `player` file is Frontier's own compressed format (one `gamedata` entry) and is 19 KB on disk while holding PZ2QoL's data; its real limits are undocumented (X11) | offline (Steam `remotecache.vdf`, file sizes, 2026-12-01) | Steam `userdata\<id>\3219030` |
| 2.25 | Prior art in the owner's install: **PZ2Guardian 1.2.2** (third-party, installed 2026-10-28; no author or licence in its files) shares the park HUD with a fixed list of known mods. It wraps `UI.Controllers.HUDUI`'s `Load` (not `Init`), treats the game's `HUD.html` and five other mods' HUD pages (PZ2QoL, PZ2AutoHub, PZ2TimeWarp, PZ2BreedAdvisor, PZ2Studbook) as replaceable, and its page `import()`s each of their `main.js` (failing quietly when absent). For PZ2QoL it renames the page path to `PZ2QoLHUD.html` first, so PZ2QoL's script finds its launcher. The hub page is not covered. Its notes say PZ2Studbook does the same | offline (installed mod's Lua and UI read 2026-12-01); running together with PZ2QoL since 2026-10-28 | `ovldata\PZ2Guardian` |

## 3. Options (decided: A)

| Option | How | For | Against |
|---|---|---|---|
| A. Loader mod (chosen) | A separate pack owns the page swaps and the game-code hooks; mods register | One owner of each shared hook; one place for the overlay shutdown fix; mods stay small. ACSE shows players accept a required shared mod | Players install one more mod |
| B. Embedded loader | Each mod carries the same loader code; the first to start owns the hooks | Nothing extra to install | Copies drift apart; the oldest copy decides; hard to debug |
| C. Replace single game files | A mod's overlay ships a fixed copy of one game file | No page swap | Unknown if it works (X5); two mods can't fix one file; breaks when the game changes the file |

### 3.1. Ideas taken from ACSE

| ACSE | BEAST | Where |
|---|---|---|
| Mods define named functions; ACSE collects them from every mod with `CallOnContent` | Same: `AddBEASTMod` (pages, overlay), `AddBEASTHooks` (game code) | 4.1, 4.10 |
| One shared `require` hook applies every mod's patches once, when a game module loads | BEAST owns the patch points PZ2QoL and the kit wrap per mod (2.14, 2.16) | 4.10 |
| Manager injection points (`AddManagers`, `AddParkManagers`, `AddStartScreenManagers`) | A park tick and a hub tick; a real injected manager if PZ2 allows it (X8) | 4.11 |
| Version API (`api.acse.versionNumber`) and mods listed in the game's version string | `api.beast.version`; mods name a minimum version; a loaded-mods line | 4.6 |
| ACSEDebug: a separate pack with a debug window, shell commands and tweakables | BEAST Debug: a separate pack for us, never needed by players | 4.8 |
| One folder; a new version replaces the old; a player page "a mod asked you to install ACSE" | Same install rule and page | 4.9 |

3.2. Licence: ACSE is GPL-3.0. BEAST takes ideas only; no ACSE code is copied (BEAST is MIT).

3.3. If ACSE is released for Planet Zoo 2, BEAST's game-code layer (4B) should defer to it rather than compete; the page layer (4A) stays BEAST's.

## 4A. Design: pages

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

4.5. Mods that don't register are not supported (1.3b). BEAST keeps no list of other mods' pages, imports no unregistered scripts, and never fakes a page address. When it finds that another mod has already swapped one of its pages, it logs the conflict (and BEAST Debug shows it), so a player can see why something is missing; which page then shows depends on load order, as between any two page-swapping mods. Our own mods require BEAST and carry no page swap of their own.

4.6. Versions and diagnostics.
- `api.beast.version`. A mod that needs a newer BEAST is skipped, with the reason in the log and on screen.
- A loaded-mods line, e.g. "BEAST 0.1: GeneLens 0.1, HistoryColorsFix 0.1", in the hub (where: guess; the game's version-string spot is to find).
- The log lists each mod: loaded, skipped (why) or failed (error).

4.7. Shared page helpers, taken from PZ2QoL: the row-badge helpers (attach a mod's element to a game row so it survives the game's row recycling), the error banner, and the "field kit" stylesheet, so several mods can badge the same rows and look alike.

4.8. BEAST Debug. A separate pack, installed only while developing: the kit's checkpoint log (`dbg\trace.log`), the full pack list from `GetLoadedContentPackDebugNames` (2.13), the script profiler, and later a small in-game panel. Players never need it.

4.9. Install rule (readme and Nexus page). One `BEAST` folder in `ovldata`; a newer BEAST replaces the old one; never two copies. Mods say "needs BEAST 0.1 or newer".

## 4B. Design: game code

4.10. Patch hook. A mod defines `AddBEASTHooks(fnAdd)` and adds `{ module = "Managers.ParkLoadSaveManager", patch = fn }`. BEAST alone wraps `require`, `tryrequire`, `Environment._LoadManagerModule` and `ModeHelper.SetModes` (2.16), applies every mod's patches once when the module loads, each in its own `pcall`, and logs which mod patched what. Two mods patching the same function are chained in a stated order (registration order, then name) and both logged.

4.11. Ticks. Mods ask for a park tick or a hub tick instead of wrapping game functions:
- park: BEAST wraps `HeatMapManager.Advance` once and calls each mod's tick (2.18), or injects its own park manager if PZ2 allows it (X8);
- hub: BEAST wraps `AnimalStorageHubMode.Advance` once;
- each call has a time budget and its own `pcall`; a mod that keeps failing is switched off and reported.

4.12. Save storage. The player profile save is the only proven store (2.19, 2.21); BEAST makes it safe to share and harder to fill.
- a. **One BEAST area, a slot per mod:** `tData.BEAST.<mod>`, with a separate area per zoo where a mod needs one (zoo key as in PZ2QoL: planet hub and zoo GUIDs, or the park name). Mods never touch the game's own keys or each other's slots. No mod data goes into park or online saves.
- b. **Budgets per mod,** declared at registration and enforced by BEAST, so one mod's history can't push out another's settings (2.23). The total stays well under the limit found by X11.
- c. **Crash-safe writes:** two copies (A and B) with a checksum and a write sequence; a new copy replaces the old one only once it is fully written and its checksum matches. A torn save loses at most the latest change.
- d. **One save scheduler:** writes are debounced and flushed through `RequestSaveMainPlayer` on park close, hub exit and game shutdown as well as on the park tick (PZ2QoL flushes only on the park tick, so hub changes wait).
- e. **Compression: only if X11 finds a tight limit on the text itself.** The game already compresses the player file (2.24), so compressing our text first saves nothing on disk and may even grow the file (compressed text written as printable ASCII squeezes badly a second time). It would only help if the limit is on the uncompressed text, e.g. a cap on one string's length. Otherwise BEAST stores plain text and relies on budgets (b).
- f. **Versioned data:** each mod states a data version and a migration, so an update converts old data instead of losing it.
- g. **Two tiers for history:** the save keeps a trimmed history within budget; the full session history can be copied out.
- h. **Copy and paste:** "Copy my mod data" puts a mod's (or all of BEAST's) data on the clipboard; pasting it into a box restores it. For backups, moving between PCs without Steam Cloud, and reading in Helix.
- i. **Store only choices:** settings, assignments, pins and short logs. Anything the game can give again (Kin data, genes, lineage) is recomputed, not stored.
- j. **Removal:** a mod's slot stays when the mod is removed and the game never reads it; BEAST offers "Forget this mod's data".
- k. **Files instead, if X10 works:** each mod gets its own file in the save folder and stays out of the player profile.

4.13. Game-world events BEAST passes on, so mods need not patch for them: park opened and closed, hub opened and closed, game shutting down.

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
| X8 | Can a mod add its own park manager (ACSE's `AddParkManagers`) instead of borrowing `HeatMapManager.Advance`? | Read the game's environment and manager loading (offline); then a dummy manager that counts frames | The manager ticks every frame in a park |
| X9 | Two dummy mods patch the same game function and both tick | Both register `AddBEASTHooks` and a park tick | Both patches run, in the stated order; both ticks run |
| X10 | Can a mod write a file through the untried writable game paths (`/usr/save/<id>/`, `/usr/data/Config_Local/`, `/usr/docs/`)? Low odds: the same call failed everywhere else (2.21) | A dummy pack writes a small file to each and reads it back; look for it on disk | A file appears and reads back after a restart |
| X11 | How much mod text can the player profile hold? | Back up `Saves\player` first. A dummy pack writes 64 KB, then 256 KB, then 1 MB under its own key; restart after each and read back; then remove the key | Reads back exactly; the game loads the profile normally; file size and load time noted |


5.1. Installs only with the owner's approval, game closed, after backing up the mods already in `ovldata` (AGENTS.md 2.1). Every page-swapping mod out for each test session: PZ2QoL (1.6) and PZ2Guardian (it takes the park HUD, 2.25).

5.3. X11 writes to the owner's real player profile. Before it: a copy of `Saves\player` kept outside the Saves folder, and the owner's approval for the test and for restoring the copy if anything looks wrong. Stop at the first size that fails.

5.2. X1, X2, X7 and X9 can share the same two dummy packs and one install.

## 6. Phases

| Phase | Output | Done when |
|---|---|---|
| 0 | Experiments X1–X11 | Results written here |
| 1 | BEAST v0: pages (4A), versions, BEAST Debug; HistoryColorsFix | Both load beside a dummy third mod |
| 2 | BEAST game layer (4B): patch hook, ticks, save storage, world events; GeneLens step 1 (gene badges on Trading and Storage rows) | Two dummy mods share a patched function and a tick; badges show beside HistoryColorsFix |
| 3 | First game-logic mod: the zoo helpers (Autosave, stuck aquarium animals, crash guard; section 8) | Works with PZ2QoL removed; its PZ2QoL features switched off |
| 4 | Market mod, then the breeding mod (Kin, Species board, Auto mode); PZ2QoL retired when the breeding mod works | Owner's daily play runs without PZ2QoL |
| 5 | Share | Owner's call (Nexus; tell Mike) |

## 7. Decisions

| # | Decision | Answer |
|---|---|---|
| a | Separate loader or embedded copies | Separate (option A), owner 2026-12-01 |
| b | Names | BEAST (Bendo's Extension And Script Toolkit), GeneLens, HistoryColorsFix; repo = mod name |
| c | Where they live | Own repos: `bendoerr/BEAST`, `bendoerr/GeneLens`, `bendoerr/HistoryColorsFix` (private to start) |
| d | Licence | MIT, with `ACKNOWLEDGMENTS.md` crediting Mike's Studios; PZ2QoL code may be copied or rewritten; if Mike objects, the mod comes down |
| e | Follow ACSE's design (3.1) | Owner 2026-12-01: fold the ideas in |
| f | Game-code layer early (4B, phase 2) | Owner 2026-12-01 |
| g | PZ2QoL out for good, or only during BEAST tests (1.6) | Open; proposed: only during tests until the breeding mod works |
| h | Mod split (section 8) and the names of the market, breeding and helpers mods | Open |
| i | Storage design (4.12) and experiments X10, X11 | Owner 2026-12-01 |
| j | Mods that swap pages themselves | Not supported; BEAST is the integration point (owner 2026-12-01; 1.3b, 4.5) |

## 8. PZ2QoL inventory (proposed split)

| Feature | Layer | Proposed mod | BEAST needs |
|---|---|---|---|
| Score badges on Trading and Storage rows | page | GeneLens | 4A |
| ▲Vit6 / ▲Long6 better-strand marks | page plus herd data from the Kin scan | GeneLens (after the breeding mod's scan) | 4A, 4B |
| Gene names (rename stored animals) | page plus hub Lua | GeneLens | 4A, 4B |
| History colors fix | page | HistoryColorsFix | 4A |
| Kin: badges in zoo management, info panels, Compare Mates, Genealogy, Storage; planner; alerts | page plus park scan | breeding mod | 4A, 4B ticks |
| Species board, Breeding programme, Thin out, habitat assignments, Breeding window, Auto mode | page plus park moves and save data | breeding mod | 4A, 4B ticks, save |
| Market quick filters, storage filters, select-all guard, toolbars | page | market mod | 4A |
| Market picks, price book | page plus saved data | market mod | 4A, 4B save |
| Market lister and desk; check market prices | page plus hub Lua (lists on the Franchise market) | market mod | 4A, 4B hub tick |
| Trade shortcuts, Bring to the trade centre, Find a habitat | page plus park and hub Lua | market mod | 4A, 4B patches |
| Zoo animal filters, park launcher, pause sliders | page | helpers mod | 4A |
| Boxed-animal alerts, stuck aquarium animals, quarantine notices | page plus park Lua | helpers mod | 4A, 4B patches, ticks |
| Crash guard (Move screen) | game code | helpers mod | 4B patches |
| Autosave | game code | helpers mod | 4B patches, ticks, save |
| Page swap, overlays, error banner, styles, row-badge helpers | infrastructure | BEAST (4A) | — |
| Player profile store, game clock, patch hook | infrastructure | BEAST (4B) | — |
| Debug log, script profiler, checkpoint trace | infrastructure | BEAST Debug (4.8) | — |

8.1. Shared genetics maths (gene scores, strands, the chance of a 100% young) is used by GeneLens, the breeding mod and Market picks. Proposed: GeneLens owns it and the others require GeneLens.
