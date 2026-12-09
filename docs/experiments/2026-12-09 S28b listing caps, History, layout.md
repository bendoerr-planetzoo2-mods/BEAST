# S28b: the game's listing cap, the History tab's buy row, Market Insights' layout (2026-12-09)

Status: run 2026-12-09, 19:54:29–21:16:37 UTC (the session marker's stamps), by the agent with computer use over the owner's remote desktop session, on Halcyon Kalahari Cradle #2. The checks S28 left open (S28 5 a, b, c). Packs: BEAST main `f8f5534`'s build, BEAST Debug 0.2.1, BEAST Console 0.1.0, Trade Center Master main `22687ca`. Game build 1.0.14.1067620.

## 1. Bottom line

1.1. **The game's listing cap is not 10,000 for every animal.** For 9693 Xiaofan, a Gold Grey Wolf, the game's own Send to Trading dialog clamped a typed 99,999 to **4,100**. The game's data (`animalTradeListingData.tradePriceMax`) said 4,100 too, read after selecting another wolf first (8882 Cristiana); the dialog is what proves it (Lilith on #83). A cap below 10,000 was seen before: 9,100 for a Gold Red Deer (S27 4.2). *Corrected after the merge:* this report first said the cap differs within one species and medal. That rested on a 10,000 read for another Gold Grey Wolf, and a 10,000 isn't evidence of an animal's own cap (3.2). Trade Center Master's margin now holds to the owner's 10,000 (TradeCenterMaster#30). For an animal whose own cap is lower, the margin can still promise more than the game allows (4 a). A listing can't: the engine holds the price to the selected animal's own `tradePriceMax` when it lists (`tcm.engine.lua:1012-1013` at TradeCenterMaster `22687ca`), so Quick List on Xiaofan sends at most 4,100 (Kitten on #83).

1.2. **A buy shows in the History tab as a negative row.** The newest row was the S28 gazelle: Transaction −30 in red, `auctionPrice` −30, CC, dated 17:30:41 on 9 December.

1.3. **TradeCenterMaster#29's layout fix holds in a build.** With 110 rows in the Market tab, the chart, stats, premiums and ladder keep their room, and the Animal pane keeps its column, even while empty.

1.4. **Two starts were lost to Windows running out of virtual memory,** not to Trade Center Master:
- Windows logged "Out of Virtual Memory" seconds before each exit.
- The game reached 10.4 GB loading the zoo (2.2). Right after, 5.2 GB of commit was free, and Firefox's 118 processes held 41.9 GB private between them (2.2a).
- After the owner freed memory, the third start loaded the zoo, peaking near 11.0 GB.

## 2. Results

| # | Check | Result |
|---|---|---|
| 2.1 | First start (process from 19:56:54) | Ended 20:51:23 UTC, about 50 s into the zoo's load. No crash dump (the launch's placeholder stayed 0 bytes), no reporter, no Windows Error Reporting event. Windows' Resource-Exhaustion-Detector (event 2004) at 20:51:18 and an "Out of Virtual Memory" popup at 20:51:19 |
| 2.2 | Second start (20:51:53, launched by the agent's bring-to-front call on a closed game) | Ended 20:55:25, about 80 s into the load; event 2004 at 20:54:25 named PlanetZoo2.exe at 10,449,657,856 bytes and two Firefox processes at about 4.3 GB each |
| 2.2a | Memory after the second exit | About 20:57 UTC, PowerShell `Win32_OperatingSystem`: RAM free 1.9 of 31.9 GB, commit free 5.2 of 90.0 GB. About 21:00, the sum of `PrivateMemorySize64` by process name: firefox 41.9 GB over 118 processes, PlanetZoo2 6.0 GB (the third start, at the main menu), claude 3.5 GB; the kernel's paged pool 12.0 GB; commit used 85.8 of 90.0 GB |
| 2.3 | Third start (20:55:32), after the owner freed memory (commit 64.8 of 81.4 GB used) | Loaded the zoo; its private bytes peaked near 11.0 GB; commit 68.5 of 81.4 GB after |
| 2.4 | Xiaofan's cap, from the game's data | Select Cristiana, then Xiaofan (Cristiana's own value wasn't read, so this alone doesn't rule out a carried-over value; 2.5 does); BEAST Console, one read: `tradePriceMin=1 tradePriceMax=4100 tradePriceDefault=56 tradeDurationMax=12 sel=["animal_2"]` |
| 2.5 | Xiaofan's cap, from the game's own dialog | Send to Trading opened at 56.00 and 6.00 h. Its slider ignored drags; 99999 typed into the price box clamped to 4100.00 when the box was left. The dialog's red X closed it; nothing listed |
| 2.6 | The History tab | Newest row: Thomson's Gazelle Aswad, 2.1 years, 09/12/2026, Transaction −30 (red). BEAST Console, the first two keys only: `animal_0` `[Animal_Gazelle_Thomsons]`, `[STRING_LITERAL:Value=|Aswad|]`, −30, CC, `auctionSource` `[AnimalExchange_Source_Description:Value=|Frontier Zoo|]`, `auctionDate` `[0,41,30,17,9,12,2026]`; `animal_1` a Greater Flamingo release, +20, CC, the same `auctionSource` |
| 2.7 | Market Insights' layout | Thomson's Gazelle refreshed: 110 listings. Market tab: chart, stats table, premiums and ladder all shown; the Animal pane's column kept (empty); the list in the bottom 40% |
| 2.8 | The bought gazelle's own cap (S28 3.8's 295) | Not read. It is in storage (Market Insights' Storage tab lists Aswad, Bronze, 58 58 67 100), but its row wasn't found on the game's Storage tab in time. A newer juvenile Gold gazelle also named Aswad sat first |
| 2.9 | Quit | Esc closed Market Insights, then the trade centre, then the pause menu's Quit; clean, no crash dump |

## 3. Facts

| # | Fact | Grade |
|---|---|---|
| 3.1 | The game's maximum listing price for 9693 Xiaofan is 4,100: its Send to Trading dialog clamps a typed 99,999 to it, and `tradePriceMax` agrees after another wolf's selection | proven |
| 3.2 | *Corrected after the merge:* not shown that the maximum differs within one species and medal (first graded proven). The only other Gold Grey Wolf readings are 10,000: 8882 Cristiana's data read (S28 3.10) and the unnamed wolf S27 4.2 listed at 10,000. A 10,000 isn't evidence of an animal's own cap: it is the 10,000 ceiling (owner, 2026-12-09), the storage panel's value before the game's data arrives (`AnimalStorageInfoPanel.js:456`) and the schema's debug value (`AnimalTradeListingSchema.js:12`), build 27123509 (Kitten on #83). Cristiana's own cap is unknown until her dialog is read (4 c). A plain Market search shows it: Grey Wolf, price highest first, tops out at 9,500 (two 2.0-year wolves, genes 96); no wolf asks 10,000. Older wolves ask less: 9,052 at 4.7 years (genes 100), 7,800 at 5.8 years (owner's screenshot, 2026-12-09). An ask only bounds a cap from below | not shown |
| 3.3 | A History row's `auctionPrice` is negative for a buy (−30) and positive for a release (+20); the game draws it red and green | proven |
| 3.4 | `auctionDate` is `[milliseconds, seconds, minutes, hours, day, month, year]`, the order of the game's own date generator (`DummyData.js:356-365`, a debug helper; Kitten on #83): `[0,41,30,17,9,12,2026]` read as 17:30:41 UTC on 9 December, consistent with S28's buy (its second start began 17:24:43 UTC; the buy came about 5.3 minutes of BEAST's clock later) | seen |
| 3.5 | `auctionSource` was "Frontier Zoo" for the buy and for a release. Who listed the gazelle wasn't recorded in S28, so whether it names the other party is open (Lilith on #83) | seen |
| 3.6 | Planet Zoo 2 peaks near 11 GB of private memory loading Halcyon Kalahari Cradle #2, with BEAST and Trade Center Master installed; when Windows can't commit that, the game ends with no dump | seen |
| 3.7 | The game's own price slider doesn't move with mouse drags over remote desktop; its value box takes typing and clamps on leaving it | seen |

## 4. Follow-ups

| # | Item | Owner of the next step |
|---|---|---|
| a | The margin is held to 10,000, but caps below that exist (3.1). Keep the 10,000, mark the margin, or hide it? A fourth option (Old Man on #83): use the animal's own `tradePriceMax` where the game gives it, else 10,000. The game gives it only for the storage panel's selection, so a market listing's margin would still use 10,000 until bought | Owner |
| b | Your past sales (spec 6.2): a sale row is presumably positive, as a release is (3.3). What tells them apart needs a sale row to read | Agent, after a sale |
| c | The bought gazelle's cap (2.8), and S27 f (a Stop during a reprice's unlist): not run. Two stored gazelles share the name Aswad: find the bought one by more than its name (Bronze, 58 58 67 100; Old Man on #83). Once it is the storage panel's selection, a Quick List click's log line (`badge, sent, limits`) settles S28 3.8 too; cancel the listing after (Lilith on #83). And the clean check of Cristiana's 10,000: select Xiaofan, then Cristiana, read the store, then type 99,999 into her dialog (Kitten on #83) | Agent |
| d | The agent's bring-to-front call on a game that had already ended launched a new one (2.2). Check that the process is alive before calling it | Record only |
