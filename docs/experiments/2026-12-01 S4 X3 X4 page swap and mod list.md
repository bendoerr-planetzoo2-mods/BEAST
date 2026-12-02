# Session S4: the launcher swap (X3) and the mod list on the page (X4)

Status: ready; needs the owner's OK to install. Spec order 5.6, step 3.

## 1. Bottom line

1.1. One install of four packs: the lab (BEASTLab 0.3.0), a BEAST test build that swaps the hub and park pages and loads the mods' page scripts (`lab/x3x4/BEAST`; not BEAST), and two test mods, AlphaTest and ZuluTest, with one page script each (`lab/x3x4`). PZ2QoL and PZ2Guardian out, as before.

1.2. Two starts. Each: the main menu, a park, Copy results, quit. About 6 minutes of the owner's time.

1.3. For the first time the lab doesn't swap a page itself: BEAST swaps the hub and park pages, and the lab's panel is one of the mods BEAST loads onto them. If the panel shows at all, BEAST's page layer works.

1.4. Answers:

| Test | Question (spec 5) | How S4 answers it |
|---|---|---|
| X3 | Does the launcher swap work, and can one page load several mods' scripts with `import()`? | BEAST's hook on `UI2.ViewWrapper.Load` points the hub and park pages at BEAST's launchers (the game's two scripts plus `beast.js`); `beast.js` imports the lab's panel and both test mods' scripts; each test mod's script marks the page |
| X4 | Does the mod list reach the page before it is needed? | BEAST pushes the list from the page's ready callback; `beast.js` also asks for it until it arrives; it reports when and how the list came, on both pages, on both starts |

1.5. Found while building (game code, `common.object.lua`): a subclass copies its parent's functions when it is created. A patch to `ViewWrapper.Load` reaches only page controllers created after it. The hub and park controllers load after mods start (spec 2.45), so BEAST's hook is in place in time; the test build checks and reports it (`X3 · page controllers at boot`). Spec 2.43's "through the class table" is corrected by this.

## 2. What is installed

| Pack | What it does |
|---|---|
| AlphaTest | As in S2 (its own overlay, mapped and probed; X2 start report; unmap at exit), plus a page script, `js/mods/alphatest/mark.js`, registered for the hub and park pages |
| BEAST (S4 test build) | Registration (X7) of mods' page scripts and `onPage` hooks; its own overlay (launchers, check page, `beast.js`), mapped and probed; the hook dispatcher from S3 on `UI2.ViewWrapper.Load`: game launcher to BEAST launcher for `Frontend.html` and `HUD.html` (pages as data), only if its overlay answered (fail-safe, spec 4.18); from the page's ready callback, the mods' `onPage` hooks, then the mod list (pushed, and answered when asked) |
| BEASTLab 0.3.0 | Leaves the hub and park pages to BEAST and registers its panel with BEAST; registers its page events from BEAST's `onPage`. If no panel has shown 45 s into the game, it copies the results to the clipboard every 15 s (auto-copy) |
| ZuluTest | Same code as AlphaTest |

2.1. Checked before install: every pack's Lua compiles and round-trips (`tools/build_pack.py`). `lab/tests/test_x3x4.lua` replays start-up, the controllers loading after mods with the game's copy-on-subclass rule, and both pages opening: 16 checks; in its fail-safe mode (BEAST's overlay never loads) 11 checks: both pages keep the game's launchers and the lab auto-copies. The earlier tests still pass (30, 31, 32, 20). In a browser (`lab/harness/beast.html` over the four packs' merged UI files): `beast.js` gets the list by push and, without a push, by asking; imports the panel and both scripts; both marks land.

2.2. No pack writes to saves.

## 3. Before the session (agent; game closed; owner's OK)

As S2 section 3: compare PZ2QoL and PZ2Guardian with the S1 backups, take them out, copy `Saves\player` to `saves-backup\player-S4`, build and install the four packs.

## 4. In game (owner), two starts

| Step | Do | Expect |
|---|---|---|
| 4.1 | Launch; wait about 10 seconds on the main menu | The game's menu as usual, and the lab panel |
| 4.2 | Open a park; once it has loaded, wait about 10 seconds | The park's HUD as usual, and the lab panel |
| 4.3 | Press **Copy results**; paste into chat, saying which start (1 or 2) | "Copied: …" |
| 4.4 | Exit the park, then quit from the menu | Clean exit |

4.5. If no panel shows on the menu: stay there 60 seconds, then paste into chat anyway (the lab copies its results to the clipboard every 15 seconds when no panel has shown). Say that the panel was missing, and whether the menu itself looked normal.

4.6. If a game screen looks wrong (missing buttons, a blank menu or HUD), take a screenshot: that would be BEAST's page.

## 5. What to paste back

5.1. Two copied texts, marked with the start number. 5.2. Anything odd; whether each quit was clean.

## 6. Pass

| Test | Pass (both starts) |
|---|---|
| X3 | `X3 · swap hub` and `· swap park` ok; `X3 · marks (hub)` and `· marks (park)` ok with AlphaTest and ZuluTest; the panel shows (it is a BEAST-loaded script); `X3 · page controllers at boot` ok |
| X4 | `X4 · list received (hub)` and `· (park)` ok, with how (push or ask) and how many milliseconds after `beast.js` started |
| Game | Menu and park HUD work as normal; clean exits |

## 7. After the session (agent; game closed)

As S2 section 7: remove the four packs, put PZ2QoL and PZ2Guardian back from the S1 backups (sha256), check the Steam log and crash folders, write the results here and in the spec (including 2.43's correction).

## 8. Results

To fill in after the session.
