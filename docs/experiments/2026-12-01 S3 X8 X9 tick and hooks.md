# Session S3: the tick and patch timing (X8), two mods hooking one function (X9)

Status: ready; needs the owner's OK to install. Spec order 5.6, step 2.

## 1. Bottom line

1.1. One install of four packs: the lab (BEASTLab 0.2.1), a BEAST test build with a first cut of BEAST's game-code layer (`lab/x8x9/BEAST`: hooks with a dispatcher, and the tick; not BEAST), and two test mods, AlphaTest and ZuluTest (`lab/x8x9`). PZ2QoL and PZ2Guardian out, as in S1 and S2.

1.2. One start: the main menu, four tabs of Animal Trading & Storage, a park for 30 seconds, Copy results. About 5 minutes of the owner's time.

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

2.1. Checked before install: every pack's Lua compiles and round-trips (`tools/build_pack.py`). `lab/tests/test_x8x9.lua` replays start-up, hub screens and a park with stand-ins: 20 checks, including that the throwing hook is off after 3 errors, that a raw re-wrap after the first frame never runs, and that a game error inside a hooked function still reaches the game. `test_lab.lua` 30, `test_x7.lua` 31 and 32.

2.2. The hooked functions are cheap and called with the same arguments; the game's own code runs as before. No pack writes to saves.

## 3. Before the session (agent; game closed; owner's OK)

As S2 section 3: compare PZ2QoL and PZ2Guardian with the S1 backups, take them out, copy `Saves\player` to `saves-backup\player-S3`, build and install the four packs.

## 4. In game (owner), one start

| Step | Do | Expect |
|---|---|---|
| 4.1 | Launch; on the main menu (the globe), wait 10 seconds | The lab panel |
| 4.2 | Go to Franchise and open Animal Trading & Storage; stay about 10 seconds on each of Trading, Storage, History and Gifts | Nothing unusual |
| 4.3 | Open a park; once it has loaded, wait 30 seconds (paused is fine) | Nothing unusual |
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

To fill in after the session.
