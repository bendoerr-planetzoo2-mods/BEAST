# Session S11: how long Lua takes to fetch animal data from the game (X19)

Status: run 2026-12-03 (S11, two starts; S11b, two starts). X19 done (9.5). The quit crashes of S9 and S11 stopped with lab 0.5.2 (9.4a); the cause is not proven. Spec order 5.6, step 7.

## 1. Bottom line

1.1. S9 timed two of three steps:
- a page reading the screen: about 57 to 73 µs a row (spec 2.66);
- Lua sending data it already holds: a table costs 6.5 to 9 µs an animal (2.67).

The missing step is Lua getting the data from the game in the first place. Without it, spec 5.4d can't choose between "pages read the screen" and "Lua fetches and sends tables" for data the screen shows. X19 times that step.

1.2. A test pack, FetchTest (`lab/x19`), adds one lab button: **X19: time Lua's fetches**. It runs where it is pressed and times each measurement 5 times, one per frame, with gaps between:

| Where | What Lua does | As in |
|---|---|---|
| Park | Lists the habitat animals (`animalsDataHelpers:GetAllAnimalEntities`) | PZ2QoL's Kin |
| Park | Gets their list data, name, species, age and so on (`animals:GetUIAnimalListDataForIDs`), all at once and in 50s | Kin, and the game (50 a call) |
| Park | Gets their genes (`animals:GetGenes`) | Kin |
| Park | Gets their parents (`animals:EntityIDToAnimalGUID`, `animals:GetParents`) | Kin |
| Park or hub | Reads each game list on screen from Lua (`api.ui2.GetDataStoreContextAsTable`): the park's Animals list, Storage, the Market | PZ2QoL's Lister |

1.3. One start, about 5 minutes: a run in Halcyon Kalahari Cradle #2 with the Animals list open, then a run in Animal Trading & Storage with the Storage tab open.

1.4. How the results decide (written before the session):

| Result | Then |
|---|---|
| Lua's fetch (list data + genes) plus the table send (2.67) costs less per animal than the page's screen read per row (2.66) | 5.4d changes: for data the screen shows too, BEAST's data layer fetches in Lua and sends tables, still at most 5 ms a frame |
| It costs more | 5.4d stands: pages read screen lists in slices |
| `GetDataStoreContextAsTable` costs less per row than the page's `getValue` reads | Lua reading the screen's lists is a third way, kept for settled lists only (1.5) |

1.5. **Risk.** `GetDataStoreContextAsTable` crashed the game natively when PZ2QoL called it while the game was rebuilding the Storage list after a sale (PZ2QoL `lister.lua`, October). FetchTest guards against that:
- it reads only when the button is pressed with the list open and still;
- it finds the list again right before each read, and reads only a list the game made (`GetNoCreateDataStoreContext`);
- it copies the results to the clipboard before its first read.

1.6. **Also reported: the game's Lua number types.** cobra-tools' Lua uses 32-bit floats (it prints 0.07 as `0.0700000002980232`). If the game's does too, that explains why S9's JSON was about 10% bigger than expected: each gene printed with a long tail. FetchTest's Setup prints how 0.07 looks in the game's Lua.

## 2. What is installed

| Pack | What it does |
|---|---|
| BEASTLab 0.5.1 | As merged (`main` `b973d67`): results panel, panel buttons, tick |
| FetchTest 0.1.0 (`lab/x19`) | The button and the measurements in 1.2. Reads only: writes nothing to saves, the profile or the DataStore |

2.1. Checked before install:
- **Build:** `tools/build_pack.py` passes: it compiles, uses no bare globals, and its OVL round-trips (`Main.ovl` `74841844a79c`).
- **Offline test:** `lab/tests/test_x19.lua` (32 checks). Its stand-in calls cost a set time per animal or row, so the per-animal figures can be checked. It covers:
  - the park run's per-animal numbers (list data at once and in 50s, genes, parents) and the Animals list read per row;
  - the copy before the first read;
  - one read every 16 frames, never two in a frame;
  - the longest Lua frame against the quiet time;
  - lists not on screen reported, not read;
  - a list the game drops during the run reported and not read;
  - nothing created in the DataStore;
  - no animal calls in the hub;
  - refusals, a missing world API, and a world change stopping a run.
- The other lab tests still pass.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game; any crash reporter closed | `PlanetZoo2.exe` not running |
| 3.2 | Compare PZ2QoL with `removed-mods\PZ2QoL-91e3eb9-S7` and PZ2Guardian with `PZ2Guardian-1.2.2-S1`; take both out | sha256 equal |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S11` | sha256 equal |
| 3.4 | Build and install BEASTLab and FetchTest | Build checks pass |

## 4. In game (owner)

New lines appear at the bottom of the panel. A run's line is updated where it first appeared, so its "done" sits above the lines that run added.

| Step | Do | Wait for |
|---|---|---|
| 4.1 | Launch. On the main menu, wait for the lab panel | the lines `X19 · setup` (ok, "FetchTest 0.1.0: Setup at …") and `X19 · lua numbers` (info, "0.07 prints as …") |
| 4.2 | Open Halcyon Kalahari Cradle #2. When it has loaded, wait 30 s | — |
| 4.3 | Open Zoo management → Animals list. Leave it still for 5 s (no scrolling or sorting) | — |
| 4.4 | Press **X19: time Lua's fetches** and leave everything still | a new line `X19 · run (park)`, info "run #1 started at …"; then the **same line** turns **ok**: "run #1: done at …" (about 30 s). The lines `X19 · animal api (park)`, `X19 · animal genes and parents (park)` and `X19 · lua list park animals (park)` appear below it |
| 4.5 | Close the Animals list. Open Animal Trading & Storage, go to the **Storage** tab, and leave it still for 5 s | — |
| 4.6 | Press **X19: time Lua's fetches** again and leave everything still | a new line `X19 · run (hub)`, info "run #2 started at …"; then the same line turns **ok**: "run #2: done at …" (about 10 s). The line `X19 · lua list storage (hub)` appears |
| 4.7 | Go to the **Trading** tab (the Market), leave it still for 5 s, press the button again | the same line `X19 · run (hub)` shows "run #3 started", then **ok** "run #3: done at …"; the line `X19 · lua list market (hub)` appears |
| 4.8 | Press **Copy results**, paste into chat, then quit to the desktop | — |

4.9. If the game freezes or closes during a run, paste the clipboard into chat: it holds the results up to the run's first list read.

4.10. If a run line says "interrupted" (the world changed), press the button again where you are.

## 5. After the session (agent)

5.1. Read the Steam log and the crash folders.

5.2. Remove both packs, and put PZ2QoL and PZ2Guardian back (sha256).

## 6. Pass

| Check | Pass |
|---|---|
| Park run | `X19 · run (park)` ok; the animal lines and the Animals list line ok |
| Hub runs | `X19 · lua list storage (hub)` and `market (hub)` ok |
| Numbers | `X19 · lua numbers` shows how the game's Lua prints 0.07 |
| Quit | Clean (Steam log), no dump |

## 7. Afterwards

Results go here (section 8) and in the spec: a fact for the fetch costs, 5.4d (by 1.4), 5.7, and the number types if they differ from what Lua normally uses.

## 8. Results

8.1. Bottom line so far, from two starts (2026-12-03, 12:43 to 12:58):
- **Lua reads the game's screen lists at 55 to 64 µs a row, and gets every value in the row.** Storage: 245 rows in 13.5 ms. The park's Animals list: 531 to 534 rows in 32 to 34 ms, 106 values a row. The page read only 14 to 21 values a row, at 57 to 73 µs (2.66).
- **The game's Lua numbers are 32-bit floats** (integers 64-bit). 0.07 prints as `0.070000000298023224` with `%.17g` and as `0.07` with `tostring`.
- **The animal API calls were not timed.** Every click in the park came through the hub page's panel, so FetchTest 0.1.0 ran its hub steps (8.4).
- **Both quits crashed**, with the same signature as S9's (8.5).

8.2. Session:

| Item | Result |
|---|---|
| Installed | BEASTLab 0.5.1 (`Main.ovl` `c5f051f5d7d4`, `UI` `2dda15533243`; built from `main` `b973d67`), FetchTest 0.1.0 (`Main.ovl` `74841844a79c`). PZ2QoL and PZ2Guardian out (equal to their backups) |
| Profile backup | `saves-backup\player-S11`, 18,009 bytes, sha256 `ca49885394f3109d…` |
| Start 1 | 12:43 to 12:53:39. Storage runs, then the Market, then the park's Animals list (every click came from the hub page). Crashed at the quit from the park |
| Start 2 | 12:54:18 to 12:58:50. The park first, the Animals list, one click: it came from the hub page too. Crashed at the quit from the park |
| Restored | Both packs removed; PZ2QoL and PZ2Guardian back, sha256 equal |

8.3. Lua reading the game's lists (`GetDataStoreContextAsTable`, median/max of 5):

| List | Rows | Read | A row | Values a row (nested tables) |
|---|---|---|---|---|
| Storage | 245 | 13.5/17.5 ms | 55.2 µs | 94 (14) |
| Park Animals (start 1) | 531 | 33.9/37.2 ms | 63.8 µs | 106 (17) |
| Park Animals (start 2) | 534 | 31.6/35.6 ms | 59.1 µs | 106 (17) |

- a. **Every row had its genes**, under `genetics` in Storage and in the zoo list's own form. A row's keys start `IUCNstatus, age, animalIconSource, appeal, auctionPrice, …` in Storage, and `age, ageShort, animalIconSource, animalType, appeal, canRename, contracepted, …` in the Animals list.
- b. **The cost per value.** About 0.6 µs a value from Lua, against 2.8 to 4 µs a value on the page (2.66). Per row the two cost about the same, but Lua gets five to seven times the values.
- c. **No crash during any read.** Every read was of a still list (1.5).
- d. **The Market result was lost.** A later run's "not on screen" replaced it (fixed in 0.1.1).

8.4. **The clicks came through the hub page.**
- The lab's panel shows on both the hub page and the park page, at the same spot. The hub page lives on while a park is open (2.47).
- In S11 every click in the park arrived from the hub page, in both starts, even before any visit to Animal Trading & Storage. In S8 and S9 the park's clicks came from the park page; why the two pages traded places here is not known.
- FetchTest 0.1.1 takes the place from the game's world instead, and says which page was clicked.

8.5. **The quit crashes.**
- Both dumps match S9's exactly: an access violation reading 0x1d8 at `PlanetZoo2.exe+0x1d3a3da`, on a game worker thread (`fTask W1`, `W2`), with the park world deactivating and no Lua running. Kept as `C:\Users\Rowl\PZ2CrashDumps\2026-12-03_125339_S11quit_3d60502d.dmp` and `…_125850_S11quit_f45d4764.dmp`.
- So far three of three quits from a park with lab 0.5.x installed crashed: S9 (0.5.0 with SpeedTest) and S11 (0.5.1 with FetchTest, twice). The quits with lab 0.4.0 (S8) or without the lab (S10, three times) were clean.
- FetchTest uses none of 0.5's page services. So the suspect is something 0.5 does on its own: it keeps strong references to the page objects (`tListening`, `Results.tPages`), which keeps the park's page object alive after the game drops it. Kitten flagged those references on PR #9.
- **Lab 0.5.2 holds both weakly.**

## 9. S11b: the animal calls, and the quit with lab 0.5.2

9.1. Installed: BEASTLab 0.5.2 and FetchTest 0.1.1 (built from `phase0/x19`). Checked offline:
- `test_lab.lua` (71 checks): the weak tables, and a page nothing else holds is let go.
- `test_x19.lua` (34 checks): a click from the hub page in a park world starts a park run; a later "not on screen" keeps an earlier result.
- The other lab tests still pass.

9.2. **Reading the quits:**
- **Two clean quits from a park:** the strong references were very likely the cause. 0.5.2 stays.
- **A crash:** lab 0.5 does something else wrong. The next check is the same steps with lab 0.4.0, which FetchTest can use too: it needs only buttons and the tick.

9.3. Steps (owner). New lines appear at the bottom; a run's line is updated where it first appeared:

| Step | Do | Wait for |
|---|---|---|
| 1 | Launch. On the main menu, wait for the lab panel | `X19 · setup` (ok, "FetchTest 0.1.1: Setup at …") |
| 2 | Open Halcyon Kalahari Cradle #2; when it has loaded, wait 30 s | — |
| 3 | Zoo management → **Animals** list; leave it still for 5 s; press **X19: time Lua's fetches**; leave everything still | a new line `X19 · run (park)`, info "run #1 started at … in world sandbox (clicked on the … page)"; then the **same line** turns **ok**: "run #1: done at …" (about 30 s). Below it: `X19 · animal api (park)` and `X19 · animal genes and parents (park)`, both ok |
| 4 | Press **Copy results**, paste into chat | — |
| 5 | Quit to the desktop **from the park's menu**. Say whether the game closed cleanly or the crash reporter appeared | — |
| 6 | Launch again, open the same park, wait 30 s, quit from the park's menu again. Say how it closed | — |

9.4. **Results (2026-12-03, 13:05 to 13:12).** Installed: BEASTLab 0.5.2 (`Main.ovl` `3095194ddfa9`), FetchTest 0.1.1 (`Main.ovl` `65fbfdcc97a8`), from `phase0/x19` `8673336`. Profile backup `player-S11b` (17,877 bytes). The click again came from the hub page, and FetchTest 0.1.1 ran the park run from the world, as intended.

| Animal calls, Kalahari Cradle #2 (540 habitat animals; median/max of 5) | Time | An animal |
|---|---|---|
| List the habitat animals (`GetAllAnimalEntities`) | 0.91 ms | 1.7 µs |
| List data (`GetUIAnimalListDataForIDs`), all at once; 50 fields a record | 8.85/16.75 ms | 16.4 µs |
| List data in 50s (Kin's and the game's way) | 11.12/12.53 ms | 20.6 µs |
| Genes (`GetGenes`) | 4.73/5.46 ms | 8.8 µs |
| Parents (`EntityIDToAnimalGUID` + `GetParents`) | 2.03/4.13 ms | 3.8 µs |
| The Animals list from Lua (`GetDataStoreContextAsTable`, 541 rows, 106 values a row) | 31.42/38.44 ms | 58.1 µs |

- a. **Two quits from the park, both clean:** 13:09:03 and 13:12:12. One process each, no crash reporter, no new dump. With 0.5.0 and 0.5.1 every such quit crashed (3 of 3). The crashes stopped with 0.5.2, but the cause is not proven:
  - the counts could split this way by chance about 1 time in 10;
  - the second start did nothing in the park, and FetchTest changed too;
  - the game's `ViewWrapper.Shutdown` destroys the view and clears `view`, so a held wrapper is an empty shell, not a live page.

  A revert would settle it: lab 0.5.1 with FetchTest 0.1.1, the first start's steps. 0.5.2 stays either way (spec 4.18).
- b. **The longest Lua frame during the run was 521 ms, against 543 ms in the quiet time before it.** The park was still settling. The steps themselves are 1 to 17 ms each (the table).

9.5. **The decision (1.4):**

| Question | Result | Then |
|---|---|---|
| Lua's fetch plus the table send against the page's screen read, per animal | Lua: list data 16–21 µs + genes 9 µs ≈ 25–30 µs, + a send trimmed to about 21 values 6.5–9 µs (2.67) ≈ **32–39 µs**. Lua sending a whole 50-field record: not measured (plausibly 2.5 times the send, about even with the page). Page: **43 µs** a row with `getValues` (the method 4.17 chose; S9 9.3: 24% under `getValue` per field's 57 µs) | **5.4d changes for parks, for reach more than speed:** the data layer fetches animals with the game's animal calls and sends tables trimmed to the fields pages use, also for data the screen shows, at most 5 ms a frame (about 125 animals). Lua reaches animals off screen and every value, in one fetch for all mods; on speed it is a little faster trimmed and about even whole |
| `GetDataStoreContextAsTable` against the page's reads, per row | 55–64 µs a row with every value (94–106), against 57–73 µs for 14–21 values | About equal per row; five to seven times cheaper per value. A third way, for still lists only (its crash risk, 1.5). The hub's lists (Storage, Market) have no animal calls behind them (storage animals aren't in the park), so the page reads them in slices, or Lua reads a still list |

9.6. **The game's Lua numbers are 32-bit floats** (8.1). With `%.14g` or `%.17g` every value carries a long false tail (0.07 becomes `0.070000000298023`). A 32-bit float needs 9 significant digits to read back exactly. So a mod writes numbers that are stored, compared or read back (profile data, genes matched between mods) with `%.9g`, and uses `%.7g` only for display.
