# Session S19: BEAST's failure paths (phase 1 C1, C3, C5–C7, C11)

Status: written 2026-12-04; run by the agent with computer use (owner: "Start S19"). Results in section 7.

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

(filled in after the run)
