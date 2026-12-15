# S34-S36: Deep Market Refresh, the species list and the Trades Desk columns (2026-12-12 to 2026-12-13)

Status: runs on 2026-12-12 and 2026-12-13 by the agent with computer use, on Halcyon Kalahari Cradle #3. Game build 1.0.14.1067620 (Steam 27123509). The agent listed, bought and sold nothing; the owner listed 10 Cheetahs in the game's own dialog to test the Trades Desk (S36f).

| Item | Value |
|---|---|
| Packs | BEAST, BEAST Debug and BEAST Console as in S33 (`e1/page-width` `95787fe`, BEAST#93), unchanged since 2026-12-11. Gene Lens Master and SearchFix stayed installed. Trade Center Master changed each run (section 2) |
| Installs | Each with the game closed; the installed files' sha256 matched the build every time |
| End | The game was left running at the Trades Desk for the owner after S36g |

## 1. Bottom line

1.1. **Deep Market Refresh works in the game** once its start fits the game's 5-argument limit on events: Grey Wolf read 293 listings in four Fertility reads, past the plain Market's 120.

1.2. **The species list works as the game's own lists do**, in Market Insights (UI list item 99) and on both desks (items 100, 101). Each row shows the listings count at its right and the Zoopedia's picture. Search keeps its caret.

1.3. **The Trades Desk's columns follow the owner's spec:** In line "X/N", Staleness a coloured dot, Remaining. Every value fits whole at fixed widths.

1.4. **Four game facts learned:**
- a. A page-to-Lua event with more than 5 arguments never arrives.
- b. A Gameface div is a block: a row needs `display: flex`.
- c. The game fills the Zoopedia's small icons only after the Zoopedia has been opened in that session.
- d. The game gives a listing's time left, but not its length or its start.

1.5. All of it is merged: TradeCenterMaster#51 to #56 (TCM main `b259d00`), then version 0.2.0 (TradeCenterMaster#57).

## 2. Builds

| Run | Trade Center Master | What it carried |
|---|---|---|
| S34 | `747ac32` (TradeCenterMaster#54) | Deep Market Refresh (item 98), first build |
| S34b | `2a80a7b` (#54) | The range sent in its own event before a 5-argument start |
| S35 | `61d38f1` (#55) | Market Insights' species list (item 99) |
| S35b, S35c | `7563772`, `50840ce` (#55) | Row layout and portraits; names cut by width |
| S36, S36b | `c2cf144` to `e616347` (#56) | Items 100, 101; Zoopedia pictures; table names cut with "…" |
| S36c | `c9620bd` (#56) | On market widened (later replaced, 3.14) |
| S36d | `6052041` (#56) | The Trades Desk's band wraps to a second row |
| S36e | `1c5ea27` (#56) | Columns sized to their text (later removed) |
| S36f | `cd53410` (#56) | Rounding fix for the sized columns |
| S36g | `ef4ee38` (#56) | The owner's column spec, fixed widths |

## 3. Results

### S34: Deep Market Refresh

| # | Check | Result |
|---|---|---|
| 3.1 | S34, first build | Every refresh failed, deep on or off ("noanswer"). The start event carried 7 arguments and never reached Lua |
| 3.2 | S34b, Grey Wolf deep | 293 listings: 60, 112, 75 and 46 in Fertility 0-55, 56-75, 76-90 and 91-100. The 56-75 read was full at 120: Fertility 67 alone holds more than 120 |
| 3.3 | Other species | Spotted Hyena 43, Centipede 82 |
| 3.4 | An empty range | Fertility 1-2, asked for through the console: 0 pages, 0 rows. With nothing on show at all, `pages` reads 1 |
| 3.5 | After a refresh | The Trading tab and its Filters show Fertility 0-100: a refresh leaves no filter behind |

### S35: Market Insights' species list (item 99)

| # | Check | Result |
|---|---|---|
| 3.6 | S35 | The list draws: "In storage" first, the game's portraits, "N in storage", names cut with "…". Defect: the listings count sat under the storage line, not at the row's right. A Gameface div is a block, so the row needs `display: flex` (`7563772`) |
| 3.7 | S35b | Counts at the right. The owner saw the animals off-centre in their circles; fixed by taking the game's own portrait geometry (`AnimalListButton`, small `AnimalPortrait`) |
| 3.8 | S35c | Portraits sit as the Zoopedia's. Search keeps its caret ("aard"). Scrolling reaches All species. Aardvark, never refreshed before, refreshed: 13 listings. "Thomson's Gazelle" fits whole beside a count of 150 (names cut by width in Noto Sans Bold, 9.3em) |

### S36: the list on the desks, the pictures, the Trades Desk's columns

| # | Check | Result |
|---|---|---|
| 3.9 | S36 | Fresh start, Zoopedia not opened: adult pictures as the Zoopedia shows them (horned Gemsbok, pink flamingo). Both desks show the list at 15rem, with All species (paw icon). Table names end in "…" |
| 3.10 | Pictures | The Zoopedia data's `smallIcon` is empty until the Zoopedia has been opened. `OnZoopediaReady` switches the UI mode, so TCM never sends it. TCM uses the game's naming instead: `thumbnail_<species>_m_normal`, and `_u_normal` for the 46 exhibit species (`c0exhibits.fdb`) |
| 3.11 | S36c | On market fitted at 7.24rem (replaced in 3.14) |
| 3.12 | S36d | The Trades Desk's band wraps: "Select stale" on a second row at the right. The Sales Desk's band stays one row |
| 3.13 | S36e, S36f | Columns sized to their text cut each column's widest value ("Cheet…", "43 of…", "18 Healt…"): floating-point rounding left the room a hair under the text. Fixed in `cd53410`; whole in S36f |
| 3.14 | S36g | The owner's spec: In line "26/43", Remaining "5h 23m", Staleness an orange or green dot with its verdict and score on hover. Names whole. Fixed widths; the sizing code removed |
| 3.15 | Listing length | The game gives a listing's time left (`auctionTimerSeconds`) but not its length or start: `auctionTimeMax` is the Market's time filter, `auctionDate` is the History screen's. TCM had assumed 12 h and showed "up 6h 20m" 20 minutes after listing. A listing TCM didn't make now shows only its time left |

## 4. Notes

4.1. Clicks: `left_click` on the game's buttons was often lost. Press and release worked every time: move, 0.5 s, button down, 0.15 s, button up. Esc reaches the game only once its window has focus.

4.2. BEAST Console's JS chip toggles, but no panel appears, in the park or the hub. Not investigated.

4.3. In S34, opening the game's window started a new copy: the owner had quit the game. Check the process first.

4.4. Screen size: the game's UI scale (`AUTOSCALE_MODE` 3: rem = 18 px × min(w/1920, h/1080) × the player's scale, 0.7 to 1.0) gives every screen at least 106.7rem across. TCM's pages cap at 98rem, so every screen gets the same layout.

4.5. Not changed: the Sales Desk's State column clips long states ("Animal is injured" needs about 6.5rem of its 5.5rem); the full words show on hover. The owner chose to leave it.

4.6. Kitten on TradeCenterMaster#54: page 0's freshness check can't tell one Fertility range from another. Answered there: between reads TCM puts the Market back and switches it off, waits for that, waits 3.5 s more, and reads only after 10 frames with no request pending. Not measured in the game.
