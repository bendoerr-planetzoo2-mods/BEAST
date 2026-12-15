# S37a: B6-B8 lab checks in the zoo (2026-12-15)

## 1. Bottom line

1.1. Zoo Breeding Master release 1 plan steps B6 (pages in the zoo, #97), B7 (a button in the zoo's left toolbar, #98) and B8 (park animal fetching, #99) were tried in the owner's Franchise, Halcyon Kalahari Cradle #3, game 1.0.15.1072384 (newer than build 27123509, which S34-S36 and the reviews' line numbers used; BEAST's game-update check, spec 4.19, was not run against it), with their test mods (PageTest 0.2.0, ToolbarTest, ParkFetchTest). All checks below that ran pass, after one fix found here: in a zoo, Esc is the game's PauseMenu input, not Cancel (3.1), fixed in #97 `b5f76c2` and seen working in a second run.

1.2. Two clean quits (pause menu, Quit): no Frontier or WER dump, no application events.

## 2. Set-up

| Item | Value |
|---|---|
| Builds | b8/park-fetch, first `f058c14`, then `dec6dd6` (with the Esc fix); `Helix\cache\beast-b8-lab` |
| Installed | BEAST, BEASTConsole, BEASTDebug from those builds; PageTest, ToolbarTest, ParkFetchTest; the owner's TradeCenterMaster `810ef3e`, GeneLensMaster, SearchFix, PZ2Guardian 1.3.0 unchanged |
| After | The owner's BEAST set put back from `removed-mods\beast-set-tcm-810ef3e-2026-12-14` (hashes equal), the lab mods removed |
| Driving | Computer use, full screen, local display |

## 3. Results

| # | Check | Result |
|---|---|---|
| 3.1 | B6: PT-Z opens page Zoo, a park page, in the BEAST frame (title, gear, X) | Pass |
| 3.2 | B6: Ping and pong through Lua on the park page | Pass: "shown \| ping Zoo-1 \| pong: Zoo-1" |
| 3.3 | B6: the X closes the page only | Pass |
| 3.4 | B6: Esc closes the page only | **Failed in run 1**: Esc was blocked (no pause menu) but the page stayed. With no page open, Esc opened the pause menu, so the key reached the game. Cause: in a zoo Esc is `UI_PauseMenu` (`ProjectInput.PauseMenu`, `project/utils/ProjectInput.js`); pages.js closed only on `UI_Cancel` (the trade centre's). Fix: a page closes on either; one press closes one page (200 ms). **Run 2: pass**, the page's log "shown \| hidden: esc \| shown" |
| 3.5 | B6: the settings gear over a park page; Esc closes the settings page first, then the park page | Pass (run 2), no pause menu at either press |
| 3.6 | B7: "TT Good" and "TT Bad" above the tools column, round, the lowest order nearest the column | Pass for place, order and shape. The look is close, but the game's button outline (`ButtonOutline`) is missing (#98) |
| 3.7 | B7: hover shows the label to the right; a click toggles Good (pink while on), again off | Pass |
| 3.8 | B7: three clicks on Bad switch it off; it leaves the dock; Good is kept and still toggles | Pass |
| 3.9 | B8: the fetch's count against the game's (counts only; the chip shows no genes, parents or growth) | Pass: "PF 29 animals, 1 species, 0 at the trade centre, 0 bonded, seq 1"; the game's Management, Zoo Animals: Animals 29, Species 1 |
| 3.10 | Clean quits, both runs | Pass |

## 4. Not checked

| Item | Why |
|---|---|
| B8's frame time in the game (no frame's fetch over 1.2 ms) | BEAST Debug doesn't show the park fetch's state yet; the offline test holds it (`test_parkfetch.lua`). A line in BEAST Debug is a follow-up |
| B8's change watch in the game | It needs an animal moved between habitats in the owner's zoo |
| A quit with a park page open | Not reachable from the pause menu: while a page shows, every game input is blocked, the pause menu included. Closing the window (Alt+F4) doesn't go through the page's block and wasn't tried |
| B7 with the alert buttons near, and in photo mode | Not set up in this run |
| The pad's B on a park page | Both runs used Esc. In an idle zoo nothing polls Cancel, so B is expected to do nothing; Start closes the page (#97) |
| Esc with a browser or info panel open in the zoo | The HUD claims Cancel then as well; the fix handles both, untried |
| Esc on a trade centre page after the fix | `blockInput` is shared, so hub pages now also take the second input and the 200 ms gap; S27a's checks predate it |
| B7: an `isOn` that throws; a switched-off button added again | TT Bad throws only from `onClick` and is added once (#98's findings) |
| B8: a second subscription asking for more groups; the groups' contents | ParkFetchTest asks for every group in one subscription, so it can't reach #99's cache finding; bonded (0) wasn't compared with the game |
| Camera and editor keys while a park page shows | The zoo reads some keys in Lua; untried |

## 5. Follow-ups

- BEAST Debug: a park fetch line (fetches, frames, the most ms in a frame, the last snapshot's animals).
- The lab chips (PT-Z, PF) sit over the game's tools column; harmless for test mods.
