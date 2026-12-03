# Session S12: where PZ2QoL spends its time in Animal Trading & Storage (X17, hub runs)

Status: run 2026-12-03 (S12; S13 and S14 the same day, 9). X17's hub runs done (8): the Market tab's cost was PZ2QoL's score badges; PZ2QoL 0b3e0f4 fixed them (9). Spec order 5.6, step 6: X17's hub runs, left open by S10 (spec 2.71, 5.5c).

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

## 8. Results

8.1. Bottom line:
- **The hub button works.** It showed on the Market toolbar and opened the profiler on top of Animal Trading & Storage.
- **On the Market tab, PZ2QoL's score badges are the cost.** They take 14–15 ms of page JS in every frame, about 0.1 ms a call and 90 to 135 calls a frame:
  - the game updates 90 to 135 of its components a frame on a page of 9 or 10 rows (about 10 to 14 a row, if each update is one row's);
  - after each update PZ2QoL works out the badge of the rows under it again: it reads the row's values, then the strand marks and the market pick, the same answer every time.
- **PZ2QoL also adds engine-side work on the Market.** "Rest of frame" (engine, graphics card, the page's layout and drawing) is 35–43 ms, against a whole frame of 17 ms without mods (S10). So PZ2QoL causes about 20 ms of drawing, layout or memory clean-up there. The profiler can't say which.
- **A search or a filter on the Market is mostly the game's own work.** The worst frames were 432 and 445 ms. PZ2QoL's code took at most 88 and 48 ms of them, and game Lua at most 5 ms.
- **Storage was smooth in this session (60 fps)**, with PZ2QoL at 0.2–0.3 ms a frame and short peaks once a second.
  - A sort and a scroll took at most about 60 ms, against S10's 623 and 644 ms. S10's figures were not reproduced; why is not known. The park's pause is not the reason: the game pauses the park inside Animal Trading & Storage and it can't be unpaused there (owner, S13), so S10 was paused too. Storage held 245 animals against 199. Each figure is one sample.
- **Not caught:** the owner's main complaint, the mouse dragging "through molasses" on Storage. It needs a run while it happens (8.6; done in S13, 9).

8.2. Session (2026-12-03, Steam build 27037565):

| Item | Result |
|---|---|
| Installed | PZ2QoL `c6b6f6b` profiler build (`Main.ovl` `f132490c7a3e`, UI `14ecd54d88e4`, sha256 equal to the build), in place of 91e3eb9 (equal to `PZ2QoL-91e3eb9-S7`, taken out). PZ2Guardian 1.2.2 as installed. `c6b6f6b` pushed to the fork's main before the install (owner's OK) |
| Profile backup | `saves-backup\player-S12`, 18,037 bytes, sha256 `213a8c9d4d066f77…` |
| Run (Steam log) | 13:49:49 to 14:04:34: one process added and removed, no crash reporter, no new dump |
| Profile after | 17,925 bytes, saved 14:04:19 (the quit) |
| Restored | Profiler build removed; PZ2QoL 91e3eb9 copied back, sha256 equal to its backup; PZ2Guardian unchanged |
| Park | Halcyon Kalahari Cradle #2, **paused** throughout (the bar at the bottom right): the game pauses the park inside Animal Trading & Storage, and it can't be unpaused there |
| Runs | H, D (missed its actions, 8.5), D1, D2, G1, G2. The owner swapped E and F for what feels slow to them (G1 search, G2 filter); G3 (click an animal) skipped as fast |

8.3. The runs (the profiler panel; Window 300 frames, Deep off; ms a frame unless marked; "worst" is the longest frame in the window or at the snapshot):

| Run | Where, what | Frame (fps, worst) | Lua | Page JS | Rest of frame | PZ2QoL's top row |
|---|---|---|---|---|---|---|
| H | Market, hands off | 52.1 (19, 79–88) | 0.81 | 16.1 | 35.2 | badges' afterUpdate 15.4, 135 calls, longest call 5.7, its worst frame 41.6 |
| D | Storage, quiet (the sort and scroll had left the window) | 16.8 (59, 44–60) | 0.72 | 0.33 | 15.8 | the toolbar's counts, once a second: up to 20.6 in one frame; the lister's Lua list read 12.3 once; Kin storage up to 7.6 |
| D1 | Storage, a sort | 16.7 (60, 38–59) | 0.77 | 0.28 | 15.6 | the toolbar's counts up to 19.6; the lister's page timer up to 13.8; its Lua list read 12.0 |
| D2 | Storage, a scroll | 16.6 (60, 48–60) | 0.76 | 0.20 | 15.7 | the toolbar's counts up to 19.5; the lister's Lua list read 15.2 |
| G1 | Market, search "Cheetah" | 50.8–53.3 (19–20, **432**) | 0.79 | 12.1–14.8 | 37.7–37.9 | badges' afterUpdate 11.4–14.1, 114–135 calls, longest call 13.6, its worst frame 88.3 |
| G2 | Market, the game's sex filter (search still on) | 51.6–53.2 (19, **445**) | 0.79–0.81 | 9.4–10.1 | 40.7–43.1 | badges' afterUpdate 9.0–9.6, 90–92 calls, longest call 6.0, its worst frame 47.5 |

8.4. Findings:
- a. **The badges' cost comes from the game's redraws, not from the badges themselves.** `badges.js` hangs on preact's `options.afterUpdate`, which the game calls after every component update. On the Market the rows' components update all the time: 90 to 135 calls a frame for 9 or 10 rows. What makes them update every frame was not measured (a guess: the listings' countdown timers). For each row under the updated component, the call:
  - reads the row's 21 values from the DataStore (17 fields and 4 genes, about 2.8 µs a value, spec 2.66, so about 60 µs);
  - works out the row's strand marks and market pick;
  - builds a key.

  The badge itself is rebuilt only when the key changes, so almost all of the 14–15 ms is the same work repeated. Market picks had nothing to score in G1 and G2 ("Nothing to score on this page") and the cost was about the same (9–14 against 15 ms), so the reading and the strand marks carry most of it.
- b. **The fix is in PZ2QoL, not in the game.** Work a row out once per frame, or once per content change, instead of once per redraw. That should take the Market's PZ2QoL page cost from about 15 ms to about 1 ms a frame. It doesn't explain the extra "rest of frame", which may shrink with it (fewer short-lived objects to clean up) or may not.
- c. **Game Lua is not where the hub's time goes.** All game Lua was 0.7–0.8 ms a frame in every run, PZ2QoL's Lua 0.1–0.3 ms.
- d. **Storage's once-a-second peaks** are the toolbar's counts (`bars.js` `__updateSummary`: every stored animal read with `readAnimal`, 245 of them, up to 21 ms in one frame), Kin's storage pass (up to 7.6 ms) and the market lister (its page timer up to 13.8 ms, its Lua list read 12–15 ms). Each breaks spec 5.4b's 5 ms a frame, once a second.
- e. **The page's own frame rate is not the game's.** The hub page drew at 180–300 fps on Storage while the game ran at 60, and at 38–59 fps on the Market while the game ran at 19. A page frame and a game frame are different clocks; the game frame is what the player feels.
- f. **Ctrl+Shift+P does nothing on the hub page; the button does.** The page knew of the profiler (the button showed), so the key never reached it (spec 2.71).

8.5. Lessons for profiler runs:
- **Take the snapshot about 2 s after the action.** The window holds 225 to 300 frames (it drops 75 at a time), about 5 s at 60 fps. Run D waited 5 s after each step, and its sort and scroll had left the window.
- **Let the owner pick the slow actions.** The owner's slow actions (search, filter, the mouse on Storage) were not the runbook's (sort, scroll, tabs).

8.6. Next:
- **PZ2QoL fix (fork, owner's OK):** the badges once per row per frame, or per content change. Then run H again for a before/after.
- **Run M, the mouse "through molasses" on Storage,** in the owner's normal play. Reset, move the mouse over the list for 3 s, Log snapshot:
  - if the frame is long and "rest of frame" carries it, it is drawing or engine work: the next step is Storage with and without PZ2QoL;
  - if page JS carries it, the panel names the code;
  - if the frame stays at about 17 ms while the mouse still drags, the delay is in input, not in frames.

8.7. Pass (section 6): hub button pass; runs H, D1, D2, G1, G2 with snapshots (E and F replaced by G1 and G2, by the owner's choice); clean quit.

## 9. S13: the badge fix in game, and run M

9.1. Bottom line:
- **The badge fix more than doubles the Market tab's frame rate.** With PZ2QoL `0b3e0f4` the same hands-off run took 22.1 ms a frame (45 fps) against 52.1 ms (19 fps) in S12.
- **The badges dropped from 15.4 to 2.25 ms a frame.** Each call costs under 0.01 ms (it was 0.11 ms), now 250 calls a frame.
- **"Rest of frame" halved too, from 35.2 to 18.2 ms.** So the old badges also caused the extra engine-side work of 8.1 (most likely memory clean-up from all the re-reading; not measured). Without mods the Market ran at 17.3 ms a frame (S10, profiler off).
- **Storage with the mouse moving (run M): 60 fps, PZ2QoL 0.37 ms a frame.** The owner said the drag "wasn't as bad this time". No run before the fix moved the mouse on Storage, so the data can't credit the fix with that.

9.2. The fix (PZ2QoL `0b3e0f4`, pushed with the owner's OK):
- `badges.js` keeps each row's badge with the row's identity: name, species, price, currency and one gene, 5 reads.
- A row is looked at once a frame, on its first update. Later updates only check that the badge element is still in place.
- The badge is worked out again (21 reads, the strand marks, the pick) only for a new animal or context.
- Every 500 ms all rows are looked at (the best value, the dim). Every 10 s, or when the picks or the herd's strands change, all are worked out again.
- **Checked in a browser** on the game's real Market page, with every row's countdown updated (76 calls an update for 7 rows, about as in game):
  - DataStore reads: 1,512 an update before, 35 after, and 0 for further updates in the same frame;
  - the same badges as the old code after a page turn and a price change.
- The fork's JS tests: 549 of 550 pass, as before (the unrelated `habplanner` test).

9.3. Session (2026-12-03):

| Item | Result |
|---|---|
| Installed | PZ2QoL `0b3e0f4` profiler build (`Main.ovl` `fc59fe37356a`, UI `23d0edba9a13`, sha256 equal to the build), in place of 91e3eb9 (equal to its backup). PZ2Guardian as installed |
| Profile backup | `saves-backup\player-S13`, 17,925 bytes, sha256 `2473233924ef7f58…` |
| Run (Steam log) | 14:29:48 to 14:38:23: one process added and removed, no crash reporter, no new dump |
| Kept | The owner keeps the `0b3e0f4` profiler build installed ("Profiler build is useful. keep the badge fix."); backed up as `removed-mods\PZ2QoL-0b3e0f4-profiler-S13`, which the session helper now restores |

9.4. The runs (Window 300 frames, Deep off; park paused, as always inside Animal Trading & Storage):

| Run | Where, what | Frame (fps, worst) | Lua | Page JS | Rest of frame | PZ2QoL's top rows |
|---|---|---|---|---|---|---|
| H2 | Market, hands off (S12's H) | 22.1 (45, 54) | 0.76 | 3.17 | 18.2 | badges' afterUpdate 2.25, 250 calls, longest call 0.64, its worst frame 4.9; the toolbar's counts up to 5.4 once a second |
| M | Storage, a search and the game's sex filter on (140 animals), the mouse moved over the list for 3 s | 16.7 (60, 37–41) | 0.81 | 0.47 | 15.4 | the toolbar's counts up to 13.5 once a second; Kin's storage pass 5.5; the badges not among the top rows |

9.5. What's left:
- **The badges' 2.25 ms is per-call bookkeeping.** At about 9 µs a call, 250 times a frame, it is checking that each badge is still in place. A row already looked at this frame could skip those DOM reads; expected at or below 1 ms. Spec 5.4a's budget for all mods is 0.5 ms. Done in S14 (9.6): 0.60 ms.
- **Once-a-second peaks on Storage** (the toolbar's counts 13.5 ms, Kin's storage pass 5.5 ms) still break 5.4b's 5 ms.

9.6. S14: the per-call trim (PZ2QoL `91703cd`, pushed with the owner's OK):
- **The change.** A call on a row already looked at this frame now reads one DOM property (is its badge still on the row?) and the clock, and nothing else. Components are mapped to their row in a `WeakMap` before any DOM read. Leaf components (the gene icons deep in the rows) are mapped to "no rows".
- **The browser check.** On the harness Market page, counted DOM reads (the `parentNode` getter and `querySelector*`) fell from 180 to 72 an update, with the same badges after a page turn and a price change. A first version without the clock check left rows unlooked when animation frames stalled; the clock check stays.
- **Run H3** (Market tab, hands off): 19.7 ms a frame (51 fps; worst 62); Lua 0.71 ms; page JS 0.95 ms; rest of frame 18.0 ms. The badges are 0.60 ms a frame at 130 calls, under 0.01 ms a call (about 4.6 µs, the profiler's own timing included); its worst frame 1.97 ms.
- **The series, Market tab hands off:**

  | Build | Frame | Badges |
  |---|---|---|
  | no mods (S10, profiler off) | 17.3 ms | — |
  | S12, old badges | 52.1 ms | 15.4 ms |
  | S13, `0b3e0f4` | 22.1 ms | 2.25 ms |
  | S14, `91703cd` | 19.7 ms | 0.60 ms |

- **What's left of the badges is being called, not working.** The game calls `afterUpdate` about 130 times a frame, and even a call that returns at once costs a few µs in its engine. Going lower means not hooking every update: look at the rows once a frame instead. That is the design for BEAST's shared row-badge helper (spec 4.7).
- **Session:**
  - 91703cd profiler build (`Main.ovl` `59406b8e3ffe`, UI `1579313ca615`) in place of the 0b3e0f4 one, which matched its backup.
  - Profile copy `saves-backup\player-S14` (17,905 bytes).
  - Quit clean at 15:02:43, no dump.
  - The owner keeps 91703cd installed ("Yea keep"), backed up as `removed-mods\PZ2QoL-91703cd-profiler-S14`, which the session helper now restores.
