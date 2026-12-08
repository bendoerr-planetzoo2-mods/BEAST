# S26b: the S26a fixes in the game (2026-12-08)

Status: run 2026-12-08, 19:58–20:14 UTC, by the agent with computer use, at the owner's word ("Check fixes in game"). One start, one clean quit, no crash files. It checks `bendoerr/TradeCenterMaster#15`, the fixes for S26a's four defects ([S26a](2026-12-08%20S26a%20TCM%20engine%20smoke.md) section 4), from BEAST Console, before T7. Nothing irreversible was sent: one listing went up at the game's maximum price and came down again.

## 1. Bottom line

1.1. **All four fixes hold in the game** (section 3):
- the species list's suffix no longer stops a refresh;
- a player-named animal is checked, listed and unlisted;
- every listing's owner is decided, none unknown;
- no refresh leaves the storage list "Loading…": 12 refreshes, each ending with the Market on page 0.

1.2. **The Market leaves out the player's own listings** (3.3). A cheetah listed at 9,000 CC appeared in neither of TCM's two refreshes nor in the game's own Trading tab. So the own-listing rule (spec 3.8) only guards, and its `true` case can't come up in Market data.

1.3. **The Market caps at 10 pages, not 20** (4.1): five species stopped at exactly 10 pages and 120 listings.

1.4. **`MarketUIHasPendingDataRequests` answers in this build** (4.2): a one-page refresh took 0.96 s from Lua's request to the end, which the 3 s fallback can't give.

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST main `aa5d443`, BEAST Debug 0.2.1, BEAST Console 0.1.0, Trade Center Master main `35b5586` (built from main, sha256 checked on install) |
| Game | Build 1.0.14.1067620, as S26a |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (`beast_session_mods.py`, sha256 equal) |
| Park | Halcyon Kalahari Cradle #2 (Franchise, online); Animal Trading & Storage, 70 animals in storage |
| Driver | BEAST Console lines on the hub page, results copied to the clipboard; the crash catcher ran throughout |

## 3. The fixes

3.1. **Species key (S26a 4.1).**

| Read | Result |
|---|---|
| The species list's names | 137, each ending in one character after `]`: code 110, `n`, the same on every name. No other suffix, so none marks a variant (Old Man on TCM#15) |
| Storage rows' `species` | 70, nothing after `]` |
| Market rows' `species` | `[Animal_Cheetah]`, nothing after `]` |
| A refresh given the list's raw name | `[Animal_Giraffe_Reticulated]n`: complete, 10 pages |

3.2. **Fingerprint separator (S26a 4.2).** Zeinab's row name is `[STRING_LITERAL:Value=|Zeinab|]`; her fingerprint now has 10 fields. A check (`checked`, with the game's verdicts), a listing (`listed`, 9,000 CC, `capped: max`, 12 h; the game's panel showed Trade Price 9,000 and the timer) and an unlist (`unlisted`, back in storage) all ran on her.

3.3. **The player's own listing (S26a 4.3).**
- `isOwnProfile` read `null` on every seller profile: 466 and 502 reads in two refreshes.
- The player's own name (`['player']` `name`) has the same `name#digits` form as the sellers' names (Lilith on TCM#15).
- The name comparison decided every listing: `ownUnknown` 0 in all 12 refreshes.
- **Own listings aren't in the Market.** Zeinab, listed at 9,000 CC, was in neither of two Cheetah refreshes (34 s and 2 min after the listing, by BEAST's log; 119 listings each, none hers). The game's own Trading tab, Cheetah, sorted by price highest first, doesn't list her either: its 9,000 CC group runs from the end of page 2 to the top of page 3, without her. Other players list at up to 10,000 CC, so her price doesn't hide her.

3.4. **The end of a refresh (S26a 4.4).**

| Read | Result |
|---|---|
| Cheetah, 10 pages | Complete, 120 listings, 15.2 s (13.8 s in S26a). Loading `false` and Market page 0 at the end, 2 s later and 6 s later |
| Ten more refreshes of several pages | Each ended with loading `false` and page 0 |
| One page (Blunthead Cichlid) | Complete, 1 listing, loading `false`, page 0; 0.96 s in Lua |
| A check run right after a refresh | `checked`, not skipped as `busy`: Animal Storage's reads aren't blocked |
| BEAST's log | Every refresh `done`, none with "page 0 didn't load in 5 s" |

## 4. Game facts found

| Fact | Detail |
|---|---|
| 4.1 The Market's page cap | Cheetah, Grey Wolf, Red Deer, African Leopard and Reticulated Giraffe each stopped at exactly 10 pages and 120 listings. Under the cap: Thomson's Gazelle 10 pages, 111–112 listings; Plains Zebra 8, 91; Masai Giraffe 4, 39; Blunthead Cichlid 1, 1. A species with more than 120 listings shows 10 pages, the same as one with 120, so a full 10 pages may be truncated. TCM's `MAX_PAGES` is 20 (deviation 16), so it never marks one `truncated` |
| 4.2 Pending requests | The Cichlid's one-page refresh went from Lua's request to its end in 0.96 s (BEAST's log). Without `MarketUIHasPendingDataRequests` a page counts as loaded only 3 s after its request, so the call answers. Not read directly: BEAST Console runs page JS only |
| 4.3 Frontier Zoo's own listings | Not seen: no CC listing without a seller in 12 species. Thomson's Gazelle's 111 rows were all kept |
| 4.4 Own listings | Left out of the Market (3.3) |

## 5. Side effects

- The game's Trading tab keeps its sort and filters across visits. Its search was cleared, but its sort was left on price, highest first.
- Price-book contents are in memory only and were lost at the quit (spec 6.8).

## 6. Follow-ups

| # | Item | Where |
|---|---|---|
| a | The 10-page cap: TCM's `MAX_PAGES` to 10, and a species that fills 10 pages marked `truncated` (it may have more); deviation 16 | A Trade Center Master PR before T7 |
| b | Own listings are never in Market data: spec 3.8 and 6.5's "left out" happens in the game. The Trades Desk's own listings (spec 4) come from Animal Storage, not the Market | Trade Center Master spec, with (a) |
| c | Still open: a stable listing ID (S26a 6b; Buy, T12); a Frontier Zoo listing without a seller; `MarketUIHasPendingDataRequests` read directly from Lua | S26 |
| d | BEAST's game-update check for build 1.0.14.1067620 | BEAST |
