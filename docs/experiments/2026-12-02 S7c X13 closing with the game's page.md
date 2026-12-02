# Session S7c: closing a mod's window together with the game's own page (X13, follow-up)

Status: ready, waiting for the owner's OK to install. Follows S7b (`2026-12-02 S7b X13 closing a mod window.md`).

## 1. Bottom line

1.1. S7 and S7b found that a mod's own window (a separate view) still alive when the quit begins crashes the game, whether the mod then destroys it or leaves it (spec 2.62). The game's own hub page is destroyed earlier, when the start-screen mode shuts down (`StartScreenHUD.Shutdown` → `FrontEndUI` page `Shutdown`), before the quit steps (2.63). S7c destroys the mod window at that moment: right after the game's own page has shut down, in the same call.

1.2. WindowTest 0.3.0 wraps `Shutdown` on the game's hub and park page classes (`UI.Controllers.FrontEndUI`, `UI.Controllers.HUDUI`). The game's page objects look `Shutdown` up on their class when it is called (`common.object.lua`: `setmetatable({}, class)`), so the wrapper reaches the page that already exists. It wraps the current module tables when the window first opens and checks them again every 2 s (the hub's table is replaced during start-up, 2.57). The quit steps destroy nothing; they record whether a window is still alive.

1.3. Up to three starts, about 6 minutes of the owner's time. Each ends in a quit, so a crash is possible; each quit leaves its trace on the clipboard, as in S7b.

| Start | Window | Ends with |
|---|---|---|
| 1 | Open on the main menu | Quit from the main menu |
| 2 | Open in a park | Exit to the main menu (the window should go with the park's page), then quit from the main menu |
| 3 | Open in a park | Quit the game straight from the park, if its menu offers it |

1.4. If start 1 exits cleanly, BEAST has its rule for mod windows that are separate views (4.9a): destroy them with the game's own page. If not, mod windows go inside the game's pages, as PZ2QoL's Breeding window and board do, and separate views stay unproven.

## 2. What is installed

| Pack | What it does |
|---|---|
| BEASTLab 0.4.0 | As in S7 and S7b |
| WindowTest 0.3.0 | As 0.2.0 (one full-screen window at depth 5, scaled; Hide destroys it from the tick 30 frames later; listeners once), plus the `Shutdown` wrappers on the hub and park page classes: after the game's own page has shut down, WindowTest reports it, copies the results to the clipboard, destroys its window and copies again. The lab button "quit test A" is gone; the quit steps only report |

2.1. Checked before install:
- `tools/build_pack.py`: compiles, no bare globals, OVLs round-trip.
- `lab/tests/test_x13.lua` (for 0.3.0): page classes whose objects look `Shutdown` up on the class; the hook on window open; a replaced hub table hooked again within 2 s; leaving a park destroys an open window right after the park page's shutdown; the quit in the game's order (world ends, hub page shuts down, `OnPrepareToShutdown`, `Shutdown` hooks) with no window alive at the quit steps; no view destroyed inside an engine callback or a quit step. 45 checks; `nohook` mode (the hub page never shuts down first: reported as a fail, nothing destroyed in the quit steps) 43; `oldlab` 11. The earlier tests still pass.

2.2. No pack writes to saves.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game; any crash reporter closed | `PlanetZoo2.exe` not running |
| 3.2 | Compare PZ2QoL with `removed-mods\PZ2QoL-91e3eb9-S7` and PZ2Guardian with `PZ2Guardian-1.2.2-S1`; take both out | sha256 equal |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S7c` | sha256 equal |
| 3.4 | Build and install BEASTLab and WindowTest | Build checks pass; sha256 recorded |

## 4. In game (owner)

4.1. Start 1: the window open when quitting from the main menu.

| Step | Do |
|---|---|
| 1a | Launch. On the main menu, wait for the lab panel; press **X13: open window**; leave it open |
| 1b | Within a minute, quit with **Quit Planet Zoo 2** |
| 1c | Tell the agent whether the game closed cleanly. Copy nothing until the agent has read the clipboard; leave any crash reporter open |

4.2. Start 2: the window open when leaving a park.

| Step | Do | Expect |
|---|---|---|
| 2a | Launch; open any park; wait for the lab panel; press **X13: open window**; leave it open | — |
| 2b | Within a minute, exit the park to the main menu | The window goes as the park closes |
| 2c | On the main menu, quit with **Quit Planet Zoo 2** | Tell the agent how it went |

4.3. Start 3: the window open when quitting straight from a park (only if the park's menu has a way to quit the game).

| Step | Do |
|---|---|
| 3a | Launch; open any park; wait for the lab panel; press **X13: open window**; leave it open |
| 3b | Within a minute, quit the game from the park's menu; tell the agent how it went |

## 5. After each start (agent)

5.1. Read the clipboard (`Get-Clipboard`) before anything else is copied; check the Steam log and the crash folders; copy any dump to `C:\Users\Rowl\PZ2CrashDumps`.

## 6. Pass

| Check | Pass |
|---|---|
| Main-menu quit | Start 1 exits cleanly; the trace shows `game page shutdown (hub)` destroying the window before `quit 1`, and `quit 1` reports no view alive |
| Leaving a park | Start 2: `game page shutdown (park)` destroys the window as the park closes; the game carries on; the quit is clean |
| Park quit | Start 3 exits cleanly, whichever page shuts down first |

## 7. After the session (agent; game closed)

As S7b: remove the two packs, put PZ2QoL and PZ2Guardian back (sha256), write the results here (section 8) and in the spec (2.62, 2.63, 4.9a, 4.18, 5.7).

## 8. Results

Not run yet.
