"""Report which game files BEAST depends on changed between two game builds.

Run after each game update. If it reports a problem, re-test BEAST.

Usage:
  python tools/check_game_update.py --old PACK --new PACK
      [--module MODULE ...] [--pages FILE] [--fieldkit FILE]

Inputs:
  --old, --new  Game source packs made by tools/export_game_source.py.
  --module      Extra game module to compare, such as one your mod hooks.
                Repeatable.
  --pages       BEAST's dependency list. Default: beast.pages.lua.
  --fieldkit    Stylesheet whose CSS variables are checked against the new
                build. Default: BEAST's fieldkit.css.

Output:
  - Each file that changed or is missing, and a count of the rest.
  - CSS variables that are not defined in the new build.

Exit codes:
  0  No problems.
  1  A file changed or is missing, or a CSS variable is undefined.
  2  Invalid arguments.
"""
import argparse
import json
import re
import sys
from pathlib import Path
from typing import NamedTuple

BEAST = Path(__file__).resolve().parents[1] / "packs" / "BEAST"
DEFAULT_PAGES = BEAST / "Main" / "beast.pages.lua"
DEFAULT_FIELDKIT = BEAST / "UI" / "UIGameface" / "css" / "beast" / "fieldkit.css"
SHARED_CSS = "ui/css/project/Shared.css"

VAR_USE = re.compile(r"var\(\s*--([\w-]+)")
VAR_DEF = re.compile(r"--([\w-]+)\s*:")
COMMENT = re.compile(r"/\*.*?\*/", re.S)

HEADER = (b"-- Decompiled using", b"-- Command line:")
FIELD = re.compile(r'\b(sModule|sController|sFile|sGameFile|sEntryScript)\s*=\s*"([^"]+)"')


class Row(NamedTuple):
    """The comparison of one dependency.

    result  "same", "changed", "changed (moved from PATH)", "missing in old",
            "missing in new" or "missing in both".
    basis   What was compared: "bytecode" or "text: no bytecode in old|new|either"
            for Lua, "bytes" for other files, "" if nothing was compared.
    """
    name: str
    path: str
    result: str
    basis: str


def dependencies(pages_path):
    """Return (modules, files) from the dependency list, without duplicates."""
    fields = FIELD.findall(Path(pages_path).read_text(encoding="utf-8"))
    modules = [value for kind, value in fields if kind in ("sModule", "sController")]
    files = [value for kind, value in fields if kind not in ("sModule", "sController")]

    return list(dict.fromkeys(modules)), list(dict.fromkeys(files))


def module_file(pack, module):
    """Return the path of a module's decompiled Lua in the pack, or None."""
    found = sorted(Path(pack, "lua").glob(f"*/{module.lower()}.lua"))
    return found[0].relative_to(pack).as_posix() if found else None


def content(pack, rel):
    """Return a file's bytes. For Lua, omit the decompiler's header.

    The header names the pack's folder, so it differs between packs.
    """
    data = Path(pack, rel).read_bytes()

    if rel.endswith(".lua"):
        lines = data.removeprefix(b"\xef\xbb\xbf").split(b"\n")
        data = b"\n".join(line for line in lines if not line.startswith(HEADER))

    return data


def build_of(pack):
    """Return the pack's Steam build, or "?" if unknown."""
    try:
        return json.loads(Path(pack, "MANIFEST.json").read_text(encoding="utf-8")).get("steam_build", "?")
    except (OSError, ValueError):
        return "?"


def same_lua(old, new, rel):
    """Compare a Lua module in two packs. Return (same, basis).

    Compares bytecode (.bin), because different bytecode can decompile to
    identical text. Compares the text if either pack has no .bin.
    """
    in_old, in_new = (Path(pack, rel + ".bin").is_file() for pack in (old, new))

    if in_old and in_new:
        return content(old, rel + ".bin") == content(new, rel + ".bin"), "bytecode"

    if in_old:
        where = "new"
    elif in_new:
        where = "old"
    else:
        where = "either"

    return content(old, rel) == content(new, rel), f"text: no bytecode in {where}"


def compare(old, new, pages_path, extra_modules=()):
    """Compare every dependency in two packs. Return a list of Rows."""
    modules, files = dependencies(pages_path)
    modules = list(dict.fromkeys([*modules, *extra_modules]))

    items = [(m, module_file(old, m), module_file(new, m)) for m in modules]

    for f in files:
        in_old, in_new = (Path(pack, f).is_file() for pack in (old, new))
        items.append((f, f if in_old else None, f if in_new else None))

    rows = []

    for name, p_old, p_new in items:
        if p_old is None and p_new is None:
            rows.append(Row(name, "", "missing in both", ""))

        elif p_old is None:
            rows.append(Row(name, p_new, "missing in old", ""))

        elif p_new is None:
            rows.append(Row(name, p_old, "missing in new", ""))

        elif p_old != p_new:
            rows.append(Row(name, p_new, f"changed (moved from {p_old})", ""))

        elif p_new.startswith("lua/") and p_new.endswith(".lua"):
            same, basis = same_lua(old, new, p_new)
            rows.append(Row(name, p_new, "same" if same else "changed", basis))

        else:
            same = content(old, p_old) == content(new, p_new)
            rows.append(Row(name, p_new, "same" if same else "changed", "bytes"))

    return rows


def missing_variables(pack, css_path):
    """Return the CSS variables a stylesheet uses that are not defined.

    Definitions can be in the stylesheet or the pack's Shared.css. Returns
    None if the pack has no Shared.css.
    """
    shared = Path(pack, SHARED_CSS)
    if not shared.is_file():
        return None

    css = COMMENT.sub("", Path(css_path).read_text(encoding="utf-8"))
    used = set(VAR_USE.findall(css))
    defined = set(VAR_DEF.findall(css + COMMENT.sub("", shared.read_text(encoding="utf-8"))))

    return sorted(used - defined)


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--old", required=True, help="game source pack of the old build")
    p.add_argument("--new", required=True, help="game source pack of the new build")
    p.add_argument("--pages", default=DEFAULT_PAGES, help="BEAST's dependency list (default: beast.pages.lua)")
    p.add_argument("--module", action="append", default=[], metavar="MODULE",
                   help="extra game module to compare; repeatable")
    p.add_argument("--fieldkit", default=DEFAULT_FIELDKIT,
                   help="stylesheet whose CSS variables are checked (default: fieldkit.css)")
    args = p.parse_args(argv)

    for pack in (args.old, args.new):
        if not Path(pack).is_dir():
            print(f"not a folder: {pack}", file=sys.stderr)
            return 2

    rows = compare(args.old, args.new, args.pages, args.module)
    problems = [r for r in rows if r.result != "same"]
    by_text = [r for r in rows if r.basis.startswith("text")]

    print(f"Game files BEAST depends on, build {build_of(args.old)} -> {build_of(args.new)}:")

    width = max((len(r.result) for r in problems), default=0)
    for r in problems:
        note = f"  (compared as {r.basis})" if r in by_text else ""
        print(f"  {r.result:<{width}}  {r.path or r.name}{note}")

    print(f"{len(rows) - len(problems)} same, {len(problems)} changed or missing")

    if by_text:
        print(f"{len(by_text)} Lua modules compared by decompiled text, which can miss changes")

    missing = missing_variables(args.new, args.fieldkit)
    if missing:
        print(f"CSS variables not defined in the new build: {', '.join('--' + v for v in missing)}")

    if not problems and not missing:
        return 0

    print("Re-test BEAST on the new build.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
