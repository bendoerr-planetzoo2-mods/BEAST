# S26a: Trade Center Master's engine in the game, before T7 (2026-12-08)

Status: run 2026-12-08, 19:16–19:32 UTC, by the agent with computer use, at the owner's word ("ok do it"). One start, one clean quit, no crash files. It runs the engine (T4, T5) and Refresh prices (T6) from BEAST Console, before Quick List exists; S26, after T7, stays as planned (Trade Center Master release 1 plan 5.3). The irreversible quick trade was left out: the owner named no animal for it.

## 1. Bottom line

1.1. **The engine works in the game.**
- Hello answered.
- A check run gave the game's own verdicts.
- A real listing went to the market, held to the game's maximum price.
- Unlist took it off again.
- The guards held: a pregnant animal was skipped, and a run waited out a loading list, then skipped the animal as `busy`.

1.2. **Refresh prices works, after one workaround,** and it left a fault behind: 120 Cheetah listings (10 pages) in 13.8 s, 60 centipedes (5 pages) in 6.4 s, complete, into the price book.

1.3. **Four defects to fix before S26** (section 4), fixed in `bendoerr/TradeCenterMaster#15`:
- the species-list name has a trailing `n`, so a refresh never starts;
- the fingerprint's `|` clashes with player names. It fails safe: a player-named animal a gene step off skips as `changed`, and nothing is sent for it (Kitten);
- the seller's `isOwnProfile` reads `null`;
- a refresh of several pages leaves the storage list stuck "Loading…".

1.4. **The game updated** to build 1.0.14.1067620 since the code was checked (1.0.13). BEAST and Trade Center Master ran on it with no error. BEAST's game-update check (spec 4.19) is due.

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST main `6d8b23c`, BEAST Debug 0.2.1, BEAST Console 0.1.0, Trade Center Master main `47383c8` (all built from main, sha256 checked on install) |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (`beast_session_mods.py`, sha256 equal) |
| Park | Halcyon Kalahari Cradle #2 (Franchise, online); Animal Trading & Storage, 70 animals in storage |
| Driver | BEAST Console lines on the hub page, results copied to the clipboard; the crash catcher ran throughout |

## 3. Results

| Step | Result |
|---|---|
| Boot | "BEAST 0.1: BEASTConsole 0.1, BEASTDebug 0.2.1, TradeCenterMaster 0.1". Six hooks on `AnimalStorageHubMode` in place at 3.25 s; `onPage` called on the hub page; TCM's two page scripts loaded in 183 ms |
| Hello | `ok: true`, `storage: true`, `online: true`, nothing missing; quick trade, release, rehome and unlist all available |
| Storage rows | 70 rows, keys `animal_0`–`animal_69`, each row's `id` its position number (keys are positions, `pz2qol.lister.lua:8-12`) |
| Check, 4 animals | 3 `checked` with the game's verdicts (for example: trade allowed, quick trade 1,264,061 cash, quick release 665 CC), 1 `juvenile` skipped; 2.5 s |
| Refresh prices (Cheetah) | First `nouid` (4.1). With a test copy that drops the trailing `n`: `complete`, 10 pages, 120 listings, 13.8 s; `truncated: false`; `ownUnknown: 120` (4.3) |
| List (zebra) | Skipped `busy` (`loading`): the storage list was stuck loading after the refresh (4.4), and the engine waited its 10 s. Retried after a tab switch: `pregnant`, skipped, as the game shows |
| List (Zeinab, cheetah, no medal, fertility 0) | `listed`, 9,000 CC (`capped: max`, from 999,999), 12 h. The game's panel showed Trade Price 9,000 and the timer |
| Unlist | `unlisted` on two clean reads, price 9,000 recorded; back in storage. While listed, the game's quick trade reason was `Problem_Listed` |
| Refresh prices (centipede) | `complete`, 5 pages, 60 listings, 6.4 s; the storage list stuck loading again (4.4) |
| BEAST's log | 80 lines, no warning or error; TransitionIn and TransitionOut 3 calls each; every run and refresh ended `done` |
| Quit | Exit to Main Menu (park kept), then Quit: clean. No new file in either crash folder; Steam's log shows no crash reporter |

## 4. Defects found

4.1. **The species list names a species `[Animal_Cheetah]n`**, with a trailing `n`. `market.js` compares it with `speciesId`, which strips only `[…]` and `Animal_`, so no species matches and every refresh ends `nouid` before Lua is asked. `speciesId` trims first, so the character isn't whitespace (Lilith, Kitten). Fix (TCM#15): the key is what the first brackets hold, whatever follows, not "drop an `n`". S26 records the suffix's character codes, and whether storage and market rows ever carry one.

4.2. **The fingerprint joins its fields with `|`, and player names carry `|`**: `[STRING_LITERAL:Value=|Zeinab|]`. Equal fingerprints still match exactly, but `samePrint`'s one-step gene tolerance and the six-field head need 10 fields. So for a player-named animal a gene step off (Lua's 32-bit float against the page's double), `samePrint` and the batch's `Matches` fail, and the animal skips as `changed` before anything is sent: safe, not misreported (Kitten). Fix (TCM#15): byte 31, as PZ2QoL used, on both sides in one commit (`engine.js` `fingerprint`; Lua `rowPrint`, `printOf`, `samePrint`, `headOf`, so `Matches` and its index too; Old Man, Kitten).

4.3. **`isOwnProfile` reads `null` at the seller's profile path** (`playerProfiles/<id>`), while `name` there reads fine ("Glyph#36311"). Today it counts as unknown (`ownUnknown` 120 of 120). This session can't tell "only the player's own profile carries the flag" from "the flag isn't loaded when it's read", so `null` alone must not count as another player's: that is the direction in which the player's own listings would pull Recommended toward his own prices (Old Man). Fix (TCM#15): with no `true` or `false` flag, the seller's `name` is compared with the player's own (`['player']` `name`); with either missing, unknown. The `true` case and the name comparison are unverified: the owner had no live listing during the refresh. S26 reads both on his own listing.

4.4. **After a refresh of several pages, the storage list stays "Loading…"** (`network.loadingItems` true), and the Market's data stays on its last page (9 of 10, then 4 of 5), not page 0.
- Leaving Storage for Trading and back clears it.
- **Likely cause:** at the end the peek calls `MarketUISetPage(0)`, then sets the display to None. `MarketUISetPage` asks the server itself (the Market tab's own paging calls only it), so the page-0 request seems to be stranded with the flag on.
- The game's own Market tab never turns to page 0 when it leaves: its `TransitionOut` only removes its listeners and sets the display None (`startscreen.globe.animalmarkethubmode.lua:213-241`, build 27123509; Kitten). PZ2QoL did the same as TCM and its records show no stuck list, so either it never read storage after a multi-page check, or build 1.0.14 changed this (Lilith).
- Both runs were multi-page, so this isn't proven.
- Meanwhile every engine read waits, and runs skip animals as `busy`, so it fails safe but blocks.
- **Fix (TCM#15):** after `MarketUISetPage(0)`, wait for that request to be answered (at most 5 s) before the settings and the display None. If S26 still sees the list stuck, the fallback is to leave page 0 out, as the game does; a fix that doesn't hold points at the build as much as the code.

## 5. Game facts found (spec 11.4 and others)

Each is a fact of build 1.0.14.1067620; TCM's code was checked against 1.0.13, and the game source export on this PC is 27123509 (Lilith, Kitten).

| Fact | Detail |
|---|---|
| Frontier Zoo's source text | Player listings on the first Market page all had `auctionSource` `[AnimalExchange_Source_Description:Value=\|Frontier Zoo\|]`, with a seller attached (`auctionSourcePlayerContext` `["playerProfiles", "<id>"]`). The source alone can't tell Frontier Zoo's own listings; TCM's rule also needs no seller. Not yet seen: every listing read had a seller (`ownUnknown` 120 of 120), so the rule's "no seller" half never ran (Lilith) |
| The listing ID | A Market row's `id` is its slot on the page (`"0"`–`"11"`), not a stable listing ID. Spec 6.8's listing-ID field and Buy (T12) need another source |
| Page counts | 120 Cheetah and 60 centipede listings: whole pages of 12, 10 and 5 pages. Whether the Market caps at 10 pages (not 20) is open |
| Pending requests | A page settled in about 1.3–1.4 s, too fast for the 3 s fallback, so `MarketUIHasPendingDataRequests` seems to answer in this build, though no game Lua calls it (plan deviation 18). An inference from timing: one BEAST Console line, the call's type and its return during a page load, makes it a reading (Lilith, Old Man) |
| A listing rebuilds nothing visible | Zeinab's row kept its key after listing and unlisting |
| BEAST Console | Drops a line's result after 10 s (the line still runs); long lines run with `.then`, or with the copy inside the line |

## 6. Follow-ups

| # | Item | Where |
|---|---|---|
| a | 4.1–4.4 fixed, with tests | `bendoerr/TradeCenterMaster#15`, before T7 |
| b | The listing ID (section 5) | spec 6.8, Buy (T12); S26 |
| c | Whether the Market caps at 10 pages | S26 |
| d | The `isOwnProfile` true case, and the seller-name comparison, on the owner's own live listing (a positive control) | S26 |
| e | BEAST's game-update check for build 1.0.14.1067620 | BEAST |
| f | The species suffix's character codes; whether storage and market rows carry one | S26 |
| g | `MarketUIHasPendingDataRequests` read directly during a page load | S26 |
| h | Whether the storage list still sticks "Loading…" after a multi-page refresh (4.4) | S26 |
| i | Paths not exercised here (Old Man): If refused, then quick trade (T5's guard against quick-trading a listed animal); a page needing a second read before it settles (T6); a refresh of exactly one page; a Frontier Zoo listing with no seller (Lilith) | S26 |

## 7. Reviews

All three approved at `af164f5`, with notes for the fix PR and S26. Taken here: 1.3 (4.2 fails safe), 4.1–4.4, section 5's grades, and follow-ups d and f–i. The fixes are TCM#15's.
