# Session S10: what page refreshes cost with and without PZ2QoL (X16), and where PZ2QoL spends its time (X17)

Status: run 2026-12-03 (S10). X16 done for no mods and PZ2QoL (10.3); X17 done in the park, the hub runs not done (10.5). Spec order 5.6, step 6.

## 1. Bottom line

1.1. The owner finds PZ2QoL slow around page refreshes:
- **X16** times the same actions (open a list, sort, scroll, switch tabs, page the Market) with no mods and with PZ2QoL. Spec 5.4c's target is that a refresh with mods takes at most 10% longer than without.
- **X17** uses PZ2QoL's own script profiler to show which of its functions take the time.
- X16's third setup, BEAST with GeneLens badges, waits for phase 1.

1.2. Two starts, three parts:

| Part | Start | Installed | What |
|---|---|---|---|
| 1 | 1 | FrameWatch only (no mods) | The action list (4), timed |
| 2 | 2 | PZ2QoL profiler build, PZ2Guardian, FrameWatch | The same action list with the profiler **off** (PZ2QoL as you play it) |
| 3 | 3 (or a later day) | The same | X17: the profiler **on**, the runs of spec 5.5c, a screenshot of the panel after each |

1.2a. Changed during the session: part 3 has a start of its own. FrameWatch adds up per screen over a whole start, so profiler-on visits would mix into part 2's numbers. Its spike list keeps the newest 400 frames, and the park alone fills it: Kalahari Cradle #2 runs at about 49 ms a frame, near the 50 ms mark.

1.3. About 8 minutes for part 1, 8 for part 2 and 10 for part 3. Part 3 can wait for another day: the profiler build may stay installed (5.5a).

1.4. **Why a new pack.** The lab can't be used: it shows its panel by taking over the hub page, as PZ2QoL does, and only one can. FrameWatch has no page:
- it times every game frame from Lua and names the screen each frame belongs to;
- A Lua frame's interval is the whole game frame, so it measures what the player feels. Page work shows in it: in S9's `screen-each 2500` case a 147 ms synchronous page read went with a longest Lua frame of 170 ms on the main menu (149 and 205 ms in the park). If page work ever ran off the main thread, these numbers would understate PZ2QoL's cost, not overstate it.

1.5. **How the results are used.** X16 gives each action's longest frame and count of slow frames, without and with PZ2QoL. X17 names PZ2QoL's costly functions. Together they show:
- what BEAST must beat (5.4c);
- which PZ2QoL work to move to the cheaper ways S9 found (2.66, 2.67) when it is split into BEAST mods (section 8 of the spec).

## 2. What is installed

| Pack | What it does |
|---|---|
| FrameWatch 0.1.0 (`lab/x16`) | Times every frame (a wrapper on `GameScript.OnAdvance`, which PZ2QoL doesn't wrap) and names the screen (a wrapper on the `ModeHelper` class's `Advance`; PZ2QoL wraps `SetModes`, not this). Lists every frame of 50 ms or more with its screen. Copies its results to the clipboard when the world changes and at the quit, never in between. Writes nothing to saves |
| PZ2QoL `447aa37`, profiler build (part 2 and 3) | The fork's main (`8ae54af`, the same Lua as the installed 91e3eb9) plus the `--profiler` build switch (spec 5.5a): the script profiler's clock button on the park HUD and Ctrl+Shift+P, without the debug DLLs. A normal build of `447aa37` behaves as before. Not yet pushed to the fork |
| PZ2Guardian 1.2.2 (part 2 and 3) | As installed today (it hosts PZ2QoL on the park HUD, spec 2.27) |

2.1. Checked before install:
- **FrameWatch:** `tools/build_pack.py` passes: it compiles, uses no bare globals, and its OVL round-trips (`Main.ovl` `4de412812d9c`). `lab/tests/test_x16.lua` (28 checks) covers:
  - the wrappers, the game's originals still running, and a replaced module table wrapped again;
  - screen names, including a frame with no helper and a helper that raises;
  - the long-frame list, and the copies at Setup, at world changes and at the quit;
  - the frame after a copy left out.
- **PZ2QoL `447aa37`:** the fork's Lua tests pass (1,557 checks).
  - Both builds verify Main.ovl and the UI overlay. The UI check had failed since cobra-tools began writing base64, and the same commit fixes it.
  - Profiler build: `Main.ovl` `8eb2143edf49`, UI `9aeba9930bc9`. Saved as `Helix\cache\pz2qol-build-447aa37-profiler`, bundle `pz2qol-backup\pz2-2026-12-03-profiler-447aa37.bundle`.
- **Not testable here:** the JS change (the button and the key wait for Lua's profiler to answer) can't run offline without Node. Part 2's first check is that the clock button shows.

## 3. Before part 1 (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game; any crash reporter closed | `PlanetZoo2.exe` not running |
| 3.2 | Compare PZ2QoL with `removed-mods\PZ2QoL-91e3eb9-S7` and PZ2Guardian with `PZ2Guardian-1.2.2-S1`; take both out | sha256 equal |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S10` | sha256 equal |
| 3.4 | Build and install FrameWatch | Build checks pass |

## 4. Part 1 in game (owner): no mods

Nothing new shows on screen. FrameWatch works in the background. Don't copy anything to the clipboard during the session: FrameWatch puts its results there.

Do each step, then keep your hands off for **5 s** before the next. FrameWatch lists the slow frames by time, and the pauses tell the steps apart.

| Step | Do |
|---|---|
| 4.1 | Launch. On the main menu, wait 20 s |
| 4.2 | Open Halcyon Kalahari Cradle #2. When it has loaded, wait 30 s (spec 5.5 run A) |
| 4.3 | Zoo management, Animals list: open it (5 s), scroll down one screen (5 s), click a column header to sort (5 s), close it (5 s) (run B) |
| 4.4 | Open Animal Trading & Storage, go to the Storage tab (5 s), sort by a column (5 s), scroll down one screen (5 s) (run D) |
| 4.5 | Click the tabs Trading, Storage, History, 5 s on each (run E) |
| 4.6 | On the Trading tab, go to the Market's next page three times, 5 s each (run F) |
| 4.7 | Close Animal Trading & Storage (back to the park), wait 5 s, then quit to the desktop from the park's menu |

Tell the agent when the game has closed. Copy nothing until the agent has read the clipboard.

## 5. Between the parts (agent)

5.1. Read the clipboard (FrameWatch's report from the quit), the Steam log and the crash folders.

5.2. Install the PZ2QoL profiler build and PZ2Guardian (from its backup); keep FrameWatch. Check the sha256 of each.

## 6. Part 2 in game (owner): with PZ2QoL, profiler off

| Step | Do |
|---|---|
| 6.1 | Launch. Do steps 4.1 to 4.6 again, the same way, with the same 5 s pauses |
| 6.2 | In 4.2, once the park has loaded: check that the **clock button** shows on PZ2QoL's buttons on the park HUD (it is the profiler's; release builds don't have it). Don't press it yet. Say if it is missing |
| 6.3 | After 4.6, close Animal Trading & Storage (back to the park), wait 5 s, then quit to the desktop from the park's menu and tell the agent. Copy nothing until the agent has read the clipboard |

## 7. Part 3 in game (owner): X17, profiler on (spec 5.5)

| Step | Do |
|---|---|
| 7.0 | Launch again (a new start) and open Halcyon Kalahari Cradle #2 |
| 7.1 | In the park, click the clock button. In the panel: Deep **off**, Window **300**, the **All** tab, then **Start** |
| 7.2 | For each run below: press **Reset**, do the action, wait about 5 s, then press **Log snapshot** and take a screenshot of the panel (Win+Shift+S). Paste it into chat with the run's letter |
| 7.3 | Run A: wait 30 s at normal speed |
| 7.4 | Run B: the Animals list: open, scroll, sort; open one habitat's info panel |
| 7.5 | Run C: PZ2QoL's Breeding window (or species board) for Thomson's gazelles |
| 7.6 | Runs D, E, F: open Animal Trading & Storage. Open the profiler there with **Ctrl+Shift+P** and press Start if it isn't running. Then D: Storage tab: open, sort, scroll. E: the tabs Trading, Storage, History. F: page through the Market |
| 7.7 | Run G: whatever feels most sluggish to you |
| 7.8 | Press **Stop**, close Animal Trading & Storage if it is open, quit to the desktop from the park's menu, and tell the agent |

FrameWatch copies only when the world changes (opening Animal Trading & Storage, closing it, quitting). A screenshot taken after that is safe; paste each one right after you take it.

## 8. After the session (agent)

8.1. Read the clipboard (FrameWatch's final report), the Steam log and the crash folders.

8.2. Remove FrameWatch. Put PZ2QoL 91e3eb9 back from `removed-mods\PZ2QoL-91e3eb9-S7` unless the owner keeps the profiler build. PZ2Guardian stays. Check sha256.

## 9. Pass

| Check | Pass |
|---|---|
| FrameWatch | A report from each start, with the hub tabs and the park named as screens |
| Profiler build | The clock button shows (6.2); the panel runs and takes screenshots |
| Quits | Clean (Steam log), no dump |

## 10. Results

10.1. Bottom line:
- **X16: PZ2QoL roughly triples the cost of a Storage refresh, and slows the Market tab for as long as it is open.**
  - Sorting Storage: 210 ms without mods, 623 ms with PZ2QoL. Scrolling: 236 ms against 644 ms.
  - On the Market tab every frame takes 42 ms with PZ2QoL, against 17 ms without: 24 fps instead of 60.
  - In the park the mean frame was about 4% longer with PZ2QoL (49 ms to 51 ms). That compares two starts, so it isn't separated from start-to-start drift.
  - Spec 5.4c's target is at most 10% over no mods.
- **X17: in the park, PZ2QoL's steady cost is about 1 to 2 ms a frame**, and its spikes come from JSON, whole-list reads and the species board's render. Kin's encoding takes 23 to 33 ms; a Kin chunk on the page 31 to 55 ms; the species board's render 64 ms; the Animals list read (`zoo.js`) 35 ms. These are the costs S9 measured (2.66, 2.67).
  - Where PZ2QoL's hub time goes is still open: Ctrl+Shift+P did nothing in Animal Trading & Storage, so runs D to F didn't run (10.5).

10.2. Session (2026-12-03, Steam build 27037565):

| Item | Result |
|---|---|
| Part 1 | 11:41:05 to 11:52:06. FrameWatch alone (`Main.ovl` `4de412812d9c`). One process, clean quit, no dump |
| Part 2 | 11:53:27 to 12:03:47. PZ2QoL `447aa37` profiler build (sha256 equal to `pz2qol-build-447aa37-profiler`), PZ2Guardian 1.2.2, FrameWatch. The clock button showed. Clean quit |
| Part 3 | 12:04:42 to 12:18:16. The same. Profiler runs A, B, C and G (screenshots in chat); D to F skipped (10.5). Clean quit |
| Profile backup | `saves-backup\player-S10`, 18,555 bytes, sha256 `d355251fc6b3d4ae…` |
| Restored | FrameWatch removed; PZ2QoL 91e3eb9 and PZ2Guardian back, sha256 equal to their backups |
| Owner's steps | As section 4. The owner also clicked the Release Groups and Rewards tabs in part 1, and stayed longer on some screens in part 2. So the visits differ in length; compare the longest frames and the means, not counts |

10.3. X16, the same actions in Halcyon Kalahari Cradle #2 (FrameWatch, Lua frame times; longest frame of the action, or the mean while on a screen). One sample per action and one start per setup: the Animals list row shows a single longest frame can move by about 90 ms either way, so read the large gaps (Storage, the Market tab), not the small ones:

| Action | No mods (part 1) | PZ2QoL (part 2) |
|---|---|---|
| Open Animal Trading & Storage from the park (the switch frame) | 394 ms | 638 ms |
| Market tab, mean frame while open | 17.3 ms | **42.1 ms** (49.6 ms with the profiler on, part 3) |
| Storage tab opens | longest 86 ms | 117 to 192 ms (4 frames over 100 ms) |
| Storage: sort a column | 210 ms | **623 ms** |
| Storage: scroll one screen | 236 ms | **644 ms** |
| Storage tab, mean frame | 16.8 ms | 17.4 ms |
| Trade History tab opens | 217 ms | 201 ms |
| Market: next page (three times) | 283 to 328 ms | 350 to 443 ms |
| Park, mean frame (the Select mode) | 48.8 ms | 51.0 ms |
| Park Animals list: mean frame / frames over 100 ms | 50.4 ms / 4 | 62.4 ms / 62 |
| Park Animals list: longest | 587 ms | 494 ms |

- a. **The game's own refreshes are heavy too.** Without mods they cost 200 to 600 ms (Storage sort, Market page, Animals list sort). PZ2QoL adds most on top of Storage and on the Market tab.
- b. **On the Market tab PZ2QoL costs about 25 ms in every frame.** It is not one refresh: the mean is high while the tab is open (also with the profiler on, part 3, 86 s on the tab). Which PZ2QoL features run there was not profiled (10.5).
- c. **With the profiler on, the park's mean frame was about 7 ms longer** (58 ms in part 3 against 51 ms in part 2). That compares two starts, so it isn't separated from start-to-start drift. The profiler's own timed cost is 0.56 to 0.73 ms (10.4b); more of its cost may sit outside what it times.

10.4. X17, PZ2QoL's script profiler in the park (Window 300 frames; the panel's numbers about 5 s after each action):

| Run | Frame (fps, worst) | All Lua / page JS | PZ2QoL Lua / JS | PZ2QoL's peaks in one frame |
|---|---|---|---|---|
| A: idle 30 s | 53.6 ms (19, 111) | 2.42 / 1.01 ms | 1.03 / 0.77 ms | Kin encode 25 ms; Kin chunk on the page 31 ms; toolbar timer (`bars.js`) 5 ms |
| B: Animals list (520 animals): scroll, sort, habitat info | 62.9 ms (16, 550) | 5.52 / 1.67 ms | 1.21 / 1.48 ms | the list timer (`zoo.js installZoo`) 35 ms; Kin chunk on the page 55 ms; Kin encode 23 ms. The game's own Animals tab (`animaldatabasetab:Advance`) 377 ms |
| C: species board, Thomson's gazelles | 63.8 ms (16, 369) | 3.01 / 0.73 ms | 1.55 / 0.57 ms | the board's render (`kinboard.js queueRender`) 64 ms; Kin encode 33 ms; Kin step 9 ms |
| G: the owner's pick, in the park | 59.8 ms (17, 274) | 2.85 / 0.69 ms | 1.14 / 0.53 ms | Kin encode 25 ms |

- a. **The engine is most of every frame.** "Rest of frame", native work and GPU wait, is 89 to 94% in every run. All game Lua is 2.4 to 5.5 ms.
- b. **PZ2QoL's steady cost is about 1 to 2 ms a frame,** after taking off the profiler's own 0.56 to 0.73 ms. Spec 5.4a's target for BEAST and all its mods is under 0.5 ms.
- c. **Every spike over 5.4b's 5 ms is JSON, a whole-list read, or the species board's render.** Kin's JSON encode is 23 to 33 ms, the page parsing Kin's chunks 31 to 55 ms, the list timer reading the Animals list 35 ms, the board's render 64 ms. S9 measured both kinds: field-by-field screen reads cost about 57 µs a row (2.66, 32 ms for this park's 555 rows), and Lua tables avoid the encode (2.67).

10.5. **Not done.** In Animal Trading & Storage, Ctrl+Shift+P showed nothing, so runs D to F were skipped.
- Lua sends the profiler's data to every PZ2QoL page, so the page knew of the profiler. Either the key didn't reach the hub page, or the panel opened out of sight behind the hub's screens. Not known which.
- FrameWatch's hub numbers (10.3) stand. What is missing is which PZ2QoL functions take the Market tab's 25 ms a frame and the Storage refreshes. A hub button for the profiler, or a check of the key there, comes before profiling the hub.

10.6. **Bearing on S9's quit crash (spec 2.69).** All three S10 starts quit cleanly, two with PZ2QoL. PZ2QoL's pages also keep DataStore listeners on the game's lists for good (its `game.js` caches its collections), so the guess that such listeners crashed S9's quit is weaker. The cause stays unknown.

10.7. Pass (section 9): FrameWatch reports from each start, with the hub tabs and park screens named; the clock button showed and the panel ran in the park; three clean quits. Runs D to F not run (10.5).
