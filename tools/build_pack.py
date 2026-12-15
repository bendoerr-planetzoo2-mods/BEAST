"""Build a Planet Zoo 2 content pack from plain source files.

Usage:
  python tools/build_pack.py --cobra-tools DIR --src DIR
      [--out DIR] [--python FILE] [--install DIR]

Inputs:
  --cobra-tools  cobra-tools folder.
  --src          Mod source folder. Its name is the pack name. Contains:
                   Main/*.lua    Lua modules, with dotted, lower-case names:
                                 mymod.core.lua is require("MyMod.Core").
                                 database.<pack>luadatabase.lua is the entry
                                 point.
                   UI/           Optional. HTML, JS, CSS, SVG, PNG and JSON.
                   Manifest.xml  Holds the pack ID. Created if missing; keep it.
  --out          Output folder. Default: build.
  --python       Python with cobra-tools' requirements. Default: this one.
  --install      Planet Zoo 2 folder. Copies the pack to Win64/ovldata.
                 The game must be closed.

Output:
  - <out>/<pack>/: Manifest.xml, Main.ovl and, with UI files, UI/<pack>UI.ovl.
    Replaces an earlier build.
  - The SHA-256 of each file.

The build stops if a Lua file does not compile or uses a global that is nil in
the game, or if an archive does not extract to its source files.

Ported from tools/pz2_build_pack.py of the Planet Zoo 2 Modding Kit:
  Copyright (c) 2026 Mike's Studios. MIT licence: licenses/PZ2ModdingKit-LICENSE.txt
Changes for BEAST:
  Copyright (c) 2026 Benjamin R. Doerr <craftsman@bendoerr.me>. MIT licence: LICENSE
"""
import argparse
import base64
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
import uuid
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape

UI_EXTENSIONS = {".html", ".js", ".css", ".svg", ".png", ".json"}
ALLOWED_GLOBALS = {"_G", "module"}
MANIFEST = """<ContentPack version="1">
  <Name>{name}</Name>
  <ID>{id}</ID>
  <Version>1</Version>
  <Type>Game</Type>
</ContentPack>
"""


def run(args, cmd_args):
    """Run a cobra-tools command. Exit with its output if it fails."""
    cmd = [args.python, os.path.join(args.cobra_tools, "ovl_tool_cmd.py"), *cmd_args]
    # ovl_tool_cmd.py imports its modules relative to the working directory.
    proc = subprocess.run(cmd, cwd=args.cobra_tools, capture_output=True, text=True)
    if proc.returncode != 0 or "ERROR" in proc.stdout or "ERROR" in proc.stderr:
        sys.stderr.write(proc.stdout[-3000:] + proc.stderr[-3000:])
        raise SystemExit(f"cobra-tools failed: {' '.join(cmd_args)}")


def unsafe_globals(listing):
    """Return the global names in a `luac -l` listing that are nil in the game.

    After module(...), global names resolve in the module's table, not in _G.
    Only _G and module are safe, and only in the main chunk before that call.
    """
    unsafe = set()
    for section in re.split(r"^(?=(?:main|function) <)", listing, flags=re.M):
        is_main = section.startswith("main <")
        before = is_main
        module_fetched = False
        for line in section.splitlines():
            op = re.match(r"\s*\d+\s+\[\d+\]\s+(\w+)", line)
            if not op:
                continue
            name = re.search(r'; _ENV "([A-Za-z_][A-Za-z0-9_]*)"', line)
            if name:
                if not (before and name.group(1) in ALLOWED_GLOBALS):
                    unsafe.add(name.group(1))
                if is_main and before and name.group(1) == "module":
                    module_fetched = True
            elif op.group(1) == "CALL" and module_fetched:
                before = False
                module_fetched = False
    return unsafe


def check_lua(args, main_src):
    """Exit unless every Lua file compiles and uses only safe globals.

    The game ignores a pack that does not compile, without an error message.
    An unsafe global can crash the game at start-up.
    """
    luac = os.path.join(args.cobra_tools, "modules", "formats", "utils", "luadec", "luac.exe")
    if not os.path.isfile(luac):
        raise SystemExit(f"{luac} not found: the Lua compile and bare-global checks can't run")
    names = sorted(n for n in os.listdir(main_src) if n.lower().endswith(".lua"))
    for name in names:
        proc = subprocess.run([luac, "-p", os.path.join(main_src, name)], capture_output=True, text=True)
        if proc.returncode != 0:
            sys.stderr.write(proc.stdout + proc.stderr)
            raise SystemExit(f"Lua does not compile: {name}")
        listing = subprocess.run([luac, "-l", "-p", os.path.join(main_src, name)], capture_output=True, text=True)
        if listing.returncode != 0:
            raise SystemExit(f"luac -l failed on {name}")
        bare = sorted(unsafe_globals(listing.stdout))
        if bare:
            raise SystemExit(f"{name} uses bare globals {', '.join(bare)}: nil in the game after module(...); "
                             f"use local X = global.X (only {', '.join(sorted(ALLOWED_GLOBALS))} may be bare, before module(...))")
    print(f"  Lua: {len(names)} files compile (luac 5.3); only {', '.join(sorted(ALLOWED_GLOBALS))} used as bare globals, before module(...)")


def set_version_flag(ovl_path):
    """Set the header's version flag to the value Planet Zoo 2 requires."""
    with open(ovl_path, "r+b") as f:
        if f.read(4) != b"FRES":
            raise SystemExit(f"{ovl_path} is not an OVL")
        f.seek(4)
        f.write(b"\x01")


def ovl_new(args, src_dir, out_ovl):
    """Pack a folder into an OVL that Planet Zoo 2 can read.

    cobra-tools has no Planet Zoo 2 format. The Planet Coaster 2 format works
    when the version flag is changed.
    """
    run(args, ["new", "-g", "Planet Coaster 2", "-i", src_dir, "-o", out_ovl, "-f"])
    set_version_flag(out_ovl)


def ui_files(ui_root):
    """Yield (relative path, full path) of each UI file, in sorted order."""
    for dirpath, dirnames, names in os.walk(ui_root):
        dirnames.sort()
        for name in sorted(names):
            if os.path.splitext(name)[1].lower() in UI_EXTENSIONS:
                full = os.path.join(dirpath, name)
                yield os.path.relpath(full, ui_root).replace(os.sep, "/"), full


def write_ppuipkg(path, pack, ui_root):
    """Write the UI files to a .ppuipkg, cobra-tools' XML format. Return their count."""
    files = list(ui_files(ui_root))
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(f'<PPUIPKGRoot file_count="{len(files)}" icondata_count="0" game="Planet Coaster 2">\n')
        f.write(f"\t<basic_path>{escape(pack)}/UI</basic_path>\n\t<files>\n")
        for rel, full in files:
            with open(full, "rb") as src:
                data = src.read()
            f.write(f'\t\t<ppuipkgfile file_size="{len(data)}">\n')
            f.write(f"\t\t\t<file_name>{escape(rel)}</file_name>\n")
            f.write(f'\t\t\t<file_content encoding="base64">{base64.b64encode(data).decode("ascii")}</file_content>\n')
            f.write("\t\t</ppuipkgfile>\n")
        f.write("\t</files>\n\t<types />\n</PPUIPKGRoot>\n")
    return len(files)


def read_ppuipkg(path):
    """Return (base path, {file name: bytes}) from a .ppuipkg.

    Accepts base64 content, and decimal bytes from older cobra-tools versions.
    """
    files = {}
    root = ET.parse(path).getroot()
    for item in root.iter("ppuipkgfile"):
        name = item.findtext("file_name")
        content = item.find("file_content")
        text = (content.text or "") if content is not None else ""
        encoding = content.get("encoding") if content is not None else None
        if encoding == "base64":
            data = base64.b64decode("".join(text.split()), validate=True)
        elif encoding in (None, "decimal"):
            data = bytes(int(v) & 0xFF for v in text.split())
        else:
            raise SystemExit(f"unknown file_content encoding {encoding!r} for {name}")
        files[name.replace("\\", "/")] = data
    return root.findtext("basic_path"), files


def verify_main(args, ovl, main_src, tmp):
    """Exit unless Main.ovl extracts to its source files."""
    out = os.path.join(tmp, "verify_main")
    run(args, ["extract", ovl, "-o", out])
    names = sorted(os.listdir(main_src))
    for name in names:
        got = os.path.join(out, name.lower())
        with open(os.path.join(main_src, name), "rb") as a:
            want = a.read()
        if not os.path.exists(got):
            raise SystemExit(f"Main.ovl round trip: {name} missing")
        with open(got, "rb") as b:
            if b.read() != want:
                raise SystemExit(f"Main.ovl round trip mismatch: {name}")
    print(f"  Main.ovl: {len(names)} Lua files verified")


def verify_ui(args, ovl, pack, ui_root, tmp):
    """Exit unless the UI overlay extracts to its source files."""
    out = os.path.join(tmp, "verify_ui")
    run(args, ["extract", ovl, "-o", out])
    pkgs = [f for f in os.listdir(out) if f.endswith(".ppuipkg")]
    if len(pkgs) != 1:
        raise SystemExit(f"expected one .ppuipkg in the UI overlay, found {pkgs}")
    basic_path, got = read_ppuipkg(os.path.join(out, pkgs[0]))
    if basic_path != f"{pack}/UI":
        raise SystemExit(f"UI overlay basic_path is {basic_path!r}, expected {pack}/UI")
    want = list(ui_files(ui_root))
    for rel, full in want:
        with open(full, "rb") as f:
            if got.get(rel) != f.read():
                raise SystemExit(f"UI overlay round trip mismatch: {rel}")
    extra = set(got) - {rel for rel, _ in want}
    if extra:
        raise SystemExit(f"UI overlay holds files not in the source: {sorted(extra)}")
    print(f"  {os.path.basename(ovl)}: {len(want)} UI files verified")


def is_game_running(game):
    """Return True if the game's executable is locked, which means it is running."""
    exe = os.path.join(game, "PlanetZoo2.exe")
    if not os.path.isfile(exe):
        raise SystemExit(f"{exe} not found: --install must name the Planet Zoo 2 folder")
    try:
        open(exe, "r+b").close()
        return False
    except PermissionError:
        return True


def pack_id(manifest):
    """Return the ID in a Manifest.xml, or None if it cannot be read."""
    try:
        return ET.parse(manifest).getroot().findtext("ID")
    except (OSError, ET.ParseError):
        return None


def inside(path, folder):
    """Return True if path is folder or is inside it."""
    path, folder = os.path.normcase(os.path.realpath(path)), os.path.normcase(os.path.realpath(folder))
    return path == folder or path.startswith(folder.rstrip(os.sep) + os.sep)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--cobra-tools", required=True)
    p.add_argument("--src", required=True, help="mod source folder; its name is the pack name")
    p.add_argument("--out", default="build")
    p.add_argument("--python", default=sys.executable)
    p.add_argument("--install", help="Planet Zoo 2 folder; copies the pack to <game>/Win64/ovldata/<Pack>")
    args = p.parse_args()
    args.cobra_tools = os.path.abspath(args.cobra_tools)
    src = os.path.abspath(args.src)
    pack = os.path.basename(src.rstrip("\\/"))
    main_src = os.path.join(src, "Main")
    ui_root = os.path.join(src, "UI")
    if not os.path.isdir(main_src):
        raise SystemExit(f"{main_src} not found")
    entry = f"database.{pack.lower()}luadatabase.lua"
    if entry not in [n.lower() for n in os.listdir(main_src)]:
        print(f"warning: no Main/{entry}; the game will never run this pack's Lua")
    for name in os.listdir(main_src):
        if name != name.lower():
            print(f"warning: {name} is not lower case; game module files are")
    check_lua(args, main_src)

    manifest = os.path.join(src, "Manifest.xml")
    if not os.path.exists(manifest):
        with open(manifest, "w", newline="\n") as f:
            f.write(MANIFEST.format(name=escape(pack), id=uuid.uuid4()))
        print(f"wrote {manifest} (new pack ID; keep this file)")

    dest = os.path.join(os.path.abspath(args.out), pack)
    if inside(src, dest):
        # Example: --out is the parent folder of --src.
        raise SystemExit(f"--out would put the build over its own sources ({dest}); choose another folder")
    if os.path.exists(dest):
        shutil.rmtree(dest)
    os.makedirs(dest)
    shutil.copyfile(manifest, os.path.join(dest, "Manifest.xml"))
    with tempfile.TemporaryDirectory() as tmp:
        main_ovl = os.path.join(dest, "Main.ovl")
        ovl_new(args, main_src, main_ovl)
        ui_ovl = None
        if os.path.isdir(ui_root) and any(True for _ in ui_files(ui_root)):
            os.makedirs(os.path.join(dest, "UI"))
            pkg_dir = os.path.join(tmp, "ui_src")
            os.makedirs(pkg_dir)
            write_ppuipkg(os.path.join(pkg_dir, (pack + "UI").lower() + ".ppuipkg"), pack, ui_root)
            ui_ovl = os.path.join(dest, "UI", pack + "UI.ovl")
            ovl_new(args, pkg_dir, ui_ovl)
        print("built", dest)
        verify_main(args, main_ovl, main_src, tmp)
        if ui_ovl:
            verify_ui(args, ui_ovl, pack, ui_root, tmp)
    for dirpath, _, names in os.walk(dest):
        for name in sorted(names):
            full = os.path.join(dirpath, name)
            print(f"  {sha256(full)}  {os.path.relpath(full, dest)}")

    if args.install:
        if is_game_running(args.install):
            raise SystemExit("Planet Zoo 2 is running; close it and install again")
        target = os.path.join(args.install, "Win64", "ovldata", pack)
        if os.path.exists(target):
            # Replace only an earlier build of this pack, never another mod.
            installed, ours = pack_id(os.path.join(target, "Manifest.xml")), pack_id(manifest)
            if installed is None or installed != ours:
                raise SystemExit(f"{target} holds another pack (ID {installed}, this pack's is {ours});"
                                 " back it up and remove it first")
            shutil.rmtree(target)
        shutil.copytree(dest, target)
        print("installed to", target, "(delete that folder to uninstall)")


if __name__ == "__main__":
    main()
