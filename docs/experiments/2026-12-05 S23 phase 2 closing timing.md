# Session S23: phase 2's closing timing run (step 13), and S23b

Status: **run 2026-12-05** (S23 21:18–21:53 UTC, S23b 21:56–22:05 UTC), by the agent with computer use. Builds: S23's B with BEAST `main` `58c267e` (#47, step 13); S23b's B with BEAST `phase2/s23-putback-repaint` `0b2bf27`; Gene Lens `be56370`, ThirdTest 0.3 and FrameWatch 0.1.0 in both. Plan 12.4's pass lines: **G2's 5.4a and 5.4c's sorts met, 5.4b and the Storage scroll not met; G7 part; line b changed (deviation 9.14).** S23 found a regression in step 13: deduped put-back repaints made a 50–60 ms frame every 2.5 s on idle Trading. The fix is that the `afterUpdate` hook's put-backs queue no repaint (`0b2bf27`). S23b confirms it.

## 1. Bottom line

1.1. S23 is plan 12.4's A-B-A (A0 warm-up, A1, A2, B, A3) after step 13, with S21 runbook 1.2's rule and S21's actions. S23b is one more B start with the fix, to confirm the fix only. It isn't a new A-B-A.

1.2. **Verdicts** (plan 12.4):

| Line | Verdict | Evidence |
|---|---|---|
| G2, 5.4a | **Met by the timers:** about 0.12 ms a game frame on idle Trading with `before`, 0.1 ms on Storage, 0.3 ms in the park, BEAST's Lua included. FrameWatch showed S23's repaint frames, which the fix removes (S23b) | 3.2, 3.5 |
| G2, 5.4b | **Not met.** Passes and slices stay in budget except rows named by `rowMax`/`rowMod`/`rowReadMax`, plus two kinds of miss. (1) A one-row overshoot when a row is slower than the last: passes of 2.03, 2.08 and 2.89 ms, slices of 3.26, 3.39 and 4.00 ms. (2) One slice of 6.739 ms in S23 whose slowest row read took 0.21 ms (cause not known) | 3.3 |
| G2, 5.4c | **Met for the Storage sort** (B −0.3%, S23b +6.2%). **Market next page and sort can't decide** (A spreads 12.3% and 15.2%). **Storage scroll not met on frames over 33 ms**: no frame of 50 ms or more, but 73 frames over 33 ms against 9–14 | 3.1 |
| G7 | **Part.** Keys and re-reads are right: no miss, key-field or unreadable line in B or S23b, and the list after the park starts with a fresh read. Slices are as 5.4b's | 3.3, 3.6 |
| b | **Changed (deviation 9.14).** The `before` chip was drawn on every zoomed Trading row in both B starts. 12.4's "`repaints` above 0 on idle Trading" assumed deduped put-back repaints. S23 showed they cost a frame every 2.5 s, so the hook's put-backs now queue none: S23b had 0 repaints on idle Trading and the chip was still drawn | 3.4 |
| d | **Works on a list's change; doesn't idle in the park.** The hidden hub page keeps the Trading and Storage rows in its DOM, so the lists still count as shown | 3.6 |
| Quits | **Met.** Six clean quits, no new dump | 2.1 |

1.3. **Recommendation.** Merge the fix. Close G2 (5.4b, the scroll's frames over 33 ms) and G7 as deviations carried into the next phase, as plan 12.5 recommends (9.15, 10.5). The items are listed in section 4; they go to phase 4, since the owner skipped phase 3 (spec 6.1).

## 2. Run

2.1. **Starts:**

| Start | Packs | Launch, quit (UTC) | Quit |
|---|---|---|---|
| A0 (warm-up) | none | 21:18:46, 21:24:26 | clean |
| A1 | none | 21:24:51, 21:30:30 | clean |
| A2 | none | 21:30:55, 21:36:36 | clean |
| B | BEAST `58c267e`, Gene Lens, ThirdTest 0.3, FrameWatch | 21:37:02, 21:46:58 | clean |
| A3 | none | 21:47:24, 21:53:05 | clean |
| S23b B | BEAST `0b2bf27`, as B | 21:56:35, 22:05:42 | clean |

- A starts ran FrameWatch alone.
- No new file in `%LOCALAPPDATA%\CrashDumps` (newest 2026-11-24). Profile backups: `player-S23`, `player-S23b`.
- `ovldata` was restored after each run (`removed-mods\S23-*`, `S23b-*`), FrameWatch removed.
- Raw files are in notes folder `2026-12-05_S23_raw`:
  - each start's FrameWatch copy;
  - B's and S23b's BEAST logs;
  - S23b's FrameWatch copy after its idle minute (`B2_framewatch_idle.txt`);
  - wall times.

2.2. **Method.** S21 runbook 1.2: per action, each instance's longest frame and the median of three instances. B is judged against the mean of A1–A3. An A spread over 10% can't decide.
- Trading's actions are read from frames of 150 ms or more, so B's repaint frames (50–100 ms) don't split or merge its action clusters.
- S23b's timing differs from B's:
  - next page every 3.8 s, not 5 s;
  - a 166 s Storage visit against 87 s (a pause between the sorts and the scroll).
- Its Q1 figures are shown, but S23b was run to check the repaints.

## 3. Results

3.1. **5.4c, FrameWatch** (each action's median of its three instances' longest frames, ms):

| Action | A1 | A2 | A3 | A mean | A spread | B | B against A | S23b |
|---|---|---|---|---|---|---|---|---|
| Storage sort | 129 | 122 | 122 | 124.3 | 5.6% | 124 | −0.3% | 132 (+6.2%) |
| Market next page | 253 | 280 | 248 | 260.3 | 12.3%, can't decide | 246 | −5.5% | 278 (+6.8%) |
| Market sort | 183 | 198 | 213 | 198.0 | 15.2%, can't decide | 215 | +8.6% | 216 (+9.1%) |

- **Storage scroll:** no frame of 50 ms or more after the sorts in any start.
- On Storage, B had **73 frames over 33 ms against 9, 11, 12 and 14** (A0–A3), with the same 16.8 ms mean (S21: 69 against 12–13). S23b had 58 over its longer visit.
- The scroll's cost is unchanged by step 13 and the fix, so 5.4c's scroll line isn't met (plan 12.5).
- **The Market sort's middle instance** is the slowest in every start (259–323 ms against 180–216 for the first and third). This makes the A spread too wide to decide.

3.2. **5.4a, steady play** (B's timing lines, whole 10 s windows; Lua from S21 P's profiler, which step 13 didn't change):

| Place | Row helper (put-backs included) | Data layer | BEAST's Lua (S21 P) | Total |
|---|---|---|---|---|
| Trading, idle, `before` chip (B) | 0.073–0.076 ms a game frame | 0.001 ms | 0.039 ms | about 0.12 ms |
| Trading, idle, `before` chip (S23b) | 0.080–0.082 ms | 0.001 ms | 0.039 ms | about 0.12 ms |
| Storage, idle (B) | 0.028–0.053 ms | 0.009–0.016 ms | 0.042 ms | about 0.1 ms |
| Park, Trading & Storage closed (B) | **0.17–0.25 ms** | 0.030–0.044 ms | 0.046 ms | about 0.3 ms |

- **Put-backs, timed now (12.3 c):** about 6,590 per 10 s on idle Trading (11 a game frame), costing 20.0–20.9 ms per 10 s (0.034 ms a game frame); the slowest was 0.01–0.15 ms.
- **What the timers don't see** is the game's own work for a repaint overlay (3.4).

3.3. **5.4b and G7, budgets** (B, then S23b):

| Kind | Over budget | Named |
|---|---|---|
| Pass (2 ms) | B: 16.66, 3.70, 2.35, 2.26 ms · S23b: 14.37, 5.34, 4.49, 2.18 ms | Each holds one row of about its time: Gene Lens's 16.65, 3.69, 2.10, 2.42; BEAST's 13.36 (at a Market sort); Gene Lens's 5.33, 4.48, 2.18 |
| Pass, one-row overshoot | B: 2.03, 2.08 ms · S23b: 2.89 ms | No; the last row was slower than the one before it (slowest 0.82–1.26 ms) |
| Scan | B: 5.82, 7.95 ms | The page query: 4.16 and 6.07 ms; the slowest row was under 0.7 ms (G8: cause named) |
| Slice (3 ms) | B: 4.66, 6.66 ms | Rows of 4.08 and 4.63 ms (`rowReadMax`) |
| Slice, one-row overshoot | B: 3.26, 4.00 ms · S23b: 3.39, 3.10 ms | No; the last row was slower than the one before it (`rowReadMax` 0.73–1.16 ms) |
| Slice, not explained | B: **6.739 ms** | No: the slowest row read was 0.21 ms, and subscribers had no time in that window. Not seen in S23b |

- The predictive stop (12.3 a) removed S21's routine overshoot. Ordinary passes now end at 0.8–1.9 ms and slices at 2.95–3.0 ms.
- What's left is the stop's own limit, a row slower than the last. The stop can't see that row coming.

3.4. **b, the repaint queue.**

| | S21 B (before step 13) | S23 B (step 13: put-backs deduped) | S23b (`0b2bf27`: the hook's put-backs queue none) |
|---|---|---|---|
| Repaints on idle Trading | 0 (the queue flooded and evicted them) | 3–4 per 10 s | **0** |
| Slow frames on idle Trading (FrameWatch, 50 ms or more) | none | 51–60 ms every 2.4–2.5 s (7 in the 20 s between the last page and the first sort) | **none in that window after the last page's two repaints; none in a 57 s idle minute** after the opening's two |
| `before` chip on every zoomed row | yes | yes | yes |

- **Each repaint overlay costs the game one frame of 50–60 ms** (spec 2.87).
  - In S23 B, the `before` box was dropped and put back about 11 times a game frame. Its deduped repaints therefore fell due every 2.5 s, forever.
  - The hook's put-back happens inside the game's own redraw, so no frame is drawn without the box. It draws right without a repaint (S21 B had none, S23b none), so `0b2bf27` queues none for it.
  - A box the scan or a pass puts back (`lookRow`) still queues its pair. A frame was drawn without it, so it is a change on screen, as in 2.78 (Kitten on #48).
- A content change (new badges, or a box moved to a new host) still queues its pair at 2.5 s and 5 s (spec 2.78).
  - In S23b each page change and sort gave two 50–66 ms frames at about +2.5 s and +5 s. A has none of these.
  - They are the repaints working as designed. Their cost is a phase 4 item (4 e).
- S23b's idle Trading minute averaged 16.9 ms a frame, about Storage's mean (16.8 ms) in every start.

3.5. **Trading's mean frame** (FrameWatch screen table, all Trading visits): A 17.2–17.4 ms, B 18.7 ms, S23b 20.2 ms. S23b's visits were shorter and denser with actions, so the content-change repaints weigh more. Its idle minute alone was 16.9 ms (3.4).

3.6. **G7 and d after the park.**
- On each reopen after the park, the first data layer line shows fresh reads (`2 reads, 0 re-reads`) before any re-read, so the list starts again from a full read (12.3 d).
- After Trading & Storage closes, the Storage list's rows stay in the hidden hub page's DOM, so the list still counts as shown. As in S21, the list is re-read every 10 s in the park (104 rows), and the row helper scans 49–58 times per 10 s, against about 20 on an idle screen (spec 2.88).
- `shown` works when a list's rows leave the DOM, but the hub page's lists don't leave it, so the park's work stays (0.17–0.25 ms a game frame). Telling that the page is hidden needs another signal (4 a).

## 4. Follow-ups (phase 4; phase 3 skipped, spec 6.1)

| # | Item | From |
|---|---|---|
| a | Visibility: stop the hub page's list work while the page is hidden in the park (a world event or the page's own visibility, not row presence) | 3.6; 12.3 d |
| b | The 6.739 ms slice with no slow row: find what ran inside it | 3.3 |
| c | The one-row overshoot when a row is slower than the last (passes to 2.9 ms, slices to 4.0 ms): a per-frame row allowance, or a row-time estimate from the slowest recent row | 3.3; Kitten's `sliceRows` nit on #47 |
| d | The Storage scroll's frames over 33 ms (73 against 9–14) | 3.1; S21 9.2 |
| e | The repaint overlay's 50–60 ms frame: one overlay for every box due in a window (they are already batched per change), or a cheaper repaint | 3.4 |
| f | The Market sort's slow middle instance: why the second sort is slower in every start, mods or not | 3.1 |
| g | Count the scan's and the passes' put-backs on the timing line. Each queues a repaint pair, and today only the hook's put-backs are counted. A dropped box that missed the hook would be put back every 500 ms, costing a 50–60 ms frame each time, and nothing would show it | Kitten on #48 |
| h | Plan 12.3 f–k, as they stand | plan 12.3 |
