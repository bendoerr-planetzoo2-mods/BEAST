# S29: the Trade Center Master UI pass in the game (2026-12-10)

Status: four short runs on 2026-12-10, by the agent with computer use (full-screen control, approved at the owner's computer), on Halcyon Kalahari Cradle #2. Game build 1.0.14.1067620 (Steam 27123509). The UI pass's steps 1 to 4 (BEAST `DESIGN.md`, "The Keeper's Ledger"; the owner's UI list of 19 items). Nothing was bought, listed or sold.

| Run | Times (UTC, the markers' stamps) | Packs |
|---|---|---|
| S29a | 15:33:08–15:59:36 | BEAST `ui1/foundations` `c812394` + BEAST Debug; Trade Center Master `ui2/one-click-toolbar` `3ce4766` |
| S29b | 16:23:42–16:33:03 | BEAST `8d41180`; Trade Center Master `ui3/sales-desk` `fa35c8c` |
| S29c | 16:46:34–17:21:38 | BEAST `3a6f39e`; Trade Center Master `8b63b80` |
| S29d | 17:36:04–17:43:56 | BEAST main `a4b4354` (BEAST#87) + BEAST Debug; Trade Center Master `ui4/trades-insights` `7e6a422` |

Gene Lens Master `e81445e` and SearchFix `cc00bc7` stayed installed; PZ2QoL and PZ2Guardian stayed out. Every run quit cleanly with no crash dump.

## 1. Bottom line

1.1. **The UI pass works in the game.** Proven, at 3440×1440:
- **Mod pages:** the game's window, with a Workshop Plum header band and the game's round close and settings buttons. A page's wheel no longer scrolls the trade centre behind it (UI list item 5).
- **Toolbar:** Trade Center Master's three page buttons sit on both the Storage and Trading tabs, in the game's own white round button with its hover and tooltip (items 2–4).
- **The three pages:** the Sales Desk, the Trades Desk and Market Insights are in the game's look (items 6–18). That means the game's checkbox, sex badge, age dial, medal icon and column icons; gene values in the game's traffic light; a filter pop-up with the game's toggles; and min-max sliders.

1.2. **One click for every action (item 19) is proven in the Node tests (TradeCenterMaster#32), not in the game.** No run pressed an action: nothing was bought, listed or sold.

1.3. **The owner's first look changed the text size.** At 0.76em the Sales Desk read "much too small or thin" (S29b). The Ledger's body text went to 1em with values bold, and `DESIGN.md` gained a floor: no mod text smaller than PZ2QoL's (BEAST#87). S29c showed the new size.

1.4. **A desk opened from the Trading tab was empty (S29b), because the pages read the Storage list, which the game fills only on its Storage tab.** The Trading tab's buttons now click the game's Storage tab first, then open the page once the list shows. If the list hasn't shown within 2 s, nothing opens, and further clicks are ignored while it waits (`b11fbe8`, merged with TradeCenterMaster#33 after S29c). Proven in S29c with the Sales Desk (72 animals). In S29d the Trades Desk's open switched the trade centre to Storage too, but with nothing of the owner's listed it had no rows to show, so it proves the switch, not the rows.

1.5. **Open:** Reset's left half takes no click; its right half does (section 3).

## 2. Results

| # | Check | Result |
|---|---|---|
| 2.1 | Toolbar, Trading tab (S29a) | Sales Desk, Trades Desk, Market Insights at the header's right end, in the same style as the game's heart and lock buttons. Hover: the game's pink look and its tooltip |
| 2.2 | Toolbar, Storage tab (S29a) | The same three, first in the header's right side, before the location toggle and the storage bar |
| 2.3 | Page frame (S29a) | Workshop Plum header band, cream title, the game's round gear and X, cream card |
| 2.4 | Wheel leak (S29a) | Scrolled 10 wheel steps on the species list's empty part, the actions pane's empty part, the filter band and the header. After the desk was closed, the trade centre was unmoved: same header position, same first row, no gap. The desk's own table still scrolls |
| 2.5 | Settings page (S29a) | In the Ledger look: pink chosen options, the game's colours. At 0.76em its labels read small (fixed in 2.7) |
| 2.6 | Sales Desk, first pass (S29b) | Renders from the Storage tab with 52 species and 72 animals: sex badges, age dials, medals, V L F I in teal and orange, Genes bold in the pink sorted column, common colourings fainter, the row hover ring. Found: a desk opened from Trading was empty (2.8); in the Filters pop-up a toggle that wrapped overlapped the group below; on a ticked row the age dial and medal turned white. All three fixed for S29c |
| 2.7 | Text one step up (S29c) | Body 1em and values bold, readable at 3440×1440. Rows of 1.9rem hold the text without clipping |
| 2.8 | Trading-tab open (S29c, S29d) | The Sales Desk, opened from the Trading tab, switched the trade centre to Storage and showed its 72 animals (S29c). The Trades Desk did the same switch (S29d), but nothing was listed, so it had no rows to show |
| 2.9 | Filters pop-up and sliders (S29c) | One filter a row, with nothing overlapping; Vitality, Longevity, Fertility and Immunity as sliders under their full names. Dragging the Genes slider to 72–100 showed 65 of 72 |
| 2.10 | Ticked rows (S29c) | Pink rows keep the age dial's and medal's own colours. A female's pink sex badge blended into the pink row. It now has the game's cream ring (`9348a69`); that change is not yet seen in the game (3.4) |
| 2.11 | Trades Desk (S29d) | New look; empty, as nothing of the owner's was listed. Found: the "vs Recommended" heading ran over Asking (now "vs Rec." with the full name as its tooltip, `c36e495`) |
| 2.12 | Market Insights (S29d) | New look. Refresh prices read 85 Thomson's Gazelle listings. The chart's points and legend use the game's medal colours; the stats, prices and confidence bars, and the Animal pane (8577 Olaniyan 9991, chosen) all filled |
| 2.13 | Sales Desk after the refresh (S29d) | Prices and confidence bars show on Thomson's Gazelle; the two juveniles are greyed with their State |
| 2.14 | Reset (S29c, S29d) | See 3.1 |

## 3. Open

3.1. **Reset's left half takes no click.**
- Pressed at x 1323 (the screen's coordinates), Reset did nothing, three times. That was after a Genes drag (S29c, S29d), and after a Sex filter with no drag (S29d).
- Pressed at x 1331, its right half, it cleared the filters at once.
- Tick all shown and Untick shown, beside it, worked each time.
- So the handler and `reset()` work; something takes the click over Reset's left half.
- A re-render on the name box's blur is ruled out by measurement: S29d's build already committed a blur only when the value changed, and Reset still failed there after a Sex filter alone.
- Candidates, not proven: the hit box of Untick shown, beside it, reaching further right than its drawn pill (with nothing ticked, its click does nothing visible); the Genes slider's track or handle.
- "Left half" rests on two points 8 px apart in the screenshot's frame (1568 px wide for a 3440 px screen, so about 18 screen pixels). At 3440×1440 a rem is 24 px and Reset is roughly 70 px wide, so where the dead strip ends isn't known.
- Next session, with BEAST Console: log the bounding boxes (`getBoundingClientRect()`) of every control on the band from the Genes slider to Reset, then sweep `document.elementFromPoint` across the band in steps of a few pixels, from Untick shown's right edge to past Reset's, and record which element answers at each x.

3.2. **Answered:** a page opened from the Trading tab left the trade centre on its Storage tab after it closed (the Old Man on TradeCenterMaster#33). The owner's rule is that TCM puts you back where you were, as Refresh prices does, so the page now selects the Trading tab again when it closes (TradeCenterMaster#35; not yet seen in the game).

3.3. **Not tried:** the desks at 1920×1080; the gamepad.

3.4. **Next session's checks:**
- Reset's sweep (3.1);
- a page opened from the Trading tab goes back to Trading when it closes, with the X **and** with Esc (TradeCenterMaster#35; Kitten noted that on Esc the click back runs inside the game's own handling of the key);
- the Trades Desk opened from the Trading tab with one live listing, so its rows can show (2.8);
- a ticked female's cream ring (2.10).

## 4. Changes from S29

| Where | Change |
|---|---|
| BEAST#87 (merged `a4b4354`) | Text one step up and the PZ2QoL floor (2.5, 2.6); Gameface limits (no `var()` fallbacks, no variables in shorthands) with tests; the update check reads the field kit's game variables |
| TradeCenterMaster#33 (merged `a9a2858`) | Trading-tab open (2.8); one filter a row in the pop-up; colour icons kept on ticked rows; the sex badge's cream ring; redraws held while a slider is dragged (Kitten on #33). Its last commit, `b11fbe8`, came after the approvals: the name box's blur commits only a changed value, and the Trading path opens nothing if the Storage list hasn't shown within 2 s, ignoring repeat clicks while it waits |
| TradeCenterMaster#34 | The Trades Desk and Market Insights in the same look; "vs Rec." (2.11) |
| TradeCenterMaster#35 | Back to the Trading tab when a page opened from it closes (3.2) |
