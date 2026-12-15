# Session S8: how many profile saves a burst of save requests costs (X18)

Status: run 2026-12-03 (S8). X18 done: BEAST waits for changes to stop before asking for a profile save (8.1). Spec order 5.6, step 5.

## 1. Bottom line

1.1. BEAST's storage plan (spec 4.12d) asks the game for a profile save (`RequestSaveMainPlayer`) on every change and lets the game merge the requests. The game only sets a "save wanted" flag; its save scheduler starts at most one player save at a time, and requests made during a save become one follow-up save (2.30). How often the engine runs that scheduler, how long a save takes, and so how many saves a burst really costs, are unknown. X18 measures them and decides whether 4.12d needs a debounce.

1.2. A test pack, SaveTest (`lab/x18`), watches the game's own save scheduler and runs three cases from one lab button:

| Case | Requests | Stands for |
|---|---|---|
| a | 50 in one frame | Many changes at once (a whole list updated) |
| b | One on every frame for 10 s | A mod that changes something every frame (the worst case) |
| c | One when a run starts, one per move (12 moves 2 s apart), one when it ends | An Auto mode run, at PZ2QoL's pace (a move, its confirmation, a 0.5 s pause) |

1.3. One start, about 5 minutes of the owner's time: run the cases on the main menu, then in a park, copy the results, quit.

1.4. How the result decides 4.12d:

| Result | Then |
|---|---|
| The saves in case b come back to back (more than one a second), or a save start makes a frame at least 5 ms longer than the quiet time before it (5.4b) | BEAST debounces: a change updates the mod's data in memory at once, and BEAST asks for a save only a few seconds after the last change (PZ2QoL: 4 s, at most 30 s). The data is still safe: the game's `SavePlayer` hook copies it in at every save the game makes anyway |
| Case b costs at most about one save a second and no frame is hit | No debounce: one request per change, as 4.12d says |

1.5. Changed from the spec's method (X18 "How"): saves are counted inside the game's Lua, not from the file's modified time or Steam's cloud list, which show only the last write.

## 2. What is installed

| Pack | What it does |
|---|---|
| BEASTLab 0.4.0 | As in S7c (main `7e283d1`): results panel, panel buttons, tick and shutdown services |
| SaveTest 0.1.0 | Watches the game's save scheduler and runs the three cases. One lab button: **X18: run the save tests**. Writes nothing to the profile |

2.1. How SaveTest watches (from `api.gamesave.lua`, build 27037565):
- The game's `api.save` table calls its scheduler object's methods by name, and the object looks them up on its class at call time (`common.object.lua`), as S7c's hub page did (2.64). SaveTest wraps four of them on the class at `Setup`: `Api_RequestSaveMainPlayer` (every request, ours and the game's), `Api_ScheduledSaveAdvance` (how often the engine runs the scheduler), `_TryFulfilSaveRequests` (a save starts, or a wanted save is held back because saving is suspended) and `_OnSaveComplete` (the save finished, and whether it failed).
- Each wrapper records in a `pcall`, then calls the game's original outside any `pcall`, unchanged (4.10a's rule).
- A second count: the game's `SavePlayer` pack hook, which the game calls for every profile save (2.28). If the class wrappers are never reached, the saves are counted by this hook alone and the results say so.
- Before each case it waits until no save has been wanted or running for 3 s; after it, until the case's saves have finished. A world change stops the run (press the button again).
- Per case it reports: requests (and how many came while a save was already wanted or running), saves, the game's own requests meanwhile, the time from the first request to the first save and to the last save's end, how long each save took, the gaps between saves, the SavePlayer hook count, frames where a wanted save was held back, and the longest frame against the 3 s quiet time before it. Also: how often the scheduler ran per frame, the game's own requests and saves outside the cases, and totals at each quit step (copied to the clipboard, as in S7b and S7c, to show any saves the game makes while quitting).

2.2. Checked before install:
- `tools/build_pack.py`: compiles, no bare globals, OVLs round-trip. SaveTest `Main.ovl` `df5dafc5c4fa`; BEASTLab `Main.ovl` `fd4b8ef6b43c`, `UI` `a1fd531c8d0c`.
- `lab/tests/test_x18.lua`: a stand-in for the game's scheduler written from `api.gamesave.lua` (the `api.save` table over the raw API, methods looked up on the class at call time, one save at a time, suspension) and an engine that runs the scheduler every frame and finishes a save 0.3 s after it starts. Checked: case a costs 1 save (49 of 50 requests merged); case b one save after another (31 of them); case c 14 (each request 2 s apart costs a save; the end merges into a follow-up); the cases add up to the engine's saves; a game request inside a case is counted apart; a 40 ms frame is seen; a request held back while saving is suspended is counted; a world change stops the run; nothing is written to the profile; the game's scheduler ends idle. Four modes: the session (the engine calls the SavePlayer hooks a frame after a save starts, 330 checks), `incall` (inside the start call, 330), `noclass` (no class to wrap: counted by the hook, 326), `error` (one save fails: its case fails, the next runs, 332). The earlier tests still pass.

2.3. The profile: SaveTest writes nothing into it, but every save it causes rewrites the whole file with what is already there. Expect about 50 to 100 saves in the session if a save takes about 0.3 s (case b decides most of them). The profile is copied first. The wrappers sit on the game's save path; if they misbehaved, the expected worst is a save that doesn't happen, which the copy covers.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game; any crash reporter closed | `PlanetZoo2.exe` not running |
| 3.2 | Compare PZ2QoL with `removed-mods\PZ2QoL-91e3eb9-S7` and PZ2Guardian with `PZ2Guardian-1.2.2-S1`; take both out | sha256 equal |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S8` | sha256 equal; size and time recorded |
| 3.4 | Build and install BEASTLab and SaveTest | Build checks pass; sha256 recorded |

## 4. In game (owner)

| Step | Do | Expect |
|---|---|---|
| 4.1 | Launch. On the main menu, wait for the lab panel. Press **X18: run the save tests**. Leave the menu alone until `X18 · run (hub)` says ok (about a minute) | Nothing visible: saves happen in the background. The panel fills with `X18 · case a/b/c (hub)` lines |
| 4.2 | Open any park. About 30 s after it has loaded, press **X18: run the save tests** again. Let the park run (any speed; don't leave it) until `X18 · run (park)` says ok (about a minute) | The same lines for the park |
| 4.3 | Press **Copy results**; paste into chat | — |
| 4.4 | Quit the game (from the park or the main menu). Tell the agent how it went. Copy nothing until the agent has read the clipboard | — |

4.5. If the game says anything about a damaged or recreated profile, or settings look reset: quit at once and say so (S5's rule; the copy goes back with the owner's OK).

4.6. If a run says "interrupted" (the world changed), press the button again where you are.

## 5. After the session (agent)

5.1. Read the clipboard (`Get-Clipboard`) first: the totals at each quit step. Then the Steam log and crash folders; the profile file's size and time.

5.2. Remove both packs, put PZ2QoL and PZ2Guardian back (sha256).

5.3. The owner's next normal start loads the profile as usual (anything odd: say so).

## 6. Pass

| Check | Pass |
|---|---|
| Cases | Every case in both places reports its saves (`ok`), counted by the class wrappers |
| Profile | No message about a damaged profile; the file's size about as before |
| Quit | Clean (Steam log), no dump |

## 7. Afterwards

Results here (section 8) and in the spec: 2.30 (how often the scheduler runs, how long a save takes), 4.12d (debounce or not, by 1.4), 5.7.

## 8. Results

8.1. Bottom line: done. A profile save is cheap (0.07 s, beside play, no frame cost seen), but the game merges requests only while a save is running: one request per change costs one save per change, and a request on every frame keeps the profile saving about 12 times a second. By 1.4, BEAST debounces: it asks for a save once changes have stopped for 4 s, and at most 30 s after the first unsaved change (spec 2.30, 2.65, 4.12d).

8.2. Session (2026-12-03, Steam build 27037565, game 1.0.13.1063945):

| Item | Result |
|---|---|
| Installed | From `phase0/x18` `70d7834`: BEASTLab 0.4.0 (`Main.ovl` `fd4b8ef6b43c`, `UI` `a1fd531c8d0c`), SaveTest 0.1.0 (`Main.ovl` `df5dafc5c4fa`). PZ2QoL and PZ2Guardian out (equal to `PZ2QoL-91e3eb9-S7` and `PZ2Guardian-1.2.2-S1`) |
| Profile backup | `saves-backup\player-S8`, 18,551 bytes, sha256 `0605c046ccc02e43…`, last saved by the game at 07:47:30 |
| Run (Steam log) | 09:26:20 to 09:32:52: one process added and removed, no crash reporter, no new dump |
| Profile after | 18,589 bytes, saved at 09:32:43 (the quit). No message about a damaged profile |
| Quit traces | Both quit steps reported (`at quit: 1 OnPrepareToShutdown`, `2 Shutdown hook`); the clipboard after the quit is kept in the agent's scratch folder |
| Restored | Both packs removed; PZ2QoL and PZ2Guardian copied back, sha256 equal |

8.3. By case (all `ok`, counted by the class wrappers; no save failed):

| Case | Main menu | Park |
|---|---|---|
| a: 50 requests in one frame | 1 save (49 merged); save 0.07 s | 1 save (49 merged); save 0.09 s |
| b: a request every frame for 10 s | 600 requests, **121 saves**, back to back (one frame, 0.02 s, between a save's end and the next start); saves 0.07–0.08 s | 639 requests, **111 saves**, back to back (0.01–0.02 s); saves 0.06–0.10 s |
| c: Auto-like, 14 requests over 24 s | 14 saves (the end request merged into a follow-up save); saves 0.07–0.12 s | 14 saves, as on the main menu; saves 0.06–0.11 s |
| Longest frame in the case (3 s quiet before it) | a 22 ms (25), b 44 ms (211), c 30 ms (26) | a 39 ms (35), b 40 ms (38), c 40 ms (37) |

8.4. Findings:
- a. The engine runs the save scheduler (`ScheduledSaveAdvance`) once a frame, on the main menu and in a park (10,012 calls in 10,013 frames; 10,788 in 10,789).
- b. A save takes 0.06–0.12 s (mean 0.07 over 267 saves). Starting one costs at most 0.2 ms of the frame; the write runs beside play.
- c. Merging happens only during a save. Requests made while a save runs become one follow-up save, which starts on the next frame after it ends. So a steady stream of requests keeps the profile saving without pause, and requests 2 s apart each cost a save.
- d. Frames: during the cases, no longest frame was more than 4 ms over the quiet time before it, below 1.4's 5 ms. One comparison is weak: the main menu's quiet time before case b held a 211 ms frame, and case b's 44 ms longest frame is above the main menu's other cases (22–30 ms). The decision rests on c, not on frames.
- e. The game's `SavePlayer` hook ran once for every save (267), in the frame the save started, after the start call. None ran outside a save.
- f. Saving was never suspended: no wanted save was held back on the main menu or in a park.
- g. The game's own requests: 3 in about 3 minutes on the main menu, 1 when the park opened, and 2 while quitting (one save, finished before `OnPrepareToShutdown`). Totals at quit: 1,373 requests (6 the game's), 267 saves, 0 failed.
- h. The owner quit straight from the park: the park was still the current world at 349.3 s, 4.1 s before `OnPrepareToShutdown`, too short for a trip to the main menu. The game's two quit requests came after that. Which game code asked is not known, and a quit from the main menu was not seen. This is the only quit 4.12d's quit rule rests on, so the spec now asks for a save itself when the world ends (4.12d) and leaves one check open (5.7).

8.5. Outside the test:
- a. The reporter's folder held two dumps from play before the session (2026-12-02 21:56 and 2026-12-03 07:47, both with PZ2QoL and PZ2Guardian installed). They are not from S8. Copied to `C:\Users\Rowl\PZ2CrashDumps`.
- b. The owner sees PZ2QoL's "Autosave failed" now and then in normal play. That is a park autosave (`api.save.RequestAutosave`), a different path from the profile saves counted here. Not investigated in S8.

8.6. After the session (review of PR #8): SaveTest 0.1.1 clears its "inside the start call" flag on the next scheduler call if the game's start call raises (0.1.0 left it set, so later `SavePlayer` hooks would have been miscounted). No start call raised in S8 (267 saves, none failed), so the results stand. `test_x18.lua` checks it: session 336, incall 335, noclass 326, error 338.
