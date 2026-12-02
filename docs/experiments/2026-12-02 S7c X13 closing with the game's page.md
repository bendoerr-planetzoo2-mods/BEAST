# Session S7c: closing a mod's window together with the game's own page (X13, follow-up)

Status: run 2026-12-02 (owner's OK given), three starts, all clean: X13's closing question is answered (section 8). Follows S7b (`2026-12-02 S7b X13 closing a mod window.md`).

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
- `lab/tests/test_x13.lua` (for 0.3.0): page classes whose objects look `Shutdown` up on the class; the hook on window open; a replaced hub table hooked again within 2 s; the quit in the game's order (world ends, hub page shuts down, `OnPrepareToShutdown`, `Shutdown` hooks) with no window alive at the quit steps; no view destroyed inside an engine callback or a quit step. 45 checks; `nohook` mode (the hub page never shuts down first: reported as a fail, nothing destroyed in the quit steps) 43; `oldlab` 11. After the session (Kitten's review) the park steps were changed to what start 3 saw: leaving a park shuts no page down, the window stays open on the menu, and at quit the hub page's shutdown destroys it before the park page's: 47 checks, `nohook` 42. The earlier tests still pass.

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

8.1. Bottom line: passed. Destroying the mod window right after the game's own hub page has shut down gave three clean quits with the window open: from the main menu, straight from a park, and from the main menu after leaving a park (spec 2.64). In every quit the hub page shut down first, within 0.1 s of the world ending and 1.0 to 2.4 s before `OnPrepareToShutdown`. Unexpected: leaving a park for the main menu does not shut the park page down, so the window opened in the park stayed open on the menu until the quit.

8.2. Session (2026-12-02, Steam build 27037565, game 1.0.13.1063945):

| Item | Result |
|---|---|
| Installed | From `phase0/x13` `cdc9ff2`: BEASTLab 0.4.0 (`Main.ovl` `ebf0b4fb8532`, `UI` `a1fd531c8d0c`), WindowTest 0.3.0 (`Main.ovl` `7fb6a788d093`, `UI` `dd8528a60e7c`). PZ2QoL and PZ2Guardian out (equal to `PZ2QoL-91e3eb9-S7` and `PZ2Guardian-1.2.2-S1`) |
| Profile backup | `saves-backup\player-S7c`, 19,648 bytes, sha256 `ecbe68a57bcbd067…`. Last saved by the game at 14:05:40 (19,669 bytes) |
| Runs (Steam log) | 1: 13:57:58 to 13:58:56; 2: 13:59:36 to 14:01:24; 3: 14:03:29 to 14:06:00. Each one process added and removed, no crash reporter, no new dump |
| Quit traces | The clipboard after each quit, kept in the agent's scratch folder |
| Restored | Both packs removed; PZ2QoL and PZ2Guardian copied back, sha256 equal |

8.3. By start (run order; the owner quit straight from the park in start 2, which is section 4's start 3, then ran the leave-the-park start):

| Start | Path | Trace |
|---|---|---|
| 1 | Window opened on the main menu (26.2 s); quit from the main menu | World ended 37.5 s; **hub page shut down 37.5 s, window destroyed right after**, the game released its page; `quit 1` at 38.5 s: no view alive; `quit 2 done` 38.7 s. Clean |
| 2 | Window opened in a park (57.4 s); quit straight from the park | World `sandbox` ended 71.5 s; **hub page shut down 71.6 s, window destroyed right after**; park page shut down 71.6 s, no view alive; `quit 1` 74.0 s: no view alive; `quit 2 done` 74.3 s. Clean |
| 3 | Window opened in a park (93.1 s); left the park for the main menu (103.4 s); quit from the main menu | The park page was **not** shut down on leaving: the window stayed open on the main menu. World ended 112.6 s; **hub page shut down 112.7 s, window destroyed right after**; then the park page, no view alive; `quit 1` 115.1 s; `quit 2 done` 115.3 s. Clean |

8.4. Findings:
- a. BEAST's rule for mod windows that are separate views (spec 4.9a, 4.18): closed by the player, hide and destroy from the tick (S7b); at quit, destroy right after the game's hub page shuts down (2.64); never in the quit steps (2.62).
- b. The hook went on the hub page class's current module table when the window first opened ("module table #1" in WindowTest's count: the table that replaced the start-up one, 2.57) and reached the game's existing page object.
- c. The park page lives on after the player leaves a park for the main menu, until the quit (2.64). What a mod window does then is BEAST's choice.
- d. No game page shut down during play in these starts; the hook only ever fired at quit.
- e. As before: `window ready` once per view (2.58); S6's repatch at start-up (2.57).
