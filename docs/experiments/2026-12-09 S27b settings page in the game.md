# S27b: BEAST's settings page in the game, for Trade Center Master (2026-12-09)

Status: run 2026-12-09, about 13:26–13:38 UTC, by the agent with computer use, while the owner was away ("keep building and going"). Two starts on Halcyon Kalahari Cradle #2, Trading & Storage opened from the park. Trade Center Master release 1 plan step B5's check, and S27a's follow-up b (every game input blocked while a page shows, BEAST#76).

## 1. Bottom line

1.1. **The gear opens BEAST's settings page over the mod's page.** BEAST's section (the action pause, 1.5, range 1–10), then PageTest's (a choice, a number, a boolean), each with Copy, a paste box, Paste and Forget.

1.2. **Every control writes, and Lua's value is what shows.** The pause typed as 2 (Enter); Colour blue; Count typed as 12 came back held to 9; Flag On. BEAST's log has each change, and PageTest's own listener heard each.

1.3. **Copy, Forget, Paste.** Copy put `BEAST settings PageTest: colour=blue; count=9; flag=true` on the clipboard ("Copied"); Forget put PageTest back to red, 3, Off ("Forgotten"); pasting the copied text into the box and Paste brought blue, 9, On back ("Pasted") and emptied the box.

1.4. **Kept across a restart.** 4 s after the last change BEAST asked for a profile save; after Exit to Main Menu, a quit and a new start, the log read `settings: saved values read for 2 owners` at the profile load, and the page showed 2, blue, 9, On. Both owners were then forgotten, a save asked for, and the game quit: the owner's profile is back at the defaults (no `_settings` key at the next save).

1.5. **Esc closes the settings page first,** then the mod's page; a third Esc is the game's.

1.6. **S27a follow-up b met: every game input is blocked while a page shows.** Typing digits into the page's boxes worked. F11 with the settings page open did nothing; with no page open it opened the Zoopedia.

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST branch `b5/settings-page` (`4333e26`, on B4's `b4/mod-pages`), BEAST Debug 0.2.1, BEAST Console 0.1.0, PageTest 0.1.0 with three settings, Trade Center Master main `041c2b1` |
| Game | Build 1.0.14.1067620 |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (`beast_session_mods.py`, sha256 equal) |
| Driver | Clicks and keys; the clipboard read directly; BEAST Debug's Copy for the log |

## 3. Results

| # | Check | Result |
|---|---|---|
| 1 | The gear on PageTest's page, the game's settings icon on a dark circle | Shows; opens the settings page (the corner of 1.3 in S27a ate the first click, as before) |
| 2 | Sections and controls | Pass (1.1) |
| 3 | Writes: number (Enter), choice, number past its max, boolean | Pass (1.2) |
| 4 | Copy, Forget, Paste | Pass (1.3) |
| 5 | Kept across a restart | Pass (1.4) |
| 6 | Esc order | Pass (1.5) |
| 7 | Game keys while a page shows | Blocked (1.6) |
| 8 | BEAST's log | 78 entries in the second start, no warnings or errors |
| 9 | Quits | Exit to Main Menu (saved), then Quit Planet Zoo 2, twice. Clean; no crash files |

## 4. Facts

| # | Fact | Grade |
|---|---|---|
| 4.1 | `api.input.CopyToClipboard` from the hub's Lua puts the text on the system clipboard (as BEAST Debug does) | proven |
| 4.2 | A pasted line goes into a Gameface `input` of type text with Ctrl+V; typing digits works with the game's inputs blocked | proven |
| 4.3 | F11 (Zoopedia) reaches the game through `Input.js`, so `onShouldBlockInput` stops it | proven |
| 4.4 | `tData.BEAST._settings` written by SavePlayer is in the profile at the next start's LoadPlayer | proven |

## 5. Follow-ups

| # | Item | Owner of the next step |
|---|---|---|
| a | The settings page's look is plain: chip borders are faint, and BEAST's pause label is a sentence (its help text). Fine for TCM's use; a style pass when the desks are drawn (T8) | Agent, with T8 |
