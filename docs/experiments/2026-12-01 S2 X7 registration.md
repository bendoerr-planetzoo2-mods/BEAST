# Session S2: registration, pack order, two overlays, exits (X7, X2, X1, X6)

Status: done 2026-12-01: X7, X2, X1 and X6 passed (section 8). Spec order 5.6, step 1.

## 1. Bottom line

1.1. One install of four packs: the lab (BEASTLab 0.2.0), a BEAST test pack (`lab/x7/BEAST`: only BEAST's registration step, not BEAST), and two test mods, AlphaTest and ZuluTest. PZ2QoL and PZ2Guardian out, as in S1.

1.2. Three starts of the game. Each start: hub, a park, exit to the main menu, Copy results, paste, quit. About 15 minutes of the owner's time.

1.3. Answers:

| Test | Question (spec 5) | How S2 answers it |
|---|---|---|
| X7 | Does registration work as spec 4.1 says? | AlphaTest (listed before BEAST) and ZuluTest (listed after every pack) each put a small table in the game's hook list; the BEAST test pack collects `AddBEASTMod` in its `Setup` hook |
| X2 | In what order do packs' Lua files start; is it stable? | Each test pack reports its start number and list position; three starts |
| X1 | Can two mod overlays be mapped at once? | AlphaTest and ZuluTest each load, map and probe their own overlay, beside the lab's (three mod overlays) |
| X6 | Exit to the menu and quit with mod overlays mapped | Each start exits a park to the menu, then quits; every pack unmaps its overlay at shutdown |

1.4. Free extras: which hook names the game asks a pack's table for, and how often (spec 2.28 in game), and whether a pack can `require` another pack's Lua before that pack has started (spec 4.15; the test packs' "reaches the lab" line).

## 2. What is installed

| Pack | Name sorts | What it does |
|---|---|---|
| AlphaTest | before BEAST | X7 registration table; X1 overlay; X2 start report; X6 unmap |
| BEAST (X7 test build) | where BEAST will | Inserts its table; collects `AddBEASTMod` in `Setup`; records every hook name the game asks its table for (an `__index` that answers nil, so the game calls nothing extra) |
| BEASTLab 0.2.0 | after BEAST | Results panel (S1); now also takes reports queued by packs that start before it |
| ZuluTest | after every pack | Same code as AlphaTest |

2.1. Checked before install: each pack's Lua compiles and round-trips (`tools/build_pack.py`); `lab/tests/test_x7.lua` replays the game's start-up (packs in list order, the hook list, `Init`, `AddDatabaseFunctions`, `AddPlayerMethods`, `Setup`, profile load and saves, shutdown) with stand-ins: 27 checks, and 28 in its "queue" mode (31 and 32 after the 0.2.1 fix, 8.5); `lab/tests/test_lab.lua`: 30.

2.2. No pack writes to saves. Nothing is sent anywhere; Copy results uses the clipboard only when pressed.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game | `PlanetZoo2.exe` not running |
| 3.2 | Compare `ovldata\PZ2QoL` and `ovldata\PZ2Guardian` with the S1 backups (`removed-mods\PZ2QoL-a2f0f56-S1`, `...\PZ2Guardian-1.2.2-S1`) | sha256 equal (else back them up again first) |
| 3.3 | Delete both folders from `ovldata` | Only the game's own folders left |
| 3.4 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S2` | sha256 equal |
| 3.5 | Build and install the four packs (`tools/build_pack.py --install`, game closed) | Build checks pass; installed sha256 recorded in section 8 |

## 4. In game (owner), three times

| Step | Do | Expect |
|---|---|---|
| 4.1 | Launch; wait for the main menu (the globe with Resume, Career, Franchise, Sandbox) | The lab panel, with X1, X2 and X7 lines |
| 4.2 | Open a park (a small one loads faster); wait for it to load | The panel in the park |
| 4.3 | Exit the park (to the globe or the Franchise screen) | Back on the main menu's page |
| 4.4 | Press **Copy results**; paste into chat, saying which start (1, 2 or 3) | "Copied: …" |
| 4.5 | Quit the game from the menu | The game closes normally |

4.6. If the game crashes or hangs at any point: say when; leave any Frontier crash dialog open (the dump stays) and tell the agent.

4.7. The panel lists more than ten lines; Older and Newer page through them, and Copy results copies them all.

## 5. What to paste back

5.1. Three copied texts, one per start, each marked with its start number.

5.2. Anything odd: a screenshot; whether each quit was clean.

## 6. Pass

| Test | Pass (every start) |
|---|---|
| X7 | `X7 · registration` ok: "2 registered … AlphaTest, ZuluTest"; `X7 · Setup` ok, called with 0 arguments; `X7 · AddBEASTMod AlphaTest` and `… ZuluTest` ok |
| X2 | Start order and list positions the same on all three starts (expected: AlphaTest #1, BEAST #2, ZuluTest #3) |
| X1 | `X1 · overlay AlphaTest` and `X1 · overlay ZuluTest` ok, and `lab · overlay` ok |
| X6 | Three clean quits after an exit to the menu (agent checks the Steam log and crash folders) |

## 7. After the session (agent; game closed)

| Step | Do | Check |
|---|---|---|
| 7.1 | Delete `ovldata\BEASTLab`, `\BEAST`, `\AlphaTest`, `\ZuluTest` | Gone |
| 7.2 | Copy PZ2QoL and PZ2Guardian back from the S1 backups | sha256 equal |
| 7.3 | Check for crash dumps and the Steam log for the three runs | Three clean stops |
| 7.4 | Write the results in section 8; fold proven facts into the spec (2.28, 2.35, 2.44, X-results) | Done |

## 8. Results

8.1. Bottom line: X7, X2, X1 and X6 passed on all three starts. One lab bug found and fixed (8.5); it lost some early report lines, so two parts of the results are inferred, not seen: AlphaTest's Lua starting first (X2) and AlphaTest's unmap hook (X6). S4 saw both, with nothing lost (8.3).

8.2. Session (2026-12-01, game build 1.0.11.1047140, Steam build 26547737):

| Item | Result |
|---|---|
| Installed | From `phase0/x7` `a1f8c03`: BEASTLab 0.2.0, BEAST (X7 test build), AlphaTest, ZuluTest. sha256 (first 12): BEASTLab `Main.ovl` `97816f29e7cb`, `UI` `5c5fce4d85d1`; BEAST `Main.ovl` `e8f82a42bcf8`; AlphaTest `Main.ovl` `709c11dba019`, `UI` `b4fa2a7af1f3`; ZuluTest `Main.ovl` `c00f51bbca83`, `UI` `2052be21b5ef`. PZ2QoL and PZ2Guardian out (equal to the S1 backups) |
| Runs (Steam log) | 1: 19:32:42 to 19:37:19; 2: 19:37:30 to 19:38:44; 3: 19:39:43 to 19:41:38. Each one process added and removed, no crash reporter; no new crash dump |
| Restored | Four test packs removed; PZ2QoL and PZ2Guardian copied back, sha256 equal |

8.3. By test:

| Test | Start 1 | Start 2 | Start 3 | Result |
|---|---|---|---|---|
| X7 registration | ok: AlphaTest, ZuluTest | same | same | **Pass.** `Setup` called with 0 arguments; `AddBEASTMod` called without `self` (first argument BEAST's function); both packs collected whatever their order against BEAST. BEAST's table was entry 28 of the hook list, ZuluTest's entry 40, every start |
| X2 pack order | AlphaTest 1, BEAST 2, BEASTLab 3, Content0 4, 18 `Content_Localised_*`, ZuluTest 23 of 23 | same | same | **Pass: stable and alphabetical.** The pack list was the same on all three starts. Lua starts followed it: BEAST's second and ZuluTest's third were seen in starts 1 and 2, ZuluTest's third in start 3. AlphaTest's own "#1" line was lost in every start (8.5), so its first place is inferred here; S4 (lab 0.3.0, nothing lost) saw AlphaTest start first on both starts |
| X1 two overlays | AlphaTest, ZuluTest and the lab: mapped after 1 frame, page served after 18 | same | same | **Pass** (three mod overlays at once) |
| X6 exits | clean | clean | clean | **Pass** on its criterion: three clean quits, each after an exit from a park to the menu, with the unmap hooks installed. ZuluTest's hook line was seen every start; AlphaTest's was lost (8.5) and was seen in S4. The unmap itself can't be seen: it runs at shutdown, after the results are copied |

8.4. Extras:
- a. Hook names the game asked the BEAST test table for (spec 2.28), in order of first ask: `AddEntitlementUnlockData`, `AddEntitlementRewardItems`, `AddMarketingData`, `AddCareerData`, `AddClimateData`, `AddWeatherLookData`, `AddCommsData`, `AddUpdateFanfareData`, `AddGameModeData`, `AddGameDifficultyData`, `AddBiomeData`, `AddTerrainMaterialToIconData`, `AddParkSettingData`, `AddTutorialHelpComms`, `AddStaffSettingNames`, `AddButtonPromptData`, `AddGlobeAreaPinData` (once each, during the game's own modules' `Init`), then `Init`, `AddDatabaseFunctions`, `AddPlayerMethods`, `AddLevelTransitions` (2), `AddHeadlessLevelTransitions` (2), `Setup`, `AddBEASTMod` (BEAST's own call), `AddPlayer`, `LoadPlayer`, `SavePlayer`. 26 game hook names, plus BEAST's own `AddBEASTMod`. Not seen, because they come after Copy or never: `Shutdown` (at exit), `RemovePlayer` (when a player's data is removed: at exit, or before a player's table is loaded again) and `ShutdownForReInit` (only from `ReInit`, which no game Lua calls, spec 2.38); all three are in `database.gamedatabase.lua`.
- b. `SavePlayer` (a profile save) ran 5 times in start 1 (4.6 min), 2 in start 2 (1.2 min), 3 in start 3 (1.9 min); a save came with each exit from a park. Input for X18.
- c. The hub page was swapped once per start and kept through each park visit: the hub's view is not rebuilt when a park closes.
- d. A pack can `require` another pack's module before that pack's own Lua has started (inferred): in starts 1 and 2 BEAST, which started second, found `BEASTLab.Results` already loaded before the lab's Lua started, and only AlphaTest could have loaded it (its own line saying so was among those lost, 8.5).
- e. Start 3 has no `panel (park)` line: the park was left within a fraction of a second of its page being ready (the profile save of the exit came at 35.4 s, the page at 35.3 s), before the panel's 1.5 s start delay.

8.5. Lab bug: lost early lines. In every start some lines reported before the lab started were missing: AlphaTest's first four in starts 1 and 2; AlphaTest's and BEAST's in start 3. The surviving lines show when: during AlphaTest's overlay wait in starts 1 and 2, at the lab's own start in start 3. Cause (inferred): `beastlab.results.lua` ran a second time, and each run began an empty store in its local variables. The game can run a module's file again into the same module (its own `ReloadModule`, `api.debug.lua`, does exactly that); what triggered it here is not known. Leading guess (review of 2026-12-02): the first load was ours, AlphaTest's `tryrequire` from another pack before the lab's own pack had started, and a module loaded that early is loaded again up to its own pack's start; S4's count fits it (spec 2.46). Fix in BEASTLab 0.2.1: the store and the lab's state live in global tables; a second run keeps them, skips the boot, and is counted on the panel (`lab · results store`, `lab · database file`). Queued reports carry their time, so one that is not newer can't replace a stored line (a defence: a pack queues only when the lab's module can't be loaded; tested offline since the review, `test_lab.lua`, ties included). Offline tests replay both cases. Spec 2.46.
