# Session S17: BEAST's first start in game (phase 1 smoke)

Status: ready, not run. Phase 1 plan 3.14 and 9.4: the smoke start after step 8, review point B.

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

Not run yet.
