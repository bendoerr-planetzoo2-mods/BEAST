# Agent guide: BEAST

Read this first. Updated: 2026-12-01.

## 1. Bottom line

1.1. BEAST (Bendo's Extension And Script Toolkit) is a Planet Zoo 2 mod that lets several UI mods share one game page. Plan: `docs/PLAN.md`.

1.2. Sister repos: `bendoerr/GeneLens`, `bendoerr/HistoryColorsFix` (mods that load through BEAST).

1.3. Background and proven game facts: the `pz2-modding` skill in `bendoerr/planet-zoo-2-mods` (`.claude/skills/pz2-modding/`), and its Modding Kit (`kit/PZ2ModdingKit/GUIDE.md`).

## 2. Rules

2.1. Never write to the game install or the Saves folder, except installing a mod into `<install>\Win64\ovldata\<Mod>` with the owner's approval, only while the game is closed, after backing up the mods already there.

2.2. Do not commit game files or text extracted from the game (unpacked UI, Lua, localisation). They are Frontier's.

2.3. Pushes and pull requests only with the owner's approval. Commit with the global git identity (Ben Doerr <craftsman@bendoerr.me>); commits are GPG-signed (global `commit.gpgsign`). Never override the identity or skip signing.

2.4. Licence: MIT. Credit sources in `ACKNOWLEDGMENTS.md`. Files copied from the Modding Kit keep its MIT notice.

2.5. Line endings: LF (`.gitattributes`).

2.6. Docs: NATO style. Bottom line first, numbered paragraphs, tables. Grade facts **proven** (seen in game), **offline** (read from game files or tested outside the game) or **guess**.

2.7. Do not change Windows security settings; the owner sets them.

## 3. Environment

| Item | Path |
|---|---|
| Game install | `D:\SteamLibrary\steamapps\common\Planet Zoo 2` |
| Mods folder | `<install>\Win64\ovldata` |
| cobra-tools and its Python | `C:\Users\Rowl\Projects\Helix\cache\tools` (`cobra-tools`, `venv`) |
| Backups of removed mods | `C:\Users\Rowl\Projects\Helix\cache\removed-mods` |
