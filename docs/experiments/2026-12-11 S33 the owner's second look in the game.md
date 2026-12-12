# S33: the owner's second look in the game (2026-12-11)

Status: one run, 2026-12-11 15:28–15:33 UTC, by the agent with computer use, on Halcyon Kalahari Cradle #3. Game build 1.0.14.1067620 (Steam 27123509). Nothing was listed, bought or sold; one Refresh prices read the Market for Cheetah.

| Item | Value |
|---|---|
| Packs | BEAST, BEAST Debug and BEAST Console from `e1/page-width` `95787fe` (BEAST#93); Trade Center Master `ui13/refresh-progress` `70bb59e` (TradeCenterMaster#47-#49, UI list items 33-46); Gene Lens Master and SearchFix stayed installed |
| Memory | 3.4 GB free at the menu; the owner said to go on; the zoo loaded |
| End | Quit cleanly (save and exit to desktop); no crash dump |

## 1. Bottom line

1.1. **The second look works in the game as mocked up.** No defects were found. The screenshots went to the owner (notes folder `2026-12-10_tcm-ui-shots/s33-*`).

1.2. **The page is 98rem, centred.** On the owner's 3440×1440 screen at the owner's UI scale that is about 1,880 px, about 55% of the screen. The Trades Desk and Market Insights are the same width.

## 2. Results

| # | Check | Result |
|---|---|---|
| 2.1 | Sales Desk at rest (#47) | "72 shown / 0 selected" at the band's right. Headings on the cream, underlined, at the rows' size, over the darker rows. Species and Name at fixed widths ("Amazonian Giant Ce…" cut, as planned) |
| 2.2 | Sorted column (#47) | Genes' pink fills each row's full height and runs through its heading |
| 2.3 | Two selected (#47) | Xiaofan and Panya pink. Gene values and confidence bars cream; the age dial in its cream ring; Genes' fill the darker pink |
| 2.4 | Bulk Actions (#48) | One card each: name, species at the right, then listing CC ("–" before prices), Quick trade $ and Quick release CC after the tick-checks. Buttons without counts, chips at the right: Quick trade $7,768.23, Quick release 326 CC; List on market greyed with no prices; Rehome greyed |
| 2.5 | Market Pricing (#48) | The menu lists the five rules, the chosen one pink. Undercut by shows "0%" between − and +. Recommended shows "-3%" |
| 2.6 | Refresh prices on Cheetah (#49) | The panel showed "Refreshing prices", "Cheetah, page 1 of 10" with its bar, "Species 1 of 1" and "12 so far", with Stop. Later "page 9 of 10, 108 so far". At the end the actions came back and the table had its prices |
| 2.7 | After the refresh (#48) | Panya, price 6,700: her card lists for 6,500 CC under Recommended −3% and 900 CC under Undercut by 0%. List on market's chip matched each |
| 2.8 | Trades Desk and Market Insights (#47) | Both at the same width and centred; "Select stale" and "0 selected" on the Trades Desk |

## 3. Notes

3.1. One tick-box press of three was lost (Abeje). Unexplained: it lies outside the Claude-app window that takes presses under computer use (x 2892-3428, y 20-748; S27a 1.3, S30 1.2). The candidate is the desk redrawing every row while the ticked animals are checked (`ensureChecked` → `onState` → `redrawSoon` → `render()`). Next run: a press on a tick box while a check runs, with `mousedown` and `click` recorders on the page (capture phase): a mousedown with no click means the redraw, no mousedown means the driver.

3.2. Outside this list: the Trades Desk's own right panel keeps its earlier layout (its toggles and price chips), and Market Insights' right side is empty until an animal is chosen. Neither is on the owner's list.

## 4. S33b: the owner's items 47-52 (TradeCenterMaster#50)

Status: one run, 2026-12-11 about 16:05–16:15 UTC, with Trade Center Master `ui14/second-look-fixes` `140f8aa`, BEAST as in S33. Quit cleanly, no crash dump. Nothing was listed or sold; one Refresh prices read the Market for Grey Wolf.

| # | Check | Result |
|---|---|---|
| 4.1 | Items 47, 50 | Room between the headings and the rows; a gap between Name and the sex badge |
| 4.2 | Items 48, 49 | "Bulk Actions" on the darker strip across the panel's top; Market Pricing and its pill at the top of the actions' strip |
| 4.3 | Item 52 | Three grey wolves selected after a refresh: listing CC on the cards in their confidence's colours (Xiaofan 2,470 and Nabilah 1,530 orange, medium; Cristiana 870 green, high) |
| 4.4 | Item 51 | Fixed 5,000: the cards held to the game's caps from the check (Xiaofan 4,100, Nabilah 3,600, Cristiana 5,000), List on market 12,700 CC. So the verdict carries the caps in the game. No animal's recommended price was over its cap, so the table's lock didn't show; its tests cover it |

## 5. S33c: the owner's items 53, 54 (TradeCenterMaster#50)

Status: one run, 2026-12-11 about 16:35–16:55 UTC, with Trade Center Master `ui14/second-look-fixes` `e05b70f`, BEAST as in S33. The game was left running for the owner, who closed it. Nothing was listed or sold; one Refresh prices read the Market for all 18 species.

| # | Check | Result |
|---|---|---|
| 5.1 | Item 53 | The Price column follows Market Pricing. Recommended −3%: Xiaofan 1,880, Panya 6,400, Abeje 5,250 in the table, the same as their cards. Fixed 10,000: 10,000 on every row but the capped ones |
| 5.2 | Items 51, 54 | Fixed 10,000: Xiaofan's row shows the lock and 4,100, Panya's the lock and 6,750; their cards show the same lock and values; Abeje 10,000. List on market 20,850 CC. The lock's tooltip: "Held to the game's cap of 4,100 CC; the price set is 10,000 CC" |
| 5.3 | Note | Only a checked animal shows its cap: selecting an animal checks it, Check storage checks all shown. S32's 52-animal check had 37 caps under 10,000 (most 8,600) |
| 5.4 | Note | Xiaofan's cap read 4,100 four times across three days: S28b, S31, S33b (4.4) and S33c (5.2), across quits and restarts. No animal's cap has been seen to move; within one session is still unmeasured |
| 5.5 | Note | TradeCenterMaster#50 continues as #53. At `a55552d` List on market sends the rule's own price, so the List on market figures in 4.4 and 5.2 are for `e05b70f`, not what ships |
