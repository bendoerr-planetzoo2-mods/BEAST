# Session S9: reading data from the screen or from Lua (X14), and the cheapest Lua-to-page format (X15)

Status: planned 2026-12-03; waiting for the owner's OK to install. Spec order 5.6, step 6 (X14 and X15; X16 and X17 follow, 8).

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
| 4.2 | Press **X14/X15: run the speed tests**. Leave the menu alone until `X14 · run (hub)` says ok (about a minute) | `X14 · screen-…` and `X15 · json/chunks/table …` lines fill in |
| 4.3 | Open Animal Trading & Storage. Show the Storage tab for 5 s, then the Market tab for 5 s | Lines `X14 · screen list storage (hub)` and `… market (hub)` |
| 4.4 | Open any park. About 30 s after it has loaded, press the button again; let the park run until `X14 · run (park)` says ok | The same lines for the park |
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

Not run yet.
