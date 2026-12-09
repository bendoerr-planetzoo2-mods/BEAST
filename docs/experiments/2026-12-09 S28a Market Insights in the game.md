# S28a: Trade Center Master's Market Insights in the game (2026-12-09)

Status: run 2026-12-09, 16:03:43–16:10:06 UTC (the session marker's stamps: mods out before the launch, mods back after the quit), by the agent with computer use over the owner's remote desktop session. One start on Halcyon Kalahari Cradle #2, Trading & Storage opened from the park. Trade Center Master release 1 plan step T11's check (`bendoerr/TradeCenterMaster` branch `t11/market-insights` at `c925d02`), before its PR.

## 1. Bottom line

1.1. **Market Insights works in the game.** Its button sits first of TCM's three at the end of the Storage tab's filters (Market Insights, Sales Desk, Trades Desk: spec 2.1's order). With a Grey Wolf selected in storage, the page opened on it: its species, the Animal pane on it, the Storage tab. Refresh prices from the Market pane read 120 Grey Wolf listings; then the chart (120 dots, the gold median line "Gold +63 CC/pt", the ring on the selected wolf), the stats table, the premiums, the ladder, the Animal pane's price steps, every price with its place in line ("Recommended 1,250, 9 of 9") and the confidence (Medium, 8 comparables) all drew. A click on a dot put that listing in the Animal pane ("vs curve +495%"); the Vitality axis and the Market tab (120 rows) worked; Quick List's magnifier opened the page on the selected animal.

1.2. **Six display defects, fixed in TradeCenterMaster#28's second commit and not seen in the game since:**
- one listing at 9,052 among a median of 900 flattened the chart;
- a long list in the bottom tabs grew over the panes;
- colour morphs showed as the game's raw tokens;
- what the quick actions pay read "–" until Check storage ran, though the game shows it for the selected animal;
- the price steps showed no step for the game's limits, and step 3's label (within 0.75 × the cheapest and 1.25 × the dearest) was cut, hiding the bound that held Recommended at 1,250 against a fitted 1,480 (4.1);
- with no comparables the steps and the confidence showed scaled and guessed rows that mean nothing.

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST `c431da7`'s build (BEAST main `e78ad35` differs in docs only), BEAST Debug 0.2.1, BEAST Console 0.1.0, Trade Center Master `t11/market-insights` `c925d02` |
| Game | Build 1.0.14.1067620 |
| Display | The owner's remote desktop session; click frame 1383 × 868 |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (sha256 equal) |
| Owner's UI | Storage had no sort or filter before and none after; the Market's sort is the refresh's until a restart (TCM plan deviation 16) |

## 3. Results

| # | Check | Result |
|---|---|---|
| 1 | The button's place | Pass: first of three, before the Sales Desk's |
| 2 | Open on the selected animal | Pass: Grey Wolf, the Animal pane on 9693 Xiaofan, the Storage tab |
| 3 | Not refreshed | Pass: "Not refreshed", no chart, the steps' count 0 |
| 4 | Refresh prices | Pass: "120 listings · just now", the species column "120 · 900" |
| 5 | Chart, stats, premiums, ladder | Pass, with 1.2's first three defects |
| 6 | Animal pane | Pass, with 1.2's last three defects. Xiaofan: Recommended 1,250, "9 of 9" in line, so above all 8 comparables; Medium confidence, 8 comparables; step 3's row cut at "161 – 124…". The game's price (`tradePriceDefault`) read 56 CC. The game's own panel showed Quick trade +$739.44 and Quick release +48 CC for it; the Animal pane read "–" for both (1.2) |
| 7 | A dot to the Animal pane | Pass: Birdine, Asking 4,638, vs curve +495% |
| 8 | The Vitality axis; the Market tab | Pass: nearly every gold wolf has Vitality 100, so the dots stand at the right edge; 120 rows with vs curve |
| 9 | Quick List's magnifier | Pass on the second click (the right edge loses clicks, S27 4.6) |
| 10 | Quit | Clean, no crash files |

## 4. Facts

| # | Fact | Grade |
|---|---|---|
| 4.1 | Recommended for a Gold Grey Wolf was 1,250 against a fitted 1,480: step 3's bound, 1.25 × the dearest of its 8 comparables. The fit already topped every comparable ("9 of 9"), and the bound cut it back. Not the game's limits: the Storage tab, which passes no limits, showed the same 1,250, and S27 listed another Gold Grey Wolf at the game's maximum of 10,000 (Old Man, Lilith on #80). The wolf's `tradePriceMin` and `tradePriceMax` weren't recorded (follow-up c) | seen (read from the panes) |
| 4.2 | The game's default listing price for the selected animal (`animalTradeListingData.tradePriceDefault`) is there with no dialog open: TCM read 56 CC. Its quick prices showed on the game's own panel; TCM's read of `quickTradePrice` and `quickReleasePrice` came in #28's second commit and wasn't run here (Lilith on #80) | proven for the default; seen for the quick prices |
| 4.3 | Colour morph labels in the Market's rows are text tokens (`[Wolf_Grey_Variation_ColourMorph0_Value000]`) the game translates | proven |

## 5. Follow-ups

| # | Item | Owner of the next step |
|---|---|---|
| a | TradeCenterMaster#28's fixes in the game (S28) | Agent |
| b | Your past sales (spec 6.2): read the History tab's rows (`hubAnimalsData.animalHistoryData.list`), which field marks sold or bought, and when the list is filled (TCM plan deviation 29) | Agent, S28 |
| c | Read `tradePriceMin` and `tradePriceMax` for two Gold Grey Wolves, and S27's if it is still in storage, to see how far the game's maximum varies within one species and medal (Lilith on #80) | Agent, S28 |
| d | Hover a chart dot for 15 s with a listing up: the tooltip stays (Kitten on #28 and #80; #28 now redraws nothing for a countdown) | Agent, S28 |
