# Session S2: registration, pack order, two overlays, exits (X7, X2, X1, X6)

Status: ready; needs the owner's OK to install. Spec order 5.6, step 1.

## 1. Bottom line

1.1. One install of four packs: the lab (BEASTLab 0.2.0), a BEAST test pack (`lab/x7/BEAST`: only BEAST's registration step, not BEAST), and two test mods, AlphaTest and ZuluTest. PZ2QoL and PZ2Guardian out, as in S1.

1.2. Three starts of the game. Each start: hub, a park, exit to the main menu, Copy results, paste, quit. About 15 minutes of the owner's time.

1.3. Answers:

| Test | Question (spec 5) | How S2 answers it |
|---|---|---|
| X7 | Does registration work as spec 4.1 says? | AlphaTest (listed before BEAST) and ZuluTest (listed after every pack) each put a small table in the game's hook list; the BEAST test pack collects `AddBEASTMod` in its `Setup` hook |
| X2 | In what order do packs' Lua files start; is it stable? | Each test pack reports its start number and list position; three starts |
| X1 | Can two mod overlays be mapped at once? | AlphaTest and ZuluTest each load, map and probe their own overlay, beside the lab's (three mod overlays) |
| X6 | Exit to the menu and quit with mod overlays mapped | Each start exits a park to the menu, then quits; every pack unmaps its overlay at shutdown |

1.4. Free extras: which hook names the game asks a pack's table for, and how often (spec 2.28 in game), and whether a pack can `require` another pack's Lua before that pack has started (spec 4.15; the test packs' "reaches the lab" line).

## 2. What is installed

| Pack | Name sorts | What it does |
|---|---|---|
| AlphaTest | before BEAST | X7 registration table; X1 overlay; X2 start report; X6 unmap |
| BEAST (X7 test build) | where BEAST will | Inserts its table; collects `AddBEASTMod` in `Setup`; records every hook name the game asks its table for (an `__index` that answers nil, so the game calls nothing extra) |
| BEASTLab 0.2.0 | after BEAST | Results panel (S1); now also takes reports queued by packs that start before it |
| ZuluTest | after every pack | Same code as AlphaTest |

2.1. Checked before install: each pack's Lua compiles and round-trips (`tools/build_pack.py`); `lab/tests/test_x7.lua` replays the game's start-up (packs in list order, the hook list, `Init`, `AddDatabaseFunctions`, `AddPlayerMethods`, `Setup`, profile load and saves, shutdown) with stand-ins: 27 checks, and 28 in its "queue" mode; `lab/tests/test_lab.lua`: 30.

2.2. No pack writes to saves. Nothing is sent anywhere; Copy results uses the clipboard only when pressed.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game | `PlanetZoo2.exe` not running |
| 3.2 | Compare `ovldata\PZ2QoL` and `ovldata\PZ2Guardian` with the S1 backups (`removed-mods\PZ2QoL-a2f0f56-S1`, `...\PZ2Guardian-1.2.2-S1`) | sha256 equal (else back them up again first) |
| 3.3 | Delete both folders from `ovldata` | Only the game's own folders left |
| 3.4 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S2` | sha256 equal |
| 3.5 | Build and install the four packs (`tools/build_pack.py --install`, game closed) | Build checks pass; installed sha256 recorded in section 8 |

## 4. In game (owner), three times

| Step | Do | Expect |
|---|---|---|
| 4.1 | Launch; wait for the hub | The lab panel, with X1, X2 and X7 lines |
| 4.2 | Open a park (a small one loads faster); wait for it to load | The panel in the park |
| 4.3 | Exit the park to the main menu | Back in the hub |
| 4.4 | Press **Copy results**; paste into chat, saying which start (1, 2 or 3) | "Copied: …" |
| 4.5 | Quit the game from the menu | The game closes normally |

4.6. If the game crashes or hangs at any point: say when; leave any Frontier crash dialog open (the dump stays) and tell the agent.

4.7. The panel lists more than ten lines; Older and Newer page through them, and Copy results copies them all.

## 5. What to paste back

5.1. Three copied texts, one per start, each marked with its start number.

5.2. Anything odd: a screenshot; whether each quit was clean.

## 6. Pass

| Test | Pass (every start) |
|---|---|
| X7 | `X7 · registration` ok: "2 registered … AlphaTest, ZuluTest"; `X7 · Setup` ok, called with 0 arguments; `X7 · AddBEASTMod AlphaTest` and `… ZuluTest` ok |
| X2 | Start order and list positions the same on all three starts (expected: AlphaTest #1, BEAST #2, ZuluTest #3) |
| X1 | `X1 · overlay AlphaTest` and `X1 · overlay ZuluTest` ok, and `lab · overlay` ok |
| X6 | Three clean quits after an exit to the menu (agent checks the Steam log and crash folders) |

## 7. After the session (agent; game closed)

| Step | Do | Check |
|---|---|---|
| 7.1 | Delete `ovldata\BEASTLab`, `\BEAST`, `\AlphaTest`, `\ZuluTest` | Gone |
| 7.2 | Copy PZ2QoL and PZ2Guardian back from the S1 backups | sha256 equal |
| 7.3 | Check for crash dumps and the Steam log for the three runs | Three clean stops |
| 7.4 | Write the results in section 8; fold proven facts into the spec (2.28, 2.35, 2.44, X-results) | Done |

## 8. Results

To fill in after the session.
