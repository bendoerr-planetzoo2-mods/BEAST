# S27a: mods' own pages in the game, for Trade Center Master (2026-12-09)

Status: run 2026-12-09, 12:48–13:04 UTC, by the agent with computer use, at the owner's word ("Start B4"). One start on Halcyon Kalahari Cradle #2, Trading & Storage opened from the park. Trade Center Master release 1 plan step B4's in-game check (PageTest: Esc, X), and a first look at TradeCenterMaster#22 and #23 in the game.

## 1. Bottom line

1.1. **Esc closes the page only.** With a page open, Esc closed the page and the trade centre stayed open, every time (7 of 7). A second Esc, with no page open, closed the trade centre, as the game does. Esc reaches the game as its Cancel input (`UI_Cancel`), and BEAST's `onShouldBlockInput` listener stops it (BEAST phase 4 plan section 9, row 8).

1.2. **The X closes the page** whenever its click reached the page: 5 of 15 clicks closed it; the other 10 never reached the page (1.3).

1.3. **Some clicks near the screen's top-right corner never reached the game: the agent's own tooling was in the way.** A `mousedown` recorder on the page's document (capture phase) saw no event at all for them. Lost: 10 of 15 clicks on the X (the recorder ran for three of them and saw nothing); 2 of 2 on the page header at x 1440 of 1568, while clicks on the header further left and on the body at the same x all arrived; 1 of 3 on empty trade-centre space there with no page open; the BEAST Console and BEAST Debug chips and BEAST Debug's Copy, about one click in two (earlier sessions met the last one too). The windows at that point, read after the session (Win32 `EnumWindows`): a topmost layered window of the Claude desktop app (the agent's host) covers the screen's top-right corner, screen pixels 2892–3428 by 20–748, above the game. A click on its drawn parts goes to it. So the losses are the driver's, not the game's or BEAST's; a player's own clicks don't meet that window unless the app shows it.

1.4. **The page round trip works.** A page's `send('ping', …)` reached its Lua `OnEvent`, and Lua's `Send('pong', …)` came back to the page (BEAST log: `PageTest: page One ping One-1 (1 so far); pong sent`).

1.5. **Quick List after TradeCenterMaster#22 and #23.** The row showed on every panel open (more than 20). No "stopped looking" line in BEAST's log. A Grey Wolf, refreshed (1,790 CC, medium confidence), listed with Quick List and was cancelled at once; back in the storage view the button read "Quick List" with 1,790 again.

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST branch `b4/mod-pages` (`6265708`), BEAST Debug 0.2.1, BEAST Console 0.1.0, PageTest 0.1.0 (`lab/p4/PageTest`), Trade Center Master main `1890e6e` |
| Game | Build 1.0.14.1067620 |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (`beast_session_mods.py`, sha256 equal) |
| Driver | Clicks and keys; BEAST Console for the DOM (`elementFromPoint`, event recorders, `copy` to the clipboard); BEAST Debug's Copy for the log |

## 3. Results

| # | Check | Result |
|---|---|---|
| 1 | PT-1 and PT-2 chips in the storage panel's actions open pages One and Two | Pass. The frame showed: the dim layer, the card, the title, the X; the body filled by PageTest |
| 2 | Ping, pong | Pass (1.4) |
| 3 | Esc with a page open | Pass, 7 of 7: the page closed, the trade centre stayed (1.1) |
| 4 | Esc with no page open | The trade centre closed (the game's own back) |
| 5 | The X | Pass when the click arrived: 5 of 15 (1.2, 1.3). Hovering first, or holding the button 0.15 s, made no difference |
| 6 | The X is the topmost element at its centre | `elementFromPoint` at its centre gave the X itself, its card at z-index 55 |
| 7 | One page at a time | Not reachable by hand: the dim layer covers the chips. Node tests only |
| 8 | The page closes with the trade centre | Not reachable by hand: the dim layer covers the trade centre's back. Node tests only (the 250 ms check) |
| 9 | A quit with a page open | Not possible: no way out of the hub without closing the trade centre first (owner, 2026-12-09) |
| 10 | BEAST's log | 71 entries, no warnings or errors; PageTest, TradeCenterMaster, BEAST Debug and BEAST Console loaded on the hub page |
| 11 | Quit | Exit to Main Menu (saved), then Quit Planet Zoo 2. Clean; no crash files |

## 4. Facts

| # | Fact | Grade |
|---|---|---|
| 4.1 | Esc arrives as the Cancel input (`UI_Cancel`) through the game's `Input.js`; a listener on `onShouldBlockInput` that returns true stops it before the trade centre's back hears it | proven |
| 4.2 | A full-screen `position: fixed` layer at z-index 54 and a card at 55, under `<body>`, show over the trade centre opened from a park, and take clicks | proven |
| 4.3 | BEAST Console's window shows above a mod page (z-index over 55) | proven |
| 4.4 | During computer use, a topmost window of the Claude desktop app over the screen's top-right corner takes some clicks meant for the game (1.3); in-game sessions should keep their clicks out of that corner where they can | proven |

## 5. Follow-ups

| # | Item | Owner of the next step |
|---|---|---|
| a | The X by hand: the owner may click it once in S27 to confirm 1.3 by hand | Owner (optional) |
| b | After this session, #76 blocks every game input while a page shows, not only Cancel (Kitten on #76: Quick Buy, rename and Select act on the trade centre's focus behind the card). Met in S27b (`docs/experiments/2026-12-09 S27b settings page in the game.md`, BEAST#77): typing in a page's boxes works, Esc closes it, and F11 does nothing behind it while opening the Zoopedia without a page. The pad's A and `UI_TabNext` are still unmeasured (no pad) | Done; the pad in S27 |
