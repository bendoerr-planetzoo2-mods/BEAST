# Session S21: phase 2 timing (the data layer, row helper 2, Gene Lens 0.2)

Status: **runbook, not run.** For review point B (phase 2 plan 3.14, step 8). Run by the agent with computer use once the three builds in section 2 are merged, the reviewers' findings are fixed, and the owner has OK'd the installs. Results go in section 9.

## 1. Bottom line

1.1. S21 is phase 2's timing session (plan step 12). It proves in game what steps 5–8 built offline: one shared read of the hub lists, badges from it, places, row classes, and the profiler. It answers:

| # | Question | Plan | Evidence |
|---|---|---|---|
| Q1 | A page action with mods takes at most 10% longer than without (5.4c) | G2, 3.7 | FrameWatch, A-B-A (1.2): Storage sort, Storage scroll, Market next page |
| Q2 | In steady play BEAST and its mods add under 0.5 ms a game frame (5.4a), a list open and idle | G2, G7 | BEAST's timing lines (page work per game frame, the row helper's and the data layer's) and the profiler's Lua total, 60 s each on Trading, Storage and the park |
| Q3 | No frame gets more than 5 ms of mod work (5.4b); no scan over 5 ms | G8 | The timing lines' `passMax`, `scanMax`, `queryMax`, `rowMax` and `rowMod`, and the data layer's slowest slice |
| Q4 | Badges follow the animal after a sort and after a scroll, the rows on screen match the data layer, and every key field is there | 9.8, 9.9 a | Gene Lens's scores on the same animal before and after a sort (names compared), and after each Storage scroll (recycled row elements, no list event: Kitten on #37); no `matched the data layer` line, and no `key field(s) missing` or `rows unreadable` line (the data layer's report, #33) in the log |
| Q5 | A mod's own anchor with `before` leaves the game's row intact on a sorted Market list, and what it costs | 9.9 b (Kitten on #34, #37) | ThirdTest's own-anchor badge (2.2) on Trading through three sorts and three pages: the row's columns stay in their places, the price button stays whole and clickable-looking, no text lands in another column. And its cost: B's `reattach` and `repaints` against P's on the same Trading minute (P has `end` badges only, 3). Kitten read the game's preact (`innerDiffNode`): it never patches BEAST's box as a game element, but a box placed before a managed sibling is removed on every re-diff of its parent and put back by the re-attach |
| Q6 | Gene Lens 0.2: the best-value star and the dim come only on a complete list, the dim through `rowClass` | G2, D3, step 10 | Gene Lens's lines; a dimmed row stays dimmed through a sort and a redraw |
| Q7 | The profiler, on, gives the per-mod split through nested hooks, an around and the tick runner; off, it costs nothing visible | G9, 3.8 | P start (1.3), with HookTest A and B added (a `before`, an `around` on the same function, ticks): BEAST Debug's Profile view and its Copy. Gene Lens and ThirdTest have no Lua hooks or ticks, so their cost is the page timing lines' (Q2, Q3), not the profiler's (Kitten on #37). B ran with it off (no BEAST Debug) |
| Q8 | Clean quits, no crash, the profile intact; listeners held into a quit are safe (2.69) | 9.8 c | The quit trace, the Steam log and the crash folders after every quit; the Franchise lists the owner's zoos every start |

1.2. **Method for Q1** (S18 runbook 1.4, phase 1's C15, unchanged). Frame times come from FrameWatch, in the order A1, A2, B, A3, all in one session.
- **Actions:** each start does the same three groups, three times each: Storage sort, Storage scroll, Market next page.
- **Measure:** for each action, the median of the three longest frames.
- **Pass:** B's median is at most 10% above the mean of A1, A2 and A3.
- **Too noisy:** if A1 and A2 differ by more than 10% on an action, that action can't decide Q1. It goes in the plan's section 9, not as a pass.
- **No comparison with S18's numbers.** Starts drift (2.71), so only this session's A starts count.
- **Phase 1's open timings:** the third Storage sort with mods (147–159 ms against 127, plan 9.16) and the 17.6 ms scan (9.25) are read in B: the sort's frames and the timing line's `scanMax`/`queryMax`/`rowMax`.

1.3. **P start, after A3.** B's packs, with ThirdTest 0.2 (no own anchor) in place of 0.3, plus BEAST Debug 0.2.0, BEAST Console and HookTest A and B, profiler on. HookTest is the only Lua that hooks and ticks, so P is where the profiler's self time is checked in game. P does Q2's idle minutes again for the Lua split, and its Trading minute gives the `end`-only `reattach` and `repaints` counts Q5 compares B's with. It runs after the timing starts, so the profiler's and HookTest's cost never enters Q1.

1.4. **If a check fails,** record it in section 9 and finish the session; nothing in S21 is worth a broken quit. A Q5 failure (the row misdrawn, or the price button hidden) means `before`/`after`/`start` stay undocumented for mods, and spec 4.7 says only `end` is safe. That is a finding, not a stop.

## 2. Built before S21 (each its own PR, reviewed)

| # | Build | Why |
|---|---|---|
| 2.1 | **Gene Lens 0.2** (step 10, `bendoerr/GeneLens`): badges through the new row API, the best-value star and the dim on a complete list, the dim through `rowClass`, its setting in the page store | Q4, Q6 |
| 2.2 | **ThirdTest 0.3** (`lab/p1/ThirdTest`): one more badge, place `{ anchor: '.ListItem_subLabel', at: 'before' }` on Trading, a short chip ("T3b"). Its "Copy BEAST log" button stays (B has no BEAST Debug) | Q5: a box among preact's own children in the name column, on the Market list that redraws about 250 times a game frame (2.75) |
| 2.3 | **The data layer's timing line** (`datacore.js`, `data.js`): its own figures every 10 s like the row helper's (`reads`, `rereads`, `rows`, `sliceMs`, `sliceMax`), and Lua's log per game frame (C14) | Q2, Q3: the data layer reads in its own frame callback, so the row helper's line doesn't include it |

## 3. What is installed

| Pack | Source | A1, A2, A3 | B | P |
|---|---|---|---|---|
| FrameWatch 0.1.0 | `lab/x16/FrameWatch` | yes | yes | no |
| BEAST | `main` after 2.3 | no | yes | yes |
| Gene Lens 0.2 | `bendoerr/GeneLens` `main` after 2.1 | no | yes | yes |
| ThirdTest 0.3 | `lab/p1/ThirdTest` after 2.2 | no | yes | no |
| ThirdTest 0.2 | `lab/p1/ThirdTest` before 2.2 (`end` badges only) | no | no | yes (Q5's comparison) |
| BEAST Debug 0.2.0 | `packs/BEASTDebug` | no | no | yes |
| BEAST Console | `packs/BEASTConsole` | no | no | yes (Q4's names, Q5's dumps) |
| HookTest A and B | `lab/p2/HookTest` | no | no | yes (Q7: a `before`, an `around`, ticks) |

SearchFix stays out, and HookTest outside P; the owner's PZ2QoL and PZ2Guardian stay out. Every pack builds first (`tools/build_pack.py`), and BEAST's, Gene Lens's and the lab's tests pass.

## 4. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 4.1 | A game lock note in the notes folder (`GAME-IN-USE-beast-S21`) | No other session's note says IN USE |
| 4.2 | Copy `Saves\player` to `saves-backup\player-S21` | sha256 equal |
| 4.3 | `beast_session_mods.py out` (notes folder): the owner's mods out | sha256 equal, then removed |
| 4.4 | Install A's packs (FrameWatch only) | Installed sha1 equal to the builds |

## 5. The starts (agent, computer use)

5.1. **In every timing start (A1, A2, B, A3):**
- the same zoo, Halcyon Kalahari Cradle #2, reached the same way (Franchise, Halcyon, the zoo, Travel);
- the game window in front from launch (S18: a window left behind ran at 27 ms a frame);
- after each step, hands off for **5 s**, and **15 s** between action groups, so FrameWatch's slow-frame list can tell them apart;
- nothing copied until the quit: FrameWatch puts its results on the clipboard;
- after closing Trading & Storage, the clipboard read at once, then the quit (FrameWatch keeps only its newest 400 slow frames).

| Step | Do |
|---|---|
| 5.2 | Launch; Continue on the mods notice. On the main menu, wait 20 s |
| 5.3 | Open the zoo. When it has loaded, wait 20 s |
| 5.4 | Animal Trading & Storage, **Storage** tab (5 s). Sort by Species (5 s), by Maturity (5 s), by Species (5 s) |
| 5.5 | Scroll down one screen, three times (5 s each) |
| 5.6 | **Trading** tab (5 s). Next page three times (5 s each) |
| 5.7 | **B only:** Q2: 60 s idle on Trading, then the Storage tab and 60 s idle, then close Trading & Storage and 60 s in the park. Then ThirdTest's **Copy BEAST log**, read from the clipboard (the timing lines, Q2, Q3; the absent `matched the data layer` line, Q4) |
| 5.8 | Close Trading & Storage, read the clipboard (FrameWatch), quit to the desktop from the park's menu |

5.9. **B, during 5.4–5.6 (Q4, Q5, Q6):** before the first Storage sort, note the first three rows' names and Gene Lens scores from a zoom; after it, find the same names and check their scores. After each Storage scroll (5.5), note the top three rows' names and scores, and check each badge's score is its own animal's (the Repeater moves row elements to other slots with no list event: Kitten on #37). On Trading, after each next page, zoom one row: ThirdTest's "T3b" chip sits in the name column before the name line; the columns, the countdown and the price button are where A's starts showed them. Gene Lens's dimmed rows (if its setting dims any) stay dimmed through the sorts.

5.10. **P (after A3):** B's packs plus BEAST Debug and BEAST Console. Zoo and Trading & Storage as above, then:
- BEAST Debug's **Profile** view, **Start**; 60 s idle on Trading, 60 s on Storage, 60 s in the park (HookTest's hooked function and ticks run in the park); **Stop**; **Copy**, read from the clipboard (Q7, Q2's Lua split);
- BEAST Console: `rows()` before and after a Storage sort (Q4: each animal's badge follows it), and `dump(first().el)` on a Trading row with ThirdTest's chip (Q5);
- quit from the park.

## 6. After each start (agent)

6.1. The quit: the Steam log's `game stopped`, both crash folders (`%LOCALAPPDATA%\CrashDumps`, `%LOCALAPPDATA%\Temp\Frontier`), and the profile's size. A crash: stop, keep the dump, record it (section 9), and ask the owner before another start.

6.2. Between starts, swap the packs (section 3); installed sha1 equal to the builds.

6.3. After P: remove the test packs; `beast_session_mods.py back` (sha256); the lock note to DONE.

## 7. Pass

| Q | Pass |
|---|---|
| Q1 | Per 1.2, each action; a too-noisy action is recorded, not passed |
| Q2 | Every 60 s idle minute under 0.5 ms a game frame on average: page work (row helper + data layer) plus Lua; 5.4a is a steady-play average. Also reported: the worst 10 s timing window inside each minute, where the 10 s re-read and rework land (Kitten on #37) |
| Q3 | No `passMax`, `scanMax` or data layer `sliceMax` over 5 ms; `queryMax` and `rowMax` named if a scan comes near it |
| Q4 | Every noted animal shows its own score after the sort and after each scroll; no `matched the data layer`, `key field(s) missing` or `rows unreadable` line. A key-field line is a finding for 9.8 (a), not a failed badge check |
| Q5 | No misdrawn row on any of the six Trading views; the price button whole; or a finding (1.4). B's and P's `reattach` and `repaints` per game frame on the Trading minute recorded; a large jump with the `before` badge means own anchors at `start`, `before` and `after` cost a re-attach on every redraw of their parent even when they look right, and spec 4.7 says so |
| Q6 | Star and dim present only after a complete list; the dim kept through a sort |
| Q7 | The Profile view lists HookTestA's and HookTestB's hooks and ticks with plausible self times; BEAST's tick runner shows its own work, not the ticks'; the around's row leaves out the hooked function; Copy carries it |
| Q8 | Five clean quits, no dump, the profile loads every start |

## 8. Open before the run

8.1. The gene columns' order on Trading (`geneticStat` ×4, survey 3.6) isn't known, so they aren't named places yet (9.9 b). P's `dump(first().el)` may settle it from the header icons; if it does, step 7's places get four more names after S21.

8.2. **Unverified: whether the game's performance timer is a 32-bit float** (Old Man on #37). If it is, tick budgets and the profiler's times lose precision as the game's Lua numbers do (2.73). P's Copy shows it if self times come out in steps of about 15 µs.

## 9. Results

Not run.
