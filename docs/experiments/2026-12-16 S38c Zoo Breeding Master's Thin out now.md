# S38c: Zoo Breeding Master's Thin out now (2026-12-16)

## 1. Bottom line

1.1. Thin out now (Zoo Breeding Master's release 1 plan, Z7) works in a real zoo. On a Manual species it shows the plan first; on an Auto species it goes at once and leaves the next run's date alone.

1.2. One start in one zoo: 14 animals sent to the trade center in two thin-outs. None of the ten sent on Auto had been moved within the year. One fault came up:

| # | Fault | Fix | In the game |
|---|---|---|---|
| 1 | An Auto species with nobody to spare, because the animals were moved within the year, got a card that didn't say so | ZooBreedingMaster `dbc5dd6`: the card gives the number and the reason | Not checked |

1.3. One quit, clean: no dump, no application event.

## 2. Set-up

2.1. One start, 16:17 to 16:33 local time, Zoo Breeding Master `c3a3a07`. Zoo: Halcyon Kalahari Cradle #2, Auto off for every species at the start.

2.2. The mods beside it, the game's version and the way of driving it are S38b's (2.2, 2.3 there): computer use **over remote desktop**, so no frame times. The saves were copied before the start and read after the quit; the numbers below are from them.

## 3. Checks

| Check | Result |
|---|---|
| **Left open by S38b:** the card of a Manual run cut off by Exit to Main Menu | Pass: "stopped, 2 of 8 moved", the right two |
| Manual: the plan first, nothing moved until Move now | Pass |
| Manual, nobody to send: why | Pass, both texts: "Hippo 01 has 2 adults more than the room kept for them, but none to spare" and "No habitat has more adults than the room kept for them" |
| Manual, a setting changed after the plan | Pass: "Out of date · Its settings have changed"; Plan again thins out again |
| Manual, the moves | Pass: 4 of 4 gemsbok |
| Auto: at once, nothing to look over | Pass |
| Auto, an animal of the species still on the move | Pass: it waited about 90 s, and the card named the animal |
| **Auto: the next run's date** | Pass: unchanged from the press to the end, on the species' card, in All species and in the save |
| Auto, nobody to spare | It moved nobody, which is right. The card didn't say why: fault 1 |
| Auto, Stop | Pass: ended at 10 of 15 wildebeest; the species stayed on Auto with its next date |
| Auto: no animal moved within its year (compared by GUID) | Pass |

3.1. Switching Auto on for the test started each species' own run, as it should:

| Species | Auto's own run | Thin out now |
|---|---|---|
| Gemsbok | 4 of 4 | 4 of 4 (Manual, Room kept for adults on Strict); nobody (Auto, Core) |
| Black wildebeest | 10 of 21 (Stop) | 10 of 15 (Auto, Core, Stop) |

3.2. Two of the four gemsbok sent away on Manual had been moved by Auto earlier in the year. That is the rule: the year's hold binds Auto only.

## 4. Facts

4.1. **Pressed while an animal of the species is on the move, Thin out now begins by itself when the keepers are done,** a minute or more later.

4.2. Claude's own floating window goes back to the top right of the game at each start (S38b, 4.5).

## 5. For the owner

5.1. Auto is off for every species. The gemsbok and the wildebeest have their settings back: Room kept for adults on Balanced, Run every 3 months.

5.2. The 14 animals of the thin-outs and two of the wildebeest from Auto's own run went to the trade center and stayed there.

## 6. Not checked

| Item | Why |
|---|---|
| Zoo Breeding Master `dbc5dd6` | Made after the session, from the reviews and fault 1. It also keeps the best pair for a 100% young together when a species is thinned out alone, tries a failed press again, and no longer shows a Manual species' thin-out in All species. Tests have all four |
| Frame times | Remote desktop. They need the profiler at the PC |
