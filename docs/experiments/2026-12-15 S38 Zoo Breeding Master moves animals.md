# S38: Zoo Breeding Master moves animals (2026-12-15)

## 1. Bottom line

1.1. Zoo Breeding Master's Manual runs (its release 1 plan, Z5) move real animals in the game: 29 moves made in two zoos, to habitats, to the trade centre and out of it, each taken by the game in about a second. Stop, a refused move, a plan out of date, a visit to Trading & Storage mid-run and a quit mid-run all work.

1.2. Two starts. The first found three faults; all three are fixed, two of them seen fixed in the second start.

| # | Fault | Cause | Fix | In the game |
|---|---|---|---|---|
| 1 | **The last of a chain of waiting moves was dropped:** Imamu waits for Babafemi to leave, Babafemi waits for Runako. "Babafemi did not leave", though Babafemi's own move was about to be made | Every waiting move was looked at at once, so the animal in the middle seemed to be staying. PZ2QoL's `waitsReady` does the same | ZooBreedingMaster#9 | Not seen again: no plan of the second start had a chain. A test has it |
| 2 | Stop folded the run's card away | The press went on to the card's head, which folds it | ZooBreedingMaster#9 | Pass (second start) |
| 3 | "The game is still measuring Habitat 40, Habitat 44, Habitat 46" on every plan | The game says so of every free habitat, for a species that doesn't live there | ZooBreedingMaster#9: only the habitats a species lives in or goes to | Pass (second start) |

1.3. Both quits were clean: no dump, no application event.

## 2. Set-up

| Item | First start (20:40) | Second start (21:20) |
|---|---|---|
| Zoo Breeding Master (ZooBreedingMaster#9) | `a3f7223` | `e82a243` |
| BEAST, Trade Center Master | `main` `f64c6c0` and `31aaf30` | The same |
| Beside them | BEASTConsole, BEASTDebug, PageTest, ToolbarTest, ParkFetchTest; the owner's Gene Lens Master, SearchFix and PZ2Guardian | The same |
| Zoos | Halcyon Kalahari Cradle #3 (29 cheetahs), then Cradle #2 (511 to 518 animals, 13 species) | Cradle #3, then Cradle #2 |

2.1. Game 1.0.15.1072384, the zoos running at normal speed. Driven by computer use, full screen. The saves were copied first. BEAST's pause between actions was at its default, 1.5 s.

## 3. Checks

| Check | Result |
|---|---|
| A Manual run moved: the cheetahs' four moves, two to the trade centre, two between habitats | Pass. Three moves in about 5 s; the fourth waited for another male to leave and went by itself. The game's own animal list agrees, and planning again finds nothing to move, with the figures the plan had foretold |
| Discard | Pass |
| A plan out of date: the settings changed | Pass: "Its settings have changed", Plan again |
| **Two species with a plan for the same free habitat** (leopards and hyenas, Habitat 40) | Pass: with the leopard still on its way, the hyenas' card says "African Leopard moved into Habitat 40", and their new plan takes Habitat 44 |
| A plan left waiting for minutes in a running zoo, with births elsewhere | Pass: it still fits |
| Stop | Pass: "stopped, 3 of 7 moved"; planning again gives the four that were left |
| Trading & Storage opened mid-run for two minutes | Pass: the run goes on afterwards, 4 of 4 moved, "took 2 min" |
| A move out of the trade centre | Pass: the leopard Akanke, to Habitat 46 |
| **A listed animal** | Pass: the leopard Karimah, listed and wanted by the plan, is refused with "Listed on the Market" |
| A quit mid-run, the run's card after a restart | Pass: "stopped, 4 of 11 moved", the right four ticked |
| A finished run's card after a restart | Pass |
| "Too young until 2.5 years" in Why | Pass |

3.1. The moves made, by run:

| Zoo, species | Moves made, run by run | Together |
|---|---|---|
| Cradle #3, cheetahs | 4 of 4 | 4 |
| Cradle #2, leopards | 5 of 6, 2 of 3 | 7 |
| Cradle #2, wildebeest | 3 of 7 (stopped), 4 of 4, 4 of 11 (the quit), 2 of 7 (stopped), 5 of 5 | 18 |
| | | **29** |

## 4. Facts

4.1. **Opening Trading & Storage keeps the zoo** (proven): it is paused, not left, and comes back in about 4 s. Animals sent to the trade centre since the zoo was opened are still in it, listed ones too. After leaving the zoo they are in storage only.

4.2. **`animals:GetRelocatePreventers(entity)` says `bListed`** for such an animal (proven). The game doesn't name it as a reason against a move (offline, `g_tMovePreventers` in `editors.animal.relocateanimalspopup.lua`). Whether it would allow the move isn't known: `animals:CanMoveAnimal` decides that, in native code.

4.3. `animals:AttemptToSendToTradeCentre` takes the animal out of its habitat at once (proven, as PZ2QoL's notes say). A move between habitats waits for a keeper.

4.4. The highest price for a 14.3-year-old leopard was 4,600, below the usual 10,000.

## 5. For the owner

5.1. **A free habitat isn't always ready for the species.** The plans used three empty habitats. The leopards there have food, water and comfort, but no enrichment: Runako was at 57% welfare. Setting habitats aside for a species (More settings, Habitats) keeps it out of the others.

5.2. Left as the plans had them: the cheetahs Nura and Asma, the leopards Umayma and Karimah and the wildebeest Alake are in storage; the leopards Runako and Akanke are in Habitats 40 and 46. Both listings were cancelled. The settings changed for the test were put back.

## 6. Not checked

| Item | Why |
|---|---|
| A chain of waiting moves, after its fix | No plan had one |
| The same free habitat while the first animal waits long for its keeper | The message came within seconds of the leopard's move, when the code from before that fix gave it too. A test has the slow keeper |
| A refusal by the game itself (a habitat no keeper can reach, a full trade centre) | None came up; the refusal seen is the mod's own check |
| The frame budget (Zoo Breeding Master's spec 13.1) | It needs the profiler |
