# Session S12: where PZ2QoL spends its time in Animal Trading & Storage (X17, hub runs)

Status: planned 2026-12-03. Spec order 5.6, step 6: X17's hub runs, left open by S10 (spec 2.71, 5.5c).

## 1. Bottom line

1.1. S10 profiled PZ2QoL in the park (spec 2.71) but not in the hub: its profiler key, Ctrl+Shift+P, did nothing in Animal Trading & Storage. So two costs from X16 are unexplained (2.70):
- the Market tab: about 25 ms of PZ2QoL work in **every** frame (17 ms a frame without mods, 42 ms with PZ2QoL);
- Storage: sorting and scrolling take three times as long (210 against 623 ms, 236 against 644 ms).

1.2. The fix, in the PZ2QoL fork (`main` `c6b6f6b`, not pushed yet):
- **A clock button** at the right end of PZ2QoL's toolbar on the Market and Storage tabs. It opens the script profiler, as the clock button on the park's dock does. Profiler builds only: it stays hidden until the game's Lua profiler answers.
- **The profiler now also times PZ2QoL's code inside the game's own row redraws.** PZ2QoL's score badges run on every Market and Storage row the game redraws (preact's `afterUpdate` hook). The profiler couldn't see that code before, and it is the leading suspect for the Market tab's 25 ms. It now shows as one row: "preact afterUpdate (badges.js installBadges)".

1.3. Why the key failed (from the code; a guess): the game's own pages take keys through the engine's input system, not through page key events, and in X13 a mod's own page got keys only while its text box had focus (spec 2.59). So every way into the profiler in game is a button.

1.4. One start, about 10 minutes: four runs in Animal Trading & Storage, opened from Halcyon Kalahari Cradle #2, with a screenshot of the profiler panel after each.

1.5. How the results are used (written before the session):

| Result | Then |
|---|---|
| A PZ2QoL row (page JS or Lua) takes most of the Market tab's extra 25 ms | That feature is the cost: fix it in PZ2QoL now, and keep it out of BEAST's mods (spec 4.17, 5.4) |
| No PZ2QoL row explains it, and "Rest of frame" carries it | The cost is the game's own work that PZ2QoL triggers (rows redrawn, layout): look next at what PZ2QoL changes on the page (the badges' elements, the space it reserves for its toolbar) |
| Storage's sort and scroll show a PZ2QoL row of 100 ms or more | The same, for Storage |

## 2. What is installed

| Pack | What it does |
|---|---|
| PZ2QoL `c6b6f6b`, profiler build | The fork's main: 447aa37 (the profiler build switch, S10) plus the hub button and the redraw timing (1.2). Lua is unchanged from the installed 91e3eb9. It replaces 91e3eb9 for the session. The profiler stays off until Start |
| PZ2Guardian 1.2.2 | As installed today (it hosts PZ2QoL on the park HUD, spec 2.27) |

No BEAST packs: the lab can't run beside PZ2QoL (both take the hub page).

2.1. Checked before install:
- **The fork's tests:**
  - JS: 549 of 550 pass, with a new one for the redraw timing. It checks that a chain of hooks still runs in order with its arguments, is timed only while the profiler runs, and passes errors through. The one failure, `habplanner.test.mjs`, can't load in this repo (it needs an `apps/` folder that isn't there) and doesn't touch the change.
  - Lua, unchanged code: the profiler's 72 checks and the core's 490 pass.
- **The real hub page in a browser.** The game's own UI (build 27037565) ran with the fork's harness server and page shims, opened on the Market tab:
  - the button stays hidden, as in a normal build;
  - once Lua's profiler answers (faked), it shows on the Market and Storage toolbars;
  - a click opens the panel on top of the hub screen;
  - started, the panel lists "preact afterUpdate (badges.js installBadges)" in the PZ2QoL group;
  - the badges still draw (15 badges on 15 rows).
- **The build:** `tools/build_pz2qol.py --profiler` verifies `Main.ovl` (20 Lua files) and the UI overlay (93 files) round trip. `Main.ovl` `f132490c7a3e`, `UI/PZ2QoLUI.ovl` `14ecd54d88e4`, in `Helix\cache\pz2qol-build-c6b6f6b-profiler`; fork bundle `pz2qol-backup\pz2-2026-12-03-c6b6f6b.bundle`.
- **Only the game can show:** whether the button shows in game. It needs Lua's profiler to answer the hub page, as it answered the park page in S10. If it doesn't show, 4.9 has a fallback.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game; any crash reporter closed | `PlanetZoo2.exe` not running |
| 3.2 | Compare the installed PZ2QoL with `removed-mods\PZ2QoL-91e3eb9-S7`; take it out. PZ2Guardian stays | sha256 equal |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S12` | sha256 equal |
| 3.4 | Install the profiler build from `C:\Users\Rowl\Projects\Helix\cache\pz2qol-build-c6b6f6b-profiler` | sha256 equal to the build |

## 4. In game (owner)

Take each screenshot with Win+Shift+S and paste it into chat with the run's letter. The panel's status line is the line under its title, "Script profiler", at the top of the panel.

| Step | Do | Wait for |
|---|---|---|
| 4.1 | Launch. Open Halcyon Kalahari Cradle #2. When it has loaded, wait 30 s | — |
| 4.2 | Open Animal Trading & Storage and go to the **Trading** tab (the Market). Look at the right end of PZ2QoL's toolbar, the one with "Quick filters" under the Market's header | a small round button with a clock on it, after "Market picks (experimental)" and the "prices recorded" pill |
| 4.3 | Click the clock button. In the panel: **Deep** off, **300 frames**, the **All** chip, then **Start** | the status line changes from "Off · press Start" to "Running · … frames · … functions timed" |
| 4.4 | **Run H** (Market tab, hands off): press **Reset**, leave everything still for 30 s, press **Log snapshot**, take a screenshot of the panel | at the bottom of the panel: "This build has no log file: the snapshot is below (take a screenshot)." and under it lines starting "frame … ms (… fps)" |
| 4.5 | **Run D** (Storage): Reset. Storage tab, wait 5 s; click a column header to sort, wait 5 s; scroll down one screen, wait 5 s. Log snapshot, screenshot | the same two things at the bottom of the panel |
| 4.6 | **Run E** (tabs): Reset. Click the tabs Trading, Storage, History, 5 s on each. Log snapshot, screenshot | the same |
| 4.7 | **Run F** (Market pages): Reset. Trading tab: go to the Market's next page three times, 5 s each. Log snapshot, screenshot | the same |
| 4.8 | Press **Stop**, close Animal Trading & Storage, quit to the desktop from the park's menu. Say how it closed | — |

4.9. If the clock button isn't there in 4.2: close Animal Trading & Storage, open the profiler from the clock button on the park's dock (bottom left, above the tools), press Start, then Stop, close the panel with its ✕ and open Animal Trading & Storage again. The hub's button should now show; say if it still doesn't.

4.10. The panel covers the right half of the list. If it hides something you need, close it with its ✕ (that stops profiling), do the step, then open it again from the toolbar button and press Start before the next run.

## 5. After the session (agent)

5.1. Read the Steam log and the crash folders.

5.2. Remove the profiler build and put PZ2QoL 91e3eb9 back from `removed-mods\PZ2QoL-91e3eb9-S7`, unless the owner keeps the profiler build (it stays off until Start). Check sha256.

## 6. Pass

| Check | Pass |
|---|---|
| Hub button | Shows on the Market toolbar and opens the panel |
| Runs | Screenshots of H, D, E and F, each with the snapshot lines |
| Quit | Clean (Steam log), no dump |

## 7. Afterwards

Results go here (section 8) and in the spec: 2.71 (PZ2QoL's hub costs), 2.70 (what explains the Market tab's 25 ms and Storage's slow refreshes), 5.5 (the hub button), 5.7 (the X17 row).
