# S37: Zoo Breeding Master's page in two zoos (2026-12-15)

## 1. Bottom line

1.1. Zoo Breeding Master's main page (its release 1 plan, Z4) works in the game: it opens from its toolbar button, plans every species of the owner's largest zoo, keeps each zoo's settings apart and has them back after a restart. It moves no animals yet.

1.2. Three runs. Run 1 found four faults, run 2 six more; all ten are fixed and seen fixed in the game. Run 3 found none.

| # | Run | Fault | Cause | Fix | In the game |
|---|---|---|---|---|---|
| 1 | 1 | "Reading the zoo…" never ended | The mod's Lua read the view as the page's question | ZooBreedingMaster#8 | Pass (run 2) |
| 2 | 1 | Names cut with room to spare | The Font Size was measured before the game had laid the page out | ZooBreedingMaster#8 | Pass (run 2) |
| 3 | 1 | Esc did nothing while typing in the search | The game sends BEAST no input while a text box has the caret | ZooBreedingMaster#8 | Pass (run 2) |
| 4 | 1 | The toolbar button's label stayed | The page covers the button, so no `mouseleave` comes | BEAST#103 | Pass (run 2): gone as the page opens, back on the next hover |
| 5 | 2 | **Plans sent animals in with other species**, in 11 of 13 species: flamingos, rhinos and buffalo with hyenas | The planner got every habitat the game allows; the spec says the species' own and free ones | ZooBreedingMaster#8 | Pass (run 3): 8 species planned, every move on screen to its own or a free habitat or the trade centre (a few rows of the two longest plans weren't scrolled to) |
| 6 | 2 | Run programme did nothing, 2 of 4 clicks about a second after choosing a species | An answer redrew the button between its press and its release (came in with run 1's fixes) | ZooBreedingMaster#8 | Pass (run 3): 7 of 7 clicks |
| 7 | 2 | "Y71 Dry Sea…" on the timeline | This region's season names are longer than Spring and Summer | ZooBreedingMaster#8 | Pass (run 3): "Y71 Dry 1" |
| 8 | 2 | "Animal Trade…" in the table | The game's name for the trade centre | ZooBreedingMaster#8 | Pass (run 3) |
| 9 | 2 | "Quit Planet Zoo 2?" opened behind the page | BEAST's pages had a `z-index`, the game's layers none | BEAST#106 | Pass (run 3): on top of the page, answered by mouse and by one Esc, the page stays |
| 10 | 2 | Esc did nothing in BEAST's own number box | As 3, for every page's text boxes | BEAST#106 | Pass (run 3) |

1.3. Four clean exits from the game, one of them with the page open: no dump, no application event.

## 2. Set-up

| Item | Run 1 | Run 2 | Run 3 |
|---|---|---|---|
| Zoo Breeding Master (ZooBreedingMaster#8) | `e3e5bf6` | `2a920ce` | `1268362` |
| BEAST | The S37b test build, the files of `405869a` in BEAST#102 | `86642c1` (BEAST#103) | `main` `62822a2` with BEAST#103 and BEAST#106 |
| Trade Center Master | The owner's, `main` at #58 | The same | `46d8c71` (TradeCenterMaster#61) |
| Beside them | BEASTConsole, BEASTDebug, PageTest, ToolbarTest, ParkFetchTest from the S37b build; the owner's Gene Lens Master, SearchFix and PZ2Guardian | The same | The same |
| Zoos | Halcyon Kalahari Cradle #2 (484 animals, 13 species) | The same zoo (493 to 511), then Cradle #3 (29 cheetahs), then #2 again | Cradle #2 (511), not saved |
| Starts | 1 | 2 | 1 |

2.1. Game 1.0.15.1072384. Driven by computer use, full screen. The zoos were paused most of the time. Settings changed for the test were put back.

2.2. No run used `main` alone. The hashes are of open pull requests' branches and go with them; the pull requests stay.

## 3. The page (run 2 unless said)

| Check | Result |
|---|---|
| The date, the seasons in this region's words, stored animals (120 adults, 12 species) | Pass, within 4 s of opening |
| First opened in a paused zoo | Pass |
| Esc from the search: the caret out and the text kept; the second closes the page, no pause menu | Pass |
| More settings, Advanced, the Habitats list: in place, scrolls, every habitat by its name, before any plan | Pass |
| The settings page from the gear | Pass |
| The X closes the page | Pass (runs 1 and 2) |
| Auto on: the timeline, the next run, the All species view | Pass |
| A restart: Auto, Run every and four habitats set aside are back | Pass: the habitats by name, though the game gives them new ids at each load |
| Two zoos: the second starts empty; the first unchanged after a save from the second | Pass |

## 4. Plans

4.1. All 13 species got a plan, 1 to 21 moves each, every one in under 15 s; the same species planned twice gave the same moves.

4.2. With its four habitats set aside, Cape Buffalo's plan stayed in them. So the fault (5) is in what the planner is given, not in how it plans.

4.3. On the zoo's herd as saved at the end, planned offline with stand-in rules: 74 of 188 moves went in with other species before the fix, none after it, with average young, best young and close-kin pairs within a few points of each other.

4.4. The second zoo's plan reads well against its herd: two extra females out, close-kin pairs 4 to 0, average young 77% to 81%.

4.5. The reasons read right against the herd. A move with "Breeding programme" and no figures has no pair to count yet: Nyasha, sent to an empty habitat with three females, is 3.9 years old, and buffalo breed from 4.

4.6. Plans made one after another can want the same free habitat: in run 3 seven species each planned into Habitat 40. Nothing moves yet; before it does, a plan has to be checked again when it is carried out (Zoo Breeding Master's plan, Z5).

4.7. A plan can lower a figure: Cape Buffalo within its own habitats went from 74% to 73% average and from 100% to 94% best young, as a male with no place in a breeding group leaves. That is PZ2QoL's planning, carried over; whether the card should say why is for the owner.

## 5. Frames

5.1. Median frame time in windows of 4 s, the largest zoo running at normal speed, counted on the hub page (it sees every game frame).

| | Windows | Median | Slowest frame |
|---|---|---|---|
| Page shut | 8 | 47 to 56 ms | 110 ms |
| Page open | 8 | 50 to 58 ms | 110 ms |
| A plan being made | 2 | 73 and 78 ms | 131 ms |

5.2. The open page adds at most a few ms a frame; this test can't settle how many. A plan takes the zoo from about 19 to 13 frames a second for 8 seconds.

5.3. One A-B-A-B in one start, so differences of a few ms aren't settled.

## 6. Trade Center Master beside BEAST#106 (run 3)

| Check | Result |
|---|---|
| Esc in the Sales Desk's Adjust price box with "-20" typed | Pass: back to -3%, the desk open (TradeCenterMaster#61) |
| Esc in its search: the caret out, the text kept; the next Esc closes the desk, the trade centre stays | Pass |
| The desk over Storage, no row badge showing through; the header buttons' tooltips | Pass |
| A message of the game opening while the caret is in a page's search: the first Esc takes the caret out, the second answers it | Pass |

6.1. So one press of Esc never did two things: not from a text box, in the zoo or in the trade centre, and not from a message in the zoo.

## 7. Not checked

| Item | Why |
|---|---|
| Zoo Breeding Master's frame budget (its spec 13.1: under 0.5 ms a frame with all mods) | Medians that move by 2 to 3 ms can't test it. It needs the profiler |
| Whether the game says an animal in the trade centre is listed (its spec 8.3) | None was there. Needed before moves |
| The hitch of a save with a full store slot | No zoo has that much history yet |
