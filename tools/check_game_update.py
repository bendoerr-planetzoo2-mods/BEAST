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
  - Each file's status: same, changed or missing.
  - CSS variables that are not defined in the new build.

Exit codes:
  0  No problems.
  1  A file changed or is missing, or a CSS variable is undefined.
  2  Invalid arguments.
"""
import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_PAGES = os.path.join(HERE, "..", "packs", "BEAST", "Main", "beast.pages.lua")
DEFAULT_FIELDKIT = os.path.join(HERE, "..", "packs", "BEAST", "UI", "UIGameface", "css", "beast", "fieldkit.css")
SHARED_CSS = "ui/css/project/Shared.css"
VAR_USE = re.compile(r"var\(\s*--([\w-]+)")
VAR_DEF = re.compile(r"--([\w-]+)\s*:")
COMMENT = re.compile(r"/\*.*?\*/", re.S)
HEADER = ("-- Decompiled using", "-- Command line:")
FIELD = re.compile(r'\b(sModule|sController|sFile|sGameFile|sEntryScript)\s*=\s*"([^"]+)"')


def dependencies(pages_path):
    """Return (modules, files) from the dependency list, without duplicates."""
    with open(pages_path, encoding="utf-8") as f:
        text = f.read()
    modules, files = [], []
    for kind, value in FIELD.findall(text):
        target = modules if kind in ("sModule", "sController") else files
        if value not in target:
            target.append(value)
    return modules, files


def module_file(pack, module):
    """Return the path of a module's decompiled Lua in the pack, or None."""
    name = module.lower() + ".lua"
    lua = os.path.join(pack, "lua")
    if not os.path.isdir(lua):
        return None
    for group in sorted(os.listdir(lua)):
        if os.path.isfile(os.path.join(lua, group, name)):
            return "lua/" + group + "/" + name
    return None


def content(pack, rel):
    """Return a file's bytes. For Lua, omit the decompiler's header.

    The header names the pack's folder, so it differs between packs.
    """
    with open(os.path.join(pack, rel), "rb") as f:
        data = f.read()
    if rel.endswith(".lua"):
        lines = data.split(b"\n")
        data = b"\n".join(l for l in lines if not l.lstrip(b"\xef\xbb\xbf").startswith(tuple(h.encode() for h in HEADER)))
    return data


def build_of(pack):
    """Return the pack's Steam build, or "?" if unknown."""
    try:
        with open(os.path.join(pack, "MANIFEST.json"), encoding="utf-8") as f:
            return json.load(f).get("steam_build", "?")
    except (OSError, ValueError):
        return "?"


def same_lua(old, new, rel):
    """Compare a Lua module in two packs. Return (same, basis).

    Compares bytecode (.bin), because different bytecode can decompile to
    identical text. Compares the text if either pack has no .bin.
    """
    has = [os.path.isfile(os.path.join(pack, rel + ".bin")) for pack in (old, new)]
    if all(has):
        with open(os.path.join(old, rel + ".bin"), "rb") as a, open(os.path.join(new, rel + ".bin"), "rb") as b:
            return a.read() == b.read(), "bytecode"
    where = "either" if not any(has) else ("old" if not has[0] else "new")
    return content(old, rel) == content(new, rel), "text: no .bin in " + where


def compare_detailed(old, new, pages_path, extra_modules=()):
    """Compare every dependency. Return a list of (name, path, result, basis).

    result  "same", "changed", "changed (moved from PATH)", "missing in old",
            "missing in new" or "missing in both".
    basis   What was compared: "bytecode" or "text: no .bin in old|new|either"
            for Lua, "bytes" for other files, "" if nothing was compared.
    """
    modules, files = dependencies(pages_path)
    modules = modules + [m for m in extra_modules if m not in modules]
    rows = []
    items = [(m, module_file(old, m), module_file(new, m)) for m in modules]
    items += [(f, f if os.path.isfile(os.path.join(old, f)) else None, f if os.path.isfile(os.path.join(new, f)) else None) for f in files]
    for name, p_old, p_new in items:
        if p_old is None and p_new is None:
            rows.append((name, "", "missing in both", ""))
        elif p_old is None:
            rows.append((name, p_new, "missing in old", ""))
        elif p_new is None:
            rows.append((name, p_old, "missing in new", ""))
        elif p_old != p_new:
            rows.append((name, p_new, "changed (moved from " + p_old + ")", ""))
        elif p_new.startswith("lua/") and p_new.endswith(".lua"):
            same, basis = same_lua(old, new, p_new)
            rows.append((name, p_new, "same" if same else "changed", basis))
        else:
            rows.append((name, p_new, "same" if content(old, p_old) == content(new, p_new) else "changed", "bytes"))
    return rows


def missing_variables(pack, css_path):
    """Return the CSS variables a stylesheet uses that are not defined.

    Definitions can be in the stylesheet or the pack's Shared.css. Returns
    None if the pack has no Shared.css.
    """
    shared = os.path.join(pack, SHARED_CSS)
    if not os.path.isfile(shared):
        return None
    with open(css_path, encoding="utf-8") as f:
        css = COMMENT.sub("", f.read())
    with open(shared, encoding="utf-8") as f:
        defined = set(VAR_DEF.findall(COMMENT.sub("", f.read())))
    own = set(VAR_DEF.findall(css))
    return sorted(set(VAR_USE.findall(css)) - own - defined)


def compare(old, new, pages_path, extra_modules=()):
    """Return compare_detailed's rows without the basis."""
    return [row[:3] for row in compare_detailed(old, new, pages_path, extra_modules)]


def main(argv=None):
    p = argparse.ArgumentParser(description="Compare BEAST's dependency files between two game source packs.")
    p.add_argument("--old", required=True, help="the last game source pack (folder)")
    p.add_argument("--new", required=True, help="the new game source pack (folder)")
    p.add_argument("--pages", default=DEFAULT_PAGES, help="BEAST's beast.pages.lua")
    p.add_argument("--module", action="append", default=[], metavar="MODULE",
                   help="also compare this game module, e.g. one your mod hooks (repeatable; BEAST Debug lists every mod's hooks)")
    p.add_argument("--fieldkit", default=DEFAULT_FIELDKIT, help="BEAST's fieldkit.css, whose game variables are checked")
    args = p.parse_args(argv)
    for d in (args.old, args.new):
        if not os.path.isdir(d):
            print(f"not a folder: {d}", file=sys.stderr)
            return 2
    rows = compare_detailed(args.old, args.new, args.pages, args.module)
    print(f"BEAST's dependencies: build {build_of(args.old)} -> build {build_of(args.new)}")
    width = max(len(r[0]) for r in rows) if rows else 0
    for name, path, result, basis in rows:
        note = f"  [{basis}]" if basis.startswith("text") else ""
        print(f"  {result:<16} {name:<{width}}  {path if path != name else ''}{note}".rstrip())
    changed = [r for r in rows if r[2] != "same"]
    print(f"{len(rows) - len(changed)} same, {len(changed)} changed or missing")
    lua = [r for r in rows if r[3] == "bytecode" or r[3].startswith("text")]
    by_text = [r for r in lua if r[3].startswith("text")]
    print(f"Lua modules: {len(lua) - len(by_text)} compared by bytecode, {len(by_text)} by decompiled text"
          + (" (no .bin in a pack: a decompiler can print two different bytecodes the same, so 'same' there is weaker)" if by_text else ""))
    missing = missing_variables(args.new, args.fieldkit)
    if missing is not None:
        if missing:
            print(f"Field kit variables missing from the new Shared.css: {', '.join('--' + v for v in missing)}")
        else:
            print("Field kit variables: every one defined in the new Shared.css")
    if changed or missing:
        print("Re-test BEAST on the new build before players update.")
    return 1 if changed or missing else 0


if __name__ == "__main__":
    sys.exit(main())
