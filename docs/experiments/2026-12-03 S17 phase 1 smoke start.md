# Session S17: BEAST's first start in game (phase 1 smoke)

Status: run 2026-12-03 (S17: start 1 twice, then start 2; S17b re-run, section 9). The page layer works on build 27037565, and so do the fail-safe and the dialog route. Four things to fix before step 9, the biggest being the row helper's cost (8.4). Phase 1 plan 3.14 and 9.4: the smoke start after step 8, review point B.

## 1. Bottom line

1.1. BEAST 0.1.0 runs in game for the first time, with ThirdTest as the only mod (no GeneLens yet; plan 9.4). Two starts:

| Start | Build | Shows |
|---|---|---|
| 1 | BEAST 0.1.0 and ThirdTest 0.1.0 | The swap on build 27037565, the list, `beast.js`, the loaded-mods line, a mod's scripts and page event, the row helper on Storage and Market rows, BEAST's log copied, a clean quit from a park |
| 2 | The same, with BEAST's check page silenced (2.2) | Fail-safe stage (c): the game's own pages, BEAST's mods off, one notice through the game's dialog stack (plan 9.7), a clean quit from the main menu |

1.2. Not tested here: speed targets C14 and C15 (S18; S17's timing lines are for information only), BEAST Debug (step 9), GeneLens (step 12), the other stages and failure paths (S19).

1.3. Expected risks. The swap was last seen in game on build 26547737 (S4). The dialog route is offline only. The row helper's box position is copied from PZ2QoL's badge, never seen with BEAST.

## 2. What is installed

| Pack | Source | What it does |
|---|---|---|
| BEAST 0.1.0 | `packs/BEAST` on `phase1/b-pages` | The page layer, the fail-safe, the row helper |
| ThirdTest 0.1.0 | `lab/p1/ThirdTest` | Test equipment: hub and park scripts; a "T3" chip with the animal's first letter on every Trading and Storage row; a page event (ping and pong); a **Copy BEAST log** button bottom right |

2.1. **Checked before install.**
- `tools/build_pack.py` passes for both packs: they compile, use no bare globals, and their OVLs round-trip.
- The offline tests pass. Lua: `test_core`, `test_dispatcher`, `test_overlays`, `test_swap`, `test_failsafe`, `test_thirdtest`. Node: `node --test tests/`.

2.2. **The stage (c) build (start 2).** Copy `packs/BEAST` to a scratch folder named `BEAST`. Replace its `UI/UIGameface/BEAST/check.html` with a page that never sends `OnReady` (the same file without its script). Build from that copy. BEAST's code is unchanged; only its check page stays silent, as if BEAST's overlay didn't serve pages.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game; any crash reporter closed | `PlanetZoo2.exe` not running |
| 3.2 | `beast_session_mods.py out PZ2QoL PZ2Guardian` (notes folder; plan 3.10) | sha256 equal to the backups, then both removed |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S17` | sha256 equal |
| 3.4 | Build and install BEAST and ThirdTest (start 1's build) | Build checks pass; `Win64\ovldata\BEAST\Manifest.xml` and `ThirdTest\Manifest.xml` present |

## 4. In game (owner)

### Start 1: BEAST and ThirdTest

| Step | Do | Wait for |
|---|---|---|
| 4.1 | Launch. Stay on the main menu | Bottom left, small white text for 20 s: **`BEAST 0.1: ThirdTest 0.1`**. Bottom right, a pale blue button **`Copy BEAST log`** |
| 4.2 | Click **Copy BEAST log**. Paste into chat | The button reads **`copied N log lines (M characters)`** for 4 s |
| 4.3 | Open a park (any; Kalahari Cradle #2 if it is quick). Wait for the park's HUD | The park loads as usual |
| 4.4 | Open **Animal Trading & Storage**, the **Storage** tab | Every row has a pale blue chip, **`T3`** and a letter, at the spot where PZ2QoL's score badge sat. The letter is the first letter of the animal's name |
| 4.5 | Scroll the Storage list; sort it by another column | Each chip's letter follows its animal. Say if a chip flickers, goes missing or lags |
| 4.6 | The **Market** tab: scroll, then search for a species | The same chips on Market rows, following their animals |
| 4.7 | Click **Copy BEAST log** (on the Trading screen or the park). Paste into chat | **`copied N log lines`** |
| 4.8 | Quit to the desktop from the park (pause menu, quit, to desktop). Say whether the game closed cleanly | — |

### Between the starts (agent)

Check the Steam log and the crash folders (5.2). Install the stage (c) build of BEAST (2.2); ThirdTest stays.

### Start 2: stage (c)

| Step | Do | Wait for |
|---|---|---|
| 4.9 | Launch. Stay on the main menu | A game dialog headed **`BEAST: mods are off`**, its text starting **`BEAST switched its mods off for this run; the game works as without them. (c) BEAST's check page didn't answer in 180 frames`**. No mods line, no Copy button. Screenshot it, then press **OK** |
| 4.10 | Open **Animal Trading & Storage** from the main menu: Storage, then Market. Scroll and sort | No chips. The game's screens work as usual. No second dialog |
| 4.11 | Quit to the desktop from the main menu. Say whether the game closed cleanly | — |

## 5. After the session (agent)

5.1. **The pasted logs.** Each line holds the number, the time, the level, the source and the text. Look for:

| Line (source: text, first words) | Means |
|---|---|
| `BEAST: BEAST 0.1.0 booted` | Boot ran once (and `database file ran N times` if the file ran again) |
| `BEAST: 1 mods registered from 1 AddBEASTMod entries: ThirdTest 0.1.0` | Registration in `Setup` (C2) |
| `overlays: BEAST's overlay mapped after N frames; check page ready after M` and `1 of 1 mod overlays mapped` | C3 |
| `dispatcher: UI.Controllers.FrontEndUI.Load: …` | Whether `FrontEndUI` loaded before BEAST booted on 27037565 (plan 9.2) |
| `BEAST: swapped the hub page …` and `list pushed to the hub page: 1 mods; onPage called for ThirdTest` | C4, C5 |
| `BEAST: hub page: started: beast.js 0.1.0 …` and `ThirdTest: hub page: loaded: …` | `beast.js` ran and imported ThirdTest |
| `ThirdTest: hub page: info: page event works: pong 1 …` | A mod's `onPage` page event works |
| `BEAST: page work on the hub page: X ms a game frame …` | The row helper's own cost (C14 information only; S18 decides) |
| Any `error` or `warn` line | To explain |

5.2. Read the Steam log `C:\Program Files (x86)\Steam\logs\streaming_log.txt`: for app 3219030, one process added and removed means a clean quit. Check the Frontier CrashDumps folder too. Copy any new dump to `C:\Users\Rowl\PZ2CrashDumps` while the reporter is open, and parse it with `mdmp.py`.

5.3. Remove BEAST and ThirdTest. Put PZ2QoL and PZ2Guardian back with `beast_session_mods.py back BEAST ThirdTest` (sha256).

## 6. Pass

| Check | Pass |
|---|---|
| Swap and list | The hub and park pages swapped; the list pushed and "started" on both (log) |
| Mods line | Seen bottom left on the main menu (4.1) |
| ThirdTest | Its scripts loaded on both pages; its page event answers; Copy works |
| Row helper | Chips on Storage and Market rows follow their animals while scrolling, sorting and searching; no flicker the owner can see |
| Fail-safe (c) | One dialog, naming stage (c); no BEAST page; the game's Trading screens work; no second dialog |
| Quits | Both clean (Steam log), no dump |

A failed check goes in section 8 and the plan's section 9 before step 9 starts.

## 7. Afterwards

Results go in section 8. New spec facts:
- the launcher swap on build 27037565;
- whether `FrontEndUI` loads before BEAST boots;
- the dialog route from Lua (3.13), proven or not;
- where the row box sits on Trading and Storage rows.

These go in the plan's 9a and the PR for review point B.

## 8. Results

8.1. **Bottom line.** BEAST works on build 27037565. It swapped the hub and park pages, pushed the list, ran `beast.js` and loaded ThirdTest on both pages, and ThirdTest's page event and the log copy worked. Stage (c) kept the game's pages and raised one dialog through the game's dialog stack. Three quits were clean. Four things fail and are fixed before step 9:

| # | Finding | Fix |
|---|---|---|
| a | The row helper costs too much (8.4) | Find rows through the game's updates; no page-wide search on every pass |
| b | The dialog's text came out as "Parse error in …" (8.5) | Wrap plain text in `\|…\|`, as the game does |
| c | The loaded-mods line sat on top of the game's own **Build 1.0.13.1063945** label, bottom left, and its 20 s ran out on the first launch before the main menu was up (8.3) | Show it above the Build label, for as long as the label is on screen |
| d | ThirdTest's chip showed `T3 [` | A row's `name` is a text key (`[AnimalNames_…]`), translated only on display. ThirdTest shows a value from the row that is on screen instead |

8.2. **Start 1** (BEAST `cbc60bc` and ThirdTest 0.1.0). The owner launched it twice; the extra quit from the main menu was clean. From the second launch's log:

| Check | Seen |
|---|---|
| Boot | `BEAST 0.1.0 booted` at 1.27 s; the require hook, `GameScript.OnPrepareToShutdown`, `GameScript.OnAdvance` and `UI2.ViewWrapper.Load` hooked "already loaded" |
| Overlays | BEAST's overlay mapped after 1 frame, check page ready after 18. ThirdTest's mapped after 1 frame in `Setup` |
| Controllers | `UI.Controllers.FrontEndUI` loaded at 1.61 s and again at 2.26 s, `HUDUI` at 2.26 s, all after BEAST booted. Each copied BEAST's dispatcher, so the controllers' own `Load`s were left alone (plan 9.2, as designed) |
| Registration | `1 mods registered from 1 AddBEASTMod entries: ThirdTest 0.1.0` at 1.66 s |
| Hub page | swapped at 2.52 s; list pushed at 2.83 s; `beast.js` started 0.8 s after its start, by push, 0 asks; ThirdTest's 2 files in 31 ms; page event answered (pong 1) |
| Park page | swapped at 39.2 s; list pushed at 39.4 s; `beast.js` started 7.2 s after its start (1 ask; 2.53); ThirdTest in 756 ms; page event answered (pong 2) |
| Chips | One chip on every row, Trading and Storage, at PZ2QoL's badge spot above the species name (screenshots). Whether each follows its animal while scrolling couldn't be judged (8.1 d) |
| Copy | `copied 25 log lines` and `copied 39 log lines` |
| Quit | From the park: clean (Steam log: one process, stopped 19:22:58; no dump). The 0-byte file the running game keeps in Frontier's CrashDumps was removed at the quit |

8.3. **The loaded-mods line.** On the first launch the owner never saw it. The log has no error, and the line was drawn at 3.0 s for 20 s, so it was gone by the time the main menu was up. On the second launch the owner saw it, over the game's **Build** label at the bottom left. The hub does show a version string. The step 6 search missed it, because it looked for "version" and the label reads "Build".

8.4. **The row helper's cost**, from its own timing (`BEAST timing`, logged per game frame):

| Where | ms a game frame | Worst pass | Passes a second |
|---|---|---|---|
| Main menu, no rows | 0.12–0.19 | 0.43–0.95 ms | 50–58 |
| Park, hub page behind it | 0.18–0.30 | 1.1–2.2 ms | 13–27 |
| Trading and Storage, 10 rows | **0.35–0.83** | **1.2–5.8 ms** | 34–52 |

The mods' calls were 0.1–2.1 ms per 10 s; the passes are the cost. On Trading and Storage one pass took about 0.6–1.0 ms. Against the targets: BEAST alone exceeds C14's 0.5 ms a frame (for BEAST and all its mods), and its worst pass exceeds 5.4b's 5 ms once. Even with no rows on screen, a pass costs about 0.15 ms. That points at the page-wide row search (`querySelectorAll` on every pass) rather than the rows themselves. 2.66 puts each identity read at 2.8 µs, so 50 reads come to about 0.14 ms. Re-attaches: 0, as no row was redrawn under a chip in these windows.

8.5. **Start 2** (the stage (c) build). On the main menu the dialog came up as designed, once, after the hub page was ready. Its text, its header and its button read "Parse error in '…'" with the first letter of each string missing. The game reads dialog strings as text keys and takes plain text wrapped in pipes (its own code: `"|" .. sAuthorString .. "|"`). Otherwise as designed:
- no mods line and no Copy button;
- on Trading and Storage, no chips and the game's screens worked (screenshot);
- no second dialog;
- the quit from the main menu was clean (Steam log: one process, stopped 19:35:19; no dump).

8.6. **Afterwards.** BEAST and ThirdTest were removed. PZ2QoL and PZ2Guardian went back (sha256 equal). Profile copy: `saves-backup\player-S17`.

8.7. **New facts for the spec:**
- the launcher swap is proven on 27037565;
- `FrontEndUI` loads after BEAST boots on this build;
- the dialog route from Lua works, with plain text in `|…|`;
- the hub's Build label is the version-string spot (4.6);
- the row helper's cost as built (8.4).

The fixes are tested in a short re-run, S17b, before step 9.

## 9. S17b: the re-run after the fixes

9.1. **What changed** (plan 9.9; BEAST `phase1/b-pages`, ThirdTest 0.1.1):
- the row helper passes over updated rows only, reads one `id`, and scans every 500 ms;
- the dialog's text is in pipes;
- the mods line sits above the Build label;
- ThirdTest's chip shows the row's appeal, the number in its star column.

The same session routine as section 3, with profile copy `player-S17b`.

9.2. **Start 1** (BEAST and ThirdTest 0.1.1):

| Step | Do | Wait for |
|---|---|---|
| 9.2.1 | Launch. Stay on the main menu | Just above the game's **Build 1.0.13…** label, bottom left: **`BEAST 0.1: ThirdTest 0.1.1`**, staying while the main menu shows |
| 9.2.2 | Open **Animal Trading & Storage** from the main menu | The mods line is gone (the game hides its Build label there) |
| 9.2.3 | **Storage** tab. Check a few rows: each chip reads **`T3`** and the same number as that row's star column. Scroll, sort by another column, search | The numbers stay with their rows' star values. Say if a chip flickers, goes missing or lags |
| 9.2.4 | **Trading** tab: the same checks; then leave it open, untouched, for 30 s | — |
| 9.2.5 | Click **Copy BEAST log**, paste into chat | **`copied N log lines`** |
| 9.2.6 | Back to the main menu, then quit to the desktop. Say whether it closed cleanly | The mods line shows again on the main menu |

9.3. **Start 2** (the stage (c) build, rebuilt from the fixed BEAST):

| Step | Do | Wait for |
|---|---|---|
| 9.3.1 | Launch. Stay on the main menu | A dialog headed **`BEAST: mods are off`**, its text **`BEAST switched its mods off for this run; the game works as without them. (c) BEAST's check page didn't answer in 180 frames. BEAST Debug's log has the details.`**, and an **OK** button. Screenshot, then press **OK** |
| 9.3.2 | Quit to the desktop from the main menu. Say whether it closed cleanly | — |

9.4. **Pass:**
- the mods line above the Build label, shown only on the main menu;
- the chips' numbers match the star column and follow their rows;
- `page work on the hub page` under 0.1 ms a game frame on Trading and Storage, the worst pass under 2 ms (BEAST's share of C14's 0.5 ms, with room for GeneLens; the target is mine, for the PR to confirm);
- the dialog's text readable;
- both quits clean.

9.5. **Results** (run 2026-12-03, two starts). **The row helper passes; the dialog's text still fails.**

| Check | Seen |
|---|---|
| Mods line | `BEAST 0.1: ThirdTest 0.1.1` sat just above the Build label on the main menu, was gone on Trading and Storage, and came back on the main menu (screenshot). Owner: match the label's font, and less noticeable. Fixed: the label's font, weight and colour, at opacity 0.4 |
| Chips | One chip on every row, Trading and Storage; no flicker, none missing (owner). They read `T3 NaN`: the game keeps `appeal` as display text with a thousands separator, not a number. ThirdTest 0.1.2 shows the text. Whether chips follow their animals is left to S18, where GeneLens's scores are compared with PZ2QoL's row by row |
| Row helper, main menu | **0.005–0.008 ms a game frame** (S17: 0.12–0.19): 20 scans per 10 s, no passes |
| Row helper, Trading and Storage | **0.018–0.096 ms a game frame** (S17: 0.35–0.83), the most on Trading, whose rows redraw all the time (2.75): 345–522 passes per 10 s. Worst pass **0.7–2.0 ms** (S17: up to 5.8). Inside 9.4's bar |
| Park | Swapped (84.1 s); `beast.js` started 7.1 s after its own start (2.53); ThirdTest's page event answered |
| Dialog (start 2) | Shown once, after the hub page was ready. Text **still** "Parse error in …": a bare `\|text\|` is only a parameter's value, not text of its own. The game's own form for plain text is `[STRING_LITERAL:Value=\|text\|]` (45 places in its Lua). Fixed in `FailSafe.Plain` |
| Quits | Start 1 (from the main menu, after a park): clean, 19:52:51. Start 2 (main menu): clean, 20:02:45. No dumps |

9.6. Afterwards: BEAST and ThirdTest removed; PZ2QoL and PZ2Guardian back (sha256 equal); profile copy `saves-backup\player-S17b`.

9.7. **Still to see in game:** the dialog's text in the literal form, and the mods line in the Build label's font. Both are small. S19 forces every stage, so it shows the dialog; S18's first start shows the mods line.
