# Session S7b: closing a mod's window safely (X13, follow-up)

Status: ready, waiting for the owner's OK to install. Follows S7 (`2026-12-02 S7 X13 mod window.md`).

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

Not run yet.
