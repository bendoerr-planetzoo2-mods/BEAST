"""Export Planet Zoo 2's scripts, UI and databases as a "game source pack".

The pack lets people and agents without the game read its source. It is
Frontier's material: keep it private, and never commit or publish it.

Run on Windows: cobra-tools needs the game's Oodle DLL. The game folder is not
changed.

Usage:
  python tools/export_game_source.py --cobra-tools DIR --game DIR --out DIR
      [--python FILE] [--loc FILE] [--force] [--no-tar]

Inputs:
  --cobra-tools  cobra-tools folder.
  --game         Planet Zoo 2 folder.
  --out          Output folder, outside the game folder.
  --python       Python with cobra-tools' requirements. Default: this one.
  --loc          English names table to include.
  --force        Replace an existing pack for the same build.
  --no-tar       Do not create the .tar.gz.

Output:
  <out>/pz2-game-source-<build>/, and the same as a .tar.gz:
    lua/           Game scripts: bytecode (.lua.bin) and decompiled (.lua).
    ui/            Game UI source.
    data/          Game databases (.fdb, SQLite).
    text/          English names, if --loc is given.
    mods/<pack>/   Installed mods: manifest, Lua and UI.
    MANIFEST.json  Build number, and the size and SHA-1 of each file.
    README.md      How to read the pack.

Models, textures, sounds and icons are not exported.

Based on tools/pz2_unpack.py from the Planet Zoo 2 Modding Kit by Mike's Studios.
"""
import argparse
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
from pathlib import Path

from build_pack import read_ppuipkg

LUA_PACKS = ("GameMain", "Content0")
UI_OVL = ("GameMain", "Content", "UserInterfaceEssentials.ovl")
DATA_OVL = ("Content0", "Main.ovl")
GAME_PACKS = {"gamemain", "content0", "content_localised"}
DECOMPILE_TIMEOUT = 20
STEAM_APP_ID = "3219030"

README = """# Planet Zoo 2 game source pack, Steam build {build}

Exported {date} by BEAST's `tools/export_game_source.py`.

**This is Frontier's material. Keep it private. Never commit or publish it.**

| Path | Contents | How to read |
|---|---|---|
| `lua/GameMain`, `lua/Content0` | Game scripts (Lua 5.3): bytecode (`.lua.bin`) and decompiled (`.lua`) | Text. `DECOMPILER ERROR` marks code that luadec could not decompile |
| `ui` | Game UI. `Frontend.html` is the hub, `HUD.html` is the zoo | Text. The Preact components are in `js/project` |
| `data` | Game databases (`.fdb`) | SQLite: `sqlite3 data/animals.fdb .tables` |
| `text/loc_en.tsv` | English names, if exported | Text: `key<TAB>text` |
| `mods/<pack>` | Mods installed at the time: manifest, Lua and UI | As above |
| `MANIFEST.json` | Steam build, and the size and SHA-1 of each file | Compare two manifests to see what an update changed |

Models, textures, sounds and icons are not included.
"""


def long_path(path):
    """Add the \\\\?\\ prefix that Windows needs for paths over 260 characters."""
    path = os.path.abspath(path)

    if os.name == "nt" and not path.startswith("\\\\?\\"):
        return "\\\\?\\" + path

    return path


def cobra_extract(args, ovl, out_dir, file_type=None):
    """Extract an OVL's files, or only those of one type. Exit if it fails."""
    cmd = [args.python, os.path.join(args.cobra_tools, "ovl_tool_cmd.py"), "extract", ovl, "-o", out_dir]
    if file_type:
        cmd += ["--type", file_type]

    # ovl_tool_cmd.py imports its modules relative to the working directory.
    proc = subprocess.run(cmd, cwd=args.cobra_tools, capture_output=True, text=True)

    if proc.returncode != 0:
        sys.stderr.write(proc.stdout[-2000:] + proc.stderr[-2000:])
        raise SystemExit(f"cobra-tools failed on {ovl}")


def decompile(luadec, bin_path):
    """Return a script's decompiled Lua, or None if luadec fails.

    If luadec gives no output, retry with -s, which strips debug information.
    """
    for extra in ([], ["-s"]):
        try:
            proc = subprocess.run([luadec, *extra, bin_path], capture_output=True, timeout=DECOMPILE_TIMEOUT)
        except subprocess.TimeoutExpired:
            return None

        if proc.stdout:
            return proc.stdout

    return None


def unpack_ppuipkg(pkg, out_dir):
    """Write the files in a .ppuipkg to a folder. Return their count."""
    _, files = read_ppuipkg(pkg)

    for name, data in files.items():
        rel = name.lstrip("/")
        if rel.lower().startswith("uigameface/"):
            rel = rel[len("uigameface/"):]

        dst = long_path(os.path.join(out_dir, *rel.split("/")))
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        with open(dst, "wb") as f:
            f.write(data)

    return len(files)


def export_lua(args, luadec, out):
    """Export and decompile the game's scripts. Return each pack's results."""
    results = {}

    for pack in LUA_PACKS:
        print(f"Exporting {pack} scripts", flush=True)

        dst = os.path.join(out, "lua", pack)
        cobra_extract(args, os.path.join(args.ovldata, pack, "Main.ovl"), dst, ".lua")

        bins = sorted(n for n in os.listdir(dst) if n.endswith(".lua.bin"))
        clean, partial, failed = 0, [], []

        for i, name in enumerate(bins, 1):
            if i % 200 == 0:
                print(f"  {i} of {len(bins)} decompiled", flush=True)

            src = decompile(luadec, os.path.join(dst, name))
            if src is None:
                failed.append(name)
                continue

            lua_name = name.removesuffix(".bin")
            with open(os.path.join(dst, lua_name), "wb") as f:
                f.write(src)

            if b"DECOMPILER ERROR" in src:
                partial.append(lua_name)
            else:
                clean += 1

        results[pack] = {"scripts": len(bins), "clean": clean, "partial": partial, "failed": failed}

    return results


def export_ui(args, out, tmp):
    """Export the game's UI source. Return the file count."""
    print("Exporting UI", flush=True)

    ovl = os.path.join(args.ovldata, *UI_OVL)
    dump = os.path.join(tmp, "ui")
    cobra_extract(args, ovl, dump, ".ppuipkg")

    total = 0

    for name in sorted(os.listdir(dump)):
        if name.endswith(".ppuipkg"):
            total += unpack_ppuipkg(os.path.join(dump, name), os.path.join(out, "ui"))

    return {"files": total}


def export_data(args, out):
    """Export the game's databases. Return their names."""
    print("Exporting databases", flush=True)

    dst = os.path.join(out, "data")
    cobra_extract(args, os.path.join(args.ovldata, *DATA_OVL), dst, ".fdb")

    return {"databases": sorted(n for n in os.listdir(dst) if n.endswith(".fdb"))}


def export_mods(args, out, tmp):
    """Export each installed mod. Return each mod's file counts."""
    mods = {}

    for pack in sorted(os.listdir(args.ovldata)):
        src = os.path.join(args.ovldata, pack)
        if pack.lower() in GAME_PACKS or not os.path.isdir(src):
            continue

        print(f"Exporting mod {pack}", flush=True)

        dst = os.path.join(out, "mods", pack)
        os.makedirs(dst, exist_ok=True)
        info = {"lua": 0, "ui": 0}

        manifest = os.path.join(src, "Manifest.xml")
        if os.path.isfile(manifest):
            shutil.copy2(manifest, os.path.join(dst, "Manifest.xml"))

        main = os.path.join(src, "Main.ovl")
        if os.path.isfile(main):
            cobra_extract(args, main, os.path.join(dst, "lua"), ".lua")
            info["lua"] = len(os.listdir(os.path.join(dst, "lua")))

        ui_dir = os.path.join(src, "UI")
        if os.path.isdir(ui_dir):
            for name in sorted(os.listdir(ui_dir)):
                if not name.lower().endswith(".ovl"):
                    continue

                dump = os.path.join(tmp, "mods", pack, name)
                cobra_extract(args, os.path.join(ui_dir, name), dump, ".ppuipkg")

                for pkg in os.listdir(dump):
                    if pkg.endswith(".ppuipkg"):
                        info["ui"] += unpack_ppuipkg(os.path.join(dump, pkg), os.path.join(dst, "ui"))

        mods[pack] = info

    return mods


def steam_build(game):
    """Return the game's Steam build number, or "unknown"."""
    acf = os.path.join(os.path.dirname(os.path.dirname(game)), f"appmanifest_{STEAM_APP_ID}.acf")

    try:
        with open(acf, encoding="utf-8", errors="replace") as f:
            m = re.search(r'"buildid"\s+"(\d+)"', f.read())
        return m.group(1) if m else "unknown"
    except OSError:
        return "unknown"


def git_head(path):
    """Return a checkout's short commit hash, or "unknown"."""
    try:
        return subprocess.run(["git", "-C", path, "rev-parse", "--short", "HEAD"],
                              capture_output=True, text=True).stdout.strip() or "unknown"
    except OSError:
        return "unknown"


def file_list(root):
    """Return the path, size and SHA-1 of each file."""
    root = long_path(root)
    files = []

    for base, _, names in os.walk(root):
        for name in names:
            full = os.path.join(base, name)
            with open(full, "rb") as f:
                sha1 = hashlib.file_digest(f, "sha1").hexdigest()

            rel = os.path.relpath(full, root).replace("\\", "/")
            files.append({"path": rel, "size": os.path.getsize(full), "sha1": sha1})

    return sorted(files, key=lambda file: file["path"])


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--cobra-tools", required=True, help="cobra-tools folder (github.com/OpenNaja/cobra-tools)")
    p.add_argument("--game", required=True, help="Planet Zoo 2 folder, which contains PlanetZoo2.exe")
    p.add_argument("--out", required=True, help="output folder, outside the game folder")
    p.add_argument("--python", default=sys.executable, help="Python with cobra-tools' requirements")
    p.add_argument("--loc", help="English names table to include")
    p.add_argument("--force", action="store_true", help="replace an existing pack for the same build")
    p.add_argument("--no-tar", action="store_true", help="do not create the .tar.gz")
    args = p.parse_args()

    args.cobra_tools = os.path.abspath(args.cobra_tools)
    args.game = os.path.abspath(args.game)
    args.out = os.path.abspath(args.out)
    args.ovldata = os.path.join(args.game, "Win64", "ovldata")

    if Path(args.out).is_relative_to(args.game):
        raise SystemExit("--out must be outside the game folder")

    if not os.path.isdir(args.ovldata):
        raise SystemExit(f"{args.ovldata} not found: --game must name the Planet Zoo 2 folder")

    luadec = os.path.join(args.cobra_tools, "modules", "formats", "utils", "luadec", "luadec.exe")
    if not os.path.isfile(luadec):
        raise SystemExit(f"{luadec} not found: --cobra-tools must name the cobra-tools folder")

    build = steam_build(args.game)
    name = f"pz2-game-source-{build}"
    out = os.path.join(args.out, name)
    tmp = os.path.join(args.out, f"_tmp-{build}")

    if os.path.exists(out):
        if not args.force:
            raise SystemExit(f"{out} exists; use --force to replace it")
        shutil.rmtree(long_path(out))

    shutil.rmtree(long_path(tmp), ignore_errors=True)
    os.makedirs(out)

    report = {
        "lua": export_lua(args, luadec, out),
        "ui": export_ui(args, out, tmp),
        "data": export_data(args, out),
        "mods": export_mods(args, out, tmp),
    }

    if args.loc:
        os.makedirs(os.path.join(out, "text"), exist_ok=True)
        shutil.copy2(args.loc, os.path.join(out, "text", "loc_en.tsv"))

        modified = datetime.datetime.fromtimestamp(os.path.getmtime(args.loc))
        report["text"] = {"loc_en.tsv": modified.isoformat(timespec="seconds")}

    shutil.rmtree(long_path(tmp), ignore_errors=True)

    date = datetime.datetime.now().isoformat(timespec="seconds")
    with open(os.path.join(out, "README.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write(README.format(build=build, date=date))

    files = file_list(out)
    manifest = {
        "steam_app": STEAM_APP_ID,
        "steam_build": build,
        "created": date,
        "cobra_tools": git_head(args.cobra_tools),
        "report": report,
        "file_count": len(files) + 1,
        "total_bytes": sum(x["size"] for x in files),
        "files": files,
    }
    with open(os.path.join(out, "MANIFEST.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=1)

    tar_path = os.path.join(args.out, f"{name}.tar.gz")
    if not args.no_tar:
        print("Creating archive", flush=True)
        with tarfile.open(tar_path, "w:gz") as t:
            t.add(out, arcname=name)

    print(f"\nExported build {build}:")

    for pack, lua in report["lua"].items():
        print(f"  {pack}: {lua['scripts']} scripts "
              f"({lua['clean']} decompiled, {len(lua['partial'])} in part, {len(lua['failed'])} failed)")

    print(f"  UI: {report['ui']['files']} files")
    print(f"  Databases: {len(report['data']['databases'])}")
    print(f"  Mods: {', '.join(report['mods']) or 'none'}")
    print(f"  Folder: {out} ({manifest['file_count']} files, {manifest['total_bytes'] // (1 << 20)} MB)")

    if not args.no_tar:
        print(f"  Archive: {tar_path} ({os.path.getsize(tar_path) // (1 << 20)} MB)")


if __name__ == "__main__":
    main()
