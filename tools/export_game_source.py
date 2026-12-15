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

Adapted from the Planet Zoo 2 Modding Kit's tools/pz2_unpack.py
(MIT License, Copyright (c) 2026 Mike's Studios; see licenses/PZ2ModdingKit-LICENSE.txt).
"""
import argparse
import base64
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import xml.etree.ElementTree as ET

LUA_OVLS = {
    "GameMain": ("GameMain", "Main.ovl"),
    "Content0": ("Content0", "Main.ovl"),
}
UI_OVL = ("GameMain", "Content", "UserInterfaceEssentials.ovl")
DATA_OVL = ("Content0", "Main.ovl")
GAME_PACKS = {"gamemain", "content0", "content_localised"}
DECOMPILE_TIMEOUT = 20
STEAM_APP_ID = "3219030"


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
    """Write the files in a .ppuipkg to a folder. Return their count.

    Accepts base64 content, and decimal bytes from older cobra-tools versions.
    """
    count = 0
    name = None
    for _, elem in ET.iterparse(pkg, events=("end",)):
        if elem.tag == "file_name":
            name = elem.text
        elif elem.tag == "file_content":
            text = (elem.text or "").strip()
            if re.fullmatch(r"[-0-9\s]*", text):
                data = bytes(int(x) & 0xFF for x in text.split())
            else:
                data = base64.b64decode(text)
            rel = name.replace("\\", "/").lstrip("/")
            if rel.lower().startswith("uigameface/"):
                rel = rel[len("uigameface/"):]
            dst = os.path.join(out_dir, *rel.split("/"))
            os.makedirs(long_path(os.path.dirname(dst)), exist_ok=True)
            with open(long_path(dst), "wb") as f:
                f.write(data)
            count += 1
            elem.clear()
    return count


def export_lua(args, luadec, out, report):
    """Export and decompile the game's scripts. Add the results to report."""
    for pack, rel in LUA_OVLS.items():
        ovl = os.path.join(args.ovldata, *rel)
        dst = os.path.join(out, "lua", pack)
        print(f"Lua: {pack} ...", flush=True)
        cobra_extract(args, ovl, dst, ".lua")
        bins = sorted(n for n in os.listdir(dst) if n.endswith(".lua.bin"))
        clean, partial, failed = 0, [], []
        for i, name in enumerate(bins, 1):
            if i % 200 == 0:
                print(f"  decompiled {i}/{len(bins)}", flush=True)
            src = decompile(luadec, os.path.join(dst, name))
            if src is None:
                failed.append(name)
                continue
            with open(os.path.join(dst, name[:-4]), "wb") as f:
                f.write(src)
            if b"DECOMPILER ERROR" in src:
                partial.append(name[:-4])
            else:
                clean += 1
        report["lua"][pack] = {"scripts": len(bins), "clean": clean, "partial": partial, "failed": failed}


def export_ui(args, out, tmp, report):
    """Export the game's UI source. Add the file count to report."""
    print("UI: extracting the UI package (a minute) ...", flush=True)
    ovl = os.path.join(args.ovldata, *UI_OVL)
    dump = os.path.join(tmp, "ui")
    cobra_extract(args, ovl, dump, ".ppuipkg")
    total = 0
    for name in sorted(os.listdir(dump)):
        if name.endswith(".ppuipkg"):
            total += unpack_ppuipkg(os.path.join(dump, name), os.path.join(out, "ui"))
    report["ui"] = {"files": total}


def export_data(args, out, report):
    """Export the game's databases. Add their names to report."""
    print("Data: game databases ...", flush=True)
    dst = os.path.join(out, "data")
    cobra_extract(args, os.path.join(args.ovldata, *DATA_OVL), dst, ".fdb")
    report["data"] = {"databases": sorted(n for n in os.listdir(dst) if n.endswith(".fdb"))}


def export_mods(args, out, tmp, report):
    """Export each installed mod. Add its file counts to report."""
    report["mods"] = {}
    for pack in sorted(os.listdir(args.ovldata)):
        src = os.path.join(args.ovldata, pack)
        if pack.lower() in GAME_PACKS or not os.path.isdir(src):
            continue
        print(f"Mod: {pack} ...", flush=True)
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
                if name.lower().endswith(".ovl"):
                    dump = os.path.join(tmp, "mods", pack, name)
                    cobra_extract(args, os.path.join(ui_dir, name), dump, ".ppuipkg")
                    for pkg in os.listdir(dump):
                        if pkg.endswith(".ppuipkg"):
                            info["ui"] += unpack_ppuipkg(os.path.join(dump, pkg), os.path.join(dst, "ui"))
        report["mods"][pack] = info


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
    """Return the path, size and SHA-1 of each file, except MANIFEST.json."""
    files = []
    for base, _, names in os.walk(long_path(root)):
        for n in names:
            full = os.path.join(base, n)
            rel = os.path.relpath(full, long_path(root)).replace("\\", "/")
            if rel in ("MANIFEST.json",):
                continue
            h = hashlib.sha1()
            with open(full, "rb") as f:
                for chunk in iter(lambda: f.read(1 << 20), b""):
                    h.update(chunk)
            files.append({"path": rel, "size": os.path.getsize(full), "sha1": h.hexdigest()})
    return sorted(files, key=lambda x: x["path"])


README = """# Planet Zoo 2 game source pack (Steam build {build})

Made {date} by BEAST's `tools/export_game_source.py` from a local install. **Frontier's material: private use only. Never commit or publish it.**

| Folder | What | How to read |
|---|---|---|
| `lua/GameMain`, `lua/Content0` | Game scripts, Lua 5.3. `*.lua` decompiled with luadec; `*.lua.bin` the original bytecode | `*.lua` as text; files with `DECOMPILER ERROR` blocks are still mostly readable. Re-decompile on Linux with luadec (viruscamp/luadec, Lua 5.3 build) or unluac |
| `ui` | The game UI: `Frontend.html` (hub), `HUD.html` (park), `js/project/...` Preact components, `css/` | Text. Gameface (Coherent) runs it; see the pz2-modding skill's `ui-gameface.md` |
| `data` | Game databases (`*.fdb`) | SQLite: `sqlite3 data/animals.fdb .tables` |
| `text/loc_en.tsv` | English names, `key<TAB>text` (if present) | Text |
| `mods/<pack>` | Third-party and own mods installed at export time: `Manifest.xml`, `lua/`, `ui/` | Text |
| `MANIFEST.json` | Build, counts, size and sha1 of every file | Compare two builds' manifests to see what an update changed |

Not included: models, textures, sounds and icons.
"""


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--cobra-tools", required=True, help="cobra-tools checkout (github.com/OpenNaja/cobra-tools)")
    p.add_argument("--game", required=True, help="Planet Zoo 2 install folder (the one with PlanetZoo2.exe)")
    p.add_argument("--out", required=True, help="output folder, outside the game folder")
    p.add_argument("--python", default=sys.executable, help="python with cobra-tools' requirements")
    p.add_argument("--loc", help="English names table to include (Helix scripts/extract-loc.sh makes one)")
    p.add_argument("--force", action="store_true", help="replace an existing pack for the same build")
    p.add_argument("--no-tar", action="store_true", help="skip the .tar.gz")
    args = p.parse_args()

    args.cobra_tools = os.path.abspath(args.cobra_tools)
    args.game = os.path.abspath(args.game)
    args.out = os.path.abspath(args.out)
    args.ovldata = os.path.join(args.game, "Win64", "ovldata")
    if os.path.normcase(args.out).startswith(os.path.normcase(args.game)):
        raise SystemExit("--out must be outside the game folder")
    if not os.path.isdir(args.ovldata):
        raise SystemExit(f"not a Planet Zoo 2 install: {args.ovldata} missing")
    luadec = os.path.join(args.cobra_tools, "modules", "formats", "utils", "luadec", "luadec.exe")
    if not os.path.isfile(luadec):
        raise SystemExit(f"luadec not found at {luadec}")

    build = steam_build(args.game)
    name = f"pz2-game-source-{build}"
    out = os.path.join(args.out, name)
    tmp = os.path.join(args.out, f"_tmp-{build}")
    if os.path.exists(out):
        if not args.force:
            raise SystemExit(f"{out} exists; pass --force to replace it")
        shutil.rmtree(long_path(out))
    shutil.rmtree(long_path(tmp), ignore_errors=True)
    os.makedirs(out)

    report = {"lua": {}}
    export_lua(args, luadec, out, report)
    export_ui(args, out, tmp, report)
    export_data(args, out, report)
    export_mods(args, out, tmp, report)
    if args.loc:
        os.makedirs(os.path.join(out, "text"), exist_ok=True)
        shutil.copy2(args.loc, os.path.join(out, "text", "loc_en.tsv"))
        report["text"] = {"loc_en.tsv": datetime.datetime.fromtimestamp(os.path.getmtime(args.loc)).isoformat(timespec="seconds")}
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

    if not args.no_tar:
        print("Packing ...", flush=True)
        tar_path = os.path.join(args.out, f"{name}.tar.gz")
        with tarfile.open(tar_path, "w:gz") as t:
            t.add(out, arcname=name)
        print(f"pack: {tar_path} ({os.path.getsize(tar_path) // (1 << 20)} MB)")

    lua = ", ".join(f"{k} {v['scripts']} ({v['clean']} clean, {len(v['partial'])} partial, {len(v['failed'])} failed)"
                    for k, v in report["lua"].items())
    print(f"Lua: {lua}")
    print(f"UI: {report['ui']['files']} files; data: {len(report['data']['databases'])} databases; "
          f"mods: {', '.join(report['mods']) or 'none'}")
    print(f"folder: {out} ({manifest['file_count']} files, {manifest['total_bytes'] // (1 << 20)} MB)")


if __name__ == "__main__":
    main()
