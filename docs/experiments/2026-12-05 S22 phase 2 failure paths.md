# Session S22: phase 2's failure paths and three quit paths

Status: **run 2026-12-05** (20:40–20:54 UTC), by the agent with computer use; results in section 8. Phase 2 plan step 12 (G6, G10, G12). **F1–F7 all met:** every failure path reported and contained, three clean quits on the three paths, the profile restored.

## 1. Bottom line

1.1. S22 forces every failure path phase 2 adds, beside phase 1's (S19), with FailTest 0.2 (plan step 9, `lab/p1/FailTest`), and quits on three paths. Three starts:

| Start | Path | Forced | Quit |
|---|---|---|---|
| 1 | Main menu, park, Trading & Storage | All 14 FailTest mods. FailCorrupt breaks its own record and FailMigrate plants a version 1 record, both after BEAST's first save; the park quit's save writes both (2.83) | From the park's menu |
| 2 | Main menu, park, Exit to Main Menu | The load sets both records aside (`first`), reports them, and starts both mods empty. FailCorrupt writes a new record and breaks it again, FailMigrate plants again; the pause menu's save on the exit writes both (2.82) | From the main menu, with the park kept |
| 3 | Main menu only | The load sets both start-2 records aside as the `newest` copies; `first` stays start 1's | From the main menu |

1.2. **Why this order** (Kitten on #44): FailCorrupt's break and FailMigrate's plant change the profile in memory only, and mark nothing unsaved, so BEAST's own world-close save doesn't write them (`beast.store.lua`: it saves only with unsaved changes). They reach disk only with the next save that writes the profile: the park quit (2.83) or the pause menu's save on Exit to Main Menu (2.82). A quit from the main menu saves nothing (2.83). So each start that breaks a record must end on a path that saves.

1.3. It answers:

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
| FailCorrupt | breaks its record's checksum at a world event, after BEAST's first save | start 1: `FailCorrupt: broke my record's checksum on purpose …`; start 2: `store: slot set aside as the first copy, … checksum …. The mod starts empty`, then the break again; start 3: set aside as the `newest` copy |
| FailMigrate | plants a version 1 record; its `migrate` to 2 throws | start 1: `FailMigrate: planted a version 1 record …`; start 2: `FailMigrate: a deliberate error in migrate`, the slot set aside as the `first` copy, then planted again; start 3: set aside as the `newest` copy |

2.3. `GameHelpers.ModeHelper.Advance` runs every frame in a park (S3, 2.51), so FailHook and FailAround fail only once a park is open. FailCorrupt's record exists only after BEAST's first paced save (4.12d, about 4 s after the load's `Set`), so its break comes at the first world event after that: the main menu's `hub-open` (about 30 s in, S21) or the park's open (Kitten on #38). The break is in memory only: it reaches disk with the next save that writes the profile, the park quit (2.83) or the pause menu's save on Exit to Main Menu (2.82); a quit from the main menu doesn't save (1.2).

## 3. Before the session (agent; game closed)

| Step | Do | Check |
|---|---|---|
| 3.1 | A game lock note in the notes folder (`GAME-IN-USE-beast-S22`) | No other session's note says IN USE |
| 3.2 | Copy `Saves\player` to `Helix\cache\saves-backup\player-S22` | sha256 equal |
| 3.3 | The owner's PZ2QoL and PZ2Guardian stay out (`beast_session_mods.py check`: not installed) | Both not installed |
| 3.4 | Move every mod folder in `ovldata` to `Helix\cache\removed-mods\S22-<name>`, sha256 checked; install 2.1's four packs | `ovldata` holds the game's folders and the four packs; installed sha1 equal to the builds |

## 4. The starts (agent, computer use)

4.1. **Start 1.** Launch; Continue on the mods notice. On the main menu, 40 s (past BEAST's first save and the `hub-open`). **Clean slate:** BEAST Debug's log has no `set aside` line, and Copy BEAST data shows no `_aside` key and no FailCorrupt or FailMigrate record from before this start, so no leftover from an earlier run can pass as start 1's (Kitten on #44). Franchise, Halcyon Kalahari Cradle #2, Travel. In the park, 30 s (FailHook, FailAround and FailTick fail). Animal Trading & Storage, Trading tab: Gene Lens's badges on every row; no FailRender badge. Open BEAST Debug, **Copy** (the log) and **Copy BEAST data** (the slots); read and save each. Close Trading & Storage; quit from the park's menu.

4.2. **Start 2.** Launch; Continue. On the main menu, 40 s: the load's `set aside` lines, then FailCorrupt's new record and its break, and FailMigrate's new plant. BEAST Debug: the Mods view's store lines for FailCorrupt and FailMigrate. Franchise, the zoo, Travel; in the park, 20 s; Esc, **Exit to Main Menu** (the park stays loaded, spec 2.82); its save writes the break and the plant. On the main menu, 10 s. BEAST Debug: **Copy**, **Copy BEAST data**, read and save; note whether the profile save count moved on the exit (as S20 did) and FailCorrupt's `sum` in Copy BEAST data. Quit from the main menu, with the park kept.

4.3. **Start 3.** Launch; Continue. On the main menu, 40 s. BEAST Debug: **Copy**, **Copy BEAST data**, read and save; the Mods view's store lines. Quit from the main menu (no park).

4.4. After each quit (as S21 6.1): the Steam log's app stop, both crash folders (`%LOCALAPPDATA%\CrashDumps`, `%LOCALAPPDATA%\Temp\Frontier`), the profile's size. At each start, the Franchise lists the owner's zoos; if not, quit, restore `player` from `player-S22` (sha256), and end the session (4.5).

4.5. **The end, or an abort.** Remove the four packs; put 3.4's folders back from `removed-mods\S22-*` (sha256). **Restore `player` from `saves-backup\player-S22` (sha256):** FailCorrupt's and FailMigrate's records and their set-aside copies stay in the profile otherwise (Kitten on #38). The owner's mods stay out until phase 2 is done (owner). The lock note to DONE with the reason.

## 5. Pass

| Q | Pass |
|---|---|
| F1 | Start 1 has both deliberate-error lines and both `switched off after 3 errors` lines; the park runs on (guests move, the clock runs) |
| F2 | Start 1 has FailTick's `switched off for this run` line; the game runs on |
| F3 | FailBudget's `Set refused: over budget` line every start; its slot stays empty |
| F4 | Start 1 has a clean slate (4.1). Start 2 sets FailCorrupt's and FailMigrate's slots aside (`first copy`) with their reasons, and both mods start empty; Copy BEAST data shows `_aside.FailCorrupt.first` and `_aside.FailMigrate.first` unchanged. Start 3 sets both start-2 records aside as the `newest` copies (FailMigrate's re-plant is expected), and both `first` copies are still start 1's |
| F5 | Every phase 1 line of 2.2, as in S19 |
| F6 | Gene Lens's badges on every Trading row in start 1; BEAST Debug's Copy works in every start |
| F7 | Three clean quits on the three paths; no new dump; after 4.5, `player` equals `player-S22` (sha256) |

## 6. Open before the run

6.1. Whether the main menu's `hub-open` comes after BEAST's first save in every start (S21: save at 7 s, `hub-open` at 30 s). If it comes first, FailCorrupt breaks its record at the park's open instead; start 1 visits a park for that reason.

6.2. Start 3's `newest` copies need start 2's break and plant on disk. Start 2 breaks the record at its `hub-open` (after its first save) and plants at the same world event; its Exit to Main Menu then saves the profile (2.82), so start 3 loads both. If the exit's save doesn't move the profile save count, start 3 finds valid records and F4's start-3 half is recorded as not shown, not as a BEAST failure.

## 7. Notes

7.1. Raw files go to the notes folder `2026-12-05_S22_raw` (or the run's date).

## 8. Results

**Run 2026-12-05, 20:40–20:54 UTC, by the agent with computer use.** Builds: BEAST and BEAST Debug from `main` (code `b8e2726`), Gene Lens `eaf54a0`, FailTest 0.2.0 from `main`. Three starts, three clean quits on the three paths, no crash dump. Raw files: notes folder `2026-12-05_S22_raw` (each start's log and BEAST data, wall times).

8.1. **Verdicts: F1–F7 all met.**

| Q | Verdict | Evidence |
|---|---|---|
| F1 | **Met** | Every start: `FailHook's hook on GameHelpers.ModeHelper.Advance switched off after 3 errors (before); last: … FailHook: a deliberate error in a before hook`, and the same for FailAround (`around`, `… a deliberate error before fnNext`). Both at 28.2–28.4 s, on the main menu (8.2 a). The menu, the park and Trading & Storage ran on |
| F2 | **Met** | Every start, at 1.95 s: `FailTick: tick switched off for this run: over twice its budget of 0.15 ms on 20 of its last 30 runs (slowest 0.46 ms)`. The game ran on |
| F3 | **Met** | Every start: `FailBudget: store Set refused: over budget: 211 characters, the budget is 40`. Its slot stayed empty (`0 of 40 characters`) |
| F4 | **Met** | Start 1: a clean slate (no `set aside` line, no `_aside` key; `profile loaded: 4 slots`, FailCorrupt and FailMigrate empty at load), then `FailCorrupt: broke my record's checksum on purpose` and `FailMigrate: planted a version 1 record` at the `hub-open` (29.8 s). Start 2: both slots `set aside as the first copy` (`its checksum is 489e455d; the record says 00000000`; `its migration from version 1 threw: … FailMigrate: a deliberate error in migrate`), both mods started empty, then broke and planted again. Start 3: both `set aside as the newest copy`; Copy BEAST data lists `first` and `newest` for each, the `first` copies unchanged |
| F5 | **Met** | As in S19: `skipped mod FailNeeds: needs BEAST 0.2.0 …`; FailOddUI and FailGonePack skipped, their overlays never asked for; `onPage (hub) failed: … FailOnPage …` (and `(park)`); FailHang `timed out after 10000 ms`; FailThrow `FailThrow: a deliberate error as the script loads`; FailAfter `loaded after FailHang's import was given up on`; `4 of 6 mods loaded on the hub page`; FailRender `badge boom: … (call 1)`, then `switched off after 3 errors` on Trading |
| F6 | **Met** | Start 1: Gene Lens's badges on every Trading row and no FailRender badge; Gene Lens's dim setting loaded from the profile (`below 60`). BEAST Debug's Copy and Copy BEAST data worked in every start |
| F7 | **Met** | Start 1 quit from the park's menu; start 2 quit from the main menu with the park kept (after Exit to Main Menu); start 3 quit from the main menu with no park. Each time Steam logged the app stopped within 12 s; no new file in either crash folder. After 4.5, `player` equals `player-S22` (sha256) |

8.2. **Found on the way.**
- a. **FailHook and FailAround fail on the main menu, not only in a park,** as spec 2.36 and 2.49 already say (`ModeHelper.Advance` runs the current mode on the hub and the main menu); runbook 2.3 cited 2.51 (the cached dispatcher) wrongly for a park-only claim. Both switched off about 28 s in, as the hub world opened, which gives 2.49's unknown main-menu rate a floor: at least 3 advances on the hub before `hub-open` (Kitten on #45).
- b. **Exit to Main Menu saves the profile.** In start 2, BEAST's save counter went from call 3 (before the park) to call 8, the last one after the `hub-open` with the park kept. Start 3 loaded what that save wrote (6.2's open question answered; Kitten on #44).
- c. **The break survives BEAST's own saves.** In start 1, six `SavePlayer` calls after the break left FailCorrupt's broken record as it was: nothing marks the slot unsaved, so BEAST never rewrites it (1.2).
- d. **A main-menu-only start still writes the profile** when a mod `Set`s at load: in start 3, BEAST asked for a save at about 6 s and the profile was saved at the main menu (`SavePlayer call 3 … after the world event none`: the **start-up** none, before `hub-open` at about 28 s, not the quit's none of spec 2.83). The profile file changed (17,865 to 17,840 bytes), which shows that a save happened, not the size of BEAST's area (8.2 e has that growing). The game's own quit from the main menu doesn't save (2.83), but a save BEAST asks for at start-up is served (Kitten on #45).
- e. The profile grew by about 220 characters a start from the set-aside copies (349, 573, 797 characters under `tData.BEAST`), as 3.12's "first and newest" bounds it: a fourth start would replace `newest`, not add.
