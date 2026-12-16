# Tools

| Tool | Purpose |
|---|---|
| [`build_pack.py`](build_pack.py) | Build a mod from source |
| [`export_game_source.py`](export_game_source.py) | Export the game's scripts, UI and databases to read |
| [`check_game_update.py`](check_game_update.py) | Compare two exports and list the changed files that BEAST depends on |

Run from the repo root, with Python 3.11 or newer:

```
python tools/build_pack.py --cobra-tools DIR --src DIR
python tools/export_game_source.py --cobra-tools DIR --game DIR --out DIR
python tools/check_game_update.py --old EXPORT --new EXPORT
```

The first two need Windows and [cobra-tools](https://github.com/OpenNaja/cobra-tools) with its Python packages.

Exports are Frontier's material. Never commit or publish them.

Full usage is at the top of each file.
