# Session S19: BEAST's failure paths (phase 1 C1, C3, C5–C7, C11)

Status: run 2026-12-04 by the agent with computer use (owner: "Start S19"). Results in section 7: every failure path passes after fixes; a missing overlay file is fatal (7.2), now never asked for (7.8).

## 1. Bottom line

1.1. S19 forces every failure path phase 1 handles and checks that the game always works and quits clean (plan step 13). Eight starts:

| Start | Installed | Forced | Pass |
|---|---|---|---|
| F | BEAST, BEAST Debug, Gene Lens, FailTest | Seven mods failing seven ways (FailTest, 2.2) | 7.1 lines in the log; Gene Lens's badges on Trading; the loaded-mods line names the skipped and failed mods; a clean quit from a park |
| a | BEAST stage (a) build, Gene Lens | `Core.Setup` throws | One dialog naming (a); the game's own pages; a clean quit from the main menu |
| b | stage (b) build, Gene Lens | BEAST's own overlay is missing | The same, naming (b) |
| c | stage (c) build, Gene Lens | the check page never answers | The same, naming (c) |
| d | stage (d) build, Gene Lens | BEAST's hook on `ViewWrapper.Load` never goes in | The same, naming (d) |
| e1 | stage (e) build 1, Gene Lens | `beast.js` throws as it loads | The same, naming (e); the game's hub page works |
| e2 | stage (e) build 2, Gene Lens | `beast.js` is missing | The same, naming (e) |
| P | BEAST, Gene Lens, PZ2QoL, PZ2Guardian | another mod swaps BEAST's pages (4.5) | One dialog headed `BEAST: another mod swaps a page`; PZ2QoL works; no crash |

1.2. Also checked: the dialog's text in the game's literal key (`[STRING_LITERAL:Value=|…|]`, unseen since S17b) and the quit from the main menu (C1's third path; S18 quit from parks).

1.3. Changes made for S19:
- `FailSafe.Plain` also replaces `{` and `}` (`48671f0`);
- FailTest (`lab/p1/FailTest`, `48671f0`) replaces ThirdTest's two FAIL build copies (plan 9.13), so one start covers every mod-level path (plan 9.21);
- a conflict alone has its own notice (`2cdafb0`), because it doesn't switch every mod off (spec 4.5).

## 2. Builds (agent; scratch copies; repo code unchanged)

2.1. **Base:** BEAST at the commit named in section 7, BEAST Debug, Gene Lens `e9db14d`, FailTest 0.1.0.

2.2. **FailTest's seven mods** (all on the hub page):

| Mod | Fails by | Expected in BEAST's log |
|---|---|---|
| FailNeeds | `needsBEAST = "0.2"` | `skipped mod FailNeeds: needs BEAST 0.2.0 or a newer 0.x; this is BEAST 0.1.0` |
| FailOverlay | its overlay `FailTest/UI/FailMissingUI` doesn't exist | FailOverlay skipped: its overlay failed |
| FailOnPage | `onPage` throws | `onPage (hub) failed: … FailOnPage: a deliberate error in onPage` |
| FailHang | its import never settles (top-level `await`) | FailHang `fail` after 10 s (or a parse error, if Gameface can't parse top-level `await`) |
| FailThrow | its script throws as it loads | FailThrow `fail` with `FailThrow: a deliberate error as the script loads` |
| FailRender | its badge's `render` throws | FailRender `fail` once, then `badge boom switched off after 3 errors` |
| FailAfter | loads after FailHang | FailAfter `loaded` and `loaded after FailHang's import was given up on` |

2.3. **Stage builds:** copy `packs/BEAST` to a scratch folder named `BEAST`, make one change, build from the copy:

| Build | Change in the copy |
|---|---|
| a | `Main/beast.core.lua`: first line of `Core.Setup` is `error("S19: forced stage a")` |
| b | `Main/beast.overlays.lua`: `OWN_NAME = "BEASTGoneUI"`, `OWN_PATH = "BEAST/UI/BEASTGoneUI"` |
| c | `UI/UIGameface/BEAST/check.html` without its script (S17 2.2) |
| d | `Main/beast.core.lua`: the `Dispatcher.Hook` line for `UI2.ViewWrapper` `Load` removed |
| e1 | `UI/UIGameface/js/beast/beast.js`: `throw new Error('S19: beast.js throws as it loads');` as its first statement |
| e2 | `UI/UIGameface/js/beast/beast.js` deleted |

## 3. Before the session (agent; game closed)

3.1. The owner's mods are already out (owner, 2026-12-04: keep them out until this work is done). Profile copy `saves-backup\player-S19` (sha256).

3.2. Install base set for start F. Between starts: check the Steam log and crash folders, then swap only the BEAST folder (and Gene Lens stays).

## 4. In game (agent, computer use)

| # | Start | Do | Wait for |
|---|---|---|---|
| 4.1 | F | Launch; Continue on "Modifications Found" | Main menu; bottom left, above `Build`, the loaded-mods line naming the skipped and failed mods |
| 4.2 | F | Wait 15 s on the main menu, then BEAST Debug's chip, Copy | The button reads `copied N lines`; read the clipboard: 2.2's lines |
| 4.3 | F | Franchise, Halcyon Kalahari Cradle #2, Travel; Trading & Storage, Market | Gene Lens badges on every row; no FailRender badge |
| 4.4 | F | Close Trading; quit from the park | Clean quit |
| 4.5 | a–e2 | Launch; Continue; stay on the main menu | One dialog headed `BEAST: mods are off`, text `BEAST switched its mods off for this run; the game works as without them. (<stage>) <why>. BEAST Debug's log has the details.` |
| 4.6 | a–e2 | OK; open Franchise, then back | The game's own screens work; no second dialog; no JS chip, no badges |
| 4.7 | a–e2 | Quit from the main menu | Clean quit |
| 4.8 | P | Launch with PZ2QoL and PZ2Guardian installed | A dialog headed `BEAST: another mod swaps a page`, text starting `Another mod swaps a page BEAST serves, so BEAST's mods are off on that page:`; PZ2QoL's own hub buttons |
| 4.9 | P | Quit from the main menu | Clean quit |

## 5. After the session (agent)

5.1. Steam log: one process added and removed per start. Crash folders: no new dump.

5.2. Remove BEAST, FailTest and any PZ2QoL/PZ2Guardian copies used in start P; the owner's mods stay out until this work is done, then go back with `beast_session_mods.py back`.

## 6. Pass

All eight starts pass 1.1, every quit is clean, and the dialog's text reads as plain text.

## 7. Results

7.1. **Bottom line** (2026-12-04 12:44–13:14, agent with computer use; base BEAST `2cdafb0`, stage builds from `3c6e1b7`; Gene Lens `e9db14d`, BEAST Debug, BEAST Console). **Every failure path S19 could force works in game, after two fixes.**
- **One crash, from test equipment:** a mod whose overlay file doesn't exist (7.2).
- **One BEAST bug:** the notice was never shown when the stage came early (7.4).
- **Quits:** clean on every start except that crash: 1 from a park, 9 from the main menu (C1's third path).

7.2. **Start F, first launch: crash at start-up** (12:44:49, 10 s in).
- **Dump:** Frontier's deliberate fatal (`0xFDEAD`), with `fResReader_last_create_error: FileDoesNotExist` for `ovldata/failtest/ui/failmissingui.ovl`, FailOverlay's missing overlay. BEAST was waiting in `Overlays.LoadMods`. Copy in `PZ2CrashDumps\2026-12-04_124449_7d342b9d_S19F.dmp`; not submitted.
- **Meaning:** the game stops when asked for an overlay file that doesn't exist, before BEAST can skip the mod (spec 2.79). So BEAST's "a failed overlay is skipped" (4.2, C3) covers overlays that exist but fail; a mistyped overlay path is fatal.
- **Changes:** FailOverlay is dropped (`7854d19`). Stage (b) as built (BEAST's own overlay renamed away) would crash the same way, so it wasn't run.
- **Second "crash":** the owner saw the game fail again, but it never launched: the crash reporter from the first crash was still open, and Steam counted it as the game running.

7.3. **Start F** (FailTest's six mods; quit from a park). **Passes.**

| Mod | Seen |
|---|---|
| FailNeeds | `skipped mod FailNeeds: needs BEAST 0.2.0 or a newer 0.x; this is BEAST 0.1.0`; on the loaded-mods line as `FailNeeds (skipped: …)` |
| FailOnPage | `onPage (hub) failed: …FailOnPage: a deliberate error in onPage`, and on the park page too; BEAST Console's and BEAST Debug's `onPage` still ran |
| FailHang | `js/mods/failtest/hang.js timed out after 10000 ms`: Gameface parses top-level `await`, and the race works |
| FailThrow | `fail: …FailThrow: a deliberate error as the script loads` |
| FailRender | `fail: badge boom: …(call 1)`, then `badge boom switched off after 3 errors`; Gene Lens's badges on every Trading row |
| FailAfter | `loaded after FailHang's import was given up on`; `5 of 7 mods loaded on the hub page` |

The loaded-mods line read: `BEAST 0.1: BEASTConsole 0.1, BEASTDebug 0.1, FailHang 0.1 (failed), FailThrow 0.1 (failed), FailRender 0.1, FailAfter 0.1, GeneLens 0.1, FailNeeds (skipped: needs BEAST 0.2.0 or a newer 0.x; this is BEAST 0.1.0)`.

7.4. **Stage (a), first two launches: no notice. Fixed in `3c6e1b7`.**
- **What the log showed:** the stage fired and the game's hub page was kept. The log (copied to the clipboard by a diagnostic in the build copy) then showed `notice=pending hubReady=true tries=234` at frame 300, with `world=introsequence` and `attempt to index a nil value (local 'worldScript')`.
- **Cause:** the hub page is ready during the intro, whose world has no script, so all 300 tries failed before the main menu existed. The game's "Modifications Found" notice is still the intro's: the main menu's world starts only after Continue. S17's stage (c) worked only because its 180-frame wait came after the intro.
- **Fix:** with no world that can show a dialog, the notice waits instead of counting a try (up to about 10 min). A dialog that throws still counts.

7.5. **Stage starts** (`3c6e1b7` with one change each; quit from the main menu). **All pass.**

| Start | Notice text after `BEAST switched its mods off for this run; the game works as without them.` | The game |
|---|---|---|
| a | `(a) registration threw: .\BEAST\Core.lua:437: S19: forced stage a.` | Game pages, Franchise opens, no chips |
| c | `(c) BEAST's check page didn't answer in 180 frames.` | Game pages |
| d | `(d) BEAST's hook on UI2.ViewWrapper.Load isn't in place (the module is missing its Load, or changed).` | Game pages, no chips |
| e1 | `(e) beast.js on the hub page didn't start within 600 frames of its list.` | BEAST's launcher with the game's scripts; Franchise opens |
| e2 | The same as e1 | The same |

Every notice came once, right after Continue on the game's own notice, headed `BEAST: mods are off`, with plain text: the literal key works in game (first seen here). Each text ends `BEAST Debug's log has the details.`, but in a fail-safe run BEAST Debug is off too (7.7).

7.6. **Start P** (BEAST with PZ2QoL and PZ2Guardian). **Passes.**
- **Notice:** one dialog headed `BEAST: another mod swaps a page`, text `Another mod swaps a page BEAST serves, so BEAST's mods are off on that page: the hub page: view FrontEnd opened coui://UIGameface/PZ2QoLFrontend.html instead of coui://UIGameface/Frontend.html. BEAST Debug's log has the details.`
- **The game:** the hub page was PZ2QoL's, with no BEAST chips. Quit clean.
- **Not covered:** the park page and PZ2Guardian's wrapper weren't visited.

7.7. **Open items after the run, and what became of them:**
- **Mistyped overlay paths are fatal.** Fixed in `662b540`: BEAST asks only for `<Pack>/UI/<Pack>UI` of a loaded pack, and the readme tells mod makers. BEAST still can't see whether the file exists (Lua can't read files, 2.21), so a pack registered with an overlay but built without UI files still crashes.
- **The notice pointed at BEAST Debug**, which is off in a fail-safe run. Fixed in `662b540`: the notice offers **Copy BEAST's log**.
- **Stage (b)** can't be forced safely in game (7.2); its offline tests stand.
- **The loaded-mods line** is dark on the main menu's green globe; readable in a zoom only. Cosmetic; not changed.

7.8. **Check of the fixes** (13:23–13:27; BEAST `662b540`; FailTest with two more mods, FailOddUI (`FailTest/UI/FailOtherUI`) and FailGonePack (`FailGone/UI/FailGoneUI`); Gene Lens, BEAST Debug, BEAST Console, PZ2QoL, PZ2Guardian). **Passes.**
- **No crash at start-up.** The log, copied by the notice's button, reads `skipped mod FailOddUI: overlay "FailTest/UI/FailOtherUI" is not <Pack>/UI/<Pack>UI (FailTest/UI/FailTestUI)…` and `skipped mod FailGonePack: overlay "FailGone/UI/FailGoneUI": no content pack FailGone is loaded…`, then `4 of 4 mod overlays mapped`.
- **The notice:** headed `BEAST: another mod swaps a page`, with buttons **OK** and **Copy BEAST's log**. Copy put the whole log (28 entries) on the clipboard.
- **The park with PZ2Guardian:** the park loaded; PZ2Guardian's "Mods" panel showed beside the pause menu. The quit from the park was clean (13:27:06).
- **Seen in the log:** `Game.GameScript.OnPrepareToShutdown was wrapped over by another mod`, which is PZ2QoL or PZ2Guardian wrapping over BEAST's dispatcher. BEAST leaves it alone (4.10), and the quit was clean.

7.9. **Check of review C's badge comparison** (2026-12-04 14:19–14:24; BEAST `7a6ff02`, Gene Lens, BEAST Console, BEAST Debug; Kalahari Cradle #2, Trading). **Passes.**
- **Gameface lists attributes.** A Gene Lens badge reported `attributes.length` 1 and an `item()` function, with `class=GeneLens_badge tier_great market`. So `sameTree` compares attributes in game; the class, title and style fallback isn't used there.
- **No blink:** the first row (Aadhya) kept its text in 14 checks over about 20 s, which spans at least one 10 s rebuild.
- **Rebuilt badges are kept:** `rowStats()` sampled every second for 25 s read 0 repaints throughout, while Gene Lens's `render` ran 11 times per 10 s window.
- **Quit:** clean from the park (14:24:22; no dump).
