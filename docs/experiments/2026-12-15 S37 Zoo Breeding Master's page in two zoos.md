# S37: Zoo Breeding Master's page in two zoos (2026-12-15)

## 1. Bottom line

1.1. Zoo Breeding Master's main page (its release 1 plan, Z4) works in the game: it opens from its toolbar button, plans every species of the owner's largest zoo, keeps each zoo's settings apart and has them back after a restart. It moves no animals yet.

1.2. Two runs found ten faults. Run 1's four were fixed and passed in run 2. Run 2's six are fixed in code and **not yet seen in the game**.

| # | Run | Fault | Cause | Fix | In the game |
|---|---|---|---|---|---|
| 1 | 1 | "Reading the zoo…" never ended | The mod's Lua read the view as the page's question | ZooBreedingMaster#8 | Pass (run 2) |
| 2 | 1 | Names cut with room to spare | The Font Size was measured before the game had laid the page out | ZooBreedingMaster#8 | Pass (run 2) |
| 3 | 1 | Esc did nothing while typing in the search | The game sends BEAST no input while a text box has the caret | ZooBreedingMaster#8 | Pass (run 2) |
| 4 | 1 | The toolbar button's label stayed | The page covers the button, so no `mouseleave` comes | BEAST#103 | Pass (run 2): gone as the page opens, back on the next hover |
| 5 | 2 | **Plans sent animals in with other species**, in 11 of 13 species: flamingos, rhinos and buffalo with hyenas | The planner got every habitat the game allows; the spec says the species' own and free ones | ZooBreedingMaster#8 | Open |
| 6 | 2 | Run programme did nothing, 2 of 4 clicks about a second after choosing a species | An answer redrew the button between its press and its release (came in with run 1's fixes) | ZooBreedingMaster#8 | Open |
| 7 | 2 | "Y71 Dry Sea…" on the timeline | This region's season names are longer than Spring and Summer | ZooBreedingMaster#8 | Open |
| 8 | 2 | "Animal Trade…" in the table | The game's name for the trade centre | ZooBreedingMaster#8 | Open |
| 9 | 2 | "Quit Planet Zoo 2?" opened behind the page | BEAST's pages had a `z-index`, the game's layers none | BEAST#106 | Open |
| 10 | 2 | Esc did nothing in BEAST's own number box | As 3, for every page's text boxes | BEAST#106 | Open |

1.3. Three clean exits from the game: no dump, no application event.

## 2. Set-up

| Item | Run 1 | Run 2 |
|---|---|---|
| Zoo Breeding Master | `e3e5bf6` | `2a920ce` |
| BEAST | `2608b25` | `86642c1` (BEAST#103) |
| Beside them | BEASTConsole, BEASTDebug, PageTest, ToolbarTest, ParkFetchTest from `2608b25`; the owner's Trade Center Master, Gene Lens Master, SearchFix and PZ2Guardian | The same |
| Zoos | Halcyon Kalahari Cradle #2 (484 animals, 13 species) | The same zoo (493 to 511), then Cradle #3 (29 cheetahs), then #2 again |
| Starts | 1 | 2 |

2.1. Game 1.0.15.1072384. Driven by computer use, full screen. The zoos were paused most of the time. Settings changed for the test were put back.

2.2. Not main: run 1's BEAST hash is the S37b test build.

## 3. The page (run 2)

| Check | Result |
|---|---|
| The date, the seasons in this region's words, stored animals (120 adults, 12 species) | Pass, within 4 s of opening |
| First opened in a paused zoo | Pass |
| Esc from the search: the caret out and the text kept; the second closes the page, no pause menu | Pass |
| More settings, Advanced, the Habitats list: in place, scrolls, every habitat by its name, before any plan | Pass |
| The settings page from the gear | Pass |
| Auto on: the timeline, the next run, the All species view | Pass |
| A restart: Auto, Run every and four habitats set aside are back | Pass: the habitats by name, though the game gives them new ids at each load |
| Two zoos: the second starts empty; the first unchanged after a save from the second | Pass |

## 4. Plans

4.1. All 13 species got a plan, 1 to 21 moves each, every one in under 15 s; the same species planned twice gave the same moves.

4.2. With its four habitats set aside, Cape Buffalo's plan stayed in them. So the fault (5) is in what the planner is given, not in how it plans.

4.3. On the zoo's herd as saved at the end, planned offline with stand-in rules: 74 of 188 moves went in with other species before the fix, none after it, with average young, best young and close-kin pairs within a few points of each other.

4.4. The second zoo's plan reads well against its herd: two extra females out, close-kin pairs 4 to 0, average young 77% to 81%.

4.5. A plan can lower a figure: Cape Buffalo within its own habitats went from 74% to 73% average and from 100% to 94% best young, as a male with no place in a breeding group leaves. That is PZ2QoL's planning, carried over; whether the card should say why is for the owner.

## 5. Frames

5.1. Median frame time in windows of 4 s, the largest zoo running at normal speed, counted on the hub page (it sees every game frame).

| | Windows | Median | Slowest frame |
|---|---|---|---|
| Page shut | 8 | 47 to 56 ms | 110 ms |
| Page open | 8 | 50 to 58 ms | 110 ms |
| A plan being made | 2 | 73 and 78 ms | 131 ms |

5.2. The open page costs nothing that shows. A plan takes the zoo from about 18 to 14 frames a second for 8 seconds.

5.3. One A-B-A-B in one start, so differences of a few ms aren't settled.

## 6. Not checked

| Item | Why |
|---|---|
| Faults 5 to 10 fixed | Need another run |
| Whether the game says an animal in the trade centre is listed (the mod's spec 8.3) | None was there. Needed before moves |
| The hitch of a save with a full store slot | No zoo has that much history yet |
| A quit with the page open, answered over the page | Fault 9: the page had to be closed first |
