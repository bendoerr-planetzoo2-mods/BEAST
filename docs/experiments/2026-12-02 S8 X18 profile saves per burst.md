# Session S8: how many profile saves a burst of save requests costs (X18)

Status: planned 2026-12-02; waiting for the owner's OK to install. Spec order 5.6, step 5.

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
| BEASTLab 0.4.0 | As in S7c (main `01dbb8d`): results panel, panel buttons, tick and shutdown services |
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

Not run yet.
