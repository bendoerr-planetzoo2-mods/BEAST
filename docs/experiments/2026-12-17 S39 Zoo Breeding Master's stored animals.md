# S39: Zoo Breeding Master's stored animals (2026-12-17)

## 1. Bottom line

1.1. Both halves of stored animals (Zoo Breeding Master's release 1 plan, Z8 and Z9) work in a real Franchise zoo: the buttons that bring animals from Animal Storage, and plans that pick stored breeders and fetch them, Auto's too.

1.2. Three starts in one zoo. Eleven trips to storage and back brought 232 animals, every one asked for. Two more trips were cut off on purpose. Three faults came up:

| # | Fault | Fix (ZooBreedingMaster) | In the game |
|---|---|---|---|
| 1 | Esc during a trip: the animals came, but the game's Move Animals screen opened for them | `aded3ba` (#13): a sent animal is waited for until the game has handed it over, also after the trip's answer | Pass, twice |
| 2 | After a run fetched two of four stored animals, the species' panel still said "In storage 4" | `e4f1c87` (#14) | Not checked |
| 3 | The settings said "Optimiser", the one British word left there | `e4f1c87` (#14) | Not checked |

1.3. Three quits, all clean: no dump, no application error.

## 2. Set-up

| Start | Local time | Zoo Breeding Master | Subject |
|---|---|---|---|
| S39 | 06:42 to 06:52 | #13 and #14 as first written | Bring from storage |
| S39b | 07:31 to 07:50 | Both with fault 1's fix, and a run that ends when a stored animal doesn't come | Fault 1's fix; plans with stored animals; Bring all |
| S39c | 08:15 to 08:21 | The code as merged, `e4f1c87` | The Esc menu held open after a trip |

2.1. Zoo: Halcyon Kalahari Cradle #2, Auto off for every species at the start. The game: build 1.0.15.1072384. Driven by computer use on the local screen, not over remote desktop.

2.2. The saves were copied before and after the starts. Times and counts are from BEAST Debug's log, moves from the save.

2.3. ZooBreedingMaster's pull requests #13 and #14 were squashed when merged, so the commits of the first two starts aren't on its `main`.

## 3. Bring from storage

| Check | Result |
|---|---|
| One species | Pass, eight trips: 13, 4, 10 and 21 animals (S39), 21 and 13 (S39b), 13 and 21 (S39c) |
| All species | Pass: 105 animals of 10 species in one trip, 3.8 s |
| Time from press to answer | 3.3 to 3.8 s |
| Filters that hide every wanted animal, and a search | Pass: they came, and the filters and the search were back afterwards |
| The zoo paused | Pass |
| Esc before anything is sent | Pass: nothing comes, the panel says "Nothing was sent", and the button works again |
| **Esc just before the animals are sent** (fault 1) | S39: the Move Animals screen opened. S39b and S39c: it stayed shut, the zoo back 0.10 and 0.15 s after the send (0.5 s without an Esc) |
| The same, and the Esc menu opened as the zoo came back, held for 16 s | Pass: the Move Animals screen stayed shut when the menu closed. When the game handed the animals over wasn't recorded, so the fix's limit of 10 s may not have been reached |

## 4. Plans with stored animals

| Check | Result |
|---|---|
| A Manual plan | Pass: From says "Storage", and the card says that the game gave no ages for stored animals |
| A plan that goes out of date while it is looked at | Pass: a hyena became pregnant, and Plan again took the place of Move now |
| **The trip fails** (Esc before anything is sent) | Pass: "refused, 0 of 5 moved", the reason on the stored animal's row; nothing had moved |
| A Manual run | Pass: 2 hyenas fetched in one trip, then 10 of 10 moved |
| **Auto, the mod's page closed** | Pass: about 8 s after Auto was switched on, the screen went to storage and back by itself. 9 giraffes fetched in one trip, 10 of 10 moved, breeding pairs from 25 to 50 |
| The moves of fetched animals | 0.3 to 0.5 s each, as any other |
| The next run's date | Pass: three months on |

4.1. The hyenas' plan lowered their figures: average young from 80% to 74%, best young possible from 96% to 92%, breeding pairs from 1 to 2. The card showed this before Move now was pressed.

4.2. Auto fetched one giraffe that it had sent away nine months earlier. Zoo Breeding Master before Z9 forgot what it had sent away once the animal was out of the zoo; nothing was kept of this one. Z9 keeps it.

## 5. Facts

5.1. `planetHub.StorageGetIDAndAIDType(slot)` gives a stored animal's GUID with kind 2, and kind 0 for an animal that still has its body in the zoo.

5.2. Animals sent to the zoo are in its trade center at once, the zoo paused too. The trade center's count stays the same, as it counts the account's whole storage: 189 of 250 before and after the 105 came.

5.3. **The game hands the sent animals over for its Move Animals screen apart from that, and can do so after they are in the zoo.** Select mode asks for them each frame (`GetAndClearPendingSendToZooEntityIDs`).

5.4. BEAST showed one server error in S39b, code 5 for request 29, while Auto's run placed the giraffes. It has no name in the game's code and wasn't seen before. Every move was made, and the trade center's count was right afterwards and after the next start.

## 6. For the owner

6.1. Auto is off for every species, and "Advanced: plan with stored animals" is off.

6.2. Moved: 10 hyenas (2 of them from storage, 3 to the trade center) and 10 giraffes (9 from storage). The animals brought and not placed are in storage again.

6.3. "Bring all" also let Auto use again the animals it had sent away, as the button always does for what it brings.

## 7. Not checked

| Item | Why |
|---|---|
| Auto without storage after a trip that can't be made, and the line that says so (`e4f1c87`) | It needs a zoo with no trade center, or a Storage that doesn't open. Tests have it |
| Faults 2 and 3 fixed | Made after S39b. Tests have the count |
| Frame times | No profiler session. BEAST's log has 8 frames in which the mods' ticks took over 5 ms, 10.5 ms the most |
