# BEAST: initial spec (2026-12-01)

Status: planning. Nothing built. Updated: 2026-12-01 (ACSE ideas, 3.1; game-code layer brought forward after the PZ2QoL inventory, 2.16–2.20 and section 4B; storage design, 2.21–2.24 and 4.12; PZ2Guardian as evidence only, 2.25, 1.3a; unsupported page-swapping mods, 1.3b, 4.5; option D mod-owned pages, 4.9a; mods working together and speed, 4C, 5.4, X13–X17; other games, 3.4 and 9; review corrections from the owner's agents: game hooks and save merging, 2.28–2.34, 4.11, 4.11a, 4.12a–d, X8, X18; review defects B1–B3, 2.35–2.37, 4.1, 4.10a, 4.11, X7–X9; Lilith's review, 2.38–2.42, 4.3, 4.5, 4.10, 4.11, 4.13–4.15, 4.18, 4.19, 5.6; options C and E rejected; kitten's review, 2.43, 4.1, 4.3, 4.11, 4.12c, X3, X11, phase 4; session S1, 2.44, 2.45; session S2, 2.28, 2.35, 2.41, 2.44, 2.46–2.48, 4.1, 5.7; session S3, 2.37, 2.40, 2.46, 2.48–2.51, 4.10, 4.11, 5.7; session S4, 2.43, 2.46, 2.48, 2.52, 2.53, 4.3, 4.4, 5.7; session S5 and the game update of 2026-12-02, 2.24, 2.29, 2.54, 4.12b, 4.12e, 4.19, 5.7; the lab 0.3.1 crash, 2.55, 2.56, 4.18; session S6, 2.54, 2.57, 4.10).

## 1. Bottom line

1.1. Today only one mod can add code to a game page (the hub's `Frontend.html`, the park's `HUD.html`). Each UI mod swaps the whole page for its own copy, and the last one to hook in wins (2.3).

1.2. The same problem exists one layer down. PZ2QoL patches about a dozen game scripts through its own copy of ACSE's patch hook, and borrows the same game functions several times for per-frame work (2.16–2.18). Split into separate mods, each would carry its own hook and wrap the same functions.

1.3. BEAST owns both layers:
- **Pages** (4A): one page swap; mods register scripts and stylesheets; BEAST loads them all. Mods may also open pages of their own (4.9a).
- **Game code** (4B): the game's own pack hooks first (4.11a), one patch hook for game scripts, one game-wide tick, and shared save storage in the player profile: a slot and budget per mod, crash-safe writes and copy/paste backup (4.12).

1.3a. Other authors already work around 1.1 by hand: PZ2Guardian keeps a fixed list of five neighbour mods whose HUD pages it may replace and whose scripts it loads, and fakes its page's address for one of them (2.25). It is a kludge: it works only for mods that know each other, every new mod means updating every other mod's list, and it depends on other mods' private details. It shows the problem is real; BEAST takes nothing else from it.

1.3b. BEAST is the integration point, not one more page-swapper to make peace with. Two mods that both take a page can only share it if one integrates the other, so BEAST does not try to work beside mods that swap pages themselves (owner, 2026-12-01; 4.5). Mods that want to share a page register with BEAST.

1.4. BEAST follows ACSE, the shared extender for Planet Zoo 1 and other Frontier games (3.1): mods register by defining named functions that BEAST collects from every installed mod, so load order does not matter.

1.5. The game-code layer is needed early. Only HistoryColorsFix and Gene Lens's first badges are page-only; every other PZ2QoL feature needs 4B before it can stand alone (section 8).

1.6. PZ2QoL leaves while it is split into separate mods (owner, 2026-12-01). It swaps the same hub page, so BEAST can't be tested in game beside it. Proposed: take it out only for BEAST test sessions and put it back between them, so Auto mode keeps running until the breeding mod replaces it (7g). PZ2Guardian leaves with PZ2QoL for good (owner, 2026-12-01).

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
| 2.24 | Steam Auto-Cloud syncs the whole `Saves` folder (app 3219030: 50 files, 261 MB, zoo saves 7–11 MB each), so Steam is not the limit. The `player` file is Frontier's own compressed format (one `gamedata` entry) and is 19 KB on disk while holding PZ2QoL's data; its real limits are undocumented (X11) | offline (Steam `remotecache.vdf`, file sizes, 2026-12-01); proven (S5: the profile held 1 MB of mod text; the file grew by about 0.82 byte per byte of random printable text, so the game compresses it; 0.82 is that text's own information content, log2(94)/8, so it is about the worst case for printable text, not a game figure) | Steam `userdata\<id>\3219030` |
| 2.25 | Prior art in the owner's install: **PZ2Guardian 1.2.2** (third-party, installed 2026-10-28; no author or licence in its files) shares the park HUD with a fixed list of known mods. It wraps `UI.Controllers.HUDUI`'s `Load` (not `Init`), treats the game's `HUD.html` and five other mods' HUD pages (PZ2QoL, PZ2AutoHub, PZ2TimeWarp, PZ2BreedAdvisor, PZ2Studbook) as replaceable, and its page `import()`s each of their `main.js` (failing quietly when absent). For PZ2QoL it renames the page path to `PZ2QoLHUD.html` first, so PZ2QoL's script finds its launcher. The hub page is not covered. Its notes say PZ2Studbook does the same | offline (installed mod's Lua and UI read 2026-12-01); running together with PZ2QoL since 2026-10-28 | `ovldata\PZ2Guardian` |
| 2.26 | PZ2QoL's script profiler exists only in debug builds: the Lua side starts it only when `dbg\cp_boot.dll` loads (`Core.bTrace`), and the page hides its clock button and ignores Ctrl+Shift+P unless the debug log is on. A debug build needs the `dbg\*.dll` tracers compiled with MSVC, which the owner's PC does not have. The installed release build (a2f0f56) has no profiler; Ctrl+Shift+P just reaches the game (pause). The profiler itself is plain Lua and page code and needs none of the DLLs | proven (owner, 2026-12-01: no button, Ctrl+Shift+P pauses); offline (code read) | PZ2QoL `pz2qol.core.lua`, `hudlauncher.js`, `profiler.js`; `tools/build_pz2qol.py --debug-trace` |
| 2.27 | In the owner's park HUD today, PZ2Guardian's page is the one showing, with PZ2QoL loaded inside it (the Guardian button sits above PZ2QoL's buttons) | proven (owner's screenshot, 2026-12-01) | |
| 2.28 | The game itself calls about 30 named hooks on every content pack's LuaDatabase, mods included: lifecycle (`Init`, `Setup`, `Shutdown`, `ShutdownForReInit`), player data (`AddPlayer`, `RemovePlayer`, `AddPlayerMethods`, `SavePlayer`, `LoadPlayer`, `AddDatabaseFunctions`) and data tables (`AddCareerData`, `AddLevelTransitions` …) | offline (game Lua read 2026-12-01; review by the owner's agents); proven in game (S2: 26 game hook names asked of a pack's table before Copy, plus BEAST's own `AddBEASTMod`; `Shutdown` and `RemovePlayer` come after Copy, and `ShutdownForReInit` only from `ReInit`, so they could not be seen; `docs/experiments/2026-12-01 S2 X7 registration.md` 8.4a) | `database.gamedatabase.lua` 98–216; `database.main.lua` 74–97 |
| 2.29 | Saving the profile: `GameDatabase.Save` builds a fresh `saver` table for each save and calls `SavePlayer(tPlayer, saver)` on every pack; each pack writes its own top-level key (custom tags, Zoopedia, pending release groups). `MainPlayer.SavePlayer` puts the whole `tPlayer.tData` under `saver.Data`, and `LoadPlayer` takes it back whole: unknown keys under `tData` round-trip, with no size cap or type filter in Lua. A pack's own `saver` key is written only while the pack is loaded, so it disappears at the first save without that pack (inferred from the fresh table) | offline (read); proven for `tData` (S5: data under `tData.BEAST` came through a start without the pack that wrote it, and a game update) | `database.gamedatabase.lua` 144–170; `database.mainplayer.lua` 72–90; `docs/experiments/2026-12-01 S5 X11 profile storage.md` 8.4 |
| 2.30 | `RequestSaveMainPlayer` only sets a "save wanted" flag. An engine-driven `ScheduledSaveAdvance` starts at most one async player save at a time; requests made while one runs merge into one follow-up save. How often `ScheduledSaveAdvance` runs is engine-side and unknown (X18). The game's own code calls `RequestSaveMainPlayer` freely after small changes (35 calls) | offline (read) | `api.gamesave.lua` 98–129 |
| 2.31 | Lua never writes the file's bytes: one engine save writes the whole profile. When the single-save location is damaged, the game shows "CorruptRecreate" and recreates the store empty | offline (read) | `managers.parkloadsavemanager.lua` 66–95 |
| 2.32 | A game-wide environment, `Game.GameEnvironment`, lives across hub and park (one Lua state for the game; its `BackgroundWorldDataManager` carries hub state between worlds). Two of its managers have empty per-frame functions: `NextWorldDataManager.Advance` and `BackgroundWorldDataManager.Advance`. Whether a patch to them takes effect depends on when the environment builds its per-frame function list (X8) | offline (read) | `game.gameenvironment.lua`; `managers.nextworlddatamanager.lua`; `environment.environment.lua` `_ConstructPhaseFunctionList` |
| 2.33 | No game Lua sends the player profile anywhere; `GameDatabase.SavePlayerToTable` has no Lua caller, so whether the engine ever syncs the profile online is open | offline (read, by absence) | game Lua |
| 2.34 | No `/usr/` path appears anywhere in game Lua (X10 stays low odds) | offline (grep) | game Lua |
| 2.35 | The game calls each mod pack's `AddContentToCall(t)` but never adds the pack itself to `t`; `CallOnContent` walks only what is in `t` (the game adds its own debug module explicitly). So a pack's hooks (2.28) run only if its `AddContentToCall` does `table.insert(t, <its module>)`, as ACSE does. PZ2QoL and PZ2Guardian insert nothing, so the game never calls their hooks. Packs join in load order; `Init`, `AddDatabaseFunctions`, `AddPlayerMethods` and `Setup` run only after every pack has joined | offline (read); proven (S2, X7: packs listed before and after BEAST both reached its `Setup`) | `database.main.lua` 20–95; `database.gamedatabase.lua` 94–108 |
| 2.36 | The hub's screens are separate modes (HubAnimalMarket, HubAnimalStorage, HubAnimalRewards, HubTradeHistory, HubReleaseGroups …), and `ModeHelper.Advance` runs only the current mode. `AnimalStorageHubMode.Advance` runs only while the Storage screen is open | offline (read) | `startscreenmodes.lua` 50–70; `gamehelpers.modehelper.lua` 145–170 |
| 2.37 | `GameScript.OnAdvance` is empty, and `BaseGame.Advance` calls `self:OnAdvance(nDeltaTime)` every frame, in the hub and in parks; the method is looked up by name on each call, so a patch to `GameScript.OnAdvance` reaches the running game. PZ2QoL already patches `Game.GameScript` (for shutdown), proven in game | offline (read); proven (S3: every frame on the intro, main menu, loading screen, hub screens and in a park, 59–85 a second) | `game.gamescript.lua` 130; `game.basegame.lua` 241–260 |
| 2.38 | The game database initialises once (`InitGameDatabase` returns if it has run) and nothing in game Lua re-initialises it; the whole game runs as one coroutine. So BEAST's registrations, patches and in-memory state survive every hub and park switch; only each world's managers are rebuilt | offline (read) | `game.basegame.lua` 375–381; no caller of `GameDatabase.ReInit` |
| 2.39 | No hook adds managers: an environment's managers come only from its prototype's `Managers` table, and the park lists `Managers.HeatMapManager` unconditionally. The one route left is inserting into that table before a park loads (inferred) | offline (read) | `environment.environment.lua` 224–324; `environments.darwinenvironment.lua` 40–54 |
| 2.40 | An environment builds each phase's call list the first time the phase runs and caches it; each entry captures the manager's function at that moment (`local fnPhase = tManager[_sPhase]`). A patch to a manager's per-frame function made after that never runs in that environment. The game-wide environment builds its lists before mods load | offline (read); proven (S3: a raw re-wrap of `HeatMapManager.Advance` made after the park's first frame ran 0 times in 4,405 park frames) | `environment.environment.lua` 118–131, 759–816; `docs/experiments/2026-12-01 S3 X8 X9 tick and hooks.md` 8 |
| 2.41 | The game calls pack hooks without `self` (`value[sMethod](...)`). A hook that returns `true` counts as "expensive"; after more than three, `CallOnContent` yields (or warns when not on a coroutine) | offline (read); proven (S2: `Setup` got 0 arguments, `AddBEASTMod` BEAST's function first) | `database.main.lua` 74–95 |
| 2.42 | Both game apps load six debug modules on every start, release builds included, before their debug-player check (`Frontend.js` 55, `HUDApp.js` 79, `DebugToolImports.js`); `RenderVisualiser.js` has one export and no other importer. Recorded because it was proposed as a way in (option E) and rejected | offline (read) | game UI |
| 2.43 | Every game page opens through the base class `ViewWrapper`: `Init` stores `sViewAddress` and calls `self:Load()`, and `Load` calls `api.ui2.ViewLoad(view, self.sViewAddress)`. Page controllers such as `HUDUI` subclass it without a `Load` of their own. Game Lua opens 14 page addresses: `Frontend`, `HUD`, `Widgets`, `WidgetLabels`, `HabitatWidgets`, `EcosystemZoneWidgets`, `AdvancedMoveWidgets`, `FilterNetworkWidgets`, `GlobeMarkers`, `ZooMarkers`, `LoadingScreen`, `Legal`, `Workshop`, `FrontierAccountSignUpFlow`. Corrected 2026-12-01: the game's classes copy a parent's functions into a subclass when the subclass is created (`common.object.lua` `_object_class`), so a patch to `ViewWrapper.Load` reaches only controllers created after it (2.52); the hub and park controllers load after mods start (2.45), so a hook installed at a mod's boot reaches them. S4 also saw `GlobeMarkers.html` open through it | offline (read; review by kitten); proven (S4: `Frontend.html` and `HUD.html` swapped through the hooked `Load`, two starts) | `ui2.viewwrapper.lua` 15–35, 99–105; `ui.controllers.hudui.lua` 12 |
| 2.44 | The game lists content packs in alphabetical order of pack name, mods among its own: S1 listed BEASTLab before Content0 and 18 `Content_Localised_*` packs; S2 listed AlphaTest, BEAST, BEASTLab, Content0, the localised packs, ZuluTest (23), the same on three starts. Packs' Lua starts and joins the hook list (2.35) in that order, so a mod's name decides whether it comes before or after the game's own packs and other mods; BEAST must not depend on it (4.1, 4.10) | proven (S1; S2, three starts) | `docs/experiments/2026-12-01 S1 lab panel.md` 8.3; `docs/experiments/2026-12-01 S2 X7 registration.md` 8.3 |
| 2.45 | When a mod pack's Lua first runs, `Environment.Environment` and `Game.GameScript` are already loaded; `GameHelpers.ModeHelper`, `UI.Controllers.FrontEndUI` and `UI.Controllers.HUDUI` load later through the global `require`, so a require hook installed at boot patches them (4.10) | proven (S1 2026-12-01) | as 2.44 |
| 2.46 | A module's file can run more than once during start-up. In S2 the lab's `beastlab.results.lua` ran a second time in every start, at a different moment (during another pack's overlay wait, or at the lab's own start), and each run began with empty file-level locals, losing what earlier reports had stored. The game's own `ReloadModule` shows it can re-run a file into the same module. Module tables keep their identity; locals do not. S4 counted it: the file ran 3 and 4 times per start, from its first `require` by AlphaTest (1.2 s) up to the lab's own start (1.8–1.9 s), never after; S3, where the lab started in the same frame as the first `require`, saw one run. Cause unknown. Leading guess, which these counts fit: the first load was ours, from another pack before the lab's own pack had started (AlphaTest's `tryrequire`), and a module loaded that early is loaded again up to its own pack's start. A control run, where no pack loads the lab's modules early, would test it. Working rule: another pack's module may run again until that pack's own Lua has started; the rule in 4.1 (state in one global table, boot once) costs little and holds whatever the cause | inferred (S2); counted (S4, two starts); the trigger is unknown, the leading guess is a guess | `docs/experiments/2026-12-01 S2 X7 registration.md` 8.5; `api.debug.lua` `API_ReloadModule` |
| 2.47 | The hub's page (the FrontEnd view) is built once per game run and kept while a park is open: a park visit and the exit back did not create it again | proven (S2, three starts) | `docs/experiments/2026-12-01 S2 X7 registration.md` 8.4c |
| 2.48 | A pack can `require` another pack's module before that pack's own Lua has started (all packs' Lua is loaded before any starts), but that module may run again until its own pack has started (2.46): mods use each other, and BEAST, only from `Setup` on (4.1) | proven (S3: the BEAST test pack, listed before the lab, loaded and used the lab's store before the lab's Lua started) | `docs/experiments/2026-12-01 S2 X7 registration.md` 8.4d |
| 2.49 | The tick (`GameScript.OnAdvance`) runs on every frame in every place, including the intro sequence and the loading screen, where no mode helper runs. Mode helpers don't advance exactly once per tick: none on the intro and loading screen, 2 per tick in a park (two helpers). On the main menu and hub screens the rate is not known: the S3 build's 1.2–1.3 per tick is inflated by how it labelled places (a tick with no advance fell into an unreported bucket, so no named place could show under 1.0), and its totals suggest about 0.85 a tick outside parks (rough). BEAST must not assume a mode, or a mode helper's advance, on any frame | proven (S3) for the tick everywhere, and for the intro, loading screen and park; the menu and hub rate is a labelling artefact (review 2026-12-02) | `docs/experiments/2026-12-01 S3 X8 X9 tick and hooks.md` 8.3 |
| 2.50 | Animal Trading & Storage opened from a park runs as the hub world (`startscreenglobe`, modes `HubAnimalMarket`, `HubAnimalStorage`, `HubReleaseGroups`, `HubTradeHistory`, `HubAnimalRewards`), and the park's managers don't advance meanwhile (`HeatMapManager.Advance` ran on park frames only). The current world (`api.world.GetCurrent`) tells hub from park | proven (S3) | `docs/experiments/2026-12-01 S3 X8 X9 tick and hooks.md` 8.3 |
| 2.51 | A hook added to a dispatcher that was installed when the module loaded, before a park's first frame, runs even when added after that frame (4,405 times in S3), because the park cached the dispatcher | proven (S3) | `docs/experiments/2026-12-01 S3 X8 X9 tick and hooks.md` 8.3 |
| 2.52 | Subclasses copy their parent's functions when they are created (`common.object.lua` `_object_class`: every field of the parent not set on the subclass is copied). A patch to a parent class's function reaches subclasses created after the patch only; a subclass created before keeps the old function | offline (read); for `ViewWrapper.Load` the first half proven (S4: controllers created after the hook were swapped), the second half offline (read, and `test_x3x4.lua early`: a controller created before BEAST boots keeps the game's page, and BEAST reports it) | `common.object.lua`; `docs/experiments/2026-12-01 S4 X3 X4 page swap and mod list.md` |
| 2.53 | Page timers barely run while the park page loads: BEAST's page script, asking every 250 ms, got 1 to 3 asks out in the 3.8–4.0 s from its start to the park page's ready callback; the hub page was ready 0.2 s after its scripts started. Page events from Lua are registered only at the ready callback, so asks before it go unanswered | proven (S4, two starts) | `docs/experiments/2026-12-01 S4 X3 X4 page swap and mod list.md` 8.3 |
| 2.54 | Game update 2026-12-02 (Steam build 26547737 to **27037565**, a content release): a new content pack, `Content1`, whose Lua only adds a fanfare-data module to the hook list from its `AddContentToCall`, as 4.1 has BEAST mods do. Of the files BEAST depends on (4.19), unchanged: `ui2.viewwrapper`, `database.main`, `database.gamedatabase`, `database.mainplayer`, `api.gamesave`, `game.basegame`, `environment.environment`, `gamehelpers.modehelper`, `common.object`, `Frontend.html`, `HUD.html`, `Frontend.js`. Changed: `ui.controllers.frontendui` and `ui.controllers.hudui` (new terrain types, `Fanfare_SetDataNews`), `game.gamescript` (Content1's UI overlays), `HUDApp.js`; a new module, `events.eventactionshowletterfanfare`, now loads `FrontEndUI` early in start-up (1.6–1.9 s). Afterwards the lab's main-menu panel stopped showing (its patch on `UI.Controllers.FrontEndUI` was applied but its `Init` wrapper never ran); the park panel still showed. Cause found (2.57): the game replaces `FrontEndUI`'s module table after that early load; the lab 0.3.2 re-applies its patch to the new table and the panel is back | offline (game source packs of both builds, compared; decompiled files differ in their header line, which holds the path); the lab's symptom proven (S5) | `docs/experiments/2026-12-01 S5 X11 profile storage.md` 8.4f |
| 2.55 | A Lua error raised at the top level of a pack's database module crashes the game at start-up: the game loads it on its start-up coroutine without catching errors (`BaseGame.lua:972`) and the crash reporter shows a fatal error (0xFDEAD). So BEAST's and every mod's database file must not raise outside a `pcall`, top-level locals included | proven (2026-12-02: lab 0.3.1, `attempt to call a nil value (global 'setmetatable')` at the file's top level) | crash dump 2026-12-02 11:04:41, kept in `C:\Users\Rowl\PZ2CrashDumps` |
| 2.56 | After `module(...)`, a module file's bare global names resolve in the module table, not `_G`: the game's own files copy every global they use into a local first (`local pairs = global.pairs`). A bare `setmetatable` after `module(...)` is nil. `_G` and `module` themselves are safe only in the file's main chunk before its `module(...)` call (inside any function they run after it). `tools/build_pack.py` refuses any other bare global, and `_G` or `module` after the call or inside a function (from the `luac -l` listing; it fails when `luac` is missing rather than skip the check); the offline tests' `module()` stand-in switches the file's globals the same way | proven (as 2.55); offline (game Lua read) | 2.55; the heads of `common.object.lua`, `ui2.viewwrapper.lua` |
| 2.57 | A game module loaded early in start-up can be loaded again later into a **new table**, which replaces the first in `package.loaded`: on build 27037565 `UI.Controllers.FrontEndUI` loaded at 1.6 s (through a new module, 2.54) and was replaced at 2.3 s; the main menu then used the new table, so a patch made to the first never ran. Patches (and BEAST's dispatchers, 4.10) must be checked after every `require` and sweep and put on a new table when one appears, as the lab does since 0.3.2 | proven (S6, 2026-12-02: `lab · repatch ui.controllers.frontendui`: re-applied at 2.3 s, the module's table replaced, table #2; main-menu panel back) | `docs/experiments/2026-12-02 S6 lab repatch.md` |

## 3. Options (decided: A)

| Option | How | For | Against |
|---|---|---|---|
| A. Loader mod (chosen) | A separate pack owns the page swaps and the game-code hooks; mods register | One owner of each shared hook; one place for the overlay shutdown fix; mods stay small. ACSE shows players accept a required shared mod | Players install one more mod |
| B. Embedded loader | Each mod carries the same loader code; the first to start owns the hooks | Nothing extra to install | Copies drift apart; the oldest copy decides; hard to debug |
| C. Replace single game files (rejected, owner 2026-12-01) | A mod's overlay ships a fixed copy of one game file | No page swap | Too easy to break: depends on which file the engine prefers on a clash (unknown), two mods can't fix one file, and a game update to that file breaks it silently. X5 dropped |
| D. Mod-owned pages (with A, not instead) | A mod opens its own separate page (`api.ui2.CreateView`, as PZ2QoL's probe page does) for a window of its own | Additive, like ACSE's own debug window: nobody else owns the page, no conflict | Can't change the game's screens; gets game data only through Lua; showing it on screen with mouse input is untested (X13) |
| E. Ride the game's debug-module loading (rejected, owner 2026-12-01; proposed by review) | BEAST ships a stub of an unused debug module (2.42) that also loads `beast.js`, so it runs inside every page that loads the game's entry script, page-swapping mods' pages included | No launcher swap; works beside PZ2QoL and PZ2Guardian | Easy to break: Frontier can drop, rename or gate debug loading in any update and BEAST would fail silently; depends on option C's unknown file precedence; one owner per file |

### 3.1. Ideas taken from ACSE

| ACSE | BEAST | Where |
|---|---|---|
| Mods define named functions; ACSE collects them from every mod with `CallOnContent` | Same: `AddBEASTMod` (pages, overlay), `AddBEASTHooks` (game code) | 4.1, 4.10 |
| One shared `require` hook applies every mod's patches once, when a game module loads | BEAST owns the patch points PZ2QoL and the kit wrap per mod (2.14, 2.16) | 4.10 |
| Manager injection points (`AddManagers`, `AddParkManagers`, `AddStartScreenManagers`) | One game-wide tick on an empty game function; an injected manager if needed (X8) | 4.11 |
| Version API (`api.acse.versionNumber`) and mods listed in the game's version string | `api.beast.version`; mods name a minimum version; a loaded-mods line | 4.6 |
| ACSEDebug: a separate pack with a debug window, shell commands and tweakables | BEAST Debug: a separate pack for us, never needed by players | 4.8 |
| One folder; a new version replaces the old; a player page "a mod asked you to install ACSE" | Same install rule and page | 4.9 |

3.2. Licence: ACSE is GPL-3.0. BEAST takes ideas only; no ACSE code is copied (BEAST is MIT).

3.3. If ACSE is released for Planet Zoo 2, BEAST's game-code layer (4B) should defer to it rather than compete; the page layer (4A) stays BEAST's.

### 3.4. Ideas taken from other games (section 9)

| Idea | Seen in | BEAST | Where |
|---|---|---|---|
| A manifest per mod: version, dependencies, optional and incompatible mods; load order follows dependencies | World of Warcraft `.toc`, Factorio `info.json`, Don't Starve `modinfo.lua` | `AddBEASTMod` carries `depends`, `optional`, `incompatible`; BEAST orders mods by them | 4.14 |
| Hooks add, never replace; each hook named, so it can be listed and removed | WoW `hooksecurefunc`, Garry's Mod `hook.Add(event, name, fn)`, Don't Starve post-init hooks, Payday 2 SuperBLT hooks | Every page and game-code hook is wrap-and-call-the-original, registered under the mod's name | 4.10, 4.14 |
| Mods talk through declared APIs, not each other's files | Factorio `remote.add_interface` / `remote.call` | GeneLens publishes its genetics maths as an API through BEAST; other mods call it | 4.15 |
| Settings declared by the mod; the game draws the settings page | Factorio mod settings, Don't Starve `configuration_options` | Mods declare options; BEAST draws one settings page and stores the values (4.12) | 4.16 |
| Saved data per mod, written by the platform | WoW `SavedVariables`, Factorio per-mod `storage` | Same: 4.12 | 4.12 |
| Additive own windows are safe; replacing game files conflicts | Civilization V/VI UI add-ins vs `ReplaceUIScript`; Garry's Mod and Flight Simulator file overrides | Option D allowed; options C and E rejected (7p) | 3, X5 |
| Communities settle on one shared loader | ACSE (Frontier games), HookUI (Cities: Skylines II), CQUI / EUI (Civilization) | BEAST's role | 1.3b |

## 4A. Design: pages

4.1. Registration (Lua), ACSE style. Each mod's LuaDatabase adds a small registration table to the game's list of modules to call (2.35):

```lua
local BEASTEntry = {                  -- only BEAST's names: never the whole LuaDatabase
    AddBEASTMod = function(fnAdd)
        fnAdd({
            name = "HistoryColorsFix",
            version = "0.1.0",
            needsBEAST = "0.1",
            overlay = "HistoryColorsFix/UI/HistoryColorsFixUI",
            hub = { css = { "css/mods/historycolorsfix" } },
        })
    end,
}

HistoryColorsFixLuaDatabase.AddContentToCall = function(t)
    table.insert(t, BEASTEntry)       -- without this the game never calls our hooks
end
```

Whatever goes into that list receives every hook name the game calls (2.28, about 30: `Init`, `Setup`, `SavePlayer` …), so a mod inserts a table holding only BEAST's names. A whole LuaDatabase that happened to define `Init` or `Setup` would be called by the game by surprise. BEAST reserves the names that start with `AddBEAST` and documents them.

BEAST adds its own module to the list the same way, and calls `Main.CallOnContent("AddBEASTMod", fnAdd)` from its `Setup` hook. The game runs `Setup` only after every pack has joined the list (2.35), so load order does not matter. Collecting earlier, inside BEAST's own `AddContentToCall`, would miss every pack that loads after BEAST. Hooks are called without `self` and should return nothing: a hook that returns `true` counts as expensive, and more than three make the game pause and spread the calls (2.41). Proven by X7 (S2): packs listed before and after BEAST both reached its `Setup`, on three starts. Because a module's file can run again during start-up (2.46), BEAST keeps its registry and state in one global table, not in file-level locals, and boots once (the lab does this since 0.2.1).

4.2. Overlays. BEAST loads and maps each registered overlay, probes it, and unmaps all of them at shutdown (2.6). A mod whose overlay fails is skipped and logged; the others still load.

4.3. Pages: the launcher swap. The game opens each page by loading a two-line launcher, `Frontend.html` (hub) or `HUD.html` (park): Coherent's support script and the game's entry script (`Frontend.js` or `HUDApp.js`). BEAST's Lua points the page at BEAST's own launcher instead: the same two script tags plus `beast.js`. BEAST hooks the base page loader, `ViewWrapper.Load`, through which every game page opens (2.43), not each page's controller, and keeps the pages it serves as data: a list of game launcher → BEAST launcher (v0: `Frontend.html`, `HUD.html`). A mod that needs another page (e.g. `Widgets.html` or `ZooMarkers.html`, the in-world labels) is then a list entry, not a BEAST code change. Nothing of Frontier's is copied, and it breaks on a game update only if Frontier renames an entry script (caught by 4.19). Proven by X3 (S4): the hook on `ViewWrapper.Load` swapped the hub and park launchers on both starts, and one page loaded the lab's panel and two mods' scripts. The hook must be in place before the controllers are created, because they copy `Load` (2.52).

4.4. `beast.js` gets the list from Lua (one event), then for each mod loads its stylesheets and `import()`s its script, each in its own try/catch and raced against a time limit (10 s in the test build): `try/catch` catches an import that fails, not one that never settles, and one stuck mod would otherwise stop every mod after it (found in review, 2026-12-02; the test build now does this, checked in a browser). Proven by X4 (S4): BEAST pushes the list from the page's ready callbacks, after calling each mod's `onPage(view, where)` (where a mod registers its own page events; the lab did); it arrived 0.2 s (hub) and 3.8–4.0 s (park) after `beast.js` started. Asks before the ready callbacks go unanswered (2.53), so the push is what counts; asking stays as a fallback. Order: BEAST's ready work runs **before** the game's own ready callback, because `ViewWrapper.Init` calls `Load` (where BEAST registers its `RunWhenReady`) before it adds the game's `fnOnReadyCallback`, and the callbacks run in the order added. So in `onPage` the game's page state is not set up yet (for the park, `OnHUDUIReady` has not run); a mod must not rely on it there. If a mod needs to run after the game, BEAST defers its call by one advance (decide in phase 1).

4.5. Mods that don't register are not supported (1.3b). BEAST keeps no list of other mods' pages, imports no unregistered scripts, and never fakes a page address. When it finds that another mod has already swapped one of its pages, it logs the conflict and shows one line on screen naming that mod and saying BEAST mods are off on that page; which page then shows depends on load order, as between any two page-swapping mods. Our own mods require BEAST and carry no page swap of their own.

4.6. Versions and diagnostics.
- `api.beast.version`. A mod that needs a newer BEAST is skipped, with the reason in the log and on screen.
- A loaded-mods line, e.g. "BEAST 0.1: GeneLens 0.1, HistoryColorsFix 0.1", in the hub (where: guess; the game's version-string spot is to find).
- The log lists each mod: loaded, skipped (why) or failed (error).

4.7. Shared page helpers, taken from PZ2QoL: the row-badge helpers (attach a mod's element to a game row so it survives the game's row recycling), the error banner, and the "field kit" stylesheet, so several mods can badge the same rows and look alike.

4.8. BEAST Debug. A separate pack, installed only while developing: the kit's checkpoint log (`dbg\trace.log`), the full pack list from `GetLoadedContentPackDebugNames` (2.13), the script profiler, and later a small in-game panel. Players never need it. The profiler must not depend on the native tracer DLLs (2.26): installing BEAST Debug alone turns it on, on any PC, with no compiler needed.

4.9. Install rule (readme and Nexus page). One `BEAST` folder in `ovldata`; a newer BEAST replaces the old one; never two copies. Mods say "needs BEAST 0.1 or newer".

4.9a. Mod-owned pages (option D, owner 2026-12-01: "mods totally should be able to add their own pages"). A mod declares a page in `AddBEASTMod` (`pages = { { name = "SpeciesBoard", html = "…" } }`); BEAST creates the view, loads the shared helpers and the page's script into it, shows and hides it, and passes it the mod's Lua data. For windows that don't need to change the game's screens: boards, planners, the BEAST Debug window. Showing a page over the game and giving it mouse input is X13.

## 4B. Design: game code

4.10. Patch hook. A mod defines `AddBEASTHooks(fnAdd)` and adds `{ module = "Managers.ParkLoadSaveManager", patch = fn }`. BEAST alone wraps `require`, `tryrequire`, `Environment._LoadManagerModule` and `ModeHelper.SetModes` (2.16), applies every mod's patches once when the module loads, each in its own `pcall`, and logs which mod patched what. Two mods patching the same function are chained in a stated order: declared dependencies first (4.14), then a declared priority, then the mod's name; never registration order, which follows the engine's pack order (2.35). A patch reaches only modules and environments loaded after BEAST boots: an environment caches its per-frame functions as fixed references the first time it runs (2.40), so a later patch never runs there. Proven by X8 and X9 (S3): BEAST installs each dispatcher when the module loads (require, or the environment's manager load), before any environment caches the function; hooks added later join that dispatcher and run (2.51), while a raw re-wrap after a park's first frame never runs (2.40). Hooks ran in the stated order; one that threw on every call was switched off after 3 errors while the other mod's hooks and ticks and the game carried on. A dispatcher can also be lost after it went in: the game can replace a module's table (2.57), or a function on it. So BEAST keeps a list of what it hooked and, after every `require` and `tryrequire` (whichever module), each environment manager load and around `ModeHelper.SetModes`, checks each hooked module and puts its dispatcher back where it is missing, logging why (the lab's rule since 0.3.2, proven on build 27037565). **Missing** means, per table and function (BEAST remembers the original it wrapped and its own dispatcher): the table is new; or the function is back to that original (the dispatcher was dropped); or the module's file ran again into the same table, seen because the table's other functions are new too. A function wrapped over by another mod (only it changed) is reported once and never wrapped again: two mods that each re-wrap whatever is on top would wrap each other without end, every call paying for every layer, and the chaining order above would be lost (review of 2026-12-02; the lab 0.3.3 does this, tested offline).

4.10a. Errors at run time. Applying a patch safely is not enough: a patched game function that throws every frame would stop the game for every mod, and BEAST patches central functions. So BEAST's wrapper runs each mod's code in its own `pcall` on every call; on an error it skips that mod's code for this call and carries on to the game's original. The original is called outside any `pcall`, so the game's own errors behave exactly as without mods (PZ2QoL's profiler follows the same rule). After a few errors (e.g. 3) BEAST switches that mod's patch off for the session and reports it, as it does for ticks (4.11).

4.11. Ticks. Mods ask BEAST for a tick instead of wrapping game functions:
- **one game-wide tick:** BEAST patches the empty `GameScript.OnAdvance` (2.37), which the game's main loop calls every frame in the hub and in parks and looks up by name, so the patch reaches the running game. BEAST calls each mod's tick with where the player is (hub or park). Nothing of the game's runs in that function, so the patch can't disturb it; Proven by X8 (S3): every frame in every place, intro and loading screen included (2.49). BEAST tells hub from park by the current world (`startscreenglobe` for the main menu and hub screens, also when opened from a park, 2.50), not by mode helpers.
- not usable: the empty `NextWorldDataManager.Advance` (2.32): the game-wide environment caches its per-frame list before mods load, so a patch to it never runs (2.40);
- not used: `AnimalStorageHubMode.Advance` runs only on the Storage screen (2.36), so hub mods would go silent on every other hub screen; `HeatMapManager.Advance` does real work and runs in parks only (2.18);
- BEAST's own tick code runs inside one `pcall` as well as each mod's: the game calls `OnAdvance` unguarded (2.37), so an error in BEAST's own code there would break the game's frame, not just BEAST;
- each tick is timed. Lua can't interrupt a running call, so budgets are cooperative: mods spread their own work over ticks, and a mod that keeps overrunning or failing is switched off and reported.

4.11a. Game hooks first. Where the game already calls a named hook on every pack (2.28), BEAST uses it rather than a patch: `SavePlayer` / `LoadPlayer` for storage (4.12), `Setup` / `Shutdown` for lifecycle (4.13). Patches (4.10) are for what the game offers no hook for. All of these need BEAST's module in the game's list (2.35, 4.1).

4.12. Save storage. The player profile save is the only proven store (2.19, 2.21); BEAST makes it safe to share and harder to fill.
- a. **One BEAST area, a slot per mod:** `tData.BEAST.<mod>`, with a separate area per zoo where a mod needs one (zoo key as in PZ2QoL: planet hub and zoo GUIDs, or the park name). Mods never touch the game's own keys or each other's slots. No mod data goes into park or online saves. **Why `tData` and not BEAST's own `saver` key (2.29):** `tData` round-trips whole, so the data survives when BEAST is removed (for troubleshooting, say) and comes back with it; a `saver.BEAST` key would vanish at the first save without BEAST, taking every mod's data with it.
- b. **Budgets per mod,** declared at registration and enforced by BEAST, so one mod's history can't push out another's settings (2.23). The total stays well under the limit found by X11. X11 (S5): the profile holds at least 1 MB of mod text, read back exactly. Budgets are stated in uncompressed characters, the size Lua sees and a mod controls; on disk that costs at most about 0.83 byte a character (S5's random text, the worst case for printable text, 2.24).
- c. **Integrity check, not two copies.** The A/B copies first proposed here can't help: Lua never writes the file, one engine save writes the whole profile, so a damaged file loses both copies together, and the game then recreates the store empty (2.31). Each slot carries a data version and a checksum, only to catch BEAST's own bugs (a half-done migration, a mod writing garbage); a bad slot is set aside and reported, not loaded. The real backup is copying the data out (h). Rule: update a mod's slot in one Lua call and never yield partway through a multi-part write, so a save can never catch it half-done.
- d. **Save on change; the game merges.** A change updates the mod's slot in memory at once and BEAST calls `RequestSaveMainPlayer`. The game merges requests itself: one save at a time, and everything asked for during a save becomes one follow-up save (2.30). BEAST also implements the `SavePlayer` hook (2.28): the game calls it right before every profile save, and BEAST copies each mod's in-memory data into `tData.BEAST` there, so the profile always holds the latest data and BEAST needs no save timing of its own. A debounce or tick check is added only if X18 shows that a burst (an Auto mode run) still costs many saves; each save rewrites the whole file and Steam Cloud uploads it again. (PZ2QoL instead checks on the park tick only, so changes made in the hub wait until the next park.)
- e. **Compression: only if X11 finds a tight limit on the text itself.** X11 (S5) found none up to 1 MB in 4,000-character parts: no compression. The game already compresses the player file (2.24), so compressing our text first saves nothing on disk and may even grow the file (compressed text written as printable ASCII squeezes badly a second time). It would only help if the limit is on the uncompressed text, e.g. a cap on one string's length. Otherwise BEAST stores plain text and relies on budgets (b).
- f. **Versioned data:** each mod states a data version and a migration, so an update converts old data instead of losing it.
- g. **Two tiers for history:** the save keeps a trimmed history within budget; the full session history can be copied out.
- h. **Copy and paste: the only real backup (2.31).** "Copy my mod data" puts a mod's (or all of BEAST's) data on the clipboard; pasting it into a box restores it. For backups, moving between PCs without Steam Cloud, and reading in Helix. Worth the effort: a damaged profile file takes every mod's data with it.
- i. **Store only choices:** settings, assignments, pins and short logs. Anything the game can give again (Kin data, genes, lineage) is recomputed, not stored.
- j. **Removal:** a mod's slot stays when the mod is removed and the game never reads it; BEAST offers "Forget this mod's data".
- k. **Files instead, if X10 works:** each mod gets its own file in the save folder and stays out of the player profile.

4.13. Game-world events BEAST passes on, so mods need not patch for them: park opened and closed, hub opened and closed, game shutting down. Taken from the game's own pack hooks (`Setup`, `Shutdown`, 2.28) where they fit, and from patches only where they don't. Park open and close: the world's `Load` / `Unload` (`Start` / `Stop`), to check. How to tell the hub has opened is open; the `OnAdvance` tick plus a check of the current world is one way.

## 4C. Design: mods working together

4.14. Manifest. `AddBEASTMod` also carries `depends` (with minimum versions), `optional` and `incompatible`. BEAST loads mods in dependency order, skips a mod whose dependency is missing or too old, and refuses to load two incompatible mods, saying why: the mod that declares the incompatibility is the one not loaded, and one line on screen names both mods.

4.15. APIs between mods. A mod publishes functions under its name (`beast.provide("GeneLens", api)`); another calls `beast.use("GeneLens")`, available only if GeneLens declared it and loaded. The shared genetics maths (8.1) lives in GeneLens and is reached this way, never by importing GeneLens's files. There are two registries: one on the page (JS), where the genetics maths lives today, and one in Lua for Lua-side callers; a mod provides on either side or both.

4.16. Declared settings. A mod lists its options (name, type, default, range, help text); BEAST draws one settings page for all mods and stores the values (4.12). No mod builds its own settings form.

4.17. Data and speed. BEAST owns the data mods share, so the game is asked once, not once per mod:
- a **shared data layer** per page: animals on screen (from the page's DataStore) and animals off screen (from Lua), cached, with change notices; mods subscribe instead of re-reading on every redraw;
- Lua work runs in the tick with a time budget, spread over frames (as Kin's scan does);
- the Lua-to-page transfer uses the cheapest format X15 finds (JSON text today; Lua tables may avoid the 7.5 ms encode spike, 5.4);
- no mod work in the game's row redraw beyond attaching its element (4.7); targets in 5.4.

4.18. BEAST-wide fail-safe. Every mod depends on BEAST, so one break after a game update would take out every mod at once. If BEAST's start-up or its checks fail, BEAST leaves the game's own launchers in place (the vanilla `sViewAddress`), switches its mods off and shows one banner. The game must always work with BEAST broken. Its database file's top level must never raise: an error there crashes the game at start-up, before any fail-safe can act (2.55); every global it uses is a local taken before `module(...)` (2.56).

4.19. Game-update check. The export tool's `MANIFEST.json` holds a sha1 per file (BEAST `tools/export_game_source.py`). After each game update BEAST's maintainer makes a new pack and compares the two manifests over the files BEAST depends on: the two launchers and entry scripts, and every Lua module BEAST patches or hooks. A change there means re-testing before players update. Phase 1. First real use 2026-12-02 (2.54): the comparison has to ignore each decompiled file's header line, which names the source path with the build.

## 5. Experiments before building

| # | Question | How | Pass |
|---|---|---|---|
| X1 | Can two mod overlays be mapped at once? | Two dummy packs, each with one file; both probed | Both files serve |
| X2 | In what order do packs' Lua files start? Is it stable? | Each dummy pack logs a checkpoint | Order logged over 3 starts |
| X3 | Does the launcher swap work, and can one page load two mods' scripts with `import()`? | BEAST's hook on `ViewWrapper.Load` (2.43) swaps the hub and park launchers; BEAST page plus two dummy scripts that each mark the page | The hook fires for both pages; both marks present |
| X4 | Does the mod list reach the page before it is needed? | Lua to JS event at the view's ready callback | List received on every start |
| X5 | Dropped (owner 2026-12-01): file replacement (options C and E) is too easy to break | — | — |
| X6 | Exit to menu and quit with two mapped mod overlays | Both dummy packs installed | No crash over 3 exits |
| X7 | Does registration work as 4.1 describes? Answered offline (2.35); confirm in game | Two dummy packs each insert themselves in `AddContentToCall` and define `AddBEASTMod`; BEAST collects in `Setup`; packs named to load both before and after BEAST | Both registrations arrive on every start, whatever the load order |
| X8 | Does the tick work? (a) Is the patched `GameScript.OnAdvance` called every frame on the globe, on every hub screen (Market, Storage, History, Rewards) and in a park (2.37)? (b) Does a patch made before an environment's first frame run, and one made after it not (2.40)? (c) Only if (a) fails or a mod needs a real manager: can a manager be added through the environment prototype (2.39)? | A dummy pack counts calls per second in each place, and patches a test manager before and after a park's first frame | (a) and (b) as expected |
| X9 | Two dummy mods patch the same game function and both tick; one of them throws | Both register `AddBEASTHooks` and a tick; one patch raises an error on every call | Both patches run in the stated order; both ticks run; the throwing patch is switched off after 3 errors and reported, the other mod and the game carry on (4.10a) |
| X10 | Can a mod write a file through the untried writable game paths (`/usr/save/<id>/`, `/usr/data/Config_Local/`, `/usr/docs/`)? Low odds: the same call failed everywhere else (2.21), and no game Lua uses these paths (2.34). Run last | A dummy pack writes a small file to each and reads it back; look for it on disk | A file appears and reads back after a restart |
| X11 | How much mod text can the player profile hold? | Back up `Saves\player` first. A dummy pack writes 64 KB, then 256 KB, then 1 MB under its own key; restart after each and read back; then remove the key. Then the removal check (4.12a, 4.12j): remove BEAST, let the game save the profile, reinstall BEAST | Reads back exactly; the game loads the profile normally; file size and load time noted; every mod's data is still there after the removal and reinstall |
| X13 | Can a mod's own page show over the game and take mouse input (option D)? | A dummy pack creates a view with a button and a text box, in the hub and in a park | It shows above the game's UI, clicks and typing reach it, and the game's own input works when it is hidden |
| X14 | Is it faster to read data from the screen (DataStore) or from Lua? | A dummy mod reads the same fields for 50, 250 and 1,000 animals both ways (Storage rows; park Animals list), 20 times each | Median and worst time to the data, and the longest frame during the read, for each way and size |
| X15 | Which Lua-to-page format is cheapest? | The same payload (10 KB, 100 KB, 1 MB) sent as one JSON string, as 12 KB JSON chunks (PZ2QoL today) and as a Lua table through `TriggerEventAtNextAdvance` (the game itself sends tables this way; pz2-modding `lua-runtime.md`) | Lua encode time, page receive time and the longest frame, per format and size |
| X16 | What does a page refresh cost with mods on it? | Open Storage with 250 animals, switch tabs, sort, scroll, page the Market; vanilla, then PZ2QoL, then BEAST with GeneLens badges | The longest gap between page frames and the count of frames over 33 ms, per action and setup |
| X17 | Where does PZ2QoL spend its time today around refreshes? (baseline) | Needs a profiler build first (5.5). Then PZ2QoL's own script profiler (clock button or Ctrl+Shift+P) in Halcyon Kalahari Cradle #2 (the owner's slowest zoo), through the runs in 5.5 | Its top rows and spikes, written here; the starting point for 5.4 |
| X18 | How many profile saves does a burst cost when the game merges requests (2.30)? | A dummy pack calls `RequestSaveMainPlayer` (a) 50 times in one frame, (b) once a frame for 10 s, (c) once per move through a simulated Auto mode run; count the writes of `Saves\player` (its modified time and Steam's cloud list) | Saves per case written here; decides whether 4.12d needs a debounce |

5.1. Installs only with the owner's approval, game closed, after backing up the mods already in `ovldata` (AGENTS.md 2.1). Every page-swapping mod out for each test session: PZ2QoL (1.6) and PZ2Guardian (it takes the park HUD, 2.25); except X16's PZ2QoL run and X17, which need it in (X17 with the profiler build, 5.5).

5.2. X1, X2, X7, X8, X9 and X18 can share the same two dummy packs and one install; so can X13–X15.

5.3. X11 writes to the owner's real player profile. Before it: a copy of `Saves\player` kept outside the Saves folder, and the owner's approval for the test and for restoring the copy if anything looks wrong. Stop at the first size that fails.

5.4. Performance targets for BEAST and its mods (to confirm after X14–X17). Known today (proven 2026-10-19, large Franchise zoo): a frame takes 23.4 ms, 89% of it the game's native work; all game Lua 2.4 ms; PZ2QoL's Lua 0.16 ms a frame; rare spikes from PZ2QoL: Kin encode 7.5 ms, a Kin chunk on the page 6 ms; the game's list redraws can't be timed from inside, only as gaps between page frames.
- a. In steady play, BEAST plus all its mods add under 0.5 ms a frame.
- b. No single frame gets more than 5 ms of mod work (spread work over frames instead).
- c. A page refresh with mods takes no more than 10% longer than vanilla (X16).
- d. Data a screen already shows is read from the screen; Lua is used for what the screen doesn't have, unless X14 shows otherwise.

5.5. X17 procedure (deferred by the owner, 2026-12-01).
- a. **Profiler build first** (2.26): add a `--profiler` option to `tools/build_pz2qol.py` that turns on the profiler alone (Lua init, clock button, Ctrl+Shift+P) without the tracer DLLs; build it from the installed code (a2f0f56); install with the owner's OK, game closed, current build backed up. It stays off until Start, so it can stay installed. Without the debug log, "Log snapshot" shows its lines in the panel; results are screenshots.
- b. **Setup:** Halcyon Kalahari Cradle #2, a minute or two after loading; profiler with Deep off, Window 300 frames, the All tab; Start.
- c. **Runs,** each after Reset, with a screenshot of the panel about 5 s after the action and of the "Log snapshot" lines:

| Run | Where | Action |
|---|---|---|
| A | Park | Idle 30 s at normal speed (baseline) |
| B | Park | Zoo management → Animals: open, scroll, sort; open one habitat's info panel |
| C | Park | Species board or Breeding window for a big species (Thomson's gazelles) |
| D | Hub | Animal Trading & Storage → Storage: open, sort a column, scroll |
| E | Hub | Switch tabs: Trading → Storage → History |
| F | Hub | Trading: page through the Market |
| G | Anywhere | Whatever feels most sluggish to the owner |

- d. **Read:** frame time, fps and worst frame; the Lua / page / rest split; the rows with the highest Max ms. The game's own list redraws show only as a large "rest" or a bad worst frame right after an action.
- e. **Note:** PZ2Guardian owns the park HUD and loads PZ2QoL into it (2.27), so the park runs measure PZ2QoL as Guardian hosts it; record whether Guardian was installed.

5.6. Order (after the owner's reviewers):

| Order | Tests | Why |
|---|---|---|
| 1 | X7 with X2, X1 and X6 (one install of two dummy packs) | Registration, pack order, overlays and a clean exit: everything else rests on them |
| 2 | X8 and X9 | The tick, patch timing and error handling (4.10a, 4.11) |
| 3 | X3 and X4 | The launcher swap and the mod list reaching the page |
| 4 | X11, then X13 | Storage size, mod-owned pages |
| 5 | X18 | Whether 4.12d needs a debounce |
| 6 | X14–X17 | Speed (X17 needs the profiler build, 5.5) |
| last | X10 | Low odds (2.34) |

5.7. Results so far:

| Test | Session | Result |
|---|---|---|
| X1 | S2 | Pass: three mod overlays mapped at once, each serving its page |
| X2 | S2 | Pass: the pack list is alphabetical and the same on three starts, and Lua starts follow it (2.44); AlphaTest's first place inferred in S2 (its line was lost), seen in S4 |
| X6 | S2 | Pass: three clean exits after leaving a park, with three mod overlays' unmap hooks installed (the unmap itself runs after Copy and can't be seen) |
| X7 | S2 | Pass: registration as 4.1 says, whatever the load order (2.35, 2.41) |
| X8 (a) | S3 | Pass: the tick runs every frame everywhere (2.37, 2.49) |
| X8 (b) | S3 | Pass: a raw patch after a park's first frame never runs (2.40); a hook joined to an early dispatcher does (2.51). X8 (c) not needed |
| X9 | S3 | Pass: stated order; the throwing hook off after 3 errors; the other mod, both ticks and the game carried on (4.10a) |
| X3 | S4 | Pass: launcher swap on `ViewWrapper.Load` for the hub and park; one page loaded three mods' scripts (4.3, 2.43, 2.52) |
| X4 | S4 | Pass: the list reached both pages at their ready callbacks, by push (4.4, 2.53) |
| X11 | S5 | Pass: 64 KB, 256 KB and 1 MB under `tData.BEAST` read back exactly after restarts (one across a game update); data outlived a start without its pack (2.24, 2.29, 4.12) |

Session runbooks and results: `docs/experiments/`.

## 6. Phases

| Phase | Output | Done when |
|---|---|---|
| 0 | Experiments X1–X4, X6–X11 and X13–X18, in the order of 5.6 (X17 needs a profiler build first, 5.5a) | Results written here; 5.4 targets confirmed |
| 1 | BEAST v0: pages (4A), versions, BEAST Debug, the fail-safe (4.18) and the update check (4.19); HistoryColorsFix | Both load beside a dummy third mod |
| 2 | BEAST game layer (4B): patch hook, ticks, save storage, world events; GeneLens step 1 (gene badges on Trading and Storage rows) | Two dummy mods share a patched function and a tick; badges show beside HistoryColorsFix |
| 3 | First game-logic mod: the zoo helpers (Autosave, stuck aquarium animals, crash guard; section 8) | Works with PZ2QoL removed; its PZ2QoL features switched off |
| 4 | Market mod, then the breeding mod (Kin, Species board, Auto mode); PZ2QoL and PZ2Guardian retired when the breeding mod works | Owner's daily play runs without PZ2QoL and without PZ2Guardian |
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
| k | Mod-owned pages (option D, 4.9a, X13) | Yes, owner 2026-12-01 |
| l | Performance tests and targets (4.17, X14–X17, 5.4) | Asked for by the owner 2026-12-01; targets to confirm after the tests |
| m | Review corrections (2.28–2.34): use the game's own pack hooks, one game-wide tick, keep data in `tData`, drop the A/B copies, let the game merge saves | Owner 2026-12-01: fold them in; open points tested by X8 and X18 |
| n | Review defects B1–B3 (2.35–2.37): mods insert themselves in `AddContentToCall` and BEAST collects in `Setup`; the tick is `GameScript.OnAdvance`; patches are wrapped against run-time errors | Owner 2026-12-01: fold them in; confirmed by X7–X9 |
| o | Lilith's review, the rest (2.38–2.42): patch order and timing, cooperative budgets, call conventions, on-screen conflict line, incompatibility rule, both-sided APIs, fail-safe, update check, test order | Owner 2026-12-01: fold it in |
| q | Kitten's review: base page hook (2.43, 4.3, X3), PZ2Guardian leaves with PZ2QoL (1.6, phase 4), BEAST's own tick guarded (4.11), one-call slot updates and the removal check (4.12c, X11), a small registration table (4.1) | Owner 2026-12-01: fold in. Skipped for now: the game's shared Lua function table (`AddDatabaseFunctions`, for 4.15's Lua side in phase 4), scheduling 4C, re-init guards. Not adopted: a tick through injected managers (the `OnAdvance` tick is simpler; X8(c) keeps the route) and BEAST's own `saver` key (it would vanish without BEAST, 2.29) |
| p | Ways in that replace game files: option C (any game file) and option E (the debug-module seam) | Rejected, owner 2026-12-01: too easy to break; X5 dropped. The launcher swap (4.3) stays |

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

## 9. How other games load many mods

9.1. Bottom line: games with a Lua (or web) front end that handle many mods well all give mods one shared, additive way in: a manifest, named hooks that wrap rather than replace, an API between mods, and saved data per mod. Where mods instead replace the game's files, they fight over load order. Where the game gave no shared way in, the community built one loader and settled on it. BEAST is that loader for Planet Zoo 2 (3.4).

| Game | Front end | How mods share it | Lesson for BEAST | Source |
|---|---|---|---|---|
| World of Warcraft | Lua + XML, built-in add-on loader | A `.toc` manifest per add-on (dependencies, optional dependencies, saved variables); `hooksecurefunc` post-hooks that never replace the game's function; events per frame; shared libraries through LibStub (versioned; the newest copy wins); per-add-on saved variables written by the game | Manifest, additive hooks, saved data per mod; versioned shared code | known (not re-checked) |
| Factorio | Lua, built-in mod manager | `info.json` with versioned, optional and incompatible dependencies; load stages (`data`, `data-updates`, `data-final-fixes`); each mod in its own Lua state at run time; mods talk through `remote.add_interface` / `remote.call`; per-mod settings and saved storage | Dependencies and incompatibilities; APIs between mods; declared settings | known (not re-checked) |
| Garry's Mod | Lua | `hook.Add(event, uniqueName, fn)`: many named listeners per event; add-ons mounted over one file system, where the same path means one wins | Named, removable hooks; file overrides conflict | known (not re-checked) |
| Don't Starve Together | Lua | `modinfo.lua` with configuration options the game draws; `modmain.lua`; `AddClassPostConstruct`, `AddPrefabPostInit` post-init hooks; a load priority | Post-init hooks on named classes; declared settings | known (not re-checked) |
| Noita | Lua | `ModLuaFileAppend(gameFile, modFile)` appends mod code to a game script, so many mods extend one file; `ModTextFileSetContent` replaces a file and conflicts | Appending to the game's code is the additive form of a file swap, as BEAST appends scripts to a page | known (not re-checked) |
| Payday 2 (SuperBLT) | Lua, loader injected by a DLL | `mod.txt` maps a game script to a mod script that runs after it loads; shared menus and key bindings | Hooks keyed by game script name = `AddBEASTHooks` | known (not re-checked) |
| Civilization V / VI | Lua + XML UI "contexts" | Mods add their own UI contexts (safe) or replace a game UI file (`ReplaceUIScript`), and two replacements conflict; big UI mods (EUI, CQUI) became platforms others integrate with | Our exact problem; own windows are safe, replacements fight, one integration mod wins | known (not re-checked) |
| Cities: Skylines II | Coherent web UI, as PZ2 | Before official tools, the community loader **HookUI** took over the UI folder and let mods register UI components; players asked for "a single interface extensibility project" | The closest match: BEAST is PZ2's HookUI | web, 2026-12-01: thunderstore.io/c/cities-skylines-ii/p/Cities2Modding/HookUI; forum.paradoxplaza.com thread 847226 |
| Microsoft Flight Simulator | Coherent web UI for panels | Packages mounted over a virtual file system; the same path means the last mounted package wins, ordered by an order hint and then alphabetically; players reorder by hand | File overlays (option C) end in load-order fights | web, 2026-12-01: docs.flightsimulator.com "Virtual File System Information" |
| Planet Zoo, Planet Coaster, Jurassic World Evolution | Lua; Flash UI | ACSE (3.1, 2.11–2.12) | Named registration functions; one shared patch hook | web, 2026-12-01: github.com/OpenNaja/ACSE |

9.2. "Known" rows are from general knowledge of those games' public modding documentation, not re-checked for this spec; check before relying on a detail.
