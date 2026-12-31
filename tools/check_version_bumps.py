"""Run BEAST's tests with its VERSION set to the next patch, minor and major.

A version bump should need no test edits (#143). This copies the tracked tree, sets VERSION in
beast.core.lua and beast.js, and runs every tests/test_*.lua there, and with --node the page tests.
On the major leg it also sets each companion pack's needsBEAST to "<major>.0": a new major has to
make that edit too, and nothing else.

Usage:
  python tools/check_version_bumps.py --lua lua5.3 [--node node] [--legs patch,minor,major] [--repo DIR]

Exit codes: 0 every leg green, 1 a suite failed, 2 refused (the tree isn't what this expects).
"""
import argparse
import fnmatch
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

CORE = "packs/BEAST/Main/beast.core.lua"
JS = "packs/BEAST/UI/UIGameface/js/beast/beast.js"
RELEASE = ".github/workflows/release.yml"
CORE_RE = re.compile(r'^(local VERSION[ \t]*=[ \t]*")(\d+\.\d+\.\d+)("[ \t]*)$', re.M)
JS_RE = re.compile(r"^(export const VERSION = ')(\d+\.\d+\.\d+)(';[ \t]*)$", re.M)
PACKS_RE = re.compile(r"^\s*packs:\s*(.+)$", re.M)
LEGS = ("patch", "minor", "major")
TIMEOUT = 60  # seconds per suite; a whole suite takes seconds
TAIL = 20


class Refused(Exception):
    pass


def next_versions(v):
    major, minor, patch = (int(x) for x in v.split("."))
    return {"patch": f"{major}.{minor}.{patch + 1}", "minor": f"{major}.{minor + 1}.0", "major": f"{major + 1}.0.0"}


def version_in(root, rel, rx):
    found = rx.findall((Path(root) / rel).read_text(encoding="utf-8"))
    if len(found) != 1:
        raise Refused(f"{rel}: {len(found)} VERSION lines, expected 1")
    return found[0][1]


def companions(root):
    path = Path(root) / RELEASE
    if not path.is_file():
        raise Refused(f"no {RELEASE}, so no list of the packs BEAST ships")
    m = PACKS_RE.search(path.read_text(encoding="utf-8"))
    if m is None:
        raise Refused(f"{RELEASE} has no packs: line")
    return [d for d in m.group(1).split() if d != "packs/BEAST"]


def companion_edit(root, pack, old_major, new_major):
    """The one needsBEAST in pack's Main/*.lua, edited to new_major.0. Returns the edited path."""
    rx = re.compile(r'(needsBEAST\s*=\s*")' + str(old_major) + r'\.\d+"')
    hits = []
    for path in sorted((Path(root) / pack / "Main").glob("*.lua")):
        text = path.read_text(encoding="utf-8")
        n = len(rx.findall(text))
        if n:
            hits.append((path, text, n))
    if sum(n for _, _, n in hits) != 1:
        raise Refused(f"{pack}: {sum(n for _, _, n in hits)} needsBEAST = \"{old_major}.x\" lines in Main/*.lua, expected 1")
    path, text, _ = hits[0]
    path.write_text(rx.sub(lambda m: m.group(1) + f'{new_major}.0"', text), encoding="utf-8")
    return path.relative_to(root).as_posix()


def bump_tree(root, old, new, major):
    """Set VERSION to new in root's two files and, for a major, the companions' needsBEAST."""
    root = Path(root)
    edited = []
    for rel, rx in ((CORE, CORE_RE), (JS, JS_RE)):
        if version_in(root, rel, rx) != old:
            raise Refused(f"{rel}: VERSION is not {old}")
        path = root / rel
        path.write_text(rx.sub(lambda m: m.group(1) + new + m.group(3), path.read_text(encoding="utf-8")),
                        encoding="utf-8")
        edited.append(rel)
    if major:
        old_major, new_major = old.split(".")[0], new.split(".")[0]
        for pack in companions(root):
            edited.append(companion_edit(root, pack, old_major, new_major))
    return edited


def git_files(repo, *args):
    proc = subprocess.run(["git", "-C", str(repo), "ls-files", "-z", *args], capture_output=True, text=True)
    if proc.returncode != 0:
        raise Refused(f"git ls-files failed in {repo}: {proc.stderr.strip()}")
    return [f for f in proc.stdout.split("\0") if f]


def is_lua_suite(f):
    return fnmatch.fnmatch(f, "tests/test_*.lua") and "/" not in f[len("tests/"):]


def is_page_test(f):
    return f.startswith("tests/") and f.endswith(".test.mjs")


def failure_lines(out):
    lines = out.splitlines()
    fails = [l for l in lines if l.startswith("FAIL") or l.lstrip().startswith(("not ok", "✖"))]
    return fails or lines[-TAIL:]


def run_one(cmd, cwd, timeout=TIMEOUT):
    try:
        proc = subprocess.run(cmd, cwd=cwd, capture_output=True, encoding="utf-8", errors="replace",
                              timeout=timeout)
    except subprocess.TimeoutExpired:
        return False, [f"timed out after {timeout} s"]
    if proc.returncode == 0:
        return True, []
    return False, failure_lines(proc.stdout + proc.stderr) + [f"(exit {proc.returncode})"]


def run_leg(repo, files, leg, old, new, lua, node, timeout=TIMEOUT):
    with tempfile.TemporaryDirectory(prefix="beast-bump-") as d:
        copy = Path(d)
        for f in files:
            src = Path(repo) / f
            if not src.exists() and not src.is_symlink():
                continue  # deleted in the worktree but not yet in git: the copy has what the worktree has
            dest = copy / f
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dest, follow_symlinks=False)
        bump_tree(copy, old, new, leg == "major")
        suites = sorted(f for f in files if is_lua_suite(f) and (copy / f).is_file())
        failed = []
        for f in suites:
            ok, detail = run_one([lua, f], copy, timeout)
            if not ok:
                failed.append((Path(f).stem, detail))
        print(f"{leg} {new}: {len(suites)} Lua suites, {len(failed)} failed: "
              + (", ".join(name for name, _ in failed) or "-"))
        for name, detail in failed:
            print(f"  {name}:")
            for line in detail:
                print(f"    {line}")
        node_ok = True
        if node:
            node_ok, detail = run_one([node, "--test", "tests/**/*.test.mjs"], copy, timeout)
            print(f"{leg} {new}: page tests " + ("passed" if node_ok else "FAILED"))
            for line in detail:
                print(f"    {line}")
        return 0 if not failed and node_ok else 1


def main(argv):
    p = argparse.ArgumentParser(prog="check_version_bumps.py", description=__doc__.split("\n")[0])
    p.add_argument("--lua", required=True, help="the Lua 5.3 interpreter")
    p.add_argument("--node", help="node, to run the page tests too")
    p.add_argument("--legs", default=",".join(LEGS), help="which of patch,minor,major (default: all)")
    p.add_argument("--timeout", type=int, default=TIMEOUT, help=f"seconds per suite (default: {TIMEOUT})")
    p.add_argument("--repo", default=str(Path(__file__).resolve().parents[1]), help="a BEAST checkout")
    args = p.parse_args(argv)
    repo = Path(args.repo)
    try:
        legs = [l for l in args.legs.split(",") if l]
        unknown = [l for l in legs if l not in LEGS]
        if unknown or not legs:
            raise Refused(f"--legs takes patch, minor and major, not {args.legs!r}")
        files = git_files(repo)
        if not any(is_lua_suite(f) for f in files):
            raise Refused("no tracked tests/test_*.lua")
        if args.node and not any(is_page_test(f) for f in files):
            raise Refused("--node given, but no tracked tests/**/*.test.mjs")
        untracked = [f for f in git_files(repo, "--others", "--exclude-standard", "--", "tests")
                     if is_lua_suite(f) or is_page_test(f)]
        if untracked:
            raise Refused("untracked suites the copy would skip: " + ", ".join(untracked) + " (git add them)")
        old = version_in(repo, CORE, CORE_RE)
        js = version_in(repo, JS, JS_RE)
        if js != old:
            raise Refused(f"{CORE} says {old} but {JS} says {js}")
        if "major" in legs:
            for pack in companions(repo):
                with tempfile.TemporaryDirectory() as d:
                    shutil.copytree(Path(repo) / pack / "Main", Path(d) / pack / "Main")
                    companion_edit(d, pack, old.split(".")[0], next_versions(old)["major"].split(".")[0])
        else:
            companions(repo)
        worst = 0
        for leg in legs:
            worst = max(worst, run_leg(repo, files, leg, old, next_versions(old)[leg], args.lua, args.node,
                                       args.timeout))
    except Refused as e:
        print(f"REFUSED: {e}")
        return 2
    print("version bumps: " + ("every leg green" if worst == 0 else "RED, see the legs above"))
    return worst


if __name__ == "__main__":
    sys.stdout.reconfigure(line_buffering=True)  # each leg's line shows in CI as it ends
    sys.exit(main(sys.argv[1:]))
