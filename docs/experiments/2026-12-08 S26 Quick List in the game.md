# S26: Quick List in the game, for Trade Center Master (2026-12-08)

Status: run 2026-12-08, 22:09–22:49 UTC, by the agent with computer use, at the owner's word ("Run S26 now"). Paused 22:14–22:19 at the owner's word, the game left open. Four starts on Halcyon Kalahari Cradle #2, each ended by Exit to Main Menu and Quit: clean, no crash files. It checked Trade Center Master's Quick List (`bendoerr/TradeCenterMaster#17`) on BEAST's component hooks (E8, `#71`). It found five defects, fixed them between starts in local builds, and saw each fix work. The fixes are `bendoerr/TradeCenterMaster#18`.

## 1. Bottom line

1.1. **E8 works in the game.** The hook ran on the storage panel's updates; the row showed within 1 s of a selection. `hookStats` was read once, in start 1: 68 calls, 0 errors. It wasn't read in later starts, so no error count covers the whole session (Lilith, Old Man, Kitten).

1.2. **A mod's element does not survive the panel closing.** Seen in start 1: the row, kept and re-appended after the panel opened again, was empty and invisible (469×43, no children). Read in the game's code, not measured: on unmount preact removes an element without its mark from its parent and takes its children apart too (`preact.js:436-457`, build 27123509), which explains it (Old Man, Kitten). Build the element again; `hookcore.js`'s header now says so.

1.3. **Gameface draws no `title` tooltip.** A `title` set on the game's own Send to Trading showed nothing after 3 s of hover. A mod draws its own tooltip.

1.4. **Quick List lists.** A Grey Wolf listed at the game's maximum (Trade Price 4,100, duration 11:59:55); the game's Cancel Trade took it down at once. An infant was skipped by the engine (`juvenile`).

1.5. **S26e ran the rest of the plan's S26 list** (section 7). The pause, the 10 s guard, the hello after each world change, quits on every path and spec 11.4's four items were met. The one item not met is a listing refusal, which no test could provoke. It found three Trade Center Master defects, fixed in TradeCenterMaster#22, and one possible cost: with Trade Center Master installed, the Market's next page was about 10% slower by the medians (two starts a side, the samples overlapping; not yet shown to be an effect, cause not shown).

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST main `7d02943`, BEAST Debug, BEAST Console 0.1.0; Trade Center Master main `ff96e68` (start 1), then local builds of `fix/quick-list-s26` (starts 2–4) |
| Session defaults | Default price Fixed 1,000,000 (the registration's defaults changed in the session build only), so any listing was held to the game's maximum, unlikely to sell before it was taken down |
| Game | Build 1.0.14.1067620 |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (`beast_session_mods.py`, sha256 equal) |
| Driver | Clicks; BEAST Console for the DOM (`dump`, `describe`, `copy` to the clipboard) |

## 3. Results

| Start | Check | Result |
|---|---|---|
| 1 | Row on a selection (Grey Wolf, 7.5 yrs) | Shown within 1 s, in the game's button style, after Send to Trading; badge CC 4,100 (Fixed 1,000,000 held to the wolf's maximum); round Refresh prices with the cycle icon |
| 1 | Width | Only as wide as its text: Quick trade's copy kept `stretch`, where the game's wide button beside a round one is `flex` (Send to Zoo's row) |
| 1 | Dot | Not shown inside the value box |
| 1 | Panel closed and opened again | No row. The row element was in the panel, 469×43 at its place, with no children: preact had taken it apart on unmount (1.2) |
| 1 | `title` on a game button | No tooltip after 3 s (1.3) |
| 1 | Tooltip CSS | `tcm.css` linked and applied (a dot read 0.5rem on a second read; the first read came before styles applied) |
| 2 | Rebuild, width, dot | Row back after each redraw; full width; dot shown. The badge had no price: Quick trade was copied before the game filled its value |
| 2 | Hover and tooltip | The game's hover look; tooltip "Not refreshed", drawn with the game's classes, but centred and cut by the screen's edge |
| 2 | Refresh prices (Grey Wolf) | The panel showed the game's "Connecting…", both buttons greyed; after about 20 s enabled again, the dot yellow, tooltip "Refreshed just now" |
| 2 | Quick List (Grey Wolf) | "Listing", then the game's listed view: Trade Price 4,100, 11:59:55, Cancel Trade (the row hides there, beside no game trade actions). Cancel Trade: back to storage, the row "Listed" with CC 4,100. Tooltip "held to the game's max: held to the game's maximum, 4,100": the page's text repeated the engine's |
| 3 | Value, tooltip place | Copied with its value: CC 10,000 (Cheetah, 6.8 yrs). Tooltip right-aligned, on screen. Dot half cut by the button's round end |
| 3 | Panel closed and opened again | Row rebuilt, with its value |
| 3 | Infant (Cheetah, 0.0 yrs) | The game greyed out Quick trade, Quick Release and Send to Trading; Quick List stayed enabled; a click: "Not listed", tooltip "juvenile" (the engine's skip) |
| 4 | Dot, infant | Dot left of the value, whole; infant: Quick List greyed out with the game's buttons, Refresh prices usable; adult: enabled, CC 10,000 |

Also:
- The game's price limits are there on a plain selection, no trade dialog opened (badges at the maximum: wolf 4,100, cheetah 10,000), as Old Man asked on TradeCenterMaster#17.
- BEAST Console: pasting stopped working after the first line; typing worked in pieces of 8 characters (longer text goes through the clipboard). Typing with the input unfocused sends keys to the game.

## 4. What Trade Center Master does with it (TradeCenterMaster#18)

- Builds the row again when its buttons are gone (1.2).
- Copies Quick trade only once it holds its value; makes the copy `flex`.
- Puts the dot left of the value.
- Draws tooltips from the game's `Tooltip.js` classes, above the hovered button with their right edge on its edge, hidden after 3 s as the game's `TooltipAutoHide`; gives the copies the game's `hover` look.
- Greys out Quick List while the game greys out its own Send to Trading.
- Uses the engine's result detail only.

## 5. Follow-ups

| # | Item | Where |
|---|---|---|
| a0 | Select A, then B with a lower maximum, then A and click at once; A lists at its rule price, held only to its own limits. The case that would have caught TradeCenterMaster#17's too-cheap price (Lilith, Kitten) | Run in S26d (6): no too-cheap price seen; the stale window was not confirmed open. **S26e (7.2), with the click log:** two tries, the badge at the click already the new animal's own limits; the stale window wasn't seen open. The job sends the unheld price anyway (TradeCenterMaster#17) |
| a | Not run: a server refusal, the pause, the guards' waits, the hello after each world change, quits on every path, the A-B timing on Storage and Trading, and spec 11.4's items | **Run in S26e (7):** all met but a listing refusal, which no test could provoke (7.2) |
| b | A wrong state: the button keeps "Listed" after the game's Cancel Trade, until another animal is selected, as the run is bound to the key, not to the animal's listed state. Cheap fix: drop a done run when its animal is back in the storage view (Lilith, Old Man, Kitten) | **Fixed in TradeCenterMaster#19; seen working in S26d (6)** |
| c | A gamepad can't reach the copies (not `Focusable`) | Owner's call (Lilith on TradeCenterMaster#17) |
| d | S26c follow-up c (a refresh right after another; the restore on other columns) was not run | S26e (7.2): a refresh right after another works. The restore on other columns wasn't run: no column was sorted |
| e | BEAST Console's paste stopped working; long lines had to be typed in pieces | BEAST Console. In S26e paste worked all session |
| f | The Market's next page about 10% slower with Trade Center Master by the medians (7.3): a point estimate, not yet a shown effect. Suspected: E8's `options.afterUpdate` wrapper running on every component update | BEAST: a timing start with the wrapper off, or more starts, before E8 is changed; each names its Trade Center Master build. Since 7.3 the storage panel does more on each look: TradeCenterMaster#22 looks every 250 ms, #23 reads the animal's print on each (Old Man on TradeCenterMaster#23); owner's call |
| g | Quick List's row stuck after the game's rename and under its Quick trade confirm; comparables' filter by a listing ID that doesn't exist (7.2) | **Fixed in TradeCenterMaster#22**; to see in the next session with Trade Center Master |
| h | A listing refusal, not yet provoked (7.2). A price can't be refused: the engine holds it to the game's limits. Candidates are state refusals: an animal that left Storage, or that the game's own Send to Trading listed, between the click and the send (Kitten on #74) | The next session with Trade Center Master |
| i | Quick List's run is bound to the row key alone (`quicklist.js:254`, `:324` at TradeCenterMaster `c0e91f5`). Keys change hands (7.2, `animal_39`), so "Refused", which stays by design, passes to the animal that takes a refused animal's key. A label only: the click reads the print and the model again. Lilith reproduced it in TCM's harness. Fix: bind the run to the print as well (Lilith on #74) | **Fixed in TradeCenterMaster#23**: the run belongs to its animal's key and print, and a click redraws first when another animal is at the same key; to see in the next session with Trade Center Master. Still open: a label doesn't follow its own animal to a new key (it reads Quick List there). Matching on the print alone, never on an empty one, would; owner's call (Lilith, Old Man on #75). The print holds the name, so after a rename the first click only redraws, logging "another animal at <key>": the same animal renamed, not a key changing hands (Old Man on #75) |

## 6. S26d: follow-ups a0 and b (2026-12-08)

6.1. Run 23:32–23:37 UTC at the owner's word ("Just test it now"), one start on Halcyon Kalahari Cradle #2, ended by Exit to Main Menu and Quit: clean, no crash files. Packs: BEAST main `ae4de70`, BEAST Debug, BEAST Console; Trade Center Master main `a336e12` with the same session defaults (Fixed 1,000,000). The owner's mods out and back (sha256 equal).

| Check | Result |
|---|---|
| a0: Cheetah (6.8 yrs, maximum 10,000), then Grey Wolf (maximum 4,100), then the Cheetah and Quick List at once | The badges read 10,000 and 4,100 in turn. The click came as the panel redrew; within 1 s the game's listed view showed Trade Price **10,000**, 11:59:59: the Cheetah, at its own maximum. The badge at the click wasn't read, so whether the page still held the wolf's limits then isn't shown: #17's build would also list 10,000 had the Cheetah's limits landed first (Old Man, Lilith, Kitten) |
| The listed view | Quick List read "Listing" under Cancel Trade for a moment, then the row hid |
| b: Cancel Trade | The storage view back; the button read **Quick List**, CC 10,000 (TradeCenterMaster#19) |

6.2. b passes. a0: no too-cheap price seen; the stale window was not confirmed open (5, a0). The fix rests on the code: the job sends the unheld price (TradeCenterMaster#17). Follow-up a (the rest of the plan's S26 list) stays open.

## 7. S26e: the rest of the plan's S26 list (2026-12-09)

7.1. Run 02:03–02:51 UTC on 2026-12-09 at the owner's word ("Run S26 rest"), six starts. Packs: BEAST main `28c6c70`, BEAST Debug, BEAST Console; Trade Center Master main `3cbea27` with the same session defaults (Fixed 1,000,000); FrameWatch 0.1.0 in the timing starts. The owner's mods were out and went back after (sha256 equal); the profile was backed up first (`saves-backup\player-S26e`).

| Start | Packs | What | Quit |
|---|---|---|---|
| 1 | BEAST set, Trade Center Master | 7.2, on Halcyon Kalahari Cradle #2, then #3 | The park's menu |
| A1 | BEAST set, FrameWatch | 7.3 | Exit to Main Menu, then Quit from the main menu, the park kept under it |
| B1 | A1's, Trade Center Master | 7.3 | The same |
| A2 | A1's | 7.3 | The park's menu |
| B2 | B1's | 7.3 | The park's menu |
| C | B1's | The main menu only | The main menu, no park loaded |

"BEAST set": BEAST, BEAST Debug, BEAST Console.

7.2. **Start 1:**

| Item (plan's S26 row, spec 11.4) | Result |
|---|---|
| a0, with the click log | Two tries, both with Quick List clicked straight after the selection, in one batch. Grey Wolf, then the Cheetah: `badge 10000, sent 1000000, limits 1 to 10000`, listed at 10,000. The Cheetah, then the Grey Wolf: `badge 4100, sent 1000000, limits 1 to 4100`, listed at 4,100. No redraw line. Both times the badge already held the new animal's own limits: the stale window wasn't seen open. The log now shows the limits at the click, so this is a positive reading: in this build the window may not be reachable by clicking, and #17's fix (the job sends the unheld price) covers it either way (Old Man on #74). Both listings were cancelled at once |
| A server refusal | **Not met: no listing refusal could be made.** A name the profanity filter blocks is refused at the rename itself, not at the listing: server error code 13 for request type 34, shown by BEAST's banner and log (E7 heard it; the engine ignores it, as its request type isn't 42). The game kept the animal's own name. The engine holds every price to the game's limits, so a price can't be refused either |
| The pause | 1.5 s after each listing: the engine's `pause` step lasted 1.54, 1.54 and 1.52 s before its run ended (`paceMs` 1500) |
| The guards' waits | The game's own Quick trade of one animal, then Quick List on another 6.5 s later: the engine stayed in `wait` until 10.0 s after the Quick trade, then listed. The other animal had taken the traded one's row key (`animal_39`); the engine found it by its print |
| The hello after each world change | Answered when Storage opened after main menu → Franchise → park → Trading & Storage, and after Exit to Main Menu and another zoo's load (`storage` and `online` true). The hub page stayed one page throughout (`BEASTFrontend.html`, its page id unchanged) |
| Quits on every path | Six clean quits (7.1), each path with Trade Center Master installed: the park's menu; the main menu with the park kept; the main menu with no park. No crash dump; the profile loaded every start |
| The Vitality label (11.4) | `size` is the first gene icon: 0.9167 shows as 91%. The game's text calls it Vitality (`animalexchange_statsize`) |
| Frontier Zoo's source and seller (11.4) | Its own listings (the Market's Cash Only filter, set and cleared again): `auctionSource` `[AnimalExchange_Source_Description:Value=\|Frontier Zoo\|]`, `auctionSourcePlayerContext` null, CC false, price in hundredths (16800 shows as 168.00). Players' CC listings carry the same source text, with a seller (`["playerProfiles", "<id>"]`). `isFrontierZoo` (no seller, and the source) holds |
| A listing ID across sightings (11.4) | **None exists.** A Market row's `id` is its place on its page, `"0"` to `"11"` on every page. Grey Wolf: 119 of 120 listings read again 13 minutes later, 80 at the same place. The game's Adopt sends the selected row (`AnimalMarketInfoPanel.js:273`, build 27123509). Trade Center Master's own `market.js:92` (at `3cbea27`) already called row ids screen slots, which the comparables filter contradicted (Lilith on #74) |
| The book across a zoo load (11.4) | Kept: after Exit to Main Menu and Kalahari Cradle #3's load, the Grey Wolf's Refresh prices read "Refreshed 10 min ago" |
| Follow-up d: a refresh right after another | Three Grey Wolf refreshes, 12.8–13.5 s each, the third straight after the second: each completed with 120 listings |
| E8 over a whole start | `hookStats()` at the end of start 1: 930 calls, 277.9 ms in all (0.30 ms a call), 0 errors. That is the cost of the hooks themselves, not of the wrapper on components no hook matches (the Market's), so it says nothing on follow-up f. Trade Center Master `3cbea27`: after TradeCenterMaster#22, Quick List's looks every 250 ms run outside E8 and aren't counted either (Old Man, Kitten on #74) |

Also seen:
- **Defects.** After the rename, Quick List stayed hidden (`display: none`) though the game's buttons were back; another selection brought it back. Under the game's Quick trade confirm, Quick List stayed shown and enabled. In both, the hook didn't run when the game drew "Connecting" or the confirm in place of its buttons, or its buttons back (`onGetActionsContent`, `AnimalStorageInfoPanel.js:281`). Read in Trade Center Master's code with the listing-ID finding: comparables left out a listing whose place on its page equalled the animal's `id`.
- The game's `quickTradePrice` is in hundredths (356305 shows as +3,563.05); `quickReleasePrice` is whole CC (185 shows as +185).
- Refresh prices leaves the Market sorted by Genetic Ratings when no column was sorted before. That is known: the game has no call to clear a sort (`tcm.marketpeek.lua:175-176`). After a restart the Market was back in its own order, no column marked.
- The game's Storage search doesn't filter (the bug SearchFix fixes; SearchFix wasn't installed).
- A click that missed BEAST Console's input sent its keys to the game, which sorted the Market by Species. The restart cleared it.
- BEAST Console's paste worked all session (follow-up e).

7.3. **Timing** (FrameWatch, the longest frame of each action, ms; 5 s between actions; Halcyon Kalahari Cradle #2):

| Start | Packs | Market next page ×5 | Median | Storage selection ×6 |
|---|---|---|---|---|
| A1 | BEAST set, FrameWatch | 297, 259, 306, 307, 317 | 306 | 56, then five under 50 |
| A2 | The same | 276, 317, 319, 274, 374 | 317 | under 50, 52, then four under 50 |
| B1 | Both, and Trade Center Master | 329, 317, 339, 389, 429 | 339 | 74, 63, then four under 50 |
| B2 | The same | 353, 257, 340, 342, 305 | 340 | 92, four under 50, 52 |

- **Next page about 10% slower with Trade Center Master, by the medians**: both B medians are above both A medians (pooled 339.5 against 306.5; A's two starts 3.6% apart, B's 0.3%). It is a point estimate, not yet a shown effect: within a start the frames spread more than the gap (A2 274–374, B2 257–353), and B's fastest frame (257) is under every A frame (Old Man, Kitten on #74). Nothing of Trade Center Master's runs on a Market next page unless Refresh prices is under way (its Market code, `market.js` and `tcm.marketpeek.lua`, is the refresh). Likely cause, not shown: BEAST's `options.afterUpdate` wrapper (`hookcore.js:99-110`), installed only once a mod adds a component hook, runs on every component update of the page, the Market's included. The A starts had no component hook, so no wrapper: A against B compares Trade Center Master's code and the wrapper together, which only a start with the wrapper off separates (follow-up f; Lilith on #74).
- Timed on Trade Center Master `3cbea27`, before TradeCenterMaster#22 added a look every 250 ms while the storage panel is open. That could move the Storage column, not the Market's; the next timing start names its Trade Center Master build.
- **Storage:** the first selection took 74 and 92 ms with Trade Center Master, which builds Quick List's row then, against 56 and under 50 without; later selections are alike.

7.4. **Fixed in TradeCenterMaster#22**: while its row is in the panel, Quick List looks at the panel's actions again every 250 ms; the book keeps no listing ID, and comparables don't use one. Its plan: deviation 25, findings 6.8 and 6.9. Not yet seen in the game.

7.5. **For the owner:**
- For the guard check, the game's own Quick trade sold Angeles (Amazonian Giant Centipede, elderly, fertility 0%) for $397.52. That can't be undone.
- Listed and cancelled at once: the Cheetah (10,000), the Grey Wolf (4,100), a Thomson's Gazelle (8,600).
- The Grey Wolf's name was changed for the refusal check; the server refused it and the game kept its own name.

## 8. Reviews

All three approved at `e6d03ad`. Their notes are taken here: 1.1's error count scoped to its one reading (Lilith, Old Man, Kitten); 1.2's halves marked seen and read (Old Man, Kitten); follow-up b a wrong state with its fix, and a0 first (Lilith, Old Man, Kitten); `hookcore.js`'s header covers an element rendered with the game's preact (Kitten). S26d (section 6, #73): all three approved at `9ac5a02`; a0 reworded as not confirming the stale window (Old Man, Lilith, Kitten). S26e (section 7, #74): all three approved at `bf2d205`; their notes are taken: next page's 10% a point estimate, with the confound of TCM's code and E8's wrapper (Old Man, Kitten, Lilith); Trade Center Master's Market code scoped to Refresh prices, the build timed, what `hookStats()` counts (Old Man, Kitten); a0 read as positive (Old Man); follow-ups h (Kitten) and i (Lilith).
