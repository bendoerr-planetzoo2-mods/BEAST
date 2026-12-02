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

3.1. BEAST: its dispatchers must be re-checked the same way (spec 4.10, 2.57).

3.2. PZ2QoL (installed for daily play) patches each module once by name, as the lab did, so its main-menu features (Trading and Storage tools) are probably missing on build 27037565 for the same reason. Not checked; a fix belongs in the PZ2QoL fork.
