# Session S24: phase 4 part A, smoke and timing (A0, A1)

Status: **run 2026-12-07** (20:38–21:47 UTC); results in section 10. Q1, Q8, Q9 met; Q2 not met (the row helper's scans don't idle in a park); Q3 not met; Q4 repeated; Q5 recorded; Q6's cost decided, its drawing not; Q7: Storage sort met, Market next page not met (+11.0%), Market sort can't decide. Phase 4 plan step A3. Builds (section 2): BEAST `main` `490f42a` (A0 #54, A1 #53), Gene Lens Master `main` `233113a` (GeneLensMaster#3), ParkTick 0.1.0, FrameWatch 0.1.0, ThirdTest 0.3, BEAST Debug 0.2.1, BEAST Console. Run by the agent with computer use (owner, 2026-12-07).

## 1. Bottom line

1.1. S24 checks A0 and A1 in game (plan section 5, 5a). It answers:

| # | Question | Plan | Evidence |
|---|---|---|---|
| Q1 | Park ticks run only in an open park: not on Trading & Storage from a park, not on Exit to Main Menu over the kept park, not at the quit. They run again in another park loaded from the menu after Exit to Main Menu. No "park features are off" notice on build 27037565 | 3.12, A0 | ParkTick's log lines (2.1); BEAST Debug's guard line; BEAST's world events. ParkTick is the park tick in the same starts, so the guard is asked every park frame and a missing function would be told (Lilith on #54) |
| Q2 | The hub page's lists idle while the hub is closed, and read afresh when it opens | 5a a | B's `datatiming` lines stop and its `scans=` stays flat in the park; a read and a scan after Trading & Storage opens again |
| Q3 | Put-backs are counted, and no slice or pass runs a row past its budget | 5a c, g | B's timing lines: `scanPutBacks=`, `passPutBacks=`; `passMax` at most 2 ms, `sliceMax` at most 3 ms |
| Q4 | The 6.739 ms slice with no slow row (S23 4b) | 5a b | P1's profiler page figures; a slice over 3 ms is recorded with its rows. A fix is built only if it repeats |
| Q5 | The Storage scroll's frames over 33 ms, split by mod | 5a d | The scroll's frames (FrameWatch, A-B-A) and P1's profiler page figures per mod: Gene Lens Master's badges against BEAST's own work |
| Q6 | X21: a cheaper way than the overlay to make the game draw a region | 5a e; spec X21, 2.78, 2.87 | P1, BEAST Console on Trading (6.4, section 8): each method's longest frame (FrameWatch) and whether it draws new text in the first row |
| Q7 | The Market actions with a design that can decide | 5a i | Five instances of next page and of sort per timed start, scored on instances 2–5 (1.2) |
| Q8 | Gene Lens Master: only it registers, its badges show as before, and the dim holds | A1 | BEAST Debug's pack list; the zooms (5.9); the dim set in P1 and still set in P2 |
| Q9 | Clean quits, no crash, the profile intact | — | Steam log, crash folders, the Franchise lists the owner's zoos every start |

1.2. **Method for Q5 and Q7:** S21 runbook 1.2 (A0 warm-up; A1, A2, A3 the no-mods baseline; B with mods; per action, the median of the instances' longest frames; pass at most 10% over the A mean; an action whose A starts spread by more than 10% can't decide). One change, for Q7: **five** instances of Market next page and of Market sort per start, scored on **instances 2–5**. The first is the cold one, which spread A by 12–15% in S23 (3.1).

1.3. **No offline park.** S24 loads only the Franchise zoo, so the offline-park check (plan 6.4) waits for a session that loads one.

1.4. **If a check fails,** record it in section 9 and finish the session; nothing in S24 is worth a broken quit.

## 2. Built before S24

| # | Build | For |
|---|---|---|
| 2.1 | **ParkTick 0.1.0** (`lab/p4/ParkTick`, `tests/test_parktick.lua`): one tick, `where = "park"`, that counts its calls. BEAST's log gets a line every 600 calls and one at each world event with the count so far | Q1 |
| 2.2 | BEAST `main` `490f42a`: #54 (A0, `6a69a33`) and #53 (A1) | Q1–Q6 |
| 2.3 | Gene Lens Master `main` `233113a` (GeneLensMaster#3) | Q8 |

## 3. What is installed

| Pack | Source | A0–A3 | B | P1 | P2 |
|---|---|---|---|---|---|
| FrameWatch 0.1.0 | `lab/x16/FrameWatch` | yes | yes | yes | no |
| BEAST | `main` (2.2) | no | yes | yes | yes |
| Gene Lens Master | `bendoerr/GeneLensMaster` `main` (2.3) | no | yes | yes | yes |
| ThirdTest 0.3 | `lab/p1/ThirdTest` | no | yes | no | no |
| BEAST Debug 0.2.1 | `packs/BEASTDebug` | no | no | yes | yes |
| BEAST Console | `packs/BEASTConsole` | no | no | yes | no |
| ParkTick 0.1.0 | `lab/p4/ParkTick` (2.1) | no | no | yes | yes |

B is S23's B with Gene Lens Master in Gene Lens's place. Nothing else is installed: the owner's PZ2QoL and PZ2Guardian, SearchFix and the old `GeneLens` stay out.

## 4. Before the session (agent; game closed)

| Step | Do | Check |
|---|---|---|
| 4.1 | A lock note in the notes folder (`GAME-IN-USE-beast-S24`) | No other session's note says IN USE |
| 4.2 | Copy `Saves\player` to `saves-backup\player-S24` | sha256 equal |
| 4.3 | `beast_session_mods.py out` (notes folder): PZ2QoL and PZ2Guardian out | sha256 equal, then removed |
| 4.4 | **The old Gene Lens never goes back in** (A1; Kitten, Lilith, Old Man on #53 and GeneLensMaster#3). It has been out since 2026-12-06 (`removed-mods\beast-set-before-play-2026-12-06\GeneLens`) and stays there. It and `GeneLensMaster` share a pack ID | `ovldata` has no `GeneLens` folder |
| 4.5 | Build every pack (`tools/build_pack.py`); BEAST's, Gene Lens Master's and the lab's tests pass. Install FrameWatch | `ovldata` holds only the game's own folders and FrameWatch; installed sha256 equal to the builds |

## 5. The timed starts: A0, A1, A2, B, A3 (agent, computer use)

5.1. **In every timed start:**
- the same zoo, Halcyon Kalahari Cradle #2, reached the same way (Franchise, Halcyon, the zoo, Travel);
- the game window in front from launch;
- after each step, hands off for **5 s**, and **15 s** between action groups;
- the same zooms at the same steps (5.9), in A as in B;
- nothing copied before 5.7: FrameWatch copies its results when Trading & Storage closes.

| Step | Do |
|---|---|
| 5.2 | Launch; Continue on the mods notice. On the main menu, wait 20 s |
| 5.3 | Open the zoo. When it has loaded, wait 20 s |
| 5.4 | Animal Trading & Storage, **Storage** tab (5 s). Sort by Species (5 s), by Maturity (5 s), by Species (5 s) |
| 5.5 | Scroll down one screen, three times (5 s each) |
| 5.6 | **Trading** tab (5 s). Next page **five** times (5 s each). Then sort by Maturity, Species, Maturity, Species, Maturity (5 s each) |
| 5.7 | Close Trading & Storage; read the clipboard at once and save it (FrameWatch). In the A starts, quit from the park's menu |
| 5.8 | **B only, after 5.7:** Trading & Storage again: 60 s idle on Trading; the Storage tab and 60 s idle; switch Trading ↔ Storage five times (5 s each). Close Trading & Storage; **60 s in the park** (Q2). Trading & Storage again, 30 s on Trading (Q2: the read and the scan); close it. ThirdTest's **Copy BEAST log**, read and saved. Quit from the park's menu |

5.9. **The zooms, in every timed start:** before the first Storage sort, the first three rows, and after each sort the same names (Gene Lens Master's score on each in B, Q8); on Trading, one row after the first next page and after the last sort.

## 6. P1 and P2 (agent, computer use)

| Step | Do | For |
|---|---|---|
| 6.1 | **P1.** P1's packs (section 3). Launch; Continue. On the main menu, BEAST Debug's pack list: **zoom**. Only `GeneLensMaster` of the two names; its status | Q8 |
| 6.2 | Open the zoo; 30 s in the park. BEAST Debug's guard line (Copy, or its view where the park shows it) | Q1 |
| 6.3 | Trading & Storage, **Trading**: zoom on Gene Lens Master's dim chip, which must read **off** (a new slot, nothing copied from the old `GeneLens` one: Lilith on #55). Then set it to **below 60**; zoom on dimmed rows. Then BEAST Debug's profiler: **Start**; **Storage** tab, scroll down one screen three times (5 s each), 30 s idle; **Stop**, **Copy**, read and saved; **Reset** | Q8, Q4, Q5 |
| 6.4 | **Trading** tab: X21 (section 8), each method three times, 10 s between runs, a zoom 4 s after each run's start | Q6 |
| 6.5 | Close Trading & Storage; read FrameWatch's clipboard and save it. **60 s in the park.** Trading & Storage again, 30 s; close; 30 s in the park. Esc menu: **Exit to Main Menu** (the park stays loaded under the menu). 30 s on the main menu | Q1 |
| 6.6 | On the main menu: BEAST Debug's **Copy**, read and saved (the guard line, ParkTick's lines, the world events) | Q1 |
| 6.6a | From the menu, load **another zoo** (Halcyon Kalahari Cradle #3) with the first park kept until then: 30 s in the park, Trading & Storage, BEAST Debug's **Copy**, read and saved. The guard line reads `open` and ParkTick counts again: the start-screen flag didn't stick across the change (Kitten on #54). Close Trading & Storage | Q1 |
| 6.6b | Esc menu: **Exit to Main Menu** again; 10 s. Then **quit from the main menu** with the park kept under it (A0's S24 line) | Q1, Q9 |
| 6.7 | **P2.** P2's packs. Launch; Continue. Open the zoo; Trading & Storage, **Trading**: the chip reads **below 60** and rows are dimmed; zoom. Close; quit from the park's menu | Q8, Q9 |

## 7. After each start, and the end (agent)

7.1. After each quit: the Steam log's `game stopped`, both crash folders (`%LOCALAPPDATA%\CrashDumps`, `%LOCALAPPDATA%\Temp\Frontier`), and the profile's size against the last start's. At the next start the Franchise lists the owner's zoos.

7.2. **Restore rule:** if the Franchise doesn't list the owner's zoos, quit, restore `player` from `saves-backup\player-S24` (sha256), and end the session (7.4).

7.3. Between starts, swap the packs (section 3); installed sha256 equal to the builds.

7.4. **The end, or an abort:**
- remove every test pack (FrameWatch, ThirdTest, ParkTick, BEAST Console);
- back up the BEAST set as it now is to `removed-mods\beast-set-after-S24` (BEAST, BEAST Debug, Gene Lens Master, sha256). From now on the BEAST set is restored from that folder: the notes' restart prompt names it, and `beast-set-before-play-2026-12-06`, which holds the old `GeneLens`, is retired (Lilith on #55). `beast_session_mods.py` moves only the owner's PZ2QoL and PZ2Guardian;
- `beast_session_mods.py back`: the owner's PZ2QoL and PZ2Guardian back in (sha256);
- the lock note to DONE with the reason.

A crash keeps its dump and is recorded (section 9).

## 8. X21 in BEAST Console (6.4)

8.1. **The case** (spec 2.78): text added to the first Trading row isn't drawn until that region is repainted at least about 2 s later. A test line stands in for a new badge's text, so BEAST's own repaint queue never sees it. Each run:
1. adds the line to the first row's name column and notes the time;
2. after 3 s, applies one method;
3. at 4 s, a zoom: is the line's text drawn?

| Method | What it does to the first row's region |
|---|---|
| overlay | BEAST's way today: a near-transparent element laid over the row's rectangle for 100 ms |
| class | A class added to the row and removed on the next animation frame |
| opacity | The row's opacity set to 0.99 for 100 ms |

8.2. **Snippets.** Each is **one line**, typed into BEAST Console's box on the hub page, with no comment. The console runs each line on its own, inside its own function, and only its `S` carries from one line to the next (`consolecore.js` `compileLine`, `scope()`; Old Man, Kitten on #55). So the row and the test line are kept on `S`. The selectors are BEAST's row helper's (`rowcore.js` `ROW_SELECTOR`, `HOST_SELECTOR`).

| Step | Line |
|---|---|
| Add the test line | `S.row = document.querySelector('.MarketAnimalListItem_root'); S.t = document.createElement('div'); S.t.className = 'S24_x21'; S.t.textContent = 'X21 ' + (Date.now() % 100000); S.t.style.cssText = 'position:absolute;right:0.5rem;top:0.2rem;font-size:0.8rem;color:#725B4A'; S.row.querySelector('.ListItem_labelContainer').appendChild(S.t); document.querySelectorAll('.S24_x21').length` |
| Check | The line's answer is **1**: the test line landed. Anything else: stop this run, record it, and don't score it |
| overlay | `S.r = S.row.getBoundingClientRect(); S.o = document.createElement('div'); S.o.style.cssText = 'position:fixed;pointer-events:none;background:rgba(0,0,0,0.004);left:' + S.r.left + 'px;top:' + S.r.top + 'px;width:' + S.r.width + 'px;height:' + S.r.height + 'px'; document.body.appendChild(S.o); setTimeout(() => { S.o.remove() }, 100)` |
| class | `S.row.classList.add('S24_x21_poke'); requestAnimationFrame(() => { S.row.classList.remove('S24_x21_poke') })` |
| opacity | `S.row.style.opacity = '0.99'; setTimeout(() => { S.row.style.opacity = '' }, 100)` |
| Clean-up | `S.t.remove(); document.querySelectorAll('.S24_x21').length`: the answer is **0** |

Before every Enter, a zoom checks that the console's box has focus. With no page element focused, Enter selects the focused Trading row (agent's notes).

8.3. **A batched overlay** (one overlay a second covering every box due) changes how often the overlay's frame comes, not its cost. It is judged from the overlay's cost here and the repaint counts in B's timing lines, not run.

## 9. Pass

| Q | Pass |
|---|---|
| Q1 | ParkTick's count grows only while a park is open and the hub isn't: from a `park-open`, or a `hub-close` back into the kept park, to the next `hub-open` or `park-close`. It is judged on the counts in ParkTick's world-event lines, not its 600-call lines (Lilith, Kitten on #55): the count at a `hub-open` equals the count at the next `hub-close`. It doesn't grow on Trading & Storage, or on the main menu with the park kept under it. In the second zoo (6.6a) it grows again and the guard line reads `open`. No `park features are off` notice. A clean quit after Exit to Main Menu |
| Q2 | In B, no `datatiming` line and `scans=` flat while in the park (5.8); a read and a scan within about 1 s of Trading & Storage opening again |
| Q3 | `scanPutBacks=` and `passPutBacks=` on B's timing lines; `passMax` at most 2 ms and `sliceMax` at most 3 ms in every window |
| Q4 | Recorded: any slice over 3 ms, with its slowest row and mod |
| Q5 | Recorded by mod. A scroll frame over 33 ms is put down to Gene Lens Master's badges or to BEAST's own work |
| Q6 | Per method, three runs: drawn or not at 4 s, and the longest frame within 1 s of the method. Result: the cheapest method that draws |
| Q7 | Per 1.2. An action whose A starts spread by more than 10% is recorded as unable to decide, not passed |
| Q8 | Only `GeneLensMaster` registers; badges as before; the chip reads off before 6.3 sets it; the dim below 60 set in P1 is still set in P2 |
| Q9 | Seven clean quits (A0–A3, B, P1, P2), no dump, the profile loads every start |

## 10. Results

10.1. **Run** 2026-12-07, 20:38–21:47 UTC, by the agent with computer use. Builds as section 2, packs as section 3.

| Start | Launch (UTC) | Quit |
|---|---|---|
| A0 (warm-up) | 20:38 | clean |
| A1 | 20:51 | clean |
| A2 | 20:58 | clean |
| B | 21:05 | clean |
| A3 | 21:17 | clean |
| P1 | 21:24 | clean, from the main menu over a kept park (6.6b) |
| P2 | 21:43 | clean |

- No new file in either crash folder. The Franchise listed the owner's zoos and the profile loaded every start.
- 7.4 done: test packs removed; the BEAST set backed up to `removed-mods\beast-set-after-S24` (sha256); PZ2QoL and PZ2Guardian back (sha256); the lock note DONE at 21:47 UTC.
- Raw files are in notes folder `2026-12-07_S24_raw`: each start's FrameWatch copy, B's BEAST log, and P1's four BEAST Debug copies.
- **A game setting may have changed.** In A0 another window covered the game's mods notice, and the agent's click on Continue landed unseen. The notice hasn't shown since, so the click probably ticked its "don't show again".

10.2. **Verdicts** (section 9):

| Q | Verdict | Evidence |
|---|---|---|
| Q1 | **Met.** ParkTick's count at each `hub-open` equals the count at the next `hub-close` or `park-close`, Exit to Main Menu included. It grows again in the second zoo. Slowest call 0.24 ms, 0 waits. No `park features are off` notice. Clean quit from the main menu over the kept park | 10.3 |
| Q2 | **Not met.** The data layer idles: no read in the 66 s in the park, reads again after the reopen. **The row helper's scans don't idle:** 13–14 scans per 10 s in the park (B and P1), 0 passes. The read and scan within 1 s of the reopen are unmeasured: the windows are 10 s. Cause: at `7247999`, `rowcore.js` lines 844–846, the `setInterval` scan isn't behind `hubOpen`; the frame loop is (line 816) | 10.4 |
| Q3 | **Not met.** Passes to 5.35 ms, slices to 18.8 ms (budgets 2 and 3 ms). Most over-budget passes are one slow row: Gene Lens Master's to 4.86 ms, BEAST's to 4.31 ms. **Put-back counts can't be read from the log:** BEAST's log keeps 400 characters of a message (`beast.log.lua` `TEXT_MAX`), and the summary sentence's counts come after that. The counts reached Lua whole: the page's timing line is parsed into `scanPutBacks` and `passPutBacks`, and only the log sentence lost them (Kitten on #56). The put-back times show | 10.4 |
| Q4 | **Repeated, in B's log.** B, Storage: an 18.778 ms slice whose slowest row read took 0.768 ms. P1's profiler figures, which the runbook names, reached only 3.05–3.39 ms. 5a b's fix is due | 10.4 |
| Q5 | **Recorded.** No Storage scroll frame of 50 ms or more in any start. Frames over 33 ms on Storage: A 10–12, B 60, P1 81. In Lua, mods 0.000 ms and BEAST 0.025 ms a game frame (P1's profile). The extra frames track BEAST's repaint overlays (B 69 repaints on Storage, P1 about 120), which points to BEAST's own work, not Gene Lens Master's badges. Mods' row calls took 1.2–4.6 ms per 10 s on Storage | 10.5 |
| Q6 | **Cost decided; drawing not.** The overlay made a 53–55 ms frame in 3 of 3 runs. Class and opacity made no frame of 50 ms or more in 3 of 3 each. The test line was drawn at once in every run, before any method, so 2.78's case didn't reproduce: no method can be shown to draw | 10.6 |
| Q7 | **Storage sort met** (B −1.5%, A spread 9.3%). **Market next page not met:** B +11.0% over the A mean, A spread 4.3%. **Market sort can't decide:** A spread 10.1% | 10.5 |
| Q8 | **Met.** Only `GeneLensMaster` registers (BEAST Debug's pack list; loaded-mods line `BEAST 0.1: GeneLensMaster 0.2, ThirdTest 0.3`). The store loaded empty and the chip read off before 6.3. Set to below 60 in P1; still below 60, rows dimmed, in P2. Badges as before in B's zooms | 5.9, 6.3, 6.7 |
| Q9 | **Met.** Seven clean quits, no dump, the profile loads every start | 10.1 |

10.3. **Q1, ParkTick in P1** (BEAST Debug's copies; game time):

| s | World event | Count |
|---|---|---|
| 147.4 | `park-open` | 0 |
| 205.2 | `hub-open` (Trading & Storage) | 1269 |
| 667.4 | `hub-close` | 1269 |
| 738.6 | `hub-open` | 2894 |
| 767.8 | `hub-close` | 2894 |
| 820.3 | `hub-open` (Exit to Main Menu, park kept) | 4172 |
| 907.3 | `park-close`, `hub-close` (the second zoo loads) | 4172 |
| 917.6 | `park-open` (Halcyon Kalahari Cradle #3) | 4172 |
| 992.7 | `hub-open` (Trading & Storage) | 8672 |
| 1028.8 | `hub-close` | 8672 |
| 1042.5 | `hub-open` (Exit to Main Menu, park kept); then the quit | 9493 |

- The guard line in the park: `open; heat map 19 ms ago`; in the second zoo `open; heat map 13 ms ago`. On the menu: `start screen up`.

10.4. **Q2–Q4, the page timers** (B's BEAST log, 10 s windows; P1's copies):

| Item | Figures |
|---|---|
| Data layer in the park | One window over the 66 s: 0 reads, 0 rows. The next window, after the reopen: 3 reads. The 10 s windows can't show the 1 s of section 9 |
| Scans in the park | B 516–567 s: 0 passes, 13–14 scans per 10 s, 0.05–0.06 ms a game frame. P1 153–196 s, in the park before the hub first opened: 13–14 scans per 10 s |
| Passes over 2 ms | B: 4.86, 4.77, 4.17, 3.40, 3.30, 2.80 ms, each one Gene Lens Master row within 0.02 ms of the pass, on Trading (pages, sorts, tab switches); 2.28 ms (slowest row 1.04 ms, BEAST). P1: 5.35 ms (BEAST row 4.31 ms, second zoo), 3.40 ms (BEAST row 2.89 ms), 2.08 ms (Gene Lens Master row 2.07 ms) |
| Slices over 3 ms | B: 18.778 ms (slowest row read 0.768 ms), 6.687 ms (row read 4.995 ms), 3.584 ms (1.107 ms), three at 3.005–3.022 ms. P1: 3.05–3.39 ms |
| Put-backs | Times only: to 21.6 ms per 10 s, slowest 4.093 ms. The counts are cut off with the log sentence at 400 characters |
| 5a h1, the first read | Slowest row read 0.848 ms. A later read had a 4.995 ms row; the log gives the time, not the row |

10.5. **Q5 and Q7, FrameWatch.** Method: section 1.2. Each instance is the longest frame within 1.5 s of its time on the 5 s cadence, anchored on the group's first frame of 150 ms or more. B's other frames of 50–70 ms don't split its instances.

| Action (scored instances) | A1 | A2 | A3 | A mean | A spread | B | B against A |
|---|---|---|---|---|---|---|---|
| Storage sort (1–3) | 83 | 85 | 91 | 86.3 | 9.3% | 85 | −1.5% |
| Market next page (2–5) | 254.5 | 263.5 | 252.5 | 256.8 | 4.3% | 285 | **+11.0%**, not met |
| Market sort (2–5) | 264 | 243 | 239 | 248.7 | 10.1%, can't decide | 239.5 | −3.7% |

- Next page, all five instances (ms): A1 239, 269, 256, 253, 233; A2 228, 233, 247, 280, 287; A3 230, 279, 248, 254, 251; B 297, 277, 291, 279, 340.
- B's windows with next pages: passes 23–28 ms, put-backs 19–20 ms and about 4,450 re-attaches per 10 s. Which share of the page's own frame is mod work isn't measured.
- The sort alternates keys (5.6): Species (instances 2, 4) takes 260–320 ms, Maturity (3, 5) 190–215 ms. A median of 2–5 mixes the two, which spreads A.
- B had 8 frames of 52–68 ms on Trading outside the instances' windows, most about 2.7 s after a page or sort; A had none. Each falls in a 10 s window with BEAST repaints, and the one window with no repaint has none.
- Storage, frames over 33 ms: A1 12, A2 12, A3 10, B 60, P1 81. Over 50 ms: 8, 8, 7, 9, 4 (the open, and in A and B the sorts). Repaints on Storage: B 69 (28 and 30 in the scroll's two windows), P1 about 120.

10.6. **Q6, X21** (P1, Trading). Run times come from the agent's action log, matched to FrameWatch's game time at the Trading & Storage close (667.4 s). Each overlay frame falls within 0.2 s of its run. FrameWatch lists only frames of 50 ms or more, so class's and opacity's costs are "under 50 ms".

| Method | Runs | Frame of 50 ms or more within 1 s | Test line at 4 s |
|---|---|---|---|
| overlay | 3 | 55, 53, 55 ms | drawn, as before the method |
| class | 3 | none | drawn, as before the method |
| opacity | 3 (one lost to a focus loss was repeated after the clean-up, so it had no line to check) | none | drawn, as before the method (2 runs) |

10.7. **Other findings:**
- a. The hub page's fixed elements stay drawn over the park after Trading & Storage closes: Gene Lens Master's dim chip, BEAST Debug's panel and BEAST Console.
- b. BEAST Debug's guard line is stale off the park. It prints the last answer of `World.ParkSafe` (`Gd.sLast`), and only a due park tick asks (`beast.tick.lua` at `7247999`). So on the hub and the menu it keeps the park's last `open`: `open; heat map not since the start screen or the last park (… frames); start screen up` (Old Man, Lilith on #56).
- c. Every park load logs an `error`: `Managers.HeatMapManager.Advance is a nil, not a function (after a require); hooks wait for it`. In the same frame the next line reads `the function appeared (manager load)`. It recovers, so the `error` misleads.
- d. ParkTick's rate differs by zoo: about 22 calls a second in Cradle #2, 60 in Cradle #3. That is the zoos' frame rates, not the guard closing. The guard's count of heat-map `Advance` calls (`(… frames)` on its line) grew with ParkTick's count: +2903 each from P1's first copy to its second, +821 each from the third to the fourth. The other 51 and 114 `Advance` calls fall in the spans with a park load. FrameWatch has Cradle #2's park at 45.6–49.6 ms a frame, about 21 fps (Old Man on #56).
- e. 5a h4 (the `afterUpdate` hook's cost on Trading) and h5 (the timer's float width) weren't in this runbook. The timing line says `re-attaches not timed`; idle Trading runs about 6,600 re-attaches and 540 passes per 10 s at 0.08 ms a game frame.

10.8. **Follow-ups** (for review point A):

| # | Item | From |
|---|---|---|
| a | Put the row helper's `setInterval` scan behind `hubOpen` (`rowcore.js` lines 844–846 at `7247999`), with a Node test: no scan while the hub is closed | Q2 |
| b | What ran inside the 18.8 ms slice with no slow row (5a b: it repeated, so a fix is due) | Q4 |
| c | The slow rows: Gene Lens Master's to 4.9 ms on Trading after a page or sort, BEAST's to 4.3 ms | Q3 |
| d | The put-back counts in the log on a line of their own: moving the clause earlier pushes another past 400 characters. And a Node test that the page's raw timing line keeps its last field under `FIELD_MAX` (`beast.js`), or the counts earlier in that line: past it, the counts would drop with no error (Kitten on #56) | Q3 |
| e | A cheaper repaint than the overlay: class and opacity made no frame of 50 ms or more. First a case that reproduces 2.78, to show the method draws | Q5, Q6, Q7 |
| f | Market next page +11.0% with mods: time the hook, passes and put-backs per frame after a page | Q7 |
| g | Market sort: score Species and Maturity apart, so A can decide | Q7 |
| h | Hide the hub page's fixed elements while the hub is closed | 10.7 a |
| i | BEAST Debug's guard line: show it as the last answer with its age, or reset it at `hub-open` and the start screen's events. Calling the guard from `GuardText` would change its missing-function count from a debug read (Old Man, Lilith on #56) | 10.7 b |
| j | The dispatcher's missing-function line (`beast.dispatcher.lua` at `7247999`, shared by every hook): `info` at first sight, `error` only if the function is still missing after the load, so a renamed game function still logs loudly (Lilith on #56) | 10.7 c |
| k | 5a h4 and h5 | 10.7 e |
| l | The game's mods notice: check whether A0's unseen click set "don't show again", and untick it if it did. It changes the owner's game, not BEAST (Kitten on #56) | 10.1 |
