# S26c: the Market's sort, for Trade Center Master (2026-12-08)

Status: run 2026-12-08, 20:50–21:14 UTC, by the agent with computer use, at the owner's word ("Just verify X"). Three starts on Halcyon Kalahari Cradle #2, each ended by Exit to Main Menu and Quit: clean, no crash files. It measured how the Market sorts, which `bendoerr/TradeCenterMaster#16` had inferred from the game's code, and the reviewers had read two ways.

## 1. Bottom line

1.1. **The Market's header shows `isUp` true for highest first.** Genetic Ratings (the medal column) with `isUp` true read all 120 Cheetahs gold; with `isUp` false, page 0 had no medal and page 9 gold.

1.2. **`MarketUISetSortCategory(id, b)` applies `b` only to the column already sorted:** the header then shows `isUp` `not b`. On a column newly sorted, it ignores `b` and sorts lowest first. So a sort takes two calls.

1.3. **Inferred, not measured: the Market's saved settings don't hold the sort.** No run had the player sorted before a refresh that relied on `MarketUISetSortFilterSettings` alone, and the settings' contents were never read (BEAST Console can't call Lua). What was seen: after row 1's refresh, which restored only the settings, the Trading tab opened sorted by the medal column; but there was no sort before, which the game can't restore either way (Lilith, Old Man). Trade Center Master puts the player's sort back itself, also with two calls; if the settings do hold it, that is redundant, not wrong.

1.4. **The game leaves the old column marked selected** when another is sorted: after the player's price sort was put back, both price and the medal column read `isSelected` true, with the rows in price order.

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST main `6a91293`, BEAST Debug 0.2.1, BEAST Console 0.1.0; Trade Center Master `fix/market-10-pages` at `a907c81`, then two local builds of it: one with the sort flag flipped, one with the two calls (`86a8a18`) |
| Game | Build 1.0.14.1067620 |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (`beast_session_mods.py`, sha256 equal) |
| Driver | BEAST Console lines; the game's own sort event (`AnimalMarket_SortSelected`) sent from the page on the Trading tab, which runs the game's header handler |

## 3. Results

| # | What ran | Header after | Rows (medals, Cheetah unless said) |
|---|---|---|---|
| 1 | TCM refresh, one call, `b` false, from no sort | medal, `isUp` false | page 0 all none, page 9 gold and silver; 55 none, 51 bronze, 4 silver, 10 gold |
| 2 | TCM refresh, one call, `b` true, from no sort (new start) | medal, `isUp` false | the same order |
| 3 | Game event on the medal column already sorted, `isUp` false sent (Lua passes `b` true) | medal, `isUp` false | CC rows: none first |
| 4 | Game event, `isUp` true sent (Lua passes `b` false) | medal, `isUp` true | all gold |
| 5 | Game event: price, then medal with `isUp` true twice | after the first medal event `isUp` false (none first); after the second `isUp` true (gold) | |
| 6 | TCM refresh, two calls of `b` false, the Trading tab sorted by price highest first before; the medal column not selected (a new start, no refresh before it; the page's read found price) | medal `isUp` true during; after: price and medal both selected | all 120 gold; complete, truncated, 117 kept after the key. The Trading tab after: rows in price order, 10,000 CC first |

Also:
- The game didn't keep the Trading tab's sort across a restart: each start opened unsorted (no column selected). Within one run it keeps it across visits (S26b section 5).
- The page can't write the game's DataStore: `DS.setValue` asserts "Is not running in Coherent Player". So the medal column's stale `isSelected` can't be cleared from a mod page.
- BEAST Console runs page JS only, so Lua calls (`MarketUIHasPendingDataRequests`, `MarketUIGetSortFilterSettings`) can't be read from it; the game's own events can be sent with `engine.trigger`.

## 4. What Trade Center Master does with it (TCM#16)

- Sorts by Genetic Ratings with two calls of `not isUp` (`sortBy`), and puts the player's sort back the same way, from the column and `isUp` the page read before; none before: the refresh's sort stays until a restart.
- Reads the player's sort taking another selected column before the medal one (1.4).
- Keeps a capped species only when Lua made the sort calls. The header can't confirm a refresh after an earlier one (1.4), so it is a record in the result.

## 5. Follow-ups

| # | Item | Where |
|---|---|---|
| a | A first-row check (page 0's first row holds the highest medal read), which would catch a later build sorting otherwise | Owner's call (Lilith on TCM#16) |
| b | Re-measure 1.1–1.3 after a game update | With BEAST's game-update check (S26b follow-up d) |
| c | Not measured: a refresh right after another, the medal column left selected from the first (1.4), with the player's sort changed between, rows read with their medals (Kitten); the restore on other columns and directions, since 1.2 was measured on the medal column and the restore only on price, highest first (Lilith); and 1.3 itself | The next session with Trade Center Master (S26) |

## 6. Reviews

All three approved at `fab742d`. Their notes are taken here: 1.3 marked inferred (Lilith, Old Man); row 6's starting state, and follow-up c (Kitten, Lilith); the restart line set beside S26b's (Lilith).
