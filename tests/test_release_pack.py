"""Test tools/release_pack.py on small made-up packs and git repos.

Usage:
  python tests/test_release_pack.py
"""
import contextlib
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import release_pack as rp  # noqa: E402

COMMITTED = "2026-12-24T16:21:33-05:00"
STAMP = "261224212133"


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def lua_src(root, name, line, at=1, file="Main/beast.core.lua"):
    """Write a pack source folder whose one Lua file has `line` at line `at`."""
    src = root / name
    write(src / file, "-- filler\n" * (at - 1) + line + "\n")
    return src


def built_pack(build, name, files=("Main.ovl", "Manifest.xml", "UI/{}UI.ovl")):
    """Write a made-up builder output folder build/<name>/."""
    pack = build / name
    for rel in files:
        rel = rel.format(name)
        (pack / rel).parent.mkdir(parents=True, exist_ok=True)
        (pack / rel).write_bytes(f"{name}:{rel}".encode())
    return pack


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def run(argv):
    """Run the CLI. Return (rc, stdout, stderr)."""
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        try:
            rc = rp.main(argv)
        except SystemExit as e:
            rc = e.code
    return rc, out.getvalue(), err.getvalue()


class GitRepo:
    """A temp git repo that ignores this machine's git config.

    Hosted runners set no git identity, so every call names one and reads no
    global or system config.
    """

    def __init__(self, root):
        self.root = Path(root)
        self.root.mkdir(parents=True, exist_ok=True)
        empty = self.root.parent / "empty.gitconfig"
        empty.write_text("")
        self.env = dict(os.environ, GIT_CONFIG_GLOBAL=str(empty), GIT_CONFIG_NOSYSTEM="1")
        self.git("init", "-q", "-b", "main")

    def git(self, *args):
        return subprocess.run(
            ["git", "-c", "user.name=t", "-c", "user.email=t@invalid",
             "-c", "commit.gpgsign=false", "-c", "tag.gpgsign=false", *args],
            cwd=self.root, env=self.env, check=True, capture_output=True, text=True,
        ).stdout.strip()

    def commit(self, message):
        self.git("commit", "-q", "--allow-empty", "-m", message)
        return self.git("rev-parse", "HEAD")


@contextlib.contextmanager
def cwd(path):
    old = os.getcwd()
    os.chdir(path)
    try:
        yield
    finally:
        os.chdir(old)


class Version(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())

    def test_version_from_beast_style_local(self):
        src = lua_src(self.tmp, "BEAST", 'local VERSION  = "0.1.0"', at=36)
        self.assertEqual(rp.pack_version(src), ("0.1.0", "Main/beast.core.lua:36"))

    def test_version_from_mod_table_field(self):
        src = lua_src(self.tmp, "Mod", '\t\t\tversion = "0.2.0",', at=3, file="Main/database.modluadatabase.lua")
        self.assertEqual(rp.pack_version(src), ("0.2.0", "Main/database.modluadatabase.lua:3"))

    def test_numeric_and_midline_versions_ignored(self):
        src = self.tmp / "Mod"
        write(src / "Main/a.lua", 'local VERSION = 1\nstore = { budget = 100, version = 1 }\n{ name = x, version = "" }\n')
        write(src / "Main/b.lua", 'version = "1.2.3"\n')
        self.assertEqual(rp.pack_version(src), ("1.2.3", "Main/b.lua:1"))

    def test_no_version_is_bad_input(self):
        src = self.tmp / "Mod"
        write(src / "Main/a.lua", "local x = 1\n")
        with self.assertRaises(rp.BadInput):
            rp.pack_version(src)

    def test_two_versions_is_bad_input(self):
        src = self.tmp / "Mod"
        write(src / "Main/a.lua", 'version = "0.1.0"\n')
        write(src / "Main/b.lua", '\n\nlocal VERSION = "0.1.0"\n')
        with self.assertRaises(rp.BadInput) as e:
            rp.pack_version(src)
        self.assertIn("Main/a.lua:1", str(e.exception))
        self.assertIn("Main/b.lua:3", str(e.exception))

    def test_version_must_be_three_numbers(self):
        src = lua_src(self.tmp, "Mod", 'version = "0.1"', at=2)
        with self.assertRaises(rp.BadInput) as e:
            rp.pack_version(src)
        self.assertIn("Main/beast.core.lua:2", str(e.exception))
        self.assertIn("0.1", str(e.exception))


class Stamp(unittest.TestCase):
    def test_stamp_is_utc(self):
        self.assertEqual(rp.stamp(COMMITTED), STAMP)
        self.assertEqual(rp.stamp("2026-12-24T21:21:33Z"), STAMP)

    def test_stamp_of_a_bad_date_is_bad_input(self):
        with self.assertRaises(rp.BadInput):
            rp.stamp("not a date")


class CheckTag(unittest.TestCase):
    def test_check_tag_ok(self):
        self.assertIsNone(rp.check_tag("v0.1.0", "0.1.0", "Main/x.lua:3"))

    def test_check_tag_refuses_four_parts(self):
        with self.assertRaises(rp.Refused) as e:
            rp.check_tag("v0.1.0.261224212133", "0.1.0", "Main/x.lua:3")
        self.assertIn("test build", str(e.exception))

    def test_check_tag_mismatch_names_the_line(self):
        with self.assertRaises(rp.Refused) as e:
            rp.check_tag("v0.2.0", "0.1.0", "Main/x.lua:3")
        for part in ("0.2.0", "0.1.0", "Main/x.lua:3"):
            self.assertIn(part, str(e.exception))


class PreviousRelease(unittest.TestCase):
    TAGS = ["v0.1.0", "v0.1.0.261224212133", "v0.2.0.261225000000", "v0.10.0", "v0.2.0"]

    def test_previous_release(self):
        self.assertEqual(rp.previous_release(self.TAGS, "v0.3.0"), "v0.2.0")
        self.assertEqual(rp.previous_release(self.TAGS, "v0.11.0"), "v0.10.0")
        self.assertIsNone(rp.previous_release(["v0.1.0.261224212133"], "v0.1.0"))
        self.assertIsNone(rp.previous_release(["v0.1.0"], "v0.1.0"))


class Zip(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())

    def test_zip_root_and_determinism(self):
        pack = built_pack(self.tmp / "build", "BEAST")
        one, two = self.tmp / "one.zip", self.tmp / "two.zip"
        files = rp.zip_pack(pack, one)
        rp.zip_pack(pack, two)
        self.assertEqual(one.read_bytes(), two.read_bytes())

        names = ["BEAST/Main.ovl", "BEAST/Manifest.xml", "BEAST/UI/BEASTUI.ovl"]
        with zipfile.ZipFile(one) as z:
            self.assertEqual(z.namelist(), names)
            for info in z.infolist():
                self.assertEqual(info.date_time, (1980, 1, 1, 0, 0, 0))
        expected = [[n, sha(pack / n.split("/", 1)[1])] for n in names]
        self.assertEqual(files, expected)


class Dist(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.build = self.tmp / "build"
        self.dest = self.tmp / "dist"
        self.a = lua_src(self.tmp / "src", "A", 'local VERSION = "0.1.0"', at=2, file="Main/a.lua")
        self.b = lua_src(self.tmp / "src", "B", 'version = "0.2.2"', at=1, file="Main/b.lua")
        built_pack(self.build, "A", files=("Main.ovl", "Manifest.xml"))
        built_pack(self.build, "B", files=("Main.ovl", "Manifest.xml", "UI/{}UI.ovl"))

    def dist(self, **kw):
        args = dict(build_dir=self.build, dest=self.dest, srcs=[self.a, self.b], main_pack="A",
                    mode="test", commit="a" * 40, committed=COMMITTED, beast="b" * 40, cobra_tools="c" * 40)
        args.update(kw)
        return rp.build_dist(**args)

    def expected(self, tag, za, zb, mode):
        def pack(name, version, where, zipname, files):
            return {"name": name, "version": version, "where": where, "zip": zipname,
                    "zip_sha256": sha(self.dest / zipname),
                    "files": [[f"{name}/{f}", sha(self.build / name / f)] for f in files]}
        return {"commit": "a" * 40, "stamp": STAMP, "mode": mode, "main_pack": "A", "version": "0.1.0",
                "tag": tag, "needs_beast": None, "beast": "b" * 40, "cobra_tools": "c" * 40,
                "packs": [pack("A", "0.1.0", "Main/a.lua:2", za, ["Main.ovl", "Manifest.xml"]),
                          pack("B", "0.2.2", "Main/b.lua:1", zb, ["Main.ovl", "Manifest.xml", "UI/BUI.ovl"])]}

    def test_build_dist_test_mode(self):
        got = self.dist(mode="test")
        want = self.expected(f"v0.1.0.{STAMP}", f"A-0.1.0.{STAMP}.zip", f"B-0.2.2.{STAMP}.zip", "test")
        self.assertEqual(got, want)
        self.assertEqual(json.loads((self.dest / "build.json").read_text(encoding="utf-8")), want)

    def test_build_dist_release_mode(self):
        got = self.dist(mode="release")
        self.assertEqual(got, self.expected("v0.1.0", "A-0.1.0.zip", "B-0.2.2.zip", "release"))
        self.assertEqual(sorted(p.name for p in self.dest.iterdir()), ["A-0.1.0.zip", "B-0.2.2.zip", "build.json"])

    def test_build_dist_reads_what_the_main_pack_needs(self):
        write(self.a / "Main/z.lua", '--   needsBEAST   the BEAST version it needs\n\t\t\tneedsBEAST = "1.0",\n')
        write(self.b / "Main/z.lua", 'needsBEAST = "3.0",\n')
        self.assertEqual(self.dist()["needs_beast"], "1.0")

    def test_build_dist_errors(self):
        for kw in ({"build_dir": self.tmp / "missing"}, {"main_pack": "C"}, {"mode": "bogus"}):
            with self.subTest(kw=kw), self.assertRaises(rp.BadInput):
                self.dist(**kw)


class Cli(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())

    def test_version_and_check_tag(self):
        src = lua_src(self.tmp, "BEAST", 'local VERSION = "0.1.0"', at=36)
        self.assertEqual(run(["version", str(src)])[:2], (0, "0.1.0 Main/beast.core.lua:36\n"))
        self.assertEqual(run(["check-tag", "v0.1.0", str(src)])[0], 0)
        self.assertEqual(run(["check-tag", "v9.9.9", str(src)])[0], 1)
        empty = self.tmp / "empty"
        write(empty / "Main/a.lua", "local x = 1\n")
        self.assertEqual(run(["version", str(empty)])[0], 2)

    def test_dist_prints_outputs(self):
        src = lua_src(self.tmp / "src", "A", 'version = "0.1.0"')
        built_pack(self.tmp / "build", "A", files=("Main.ovl",))
        rc, out, _ = run(["dist", "--build", str(self.tmp / "build"), "--dest", str(self.tmp / "dist"),
                          "--main", "A", "--mode", "test", "--commit", "a" * 40, "--committed", COMMITTED,
                          "--beast", "b" * 40, "--cobra-tools", "c" * 40, str(src)])
        self.assertEqual(rc, 0)
        self.assertEqual(out, f"tag=v0.1.0.{STAMP}\nversion=0.1.0\nstamp={STAMP}\n")
        rc, _, _ = run(["dist", "--build", str(self.tmp / "nope"), "--dest", str(self.tmp / "dist"),
                        "--main", "A", "--mode", "test", "--commit", "a" * 40, "--committed", COMMITTED,
                        "--beast", "b" * 40, "--cobra-tools", "c" * 40, str(src)])
        self.assertEqual(rc, 2)

    def test_previous_tag(self):
        repo = GitRepo(self.tmp / "repo")
        root = repo.commit("first")
        repo.git("tag", "v0.1.0.261224000001")
        repo.commit("second")
        with cwd(repo.root):
            self.assertEqual(run(["previous-tag", "v0.1.0"])[:2], (0, root + "\n"))
            repo.git("tag", "v0.1.0")
            self.assertEqual(run(["previous-tag", "v0.2.0"])[:2], (0, "v0.1.0\n"))

    def test_previous_tag_skips_a_release_that_is_not_an_ancestor(self):
        # After main is rewritten, an old release tag can sit on a commit HEAD does not descend
        # from. Comparing against it has no common ancestor, so only ancestors count.
        repo = GitRepo(self.tmp / "repo")
        repo.commit("first")
        repo.git("tag", "v0.1.0")
        repo.commit("second")
        repo.git("tag", "v0.1.5")
        repo.git("checkout", "-q", "-b", "rewritten", "v0.1.0")
        repo.commit("second, rewritten")
        with cwd(repo.root):
            self.assertEqual(run(["previous-tag", "v0.2.0"])[:2], (0, "v0.1.0\n"))

    def test_previous_tag_falls_back_to_this_history_root(self):
        repo = GitRepo(self.tmp / "repo")
        repo.commit("first")
        repo.git("tag", "v0.1.0")
        repo.git("checkout", "-q", "--orphan", "rewritten")
        root = repo.commit("first, rewritten")
        repo.commit("second")
        with cwd(repo.root):
            self.assertEqual(run(["previous-tag", "v0.2.0"])[:2], (0, root + "\n"))

    def test_previous_tag_refuses_a_shallow_clone(self):
        repo = GitRepo(self.tmp / "repo")
        repo.commit("first")
        repo.git("tag", "v0.1.0")
        repo.commit("second")
        shallow = self.tmp / "shallow"
        repo.git("clone", "-q", "--depth", "1", repo.root.as_uri(), str(shallow))
        with cwd(shallow):
            rc, _, err = run(["previous-tag", "v0.2.0"])
        self.assertEqual(rc, 2)
        self.assertIn("fetch-depth: 0", err)


A, B, C, D, E = "a" * 40, "b" * 40, "c" * 40, "d" * 64, "e" * 64


def notes_build(pack):
    return {"commit": A, "stamp": STAMP, "mode": "test", "main_pack": pack, "version": "0.1.0",
            "tag": f"v0.1.0.{STAMP}", "needs_beast": None if pack == "BEAST" else "1.2", "beast": B, "cobra_tools": C,
            "packs": [{"name": pack, "version": "0.1.0", "where": "Main/x.lua:1",
                       "zip": f"{pack}-0.1.0.{STAMP}.zip", "zip_sha256": D,
                       "files": [[f"{pack}/Main.ovl", E]]}]}


def install(pack):
    return f"close the game, then put the `{pack}` folder from `{pack}-0.1.0.{STAMP}.zip` in the game's `Win64\\ovldata` folder."


TEST_NEEDS = ("**Needs BEAST.** Install BEAST first, from <https://github.com/bendoerr-planetzoo2-mods/BEAST/releases>. "
              "This build was made with BEAST at `bbbbbbb`, so BEAST's test build of `bbbbbbb` is the one that matches.")
RELEASE_NEEDS = ("**Needs BEAST 1.2 or a newer 1.x.** Install BEAST first, "
                 "from <https://github.com/bendoerr-planetzoo2-mods/BEAST/releases/latest>.")


def tables(pack):
    return (f"| Download | SHA-256 |\n|---|---|\n| `{pack}-0.1.0.{STAMP}.zip` | `{D}` |\n\n"
            f"<details><summary>Files in the zips</summary>\n\n"
            f"| File | SHA-256 |\n|---|---|\n| `{pack}/Main.ovl` | `{E}` |\n\n</details>\n\n"
            f"Built from {A} with BEAST's builder at {B} and cobra-tools at {C}.\n")


class Notes(unittest.TestCase):
    PR = {"number": 12, "title": "\u2728 Add a thing"}

    def test_test_notes_exact(self):
        want = ("Test build of `aaaaaaa` from main, pull request #12: \u2728 Add a thing. "
                "It has not been tried in the game.\n\n"
                f"**Install:** {install('BEAST')}\n\n" + tables("BEAST"))
        self.assertEqual(rp.render_test_notes(notes_build("BEAST"), self.PR), want)

    def test_test_notes_without_pr(self):
        got = rp.render_test_notes(notes_build("BEAST"), None)
        self.assertEqual(got.split("\n")[0], "Test build of `aaaaaaa` from main. It has not been tried in the game.")

    def test_release_footer(self):
        want = f"## Install\n\nC{install('BEAST')[1:]}\n\n" + tables("BEAST")
        self.assertEqual(rp.render_release_footer(notes_build("BEAST")), want)

    def test_only_the_main_pack_is_for_players(self):
        build = notes_build("BEAST")
        debug, console = ({**build["packs"][0], "name": name} for name in ("BEASTDebug", "BEASTConsole"))
        build["packs"] = [debug, build["packs"][0], console]
        want = install("BEAST") + " You don't need `BEASTDebug` or `BEASTConsole` to play: they're for making mods."
        self.assertEqual(rp.render_test_notes(build, self.PR).split("\n\n")[1], f"**Install:** {want}")
        self.assertEqual(rp.render_release_footer(build).split("\n\n")[1], f"C{want[1:]}")

    def test_a_dll_is_named(self):
        build = notes_build("GeneLensMaster")
        self.assertNotIn("DLL", rp.render_test_notes(build, self.PR))
        build["packs"][0]["files"].append(["GeneLensMaster/native/genelensmaster.dll", E])
        note = "**Contains a DLL:** `GeneLensMaster/native/genelensmaster.dll`, built from the source in the same repo."
        self.assertEqual(rp.render_test_notes(build, self.PR).split("\n\n")[3], note)
        self.assertEqual(rp.render_release_footer(build).split("\n\n")[3], note)

    def test_pipe_in_title_is_escaped(self):
        got = rp.render_test_notes(notes_build("BEAST"), {"number": 3, "title": "Fix a | b"})
        self.assertIn("pull request #3: Fix a \\| b.", got)

    def test_mod_notes_name_beast(self):
        mod = notes_build("ZooBreedingMaster")
        test = rp.render_test_notes(mod, self.PR).split("\n\n")
        self.assertEqual(test[1], TEST_NEEDS)
        self.assertEqual(test[2], f"**Install:** {install('ZooBreedingMaster')}")
        footer = rp.render_release_footer(mod).split("\n\n")
        self.assertEqual(footer[:3], ["## Install", RELEASE_NEEDS, f"C{install('ZooBreedingMaster')[1:]}"])
        self.assertNotIn("Needs BEAST", rp.render_test_notes(notes_build("BEAST"), self.PR))
        self.assertNotIn("Needs BEAST", rp.render_release_footer(notes_build("BEAST")))

    def test_a_release_without_needsbeast_is_refused(self):
        mod = {**notes_build("ZooBreedingMaster"), "needs_beast": None}
        with self.assertRaises(rp.BadInput):
            rp.render_release_footer(mod)

    def test_notes_cli(self):
        tmp = Path(tempfile.mkdtemp())
        (tmp / "build.json").write_text(json.dumps(notes_build("BEAST")), encoding="utf-8")
        rc, out, _ = run(["notes", "--build-json", str(tmp / "build.json"), "--pr-number", "12",
                          "--pr-title", self.PR["title"]])
        self.assertEqual((rc, out), (0, rp.render_test_notes(notes_build("BEAST"), self.PR)))
        rc, out, _ = run(["notes", "--build-json", str(tmp / "build.json"), "--footer"])
        self.assertEqual((rc, out), (0, rp.render_release_footer(notes_build("BEAST"))))
        self.assertEqual(run(["notes", "--build-json", str(tmp / "missing.json")])[0], 2)


class NotesConfig(unittest.TestCase):
    """tools/release-notes.json sorts PRs by the gitmoji that starts the title."""

    def setUp(self):
        path = Path(HERE, "..", "tools", "release-notes.json")
        self.config = json.loads(path.read_text(encoding="utf-8"))

    def category(self, title):
        hits = []
        for cat in self.config["categories"]:
            for rule in cat["rules"]:
                self.assertEqual(rule["on_property"], "title")
                # The action makes a rule's RegExp with flags "gu" unless told; "g" makes test() stateful.
                self.assertEqual(rule["flags"], "u")
                if re.search(rule["pattern"], title):
                    hits.append(cat["title"])
        return hits

    def test_notes_config_categories(self):
        want = {
            "\u2728 Add": "## \u2728 New",
            "\U0001F41B Fix": "## \U0001F41B Fixes",
            "\U0001F691\ufe0f Fix": "## \U0001F41B Fixes",
            "\U0001F484 Look": "## \U0001F484 Look and feel",
            "\U0001F371 Look": "## \U0001F484 Look and feel",
            "\U0001F6B8 Look": "## \U0001F484 Look and feel",
            "\u26a1\ufe0f Speed": "## \u26a1\ufe0f Faster",
            "\u26a1 Speed": "## \u26a1\ufe0f Faster",
            "\U0001F4DD Docs": "## \U0001F4DD Docs",
            "\U0001F4C4 Docs": "## \U0001F4DD Docs",
        }
        for title, cat in want.items():
            with self.subTest(title=title):
                self.assertEqual(self.category(title), [cat])
        for title in ("\u267b\ufe0f Refactor", "\u2697\ufe0f Try", "\U0001F4A1 Comment", "\u2b06\ufe0f Bump",
                      "\U0001F477 CI", "Z3: plain", "Fix \u2728 later"):
            with self.subTest(title=title):
                self.assertEqual(self.category(title), [])

    def test_notes_config_shape(self):
        self.assertNotIn("tag_resolver", self.config)  # fromTag is always passed
        self.assertEqual(self.config["template"],
                         "#{{CHANGELOG}}\n\n## \U0001F527 Under the hood\n\n#{{UNCATEGORIZED}}")
        # The action runs in COMMIT mode: 4 of the 5 repos rewrote history after merging, so most
        # PRs' merge commits are not on main and PR mode would drop them. Squash subjects end in (#N).
        self.assertEqual(self.config["commit_template"], "- #{{TITLE}}")
        self.assertNotIn("pr_template", self.config)
        self.assertEqual(self.config["empty_template"], "- No changes")
        self.assertEqual(self.config["max_pull_requests"], 1000)


if __name__ == "__main__":
    unittest.main()
