# S38b: Zoo Breeding Master's Auto (2026-12-16)

## 1. Bottom line

1.1. Auto (Zoo Breeding Master's release 1 plan, Z6) runs species by itself in a real zoo: 185 moves for eight species in 20 runs, on its schedule or by Run now, with nothing asked of the player. It goes on with the page shut, waits while the zoo is paused, and carries on after a quit.

1.2. Four starts in one zoo. Four faults came up; all are fixed in ZooBreedingMaster#10.

| # | Fault | Cause | Fix | In the game |
|---|---|---|---|---|
| 1 | **An animal moved again within its year,** after a quit cut a run off | The year's hold is noted as a move is made, but Zoo Breeding Master saves its own records only at a run's start and end (found in review) | `5bb39ce`: noted again as the zoo opens | Pass (start 4). The fault itself shows too: 4.3 |
| 2 | **A send to the trade center marked as failed** after 12 s while the zoo was paused, though the game made it | BEAST's park tick comes while the zoo is paused; the game takes the send then and makes it once time runs | `fae8848`: a run waits while the zoo is paused | Pass (start 3) |
| 3 | "Breeding program" as a reason told nothing | The mate was too young, or there was none | `1d26385`: names the mate and the age, or says who makes room | Pass (start 2) |
| 4 | A reason too long for its row was cut | | `56057e0`: a few words in the row, the whole reason on hover | Pass (start 4) |

1.3. Four quits and one Exit to Main Menu, all clean: no dump, no application event.

## 2. Set-up

| Start | Local time | Zoo Breeding Master |
|---|---|---|
| 1 | 10:50 | `fe06047` |
| 2 | 11:20 | `1d26385` |
| 3 | 11:33 | `fae8848` |
| 4 | 14:05 | `56057e0` |

2.1. Zoo: Halcyon Kalahari Cradle #2 (about 530 animals, 13 species). Auto on for eight: Cape buffalo, black wildebeest (every month, the others every 3 months), wild dogs, gemsbok, Masai and reticulated giraffes, Thomson's gazelles, spotted hyenas.

2.2. Beside it: BEAST, Trade Center Master, BEASTConsole, BEASTDebug, the test mods PageTest, ToolbarTest and ParkFetchTest, Gene Lens Master, SearchFix and PZ2Guardian.

2.3. Game 1.0.15.1072384 at normal speed, driven by computer use **over remote desktop**, so no frame times were taken. The saves were copied before the first and the fourth start, and read after each quit.

## 3. Checks

| Check | Result |
|---|---|
| The first run after Auto is switched on | Pass: starts within seconds, nothing asked |
| Scheduled runs, the page shut | Pass: wildebeest, dogs, gemsbok |
| Several species due at once | Pass: one at a time, the earliest date first |
| A species with an animal on the move | Pass: "waits for 7378 Babalwa 5899"; the buffalo's run went first, then the giraffes' |
| A chain of waits: six dogs waiting for others to leave or arrive | Pass: all went. S38 left this open |
| Run now; Run now while another run only waits | Pass |
| Stop in a run; Stop while planning | Pass: the species stays on Auto with its next date |
| The game's Move Animals screen open during a run | Pass: 21 of 21 moved, so no gate is needed |
| The zoo paused, by its button and by the Esc menu | Pass: "0 of 4 · the zoo is paused" for 45 s, then 4 of 4 |
| A quit in the middle of an Auto run | Pass: "stopped, 23 of 29 moved"; the next start moved the last six by itself |
| **A quit in the middle of a Run now** | Pass: "stopped, 9 of 17 moved"; about a minute after the zoo opened, the other eight were planned and moved. None of the nine was moved again |
| **No animal moved twice in its year** (both runs' records compared by GUID) | Pass for every hold kept since the fix. One held animal was moved, as the rule has it: the gazelle Madu was over the game's own limit of one breeding male for his group. For the holds lost before the fix, see 4.3 |
| Exit to Main Menu in the middle of a Manual run | Pass: no error. The save has the run as it began, as after a quit. How its card settles wasn't seen |
| Tooltips: wrapped, a line a sentence, upwards low on the page, kept while the page redraws | Pass |
| Switching Auto off | Pass: all eight, and the save says so |

3.1. Moves made by Auto and Run now:

| Species | Run by run | Together |
|---|---|---|
| Thomson's gazelles | 23 of 29 (the quit), 6, 31, 5 | 65 |
| Wild dogs | 23, 4 | 27 |
| Gemsbok | 21, 5 | 26 |
| Cape buffalo | 4 of 13 (Stop), 9, 7 | 20 |
| Masai giraffes | 13 of 14, 4 | 17 |
| Reticulated giraffes | 9 of 17 (the quit), 8 | 17 |
| Black wildebeest | 4, 2, 1 | 7 |
| Spotted hyenas | 4, 2 | 6 |
| | | **185** |

Three more runs, all the wildebeest's, had nothing to move. The hippos' Manual run of eight was cut off on purpose after its first moves and isn't counted.

## 4. Facts

4.1. **BEAST's park tick comes while the zoo is paused,** by its button or by the Esc menu, and the page's timers go on (proven). The game takes a send to the trade center then, and makes it once time runs.

4.2. **After leaving a zoo mid-run, the save has the run's record as it was when the run began,** by a quit and by Exit to Main Menu alike (proven, from the saves). What a page writes as it closes doesn't reach the save. The animals stay where they were moved, so the next start can tell which moves were made.

4.3. **What the lost hold does in play:** the gazelles' run cut off in start 2 was settled by a build without the fix. Nine of its 23 animals were moved again three park months later, in start 4, and one more was sent to the trade center.

4.4. `IsPlayerAnimalMovementEnabled` is a scenario's rule, not whether the player is moving animals (offline).

4.5. **Claude's own floating window takes presses** over the part of the game it covers, the top right by default. The pointer turns into Windows' there. Over remote desktop it is larger, and lay over the mod's Auto switch.

## 5. For the owner

5.1. **The card can make a good run look like a loss.** Its figures count the animals that breed today; the planner also counts those that will within half a year. On a saved herd the gemsboks' pairs go 25 to 17 on the card, and 29 to 28 with those young counted. The card stays as it is.

5.2. Auto is off for all eight species, and the wildebeest are back to every 3 months. The animals are where the runs put them.

## 6. Not checked

| Item | Why |
|---|---|
| Frame times | Remote desktop. They need the profiler at the PC |
| A refusal by the game itself | None came up. One send wasn't confirmed (a Masai giraffe to the trade center, start 1): the animal was still in its habitat, and start 4's run sent it |
| A pause just after the game took a move | Fixed after the last start, from the reviews (`e58023d`); tests have it |
| An older save loaded | Tests have it |
