# S27c: Trade Center Master's Sales Desk in the game (2026-12-09)

Status: run 2026-12-09, about 13:51–14:08 UTC, by the agent with computer use, while the owner was away. Three starts on Halcyon Kalahari Cradle #2, Trading & Storage opened from the park. Trade Center Master release 1 plan step T8's check (`bendoerr/TradeCenterMaster` branch `t8/sales-desk`), on BEAST's `b5/settings-page`.

## 1. Bottom line

1.1. **The Sales Desk works in the game.** Its button sits at the end of the Storage tab's filters, before the location toggle (spec 2.1). The desk lists storage: the species with the game's names and their sellable counts (All species 50; Cheetah 12, Thomson's Gazelle 11, ...), and the table with spec 3.5's columns (69 animals; Gold, the gene score, V L F I with "–" where a gene doesn't count, the colour morph, Price "–" before any refresh, the confidence meter, State).

1.2. **Filters, ticks, More filters, Check storage, Read storage again.** Male and Cheetah left 6, the 4 juveniles greyed with State "Juvenile"; Tick all shown ticked the 2 sellable ones only; More filters opened its bar; Check storage on Grey Wolf ran the engine's check job on its 3 animals (`run 1 started: check, 3 animals` ... `run 1 done` 2.6 s later, `3 verdicts kept`; the market takes all three, so their State stayed empty).

1.3. **Gameface doesn't shrink a flex item below its content, `min-width: 0` or not (measured).** The first two starts: the middle column was 2,836 px wide in a 3,165 px desk with a 269 px species column, so the right panel sat off the card; the table was 2,554 px tall in a 1,210 px column, so the wheel had nothing to scroll. `flex: 1` (a basis of 0), as PZ2QoL's scroll areas use, fixed both (third start: the filters wrap, the right panel shows, the table scrolls). BEAST's own `.BEAST_pageBody` had the same flaw: 1,210 px tall in a card that leaves it 1,152, so its bottom 58 px were clipped. Fixed the same way (`css/beast/fieldkit.css`, BEAST#77).

1.4. **A tooltip under a page's opening click stayed up,** even in the park after the trade centre closed: the page covers the button, so its mouseleave never comes. The click now hides it.

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST `b5/settings-page` (`8d14e48`, then the page-body fix), BEAST Debug 0.2.1, BEAST Console 0.1.0, Trade Center Master `t8/sales-desk` (`6fb7a4b`, then the layout and tooltip fixes) |
| Game | Build 1.0.14.1067620 |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (`beast_session_mods.py`, sha256 equal) |
| Driver | Clicks; BEAST Console for the boxes' sizes (`getBoundingClientRect`); BEAST Debug's Copy for the log |

## 3. Results

| # | Check | Start | Result |
|---|---|---|---|
| 1 | The button, before the location toggle | 1–3 | Pass |
| 2 | Species, table, counts | 1–3 | Pass (1.1) |
| 3 | Sex, species, Tick all shown | 1 | Pass (1.2) |
| 4 | The right panel; the table's scroll | 1, 2 | Fail (1.3); fixed, pass in 3 |
| 5 | The opening click's tooltip | 1 | Stayed up (1.4); fixed, pass in 2 and 3 |
| 6 | More filters | 3 | Pass (the first try in start 1 met S27a's corner) |
| 7 | Check storage; Read storage again | 3 | Pass (1.2) |
| 8 | BEAST's log | 3 | 71 entries, no warnings or errors |
| 9 | Quits | 1–3 | Quit Planet Zoo 2 from the park (saved). Clean; no crash files |

## 4. Facts

| # | Fact | Grade |
|---|---|---|
| 4.1 | Gameface lays a flex item out at its content's size and doesn't shrink it below that, even with `min-width: 0` or `min-height: 0`; `flex: 1` (basis 0) grows it from nothing instead | proven (measured) |
| 4.2 | The Storage list's rows reach a page through BEAST's data layer while the Storage tab shows under the page (69 rows, read in slices of about 3 ms) | proven |
| 4.3 | The engine's check job runs from a page over Animal Storage, with no animal selected first: 3 animals in 2.6 s | proven |
| 4.4 | BEAST Debug's window shows under a mod page | proven |

## 5. Follow-ups

| # | Item | Owner of the next step |
|---|---|---|
| a | The table's column widths are fixed: long names and colour morphs are cut. A pass with T9's right panel | Agent, T9 |
