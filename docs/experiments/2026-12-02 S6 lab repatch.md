# Session S6: the lab's main-menu panel after the game update (2026-12-02)

Status: done 2026-12-02. Not a phase 0 experiment: a check of the lab's fix for the update of 2026-12-02 (spec 2.54), which found the cause (spec 2.57).

## 1. Bottom line

1.1. On game build 27037565 the lab's main-menu panel stopped showing (S5 starts 2 to 6). Cause, proven: the game loads `UI.Controllers.FrontEndUI` early in start-up and then replaces its module table; the main menu uses the new table, so the lab's patch on the first never ran.

1.2. Lab 0.3.2 checks its patches after every `require` and sweep and re-applies them to a new table. In game: the patch re-applied at 2.3 s ("the module's table was replaced, table #2") and the panel came back on the main menu.

1.3. The first attempt, lab 0.3.1, crashed the game at start-up: a bare global (`setmetatable`) at the top of its database file is nil in the game (spec 2.55, 2.56). The builder and the offline tests now catch that.

## 2. Runs

| Run | Lab | Result |
|---|---|---|
| 1 (11:04) | 0.3.1 (`ad06636`) | Crash at start-up: `BEASTLabLuaDatabase.lua:111: attempt to call a nil value (global 'setmetatable')`, fatal 0xFDEAD. Dump kept: `C:\Users\Rowl\PZ2CrashDumps\2026-12-02_110441_lab031_73e8ac90.dmp`. Lab removed at once; profile unchanged (sha256 equal to `saves-backup\player-S6`) |
| 2 (to 11:10:33) | 0.3.2 (`3ee5755`; `Main.ovl` from the build at `34fa8e9`) | Clean start and exit. `patch ui.controllers.frontendui` applied at 1.6 s (require); `repatch ui.controllers.frontendui` at 2.3 s: re-applied, the module's table replaced (table #2); `hub page` ok at 2.9 s; `panel (hub)` ok |

2.1. Before both runs: PZ2QoL and PZ2Guardian out (equal to the S1 backups), `Saves\player` copied to `saves-backup\player-S6`. After: lab removed; PZ2QoL and PZ2Guardian copied back, sha256 equal.

## 3. What follows

3.1. BEAST: its dispatchers must be re-checked the same way (spec 4.10, 2.57), with "missing" defined as in 4.10: a new table, the original back, or the module's file run again into the same table; never a function another mod wrapped over (4.).

3.2. PZ2QoL (installed for daily play) patches each module once by name, as the lab did, so its main-menu features (Trading and Storage tools) are probably missing on build 27037565 for the same reason. Not checked; a fix belongs in the PZ2QoL fork, with 4.10's definition of "missing": PZ2QoL and the lab, or PZ2QoL and BEAST, each re-wrapping whatever is on top would wrap each other without end.

## 4. Changed after the session (review of 2026-12-02)

4.1. S6 ran 0.3.2 (`3ee5755`). The lab is 0.3.3 since the review; checked by offline tests (and the panel in the browser harness), not run in game.

| What | 0.3.2 (S6) | 0.3.3 |
|---|---|---|
| When the lab wraps a patched function again | Whenever the function on the table isn't one of its wrappers | Only on a new table, when the original it wrapped is back, or when the module's file ran again into the same table (its other functions are new too). A function another mod wrapped over is reported once (`lab · left <module>`) and left alone. 0.3.2 would have climbed back over PZ2QoL's wrappers on every `require` (PZ2QoL wraps `FrontEndUI.Init` and three of the lab's other functions) and taken the page before it; S6 ran without PZ2QoL |
| A wrap that fails | Retried and reported on every `require`, counted as applied, with no function named | Reported once per table, not retried, not counted |
| `tools/build_pack.py` | `_G` and `module` allowed anywhere | Only before `module(...)` in the main chunk; the build fails if `luac` is missing |

4.2. `test_repatch.lua`: 13 checks, adding the re-run into the same table, another mod's wrapper over the lab's (left alone; the call chain stays other mod, lab, game, however many `require`s follow) and the original put back.

4.3. With the fixes of the earlier reviews merged in (lab 0.1.1 to 0.3.0.1): the `panel` line at the first answer, the check page stopped on timeout, ties in the queue, page-only de-dupe.
