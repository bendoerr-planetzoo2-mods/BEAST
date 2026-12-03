# Session S11: how long Lua takes to fetch animal data from the game (X19)

Status: planned 2026-12-03; waiting for the owner's OK to install. Spec order 5.6, step 7.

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

Not run yet.
