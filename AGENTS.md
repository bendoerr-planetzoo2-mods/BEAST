# Agent guide: BEAST

Read this first. Updated: 2026-12-31.

## 1. Bottom line

1.1. BEAST (Bendo's Extension And Script Toolkit) is a Planet Zoo 2 mod that lets several mods share the game's pages and the game code they hook. Spec: `docs/2026-12-01 Initial Spec.md`.

1.2. Sister repos: `bendoerr-planetzoo2-mods/GeneLensMaster` and `bendoerr-planetzoo2-mods/TradeCenterMaster`, mods that load through BEAST.

1.3. Background and proven game facts: the `pz2-modding` skill in `bendoerr/planet-zoo-2-mods` (`.claude/skills/pz2-modding/`), and its Modding Kit (`kit/PZ2ModdingKit/GUIDE.md`).

## 2. Rules

2.1. Never write to the game install or the Saves folder, except installing a mod into `<install>\Win64\ovldata\<Mod>` with the owner's approval, only while the game is closed, after backing up the mods already there.

2.2. Do not commit game files or text extracted from the game (unpacked UI, Lua, localisation). They are Frontier's.

2.3. Pushes and pull requests only with the owner's approval. Commit with the global git identity (Ben Doerr <craftsman@bendoerr.me>); commits are GPG-signed (global `commit.gpgsign`). Never override the identity or skip signing.

2.4. Licence: MIT. Credit sources in `ACKNOWLEDGMENTS.md`. Files copied from the Modding Kit keep its MIT notice.

2.5. Line endings: LF (`.gitattributes`).

2.6. Docs: NATO style. Bottom line first, numbered paragraphs, tables. Grade facts **proven** (seen in game), **offline** (read from game files or tested outside the game) or **guess**.

2.7. Do not change Windows security settings; the owner sets them.

2.8. Commit subjects and PR titles are for readers who have never seen the plans. GitHub makes the PR title the commit subject on `main`, so write both the same way:

| Rule | Detail |
|---|---|
| Say what it does | The subject completes "If applied, this commit will …": imperative, capitalised, no full stop, no scope or prefix |
| Start with a gitmoji | The emoji itself, not its shortcode. Read the [whole list](https://raw.githubusercontent.com/carloscuesta/gitmoji/refs/heads/master/packages/gitmojis/src/gitmojis.json) and choose by intention |
| Plain words | No plan, spec, session or step codes (`S37b`, `B8`, `E5`). Mods by their full names |
| Short | At most 72 characters, not counting the gitmoji but counting the PR number GitHub adds, such as ` (#102)` |
| Body | Usually none: the PR has the detail. If there is one, it says what and why, with no manual line wrapping |
| Attribution | No "Co-Authored-By: Claude" or "Generated with" lines, in commits or PRs |

2.8.1. Example: `✨ Let mods add a button to the zoo's left toolbar (#98)`, not `B7: a button in the zoo's left toolbar (E8 in the zoo)`.

2.9. Names in Lua:

| Where | Names | Example |
|---|---|---|
| BEAST's own code | A prefix for the type, as in the game's Lua: `n` number, `s` string, `b` boolean, `t` table, `fn` function, `o` object | `nDelta`, `sWhere`, `fnAdd` |
| What a mod's author types: the fields BEAST reads, and the variables in examples (README, spec, file headers) | Plain | `budgetMs`, `function(delta, where)` |

2.9.1. Single letters (`i`, `t`), the game's and Lua's own names (`api`, `pcall`) and modules (`Store`) have no prefix. Never rename a field mods already use.

## 3. Environment

| Item | Path |
|---|---|
| Game install | `D:\SteamLibrary\steamapps\common\Planet Zoo 2` |
| Mods folder | `<install>\Win64\ovldata` |
| cobra-tools and its Python | `C:\Users\Rowl\Projects\Helix\cache\tools` (`cobra-tools`, `venv`) |
| Backups of removed mods | `C:\Users\Rowl\Projects\Helix\cache\removed-mods` |
| Game source packs | `C:\Users\Rowl\Projects\Helix\cache\game-source\pz2-game-source-<build>` (and `.tar.gz`) |

3.1. Agents without the game (e.g. on Linux) read a game source pack instead: the game's Lua (decompiled), UI, databases (SQLite), English names and the installed mods, named by Steam build. Its `README.md` says how to read each part. The pack is Frontier's material: private, never in a repo.

## 4. Commands

| Task | Command (Windows, game installed) |
|---|---|
| Make a game source pack (after each game update) | `C:\Users\Rowl\Projects\Helix\cache\tools\venv\Scripts\python.exe tools\export_game_source.py --cobra-tools C:\Users\Rowl\Projects\Helix\cache\tools\cobra-tools --python C:\Users\Rowl\Projects\Helix\cache\tools\venv\Scripts\python.exe --game "D:\SteamLibrary\steamapps\common\Planet Zoo 2" --out C:\Users\Rowl\Projects\Helix\cache\game-source --loc <loc_en.tsv>` |
| Fresh English names for `--loc` | Helix: `sh scripts/extract-loc.sh` (writes `cache/loc_en.tsv`) |
| Build a pack (Lua compile check, round-trip check; `--install "<game>"` only with the owner's OK, game closed) | `C:\Users\Rowl\Projects\Helix\cache\tools\venv\Scripts\python.exe tools\build_pack.py --cobra-tools C:\Users\Rowl\Projects\Helix\cache\tools\cobra-tools --python C:\Users\Rowl\Projects\Helix\cache\tools\venv\Scripts\python.exe --src lab\PageTest --out build` |
| Build BEAST (product pack; also `packs\<Pack>`) | as above, with `--src packs\BEAST` |
| Build a pack with a DLL (`native\*.pas`) | as above, with `--fpc C:\lazarus\fpc\3.2.2\bin\x86_64-win64\fpc.exe` |
| Test BEAST's Lua offline (each `tests\test_*.lua`; shared stand-ins in `tests\standins.lua`) | `C:\Users\Rowl\Projects\Helix\cache\tools\cobra-tools\modules\formats\utils\luadec\lua.exe tests\test_core.lua` |
| Test BEAST's page code (`tests\*.test.mjs`; Node 22+, installed by WinGet, maybe not on PATH) | `node --test "tests/**/*.test.mjs"` (the quoted glob: `tests/` alone fails on Node 24) |
| Check the tests survive the next BEAST versions (patch, minor, major) | `<venv python> tools\check_version_bumps.py --lua <lua.exe> --node node` |
| After a game update: compare BEAST's dependency files (spec 4.19) | `<venv python> tools\check_game_update.py --old <old game source pack> --new <new game source pack>`; exit 1 means re-test BEAST |
| Test the update check | `<venv python> tests\test_check_game_update.py` |
| Test the pack build (bare-global check, DLL step) | `<venv python> tests\test_build_pack.py C:\Users\Rowl\Projects\Helix\cache\tools\cobra-tools\modules\formats\utils\luadec\luac.exe` |
| Test the release packager | `<venv python> tests\test_release_pack.py` |
| Cut a release | 1. Bump `VERSION` in `packs/BEAST/Main/beast.core.lua` and `packs/BEAST/UI/UIGameface/js/beast/beast.js` (a page test checks they agree) in a pull request and merge it. A new major also bumps `needsBEAST` in `packs/BEASTConsole` and `packs/BEASTDebug`; the tests need no edits. Lab packs keep their `needsBEAST`, so after a major the game skips them until each one is bumped. The notes list the commits since the last release; to write them by hand, add `docs/release-notes/vX.Y.Z.md`. 2. Preview: `gh workflow run release.yml -f tag=vX.Y.Z`, then read the run summary. 3. The owner pushes the tag on `main`: `git fetch origin && git tag vX.Y.Z origin/main && git push origin vX.Y.Z` |

4.1. CI (`.github/workflows/ci.yml`) runs on every pull request and push to `main`: every tracked Lua file compiled with `luac5.3 -p`, every `tests/test_*.lua` with Lua 5.3, the page tests on Node 22 and 24, `tests/test_build_pack.py` with `luac5.3`, `tests/test_check_version_bumps.py` with `lua5.3`, `tests/test_check_game_update.py` and `tests/test_release_pack.py`, and every suite again at the next patch, minor and major version (`tools/check_version_bumps.py`). It needs no game files. When those pass, it builds the shipped packs on Windows (`.github/workflows/pack.yml`). For a mod with `native/*.pas` that workflow also installs Free Pascal 3.2.2 and runs the mod's own `tests/test_native.py` on the DLL. A push to `main` publishes them as a pre-release, `v<version>.<yymmddhhmmss>`; the version in the game does not change. A pushed tag `vX.Y.Z` publishes a release with notes (`.github/workflows/release.yml`), but only once CI has passed on the tagged commit; it waits up to 20 minutes for a run still going. Dependabot keeps the action pins current (`.github/dependabot.yml`, 14-day cooldown).
