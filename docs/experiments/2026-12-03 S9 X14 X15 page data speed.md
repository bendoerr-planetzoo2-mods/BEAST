# Session S9: reading data from the screen or from Lua (X14), and the cheapest Lua-to-page format (X15)

Status: run 2026-12-03 (S9). X14 and X15 done (9.5); the game crashed at the quit, cause unknown (9.6). Spec order 5.6, step 6 (X14 and X15; X16 and X17 follow, 8).

## 1. Bottom line

1.1. BEAST's data layer (spec 4.17) has two open choices:
- **Where a page gets animal data.** It can read the screen's DataStore itself, or ask Lua for the data. Spec 5.4d says read from the screen unless X14 shows otherwise.
- **How Lua sends data to a page.** The options are one JSON string, JSON in 12 KB chunks (PZ2QoL's Kin today), or a Lua table, which `TriggerEventAtNextAdvance` can carry. PZ2QoL's JSON encoding spikes to 7.5 ms (5.4).

S9 measures both, with the same made-up animals in every case.

1.2. A test pack, SpeedTest (`lab/x14`), adds one lab button: **X14/X15: run the speed tests**. A run works through these cases for 50, 250, 1,000 and 2,500 animals. The animals are shaped like Storage list rows: 17 fields and 4 genes, as PZ2QoL reads them.

| Case | What the page does | Test |
|---|---|---|
| screen-each | Lua writes the animals into a DataStore list; the page reads every field with `DataStore.getValue` (as PZ2QoL does) | X14 |
| screen-batch | The same list, one `DataStore.getValues` per row (genes still one at a time) | X14 |
| json | The page asks; Lua encodes one JSON string and sends it; the page parses it | X15 (and X14's Lua way) |
| chunks | The same JSON in 12,000-character events; the page joins and parses | X15 |
| table | The page asks; Lua sends its table; the page takes what arrives | X15 |

The JSON is about 20 KB, 100 KB, 410 KB and 1 MB for the four sizes (2, 9, 35 and 88 chunks). That covers X15's 10 KB to 1 MB and X14's 50 to 1,000 animals. Each case runs 20 times (5 times at 2,500).

1.3. When no run is going, the page also times reading the game's own lists as PZ2QoL does: Storage and Market on the main menu, and the park's Animals list. These are real lists of whatever size the owner has.

1.4. One start, about 6 minutes of the owner's time: a run on the main menu, a look at Storage and Market, a run in a park, a look at the Animals list, then copy and quit.

1.5. How the results decide (written before the session):

| Question | Result | Then |
|---|---|---|
| X14 | A screen read of 250 rows takes at most 5 ms (5.4b's budget for one frame) | 5.4d stays: pages read data the screen shows from the screen |
| X14 | It takes more than 5 ms | The data layer reads screen lists in slices of at most 5 ms a frame, or asks Lua, whichever the page decode times below show is cheaper |
| X14 | `getValues` is clearly faster than `getValue` per field | The data layer reads rows with `getValues` |
| X15 | The table arrives whole (every field, the nested genes, the right types) and costs the page and Lua least at 1,000 animals | 4.17's format is the Lua table: no JSON encoding in Lua, so no encode spike |
| X15 | The table arrives broken or stalls the game | JSON: one string if a 1 MB string arrives whole and costs no more than chunks; else 12 KB chunks |

1.6. Changed from the spec's method (X14 and X15 "How"):
- X14's Lua way is X15's three formats at the same sizes, so the two tests share one run.
- The screen cases read a list the pack writes, so the sizes are known. The game's own lists are timed too, at whatever size they are (1.3).
- The "time to data" for a Lua way includes the frames an event takes to arrive (a frame or more, by design). The cost to the page is reported apart, as the page decode time and the longest page frame.

## 2. What is installed

| Pack | What it does |
|---|---|
| BEASTLab 0.5.0 | As 0.4.0 (S8), plus page services for test packs: `AddPageScript` (the panel imports the pack's page script), `AddPageEvent` (the lab passes a page event to the pack's handler, once per page object) and `SendToPage` (Lua to the page in a place). The panel's query now also says how many scripts it has imported |
| SpeedTest 0.1.0 | Its page script (`js/mods/speedtest/page.js`, in its own overlay) runs the cases; its Lua writes the DataStore list, encodes and sends the payloads, times its side and reports one line per case. Writes nothing to saves or the profile |

2.1. How it measures:
- **Page side.** Times use `performance.now`.
  - A screen case times one synchronous read of all rows.
  - A Lua case times from the page's ask to the data sitting in a page array, checked: ids add up, every field and gene present. The "page decode" part is the parse, or the join and parse, plus the check.
  - The longest page frame is the longest gap between animation frames during the case, against a quiet time of 30 frames before it.
- **Lua side.** It times the DataStore write (and the delete of the last list), the JSON encoding (and the chunk split), each send call, and the longest Lua frame (the lab's tick) during the case and its quiet time.
- **Copies.** Results are copied to the clipboard before the 2,500 cases, before the 2,500 table case, and at the end of each run. If a big case stops the game, the clipboard holds everything up to it.
- **Run state.** A run belongs to the page it started on. A world change stops it ("interrupted": press again).

2.2. Checked before install:
- `tools/build_pack.py`: both packs compile, use no bare globals, and their OVLs round-trip. BEASTLab `Main.ovl` `eb8cd861056d`, `UI` `cca593717bc0`; SpeedTest `Main.ovl` `dda605321f56`, `UI` `cbc687226adc`.
- `lab/tests/test_x14.lua` (93 checks) covers SpeedTest's Lua:
  - Setup, the overlay, and the page script on the lab's list;
  - the button, and the six page events, listened for once;
  - the DataStore list: rows named `a<i>`, the 17 fields, `genetics/<gene>` with a value, and 6 DataStore calls a row;
  - the three formats: the JSON decoded and compared; full 12,000-character chunks that join back into the same data; the table as sent; sizes held at 2,500;
  - the per-case lines with both sides' numbers, events from another run ignored, the copies, and the end of a run (list deleted);
  - a world change stopping a run, a press off the main menu and parks refused, and the overlay unmapped at quit.
- `lab/tests/test_lab.lua` (65) adds the page services. The earlier tests still pass.
- The browser harness (`lab/harness/BEASTLabFrontend_speedtest.html`, `lab/harness/README.md`) runs the real `panel.js` and `page.js` against stand-ins for the engine, the DataStore and the Lua:
  - the panel imports the page script;
  - a whole run passes: 20 cases, both copies, the run's end;
  - the Storage list is read (120 rows);
  - a table arriving as an object with number keys is handled;
  - a missing answer fails its case after 20 s;
  - a stopped run reports nothing more while the next run finishes. That last check found and fixed a bug.
- What only the game can show: the real DataStore's speed and behaviour, how a Lua table arrives, and the frame costs.

2.3. Risks:
- The 2,500-animal cases put 1 MB through one event, or 15,000 DataStore calls into one frame. That may stall or stop the game. The clipboard copies (2.1) keep the results.
- Nothing is written to saves or the profile, so the profile copy (3.3) is only the routine.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game; any crash reporter closed | `PlanetZoo2.exe` not running |
| 3.2 | Compare PZ2QoL with `removed-mods\PZ2QoL-91e3eb9-S7` and PZ2Guardian with `PZ2Guardian-1.2.2-S1`; take both out | sha256 equal |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S9` | sha256 equal; size and time recorded |
| 3.4 | Build and install BEASTLab and SpeedTest | Build checks pass; hashes as in 2.2 |

## 4. In game (owner)

| Step | Do | Expect |
|---|---|---|
| 4.1 | Launch. On the main menu, wait for the lab panel and the line `lab · page script speedtest/page.js (hub)` ok | A few seconds after the panel shows |
| 4.2 | Press **X14/X15: run the speed tests**. Leave the menu alone until the line `X14 · run (hub)` turns **ok** and reads "run #1: 20 cases, 0 failed, …; done at …" (about a minute). While running, the same line is **info**: "run #1 started at …". Ignore the other ok lines (`setup`, `overlay`, `page (hub)`, each `screen-…` and `json/chunks/table …` case) | The case lines fill in one by one |
| 4.3 | Open Animal Trading & Storage. Show the Storage tab for 5 s, then the Market tab for 5 s | Lines `X14 · screen list storage (hub)` and `… market (hub)` |
| 4.4 | Open the park (Halcyon Kalahari Cradle #2, the slow one). About 30 s after it has loaded, press the button again; let the park run until the line `X14 · run (park)` turns **ok** and reads "run #2: 20 cases, 0 failed, …; done at …". If it ends **fail** ("… N failed"), the run is still over: go on | The same case lines for the park |
| 4.5 | Open Zoo management, Animals list; show it for 5 s | Line `X14 · screen list park animals (park)` |
| 4.6 | Press **Copy results**; paste into chat; quit the game | — |

4.7. If the game freezes or closes during a run, wait for it to end, then paste the clipboard into chat. It holds the results up to the last copy.

4.8. If a run says "interrupted" (the world changed), press the button again where you are.

## 5. After the session (agent)

5.1. Read the Steam log and the crash folders.

5.2. Remove both packs, and put PZ2QoL and PZ2Guardian back (sha256).

## 6. Pass

| Check | Pass |
|---|---|
| Runs | Both runs `ok`: 20 cases each, every case checked |
| Game lists | At least one `screen list` line in each place |
| Quit | Clean (Steam log), no dump |

## 7. Afterwards

Results go here (section 8) and in the spec: facts in section 2, 4.17 (the data layer and the transfer format, by 1.5), 5.4 (targets), and 5.7.

## 8. Next

X16 and X17 remain in step 6. X16 compares page refreshes with mods on and off, and X17 is PZ2QoL's own profile around refreshes. Both need PZ2QoL installed with the profiler build first (5.5). X16's BEAST leg needs GeneLens, so it waits for phase 1.

## 9. Results

9.1. Bottom line: both runs passed (20 cases each, every case checked).
- **X14: reading from the screen is too slow for one frame.** 250 rows take 11 to 16 ms, the owner's 555-animal park list 32 ms, against 5.4b's 5 ms. So BEAST's data layer reads screen lists in slices of at most 5 ms a frame, with `getValues` (about 25% faster than one `getValue` per field).
- **X15: the Lua table is the cheapest way from Lua to a page.** It arrived whole in both places. At 1,000 animals Lua spends 6.5 to 9 ms on the send and nothing on encoding, against 27 to 28 ms to encode JSON. The page needs 0.4 ms against 2.5 to 3 ms. So 4.17's format is the Lua table.
- **The game crashed at the quit** (9.6). The data was already copied. The cause is not known.

9.2. Session (2026-12-03, Steam build 27037565, game 1.0.13.1063945):

| Item | Result |
|---|---|
| Installed | From `phase0/x14` `2ce062f`: BEASTLab 0.5.0 (`Main.ovl` `8238edfa0d9b`, `UI` `cca593717bc0`), SpeedTest 0.1.0 (`Main.ovl` `dda605321f56`, `UI` `cbc687226adc`). The lab's `Main.ovl` hash differs from 2.2's build (`eb8cd861056d`); both extract to the same two Lua files, equal to the committed source (cobra-tools packs a two-file OVL differently from build to build). PZ2QoL and PZ2Guardian out (equal to their backups) |
| Profile backup | `saves-backup\player-S9`, 18,589 bytes, sha256 `acb1521b2fdadff9…`, last saved 09:32:43 |
| Run (Steam log) | 11:00:11 game started; 11:15:46 crash reporter (9.6) |
| Profile after | 18,555 bytes, saved 11:15:35 (the quit), before the crash |
| Order | Main-menu run; the park (Halcyon Kalahari Cradle #2, the owner's slowest zoo); the park run; the Animals list; Animal Trading & Storage, which opens from a park (Storage, Market tabs); Copy; quit |
| Restored | Both packs removed; PZ2QoL and PZ2Guardian copied back, sha256 equal |

9.3. X14, reading the made-up list on the page (one synchronous read of all rows, median ms; main menu / park):

| Rows | `getValue` per value (21 a row) | `getValues` per row (+ 4 genes) | Lua write (6 DataStore calls a row) |
|---|---|---|---|
| 50 | 3.5 / 4.1 | 4.3 / 3.4 | 2.1 / 3.1 |
| 250 | 14.8 / 16.3 | 11.1 / 12.8 | 13.3 / 13.4 |
| 1,000 | 58.2 / 60.6 | 43.3 / 46.2 | 46.9 / 51.8 |
| 2,500 | 146.8 / 148.9 | 110.3 / 116.8 | 120.1 / 123.2 |

- a. **The cost per value.** About 58 µs a row one value at a time (2.8 µs a value) and 44 µs with `getValues`, which returns an object keyed by field name. The same in both places: the cost doesn't grow with the park's load.
- b. **The game's own lists, `getValue` per field, as PZ2QoL reads them:**

| List | Rows | Read (median/max) | A row |
|---|---|---|---|
| Park Animals (Kalahari Cradle #2), 14 values a row | 555 | 31.8/35.5 ms | 57 µs |
| Storage, 21 values a row | 199 | 14.6/31.7 ms | 73 µs |
| Market, 21 values a row | 12 | 0.97/1.36 ms | 81 µs |

  Every value was found.
- c. **The rows appear quickly.** A list written by Lua showed its rows on the page 2 frames after the write.
- c2. **A page read shows in the Lua frame** (added after the session, from the session paste; review of PR #10). In `screen-each 2500`, a 146.8 ms synchronous page read (median) went with a longest Lua frame of 170 ms on the main menu (quiet 26 ms), and 148.9 ms with 205 ms in the park (quiet 57 ms). The Lua write ran before the case's quiet window opened, so those frames belong to the read.
- d. **PZ2QoL's share (for X17).** PZ2QoL reads rows this way, so one full pass over the owner's Storage costs it about 15 ms, and over the park's Animals list about 32 ms.

9.4. X15, Lua to the page (median ms; main menu / park):

| 1,000 animals (455 KB of JSON) | Lua encode | Lua send call | Page decode | Ask to data |
|---|---|---|---|---|
| One JSON string | 26.6 / 28.1 | 0.1 / 0.1 | 2.5 / 3.0 | 32.9 / 77.5 |
| 12 KB chunks (39) | 27.1 / 28.1 | 0.2 / 0.2 | 2.7 / 3.2 | 33.6 / 77.9 |
| Lua table | 0 | 6.5 / 9.2 | 0.4 / 0.4 | 27.7 / 68.8 |

| 2,500 animals (1,140 KB) | Lua encode | Lua send call | Page decode | Ask to data |
|---|---|---|---|---|
| One JSON string | 68.9 / 69.1 | 0.3 / 0.3 | 6.0 / 6.4 | 79.4 / 123.4 |
| Lua table | 0 | 15.8 / 20.3 | 1.0 / 1.0 | 48.5 / 96.8 |

- a. **The table arrives whole.** It came as a page array of objects, with the nested genes and the right types: every trial checked (65 a place). Sending it costs Lua about 6.5 µs an animal on the main menu and 9 µs in the slow park. Encoding JSON costs about 27 µs an animal.
- b. **One JSON string of 1.1 MB arrives whole.** Chunks gain nothing: the same encoding, a slightly slower decode.
- c. **An ask and its answer take one frame.** The answer reached the page before its next animation frame in every trial ("0 frames to data"). At small sizes "to data" was one frame: 17 to 18 ms on the main menu, 46 to 48 ms in Kalahari Cradle #2, whose quiet frames were 50 to 65 ms.
- d. **The worst single frame was not measured cleanly for tables.** SpeedTest 0.1.0 counted the table case's JSON size by encoding the whole set in its first trial, inside the case's window. That adds about 27 ms at 1,000 animals, and 27 + 6.5 (send) + about 17 (a main-menu frame) ≈ 50 ms is the table's longest Lua frame. The page's 50 ms is likely the same frame seen from the page. So these numbers don't show whether tables cost more or less than JSON in their worst frame; the medians favour tables. 0.1.1 counts the size outside the cases (9.8).

9.5. **The decision (1.5).** For 4.17 and 5.4:

| Question | Result | Then |
|---|---|---|
| X14: 250 rows within 5 ms? | No: 11 to 16 ms | The data layer reads screen lists in slices of at most 5 ms a frame: about 60 to 100 rows of 21 values, more if fewer values are read. Asking Lua for data the screen shows was not measured (Lua would first have to gather it), so screen data is read in slices |
| X14: `getValues` faster? | Yes, about 25% from 250 rows | The data layer reads rows with `getValues` |
| X15: the table whole and cheapest at 1,000? | Yes, on both sides | Lua sends mod data to pages as tables, at most about 250 animals a frame (within 5 ms by the medians in 9.4) |

9.6. **The quit crash.** The owner quit from the park after Copy results. At 11:15:46 the game crashed. The dump is kept as `C:\Users\Rowl\PZ2CrashDumps\2026-12-03_111547_S9quit_74476f7f.dmp`, with the reporter log, and parsed.
- a. **What crashed.** An access violation reading address 0x1d8 at `PlanetZoo2.exe+0x1d3a3da`, on a game worker thread (`fTask W4`). The world was `sandbox`, deactivating. No Lua was running, and the mods listed were BEASTLab and SpeedTest.
- b. **Not S7's crash.** S7's view crashes were 0xFDEAD on the Main thread, and an access violation on the Render thread.
- c. **What was new against S7c and S8, whose quits were clean:**
  - SpeedTest's page kept DataStore listeners on the game's own lists (Storage, Market, park Animals). It never released them.
  - It mapped a second overlay.
  - It wrote and deleted big DataStore lists.
- d. **The leading guess.** A listener left on a page that the quit tears down. The game's own components release theirs when they close. The guess is unproven: the owner's game also crashed twice in the 12 hours before, in normal play with PZ2QoL.
- e. **BEAST's rule from now on (spec 4.17).** Release every DataStore listener when its page shuts down.

9.7. Pass (section 6): runs pass; game lists pass; **quit fails** (9.6).

9.8. After the session (review of PR #9). None of these changes the decisions in 9.5:

| Fix | Where |
|---|---|
| The table case's JSON size is counted at that size's write, outside every case window, never in a table trial. The old count put about 27 ms into the table's longest frame (9.4d reworded) | SpeedTest 0.1.1 |
| A run stopped by a world change, or dropped after 600 s, deletes its DataStore list; so do the quit steps. 0.1.0 left it behind | SpeedTest 0.1.1 |
| The page's reads of the game's lists stop as soon as a run starts, and no longer reset the run's frame window | SpeedTest page 0.1.1 |
| The lab forgets a page the game has shut down: no sends to it, no new listeners on it | BEASTLab 0.5.1 |

`test_x14.lua` (100 checks) has new checks for the first two, and they fail against 0.1.0's code. `test_lab.lua` (68 checks) covers the forgotten page. No in-game rerun: the S9 numbers stand except the one sentence in 9.4d.
