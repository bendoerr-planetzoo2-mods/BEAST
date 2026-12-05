# Session S22: phase 2's failure paths and three quit paths

Status: **runbook, not run.** Phase 2 plan step 12 (G6, G10, G12). Run by the agent with computer use once this runbook is reviewed. Results go in section 8.

## 1. Bottom line

1.1. S22 forces every failure path phase 2 adds, beside phase 1's (S19), with FailTest 0.2 (plan step 9, `lab/p1/FailTest`), and quits on three paths. Three starts:

| Start | Path | Forced | Quit |
|---|---|---|---|
| 1 | Main menu, park, Trading & Storage | All 14 FailTest mods. FailCorrupt breaks its own record and FailMigrate plants a version 1 record, both after BEAST's first save | From the park's menu |
| 2 | Main menu only | The next load sets both records aside, reports them, and starts both mods empty | From the main menu |
| 3 | Main menu, park, Exit to Main Menu | FailCorrupt's record from start 2, broken again, set aside as the newest copy | From the main menu, with the park kept |

1.2. It answers:

| # | Question | Plan |
|---|---|---|
| F1 | A hook that throws (before, and an around before `fnNext`) is switched off after 3 errors, and the game's function still runs | G10, 4.10a |
| F2 | A tick far over its budget is switched off for the run | G10, 4.11, 3.3 |
| F3 | A `Set` over a slot's budget is refused and logged | G6, 4.12 |
| F4 | A slot with a bad checksum, and one whose migration throws, are set aside unchanged, reported, and the mod starts empty; a second bad slot keeps the first copy and replaces the newest | G6, 4.12c, 3.12 |
| F5 | Phase 1's mod-level failure paths still behave as in S19 | C1, C3, C5–C7 (phase 1) |
| F6 | The other mods carry on: Gene Lens's badges, BEAST Debug | G10 |
| F7 | Clean quits on three paths, no crash, the profile restored at the end | G12 |

## 2. Builds (agent)

2.1. From `main` at the run's commit: BEAST, BEAST Debug 0.2.0, FailTest 0.2.0 (`lab/p1/FailTest`), and Gene Lens 0.2 (`bendoerr/GeneLens` `main`). Each built with `tools/build_pack.py`; BEAST's, Gene Lens's and the lab's tests pass first.

2.2. **FailTest 0.2's mods and the lines expected** (the offline test `tests/test_failtest.lua` checks the same lines):

| Mod | Fails by | Expected in BEAST's log |
|---|---|---|
| FailNeeds | `needsBEAST = "0.2"` | `skipped mod FailNeeds: needs BEAST 0.2.0 or a newer 0.x; this is BEAST 0.1.0` |
| FailOddUI | overlay not named `<Pack>UI` | `skipped mod FailOddUI: overlay "FailTest/UI/FailOtherUI" is not <Pack>/UI/<Pack>UI …`; never asked for |
| FailGonePack | overlay of a pack that isn't loaded | `skipped mod FailGonePack: overlay "FailGone/UI/FailGoneUI": no content pack FailGone is loaded …` |
| FailOnPage | `onPage` throws | `onPage (hub) failed: …FailOnPage: a deliberate error in onPage` |
| FailHang | its import never settles | its `fail` line after 10 s |
| FailThrow | its script throws as it loads | `fail` with `FailThrow: a deliberate error as the script loads` |
| FailRender | its badge's `render` throws | `fail` once, then `badge boom switched off after 3 errors` |
| FailAfter | loads after FailHang | `loaded after FailHang's import was given up on` |
| FailHook | a before hook on `GameHelpers.ModeHelper.Advance` that throws | `FailHook: a deliberate error in a before hook`, then `FailHook's hook on GameHelpers.ModeHelper.Advance switched off after 3 errors` |
| FailAround | an around on the same function that throws before `fnNext` | `FailAround: a deliberate error before fnNext`, then `FailAround's hook on GameHelpers.ModeHelper.Advance switched off after 3 errors` |
| FailTick | a 0.45 ms tick on a 0.15 ms budget | `tick switched off for this run: over twice its budget of 0.15 ms` |
| FailBudget | a 200-character `Set` on a 40-character slot | `FailBudget: store Set refused: over budget: …` |
| FailCorrupt | breaks its record's checksum at a world event, after BEAST's first save | start 1: `FailCorrupt: broke my record's checksum on purpose …`; start 2: `store: slot set aside as the first copy, … checksum …. The mod starts empty` |
| FailMigrate | plants a version 1 record; its `migrate` to 2 throws | start 1: `FailMigrate: planted a version 1 record …`; start 2: `FailMigrate: a deliberate error in migrate` and the slot set aside |

2.3. `GameHelpers.ModeHelper.Advance` runs every frame in a park (S3, 2.51), so FailHook and FailAround fail only once a park is open. FailCorrupt's record exists only after BEAST's first paced save (4.12d, about 4 s after the load's `Set`), so its break comes at the first world event after that: the main menu's `hub-open` (about 30 s in, S21) or the park's open (Kitten on #38).

## 3. Before the session (agent; game closed)

| Step | Do | Check |
|---|---|---|
| 3.1 | A game lock note in the notes folder (`GAME-IN-USE-beast-S22`) | No other session's note says IN USE |
| 3.2 | Copy `Saves\player` to `Helix\cache\saves-backup\player-S22` | sha256 equal |
| 3.3 | The owner's PZ2QoL and PZ2Guardian stay out (`beast_session_mods.py check`: not installed) | Both not installed |
| 3.4 | Move every mod folder in `ovldata` to `Helix\cache\removed-mods\S22-<name>`, sha256 checked; install 2.1's four packs | `ovldata` holds the game's folders and the four packs; installed sha1 equal to the builds |

## 4. The starts (agent, computer use)

4.1. **Start 1.** Launch; Continue on the mods notice. On the main menu, 40 s (past BEAST's first save and the `hub-open`). Franchise, Halcyon Kalahari Cradle #2, Travel. In the park, 30 s (FailHook, FailAround and FailTick fail). Animal Trading & Storage, Trading tab: Gene Lens's badges on every row; no FailRender badge. Open BEAST Debug, **Copy** (the log) and **Copy BEAST data** (the slots); read and save each. Close Trading & Storage; quit from the park's menu.

4.2. **Start 2.** Launch; Continue. On the main menu, 40 s. BEAST Debug: **Copy**, **Copy BEAST data**, read and save; the Mods view's store lines for FailCorrupt and FailMigrate. Quit from the main menu (no park).

4.3. **Start 3.** Launch; Continue. On the main menu, 40 s. Franchise, the zoo, Travel; in the park, 20 s; Esc, **Exit to Main Menu** (the park stays loaded, spec 2.82). On the main menu, 10 s. BEAST Debug: **Copy**, **Copy BEAST data**, read and save. Quit from the main menu.

4.4. After each quit (as S21 6.1): the Steam log's app stop, both crash folders (`%LOCALAPPDATA%\CrashDumps`, `%LOCALAPPDATA%\Temp\Frontier`), the profile's size. At each start, the Franchise lists the owner's zoos; if not, quit, restore `player` from `player-S22` (sha256), and end the session (4.5).

4.5. **The end, or an abort.** Remove the four packs; put 3.4's folders back from `removed-mods\S22-*` (sha256). **Restore `player` from `saves-backup\player-S22` (sha256):** FailCorrupt's and FailMigrate's records and their set-aside copies stay in the profile otherwise (Kitten on #38). The owner's mods stay out until phase 2 is done (owner). The lock note to DONE with the reason.

## 5. Pass

| Q | Pass |
|---|---|
| F1 | Start 1 has both deliberate-error lines and both `switched off after 3 errors` lines; the park runs on (guests move, the clock runs) |
| F2 | Start 1 has FailTick's `switched off for this run` line; the game runs on |
| F3 | FailBudget's `Set refused: over budget` line every start; its slot stays empty |
| F4 | Start 2 sets FailCorrupt's and FailMigrate's slots aside (`first copy`) with their reasons, and both mods start empty; Copy BEAST data shows `_aside.FailCorrupt.first` and `_aside.FailMigrate.first` unchanged. Start 3 sets FailCorrupt's start-2 record aside as the `newest` copy, and `first` is still start 1's |
| F5 | Every phase 1 line of 2.2, as in S19 |
| F6 | Gene Lens's badges on every Trading row in start 1; BEAST Debug's Copy works in every start |
| F7 | Three clean quits on the three paths; no new dump; after 4.5, `player` equals `player-S22` (sha256) |

## 6. Open before the run

6.1. Whether the main menu's `hub-open` comes after BEAST's first save in every start (S21: save at 7 s, `hub-open` at 30 s). If it comes first, FailCorrupt breaks its record at the park's open instead; start 1 visits a park for that reason.

6.2. Start 3's "newest copy" needs FailCorrupt's record from start 2 broken in start 2. Start 2 has a `hub-open` after its first save, so it should be.

## 7. Notes

7.1. Raw files go to the notes folder `2026-12-05_S22_raw` (or the run's date).

## 8. Results

Not run.
