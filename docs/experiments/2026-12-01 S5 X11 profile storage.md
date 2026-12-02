# Session S5: how much mod data the player profile holds (X11)

Status: ready; needs the owner's explicit OK, because it writes to the owner's real player profile (spec 5.3). Spec order 5.6, step 4.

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

To fill in after the session.
