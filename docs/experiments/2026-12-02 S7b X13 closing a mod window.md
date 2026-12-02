# Session S7b: closing a mod's window safely (X13, follow-up)

Status: run 2026-12-02 (owner's OK given), three starts. Closing a window during play works; a window still open at quit crashed the game in both remaining ways (section 8). Follows S7 (`2026-12-02 S7 X13 mod window.md`).

## 1. Bottom line

1.1. S7 showed a mod's own full-screen window works, but the game crashed at quit when the test pack destroyed its windows inside `OnPrepareToShutdown` (spec 2.62). Before BEAST can offer mod windows (4.9a), it needs a way to close one that never crashes the game. S7b tests two places to close a window:

| When | How WindowTest 0.2.0 closes it | Why this way |
|---|---|---|
| During play | Hide hides the window at once; 30 frames later the tick destroys its view | Destroying from the tick, outside any view callback and outside the quit, is untried |
| At quit | Step 1, `OnPrepareToShutdown`: only unmap the pack's overlay; the window stays alive. Step 2, the pack's `Shutdown` hook: destroy the window (mode B) | The game's own order (`game.gamescript.lua`, `game.basegame.lua`): it unmaps its UI overlays in `OnPrepareToShutdown`, then calls every pack's `Shutdown`, and only then shuts down its own views |

1.2. If mode B crashes the game too, a third start tries mode A: the window is never destroyed by the pack and is left to the game.

1.3. Every quit step is reported, and all results are copied to the clipboard as each step happens. So after the game has gone, cleanly or not, the clipboard shows how far the quit got. The agent reads it right after each quit.

1.4. Two or three starts, about 5 minutes of the owner's time. A crash at quit is possible in starts 2 and 3; the profile is backed up first, as always.

## 2. What is installed

| Pack | What it does |
|---|---|
| BEASTLab 0.4.0 | As in S7: results panel, panel buttons, tick and shutdown services |
| WindowTest 0.2.0 | One window: a full-screen view at depth 5 whose page scales to the screen (1rem = screen height / 108; spec 2.59). Lab buttons: **X13: open window**, **X13: quit test A**. Hide, or the 60 s auto-hide, hides the window and destroys its view 30 frames later from the tick. At quit: step 1 (through the lab's `OnPrepareToShutdown` wrapper) unmaps the overlay and leaves the window; step 2 (the pack's `Shutdown` hook) destroys it in mode B, the default. Page listeners are added once per view (2.58). The small window of 0.1.0 is gone (2.60) |

2.1. Checked before install:
- `tools/build_pack.py`: compiles, no bare globals, OVLs round-trip.
- `lab/tests/test_x13.lua` (rewritten for 0.2.0): the game's quit order (`OnPrepareToShutdown`, then each pack's `Shutdown`); no view destroyed inside an engine callback or inside `OnPrepareToShutdown`; the page's repeated `OnReady` gives one listener; the clipboard holds each quit step. Mode B 55 checks, mode A 56, old lab 11. The earlier tests still pass.
- In a browser (scratch harness): the page lays out at 1rem = 13.3 px on a 3440 x 1440 view and 10 px on 1920 x 1080.

2.2. No pack writes to saves.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game | `PlanetZoo2.exe` not running |
| 3.2 | Compare PZ2QoL with `removed-mods\PZ2QoL-91e3eb9-S7` and PZ2Guardian with `PZ2Guardian-1.2.2-S1`; take both out | sha256 equal |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S7b` | sha256 equal |
| 3.4 | Build and install BEASTLab and WindowTest | Build checks pass; sha256 recorded |

## 4. In game (owner)

4.1. Start 1: closing during play.

| Step | Do | Expect |
|---|---|---|
| 1a | Launch. On the main menu, wait for the lab panel. Press **X13: open window** | The window, larger than in S7 |
| 1b | Click me twice; click the box, type `hello`, press Enter | The window counts 2 clicks |
| 1c | Press the window's **Hide**; wait 2 seconds | The window goes; the game carries on |
| 1d | Press **X13: open window** again; the title says #2. Press **Hide**; wait 2 seconds | The same |
| 1e | Press **Copy results**, paste into chat; quit from the menu | Tell the agent whether the game closed cleanly. Copy nothing else until the agent has read the clipboard |

4.2. Start 2: quitting with the window open (mode B).

| Step | Do | Expect |
|---|---|---|
| 2a | Launch. On the main menu, press **X13: open window**; leave it open | — |
| 2b | Within a minute (the window closes itself after 60 s), quit from the menu | Tell the agent whether the game closed cleanly. No Copy needed: the quit copies the results itself |

4.3. Start 3, only if start 2 crashed: quitting with the window left to the game (mode A).

| Step | Do | Expect |
|---|---|---|
| 3a | Launch. On the main menu, press **X13: quit test A**, then **X13: open window**; leave it open | — |
| 3b | Within a minute, quit from the menu | Tell the agent how it went |

4.4. If the crash reporter opens: leave it open until the agent has copied the dump, then close it (submitting is the owner's choice).

## 5. After each start (agent)

5.1. Read the clipboard (`Get-Clipboard`) before anything else is copied; check the Steam log (one process added and removed, or a crash reporter process) and the crash folders; copy any dump to `C:\Users\Rowl\PZ2CrashDumps`.

## 6. Pass

| Check | Pass |
|---|---|
| Closing during play | `destroy view #1` and `#2` ok in start 1, and the game carries on |
| Quit with no window | Start 1 quits cleanly |
| Quit with a window open | Start 2 (mode B) quits cleanly and the clipboard shows `quit 2 done` after `destroy view` ok; or, failing that, start 3 (mode A) quits cleanly |
| Input once | `window input` counts each click once (2.58 handled) |

6.1. The passing route becomes BEAST's rule for closing mod windows (4.9a, 4.18).

## 7. After the session (agent; game closed)

As S7: remove the two packs, put PZ2QoL and PZ2Guardian back (sha256), write the results here (section 8) and in the spec (2.62, 4.9a, 4.18, 5.7).

## 8. Results

8.1. Bottom line: hiding a mod window and destroying its view from the tick a moment later is safe during play, and a quit with no mod view alive is clean. A view still alive when the player quits crashes the game whatever the pack does: destroyed in the pack's `Shutdown` hook (start 2) or left to the game (start 3). With S7 (destroyed in `OnPrepareToShutdown`), every place in the quit has now failed (spec 2.62). The game destroys its own hub page earlier, when the start-screen mode shuts down, before the quit steps (2.63). Next try: destroy mod views together with the game's own page.

8.2. Session (2026-12-02, Steam build 27037565, game 1.0.13.1063945, screen 3440 x 1440):

| Item | Result |
|---|---|
| Installed | From `phase0/x13` `f7ebdf7`: BEASTLab 0.4.0 (`Main.ovl` `ebf0b4fb8532`, `UI` `a1fd531c8d0c`), WindowTest 0.2.0 (`Main.ovl` `a819ecc48d1f`, `UI` `dd8528a60e7c`). PZ2QoL and PZ2Guardian out (equal to `PZ2QoL-91e3eb9-S7` and `PZ2Guardian-1.2.2-S1`) |
| Profile backup | `saves-backup\player-S7b`, 19,786 bytes, sha256 `106909bcb6eb51f1…`. Last saved by the game at 13:31:33 (19,648 bytes); it loaded normally on every start |
| Runs (Steam log) | 1: 13:25:10 to 13:27:20, one process, clean. 2: crash reporter at 13:29:58. 3: 13:30:53, crash reporter at 13:39:54 |
| Dumps | `C:\Users\Rowl\PZ2CrashDumps\2026-12-02_132958_S7b2_a48980e8.dmp` and `2026-12-02_133955_S7b3_34543f4d.dmp` (each with `.txt` and the reporter log), copied before the reporter could upload or delete them |
| Quit traces | The clipboard after each quit, kept in the agent's scratch folder |
| Restored | Both packs removed; PZ2QoL and PZ2Guardian copied back, sha256 equal |

8.3. By start:

| Start | Window at quit | What happened |
|---|---|---|
| 1 | None (closed during play) | View #1 hidden by its Hide button at 60.3 s, destroyed from the tick at 60.8 s; view #2 likewise at 93.4 / 93.9 s; each time the game released the view's page during the destroy (`window unloaded`, same moment) and carried on. Quit trace: step 1 at 112.1 s (no view alive, overlay unmapped), step 2 (the pack's `Shutdown` hook) called at 112.3 s with the world gone, `quit 2 done`. **Clean exit** |
| 2 | View #1 shown; mode B | World went to none at 37.2 s; step 1 at 38.3 s unmapped the overlay with the view alive and shown; step 2 at 38.5 s started destroying it: **fatal error 0xFDEAD inside `DestroyView`**. Lua stack: `DestroyView` ← `ViewWrapper.lua(132)` ← `WindowTestLuaDatabase.lua(312)` (`destroy`) ← `(481)` (`quitStep2`) ← `(529)` (`Shutdown` hook) ← `Database\Main.lua(128)` `CallOnContent` ← `GameDatabase.lua(191)` `Shutdown` ← `BaseGame.lua(880)` `ShutdownGameDatabase` ← `BaseGame.lua(235)` `Shutdown` ← `GameScript.lua(181)`. World "deactivating" |
| 3 | View #1 shown; mode A (set from the panel) | World went to none at 527.3 s; step 1 at 528.4 s, step 2 at 528.6 s left the view to the game, `quit 2 done`. Then **access violation (0xC0000005, read at 0x10) on the game's Render thread** in `PlanetZoo2.exe+0x25ce80f`; no Lua on the stack. World "deactivating" |

8.4. Findings:
- a. Closing during play: hide, then destroy from the tick 30 frames later, is safe (spec 2.62). The release of the view's page (the bindings-released callback) runs inside the destroy.
- b. No mod view may be alive when the quit begins (2.62). Start 2 changed two things from S7 at once: the view was destroyed later (in the `Shutdown` hook, not `OnPrepareToShutdown`) **and** after step 1 had unmapped and unloaded the overlay its page came from. So start 2 alone can't say which made the destroy fatal. The other runs narrow it without settling it: S7 destroyed with the overlay still mapped and crashed; start 3 destroyed nothing, overlay unloaded, and crashed in the render thread; S7c destroyed earlier, with the overlay still mapped, and was clean (2.64). The world ends 1.1 s before `OnPrepareToShutdown` when quitting from the main menu (2.63); the game destroys its own hub page in `StartScreenHUD.Shutdown`, before its quit steps.
- c. The pack `Shutdown` hook is called at quit, 0.2 s after `OnPrepareToShutdown`, and the clipboard still works there (start 1).
- d. Each click counted once (WindowTest 0.2.0 adds its listener once, 2.58): "button clicks 2" for two clicks.
- e. The page scaled: "1rem = 13.3 px" on 3440 x 1440; the window was a third larger than in S7 (owner's screenshots).
- f. Clicks on the see-through part go to the game: the owner quit with the game's Quit button while the window was open (2.59). The page's counter also logged them (2 see-through clicks in starts 2 and 3), as on the main menu in S7 but not in the park; nothing visible, and the panel itself still blocks clicks.
- g. S6's repatch again at 2.2 s, table #2 (2.57); the lab's results file ran once (2.46).

8.5. What follows: a third closing try (S7c), one start: destroy the window right after the game's own hub page shuts down (wrap `FrontEndUI.Shutdown`, which `StartScreenHUD.Shutdown` calls), and quit with the window open from the main menu. A clean exit there gives BEAST its rule (4.9a); quitting from a park (`HUDUI.Shutdown`) would follow.
