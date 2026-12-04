# Session S18: BEAST, Gene Lens and ThirdTest together (phase 1 C1, C13–C15)

Status: done (results in section 9; C1's main-menu path in 9.10). Phase 1 plan step 13.

## 1. Bottom line

1.1. S18 runs BEAST 0.1 with its first real mod, Gene Lens 0.1, and ThirdTest. It decides:
- C1: they load together; quits are clean;
- C13: Gene Lens's badges are right;
- C14: BEAST and its mods add under 0.5 ms a game frame;
- C15: a page refresh with Gene Lens's badges takes at most 10% longer than without mods.

It also shows two S17b fixes in game: the mods line in the Build label's font, and the dialog text (that one only in S19).

1.2. Five starts in two parts:

| Start | Packs | For |
|---|---|---|
| 1 | BEAST, BEAST Debug, Gene Lens, ThirdTest | Part 1: everything working together; Gene Lens against PZ2QoL's numbers; BEAST Debug; a quit from a park |
| A1, A2 | FrameWatch only (no mods) | Part 2: the game's own frame times, twice, to know their spread |
| B | BEAST, Gene Lens, ThirdTest, FrameWatch | Part 2: the same actions with mods; BEAST's own timing (C14) |
| A3 | FrameWatch only | Part 2: no mods again (A-B-A) |

BEAST Debug is in start 1 only (plan 3.15). About 10 minutes for part 1 and 6 for each part 2 start.

1.3. **Method for C14 (approving review note).** Start-to-start drift is several ms (2.70, 2.71) and the target is 0.5 ms, so C14 isn't decided by comparing frame times. BEAST times its own page work instead and reports it every 10 s; Lua logs it per game frame (`page work on the hub page: X ms a game frame`; plan 9.8). That includes Gene Lens's and ThirdTest's render calls, and the largest pass gives 5.4b. Re-attaches are counted, not timed (`TIME_REATTACH` is off). BEAST's Lua work per frame is one call on `GameScript.OnAdvance` that returns at once when nothing is pending. It isn't timed, because a timer would cost more than the call; it shows in part 2's frame times.

1.4. **Method for C15 (approving review note).** Frame times from FrameWatch (S10's pack), in A-B-A order.
- **Spread first.** A1 and A2 run first; their spread is stated.
- **Actions.** Each start does the same actions, each three times: Storage sort, Storage scroll, Market next page.
- **Measure.** For each action, the median of the three longest frames.
- **Pass.** B's median is at most 10% above the mean of A1, A2 and A3.
- **Too noisy.** If A1 and A2 differ by more than 10% on an action, that action can't decide C15. It goes in the plan's section 9, not as a pass.
- **A1 stayed on the Trading tab** (FrameWatch's screens show no `HubAnimalStorage` in A1). So the Storage actions use A2 and A3: their spread is checked after B, and B is judged against their mean (still A-B-A). The Market next page uses A1, A2 and A3 as planned.

1.5. **Gene Lens against PZ2QoL.** The owner screenshotted PZ2QoL's badges on Storage before PZ2QoL came out (2026-12-03, Halcyon Kalahari Cradle #3, sorted by Species). Gene Lens uses PZ2QoL's score code unchanged and reads the same row values, so each animal's score and B must match (section 7). Names will show without PZ2QoL's gene digits: "Omorose", not "9288 Omorose 9999".

## 2. What is installed

| Pack | Source | Starts |
|---|---|---|
| BEAST 0.1.0 | `packs/BEAST`, `phase1/c-mods` | 1, B |
| BEAST Debug 0.1.0 | `packs/BEASTDebug` | 1 |
| Gene Lens 0.1.0 | `bendoerr/GeneLens` `pack/GeneLens`, `phase1/genelens-0.1` | 1, B |
| ThirdTest 0.2.0 | `lab/p1/ThirdTest` (`FAIL = 'none'`) | 1, B |
| FrameWatch 0.1.0 | `lab/x16/FrameWatch`, as in S10 | A1, A2, B, A3 |

2.1. Checked before install: every pack builds (`tools/build_pack.py`); BEAST's Lua and Node tests, Gene Lens's Node tests (with the PZ2QoL comparison) and the lab's `test_x16.lua` pass.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner has taken the PZ2QoL screenshots (done, 1.5) and quits the game | `PlanetZoo2.exe` not running |
| 3.2 | `beast_session_mods.py out` | sha256 equal, then removed |
| 3.3 | Copy `Saves\player` to `saves-backup\player-S18` | sha256 equal |
| 3.4 | Build and install start 1's packs | Build checks pass |

## 4. Part 1, start 1 (owner)

| Step | Do | Wait for |
|---|---|---|
| 4.1 | Launch. Stay on the main menu | Above the **Build** label: **`BEAST 0.1: BEASTDebug 0.1, GeneLens 0.1, ThirdTest 0.2`**, now in the Build label's font and fainter than it. A **BEAST** chip top right; ThirdTest's **Copy BEAST log** bottom right |
| 4.2 | Click the **BEAST** chip | A dark panel: `BEAST 0.1.0 · BEAST Debug 0.1.0 · N log lines`, buttons **Log**, **Packs (N)**, **Mods (3)**, **Older**, **Newer**, **Copy**, **Close**, and 12 log lines |
| 4.3 | Click **Packs**, then **Mods** | Packs: every loaded pack, Content0 to ThirdTest. Mods: four, each `ready`, with `pages: hub loaded` (ThirdTest also `park` later) |
| 4.4 | Click **Close**. Open a park (Kalahari Cradle #3), wait for its HUD, then open **Animal Trading & Storage**, **Storage** tab, sorted by **Species** (as the screenshots) | Each row: Gene Lens's badge (score pill, four bars, `B nn`), then ThirdTest's `T3 …` chip after it |
| 4.5 | Find the screenshot rows (African Leopard, African Savannah Elephant, African Wild Dog, Black Wildebeest, Cape Buffalo, Cheetah). Screenshot the same pages | Each animal's score and B as in section 7 |
| 4.6 | Sort by Maturity, then back by Species; scroll; search "Cheetah" | Badges stay with their animals; no flicker, none missing |
| 4.7 | **Trading** tab: a page of rows | Gene Lens's badge with **V**; ThirdTest's chip |
| 4.8 | Click the **BEAST** chip (it shows over the park too), then **Copy**. Paste into chat | **Copy** reads **`copied N lines (M characters)`** |
| 4.9 | Close Trading & Storage, then quit to the desktop from the park's menu. Say whether it closed cleanly | — |

## 5. Part 2 (owner): A1, A2, B, A3

5.1. Between starts the agent swaps the packs (table 1.2) and checks the quit. In every part 2 start:
- nothing new shows except, in B, the mods line and the badges;
- don't copy anything until the quit, because FrameWatch puts its results on the clipboard;
- after each step, keep your hands off for **5 s**, so FrameWatch's slow-frame list can tell the steps apart;
- from A2 on: wait **15 s** between the action groups (sorts, scrolls, Trading tab, next pages). FrameWatch doesn't log clicks, and in A1 the groups couldn't be told apart for certain;
- after closing Trading & Storage, quit without delay. FrameWatch keeps only the newest 400 slow frames, and the park adds about 9 a second.

| Step | Do |
|---|---|
| 5.2 | Launch. On the main menu, wait 20 s |
| 5.3 | Open Halcyon Kalahari Cradle #3. When it has loaded, wait 20 s |
| 5.4 | Open Animal Trading & Storage, **Storage** tab (5 s). **Sort by Species** (5 s), **by Maturity** (5 s), **by Species** (5 s) |
| 5.5 | **Scroll** down one screen, three times (5 s each) |
| 5.6 | **Trading** tab (5 s). **Next page** three times (5 s each) |
| 5.7 | **B only:** click ThirdTest's **Copy BEAST log** and paste it into chat (C14's timing lines) |
| 5.8 | Close Trading & Storage, wait 5 s, quit to the desktop from the park's menu. Paste the clipboard (FrameWatch's results). Say whether it closed cleanly. **From B on:** paste the clipboard as soon as Trading & Storage has closed and the park shows, then quit. FrameWatch copies its results at every world change, so that copy holds every Trading & Storage frame; in A2 the 37 s from the close to the quit left about 10 s of room in its 400-frame list |

## 6. After each start (agent)

6.1. The Steam log and the crash folders, as in S17 (5.2).

6.2. After A3: remove the test packs; put PZ2QoL and PZ2Guardian back with `beast_session_mods.py back` (sha256).

## 7. Gene Lens against PZ2QoL (1.5)

PZ2QoL's badges, read from the owner's screenshots (Storage, sorted by Species). Names are shown without PZ2QoL's gene digits.

| Species | Name | Maturity | ★ | Score | B |
|---|---|---|---|---|---|
| African Leopard | Omorose | 4.9 | 5992 | 92 | 88 |
| African Leopard | Gamba | 2.6 | 5259 | 96 | 95 |
| African Leopard | Thandiwe | 3.0 | 6000 | 85 | 79 |
| African Leopard | Akono | 2.5 | 3335 | 79 | 75 |
| African Leopard | Afiya | 15.0 | 6000 | 92 | 88 |
| African Leopard | Karimah | 2.8 | 5769 | 79 | 75 |
| African Leopard | Mablevi | 2.7 | 3578 | 83 | 80 |
| African Leopard | Chionesu | 5.9 | 6000 | 94 | 91 |
| African Savannah Elephant | Nyasha | 10.0 | 3488 | 92 | 90 |
| African Wild Dog | Ntsako | 2.7 | 2960 | 75 | 70 |
| African Wild Dog | Folami | 9.5 | 3000 | 88 | 86 |
| African Wild Dog | Juma | 5.8 | 3000 | 83 | 82 |
| African Wild Dog | Balozi | 1.7 | 2046 | 75 | 72 |
| African Wild Dog | Biton | 9.4 | 2929 | 79 | 77 |
| African Wild Dog | Brielle | 4.9 | 2683 | 83 | 82 |
| African Wild Dog | Ayabonga | 1.7 | 3000 | 85 | 87 |
| Black Wildebeest | Bothale | 0.0 | 1575 | 77 | 73 |
| Black Wildebeest | Ntando | 2.3 | 770 | 85 | 90 |
| Black Wildebeest | Babusi | 3.4 | 859 | 77 | 76 |
| Black Wildebeest | Juma | 10.0 | 983 | 75 | 79 |
| Cape Buffalo | Lodewikus | 4.2 | 1492 | 85 | 83 |
| Cape Buffalo | Amiel | 4.6 | 2267 | 85 | 88 |
| Cape Buffalo | Chane | 4.1 | 1818 | 79 | 81 |
| Cape Buffalo | Wekesa | 8.6 | 1934 | 73 | 74 |
| Cheetah | Nawaal | 10.3 | 6000 | 83 | 87 |
| Cheetah | Mandisa | 0.0 | 6375 | 69 | 63 |
| Cheetah | Mablevi | 0.0 | 6375 | 90 | 87 |
| Cheetah | Aanisah | 4.4 | 2536 | 75 | 68 |
| Cheetah | Enam | 0.0 | 6375 | 94 | 91 |
| Cheetah | Asma | 2.1 | 2565 | 71 | 66 |
| Cheetah | Khairi | 4.9 | 4500 | 83 | 77 |
| Cheetah | Almira | 4.2 | 3760 | 60 | 63 |

Read off screenshots, so a digit may be misread. A row that differs is checked again against the screenshot before it counts.

## 8. Pass

| Check | Pass |
|---|---|
| C1 | Start 1: the four mods ready and loaded on the hub page (BEAST Debug's Mods view and log); quit from a park clean. Start B: quit from a park clean. A third quit path, from the main menu, comes in S19 |
| C13 | Every row of section 7 that is still in Storage matches: score and B. Badges follow their animals through sorting, scrolling and search |
| C14 | In B, `page work on the hub page` under **0.5 ms a game frame** in every 10 s window with Trading or Storage open (BEAST, Gene Lens and ThirdTest together), and the worst pass under **5 ms** |
| C15 | Per 1.4 |
| Display | The mods line in the Build label's font; BEAST Debug's panel readable and its Copy working |

## 9. Results

9.1. **Start 1** (2026-12-03; BEAST `97ded16`, BEAST Debug 0.1.0, Gene Lens `e9db14d`, ThirdTest 0.2.0). **Passes, except one pass over 5 ms (9.1 d).**

| Check | Seen |
|---|---|
| Mods line | `BEAST 0.1: BEASTDebug 0.1, GeneLens 0.1, ThirdTest 0.2` above the Build label, in its font and fainter (owner: "The versions are perfect!") |
| BEAST Debug | The chip top right; the panel with Log (12 lines a page, Older/Newer), Packs (24, every one loaded), Mods (3: BEAST itself isn't one of its mods; the runbook's "4" was wrong), Copy: `copied` the versions, the packs, the mods and 66 log lines. It shows over the park too |
| Registration | `3 mods registered from 3 AddBEASTMod entries` at 1.75 s; `3 of 3 mod overlays mapped after 1 frames`; all three `hub loaded`, ThirdTest also `park loaded` |
| Gene Lens (C13) | Every row of section 7 on the owner's new screenshots matches on score and B, 21 of them, including Gamba 96/95, Nyasha 92/90, Folami 88/86, Ntando 85/90, Lodewikus 85/83 and Almira 60/63. The other 11 weren't on those pages (Storage went from 147 to 138 animals). Trading: V shows; a shoal shows "–" as in PZ2QoL; search ("Cheeta") keeps the badges right |
| Badges | Gene Lens's badge, then ThirdTest's chip, on every row; through sorting, scrolling and search, no flicker or missing badge seen |
| C14 (information; decided in B) | Trading and Storage open: **0.032–0.102 ms a game frame**, with BEAST Debug installed (its panel closed). Main menu: 0.005–0.006 ms |
| 5.4b | The worst pass was **5.66 ms** (the first Trading & Storage open: 91 passes, 4.9 ms of the mods' calls in that window) and **5.11 ms** once more; the rest were at most 3.7 ms |
| Quit | From the park: clean (21:20:09; no dump) |

9.1 d. **Fixed before start B:** a pass or scan now stops working rows out after 2 ms (`PASS_BUDGET_MS`), and the rest follow in the next passes, 16 ms later (`rows.test.mjs`). Gene Lens builds about 15–20 badges at once when a list opens or re-sorts, at about 0.25 ms each.

9.1 e. ThirdTest's chip reads `T3 [AnimalLis…`: the game's `appeal` value is a text key with the number inside, not display text. That's test equipment, and harmless.

9.2. **Part 2** (2026-12-04; A1, A2 by the owner; B, A3 by the agent with computer use; B: BEAST `a2d3645` (the code of `0c613d6`), Gene Lens `e9db14d`, ThirdTest 0.2.0, FrameWatch). **C14 passes. C15: the Market page and the Storage scroll pass; the Storage sort is 12% slower with the mods, over the 10% target.** Raw figures: the notes folder, `2026-12-04_S18-part2-framewatch-raw.md`.

| Check | Seen |
|---|---|
| Zoo | Halcyon Kalahari Cradle **#2** in all four starts (the owner's largest zoo; 5.3 said #3, start 1 used #3). The park ran at 52–55 ms a frame in all four |
| C14 | B, Trading and Storage open: **0.030–0.094 ms a game frame** in every 10 s window (BEAST, Gene Lens and ThirdTest). Main menu 0.004–0.018 ms. Worst pass **3.29 ms** (Storage opening), then 3.09; the rest at most 2.2 ms. 0 re-attaches |
| C15: Storage sort | Median of the three longest frames: A2 133 ms, A3 129 (3% apart; mean 131); **B 147 (145, 167, 147): +12%**. B's lowest (145) is above all six no-mods frames (127–138) |
| C15: Storage scroll | B and A3: no frame of 50 ms or more (FrameWatch's floor). A2's scrolls, by hand: at most 76 ms. No worse with the mods |
| C15: Market next page | A1 280, A2 288, A3 275 (5% apart; mean 281); **B 254: 10% faster** |
| Badges | Gene Lens's badge and ThirdTest's chip on every Storage and Trading row, through three sorts, three screens of scrolling and three Market pages |
| Quits | All four from the park: clean (06:56:03, 07:17:17, 07:32:28, 07:40:44; no dump) |
| Mods line | `BEAST 0.1: GeneLens 0.1, ThirdTest 0.2` above the Build label |

9.2 a. **Method changes.**
- A1 stayed on the Trading tab (1.4), so the Storage sort uses A2 and A3.
- B and A3 were run by the agent with computer use, at the same clock times between steps. Its screenshots cost nothing FrameWatch lists in the hub (no frame of 50 ms or more at their times); in the park one raised frames from about 52 to 58–67 ms for half a second.
- A wheel scroll from computer use moves the list one row, whatever its ticks, so "one screen" was ten wheel scrolls in a row. B and A3 scrolled the same rows; A2's hand scroll differs.
- FrameWatch's results were read from the clipboard right after Trading & Storage closed (5.8).
- B's main menu ran at 27 ms a frame for about 45 s because the game window started in the background (BEAST's timing lines: 151 game frames per 10 s there). It doesn't touch C15's actions; A3's window was brought forward at once (16.8 ms).

9.2 b. **Where the Storage sort's 16 ms goes: BEAST's re-attach hook (found in D1, 9.3).** In B, BEAST's timed work around the sorts was 3–5 ms (passes and the mods' calls). The re-attach hook wasn't timed (`TIME_REATTACH` off).

9.2 c. The first visible row's badge box is cut off by the top of the list (D1's screenshots: Gene Lens's score hidden, only part of the bars showing). In B this showed as ThirdTest's chip looking like an empty pill. Not looked into yet.

9.3. **D1, diagnostic** (2026-12-04, agent with computer use, same moves as B and A3; BEAST `a2d3645` built with `TIME_REATTACH = true`, Gene Lens, BEAST Debug for its Copy (panel closed during the actions), FrameWatch; no ThirdTest). Quit clean (07:53:10; no dump).

| Check | Seen |
|---|---|
| Storage sort | 137, 146, 158 ms (median **146**; B 147; no mods 131). **ThirdTest isn't the cost** |
| Market next page | 273, 275, 310 (median 275; no mods 281) |
| Re-attach hook, around each sort | **7.0, 6.8, 10.7 ms** per 10 s window, against passes of 3.5–4.6 ms (mods' calls 2.7–3.2 ms). The hook runs inside the game's re-render, so together they make about the 15 ms the sort frame gains |
| Re-attach hook, elsewhere | Franchise screens and loading (no rows on screen): **148–607 ms per 10 s, 0.25–1.65 ms a game frame**, over 5.4a's 0.5 ms. Opening Trading & Storage 245 ms; Market tab 84–97 ms per 10 s (0.14–0.16 ms a game frame; page work in all 0.24–0.27). Storage, quiet: 0–1.7 ms |
| Re-attaches | **0** in every window: the hook never had to put a box back |

9.3 a. **Cause.** `rowsUnder()` in `rowcore.js`: for an updated component that isn't inside a row, it runs `querySelectorAll` for rows over the component's whole subtree, on every update. The game's menus update many such components every frame. B carried the same cost untimed. C14's B figures (9.2) leave it out, so **C14 isn't met either** on the franchise screens.

9.3 b. **Fix** (`7f0d3ee`, plan 9.16): in the hook, a component outside a row only asks for a scan within 100 ms; while the last scan found no rows, the hook returns at once. A row component keeps its cached parent walk. Measured again in B2 (9.4).

9.4. **B2** (2026-12-04, agent with computer use, same moves; BEAST `7f0d3ee` built with `TIME_REATTACH = true`, Gene Lens, ThirdTest, FrameWatch: B's set). Quit clean (09:46:59; no dump). The run waited about 50 minutes on the Market tab for a clipboard grant; that doesn't touch the actions. **C14 and C15 met.**

| Check | Seen |
|---|---|
| C15: Storage sort | 131, 139, 159 ms: median **139**, **+6%** on the no-mods 131 (B 147, +12%) |
| C15: Market next page | 231, 225, 292: median 231 (no mods 281) |
| C15: Storage scroll | No frame of 50 ms or more |
| C14 (re-attach hook included and timed) | Menus, franchise screens, loading: 0.005–0.056 ms a game frame, the hook **0.0 ms** in every window (D1: up to 1.65 ms a game frame). Storage: 0.039–0.055, the hook 0–4.3 ms per 10 s around the sorts (D1: 7–11). Market tab: **0.232–0.297 ms a game frame**, the hook 60–91 ms and scans 41–49 ms per 10 s. Worst pass 2.18 ms |
| Badges | Right after every sort, scroll and page (score and B as before the fix) |

9.4 a. The timing build costs a little itself (two clock reads per hook call), so the shipped build is at or below these figures.

9.4 b. **Left over:**
- The third sort (Species, after Maturity) is slower with the mods in every run: B 147, D1 158, B2 159 ms against 127 and 127 without. The medians pass; the cause isn't known.
- On the Market tab, components outside the rows update all the time, so scans now run about 9 times a second (45 ms per 10 s). It's under 5.4a, with room for a later trim.

9.5. **B3** (2026-12-04, agent with computer use; BEAST `2d9e96c`, the shipped build with the hook untimed, the badge box moved into the row's name column; Gene Lens, ThirdTest, FrameWatch). Quit clean (10:01:19; no dump).

| Check | Seen |
|---|---|
| Badge place | At the right end of the name column, centred on the row, Gene Lens's badge over ThirdTest's chip; no badge crosses a list edge, first row included |
| C15 | Storage sorts 127, 139, 159 ms: median **139, +6%** (as B2). Market pages 291, 276, 288: median 288 (no mods 281, +2.5%, inside A1–A3's 275–288) |
| C14 | Menus 0.005–0.011 ms a game frame; Storage 0.037–0.049; Market 0.128–0.153; worst pass 2.68 ms |

9.5 a. **The "cut" first-row badge was mostly text not drawn.** With the box inside the row, the first visible row's last badge element (ThirdTest's chip here; in D1, Gene Lens's badge, then the only one) still showed without its text, after opening a tab, every sort and every scroll. Moving the mouse over that row made the text appear, and it stayed. So the text is in the page and the game's UI doesn't redraw it until something in the row changes. Gene Lens's badge on its own would show it the same way.

9.6. **B4–B6: the first rows** (2026-12-04, agent with computer use; BEAST and Gene Lens only, the real-world set; checks after opening Trading, two pages, opening Storage, three sorts and two scrolls, the mouse kept off the list). Each quit clean (10:25:07, 10:30:37, 10:35:21; no dump).

| Run | BEAST | Seen |
|---|---|---|
| B4 | `79e3a8b`: one frame of `opacity: 0.99` on a box, on the next frame and 300 ms after its badges change | First row without text on 5 of 6 changes. **On opening Storage the first row (Mandisa) showed the second row's badge (Babusi's 77/B 76) and Babusi's row none**; B3 did the same |
| B5 | `7b05b79`: the box taken out and put back 100 and 500 ms after a change | The same. Then, Storage opened again: the first row had **no box at all**, and hovering it showed none |
| B6 | `01255a8`: a host the game replaced is found anew in the row; no nudge | **Storage opens right** (Mandisa 69/B 63, Babusi 77/B 76); every row has its own badge. The first row's text is still missing on 3 of 9 changes (page 3, sort 2, one scroll) |

9.6 a. **The real bug, fixed in `01255a8`.** With the box in the label container (`2d9e96c`), BEAST checked a host only for "has no parent". When the game re-renders a list item, the old label container stays in a detached part of the page that still has parents, so the box stayed there, out of sight, or the row showed a stale copy. Now the host must still be inside its row (`hostInRow`); a Node test covers it and fails on the old check. Both redraw nudges are dropped: neither changed anything.

9.7. **Tests A and B, and `-dwebui`** (2026-12-04, agent with computer use; scratch builds, not committed; BEAST `01255a8` plus one change each, Gene Lens; same checks as B6). All quits clean (11:09:37, 11:15:32). A 0-byte `.dmp` the crash handler makes at each start went away at each clean exit.

| Run | Change | First rows |
|---|---|---|
| `-dwebui` | Launched once with it (`steam://run/3219030//-dwebui/`, Steam asked to confirm) | No port opened (8884, 9444 or any). Neither `PlanetZoo2.exe` nor `cohtml.WindowsDesktop.dll` holds "webui": retail has no Gameface inspector switch |
| A | A closing, nearly invisible `.` element after the mods' badges in every box | **No change**: first row without text on page 2, page 3 and the Maturity sort, as B6. Not the last element's place |
| B | `render(row, previous)`: Gene Lens updates its badge in place (text node values, classes, bar heights); BEAST leaves the same elements where they are | **First row right** on the sorts and the second scroll (Mablevi `90 B 87` after the Maturity sort). **Other rows broke**: after the sorts rows 2–4 showed a narrow empty pill; pages 2 and 3 a blank white pill on the first row. Hovering a broken row didn't mend it |

9.7 a. **Reading.** When BEAST changes its elements outside the game's own row update, the game's UI doesn't reliably lay out or draw them: new elements mostly work except the first row's text; changes in place mostly don't. The game's own row text and PZ2QoL (which changes its badge inside the game's update, `afterUpdate`) don't show it. Not proven which step of the game's UI drops the work; an in-page JS console (BEAST Debug) would let the live page be inspected and fixes tried without a build per try.

9.6 b. **Left open: the first visible row's badge text is sometimes not drawn** (about 1 change in 3): the right badge, tier colour and bars, no text, until the mouse passes over the row. It is the game's UI not drawing new text in that row; a style change and a re-insert of the box didn't wake it. Cosmetic; recorded for a later try (a fresh element a moment later, or text drawn as an image).

9.8. **Console session** (2026-12-04 11:41–12:03, agent with computer use; BEAST `fae4fc3` (code of `01255a8`), BEAST Console 0.1.0, Gene Lens `e9db14d`; Kalahari Cradle #2, Market pages 1–19). Quit clean (12:03:52; no dump). The owner's mods stay out until this work is done (owner, 2026-12-04).

9.8 a. **BEAST Console works in game.**
- The header reads `BEAST Console 0.1.0 · eval: Function`: `new Function` runs.
- Typing, paste and Enter work. Copy through Lua copied 1,431 characters.
- Every probe ran: `rows()`, `first()`, `dump()`, `stats()`, `actions()`, `copy()`, `MutationObserver`, `await frames()`.
- Gameface facts it found are in spec 2.77.

9.8 b. **Handling lessons.** Fixes for 0.1.1 are in plan 9.18.
- The chip often needs a hover and a second click.
- The panel grows upward from the bottom right, so the text box moves and the panel covers the Trading price column. Clicks inside the panel stay in it. Clear shrinks it.
- **With no page element focused, Enter on Trading selects the focused row** (it opened Fritz's detail panel, with Adopt). Before every Enter, zoom to check the line sits in the console's box.

9.8 c. **First-row text (9.6 b), what the console showed** (spec 2.78):

| Check | Result |
|---|---|
| How often | The first row's badge showed shapes and no text after 17 of 19 list changes (opening Trading, pages 2–19). The two that drew were shoals (`– B –`). Higher than B6's 3 in 9 |
| The page | Text nodes present, laid out (score 30.7×19.2 px), white or brown, opacity 1, visible; the same tree as row 2. The box's rect is right from the first check, 50 ms after the change, and doesn't move after |
| Drawn by | Any repaint of that screen region a few seconds later: a near-transparent element laid over the badge for 100 ms at 2 s or 5 s after the change; a style change on the badge or its box typed seconds later; the mouse over the row (the game re-renders it with `hover`) |
| Not drawn by | Repaints in the first second (the overlay at 0.3 s and 1 s); style changes on the box from a timer 0.3–3 s after the change (four tries); a background on the box from the start; Gene Lens without its `box-shadow` (a style rule); a class toggle or a text change on the text element undone within two frames; BEAST's passes moved out of `requestAnimationFrame` |
| Timing | After a page click the list stays empty for about 1 s while the page loads; BEAST builds the badges as the rows appear |

9.8 d. **Reading.** The text is in the page and laid out; Gameface doesn't draw it in that row until the region is repainted at least about 2 s after the badges are built, and nothing repaints it by itself. Why (fonts, images or the list loading) isn't known. The shadow is ruled out: with no shadow the text was still missing, and removing the shadow only helped because it repainted.

9.8 e. **Fix proposed (plan 9.18), not built:** BEAST's row helper lays one near-transparent element over the boxes it changed, for 100 ms, about 2.5 s after the change. That is a repaint, no change to any mod, a few DOM writes per list change. Test in the next session over 10 or more changes, with the mouse off the list.

9.9. **Late repaint, in game** (2026-12-04, agent with computer use; Gene Lens `e9db14d`, BEAST Console 0.1.0; Kalahari Cradle #2; the mouse kept off the list). Both quits clean (12:22:31, 12:28:55; no dump).

| Run | BEAST | First row |
|---|---|---|
| R1 | `ef5c202`: changed boxes repainted 2.5 s and 5 s later | Drawn by about 4.5 s after all 10 changes: opening Trading, pages 2–7, opening Storage, the Species and Maturity sorts. Blank at about 1.5 s on 7 of them, so the repaint drew them. **But the first row blinked:** blank for about 2 s every 10 s, while the rework rebuilt every badge |
| R2 | `9572a4b`: as R1, and a rebuilt badge equal to the one on the row is kept | Drawn by about 4.5 s after all 10 changes: opening Trading, pages 2–4, opening Storage, the Species, Maturity and Species sorts, a scroll, then two more sorts. No blink in a 13 s watch, or 11.5 s and 14.5 s after a change |

9.9 a. **Cost** (R2, `rowStats()` through the console, sampled every second over two sorts):
- 0.2–0.4 ms per repaint, counted in `passMs`;
- 2–4 repaints per list change (one per batch of changed rows, at 2.5 s and 5 s);
- none while nothing changes;
- the worst single piece of work stayed 1.8–3.6 ms (passes).

9.9 b. **Left:** the first row's text appears up to about 2.5 s after its badge, once the page has loaded. Closed for phase 1; why Gameface needs the repaint stays unknown (spec 2.78).

9.10. **C1's gap: Trading & Storage from the main menu** (2026-12-04 14:53–14:59, agent with computer use; BEAST and BEAST Debug `a089188`, Gene Lens `020af27`, ThirdTest 0.2.0, BEAST Console 0.1.0; the owner's mods out). **That path doesn't exist in build 27037565** (spec 2.81): Trading & Storage opens only with a park loaded. Everything else passes; one scan over 5.4b's 5 ms.

| Check | Seen |
|---|---|
| Main menu | Loaded-mods line `BEAST 0.1: BEASTConsole 0.1, BEASTDebug 0.1, GeneLens 0.1, ThirdTest 0.2`. Log: `4 mods registered from 4 AddBEASTMod entries`, `4 of 4 mod overlays mapped`, `beast.js started on the hub page 2 frames and 0.04 s after its list`, `4 of 4 mods loaded on the hub page`. No missing-clock line. Page work 0.005–0.008 ms a game frame |
| Main menu to Trading | Franchise, The Halcyon Collective: the parks tab, the reserves tab and a zoo's card (Travel to Zoo, edit, delete). No Trading & Storage entry. The game's code agrees: the hub draws its task bar only while a park is loaded (`HUBModule.js`, `isParkLoaded`), and `StartScreenHUD.SwitchToAnimalMarketOrStorageMode` refuses unless the market is enabled |
| Park (Kalahari Cradle #2) | Park page swapped; `beast.js started on the park page 1 frames and 0.03 s after its list`; `1 of 1 mods loaded on the park page` (ThirdTest) |
| Trading | Gene Lens's badge on every row: score, four bars, B, V. The bars are drawn, so the game sends genes as 0..1 (Gene Lens `73e6ce8` reads only that scale): Radomil's genes 58/75/83/83 show 75. A shoal shows `–`. ThirdTest's chip reads `T3 [AnimalLis…` (as in 9.1 e) |
| Storage | Score, bars and B on every row; no V |
| Page work, Trading and Storage | 0.036–0.181 ms a game frame (C14's 0.5 met); worst pass 2.15–2.24 ms; 2 repaints per change, 0.33–0.46 ms. **One scan took 17.6 ms**, in the window where Storage opened; every other scan stayed at or under 3.0 ms. Mod calls in that window: 1.6 ms in all. Cause not known: the 2 ms budget is checked between rows, so the time went inside one row or in the page query itself |
| Quit | From the park, clean (14:59:50; one Steam process, no dump) |

9.10 a. **C1 is met as far as the game allows.** The three quit paths are covered: from a park (S18, here) and from the main menu (S19, 9 times).

9.10 b. **Open: the 17.6 ms scan.** Once in 10 windows on Trading and Storage; S18's B and B2 saw at most 3.3 ms. Next timing session: time the scan's page query apart from its rows, and open Storage several times.
