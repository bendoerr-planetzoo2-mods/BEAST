# S30: the Market's default order, Reset's dead half, and the trip back to Trading (2026-12-10)

Status: two short runs on 2026-12-10, by the agent with computer use (full-screen control, approved at the owner's computer), on Halcyon Kalahari Cradle #2. Game build 1.0.14.1067620 (Steam 27123509). One animal was listed, at the owner's word, and taken off again; nothing was bought or sold.

| Run | Times (UTC) | Packs |
|---|---|---|
| S30 | 18:25–18:37 | BEAST, BEAST Debug and BEAST Console from main `d90be8c`; Trade Center Master main `f1d9065` (TradeCenterMaster#34 and #35) |
| S30b | 18:41–18:50 | The same, with Trade Center Master `refresh/default-order` `52c8b28` (TradeCenterMaster#36) |

Gene Lens Master `e81445e` and SearchFix `cc00bc7` stayed installed; PZ2QoL and PZ2Guardian stayed out. Both runs quit cleanly with no crash dump.

## 1. Bottom line

1.1. **The game has no way back to its default Market order, short of a restart.** A fresh start shows the Market unsorted, newest listing first. The game's own Reset filters leaves a sort in place, and its list header has no unsorted state. Sorting by Time Remaining, most time left first, gives the fresh order. So Refresh prices now sorts that way and still puts the player's sort back (TradeCenterMaster#36). Seen working in S30b: a flooded species' 120 listings are now a spread of medals, where Genetic Ratings gave 120 golds.

1.2. **Reset's "dead left half" (S29 3.1) is not a Trade Center Master defect.** Presses there never reached the game: no `mousedown` arrived in the page's document. The press point lies under a topmost window of the Claude desktop app, which sits over the screen's top-right corner while the agent has screen control (S27a). That window takes presses only where it draws, not across its whole box: in S27a about half the presses on a page's X got through. That fits both of S29's points: x 2902 (frame 1323) lost, as S30's 2903 twice; x 2920 (frame 1331) through. Left of the window, Reset worked every time. The window exists only during the agent's screen control, so a player doesn't meet it.

1.3. **A page opened from the Trading tab goes back to Trading when it closes, with the X and with Esc** (TradeCenterMaster#35). Opened from Storage, it stays on Storage.

1.4. **The Trades Desk opened from the Trading tab shows its rows** once something is listed (S29 2.8's open point).

1.5. **Found:** Market Insights opened from the Trading tab right after a start showed nothing. Fixed in TradeCenterMaster#37, not yet seen in the game.

## 2. Results

| # | Check | Result |
|---|---|---|
| 2.1 | The Trading tab on a fresh start (S30, S30b) | No column selected (BEAST Console: `none selected`). Rows run newest listing first: time left 11:59:52, :51, :49, :45, :41, :36, :36, :30, :29, :29 (S30); 11:59:50, :47, :42, :39, :35, :33, :21, :15… (S30b) |
| 2.2 | Sort by Price, set a search ("Meerkat"), press the game's Reset filters (S30) | The search cleared and the button greyed, but the sort stayed: rows in price order, `priceCategory sel=true up=false`. `OnResetAllFilters` calls `MarketUIResetFiltersToDefault`, `MarketUIClearFilterText` and `MarketUIRequestData` (`startscreen.globe.animalmarkethubmode.lua:478-485`); none of them clears the sort |
| 2.3 | The header itself (game files) | Each heading click sends a sort (`ManagementListHeadingTab.js:65-75`); there is no third, unsorted state |
| 2.4 | Sort by Time Remaining, twice (S30) | Most time left first: newest listings at the top (11:59:48, :46…), the fresh view's order |
| 2.5 | Refresh prices on Cheetah, a flooded species, from a fresh start (S30b, #36) | 120 listings: Gold 70, Silver 4, Bronze 21, about 25 with no medal, genes 42–100. With Genetic Ratings first it read 120 golds (S26c) |
| 2.6 | The Trading tab after that refresh, the player having no sort (S30b) | `timeCategory sel=true up=true`, rows most time left first (11:59:51, :50, :45, :43…). So `isUp` true is most time left first on this column, as on the medal column (S26c) |
| 2.7 | The player's sort put back (S30b) | Price lowest first, then a refresh: rows back in price order, `priceCategory sel=true up=false`, with the time column left marked beside it (as S26c 1.4 found for the medal column) |
| 2.8 | Reset at rest, BEAST Console (S30) | The band's boxes in screen pixels: Tick all shown 2621–2738, Untick shown 2749–2863, Reset 2874–2935, all y 171–207. `elementFromPoint` every 2 px from 2748 to 2947, at y 174, 189 and 204: Reset answers across its whole width; nothing overlaps it |
| 2.9 | Reset pressed, with a press/release/click recorder on the document (S30) | After Sex: Male, at x 2887: down, up and click on Reset, filters cleared. After a Genes drag (69–100, 67 shown), at x 2903 (S29's point): **no event at all**. Again at 2903 with no drag: no event. At 2883: down, up, click, filters cleared |
| 2.10 | Back to Trading (S30) | Sales Desk opened from Trading, closed with the X: Trading tab. Opened again, closed with Esc: Trading tab, the trade centre still open. Trades Desk from Trading, Esc: Trading tab. Sales Desk from Storage, Esc: stays on Storage |
| 2.11 | Trades Desk from Trading with a live listing (S30) | Aswad (Thomson's Gazelle, genes 71) listed through the game's own dialog at its defaults, 17 CC for 6 hours (Quick trade would pay 229). The desk opened from Trading showed its row: Asking 17, In line 1 of 1, On market 6 h with 5 h 59 m left. Then the desk's Unlist took it off ("1 unlisted"); Storage shows Aswad back in the trade centre, not listed |
| 2.12 | A ticked female (S30) | Xiaofan's pink sex badge keeps its cream ring on the pink row and stays readable; the age dial and medal keep their colours (S29 2.10's open point) |
| 2.13 | Market Insights from Trading right after a start (S30b) | No species and no rows, still after 5 s. From the Storage tab it filled at once; from Trading later in the session it filled too. Cause in 3.1 |

## 3. Open

3.1. **Market Insights empty when opened from Trading right after a start.** The price book is empty after a start (memory only), and the Storage rows reach the page a moment after the Trading path opens it. `open()` found no species, and `onRows()` redraws only when the chosen species' rows change, so with none chosen it never redrew. TradeCenterMaster#37 counts the species in the redraw check and chooses one on arrival. Not yet seen in the game.

3.2. **Not tried:** the desks at 1920×1080; the gamepad.

3.3. **Session kit:** the Claude app's corner window also sits over the pages' X, the gear, the actions pane's top (the Trades Desk's Unlist toggle needed three presses) and BEAST Console's chip. It takes presses only on its drawn parts, and its shape at the band's height isn't mapped: inferred from presses, not measured. Every press left of screen x 2892 arrived. Next session: record presses at 2910, 2920 and 2930 on the band's y, to map its edge there. Until then, a test that needs a press in the top-right presses left of 2892, or retries.

## 4. Changes from S30

| Where | Change |
|---|---|
| TradeCenterMaster#34 (merged `3004cf7`) | Its review notes: 18 columns, a test that sums the Trades Desk's widths, `box-sizing`'s real reason |
| TradeCenterMaster#35 (merged `f1d9065`) | Its review notes: the trip back is set by the show it was opened for, so any other open drops it; a slider drag ends when its page hides |
| TradeCenterMaster#36 | Refresh prices in the game's default order: Time Remaining, most time left first (1.1, 2.5–2.7) |
| TradeCenterMaster#37 | Market Insights fills when Storage's rows come (3.1) |
| S29 3.1 | Closed: no Trade Center Master defect (1.2) |
