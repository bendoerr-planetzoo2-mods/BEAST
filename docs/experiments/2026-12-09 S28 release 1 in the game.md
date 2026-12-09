# S28: Trade Center Master release 1 in the game: Buy, Bargains and S28a's follow-ups (2026-12-09)

Status: run 2026-12-09, 17:01:45–17:34:44 UTC (the session marker's stamps), by the agent with computer use over the owner's remote desktop session. Two starts on Halcyon Kalahari Cradle #2. In both, Trading & Storage was opened from the park. Trade Center Master release 1 plan step T12's check (`bendoerr/TradeCenterMaster#29`, branch `t12/bargains-buy`), before its merge. The first start ran `58d4dbe`. It ended at 17:21:43 UTC, when the agent stopped the game's process after a console loop of its own hung the hub page (3.12). The second start ran `2dafe19` and quit cleanly.

## 1. Bottom line

1.1. **Buy works in the game.** From Market Insights, with the Storage tab open, Buy bought a Bronze Thomson's Gazelle listed at 30 CC:
- Lua showed the Market, paged it and found the listing;
- the engine's run took 2.3 s;
- the CC fell by exactly 30;
- the animal reached storage at once;
- Quick List listed it again at once, at 295 CC, and the game's Cancel Trade took it back.

The button asked for a second click first ("Confirm: Buy 30"), and read "Bought 30" after.

1.2. **One blocking defect, fixed in `2dafe19` before the second start.** The first start's buy was refused "the Market isn't shown" while the Market was shown. The engine looked Refresh prices' module up in `package.loaded` by its name as written, `TCM.MarketPeek`, and found nothing: the game keeps a module there under its name lower-cased (4.6). The same blind spot hid the older checks that keep a run and a refresh apart, both ways, since T6. Both modules now reach each other through `require`, as the registration does, and TCM's Lua tests keep modules as the game does, so the old look-up fails them (TradeCenterMaster#29).

1.3. **Two display defects, fixed in `fdae96b` and not yet seen in a build:**
- a long Market tab squeezed the Market and Animal panes to a strip, and an empty Animal pane gave its width to the chart. A fixed share for each (list 40% of the height, Animal pane 32% of the width) was tried live in BEAST Console first;
- one redraw of the Market tab on 88 listings took 108 ms. Its bargains are now worked out again only when the refresh, the default rule or the Bargains setting changes.

1.4. **Bargains and the margin show as specified.** The margin was the owner's call (5 a), answered: its price is held to 10,000, the cap the owner knows across animals. *Corrected after the merge:* this report first said the game's maximum held the bought gazelle at 295. Quick List's badge read 295, but the gazelle's limits weren't read, so that 295 may be TCM's own default price for the animal in storage (3.8, 4.5).

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST main `4d14a64`'s build, BEAST Debug 0.2.1, BEAST Console 0.1.0. Trade Center Master `t12/bargains-buy`: `58d4dbe` (first start), `2dafe19` (second start; Lua only changed) |
| Game | Build 1.0.14.1067620 |
| Display | The owner's remote desktop session; click frame 1383 × 868 |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (sha256 equal) |
| Owner's UI | The storage search was used for "Aswad" and cleared after. The Market keeps the refresh's sort until a restart (TCM plan deviation 16) |
| CC before | 845,411 |

## 3. Results

| # | Check | Result |
|---|---|---|
| 3.1 | Refresh prices, Thomson's Gazelle | Pass: 87 listings (first start), 88 (second) |
| 3.2 | The Market tab | Pass: a Margin column ("+500 · +1667%"), rows sorted by margin, highest first; a Bargains chip on the tab's line and on the chart's axis line |
| 3.3 | A listing in the Animal pane | Pass. Aswad, Bronze, asking 30: vs curve −95%, Recommended 550, Default (Recommended −3%) 530, Margin +500 · +1667%, Bargain Yes (second start, 88 listings: −94%, 520, 500, +470) |
| 3.4 | The confirm | Pass: one click reads "Confirm: Buy 30" in the armed colour; left alone, "Buy" again after 4 s |
| 3.5 | Buy, first start (`58d4dbe`) | **Fail**, nothing sent. BEAST log, seconds since start: 269.25 "prices: … asked for species 20, sorted by ratingsCategory, highest first"; 276.29 "start refused: the Market isn't shown"; 277.13 "prices: … done"; then "Market Insights: Buy [Animal_Gazelle_Thomsons] at 30: refused: the Market isn't shown". CC unchanged. Cause 1.2 |
| 3.6 | Buy, second start (`2dafe19`) | **Pass.** BEAST log: 312.62 "prices: … asked for species 20, sorted by ratingsCategory, highest first"; 319.51 "run 1 started: buy, 1 animals"; 321.83 "run 1 done"; 322.60 "prices: … done"; then "Market Insights: Buy [Animal_Gazelle_Thomsons] at 30: bought". Button "Bought 30", greyed. CC 845,411 → 845,381 |
| 3.7 | The bought animal | Pass: storage 69 → 70 of 250. Aswad at the top, Bronze, 2.1 years, "In trade center". The game's panel offered Quick trade +$229.00, Quick release +16 CC, Send to Trading |
| 3.8 | Listing it again at once (spec 11.4) | Pass: Quick List's badge read 295. That is its default price as worked out for the animal in storage, held to the limits as read; the limits themselves weren't read (first reported as the game's maximum: corrected). Quick List's own line for the click (`badge, sent, limits`) would settle it, but BEAST Debug keeps its log in memory, the game has quit, and the page read on screen ended before the click (Kitten, Lilith on #82). The next session reads that line on screen after any Quick List click. Quick List listed it: Trade Price 295, 11:59:54 left. The game's Cancel Trade (on its second click) took it back |
| 3.9 | A chart dot hovered 15 s (S28a d) | Pass: the tooltip "1,674 CC" stayed the whole 15 s; no redraw took it |
| 3.10 | The game's limits on two Gold Grey Wolves (S28a c) | 9693 Xiaofan (96 genes, 7.4 years, white): the game's price 56, limits 1 – 4,100, Recommended 2,990. 8882 Cristiana (88 genes, 2.0 years, melanistic): the game's price 245, limits 1 – 10,000, Recommended 1,000. Read from the price steps' "Game's limits" row. This doesn't contradict S28a's 1,250 for the same wolf: that was step 3's bound (1.25 × the dearest comparable), not the game's maximum, re-graded on BEAST#80 (S28a 4.1; Old Man, Lilith, Kitten on #81). *Corrected after the merge:* Cristiana's 10,000 isn't a read of her own cap; a 10,000 is the ceiling and the value before the game's data arrives (S28b 3.2) |
| 3.11 | The History tab (S28a b) | Partly read. The tab lists Greater Flamingos released at +20 CC each, dated 07/12/2026. The console read the first rows' `auctionPrice` 20, `auctionIsConservationCredits` true, `auctionDate` `[0,9,47,1,7,12,2026]`. Over 3,000 row keys: no negative price, no other player's seller context, 12 with the player's own. That count includes keys past the list's end (4.8), so the list's length is unknown. The History tab wasn't read after the buy (5 b) |
| 3.12 | Quits | Second start: Esc closed Market Insights, then the trade centre, then the pause menu's Quit; clean, no crash files. First start: a BEAST Console loop of the agent's (4.8) hung the hub page for over 60 s, so the agent stopped the game's process. The game's crash reporter came up for it and was closed with nothing sent. The loop's only stop depended on the data (4.8). From now on, every console loop on the owner's machine carries a hard bound, a count or a time (Kitten on #81) |
| 3.13 | T11's fixes (S28a a) | Seen: the chart's top at 3,125 with dearer dots on its edge; colour morphs in the game's words ("Leucistic: White coat"); "Quick trade pays $739.44" and "Quick release pays 48" for the selected wolf before Check storage; the "Game's limits" step. The panes' clip held, but 1.3's squeeze is new |

## 4. Facts

| # | Fact | Grade |
|---|---|---|
| 4.1 | The game's `MarketUISelectItem` and `MarketUIBuyAnimal` work with the Storage tab open, the Market's data shown by Lua (`MarketUISetDisplayType` Market, filtered to the species and CC, sorted, paged) | proven (one buy) |
| 4.2 | The game's `selectedAnimalID` after a select is the Market row's key: the engine takes the gate's data only when they are equal, and the buy went through | proven |
| 4.3 | A buy costs exactly the asking price: 30 CC taken for a listing at 30 | seen (one buy, read from the HUD) |
| 4.4 | A bought animal is in storage at once ("In trade center") and can be listed again at once | proven (one animal) |
| 4.5 | The game's maximum listing price, read from `animalTradeListingData` for the selected animal: 4,100 for one Gold Grey Wolf, proven later in the game's own dialog (S28b 3.1). The other wolf's 10,000 isn't evidence of its own cap (corrected, S28b 3.2). The gazelle's 295 isn't a read of its limits (corrected) | seen |
| 4.6 | In the game `package.loaded["TCM.MarketPeek"]` held nothing for TCM's engine; `require("TCM.MarketPeek")` returned the live module (the engine saw the refresh holding the page: a fresh copy has no run, and the buy would have been refused again). The other direction, Refresh prices' `require("TCM.Engine")` (`engineRunning`: the 8 s end and a Release wait for a buy), wasn't needed by a 2.3 s buy, so it is unexercised in the game (Kitten on #81). One change between the two starts | proven |
| 4.6a | Why: the game keeps a module in `package.loaded` under its name lower-cased (BEAST's lab: S6 logged `ui.controllers.frontendui`; `tests/standins.lua`, `beast.core.lua`) | from BEAST's lab, not checked for TCM's modules (Lilith on TradeCenterMaster#29) |
| 4.7 | A History row's `auctionPrice` is signed: the game draws ≥ 0 as a gain, < 0 as a spend, in CC or cash by `auctionIsConservationCredits` (`MarketAnimalListItem.js:373-381`, build 27123509). `auctionDate` is an array, `[0,9,47,1,7,12,2026]` for a row dated 07/12/2026 | offline for the sign; seen for the date |
| 4.8 | `DataStore.getValue` on a History row key past the list's end doesn't return `undefined`: a console loop that stopped only after 500 `undefined` reads in a row never ended | inferred |
| 4.9 | A Gameface flex box grows to its content even with `overflow: hidden` and a basis of 0, squeezing its siblings. A fixed share (height 40%, width 32%) held | seen (live) |

## 5. Follow-ups

| # | Item | Owner of the next step |
|---|---|---|
| a | **Answered (owner, 2026-12-09):** the margin's price is held to 10,000, the listing cap the owner knows across animals (TradeCenterMaster `t12/margin-cap`). Next session: select another wolf, then 9693 Xiaofan, and read its maximum both from the data store and in the game's own Send to Trading, so a limit carried over from the last selection would show (Old Man on #82); that settles 4.5's 4,100 | Agent |
| b | Read the History tab after a buy, for the negative row and the list's real length (bounded by its own count, 4.8); then your past sales (spec 6.2) | Agent |
| c | `fdae96b`'s layout and cache in a build | Agent |
| d | Not run here: every job from every screen; S27 f (a Stop during a reprice's unlist); a sale fee (needs a sale); an Adopt the game wouldn't send (an expired listing) | Agent |
| e | Since T6 the Lua checks that keep a run and a refresh apart never ran in the game (1.2). Nothing went wrong that S26 to S28 saw; `2dafe19` makes them work | Record only |
| f | Refresh prices' side of 4.6 in the game: a Release or the 8 s end during a buy longer than 8 s, or a log line of `engineRunning()` during a run | Agent |
