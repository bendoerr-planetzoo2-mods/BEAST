# S37b: B6-B8 in the largest zoo (2026-12-15)

## 1. Bottom line

1.1. The checks S37a left open were run in the owner's Franchise zoo with the most animals, Halcyon Kalahari Cradle #2 (465 to 479 animals, 13 species), game 1.0.15.1072384. Run 1 found three faults. All three were fixed and passed in run 2.

| Fault in run 1 | Cause | Fix | Run 2 |
|---|---|---|---|
| One Esc on a Trade Center Master page closed the page and left Trading & Storage too (2 of 2) | The trade centre hears PauseMenu and Cancel from one press. The first closed the page, and with no page open the second went to the game as Back. Came in with the S37a Esc fix (#97) | A press that closed a page stays blocked whole | Pass (2 of 2); the next Esc leaves the trade centre |
| The toolbar dock stayed bright over the pause menu | `z-index: 50` put it above the game's layers | No z-index; the dock goes before the game's `LayerCollection` | Pass: darkened as the column is |
| The park fetch ran frames of up to 4.95 ms | Ten animals' records in one step; the watch built and sorted a text of every animal; the ancestors were encoded in one step | Smaller steps (plan row 12) | Slowest frame 2.83 ms |

1.2. Two clean quits (pause menu, Quit): no dump, no application events.

## 2. Set-up

| Item | Value |
|---|---|
| Run 1 | `debug/park-fetch-line` `b1c54d5` (#101): main `7c439cc` and BEAST Debug 0.2.2's park fetch line. `Helix\cache\beast-s37b` |
| Run 2 | `fix/s37b-findings` `405869a`. `Helix\cache\beast-s37b-2` |
| Installed | BEAST, BEASTConsole, BEASTDebug from those builds; PageTest, ToolbarTest, ParkFetchTest; the owner's other mods unchanged |
| After | The owner's BEAST set put back from `removed-mods\beast-set-tcm-810ef3e-2026-12-14` (files equal), the lab mods removed |
| Driving | Computer use, full screen, local display. Fresh game start, this zoo first, both runs |

## 3. Park fetch

| | Run 1 | Run 2 |
|---|---|---|
| Fetches (by a change) | 6 (5) | 9 (8) |
| Animals in the last, frames it took | 471 in 50 | 479 in 50 |
| Slowest frame | 4.95 ms (animals' records) | 2.83 ms (a listing) |
| Frames over 2 ms | 21 of 310 at the pause | 8 of 522 |
| Frames over 2 ms while paused (the 5 s watch only) | 10 more in the next 81 frames | 0 more in the next 15 |
| Slowest steps | Not timed | Listing 2.83, animal text 2.39, list read 1.63, send 1.63, head 1.51, join 0.94 ms |

3.1. No frame's fetch over 1.2 ms, the plan's check, isn't met: a frame stops after the step that passes 1.2 ms. Frames over the mods' shared 2 ms are now about 1 in 65.

3.2. Count: equal to the game's Management, Zoo Animals with the zoo paused, both runs (471 and 13; 477 and 13). The first fetch's 465 equals the zoo card's.

3.3. Change watch: births and a death each started a fetch (465, 466, 469, 468, 470, 471).

3.4. "0 at the trade centre" is right. Storage labels every stored animal "In trade center"; only one sent there this session has a body in the zoo (Zoo Breeding Master spec 8.1).

## 4. Pages and the dock

| # | Check | Result |
|---|---|---|
| 4.1 | B6: Esc with the game's Management open under a park page | Pass: one Esc closes the page, Management stays |
| 4.2 | B6: Esc on a park page in an idle zoo | Pass (run 2): no pause menu |
| 4.3 | B6: a game shortcut (3, Management) with a park page open | Pass: blocked, and nothing opens after |
| 4.4 | B6: camera keys (W, Q) with a park page open | The view moves. The game does the same with its own Management open, so it stays |
| 4.5 | B7: outline, hover, press, toggled; centred on the column | Pass. The gap to the column's first button is wider than between buttons, as expected |
| 4.6 | B7: hidden UI (Ctrl+G) with the mouse on a button | Pass: the dock goes with the UI; no hover or label left after |
| 4.7 | B7: Management open | Pass: the dock hides with the column |
| 4.8 | B7: the Zoopedia open | Pass (run 2): the dock hides |

## 5. Not checked

| Item | Why |
|---|---|
| Typing in a mod page's text field in a zoo | The camera's keys still work under a page (4.4), so W, A, S, D in a search box may move the view. Check it when Zoo Breeding Master's page has one (Z4) |
| The dock with little room under the alert buttons | Three alerts showed and there was room |
| The dock's colours in a Release-to-Wild area; the photo camera | Both belong to Wildlife Reserves |
| Fetched genes, parents and bonds against the game | ParkFetchTest shows counts only. The zoo had no bonded pairs |
| The pad; Alt+F4 with a page open | Not tried |
