# S27: Trade Center Master's desks in the game (2026-12-09)

Status: run 2026-12-09, about 15:14–15:38 UTC, by the agent with computer use over the owner's remote desktop session. Two starts on Halcyon Kalahari Cradle #2, Trading & Storage opened from the park. Trade Center Master release 1 plan stage 2's session (S27, plan 5.4), with T9's check (S27d, `bendoerr/TradeCenterMaster#25`) and T10's (`#26`). An earlier try at 14:36 UTC didn't start: the PC's session was locked, and the game stopped at start-up with "No suitable display can be found".

## 1. Bottom line

1.1. **Every desk action works in the game.**
- The Sales Desk listed a Grey Wolf at a Fixed 999,999 CC; the engine held it to the game's maximum, 10,000 CC, and the desk read "1 listed".
- The Trades Desk repriced that listing to 9,950 CC in two phases. The progress read "Taking off", "Waiting", "Listing", then "1 listed", in about 10 s.
- A Stop in a reprice's wait, after the unlist, listed nothing again ("1 off the market"). A Stop during the unlist itself (the engine's `stop()`) wasn't reached: follow-up f.
- Unlist took two listings off ("2 unlisted").

1.2. **The fixes made in review hold, as far as this session could reach them.**
- The row's print and the engine's agree: no `changed` skip in the 9 engine runs. No slot moved in this session, so this is the in-game half of `engine.test.mjs`'s equality, not the stale-slot path, nor results matched by place for an animal found at another slot; those stay covered offline (Old Man, Lilith on #78).
- Confirm stays armed only for the same animals: it read "Confirm: Quick release 1", and ticking a second animal brought back "Quick release 2", disarmed. Armed again, it lapsed after 4 s, and nothing was released.
- Progress counts only finished animals (row 6: "Checking 3 of 50" 3 s in, not 50 of 50).
- Text typed in a desk box survived 17 s with listings on the market.

1.3. **The game's default listing is 6 h (measured).** A reprice at Duration "Game default" showed 05:59:55 on the game's timer. The Trades Desk takes every listing as 12 h (TCM plan deviation 28), so a fresh 6 h listing reads "6h up" and its staleness is too high: 75 for a listing seconds old, where the right clock gives 50. That listing is Stale either way, as its premium alone puts it there; follow-up a changes the score, not this verdict (Lilith on #78).

1.4. **One layout defect:** the Trades Desk's 17 columns are wider than its table, so New price is cut off at the right and "vs Recommended" runs into Asking. Follow-up b.

1.5. **A setting survives a restart.** Undercut by % set to 5 read 5 after a quit and a new start; TCM's Forget then put every value back to its default.

1.6. **No A-B timing.** The session ran over remote desktop, whose frame times don't stand for local play (owner, 2026-12-09). Follow-up c.

## 2. Set-up

| Item | Value |
|---|---|
| Packs | BEAST main `c431da7`, BEAST Debug 0.2.1, BEAST Console 0.1.0, Trade Center Master main `c455754` |
| Game | Build 1.0.14.1067620 |
| Display | The owner's remote desktop session; click frame 1383 × 868 |
| Owner's mods | PZ2QoL `d9e56bf`-profiler and PZ2Guardian 1.2.2 out for the session, back after it (`beast_session_mods.py`, sha256 equal) |
| Driver | Clicks; BEAST Debug's log read page by page on screen (clipboard reading wasn't granted to this session) |
| Owner's UI | Trading and Storage had no sort or filter before and none after; the Market's sort is the refresh's until a restart (TCM plan deviation 16) |

## 3. Results

| # | Check | Result |
|---|---|---|
| 1 | Sales Desk: List 1 at Fixed 999,999 (T9 a) | Pass: "1 listed"; the game's panel showed Trade Price 10,000 and 11:59:47 |
| 2 | Check storage, then the quick tabs' prices (T9 b) | Pass: Quick trade $739.44, $476.70, $3,187.58, Total $4,403.72; Quick release 48, 32, 147 CC, Total 227 CC; the wolf's $3,187.58 and 147 CC match the game's own panel |
| 3 | A quick tab's Confirm lapses (T9 c) | Pass: "Confirm: Quick release 2", back to "Quick release 2" after 4 s |
| 4 | Arm on one, tick a second (T9 d) | Pass: "Confirm: Quick release 1" became "Quick release 2" |
| 5 | Type in Name, listings on the market, 17 s (T9 e) | Pass: "Nab" kept, focus kept |
| 6 | Stop during Check storage (T9 f) | Pass: "Checking 3 of 50" 3 s in; Stop at 20 of 50; "Check storage ended (stopped), 24 verdicts kept". The display redraws at most every 250 ms, and the engine finished the animals in hand before the Stop reached it, so the kept count runs ahead of the last progress read (Old Man on #78) |
| 7 | Trades Desk: only the listings; Asking (T10 a) | Pass: one row, Asking 10,000, as the game's panel. Its button sits after the Sales Desk's. Later, a List 2 from the Sales Desk (the wolf and a Gold Red Deer, Fixed 999,999) read "2 listed", and the Trades Desk showed them at 10,000 and 9,100 |
| 8 | Reprice (T10 b) | Pass: 10,000 → 9,950; "Taking off", "Waiting", "Listing", "1 listed"; the game's panel showed 9,950 and a new 11:59:52 |
| 9 | Stop during a reprice (T10 c) | Pass, for a Stop in the wait after the unlist (not during the unlist itself, follow-up f); "Trades Desk: stopped before listing again", "1 off the market"; the wolf back in storage, nothing listed |
| 10 | Unlist two (T10 d) | Pass: "2 unlisted"; no listing left |
| 11 | Refresh prices over two species (T10 e) | Pass: "Refreshing 1 of 2", "2 of 2", about 40 s; then vs Recommended +183% and +1024%, Confidence High, In line "10 of 10" and "7 of 7"; tooltip "Red Deer: just now · Grey Wolf: just now" |
| 12 | Duration: Game default (T10 f) | The game's default is 6 h (1.3) |
| 13 | Esc and X on each desk; the gear | Pass: Esc closes a desk and leaves the trade centre open; X closes a desk and the settings page; the gear opens BEAST's settings over the Trades Desk |
| 14 | A quit with each desk open | Pass: from each desk, Esc (page), Esc (trade centre), Esc (pause), Quit, saved. Clean, no crash files, both starts |
| 15 | A setting across a restart | Pass (1.5) |
| 16 | BEAST's log | 171 lines, no warnings or errors; every run's start and end logged |
| 17 | A-B timing | Not run (1.6) |
| 18 | What Rehome pays (spec 11.4) | Not run: no rehome-only animal was checked, and a rehome can't be undone |

## 4. Facts

| # | Fact | Grade |
|---|---|---|
| 4.1 | The game's default listing length is 6 h; the longest 12 h (S26a) | proven (measured) |
| 4.2 | The game's maximum listing price isn't 10,000 for every animal: 9,100 CC for a Gold Red Deer. *Corrected after the merge:* this first set 10,000 for a Gold Grey Wolf against it; a 10,000 isn't evidence of an animal's own cap (S28b 3.2) | proven for 9,100 |
| 4.3 | A listing taken off and listed again starts a fresh timer at the new length | proven |
| 4.4 | A listing's timer changes **in place**: after a relist the Trades Desk showed the listing again only at BEAST's next re-read (about 10 s, `REREAD_MS`). This settles the open branch on TradeCenterMaster#26: a fixed 5 s wait would have read the listing taken off as still listed and counted it "off the market"; row 8's "Waiting" is `waitBack` doing the work it was added for (Lilith on #78) | proven (seen once) |
| 4.5 | A page that opens over the trade centre after a restart opens on the settings as kept in the profile | proven |
| 4.6 | Over remote desktop, clicks near the screen's top right (the desks' right panels, the X and the gear) were often lost on the first try, as S27a saw locally; never the game's or the mods' fault | seen |

## 5. Follow-ups

| # | Item | Owner of the next step |
|---|---|---|
| a | The Trades Desk's time up: a listing TCM made should use the length it was listed for (the engine's result carries `hours`); others stay 12 h | Agent, TCM |
| b | The Trades Desk's columns: narrower, so New price shows; the header may wrap | Agent, TCM |
| c | A-B timing (S25 f, TCM plan 6.9) on a local display | Owner's call |
| d | What Rehome pays (spec 11.4): a rehome-only animal, if the owner accepts losing it | Owner's call |
| e | After a relist the listing leaves the Trades Desk for up to 10 s (4.4); the desk could ask the data layer to re-read at a run's end | Agent, later |
| f | A Stop during a reprice's unlist (the engine's `stop()`, a partial unlist relisting nothing) | Agent, next session |

## 6. S27e: follow-up b in the game

6.1. Run 2026-12-09, 15:44:11–15:48:57 UTC (the session marker's stamps: mods out, then mods back after the quit), one start, the same set-up with TradeCenterMaster#27 at `b437127`; clean quit, no crash files, the owner's mods back (sha256 equal).

6.2. **The Trades Desk's 17 column headers show**, New price well inside the table (about 12rem to spare). BEAST Console measured each header cell (`scrollWidth`/`clientWidth`, px): all fit but "vs Recommended" (98/97) and "Colour morph" (80/78), which TradeCenterMaster#27 then widened (8.5rem, 6.5rem); those two widths weren't seen again in the game. Follow-up b is closed by #27; follow-up a is covered by its Node tests, as S27e made no listing.
