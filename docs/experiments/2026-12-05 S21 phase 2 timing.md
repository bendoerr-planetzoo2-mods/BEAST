# Session S21: phase 2 timing (the data layer, row helper 2, Gene Lens 0.2)

Status: **run 2026-12-05** (18:33–20:26 UTC), by the agent with computer use; results in section 9. Builds: BEAST `main` `8966e99` (#39–#42), Gene Lens `be56370` (GeneLens#2), ThirdTest 0.3 and HookTest 0.2 from `main`, ThirdTest 0.2 from `ecfb5b9`, P's BEAST with `TIME_REATTACH = true`. Q1 met for the sorts and pages, **not met on the Storage scroll** (9.2); Q2 met for `end` badges, **not measured with `before`** (9.3); Q3 not met (9.4); Q4–Q8 met.

## 1. Bottom line

1.1. S21 is phase 2's timing session (plan step 12). It proves in game what steps 5–8 built offline: one shared read of the hub lists, badges from it, places, row classes, and the profiler. It answers:

| # | Question | Plan | Evidence |
|---|---|---|---|
| Q1 | A page action with mods takes at most 10% longer than without (5.4c) | G2, 3.7 | FrameWatch, A-B-A (1.2): Storage sort, Storage scroll, Market next page, Market sort |
| Q2 | In steady play BEAST and its mods add under 0.5 ms a game frame (5.4a), a list open and idle | G2, G7 | B's page timing lines over whole 10 s windows (the row helper's and the data layer's), P's re-attach time (built to time it) and P's Lua per place (the profiler, reset between places) |
| Q3 | No frame gets more than 5 ms of mod work (5.4b); no scan over 5 ms | G8 | The row helper's `passMax`, `scanMax`, `queryMax`, `rowMax`, `rowMod` and the data layer's `sliceMax`, with the big Storage scan provoked (5.8) |
| Q4 | Badges follow the animal after a sort and after a scroll, the rows on screen match the data layer, and every key field is filled | 9.8, 9.9 a | Gene Lens's score on the same animal before and after each sort; after each Storage scroll, ThirdTest's "T3 <appeal>" chip against the row's own appeal column (recycled row elements, no list event: Kitten, Lilith on #37); no `matched the data layer`, `key field(s) missing` or `rows unreadable` line in the log |
| Q5 | A mod's own anchor with `before` leaves the game's row intact on a sorted Market list, and what it costs | 9.9 b (Kitten on #34, #37) | ThirdTest's "T3b" chip (2.2) before the sub-label on the Trading rows through three sorts and three pages: the row's columns in place, the price button whole, no text in another column. Its cost: B's `reattach` and `repaints` against P's on the same Trading minute (P has `end` badges only). Kitten read the game's preact (`innerDiffNode`): it never patches BEAST's box as a game element, but a box before a managed sibling is removed on every re-diff of its parent and put back by the re-attach |
| Q6 | Gene Lens 0.2: the best-value star and the dim come only on a complete list, the dim through `rowClass` | G2, D3, step 10 | Gene Lens's lines; with its dim set before B (5.2), dimmed rows stay dimmed through the sorts and a redraw |
| Q7 | The profiler, on, splits Lua work per mod with self time, through the tick runner and an around; off, it costs nothing visible | G9, 3.8 | P (1.3), with HookTest 0.2 (2.4): a `before` and an `around` on one function, and a tick that costs 0.1 ms. Gene Lens and ThirdTest have no Lua hooks or ticks, so their cost is the page lines' (Q2, Q3; Kitten on #37). B ran with it off (no BEAST Debug) |
| Q8 | Clean quits, no crash, the profile intact; listeners held into a quit are safe (2.69) | 9.8 c | The quit trace, the Steam log and the crash folders after every quit; the Franchise lists the owner's zoos every start (6.1) |

1.2. **Method for Q1** (S18 runbook 1.4, phase 1's C15, with Lilith's corrections on #37). Frame times come from FrameWatch, in the order A0, A1, A2, B, A3, all in one session.
- **A0 is a warm-up:** a cold first start, not measured. A1, A2 and A3 are the no-mods baseline.
- **Actions:** each timed start does the same four groups, three times each: Storage sort, Storage scroll, Market next page, Market sort.
- **Measure:** for each action, the median of the three longest frames. The Storage scroll is the exception: FrameWatch lists frames one by one only above 50 ms (`SPIKE_MS`), and S18's scrolls had none. So it is decided by "no frame of 50 ms or more in B", or B's three longest if B has any.
- **Pass:** B's median is at most 10% above the mean of A1, A2 and A3.
- **Too noisy:** if A1, A2 and A3 spread by more than 10% on an action (largest less smallest, over their mean), that action can't decide Q1. It goes in the plan's section 9, not as a pass.
- **What one B can't settle:** a B within 10% of the A mean but outside the A spread is recorded as such. S18's B-type runs spread +6% to +12% on the third sort, so one B near the threshold is a reading, not a verdict, and says so.
- **No comparison with S18's numbers.** Starts drift (2.71), so only this session's A starts count.
- **Symmetry:** every timed start does the same zooms at the same steps (5.9), so B's checks cost the A starts too.
- **Phase 1's open timings:** the third Storage sort with mods (147–159 ms against 127, plan 9.16) is B's third sort; the 17.6 ms scan (9.25) is provoked in 5.8 and read from the timing line's `scanMax`, `queryMax` and `rowMax`.

1.3. **P start, after A3.** Its packs are in section 3; the profiler is on. HookTest is the only Lua that hooks and ticks, so P is where the profiler's self time is checked in game. P's BEAST is built with `TIME_REATTACH = true` (2.5), so the re-attach hook is timed there; B's can't be, since its clock read on every game update would cost B (`rows.js`; S18 measured 60–91 ms of re-attach per 10 s on the Market). P also does Q2's idle minutes with the profiler reset between places, for the Lua split per place. Its Trading minute gives the `end`-only `reattach` and `repaints` counts Q5 compares B's with. P runs after the timing starts, so neither the profiler nor HookTest touches Q1.

1.4. **If a check fails,** record it in section 9 and finish the session; nothing in S21 is worth a broken quit. A Q5 failure (the row misdrawn, the price button hidden, or no chip) means `before`/`after`/`start` stay undocumented for mods, and spec 4.7 says only `end` is safe. That is a finding, not a stop.

## 2. Built before S21 (each its own PR, reviewed)

| # | Build | Why |
|---|---|---|
| 2.1 | **Gene Lens 0.2** (step 10, `bendoerr/GeneLens`): badges through the new row API, the best-value star and the dim on a complete list, the dim through `rowClass`, its setting in the page store | Q4, Q6 |
| 2.2 | **ThirdTest 0.3** (`lab/p1/ThirdTest`): one more badge, place `{ anchor: '.ListItem_subLabel', at: 'before' }` on Trading, a short chip ("T3b"). Its `end` chip shows "T3 <appeal>" from the row's `appeal` value. Its "Copy BEAST log" button stays (B has no BEAST Debug) | Q5: a box among preact's own children in the name column, on the Market list that redraws about 250 times a game frame (2.75). Q4: Storage rows show no gene columns, so the scroll check compares the chip with the row's own appeal column |
| 2.3 | **The data layer's timing line** (`datacore.js`, `data.js`): its own figures every 10 s (`reads`, `rereads`, `rows`, `sliceMs`, `sliceMax`), reported under **its own status** with its own game-frame counters in Lua. `Swap.OnTiming` keeps one frame counter per view, so a second `timing` line would split it with the row helper's (Lilith on #37) | Q2, Q3: the data layer reads in its own frame callback, so the row helper's line doesn't include it |
| 2.4 | **HookTest 0.2** (`lab/p2/HookTest`): HookTestA's tick keeps the CPU 0.1 ms on the performance timer | Q7: a known cost, so "plausible" can fail (Lilith on #37) |
| 2.5 | **P's BEAST:** `main` built with `TIME_REATTACH = true` in `rows.js` (a build flag, as S18's B2) | Q2: the re-attach time (1.3) |

## 3. What is installed

| Pack | Source | A0–A3 | B | P |
|---|---|---|---|---|
| FrameWatch 0.1.0 | `lab/x16/FrameWatch` | yes | yes | no |
| BEAST | `main` after 2.3 | no | yes | 2.5's build |
| Gene Lens 0.2 | `bendoerr/GeneLens` `main` after 2.1 | no | yes | yes |
| ThirdTest 0.3 | `lab/p1/ThirdTest` after 2.2 | no | yes | no |
| ThirdTest 0.2 | `lab/p1/ThirdTest` before 2.2 (`end` badges only) | no | no | yes (Q5's comparison) |
| BEAST Debug 0.2.0 | `packs/BEASTDebug` | no | no | yes |
| BEAST Console | `packs/BEASTConsole` | no | no | yes |
| HookTest 0.2, A and B | `lab/p2/HookTest` after 2.4 | no | no | yes (Q7) |

Nothing else: the owner's PZ2QoL and PZ2Guardian, SearchFix, FailTest and S20's leftovers stay out (4.4). Every pack builds first (`tools/build_pack.py`), and BEAST's, Gene Lens's and the lab's tests pass.

## 4. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 4.1 | A game lock note in the notes folder (`GAME-IN-USE-beast-S21`) | No other session's note says IN USE |
| 4.2 | Copy `Saves\player` to `saves-backup\player-S21` | sha256 equal |
| 4.3 | `beast_session_mods.py out` (notes folder): the owner's mods out | sha256 equal, then removed |
| 4.4 | Move every other mod folder out of `Win64\ovldata` to `Helix\cache\removed-mods\S21-<name>`: S20 left BEAST, BEAST Debug and HookTest A and B there (S20 5.3, 7.5), beside BEAST Console, Gene Lens, ThirdTest and SearchFix (Lilith on #37). Gene Lens and SearchFix are the owner's own installs, so they are kept, not deleted (Kitten on #37). Then install FrameWatch | Each move sha256 checked; `ovldata` holds only the game's own folders and FrameWatch: the listing compared with a clean install's (`Content*`, `GameMain` and the game's other folders) |

## 5. The starts (agent, computer use)

5.1. **In every timed start (A0, A1, A2, B, A3):**
- the same zoo, Halcyon Kalahari Cradle #2, reached the same way (Franchise, Halcyon, the zoo, Travel);
- the game window in front from launch (S18: a window left behind ran at 27 ms a frame);
- after each step, hands off for **5 s**, and **15 s** between action groups, so FrameWatch's slow-frame list can tell them apart;
- the same zooms at the same steps (5.9), in A as in B;
- nothing copied before 5.7: FrameWatch puts its results on the clipboard when Trading & Storage closes (the world changes).

| Step | Do |
|---|---|
| 5.2 | Launch; Continue on the mods notice. On the main menu, wait 20 s. **B only:** first set Gene Lens's dim on (step 10's control), so rows dim (Q6) |
| 5.3 | Open the zoo. When it has loaded, wait 20 s |
| 5.4 | Animal Trading & Storage, **Storage** tab (5 s). Sort by Species (5 s), by Maturity (5 s), by Species (5 s) |
| 5.5 | Scroll down one screen, three times (5 s each) |
| 5.6 | **Trading** tab (5 s). Next page three times (5 s each). Then sort by Maturity (5 s), by Species (5 s), by Maturity (5 s) |
| 5.7 | Close Trading & Storage; **read the clipboard at once and save it** (FrameWatch's results, copied at the close). In the A starts, then quit from the park's menu |
| 5.8 | **B only, after 5.7:** Trading & Storage again. Q2: 60 s idle on Trading, then the Storage tab and 60 s idle. Q3: switch Trading ↔ Storage five times (5 s each), to provoke the big scan. Close Trading & Storage; 60 s in the park. Then ThirdTest's **Copy BEAST log**, read and saved (the timing lines, Q2, Q3; the absent lines, Q4, Q5). Quit from the park's menu |

5.9. **The zooms, in every timed start (Q4, Q5, Q6):**
- before the first Storage sort, the first three rows; after each sort, the same names: Gene Lens's score on each (B);
- after each Storage scroll (5.5), the top three rows: ThirdTest's "T3 <appeal>" chip against the row's own appeal column (B). The Repeater moves row elements to other slots with no list event (Kitten, Lilith on #37);
- on Trading, after each next page and each sort, one row: ThirdTest's "T3b" chip before the name line in the name column, and the columns, the countdown and the price button where A's starts show them (B);
- Gene Lens's dimmed rows still dimmed after the sorts (B).

5.10. **P (after A3):** P's packs (section 3). Zoo and Trading & Storage as above, then BEAST Debug's **Profile** view:
- **Start**; 60 s idle on Trading; **Stop**, **Copy**, read and saved; **Reset**;
- the same for 60 s on Storage, then 60 s in the park (HookTest's hooked function and ticks run in the park);
- BEAST Console: `dump(first().el)` on a Trading row (8.1);
- then ThirdTest's **Copy BEAST log** (P's `reattach`, `reattachMs` and `repaints`, Q2, Q5) and quit from the park's menu.

## 6. After each start, and the end (agent)

6.1. After each quit: the Steam log's `game stopped`, both crash folders (`%LOCALAPPDATA%\CrashDumps`, `%LOCALAPPDATA%\Temp\Frontier`), and the profile's size against the last start's. At the next start the Franchise lists the owner's zoos.

6.2. **Restore rule** (as S20 5.2): if the Franchise doesn't list the owner's zoos, quit, restore `player` from `saves-backup\player-S21` (sha256), and stop the session (6.4).

6.3. Between starts, swap the packs (section 3); installed sha1 equal to the builds.

6.4. **The end, or an abort** (a crash, a profile that didn't load, the owner's word): remove every test pack; put 4.4's folders back from `removed-mods\S21-*` (sha256), except the S20 test packs the owner doesn't keep (HookTest), unless the owner says otherwise; `beast_session_mods.py back` (sha256); check the profile (the Franchise lists the owner's zoos at the owner's next start, or restore from the backup); the lock note to DONE with the reason. A crash keeps its dump and is recorded (section 9).

## 7. Pass

| Q | Pass |
|---|---|
| Q1 | Per 1.2, each action; a too-noisy action is recorded, not passed |
| Q2 | On each idle minute, page work (the row helper's and the data layer's lines over whole windows, plus the re-attach bound: P's cost per re-attach, `reattachMs / reattach`, times B's own `reattach` count, since B's `before` chip re-attaches far more often than P's `end` badges: Kitten on #37) plus P's Lua for that place under 0.5 ms a game frame on average; 5.4a is a steady-play average. Also reported: the worst 10 s window inside each minute, where the 10 s re-read and rework land (Kitten on #37) |
| Q3 | No `passMax` over 2 ms and no data layer `sliceMax` over 3 ms (plan 3.7's budgets, whose sum is 5.4b's 5 ms); `scanMax`, `queryMax` and `rowMax` with `rowMod` reported, the big scan provoked (5.8). The data layer's subscribers (mods' code) are timed apart from its slices (`subMs`, `subMax`, `subMod`; Kitten on #39) and reported with the slowest's mod. Its list-event handler isn't timed: the data layer's figure is its slices and its subscribers, not its event work (one compare per event in the survey's order) |
| Q4 | Every noted animal shows its own score after each sort, and every "T3 <appeal>" chip matches its row's appeal after each scroll; no `matched the data layer`, `key field(s) missing` or `rows unreadable` line. A key-field line is a finding for 9.8 (a), not a failed badge check |
| Q5 | On every Trading row zoomed after the pages and sorts: the "T3b" chip before the name line, the columns in place, the price button whole; no `place ".ListItem_subLabel\|before" not found` line (Lilith on #37). Or a finding (1.4). B's and P's `reattach` and `repaints` per game frame on the Trading minute recorded; a large jump with the `before` badge means own anchors at `start`, `before` and `after` cost a re-attach on every redraw of their parent even when they look right, and spec 4.7 says so |
| Q6 | Star and dim present only after a complete list; at least one row dimmed (5.2); the dim kept through the sorts |
| Q7 | HookTestA's tick about 0.1 ms a call (0.08–0.2); BEAST's tick runner's own row below the tick's; HookTestB's around's self time within about 2× of HookTestA's before's (both do the same counter work); every HookTest row present; open regions 0; Copy carries it |
| Q8 | Six clean quits, no dump, the profile loads every start |

## 8. Open before the run

8.1. The gene columns' order on Trading (`geneticStat` ×4, survey 3.6) isn't known, so they aren't named places yet (9.9 b). P's `dump(first().el)` may settle it from the header icons; if it does, step 7's places get four more names after S21.

8.2. **Unverified: whether the game's performance timer is a 32-bit float** (Old Man on #37). If it is, tick budgets and the profiler's times lose precision as the game's Lua numbers do (2.73). P's Copy shows it if self times come out in steps of about 15 µs.

8.3. **Coroutines** (Lilith on #37): the profiler's running count is shared across coroutines, so a hook that resumes a yielded around's coroutine is charged wrongly. Whether the game takes that path is unproven; P's rows would show it as a hook near 0 beside an around that yields.

## 9. Results

**Run 2026-12-05, 18:33–20:26 UTC, by the agent with computer use.** Six starts (A0, A1, A2, B, A3, P), six clean quits, no crash dump. Raw files: notes folder `2026-12-05_S21_raw` (each start's FrameWatch copy, B's and P's BEAST logs, P's three profile copies, P's console output, wall times).

9.1. **Verdicts.**

| Q | Verdict | Evidence |
|---|---|---|
| Q1 | **Met for the sorts and pages; not met on the Storage scroll** (one 52 ms frame; 69 frames over 33 ms against 12–13) | 9.2 |
| Q2 | **Met for `end` badges by the page timers (P); not measured with `before` (B)**: B's 6,589 put-backs per 10 s on Trading weren't timed. Two costs found: the hub page keeps working in the park, and the `afterUpdate` hook costs about 0.2 ms a game frame on Trading | 9.3 |
| Q3 | **Not met.** One data layer slice of 17.1 ms (the first read) and one of 6.5 ms; one pass of 16.4 ms; a scan of 6.5 ms | 9.4 |
| Q4 | **Met** (the scroll check done by console, not by the chip) | 9.5 |
| Q5 | **Met for drawing; costs a put-back about 11 times a game frame** | 9.6 |
| Q6 | **Met** | 9.7 |
| Q7 | **Met**, with the around at 1.9–2.5 times a before | 9.8 |
| Q8 | **Met** | 9.9 |

9.2. **Q1, FrameWatch.** The median of each action's three instances, each instance's longest frame:

| Action | A1 | A2 | A3 | A mean | A spread | B | B against A |
|---|---|---|---|---|---|---|---|
| Storage sort | 130 | 134 | 128 | 130.7 | 4.6% | 138 | +5.6%, above the A spread |
| Market next page | 268 | 262 | 263 | 264.3 | 2.3% | 252 | −4.7% |
| Market sort | 205 | 211 | 209 | 208.3 | 2.9% | 214 | +2.7%, above the A spread |

- **Phase 1's slow third Storage sort is gone:** B's third sort took 127 ms, against 144, 134 and 123 in A1, A2 and A3. Phase 1 had 147–159 ms with mods against 127 (plan 9.16).
- **Storage scroll:** B has one frame of 52 ms, 59.7 s into Storage, around the third scroll. A has none in its scroll windows (A1's 63 ms frame is the tab change). So Q1 is **not met on the scroll** (1.2's rule: no frame of 50 ms or more in B). FrameWatch's screen table shows the bigger signal: on Storage, B had **69 frames over 33 ms against 12, 12 and 13**, with the same 16.8 ms mean. Each scroll reworks the recycled rows and builds Gene Lens badges.
- **Trading's mean frame:** B 19.3 ms against 17.3–17.4. B is the only start with a `before` badge, so this gap may be its cost: about 11 put-backs a game frame, each a DOM insert that the game then lays out, none of it timed (9.3, 9.6). It can't be separated here: B's first Trading visit (35 s) also held the dim setting, two full-size screenshots and the first reads. The timed Trading actions made no extra slow-frame clusters (Kitten on #43).
- The B zooms used a larger image scale than the A zooms (0.6–0.7 against 0.4–0.5); a screen capture costs the game little, but it is an asymmetry.

9.3. **Q2, steady play** (B's timing lines, whole 10 s windows; P's profiler):

| Place | Row helper | Data layer | `afterUpdate` hook (P, timed) | Lua (P) | Total |
|---|---|---|---|---|---|
| Trading, idle | 0.044–0.046 ms a game frame | 0.001 ms | 0.29–0.33 ms page work in all in P, of which the hook's time was 117–128 ms per 10 s, about 0.2 ms a game frame | BEAST 0.039 ms; HookTest's own 0.12 ms | **with `end` badges (P): about 0.3 ms**, under 0.5 ms; **with `before` (B): not measured** |
| Storage, idle | 0.038–0.045 ms | 0.011–0.016 ms | 0 | BEAST 0.042 ms | about 0.1 ms |
| Park, Trading & Storage closed | **0.17–0.20 ms** | **0.028–0.044 ms** | 0 | BEAST 0.046 ms | about 0.27 ms |

- **The re-attach bound can't be taken as planned.** P's build times the hook, but P counts only put-backs, and P had none: `end` boxes were never dropped, 0 put-backs in every window. So P's cost per re-attach is undefined. P's hook time (about 0.2 ms a game frame, timer included) bounds the hook without put-backs; B's put-backs (9.6) are not timed. Each put-back queues a repaint, and those are timed without the build flag. On idle Trading, B drew **0 repaint overlays**: its put-backs (about 1,320 queued entries a second, two per put-back) overflow `REPAINT_MAX` (400) before the first entry falls due at 2.5 s, so every queued repaint, every mod's, is evicted. The **0.046–0.075 ms of repaint time per 10 s** is the timer firing on an empty due set. P drew 0 (0.0 ms) after its first window (2 repaints, 0.41 ms). The put-backs themselves (DOM inserts) and the layout they cause are untimed (Kitten on #43). **So while a `before` badge is on the page, spec 2.78's repaint is off for all mods,** Gene Lens's `end` boxes included; B's zooms looked right, so S21 shows no visible harm, but the guard was off, not passing.
- **Work in the park.** After Trading & Storage closes, the hub page stays alive (2.81). The Storage list's 104 rows stay in the data layer and are re-read every 10 s, and the row helper scans 39–52 times per 10 s against 20 when idle on a screen. It's under 0.25 ms a game frame, but it is work for a screen nobody sees.
- FrameWatch can't confirm or deny 0.5 ms (9.2, Trading's mean).

9.4. **Q3, frame budgets** (B, unless marked P):

| Figure | Budget | Worst seen | Typical |
|---|---|---|---|
| Data layer slice (`sliceMax`) | 3 ms | **17.146 ms** (the first read of the session, 12 rows); **6.545 ms** (a Storage re-read) | 3.0–3.8 ms. The budget is checked before each row (`datacore.js` `readSlice`), so a slice overshoots by at most one row plus `finishRead`; the 17.1 ms slice was therefore one row of about 14 ms or more: a cold first `getValues`, or a GC pause inside it (Kitten on #43) |
| Row helper pass (`passMax`) | 2 ms | **16.362 ms**: one row of 16.151 ms, on Trading idle with no list change. `rowMod` `-` means no badge's own time beat 0 (`lookTimed`), so the time was BEAST's own row work or an engine stall (GC, a layout flush); one sample can't tell (Kitten on #43) | 1.4–2.6 ms, once 3.3 ms; P 1.7–2.4 ms |
| Scan (`scanMax`) | 5 ms (5.4b) | **6.511 ms** (the first Trading scan); 5.274 ms | 2.4–4.2 ms |
| Page query (`queryMax`) | none | 1.709 ms | 0.2–1.2 ms; phase 1's 17.6 ms scan didn't recur |
| Slowest row (`rowMax`) | none | 16.151 ms (`-`); 6.056 ms (Gene Lens, the first Trading render) | 0.4–2.2 ms (Gene Lens) |
| Data layer subscribers (`subMax`) | none | 1.092 ms (Gene Lens's first best-value pass) | 0.1–0.9 ms |

9.5. **Q4.** No `matched the data layer`, `key field(s) missing` or `rows unreadable` line in B's or P's log. On Storage, the same animals showed the same Gene Lens scores before and after each sort (zooms). **Deviation:** the scroll check couldn't use ThirdTest's chip, because `appeal` is a raw text key (9.10 a). Instead, in P, after 15 scrolls on Storage, BEAST Console compared each row on screen with the data layer's record for its slot: **12 of 12 matched**, including recycled elements (slots 24–26 drawn above 15–23). On the Trading row P dumped, Gene Lens's four bars (33, 25, 67, 100%) match the row's own gene columns (33, 25, 66, 100%).

9.6. **Q5.** The "T3b" chip sat before the name line's sub-label on every zoomed Trading row, after each next page and each sort. The columns, the countdown and the price button were where A shows them. No `not found` line. **Cost:** on idle Trading, B made **6,589 put-backs per 10 s (about 11 a game frame)**; P, with `end` badges only, made **0**. Its queued repaints drew no overlay (9.3). **The mechanism, from the game's `ui/js/common/lib/preact.js`** (offline, build 26547737; Kitten on #43): a child with no preact props and no key never enters preact's reuse pool (`:296-301`), so BEAST's box is never patched or cleaned up as a game element; but a foreign node sitting **directly before** a managed child is removed on every diff of the parent (`:333-337`). So `before X` and `start` are removed on every redraw, and so is `after X` when X isn't the last managed child; `after` the **last** child sits where `end` does and is never removed. Two boxes side by side: preact moves its own element before the box instead (the `else` branch), which is the "fight" of spec 4.7. Spec 4.7 now says this.

9.7. **Q6.** Gene Lens 0.2: the star went to the best candidate on each page (Seren, V 250 among scores ≥60; the zebra's V 440 at score 44 got none), and only once the list was read. The dim chip appeared only while Trading had rows (hidden on the main menu, in the park and on Storage). Two clicks set "dim below 60", and the rows under 60 faded at once (shoals, the zebra at 44). The dim held through the three sorts and the page changes, and **across starts**: P loaded "dim below 60" from the profile (the page store's round trip). **Deviation:** the dim was set on Trading in B (the chip shows only there), not on the main menu (5.2).

9.8. **Q7, P's profiler:**

| Row | Trading minute | Storage minute | Park minute |
|---|---|---|---|
| HookTestA tick, a call | **0.1055 ms** | **0.1062 ms** | **0.1061 ms** |
| BEAST's four `Game.GameScript.OnAdvance` befores (frame watch, world, tick runner, paced save), self time, a game frame | 0.039 ms | 0.042 ms | 0.046 ms |
| HookTestB around, a call | 6.1 µs | 5.6 µs | 6.2 µs |
| HookTestA before, a call | 2.9 µs | 3.0 µs | 2.5 µs |
| Around against before | 2.1× | 1.9× | **2.5×** |
| Open regions | 0 | 0 | 0 |

Every HookTest row was present, and Copy carried the report. BEAST's row, all four of its hooks together, sits below the tick's, so the tick runner alone does too. The around costs 1.9–2.5 times a before, its `fnNext` and `Skip` included: "about 2×" holds on Trading and Storage, and is a little over in the park. BEAST's row has 4 calls a game frame (15,492 in 3,873) because BEAST registers four before-hooks on `OnAdvance` (`beast.core.lua`: the fail-safe frame watch, `World.Frame`, `Tick.Run`, `Store.Frame`) and the profiler keys rows by mod, target and kind; the game calls `OnAdvance` once a frame (Kitten on #43). 8.2 (timer precision) and 8.3 (coroutines) aren't settled: P's averages can't show 15 µs steps, and no hook sat near 0 beside a yielding around.

9.9. **Q8.** Six quits from the park's menu; each time Steam logged the app stopped within 12 s. No new file in `%LOCALAPPDATA%\CrashDumps` (newest 2026-11-24) and nothing in `%LOCALAPPDATA%\Temp\Frontier`. The Franchise listed the owner's zoos every start. The profile was 17,637–17,776 bytes each start (backup `player-S21`, 17,676). `ovldata` is back to its state before S21, except HookTest A and B (`removed-mods\S21-HookTestA`, `-B`). The owner's PZ2QoL and PZ2Guardian stay out: the owner's word is to keep them out until phase 2 is done.

9.10. **Found on the way.**
- a. **`appeal` is a text key, not display text.** In the data layer and through `row.get`, it reads `[AnimalLis…` (a localisation key holding the number); the column shows `translate(appeal)`, for example "5142". The S17b note ("display text with a thousands separator") is wrong for this build.
- b. **8.1 is settled.** The four `geneticStat` columns are, in order, Size, Longevity, Fertility and Immunity (their icons `IconSize`, `IconLongevity`, `IconFertility`, `IconImmunity` in P's dump). Step 7's places can name them.
- c. The data layer's first read came 151 s after the page loaded, and its first window covered all of that (by design: a quiet window stays open).
- d. P's `TIME_REATTACH` build counts put-backs, not hook calls (9.3), so the runbook's Q2 bound needs a hook-call count in a later build.

9.11. **Follow-ups** (for review point C and the plan's section 9):
- the data layer's first slice (17.1 ms) and the one-row overshoot of its 3 ms budget: a per-row maximum (`rowReadMax`) on the data layer's line, and stopping when the elapsed time plus the last row's would pass `SLICE_MS` (Kitten on #43);
- the 16.4 ms pass: `rowMod=BEAST` when a row's time is mostly outside the badges, `-` only when no badge ran (Kitten on #43);
- `before`'s untimed put-backs: count and time them in every build, so Q2 can be measured with `before`;
- the repaint queue's flood: a put-back that only moved the box back shouldn't queue a repaint (or the queue should keep one entry per box), so a `start`/`before`/`after` badge no longer evicts every mod's repaint (spec 2.78; Kitten on #43);
- the profiler's per-hook key, so the tick runner gets its own row;
- the hub page's work in the park (stop the re-reads and scans while no list is shown);
- the `afterUpdate` hook's cost on Trading (about 0.2 ms a game frame in P, timer included);
- the Storage scroll's frames over 33 ms;
- the four gene places (9.10 b).
