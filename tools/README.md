# Tools

| Tool | Purpose |
|---|---|
| [`build_pack.py`](build_pack.py) | Build a mod from source |
| [`export_game_source.py`](export_game_source.py) | Export the game's scripts, UI and databases to read |
| [`check_game_update.py`](check_game_update.py) | Compare two exports and list the changed files that BEAST depends on |
| [`release_pack.py`](release_pack.py) | Zip built packs for a test build or a release, and write their notes (used by CI) |
| [`check_version_bumps.py`](check_version_bumps.py) | Run the tests at the next patch, minor and major BEAST version (used by CI) |
| [`build-requirements.txt`](build-requirements.txt) | The Python packages `build_pack.py` needs on CI, pinned by hash |

Run from the repo root, with Python 3.11 or newer:

```
python tools/build_pack.py --cobra-tools DIR --src DIR
python tools/export_game_source.py --cobra-tools DIR --game DIR --out DIR
python tools/check_game_update.py --old EXPORT --new EXPORT
python tools/release_pack.py version packs/BEAST
python tools/check_version_bumps.py --lua lua5.3 --node node
```

Exports are Frontier's material, copyrighted and owned by them. Never commit or publish them.

Full usage is at the top of each file.
