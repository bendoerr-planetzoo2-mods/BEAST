# Session S16: can a mod keep a file? (X10)

Status: run 2026-12-03 (S16, two starts). **X10 fails**: retail disables the debug file calls (8.1). The last phase 0 experiment. Spec order 5.6, last step.

## 1. Bottom line

1.1. In October (game 1.0.4) `api.debug.WriteStringToFile` returned false for `/run/`, `/tmp/` and OS paths, and wrote nothing (spec 2.21). The exe names writable mounts no game Lua uses (2.34). X10 tries them. Low odds.

1.2. The mounts in the exe (build 27037565), and where they sit on the owner's PC:

| Mount | Folder |
|---|---|
| `/usr/save/` | `Saved Games\Frontier Developments\Planet Zoo 2` (the exe adds `<steam id>\Config\` and `<steam id>\Saves`) |
| `/usr/data/`, `/usr/data/Config_Local/` | `AppData\Local\Frontier Developments\Planet Zoo 2` (`Config_Local` holds `Game_local.config.xml`) |
| `/usr/data/Config/` | not on disk yet |
| `/usr/docs/`, `/usr/docs/UserMedia/` | `Documents\Frontier Developments\Planet Zoo 2` |
| `/tmp/log/` | unknown (the exe writes `InputLog_….txt` there) |
| `/dbg/data/LuaLogs/` | unknown (probably dev builds only) |
| `/run/` | the install folder (control: failed in October) |

1.3. A test pack, FileTest (`lab/x10`), adds two lab buttons:
- **X10: read files back**:
  - lists six folders with `GetFilesOfType`;
  - reads three files known to exist: its own `Manifest.xml` (`/run/`), the game's `Game_local.config.xml` (`/usr/data/Config_Local/`) and `Save_remote.config.xml` (`/usr/save/<id>/Config/`, once the Steam id is known). These tell a stubbed call from a wrong path;
  - reads each test file back.
- **X10: write test files**: writes `BEAST_X10_<tag>.txt` to 11 places (table 1.2), then reads each back.

1.4. **The Steam id.** No game Lua call we found returns the owner's id (game Lua sees other players' ids, as `nSteamID`). FileTest takes it from `GetGameOwner` if that holds 17 digits, else from the listing of `/usr/save/`. Without it, the two `<id>` paths are skipped and reported as skipped. Reports show the id as `<id>`.

1.5. One start to write and one start to read back, about 5 minutes. The main menu only, no park.

1.6. How the results decide (written before the session):

| Result | Means | Then |
|---|---|---|
| A test file reads back after the restart (`X10 · file …` ok, "FOUND from an earlier start") and is on disk | **X10 passes**: a mod can keep a file | 4.12k becomes the storage plan; pick the mount (local only, or Steam Cloud); profile storage (X11, X18) becomes the fallback |
| Writes return true, but nothing is on disk and nothing reads back after the restart | The mount is memory only | X10 fails |
| Every write returns false, nothing on disk | Retail stubs the write call | X10 fails; the profile stays the only store; 2.21 is closed |
| The known files read (`X10 · known …` ok) | `ReadStringFromFile` works in retail: a new fact | A mod can read plain files: its own shipped data under `/run/`, the game's config files |
| The known files do not read | Both calls are retail stubs | As above |

1.7. **Risk.**
- **Writes.** FileTest writes only its own small `BEAST_X10_*.txt` files, never into `Saves\` (it refuses any path with `/Saves`). One of the paths is `<steam id>\Config\`, which holds `steam_autocloud.vdf`, so Steam Cloud may sync a test file. The agent deletes every test file after the session (5.3).
- **Listings.** The listing with no extension (`list (any) in /usr/save/`) has unknown behaviour. Each button copies the results to the clipboard before its first file call. If the game freezes or closes, paste the clipboard into chat.

## 2. What is installed

| Pack | What it does |
|---|---|
| BEASTLab 0.5.2 | As merged (`main` `028b17b`): results panel, panel buttons, tick |
| FileTest 0.1.0 (`lab/x10`) | The two buttons in 1.3. Writes only its own test files |

2.1. Checked before install:
- **Build:** `tools/build_pack.py` passes: it compiles, uses no bare globals, and its OVL round-trips (`Main.ovl` `c93de1b8fe38`).
- **Offline test:** `lab/tests/test_x10.lua` (44 checks) runs over an in-memory file system. It covers:
  - Setup and the two buttons;
  - a nil listing, a missing file and the skipped id paths;
  - the id taken from a listing, and never shown on the panel or the clipboard;
  - one write per target and none into `Saves`;
  - a file written this start is not a pass, while the same file after a restart is;
  - calls that return the text alone, calls that raise errors, and no `api.debug` at all.
- The other lab tests still pass.

## 3. Before the session (agent; game closed; owner's OK)

| Step | Do | Check |
|---|---|---|
| 3.1 | Owner quits the game; any crash reporter closed | `PlanetZoo2.exe` not running |
| 3.2 | `beast_session_mods.py out PZ2QoL PZ2Guardian` (notes folder): compare with `removed-mods\PZ2QoL-4b1a3b4-profiler-S15` and `PZ2Guardian-1.2.2-S1`, then take both out | sha256 equal |
| 3.3 | Copy `Saves\player` to `C:\Users\Rowl\Projects\Helix\cache\saves-backup\player-S16` | sha256 equal |
| 3.4 | Search the disk for `BEAST_X10*` (5.1) | none found |
| 3.5 | Build and install BEASTLab and FileTest | Build checks pass; `Win64\ovldata\FileTest\Manifest.xml` present |

## 4. In game (owner)

New lines appear at the bottom of the panel. A line already on the panel is updated where it is.

| Step | Do | Wait for |
|---|---|---|
| 4.1 | Launch. On the main menu, wait for the lab panel | the line `X10 · setup` (ok, "FileTest 0.1.0: Setup at … api.debug: ReadStringFromFile yes, WriteStringToFile yes, GetFilesOfType yes"; a "NO" there is a result too) |
| 4.2 | Press **X10: read files back** | a line `X10 · reads` (info, "read #1 at … known files read … test files found 0, from an earlier start 0; Steam id …"), with the `X10 · list …`, `X10 · known …` and `X10 · file …` lines above it |
| 4.3 | Press **X10: write test files** | a line `X10 · writes`: "write #1 at …: N of M written, K read back the same" (ok if any file read back, info if some writes returned true, fail if none did), with the `X10 · write …` lines above it |
| 4.4 | Press **Copy results**, paste into chat | — |
| 4.5 | Quit to the desktop from the main menu. Say whether the game closed cleanly | — |
| 4.6 | Wait while the agent searches the disk (5.1) | the agent's go-ahead |
| 4.7 | Launch again. On the main menu, wait for `X10 · setup`, then press **X10: read files back** | the line `X10 · reads`, "read #1 at …": **ok** if a test file came back ("from an earlier start" 1 or more), info if none |
| 4.8 | Press **Copy results**, paste into chat, then quit to the desktop | — |

## 5. After the session (agent)

5.1. **The disk search** (3.4, 4.6, and after 4.8), read only:

```sh
find "/c/Users/Rowl" "/d/SteamLibrary/steamapps/common/Planet Zoo 2" -iname 'BEAST_X10*' 2>/dev/null
```

5.2. Read the Steam log and the crash folders.

5.3. List every `BEAST_X10_*.txt` found and delete them on the owner's OK. Remove FileTest and BEASTLab, and put PZ2QoL and PZ2Guardian back (`beast_session_mods.py back`, sha256).

## 6. Pass

| Check | Pass |
|---|---|
| Write | `X10 · writes` reports every target: written, refused or skipped |
| Restart | After 4.7, a `X10 · file …` line is ok, "FOUND from an earlier start", and that file is on disk (5.1). X10 passes. Otherwise X10 fails (1.6) |
| Reads | `X10 · known pack manifest` and `X10 · known game config local` report read true or false |
| Quit | Clean (Steam log), no dump |

## 7. Afterwards

Results go here (section 8) and in the spec: 2.21 (the places tried), 2.34, 4.12k, the X10 row, and the read call if it works (1.6). Phase 0 then closes, except X16's BEAST leg, which waits for GeneLens.

## 8. Results

8.1. **Bottom line.** X10 fails. Retail game Lua can't read, write or list files. `ReadStringFromFile` and `WriteStringToFile` return `false, "Disabled in non-debug builds."` for every path, files that exist included. `GetFilesOfType` returns nil. The player profile (X11, X18) stays the only place a mod can keep data. Spec 2.21, 2.34 and 4.12k are updated.

8.2. Session (2026-12-03, owner on the main menu, no park):

| Start | Time | Installed | Quit |
|---|---|---|---|
| 1 | 16:03:29–16:08:09 | BEASTLab 0.5.2 (`Main.ovl` `3095194ddfa9`), FileTest 0.1.0 (`c93de1b8fe38`, `phase0/x10` `2bfc22a`) | Clean: one process in the Steam log, no dump |
| 2 | 16:09:23–16:11:21 | The same lab; FileTest as a local build with the owner's Steam id filled in (`a1a859d32731`, not committed), so the two `<id>` paths ran too | Clean: one process in the Steam log, no dump (8.6) |

The restart read (4.6, 4.7) was replaced by start 2: start 1 already showed that nothing could be written.

8.3. What the calls returned, the same in both starts:

| Call | Paths | Returned |
|---|---|---|
| `ReadStringFromFile` | 3 files that exist: FileTest's `Manifest.xml` (`/run/`), `Game_local.config.xml` (`/usr/data/Config_Local/`), `Save_remote.config.xml` (`/usr/save/<id>/Config/`, start 2) | `false, "Disabled in non-debug builds."` |
| `ReadStringFromFile` | the 11 test paths (1.2) | the same |
| `WriteStringToFile` | the 11 test paths: 10 in start 1, 11 in start 2 | `false, "Disabled in non-debug builds."` |
| `GetFilesOfType` | 6 folders, the `<id>` folder in start 2 | `nil` |

8.4. **No file reached the disk.** A search of `C:\Users\Rowl` and the install folder found no `BEAST_X10*` before the session or after either start.

8.5. **What it means.**
- The message is the same for every mount and path, so retail refuses the call before it resolves the path. October's `false` (2.21) was almost certainly the same refusal, but that is inferred: October's game was 1.0.4, and PZ2QoL's store didn't keep the second return value.
- Reading is off too: a mod can't read plain data files it ships, or the game's config files. A mod's data goes in its Lua or its OVL.
- `api.player.GetGameOwner()` returns 42 on the hub: a local player number, not the Steam id. No game Lua call we found gives the owner's Steam id; game Lua does see other players' ids (`nSteamID` in the globe's player info, `startscreen.shared.startscreenhud.lua`, and in `GuestAPI:GetVIPAvatarData`, `components.ui.guestinfopopup.lua`).
- By 1.6: X10 fails, the profile stays the only store, and 2.21 is closed.

8.6. **A 0-byte dump at launch is normal.** Start 2 made a 0-byte `.dmp` in the crash folder 1 s after launch, and it was gone after the clean quit: the crash handler makes the file at start. Only a dump left after the quit counts.

8.7. **After the session.** No `BEAST_X10*` file on disk. FileTest and BEASTLab removed; PZ2QoL (`4b1a3b4` profiler build) and PZ2Guardian 1.2.2 back, sha256 equal. The profile was saved by the game at 16:09:50 (17,946 bytes; backup `player-S16`, 17,974 bytes).

8.8. **FileTest 0.1.1 (after S16, from the review of PR #13).** In 0.1.0 a write that failed still marked its file "written this start", so a file left from an earlier start would have read as "written this start" instead of the pass. 0.1.1 counts a file as this start's only when a write worked and the file holds that text; `test_x10.lua` covers it (49 checks). Moot for S16: retail refused every write. S16 ran 0.1.0 (`c93de1b8fe38`).
