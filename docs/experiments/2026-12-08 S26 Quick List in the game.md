# S26: Quick List in the game, for Trade Center Master (2026-12-08)

Status: run 2026-12-08, 22:09–22:49 UTC, by the agent with computer use, at the owner's word ("Run S26 now"). Paused 22:14–22:19 at the owner's word, the game left open. Four starts on Halcyon Kalahari Cradle #2, each ended by Exit to Main Menu and Quit: clean, no crash files. It checked Trade Center Master's Quick List (`bendoerr/TradeCenterMaster#17`) on BEAST's component hooks (E8, `#71`). It found five defects, fixed them between starts in local builds, and saw each fix work. The fixes are `bendoerr/TradeCenterMaster#18`.

## 1. Bottom line

1.1. **E8 works in the game.** The hook ran on the storage panel's updates; the row showed within 1 s of a selection. `hookStats` was read once, in start 1: 68 calls, 0 errors. It wasn't read in later starts, so no error count covers the whole session (Lilith, Old Man, Kitten).

1.2. **A mod's element does not survive the panel closing.** Seen in start 1: the row, kept and re-appended after the panel opened again, was empty and invisible (469×43, no children). Read in the game's code, not measured: on unmount preact removes an element without its mark from its parent and takes its children apart too (`preact.js:436-457`, build 27123509), which explains it (Old Man, Kitten). Build the element again; `hookcore.js`'s header now says so.

1.3. **Gameface draws no `title` tooltip.** A `title` set on the game's own Send to Trading showed nothing after 3 s of hover. A mod draws its own tooltip.

1.4. **Quick List lists.** A Grey Wolf listed at the game's maximum (Trade Price 4,100, duration 11:59:55); the game's Cancel Trade took it down at once. An infant was skipped by the engine (`juvenile`).

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST main `1be8f09`, BEAST Debug, BEAST Console 0.1.0; Trade Center Master main `3a52bd9` (start 1), then local builds of `fix/quick-list-s26` (starts 2–4) |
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
| a0 | Select A, then B with a lower maximum, then A and click at once; A lists at its rule price, held only to its own limits. The case that would have caught TradeCenterMaster#17's too-cheap price (Lilith, Kitten) | Run in S26d (6): no too-cheap price seen; the stale window was not confirmed open. A real test needs the badge read at the click (a per-click log of `m.price` beside `m.ask`, or BEAST Console) or a control run of `d78ca56`: owner's call |
| a | Not run: a server refusal, the pause, the guards' waits, the hello after each world change, quits on every path, the A-B timing on Storage and Trading, and spec 11.4's items | Trade Center Master release 1 plan, S26 row |
| b | A wrong state: the button keeps "Listed" after the game's Cancel Trade, until another animal is selected, as the run is bound to the key, not to the animal's listed state. Cheap fix: drop a done run when its animal is back in the storage view (Lilith, Old Man, Kitten) | **Fixed in TradeCenterMaster#19; seen working in S26d (6)** |
| c | A gamepad can't reach the copies (not `Focusable`) | Owner's call (Lilith on TradeCenterMaster#17) |
| d | S26c follow-up c (a refresh right after another; the restore on other columns) was not run | The next session with Trade Center Master |
| e | BEAST Console's paste stopped working; long lines had to be typed in pieces | BEAST Console |

## 6. S26d: follow-ups a0 and b (2026-12-08)

6.1. Run 23:32–23:37 UTC at the owner's word ("Just test it now"), one start on Halcyon Kalahari Cradle #2, ended by Exit to Main Menu and Quit: clean, no crash files. Packs: BEAST main `48c6e51`, BEAST Debug, BEAST Console; Trade Center Master main `cac3c97` with the same session defaults (Fixed 1,000,000). The owner's mods out and back (sha256 equal).

| Check | Result |
|---|---|
| a0: Cheetah (6.8 yrs, maximum 10,000), then Grey Wolf (maximum 4,100), then the Cheetah and Quick List at once | The badges read 10,000 and 4,100 in turn. The click came as the panel redrew; within 1 s the game's listed view showed Trade Price **10,000**, 11:59:59: the Cheetah, at its own maximum. The badge at the click wasn't read, so whether the page still held the wolf's limits then isn't shown: #17's build would also list 10,000 had the Cheetah's limits landed first (Old Man, Lilith, Kitten) |
| The listed view | Quick List read "Listing" under Cancel Trade for a moment, then the row hid |
| b: Cancel Trade | The storage view back; the button read **Quick List**, CC 10,000 (TradeCenterMaster#19) |

6.2. b passes. a0: no too-cheap price seen; the stale window was not confirmed open (5, a0). The fix rests on the code: the job sends the unheld price (TradeCenterMaster#17). Follow-up a (the rest of the plan's S26 list) stays open.

## 7. Reviews

All three approved at `e6d03ad`. Their notes are taken here: 1.1's error count scoped to its one reading (Lilith, Old Man, Kitten); 1.2's halves marked seen and read (Old Man, Kitten); follow-up b a wrong state with its fix, and a0 first (Lilith, Old Man, Kitten); `hookcore.js`'s header covers an element rendered with the game's preact (Kitten). S26d (section 6, #73): all three approved at `9ac5a02`; a0 reworded as not confirming the stale window (Old Man, Lilith, Kitten).
