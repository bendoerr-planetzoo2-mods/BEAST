"""Build a Planet Zoo 2 content pack from plain source files.

Usage:
  python tools/build_pack.py --cobra-tools DIR --src DIR
      [--out DIR] [--python FILE] [--fpc FILE] [--install DIR]

Inputs:
  --cobra-tools  cobra-tools folder.
  --src          Mod source folder. Its name is the pack name. Contains:
                   Main/*.lua    Lua modules, with dotted, lower-case names:
                                 mymod.core.lua is require("MyMod.Core").
                                 database.<pack>luadatabase.lua is the entry
                                 point.
                   UI/           Optional. HTML, JS, CSS, SVG, PNG and JSON.
                   native/*.pas  Optional. Each is the source of a 64-bit DLL.
                   Manifest.xml  Holds the pack ID. Created if missing; keep it.
  --out          Output folder. Default: build.
  --python       Python with cobra-tools' requirements. Default: this one.
  --fpc          Free Pascal compiler, for native/*.pas. Default: fpc.
  --install      Planet Zoo 2 folder. Copies the pack to Win64/ovldata.
                 The game must be closed.

Output:
  - <out>/<pack>/: Manifest.xml, Main.ovl, with UI files UI/<pack>UI.ovl, and
    native/<name>.dll for each native/<name>.pas. Replaces an earlier build.
  - The SHA-256 of each file.

The build stops if:
  - a Lua file does not compile.
  - a Lua file uses a global that is nil in the game.
  - an archive does not extract to its source files.
  - a DLL's source does not compile, or there is no compiler for it.

Based on tools/pz2_build_pack.py from the Planet Zoo 2 Modding Kit by Mike's Studios.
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
from pathlib import Path
from xml.sax.saxutils import escape

UI_EXTENSIONS = {".html", ".js", ".css", ".svg", ".png", ".json"}
ALLOWED_GLOBALS = {"_G", "module"}
UNNAMED = "(unnamed: _ENV[k], or a name past the function's 256th constant)"
MANIFEST = """<ContentPack version="1">
  <Name>{name}</Name>
  <ID>{id}</ID>
  <Version>1</Version>
  <Type>Game</Type>
</ContentPack>
"""


def run(args, cmd_args):
    """Run a cobra-tools command. Exit with its output if it fails."""
    cmd = [args.python, args.cobra_tools / "ovl_tool_cmd.py", *cmd_args]

    # ovl_tool_cmd.py imports its modules relative to the working directory.
    # cobra-tools orders some of an OVL by Python's string hash, which differs on every run. With a fixed seed the
    # same source always gives the same file.
    env = {**os.environ, "PYTHONHASHSEED": "0"}
    proc = subprocess.run(cmd, cwd=args.cobra_tools, env=env, capture_output=True, text=True)

    if proc.returncode != 0 or "ERROR" in proc.stdout or "ERROR" in proc.stderr:
        sys.stderr.write(proc.stdout[-3000:] + proc.stderr[-3000:])
        raise SystemExit(f"cobra-tools failed: {' '.join(map(str, cmd_args))}")


def unsafe_globals(listing):
    """Return the global names in a `luac -l` listing that are nil in the game.

    After module(...), global names resolve in the module's table, not in _G.
    Only _G and module are safe, and only in the main chunk before that call.
    """
    unsafe = set()

    for section in re.split(r"^(?=(?:main|function) <)", listing, flags=re.M):
        allowed = ALLOWED_GLOBALS if section.startswith("main <") else set()
        module_fetched = False

        for line in section.splitlines():
            op = re.match(r"\s*\d+\s+\[\d+\]\s+(\w+)\s+([-\d ]+)", line)
            if not op:
                continue

            # A register key lists no name: _ENV[k], or a name past the function's 256th constant.
            key = {"GETTABUP": 2, "SETTABUP": 1}.get(op[1])
            if key is not None and "; _ENV" in line and int(op[2].split()[key]) >= 0:
                unsafe.add(UNNAMED)
                continue

            name = re.search(r'; _ENV "([A-Za-z_][A-Za-z0-9_]*)"', line)
            if name and name[1] not in allowed:
                unsafe.add(name[1])
            elif name and name[1] == "module":
                module_fetched = True
            elif allowed and op[1] == "GETTABLE" and line.endswith('; "module"'):
                module_fetched = True  # local module = global.module
            elif op[1] == "CALL" and module_fetched:
                allowed = set()  # module(...) has run

    return unsafe


def check_lua(args, main_src):
    """Exit unless every Lua file compiles and uses only safe globals.

    The game ignores a pack that does not compile, without an error message.
    An unsafe global can crash the game at start-up.
    """
    luac = args.cobra_tools / "modules" / "formats" / "utils" / "luadec" / "luac.exe"

    if not luac.is_file():
        raise SystemExit(f"{luac} not found: the Lua compile and bare-global checks can't run")

    files = sorted(f for f in main_src.iterdir() if f.suffix.lower() == ".lua")

    for file in files:
        # -l lists the bytecode. -p compiles without writing a file.
        proc = subprocess.run([luac, "-l", "-p", file], capture_output=True, text=True)
        if proc.returncode != 0:
            sys.stderr.write(proc.stderr)
            raise SystemExit(f"Lua does not compile: {file.name}")

        unsafe = sorted(unsafe_globals(proc.stdout))
        if unsafe:
            raise SystemExit(f"{file.name} uses globals that are nil in the game: {', '.join(unsafe)}\n"
                             "Before module(...), add: local X = global.X")

    print(f"  Lua: {len(files)} files compile and use only safe globals")


def set_version_flag(ovl_path):
    """Set the header's version flag to the value Planet Zoo 2 requires."""
    with ovl_path.open("r+b") as f:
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
    for folder, subfolders, names in os.walk(ui_root):
        subfolders.sort()

        for name in sorted(names):
            full = Path(folder, name)
            if full.suffix.lower() in UI_EXTENSIONS:
                yield full.relative_to(ui_root).as_posix(), full


def write_ppuipkg(path, pack, ui_root):
    """Write the UI files to a .ppuipkg, cobra-tools' XML format. Return their count."""
    files = list(ui_files(ui_root))
    with path.open("w", encoding="utf-8", newline="\n") as f:
        f.write(f'<PPUIPKGRoot file_count="{len(files)}" icondata_count="0" game="Planet Coaster 2">\n')
        f.write(f"\t<basic_path>{escape(pack)}/UI</basic_path>\n\t<files>\n")

        for rel, full in files:
            data = full.read_bytes()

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
    out = tmp / "verify_main"
    run(args, ["extract", ovl, "-o", out])

    sources = sorted(main_src.iterdir())
    for source in sources:
        got = out / source.name.lower()
        if not got.exists():
            raise SystemExit(f"Main.ovl round trip: {source.name} missing")

        if got.read_bytes() != source.read_bytes():
            raise SystemExit(f"Main.ovl round trip mismatch: {source.name}")

    print(f"  Main.ovl: {len(sources)} Lua files verified")


def verify_ui(args, ovl, pack, ui_root, tmp):
    """Exit unless the UI overlay extracts to its source files."""
    out = tmp / "verify_ui"
    run(args, ["extract", ovl, "-o", out])

    pkgs = list(out.glob("*.ppuipkg"))
    if len(pkgs) != 1:
        raise SystemExit(f"expected one .ppuipkg in the UI overlay, found {[p.name for p in pkgs]}")

    basic_path, got = read_ppuipkg(pkgs[0])
    if basic_path != f"{pack}/UI":
        raise SystemExit(f"UI overlay basic_path is {basic_path!r}, expected {pack}/UI")

    want = list(ui_files(ui_root))
    for rel, full in want:
        if got.get(rel) != full.read_bytes():
            raise SystemExit(f"UI overlay round trip mismatch: {rel}")

    extra = set(got) - {rel for rel, _ in want}
    if extra:
        raise SystemExit(f"UI overlay holds files not in the source: {sorted(extra)}")

    print(f"  {ovl.name}: {len(want)} UI files verified")


def native_files(native_src):
    """Return the DLL sources in a pack's native folder, in sorted order."""
    return sorted(native_src.glob("*.pas"))


def compile_native(fpc, sources, out, tmp):
    """Compile each Pascal source to a 64-bit DLL in out."""
    compiler = shutil.which(fpc)
    if compiler is None:
        raise SystemExit(f"{fpc} not found: {sources[0].name} needs the Free Pascal compiler (--fpc)")

    out.mkdir()
    for source in sources:
        # Free Pascal puts its object files beside the source unless told otherwise.
        work = tmp / source.stem
        work.mkdir()
        dll = work / f"{source.stem}.dll"
        proc = subprocess.run([compiler, "-Px86_64", "-Twin64", "-O2", "-Xs", "-XX",
                               f"-FE{work}", f"-FU{work}", f"-o{dll}", source],
                              capture_output=True, text=True, errors="replace")

        if proc.returncode != 0 or not dll.is_file():
            sys.stderr.write(proc.stdout[-3000:] + proc.stderr[-3000:])
            raise SystemExit(f"Free Pascal does not compile {source.name}")

        shutil.copyfile(dll, out / dll.name)

    print(f"  native: {len(sources)} DLL compiled")


def is_game_running(game):
    """Return True if the game's executable is locked, which means it is running."""
    exe = game / "PlanetZoo2.exe"
    if not exe.is_file():
        raise SystemExit(f"{exe} not found: --install must name the Planet Zoo 2 folder")

    try:
        exe.open("r+b").close()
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
    return path.resolve().is_relative_to(folder.resolve())


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def install(dest, game):
    """Copy a built pack into the game. Exit if that is not safe."""
    if is_game_running(game):
        raise SystemExit("Planet Zoo 2 is running; close it and install again")

    target = game / "Win64" / "ovldata" / dest.name
    if target.exists():
        # Replace only an earlier build of this pack, never another mod.
        installed, ours = pack_id(target / "Manifest.xml"), pack_id(dest / "Manifest.xml")
        if installed is None or installed != ours:
            raise SystemExit(f"{target} holds another pack (ID {installed}, this pack's is {ours});"
                             " back it up and remove it first")

        shutil.rmtree(target)

    shutil.copytree(dest, target)
    print("installed to", target, "(delete that folder to uninstall)")


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--cobra-tools", required=True, type=Path, help="cobra-tools folder")
    p.add_argument("--src", required=True, type=Path, help="mod source folder; its name is the pack name")
    p.add_argument("--out", default="build", type=Path, help="output folder (default: build)")
    p.add_argument("--python", default=sys.executable, help="Python with cobra-tools' requirements (default: this one)")
    p.add_argument("--fpc", default="fpc", help="Free Pascal compiler, for native/*.pas (default: fpc)")
    p.add_argument("--install", type=Path, help="Planet Zoo 2 folder; copies the pack to Win64/ovldata")
    args = p.parse_args()
    args.cobra_tools = args.cobra_tools.resolve()

    # resolve() would follow a link and name the pack after the link's target.
    src = Path(os.path.abspath(args.src))
    pack = src.name
    main_src = src / "Main"
    ui_root = src / "UI"
    native = native_files(src / "native")

    if not main_src.is_dir():
        raise SystemExit(f"{main_src} not found")

    names = [f.name for f in main_src.iterdir()]
    entry = f"database.{pack.lower()}luadatabase.lua"
    if entry not in [name.lower() for name in names]:
        print(f"warning: no Main/{entry}; the game will never run this pack's Lua")

    for name in names:
        if name != name.lower():
            print(f"warning: {name} is not lower case; game module files are")

    check_lua(args, main_src)

    manifest = src / "Manifest.xml"
    if not manifest.exists():
        with manifest.open("w", encoding="utf-8", newline="\n") as f:
            f.write(MANIFEST.format(name=escape(pack), id=uuid.uuid4()))
        print(f"wrote {manifest} (new pack ID; keep this file)")

    dest = args.out.resolve() / pack
    if inside(src, dest):
        # Example: --out is the parent folder of --src.
        raise SystemExit(f"--out would put the build over its own sources ({dest}); choose another folder")

    if dest.exists():
        shutil.rmtree(dest)

    dest.mkdir(parents=True)
    shutil.copyfile(manifest, dest / "Manifest.xml")

    with tempfile.TemporaryDirectory() as folder:
        tmp = Path(folder)
        main_ovl = dest / "Main.ovl"
        ovl_new(args, main_src, main_ovl)
        ui_ovl = None

        if any(ui_files(ui_root)):
            pkg_dir = tmp / "ui_src"
            pkg_dir.mkdir()
            write_ppuipkg(pkg_dir / f"{pack.lower()}ui.ppuipkg", pack, ui_root)

            ui_ovl = dest / "UI" / f"{pack}UI.ovl"
            ui_ovl.parent.mkdir()
            ovl_new(args, pkg_dir, ui_ovl)

        print("built", dest)
        verify_main(args, main_ovl, main_src, tmp)

        if ui_ovl:
            verify_ui(args, ui_ovl, pack, ui_root, tmp)

        if native:
            compile_native(args.fpc, native, dest / "native", tmp)

    for file in sorted(f for f in dest.rglob("*") if f.is_file()):
        print(f"  {sha256(file)}  {file.relative_to(dest)}")

    if args.install:
        install(dest, args.install)


if __name__ == "__main__":
    main()
