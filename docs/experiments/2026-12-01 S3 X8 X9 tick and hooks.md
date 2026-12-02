# Session S3: the tick and patch timing (X8), two mods hooking one function (X9)

Status: done 2026-12-01: X8 and X9 passed (section 8). Spec order 5.6, step 2.

## 1. Bottom line

1.1. One install of four packs: the lab (BEASTLab 0.2.1), a BEAST test build with a first cut of BEAST's game-code layer (`lab/x8x9/BEAST`: hooks with a dispatcher, and the tick; not BEAST), and two test mods, AlphaTest and ZuluTest (`lab/x8x9`). PZ2QoL and PZ2Guardian out, as in S1 and S2.

1.2. One start: the main menu, a park, four tabs of Animal Trading & Storage (it opens only from a park), back in the park, Copy results. About 5 minutes of the owner's time.

1.3. Answers:

| Test | Question (spec 5) | How S3 answers it |
|---|---|---|
| X8 (a) | Does the patched `GameScript.OnAdvance` run every frame on the globe, on every hub screen and in a park (2.37)? | The BEAST test build counts its tick per place (world and current screen) against `ModeHelper.Advance`, which the game calls every frame for each screen's mode helper |
| X8 (b) | Does a patch made before a park's first frame run, and one made after it not (2.40)? | A BEAST hook on `HeatMapManager.Advance` from start-up; once the park has run 300 frames, a raw re-wrap of the same function (expected never to run) and a BEAST hook added late to the dispatcher that is already in place (expected to run) |
| X9 | Two mods hook the same function and both tick; one hook throws on every call | AlphaTest and ZuluTest hook `ModeHelper.Advance`; ZuluTest (order -1) runs first and throws; both tick |

## 2. What is installed

| Pack | What it does |
|---|---|
| AlphaTest (order 0) | A before and an after hook on `GameHelpers.ModeHelper.Advance` that count calls; a tick; reports the order and whether ZuluTest's errors were contained |
| BEAST (S3 test build) | Registration (X7); hooks: one dispatcher per hooked function, mods' before hooks by order then name, the game's function outside any `pcall`, after hooks; each hook in its own `pcall`, switched off after 3 errors; the tick on `GameScript.OnAdvance` (its own code in a `pcall`, each mod's tick in its own, timed); the X8 counters. State in one global table (spec 2.46) |
| BEASTLab 0.2.1 | Results panel |
| ZuluTest (order -1) | A before hook on the same function that throws on every call; a tick |

2.1. Checked before install: every pack's Lua compiles and round-trips (`tools/build_pack.py`). `lab/tests/test_x8x9.lua` replays start-up, hub screens and a park with stand-ins: 20 checks, including that the throwing hook is off after 3 errors, that a raw re-wrap after the first frame never runs, and that a game error inside a hooked function still reaches the game. `test_lab.lua` 30, `test_x7.lua` 31 and 32. Since the review of 2026-12-02: 28 checks, adding a tick that throws (called 3 times, then off; the other ticks run on) and the dispatcher re-checks of 8.5.

2.2. The hooked functions are cheap and called with the same arguments; the game's own code runs as before. No pack writes to saves.

## 3. Before the session (agent; game closed; owner's OK)

As S2 section 3: compare PZ2QoL and PZ2Guardian with the S1 backups, take them out, copy `Saves\player` to `saves-backup\player-S3`, build and install the four packs.

## 4. In game (owner), one start

| Step | Do | Expect |
|---|---|---|
| 4.1 | Launch; on the main menu (the globe), wait 10 seconds | The lab panel |
| 4.2 | Open a park; once it has loaded, wait about 10 seconds (paused is fine) | Nothing unusual |
| 4.3 | Open Animal Trading & Storage (only possible from a park); stay about 10 seconds on each of Trading, Storage, History and Gifts; close it and stay in the park another 20 seconds | Nothing unusual |
| 4.4 | Press **Copy results**; paste into chat | "Copied: …" |
| 4.5 | Exit the park, then quit from the menu | Clean exit |

4.6. If anything in the game behaves oddly (a screen that doesn't open, a stuck mode), say which; that would be the hooked `ModeHelper.Advance`.

## 5. What to paste back

5.1. The copied text. 5.2. Anything odd, and whether the quit was clean.

## 6. Pass

| Test | Pass |
|---|---|
| X8 (a) | An `X8 · tick …` line for the globe, each of the four tabs and the park, each with a tick rate near the frame rate and about one `ModeHelper.Advance` per tick |
| X8 (b) | Hook from before the first frame ran; raw re-wrap after it ran 0 times; BEAST hook added late ran |
| X9 | `X9 · hook order` ok (ZuluTest, then AlphaTest); `hooks · off: ZuluTest …` after 3 errors; `X9 · throwing hook contained` ok; `X9 · tick AlphaTest` and `· tick ZuluTest` ok |
| Game | Screens work as normal; clean exit |

## 7. After the session (agent; game closed)

As S2 section 7: remove the four packs, put PZ2QoL and PZ2Guardian back from the S1 backups (sha256), check the Steam log and crash folders, write the results here and in the spec.

## 8. Results

8.1. Bottom line: X8 (a), X8 (b) and X9 passed; the game ran normally and quit cleanly. X8 (c) is not needed.

8.2. Session (2026-12-01, game build 1.0.11.1047140, Steam build 26547737):

| Item | Result |
|---|---|
| Installed | From `phase0/x8x9` `ac70906`: BEASTLab 0.2.1, BEAST (S3 test build), AlphaTest, ZuluTest. sha256 (first 12): BEASTLab `Main.ovl` `a3b6e71baf0b`, `UI` `1ec5fc0e0ef1`; BEAST `Main.ovl` `47642041215d`; AlphaTest `Main.ovl` `312f168449c0`; ZuluTest `Main.ovl` `d6b2b9c01724`. PZ2QoL and PZ2Guardian out (equal to the S1 backups) |
| Run (Steam log) | 19:59:12 to 20:05:15: one process added and removed, no crash reporter; no new crash dump |
| Copied text | 43 checks: 36 ok, 0 fail, 7 info, at game time 310.6 s |
| Restored | Four test packs removed; PZ2QoL and PZ2Guardian copied back, sha256 equal |
| Owner's route | Main menu; Franchise slot and zoo select; a park (world `sandbox`); Animal Trading & Storage from the park: Trading, Storage, Release Groups, History, Gifts; back in the park |

8.3. By test:

| Test | Result |
|---|---|
| X8 (a) | **Pass.** Ticks per place (rate; `ModeHelper.Advance` per tick): intro sequence 59/s (0); main menu globe 76/s (1.21); Franchise slot select 80/s (1.24), zoo select 78/s (1.23); loading screen 33/s (0); park `sandbox: Select` 62/s (2.00); hub screens from the park, in world `startscreenglobe`: Market 73/s (1.17), Storage 81/s (1.26), Release Groups 82/s (1.27), History 85/s (1.29), Gifts 82/s (1.27). The per-tick figures on the menu and hub screens, and the rates, read high (8.4 b); the tick on every frame in every place is the result |
| X8 (b) | **Pass.** The hook on `HeatMapManager.Advance` installed at manager load (54.2 s) ran 4,705 times, once per park frame. After 300 park frames (72.6 s): the raw re-wrap ran **0** times; the BEAST hook added late to the existing dispatcher ran **4,405** times (every park frame after it) |
| X9 | **Pass.** First call ran ZuluTest (order -1), then AlphaTest (order 0). ZuluTest's hook threw 3 times and was switched off at 28.4 s; AlphaTest's before and after hooks ran 20,988 times each; both ticks ran 18,254 times, slowest 0.28 and 0.22 ms, no errors. Registration as X7: 2 mods, 4 hooks, 2 ticks |

8.4. Findings:
- a. The tick runs everywhere, including the intro and the loading screen (spec 2.49).
- b. Mode helpers don't advance exactly once per tick: none on the intro and loading screen, 2 in a park (2.49). The menu and hub figures (1.2 to 1.3 per tick) are an artefact of the labelling (review of 2026-12-02): the test build's place label used the modes seen since the last tick, so a tick with no mode advance went to an unreported place, and every tick counted in a named place had at least one advance; a named place could not show under 1.0. A tick that entered a place added a tick but no seconds, so the rates read high too, and the mean frame time is the same number inverted, so it confirms nothing. The totals point the other way: AlphaTest's hook on `ModeHelper.Advance` ran 20,988 times in 18,254 ticks; less the park's 2 a tick, about 0.85 a tick elsewhere (rough: the intro and loading screen count 0). The place also switched about 15 times a second, re-reporting each time (the high "x" counts). BEAST itself will take the place from the current world (2.50), not mode helpers.
- c. Animal Trading & Storage opened from a park runs as the hub world (`startscreenglobe`) with its `Hub*` modes; `HeatMapManager.Advance` ran on park frames only, so the park doesn't advance meanwhile (2.50).
- d. The BEAST test pack (listed before the lab) loaded and used the lab's store before the lab's Lua started, and the store's file ran once (2.48 proven; 2.46 not seen this start).
- e. Hook costs stayed small: AlphaTest's two hooks on a per-frame function ran 21,000 times each; the mods' ticks took at most 0.28 ms.

8.5. Changed after the session, from the review of 2026-12-02 (the test build only; S3 ran `ac70906`; offline tests, not run in game):
- a. BEAST's code inside the game's `require` and `tryrequire` now runs in `pcall`, as the manager-load route already did (4.10, 4.18): an error there would have made the game's `require` raise, and `tryrequire` throw.
- b. A dispatcher is checked on every load of its module, not installed once behind a flag: a new table gets a dispatcher of its own (each keeps the original it wrapped); a dispatcher dropped, with the game's original back, is put back; a function wrapped over by another mod, or replaced on the same table, is reported once (`hooks · left alone`) and never wrapped again, since two mods that re-wrap whatever is on top would wrap each other without end. The X8 (b) raw re-wrap is such a case.
- c. The unused `ModeHelper.SetModes` sweep and its comment are gone.
- d. The tick breaker is tested: a third tick that throws runs 3 times, is switched off and reported, and the other ticks run on.
