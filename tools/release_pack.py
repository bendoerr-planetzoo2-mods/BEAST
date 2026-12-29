"""Package built packs as zips for a test build or a release, and write their notes.

Usage:
  python tools/release_pack.py version SRC
  python tools/release_pack.py check-tag TAG MAIN_SRC
  python tools/release_pack.py previous-tag TAG
  python tools/release_pack.py dist --build DIR --dest DIR --main NAME --mode MODE
      --commit SHA --committed ISO --beast SHA --cobra-tools SHA SRC...
  python tools/release_pack.py notes --build-json FILE [--pr-number N --pr-title T] [--footer]

A test build is named after the commit's time, so the in-game version never changes:
pack BEAST at 0.1.0, committed 2026-12-24T21:21:33Z, is BEAST-0.1.0.261224212133.zip
under tag v0.1.0.261224212133. A release is BEAST-0.1.0.zip under tag v0.1.0.

Exit codes: 0 ok, 1 refused, 2 bad input.
"""
import argparse
import hashlib
import json
import re
import subprocess
import sys
import zipfile
from datetime import datetime, timezone
from pathlib import Path

VERSION_LINE = re.compile(r'^\s*(?:local\s+)?(?:VERSION|version)\s*=\s*"([^"]*)"')
NEEDS_LINE = re.compile(r'^\s*needsBEAST\s*=\s*"(\d+(?:\.\d+){0,2})"')
THREE_PARTS = re.compile(r"^\d+\.\d+\.\d+$")
RELEASE_TAG = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
TEST_TAG = re.compile(r"^v\d+\.\d+\.\d+\.\d+$")
MODES = ("none", "test", "release", "preview")
STAMPED = ("none", "test")
ZIP_TIME = (1980, 1, 1, 0, 0, 0)
BEAST_RELEASES = "https://github.com/bendoerr-planetzoo2-mods/BEAST/releases"


class Refused(Exception):
    """A guard said no (exit 1)."""


class BadInput(Exception):
    """The input cannot be read or is ambiguous (exit 2)."""


def pack_version(src):
    """Return (version, "Main/file.lua:N") from the pack's one version line."""
    src = Path(src)
    found = []
    for path in sorted(src.rglob("*.lua")):
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        for n, line in enumerate(lines, 1):
            m = VERSION_LINE.match(line)
            if m:
                found.append((m.group(1), f"{path.relative_to(src).as_posix()}:{n}"))

    if not found:
        raise BadInput(f"no version line in {src}")
    if len(found) > 1:
        raise BadInput(f"{len(found)} version lines in {src}: " + ", ".join(w for _, w in found))

    version, where = found[0]
    if not THREE_PARTS.match(version):
        raise BadInput(f'{where}: version "{version}" is not three numbers')
    return version, where


def needed_beast(src):
    """Return the BEAST version a mod's source asks for, or None."""
    for path in sorted(Path(src).rglob("*.lua")):
        for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
            m = NEEDS_LINE.match(line)
            if m:
                return m.group(1)
    return None


def stamp(committed):
    """Return the commit time in UTC as yymmddhhmmss."""
    try:
        when = datetime.fromisoformat(committed)
    except ValueError:
        raise BadInput(f"{committed!r} is not an ISO 8601 time")
    return when.astimezone(timezone.utc).strftime("%y%m%d%H%M%S")


def check_tag(tag, version, where):
    """Refuse a release tag that is not vX.Y.Z or does not match the source."""
    if TEST_TAG.match(tag):
        raise Refused(f"{tag} has four parts, which is a test build tag; a release tag is vX.Y.Z")
    if not RELEASE_TAG.match(tag):
        raise Refused(f"{tag} is not a release tag; a release tag is vX.Y.Z")
    if tag[1:] != version:
        raise Refused(f"tag {tag} is {tag[1:]}, but the source is {version} at {where}; "
                      f"bump the version in a pull request first")


def previous_release(tags, tag):
    """Return the newest vX.Y.Z tag older than `tag`, or None."""
    target = tuple(int(x) for x in RELEASE_TAG.match(tag).groups())
    older = [(key, t) for t in tags
             if (m := RELEASE_TAG.match(t)) and (key := tuple(int(x) for x in m.groups())) < target]
    return max(older)[1] if older else None


def zip_pack(pack_dir, zip_path):
    """Zip pack_dir with <Pack>/ at the root, the same bytes every time.

    Return [[entry name, sha256 of the file]] in entry order.
    """
    pack_dir = Path(pack_dir)
    entries = sorted((f"{pack_dir.name}/{p.relative_to(pack_dir).as_posix()}", p)
                     for p in pack_dir.rglob("*") if p.is_file())
    files = []
    with zipfile.ZipFile(zip_path, "w") as z:
        for name, path in entries:
            data = path.read_bytes()
            info = zipfile.ZipInfo(name, date_time=ZIP_TIME)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.create_system = 3
            info.external_attr = 0o644 << 16
            z.writestr(info, data)
            files.append([name, hashlib.sha256(data).hexdigest()])
    return files


def build_dist(build_dir, dest, srcs, main_pack, mode, commit, committed, beast, cobra_tools):
    """Zip each built pack into dest and write dest/build.json. Return its contents."""
    build_dir, dest, srcs = Path(build_dir), Path(dest), [Path(s) for s in srcs]
    if mode not in MODES:
        raise BadInput(f"mode {mode!r} is not one of {', '.join(MODES)}")
    if not build_dir.is_dir():
        raise BadInput(f"{build_dir} not found; build the packs first")
    if main_pack not in [s.name for s in srcs]:
        raise BadInput(f"main pack {main_pack} is not one of the sources")

    when = stamp(committed)
    suffix = f".{when}" if mode in STAMPED else ""
    dest.mkdir(parents=True, exist_ok=True)

    packs = []
    for src in srcs:
        version, where = pack_version(src)
        pack_dir = build_dir / src.name
        if not pack_dir.is_dir():
            raise BadInput(f"{pack_dir} not found; build {src.name} first")
        zip_name = f"{src.name}-{version}{suffix}.zip"
        files = zip_pack(pack_dir, dest / zip_name)
        zip_sha = hashlib.sha256((dest / zip_name).read_bytes()).hexdigest()
        packs.append({"name": src.name, "version": version, "where": where, "zip": zip_name,
                      "zip_sha256": zip_sha, "files": files})

    version = next(p["version"] for p in packs if p["name"] == main_pack)
    needs = needed_beast(next(s for s in srcs if s.name == main_pack))
    build = {"commit": commit, "stamp": when, "mode": mode, "main_pack": main_pack, "version": version,
             "tag": f"v{version}{suffix}", "needs_beast": needs, "beast": beast, "cobra_tools": cobra_tools, "packs": packs}
    (dest / "build.json").write_text(json.dumps(build, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return build


def needs_test_build(build):
    """Return the paragraph a mod's test build carries, or None for BEAST's own.

    Many BEAST test builds share one version in the game, so only the commit tells a
    player which one matches.
    """
    if build["main_pack"] == "BEAST":
        return None
    short = build["beast"][:7]
    return (f"**Needs BEAST.** Install BEAST first, from <{BEAST_RELEASES}>. This build was made with "
            f"BEAST at `{short}`, so BEAST's test build of `{short}` is the one that matches.")


def needs_release(build):
    """Return the paragraph a mod's release carries, or None for BEAST's own.

    BEAST loads a mod if both have the same first number and BEAST is not older.
    """
    if build["main_pack"] == "BEAST":
        return None
    needs = build["needs_beast"]
    if not needs:
        raise BadInput(f"no needsBEAST line in {build['main_pack']}")
    return (f"**Needs BEAST {needs} or a newer {needs.split('.')[0]}.x.** "
            f"Install BEAST first, from <{BEAST_RELEASES}/latest>.")


def install(build):
    """Return the install line. Only the main pack is for players."""
    main = next(p for p in build["packs"] if p["name"] == build["main_pack"])
    others = [f"`{p['name']}`" for p in build["packs"] if p is not main]
    line = f"close the game, then put the `{main['name']}` folder from `{main['zip']}` in the game's `Win64\\ovldata` folder."
    return line + (f" You don't need {' or '.join(others)} to play: they're for making mods." if others else "")


def dll_note(build):
    """Return the paragraph that names the DLLs in the zips, or None."""
    names = [f"`{name}`" for p in build["packs"] for name, _ in p["files"] if name.endswith(".dll")]
    return f"**Contains a DLL:** {', '.join(names)}, built from the source in the same repo." if names else None


def downloads(build):
    """Return the download and file tables and the provenance line."""
    zips = "".join(f"| `{p['zip']}` | `{p['zip_sha256']}` |\n" for p in build["packs"])
    files = "".join(f"| `{name}` | `{digest}` |\n" for p in build["packs"] for name, digest in p["files"])
    return (f"| Download | SHA-256 |\n|---|---|\n{zips}\n"
            f"<details><summary>Files in the zips</summary>\n\n"
            f"| File | SHA-256 |\n|---|---|\n{files}\n</details>\n\n"
            f"Built from {build['commit']} with BEAST's builder at {build['beast']} "
            f"and cobra-tools at {build['cobra_tools']}.\n")


def render_test_notes(build, pr):
    """Return the notes of a test build. pr is {"number", "title"} or None."""
    source = "from main"
    if pr:
        title = pr["title"].replace("|", "\\|")
        source += f", pull request #{pr['number']}: {title}"
    first = f"Test build of `{build['commit'][:7]}` {source}. It has not been tried in the game."
    beast = needs_test_build(build)
    dll = dll_note(build)
    head = [first] + ([beast] if beast else []) + [f"**Install:** {install(build)}"] + ([dll] if dll else [])
    return "\n\n".join(head) + "\n\n" + downloads(build)


def render_release_footer(build):
    """Return the part of a release's notes after the changelog, or after the notes written by hand."""
    beast = needs_release(build)
    dll = dll_note(build)
    how = install(build)
    head = ["## Install"] + ([beast] if beast else []) + [how[0].upper() + how[1:]] + ([dll] if dll else [])
    return "\n\n".join(head) + "\n\n" + downloads(build)


def git(*args):
    try:
        return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout.strip()
    except (OSError, subprocess.CalledProcessError) as e:
        raise BadInput(f"git {' '.join(args)} failed: {getattr(e, 'stderr', '') or e}")


def previous_tag(tag):
    """Return the release before `tag` that HEAD descends from, or HEAD's root commit if none."""
    if not RELEASE_TAG.match(tag):
        raise BadInput(f"{tag} is not vX.Y.Z")
    if git("rev-parse", "--is-shallow-repository") == "true":
        raise BadInput("shallow clone: it has no tags and its root commit is HEAD; "
                       "check out with fetch-depth: 0")
    found = previous_release(git("tag", "-l", "--merged", "HEAD").split(), tag)
    return found or git("rev-list", "--max-parents=0", "HEAD").splitlines()[-1]


def main(argv):
    p = argparse.ArgumentParser(prog="release_pack.py", description=__doc__.split("\n")[0])
    sub = p.add_subparsers(dest="command", required=True)

    s = sub.add_parser("version", help="print a pack's version and where it is")
    s.add_argument("src", type=Path)

    s = sub.add_parser("check-tag", help="refuse a release tag that does not match the source")
    s.add_argument("tag")
    s.add_argument("main_src", type=Path)

    s = sub.add_parser("previous-tag", help="print the release before TAG, or the root commit")
    s.add_argument("tag")

    s = sub.add_parser("dist", help="zip built packs and write build.json")
    s.add_argument("--build", required=True, type=Path)
    s.add_argument("--dest", required=True, type=Path)
    s.add_argument("--main", required=True)
    s.add_argument("--mode", required=True)
    s.add_argument("--commit", required=True)
    s.add_argument("--committed", required=True)
    s.add_argument("--beast", required=True)
    s.add_argument("--cobra-tools", required=True)
    s.add_argument("srcs", nargs="+", type=Path)

    s = sub.add_parser("notes", help="print a test build's notes, or a release's footer")
    s.add_argument("--build-json", required=True, type=Path)
    s.add_argument("--pr-number", type=int)
    s.add_argument("--pr-title")
    s.add_argument("--footer", action="store_true")

    args = p.parse_args(argv)
    try:
        if args.command == "version":
            print(" ".join(pack_version(args.src)))
        elif args.command == "check-tag":
            check_tag(args.tag, *pack_version(args.main_src))
        elif args.command == "previous-tag":
            print(previous_tag(args.tag))
        elif args.command == "dist":
            build = build_dist(args.build, args.dest, args.srcs, args.main, args.mode, args.commit,
                               args.committed, args.beast, args.cobra_tools)
            print(f"tag={build['tag']}\nversion={build['version']}\nstamp={build['stamp']}")
        elif args.command == "notes":
            try:
                build = json.loads(args.build_json.read_text(encoding="utf-8"))
            except (OSError, ValueError) as e:
                raise BadInput(f"cannot read {args.build_json}: {e}")
            if args.footer:
                sys.stdout.write(render_release_footer(build))
            else:
                pr = {"number": args.pr_number, "title": args.pr_title or ""} if args.pr_number else None
                sys.stdout.write(render_test_notes(build, pr))
    except Refused as e:
        print(f"refused: {e}", file=sys.stderr)
        return 1
    except BadInput as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
