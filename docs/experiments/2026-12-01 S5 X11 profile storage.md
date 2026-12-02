# Session S5: how much mod data the player profile holds (X11)

Status: done 2026-12-02 (owner's OK given): X11 passed at every stage (section 8). The game updated between starts 1 and 2. Spec order 5.6, step 4.

## 1. Bottom line

1.1. A test pack, StoreTest (`lab/x11`), writes test data into the game's player profile (`Saves\player`) under BEAST's area, `tData.BEAST` (spec 4.12a): 64 KB, then 256 KB, then 1 MB, one size per start, and reads each back on the next start. Then it checks that data under `tData.BEAST` survives a start without the pack (the removal check, 4.12a, 4.12j). At the end it removes everything it wrote: the profile ends as it began.

1.2. Six starts, about 15 minutes of the owner's time, with two short pauses where the agent swaps packs (game closed).

1.3. Safety: the profile is copied outside the Saves folder first. If anything looks wrong (a message about a damaged profile, settings reset), quit; with the owner's OK the copy goes back. StoreTest stops at the first size that doesn't read back exactly and removes its data (5.3).

1.4. Answers: whether the profile holds 64 KB, 256 KB and 1 MB of mod text that reads back exactly; file size on disk and the game time when the profile has loaded, per stage; whether data a mod left survives a session without that mod (spec 2.29, 4.12a).

## 2. What is installed

| Pack | What it does |
|---|---|
| BEASTLab 0.3.0 | Results panel (it swaps the pages itself: no BEAST this session) |
| StoreTest | Through the game's own pack hooks (2.28, 4.11a): `LoadPlayer` reads the previous stage back and writes the next, then asks for a profile save (`api.save.RequestSaveMainPlayer`); `SavePlayer` counts the saves. Test data: pseudo-random printable text (so the file's own compression can't hide its size) in 4,000-character parts (the save format stores a string's length in 2 bytes; PZ2QoL stores 4,000-character parts), regenerated from a stored seed to check every character |

2.1. Stages:

| Start | StoreTest installed | Reads back | Writes |
|---|---|---|---|
| 1 | yes | — | 64 KB (`tData.BEAST.X11`) and a 4 KB survivor (`tData.BEAST.X11Survivor`) |
| 2 | yes | 64 KB | 256 KB (replacing the 64 KB) |
| 3 | yes | 256 KB | 1 MB |
| 4 | yes | 1 MB | removes X11; the survivor stays |
| 5 | **no** | — | (the game saves the profile without anything that knows `tData.BEAST`) |
| 6 | yes | the survivor | removes it and the empty BEAST area |

2.2. Checked before install: Lua compiles and round-trips (`tools/build_pack.py`). `lab/tests/test_x11.lua` replays the six starts through the game's own load and save path (`MainPlayer` puts `tData` in the saver and takes it back): 17 checks, ending with the profile as it began; its "corrupt" mode changes one character between starts: found ("part 10 differs at character 100"), test data removed, nothing more written, 11 checks.

## 3. Before the session (agent; game closed; owner's explicit OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game | `PlanetZoo2.exe` not running |
| 3.2 | Compare PZ2QoL and PZ2Guardian with the S1 backups; take them out | sha256 equal |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S5` | sha256 equal; size and time recorded (section 8) |
| 3.4 | Build and install BEASTLab and StoreTest | Build checks pass; sha256 recorded |

## 4. In game (owner)

| Step | Do | Expect |
|---|---|---|
| 4.1 | Starts 1 to 4: launch; on the main menu, wait until the panel shows `X11 · profile saves` with "1 since the last write" (or 30 seconds); press **Copy results**; paste into chat with the start number; quit from the menu | Start 1: `X11 · stage 1` wrote 64 KB. Starts 2 to 4: the previous stage `ok`, read back exactly |
| 4.2 | After start 4: tell the agent; it removes StoreTest | — |
| 4.3 | Start 5: launch; wait 30 seconds on the main menu; open a park and exit it again; quit. Nothing to paste | The game saves the profile (the agent checks the file's time) |
| 4.4 | Tell the agent; it puts StoreTest back | — |
| 4.5 | Start 6: launch; wait for `X11 · done`; Copy results; paste; quit | `X11 · survivor` ok, `X11 · done` ok |

4.6. If the game says anything about a damaged or recreated profile, or settings look reset: quit at once and say so. Don't keep playing on a recreated profile (Steam Cloud would upload it).

## 5. Between starts (agent)

5.1. After each start: the profile file's size and time, and the Steam log (clean stop, no crash dump).

## 6. Pass

| Check | Pass |
|---|---|
| Sizes | 64 KB, 256 KB and 1 MB each read back exactly after a restart |
| Profile | The game loads the profile normally on every start |
| Removal | The survivor reads back exactly at start 6, after start 5 saved the profile without StoreTest |
| Clean-up | `X11 · done`; the final profile file is about the size it began |

## 7. After the session (agent; game closed)

As S2 section 7: remove the packs, put PZ2QoL and PZ2Guardian back (sha256), write the results here and in the spec (2.24, 2.29, 4.12b, 4.12e).

## 8. Results

8.1. Bottom line: passed. The player profile held 64 KB, 256 KB and 1 MB of mod text under `tData.BEAST`, each read back exactly after a restart; a 4 KB survivor came through a start without the pack that wrote it; the game loaded the profile normally every start; the profile ended within 35 bytes of its starting size (20,302 against 20,337, on a different build; contents not compared: the file is compressed). A game update between starts 1 and 2 changed nothing for the data.

8.2. Session (2026-12-02):

| Item | Result |
|---|---|
| Builds | Start 1 on 26547737 (1.0.11.1047140); Steam updated the game on launch at 10:14 (a content release): starts 2 to 6 on **27037565**, with a new content pack, `Content1` |
| Installed | From `phase0/x11` `959bbbc`: BEASTLab 0.3.0 (`Main.ovl` `3196a099a6d5`, `UI` `0923082eeb90`), StoreTest (`Main.ovl` `a28be362c013`). PZ2QoL and PZ2Guardian out (equal to the S1 backups) |
| Profile backup | `saves-backup\player-S5`, 20,337 bytes, sha256 `7e8530ab3b91d7a2…` (not needed) |
| Runs | Six starts, each a clean stop in the Steam log; no crash dump |
| Restored | BEASTLab and StoreTest removed; PZ2QoL and PZ2Guardian copied back, sha256 equal |

8.3. By start:

| Start | Build | Read back | Written | Profile saves this start | `player` on disk after |
|---|---|---|---|---|---|
| 1 | 26547737 | — | 64 KB + 4 KB survivor in 3 ms | 2 | 79,417 bytes (from 20,337) |
| 2 | 27037565 | 64 KB exact (3 ms), survivor exact | 256 KB in 11 ms | 3 | 242,623 |
| 3 | 27037565 | 256 KB exact (11 ms), survivor exact | 1 MB in 45 ms | 3 | 897,199 |
| 4 | 27037565 | 1 MB exact (44 ms), survivor exact | X11 removed | 3 | 24,386 |
| 5 | 27037565 | (StoreTest not installed) | — | — | 24,416 (saved 10:48:35 without the pack) |
| 6 | 27037565 | survivor exact | survivor and `tData.BEAST` removed | 3 | **20,302** |

8.4. Findings:
- a. Capacity: at least 1 MB of mod text, in 4,000-character parts, reads back exactly. No limit was reached, so no compression is needed (4.12e). On disk the file grew by about 0.82 bytes per byte of this random printable text (0.83 between stages 2 and 3: (897,199 − 242,623) / (1,048,576 − 262,144)): the game compresses the file itself (2.24). The figure is a property of the test data, not of the game: 94 printable characters carry log2(94)/8 = 0.82 bytes of information each, so the compressor is near ideal here, and this random text is about the worst case for printable text. Real mod data (repeated keys, JSON-like) costs less on disk per character. Budgets (4.12b) are therefore stated in uncompressed characters, the size Lua sees and a mod controls; the disk cost is then at most about 0.83 times the budget, whatever the data looks like.
- b. Round trip: `tData.BEAST` survived a whole start in which no pack knew about it, and the game re-saved the profile meanwhile (2.29 proven): a mod's data stays when the mod is removed and comes back when it is reinstalled (4.12a, 4.12j).
- c. Data written by build 26547737 read back exactly on 27037565: a game update didn't touch it.
- d. Load and timing: the profile had loaded at game time 1.7 to 2.0 s on every start, 1 MB or not; checking 1 MB took 44 ms, writing it 45 ms. After `RequestSaveMainPlayer` the game saved the profile 2 to 3 times within about 28 s (2.30; X18 measures bursts).
- e. The hook route works: StoreTest used only the game's own `LoadPlayer` and `SavePlayer` pack hooks (4.11a).
- f. Unrelated to X11, from the update: the lab's main-menu panel stopped showing on build 27037565 (its patch on `UI.Controllers.FrontEndUI` was applied, but its `Init` wrapper never ran); its park panel still showed (start 5). The lab's clipboard fallback delivered the results of starts 2 to 6. Cause open; see the update check (spec 2.54).

8.5. Changed after the session, from the review of 2026-12-02 (S5 ran `959bbbc`; offline tests, not run in game; matters only if StoreTest is reused):
- a. StoreTest no longer reads "nothing under `tData.BEAST`" as "begin": a constant, `BEGIN`, is true only in the build for start 1. Without it an empty area is reported (`X11 · begin` fail: the survivor lost, or a stage failed earlier) and nothing is written. In S5 a lost survivor at start 6 would have looked like a fresh start 1 and written 68 KB again; it did not happen (the survivor read back).
- b. `X11 · done` is a fail, not ok, when the survivor did not read back.
- c. `test_x11.lua`: 19 checks (session), 13 (corrupt), adding both cases.
