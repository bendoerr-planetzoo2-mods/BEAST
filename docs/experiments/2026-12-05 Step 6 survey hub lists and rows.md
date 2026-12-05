# Phase 2 step 6: survey of the hub lists and rows (BEAST Console)

Status: **run 2026-12-05** (ended 15:31 UTC) by the agent with computer use (owner: "Go next"). Game 1.0.13.1063945, Steam build 27037565. BEAST `0a6a866` was installed, left over from S20's rerun; the survey needs no new build (plan step 6). Results in section 3. Step 5's design follows from them (section 4; plan deviation 9.8).

## 1. Bottom line

1.1. Step 6 checks what step 5 (the data layer) and step 7 (row placement) assume about the game's hub lists. Three of the assumptions are wrong:

| # | Question (plan step 6) | Answer | For step 5 |
|---|---|---|---|
| A1 | Do Market and Storage rows carry `id`? | **Yes, but it is the row's slot, not the animal.** `id` is the slot number as text ("0", "1", …), and the row's context is `…/list/animal_<slot>`. After a sort, slot "0" holds another animal. The row schema has no other id | Key rows by their values, not by `id` |
| A2 | Does the children listener fire on sort, filter, page and refresh? | **Yes, on every one, but never as one event.** Each change removes every row, then adds every row. The Market's adds come 0.5–1.3 s after its removes; Storage's come in the same frame | A burst of events is one list change |
| A3 | Does it fire when a value changes in place? | **No.** 27 s on Trading with the countdowns running gave no event | The 10 s re-read stays |
| A4 | What happens when a screen opens and closes? (asked here) | Only the shown tab's list has rows. Leaving Trading & Storage empties it; opening it, or switching tab, fills it | A list that stays empty for 3 s means the screen is closed; a Market list is empty for up to 1.27 s in every redraw (Kitten on #32) |
| A5 | Does a page get a signal when it ends? (asked here) | **No.** Handlers for `beforeunload`, `unload`, `pagehide` and `visibilitychange` reported nothing before the quit. The hub page also outlives a trip to the park | Listeners live as long as the page; `stop()` releases them |
| A6 | Where would the named places sit? | Each column is a `MarketAnimalListItem_container` with its column's class (3.6) | Step 7 |

1.2. Checks: one clean quit from the park, no new crash dump, and the profile loaded and saved normally (17,556 → 17,676 bytes; backed up first as `saves-backup\player-step6`). The survey released its two listeners before the quit, so the quit doesn't test listeners held into a quit; S21 and S22 do (2.69).

## 2. Method

2.1. The session:
- **Start:** Franchise, Halcyon Kalahari Cradle #2, then Trading & Storage from the park.
- **Listeners:** BEAST Console attached a children listener to each list (`['hubAnimalsData', 'animalMarketData' | 'animalStorageData', 'list']`). Each event's time, list, kind, count, index, first context and `id` went into the console and into BEAST's log, through `BEAST_Report` as the mod "Survey".
- **Page-end handlers:** handlers on `beforeunload`, `unload`, `pagehide` and `visibilitychange` would report the same way.
- **Trading:** next page, previous page, Refresh List, sort by Maturity, then 27 s idle.
- **Storage:** two sorts, a search for "Wolf", the search cleared, then a sort.
- **Rows:** `getValues` on rows 0–3 before and after a sort; `dump(first().el, 14)` on a Storage row and a Trading row.
- **Screen:** back to the park, then Trading & Storage again.
- **End:** the listeners released (each once, then one again to see the guard's error); quit from the park.

2.2. Raw files are in the notes folder, `2026-12-05_step6_raw`:
- `events_grouped_and_values.txt`: the events grouped by burst, the row values, the release lines;
- `quittrace.txt`: HookTestB's quit trace, with every event line;
- `storage_row_dump.txt` and `trading_row_dump.txt`.

## 3. Results

3.1. **Events, by action** (ms after the listeners were attached):

| Action | Events |
|---|---|
| Attach (Trading shown) | `Complete` once, with the 12 rows; the only `Complete` of the session |
| Next page, previous page, Refresh List, sort (Trading) | `Removed` ×12, then `Added` ×12 after 526, 523, 1,263, 733 ms |
| 27 s idle on Trading, countdowns running | none |
| Storage tab | Market `Removed` ×12 and Storage `Added` ×104 in the same frame |
| Sort, sort back (Storage) | `Removed` ×104, then `Added` ×104 within 4 ms |
| Search "Wolf", then cleared (Storage) | `Removed` ×104, `Added` ×7; `Removed` ×7, `Added` ×7; `Removed` ×7, `Added` ×104 |
| Trading tab | Storage `Removed` ×104; Market `Added` ×12 after 1,266 ms |
| Back to the park | Market `Removed` ×12 |
| Trading & Storage again | Market `Added` ×12 |

Each `Removed` and `Added` carries one context and the index −1. Removes go from the highest slot down; adds go from `animal_0` up. Storage listed 104 rows while its header showed 194 of 250; the header's count is the storage space used, not the rows.

3.2. **Rows.** A row's values, read with `getValues` (an object keyed by field), are the game's text tokens:
- species `[Animal_Cheetah]`;
- name `[STRING_LITERAL:Value=|Mablevi|]`;
- age `[AnimalExchange_Animal_Age:Years=(32.764641)]`;
- source `[AnimalExchange_Source_Description:Value=|Halcyon Kalahari Cradle #3|]`;
- numbers for `gender`, `maturity` and `storageTag`, and a boolean `isPregnant`.

This survey read neither `geneticIdentities` nor `colormorphLabel`. PZ2QoL's notes describe both:
- `geneticIdentities/<gene>/genes/gene0`–`gene5` are each gene's strands, six letter pairs a gene, proven filled on Market rows on 2026-10-29;
- `colormorphLabel` is the shown colour morph's name.

Genes are child contexts: `genetics/<size|longevity|fertility|immunity>`, property `value`, a fraction (0.9166666269302368). The Market row's schema (`AnimalMarketAndStorageSchema.js`) lists:
- `id`, `name`, `age`, `species`, `gender`, `maturity`;
- `auctionTimerSeconds`, `auctionSource`, `auctionPrice`, `auctionIsConservationCredits`;
- `ratings`, `appeal`, `numberOfIndividuals`, `colormorphLabel`, `genetics`, `geneticIdentities`.

None of them is an animal id (Kitten on #32). The strands come nearest: siblings share many pairs, and they cost four more reads a row.

3.3. **`id` follows the slot:**

| Slot | Before the sort | After the sort |
|---|---|---|
| "0" | Reticulated Giraffe "6763 Qaqamba 8399", 32.8 years | Cheetah "Mablevi", cub |
| "1" | Masai Giraffe "6963 1V75 9975" | Red Deer "9087 Willemijn 9991" |
| "2" | Masai Giraffe "7578 Elsabe 6666" | Cheetah "Enam" |
| "3" | Masai Giraffe "7983 X 6683" | Black Wildebeest "7773 Bothale 9166" |

3.4. **Page end.** Quitting from the park, the world went to none at 758.24 s and `shutdown` came at 760.83 s. No page-end handler's report reached BEAST's log before HookTestB's quit trace at 761.09 s. The hub page stayed alive and drawn while the park was shown (BEAST Console stayed open there).

3.5. **Releasing.** Two listeners released without error. A second release of the same id throws `Attempting to release an unknown DataStoreListener with ListenerID :5272`: the game's `releaseListener` throws on an unknown id (`DataStore.js`).

3.6. **Row anchors** (the dumps). Both screens use one row component, `MarketAnimalListItem`. Under `.ListItem_fill`, each column is a `.MarketAnimalListItem_container` with its column's class:

| Anchor | Trading | Storage | Note |
|---|---|---|---|
| `.ListItem_labelContainer` | yes | yes | name column: `.ListItem_label` (species), `.ListItem_subLabel` (name); BEAST's box today (`name-end`) |
| `.MarketAnimalListItem_portrait` | yes | yes | the animal's picture, left of the name |
| `.MarketAnimalListItem_newTag` | yes | yes | "New!", hidden (`.hide`) unless new |
| `.MarketAnimalListItem_checkBox` | no | yes | the row's left edge on Storage |
| `.…_container.gender` | yes | yes | |
| `.…_container.maturity` | yes | yes | `.sortedColumn` while sorted by it |
| `.…_container.ratings` | yes | yes | |
| `.…_container.appeal` | yes | yes | |
| `.…_container.geneticStat` | ×4 | no | the four genes, in the column order |
| `.…_container.time` | yes | no | the auction's countdown |
| `.…_container.price` | yes | no | the buy button: a mod's element must never cover it |
| `.…_container.location` | no | yes | |
| `.…_container.storageTag` | no | yes | |

The class names come from `MarketAnimalListItem.js` and `MarketAnimalListItem.css`. Both are now in BEAST.Pages (G11).

## 4. What follows

4.1. For step 5 (plan deviation 9.8):
- **Key:** a row's key comes from its values: species, name, gender, the four gene values, the colour morph (`colormorphLabel`) and where the animal comes from (`auctionSource` on the Market, `source` on Storage). A repeat within one read gets `#2`, `#3`, … in read order. Age is left out, since it changes in place. Known limits (Kitten on #32):
  - true twins swap their ordinals when a sort swaps them, so a mod's mark on one moves to the other. The strands would split most twins, at four more reads a row;
  - a rename in Storage changes the key, so it reads as one animal gone and one new.
- **Trigger:** any burst of events is one list change, and a new epoch starts at once.
  - A list with rows is read once a page frame passes with no event.
  - An empty list counts as closed only after 3 s with no event. The Market's adds came up to 1.27 s after its removes, the maximum of five samples, so 3 s leaves margin (Kitten on #32). Until then the epoch stays open and nothing read before is dropped, so a slow redraw costs a late read, not the rows' keyed state.
- **Release:** the data layer holds its two listeners for the page's life, as the game's own hub components hold theirs until they unmount. It releases them in `stop()`, each once, with the guard.

4.2. For step 7: the place table in 3.6 is the survey D1 asked for. Step 7 names the places (plan 10.1).
