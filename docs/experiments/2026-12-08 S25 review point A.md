# S25: review point A, the S24 follow-ups (2026-12-08)

Status: run 2026-12-08, 00:52–02:07 UTC, by the agent with computer use. Eleven starts, every quit clean, no crash files. Raw files: notes folder `2026-12-08_S25_raw`. Follow-ups: [S24 results](2026-12-07%20S24%20phase%204%20part%20A%20smoke.md) 10.8.

## 1. Bottom line

1.1. **Every S24 follow-up is closed, fixed or explained** (section 2).

1.2. **f, the slower Market next page, was likely BEAST's and Gene Lens Master's stylesheets,** not the hook, the badges or the repaint. A descendant rule keyed on `*` (`.BEAST_rowBadges *`, `.BEAST_chip *`, `.BEAST_banner *`, `.GeneLensMaster_badge *`) is tried on every element of the page at each restyle, and walks its ancestors. With those rules rewritten, next page fell from 275–294 ms in every earlier B start to 254, under the no-mods start's 270 (section 3). **The sorts show no effect either way:** they were within 10% of no mods before and after, inside the run's spread. With one A start, f closes fully only after an A-B with three A starts: the first timed session of part B.

1.3. **e, the repaint overlay, stays.** Without a repaint the first row's badge text stays undrawn (spec 2.78 still happens). A class toggle on the row didn't draw it; opacity had no case to prove it.

## 2. The follow-ups

| # | S24 follow-up | Outcome | Where |
|---|---|---|---|
| a | Scans in the park | **Fixed and seen:** no page-work line in the park for 60 s | #58 |
| b | An 18.8 ms slice with no slow row | **Split in place; didn't repeat.** Slowest slice 2.7 ms in S25 (12 rows read in 1.8 ms). Likely the page's memory clean-up, as c | #58 |
| c | Slow rows | **Not the mods' code; the cause isn't known.** The slow row is Gene Lens Master's call, 3.5–4.7 ms, after sorts. In game, its badge builds in 0.07–0.12 ms (4,000 builds, none over 1 ms), and its nine value reads take at most 0.18 ms (221 rows, all from BEAST's record). BEAST's one slow row was a 16 ms identity read at the first pass. **Hypothesis:** pauses of the page's memory clean-up after the game's own redraw. S25 observed none. It is disproved if slow rows don't line up with the engine's garbage-collection markers, or come with no game redraw before them | 3.3 |
| d | Put-back counts cut off | **Fixed:** own line. S25's starts had no put-backs: S24's came with ThirdTest | #58 |
| e | The repaint overlay's 55 ms frame | **Overlay stays.** `off`: first-row text undrawn in 3 of about 30 changes. `class`: a reproduced case stayed undrawn through both pokes, so class was taken out of `setRepaint` (#58). `opacity`: no case reproduced in 12 tries. The overlay's frames come 2.5 s and 5 s after a change, not in the action's frame | #58, 3.2 |
| f | Market next page +11% | **Next page likely fixed: the stylesheets** (1.2). Sorts: no effect shown. Closes after an A-B with three A starts (part B's first timed session) | this PR; GeneLensMaster#6 |
| g | Market sort undecided | **Done:** Species and Maturity scored apart (section 3) | 3.1 |
| h | Dim chip over the park | **Fixed and seen:** gone after Trading & Storage closes | #58, GeneLensMaster#4 |
| i | Guard line `open` while shut | **Fixed and seen:** `shut: no open park` on the menu | #58 |
| j | False `error` at park load | **Fixed and seen:** `info` line, no error | #58 |
| k | h4, h5 | **h4:** the `afterUpdate` hook timed 64–127 ms per 10 s on Trading (timing build; its own clock reads count in it), but taking it away changed no frame (B4). **h5:** profiler calls of 0.048 and 0.055 ms at game time about 280 s, where a 32-bit float of game seconds steps by 30.5 µs: the timer is finer | 3.2 |
| l | Mods notice | **Dropped** (owner) | |

## 3. Results

3.1. **Trading, longest frame per action** (FrameWatch; median of instances 2–5 for next page; Maturity sorts 3, 5, 7 and Species 2, 4, 6 of seven). Every B start had BEAST Debug and BEAST Console too.

| Start | Packs and change | Next page | Maturity | Species |
|---|---|---|---|---|
| A1 | none | 270 | 196 | 261 |
| B1 | BEAST, Gene Lens Master; repaint overlay | 291 | 208 | 311 |
| B2 | B1, repaint `off` | 284 | 216 | 304 |
| P1 | B1, timing build | 275.5 | 209 | 330 |
| B3 | B1, the hook once a render (#59), badge by one `innerHTML` (GeneLensMaster#5) | 280 | 206 | 321 |
| P2 | B3, timing build | 288 | 203 | 286 |
| B4 | BEAST alone: no badge, so no hook installed | 293.5 | 204 | 291 |
| **B5** | B3's BEAST and Gene Lens Master without `innerHTML`, **both stylesheets fixed** | **254 (−5.9%)** | **211 (+7.7%)** | **278 (+6.5%)** |

- B4 is as slow as B1 with no hook and no badge: the cost was BEAST being on the page. B5's next page drops it. B5 changed both stylesheets at once, so the two aren't apart.
- The sorts: Maturity in B5 (211) sits inside B1–B4 (203–216); Species (278) is the lowest B, but same-pack starts spread about 15% (B1 311, P1 330, P2 286). No effect shown either way.
- #59 and GeneLensMaster#5 changed no frame (B3 against B1) and are closed. B5 ran with #59; B4 shows the hook adds no frame time.
- One A start. S24's A spread was 4.3–10.1%, so one start a side decides only gaps this size.

3.2. **Repaint and hook:**
- Overlay frames: B1 had 14 frames of 50–82 ms outside the actions, 2.5 s and 5 s after changes; B2 (`off`) had none.
- Without a repaint, Nile Monitor, Common Hippopotamus and Diamondback Terrapin rows kept the badge's shapes without its text. With `class`, the terrapin row stayed so at 1.5, 3.2 and about 7 s.
- Hook (timing build): P1 76–127 ms per 10 s; P2 (with #59) 64–105 ms.

3.3. **Slow rows** (`rowtiming`, the slowest row of each 10 s): next-page windows 0.5–3.4 ms, sort windows 3.5–4.7 ms, nearly all inside Gene Lens Master's call. In-game checks from BEAST Console (B3) are in 2 c.

## 4. Changes

| PR | Change |
|---|---|
| #58 (merged `825f37b`) | a, b's split, c's row split, d, e's repaint switch, i, j |
| GeneLensMaster#4 (merged `cb2a81b`) | h |
| this PR | f: `fieldkit.css` rules keyed on `> *` or a class, never ` *`; a test keeps any other universal key out; the rule for badge mods in `rows.js`; this report |
| GeneLensMaster#6 | f: the badge's own classes instead of `.GeneLensMaster_badge *` |
| #59, GeneLensMaster#5 | Closed: no frame changed |
