# S32: a cold select, a check of 52 animals frame by frame, and the refusal fixes in the game (2026-12-11)

Status: one run, 2026-12-11 01:49–01:55 UTC, by the agent with computer use, on Halcyon Kalahari Cradle #3. Game build 1.0.14.1067620 (Steam 27123509). Nothing was listed, bought or sold.

| Item | Value |
|---|---|
| Packs | BEAST, BEAST Debug and BEAST Console from main `58711fb` (as S31); Trade Center Master main `c83cccc` (TradeCenterMaster#42 check without the settle, #43 "on" fill, #44 State in the game's words); Gene Lens Master and SearchFix stayed installed |
| Screen | As S31: the game seen through its own window capture, driven with full-screen input |
| End | Quit cleanly (save and exit to desktop); no crash dump |

## 1. Bottom line

1.1. **No split between a selection and its values, cold or under load.** The first select after the zoo loaded, and 52 selects in a row during a check at about 11 frames a second, each changed the selected ID, the four flags, the values and the listing limits in one frame. These are the two recordings owed from S31 (BEAST#91; plan deviation 31).

1.2. **A check now takes about 0.65 s an animal:** 52 animals in 33.5 s. S31 measured about 1.25 s with the settle; before that it was about 3 s.

1.3. **The refusal fixes work in the game.** Almira's State reads "Animal is injured"; ticked rows that are also blocked are pink with cream text; an "on" Filters or Reset button is pink with its white icon. No animal in this storage is infected, so "Animal is infected" stays unseen.

1.4. **Found: pregnant and juvenile animals greyed the quick actions for everyone.** With all 72 ticked, Quick trade and Quick release read "20 animals not checked". The check skipped those 20 without asking the game, as a listing does. Fixed in TradeCenterMaster#45: only a listing skips them.

## 2. Results

| # | Check | Result |
|---|---|---|
| 2.1 | Before any select (Storage tab, BEAST Console) | `selectedAnimalIDs`, every action flag and value, and the listing limits all read `null`: no empty state until something is selected |
| 2.2 | The first select of the session, by click (Xiaofan) | One change, at frame 61: `["animal_2"]`, trade, quick trade and quick release allowed, rehome not, $739.44 and 48 CC, listing max 4,100, duration max 12 |
| 2.3 | A second select by click (Maseeh), 3.7 s later | One change, at frame 283, all fields together |
| 2.4 | Heading box ticks all 72 (#40, #41) | 72 ticked; the well fills with each animal's values as its check ends |
| 2.5 | The check, recorded every frame for 60 s | 52 selects from 1.6 s to 33.8 s; each a change from nothing selected (values empty) to the animal with all its fields in one frame. No frame showed a selection with another animal's values. See 3 |
| 2.6 | Two identical animals in a row (animal_70, animal_43: $387.95, 26 CC, max 8,600) | The clear between them showed empty, so both were taken at once and both are right |
| 2.7 | Refused animals in the check | Six were refused list, Quick trade and Quick release but allowed Rehome (State "Rehome only"); Almira (animal_6) refused all four, as in S31 |
| 2.8 | Filters "on" (#43) | Filters open, and Reset with a filter set: pink with the white icon |
| 2.9 | Show: Blocked (#44) | 27 rows: 13 Juvenile, 7 Pregnant, 6 Rehome only, Almira "Animal is injured". All ticked, all readable: pink with cream text. No "Animal is infected" |
| 2.10 | The quick actions with all 72 ticked | List on market 45; Quick trade 65 and Quick release 65 greyed, "20 animals not checked: Check storage, or untick and tick again"; Rehome 26. The 20 are the juveniles and pregnant animals the check skipped (`tcm.engine.lua`, "list and check only"). Fixed in TradeCenterMaster#45 |
| 2.11 | Put back | Filters reset, all unticked, 72 shown |

## 3. Timing of the check

| Measure | Value |
|---|---|
| Animals checked | 52 of 72 (the other 20 skipped, 2.10) |
| First select | 1,626 ms after the recorder started (the tick at about 0.7 s) |
| Last clear | 34,809 ms |
| Per animal | about 0.65 s: a select to the next clear about 0.5 s (the 0.1 s report, the 0.15 s pace and the engine's steps at 11 frames a second); a clear to the next select about 0.1 s, at times 0.4 s |
| Frames during the check | frames 55 to 424 in 33.6 s: about 11 a second |
| Frames after it | frames 424 to 1,887 in 25.2 s: about 58 a second |

3.1. The frame rate falls to about 11 a second while a check runs, as S31 saw. Its cause is not known. Even so, no select split.

## 4. Follow-ups

| # | Item | Proposal |
|---|---|---|
| 4.1 | 2.10 | TradeCenterMaster#45; see it in the game next session: all 72 ticked, both quick buttons with totals |
| 4.2 | 3.1 | The slow frames during a check: measure whether the engine's tick or the game's select costs the time, if it matters to the owner |
| 4.3 | 1.3 | An infected animal in storage: check State when one exists |
