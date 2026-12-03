# Session S10: what page refreshes cost with and without PZ2QoL (X16), and where PZ2QoL spends its time (X17)

Status: planned 2026-12-03; waiting for the owner's OK to install. Spec order 5.6, step 6.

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
| 3 | 2 (or a later start) | The same | X17: the profiler **on**, the runs of spec 5.5c, a screenshot of the panel after each |

1.3. About 8 minutes for part 1, 8 for part 2 and 10 for part 3. Part 3 can wait for another day: the profiler build may stay installed (5.5a).

1.4. **Why a new pack.** The lab can't be used: it shows its panel by taking over the hub page, as PZ2QoL does, and only one can. FrameWatch has no page:
- it times every game frame from Lua and names the screen each frame belongs to;
- S9 showed that page work lengthens the Lua frame by about the same amount, so Lua frame times stand in for page refreshes.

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
| 6.3 | After 4.6, close Animal Trading & Storage (back to the park) and wait 5 s. If you stop here, quit to the desktop and tell the agent |

## 7. Part 3 in game (owner): X17, profiler on (spec 5.5)

| Step | Do |
|---|---|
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

Not run yet.
