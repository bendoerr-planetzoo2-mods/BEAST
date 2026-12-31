"""Test tools/check_version_bumps.py on small made-up repos.

Usage:
  python tests/test_check_version_bumps.py [LUA]   (default lua5.3; the interpreter, not luac)
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import check_version_bumps as cvb  # noqa: E402

LUA = sys.argv.pop(1) if len(sys.argv) > 1 else "lua5.3"
TOOL = os.path.join(HERE, "..", "tools", "check_version_bumps.py")

CORE = "packs/BEAST/Main/beast.core.lua"
JS = "packs/BEAST/UI/UIGameface/js/beast/beast.js"

# Reads the version the way the real suites will: from the files, never typed.
GREEN = """
local a = io.open("packs/BEAST/Main/beast.core.lua"):read("a"):match('VERSION%s*=%s*"([%d.]+)"')
local b = io.open("packs/BEAST/UI/UIGameface/js/beast/beast.js"):read("a"):match("VERSION = '([%d.]+)'")
if a == nil or a ~= b then
	print("FAIL: the two VERSION lines differ: " .. tostring(a) .. " " .. tostring(b))
	os.exit(1)
end
print("ok " .. a)
"""

# Types today's version, as the old suites did.
TYPED = """
assert(io.open("packs/BEAST/Main/beast.core.lua"):read("a"):find('"1.1.0"', 1, true))
"""

# Prints a FAIL line and exits 1, as G.done does.
FAIL_LINE = """
print("ok one")
print("FAIL: planted failure")
os.exit(1)
"""

# A companion must sign up with the running major.
COMPANION = """
local v = io.open("packs/BEAST/Main/beast.core.lua"):read("a"):match('VERSION%s*=%s*"(%d+)%.')
local n = io.open("packs/Comp/Main/database.compluadatabase.lua"):read("a"):match('needsBEAST = "(%d+)%.')
if v ~= n then
	print("FAIL: BEAST " .. tostring(v) .. ".x refuses Comp, which needs " .. tostring(n) .. ".x")
	os.exit(1)
end
"""


# On the minor leg, waits for the test to see the patch leg's line.
WAITS_ON_MINOR = """
local v = io.open("packs/BEAST/Main/beast.core.lua"):read("a"):match('VERSION%s*=%s*"([%d.]+)"')
if v == "1.2.0" then
	local sFlag = os.getenv("BUMP_TEST_FLAG")
	while io.open(sFlag) == nil do end
end
"""

# Bytes that are text in neither UTF-8 nor cp1252.
NOT_TEXT = """
io.write("\\129\\255\\n")
"""


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def make_repo(root, core='local VERSION  = "1.1.0"', js="export const VERSION = '1.1.0';", suites=None,
              companions=None):
    root = Path(root)
    companions = companions or {}
    write(root / CORE, "-- BEAST\n" + core + "\nreturn VERSION\n")
    write(root / JS, "// BEAST\n" + js + "\n")
    dirs = " ".join(["packs/BEAST"] + ["packs/" + name for name in companions])
    write(root / ".github/workflows/release.yml", "jobs:\n  release:\n    with:\n      packs: " + dirs + "\n")
    for name, needs in companions.items():
        write(root / "packs" / name / "Main" / ("database." + name.lower() + "luadatabase.lua"),
              'return { name = "' + name + '", needsBEAST = "' + needs + '" }\n')
    for name, text in (suites if suites is not None else {"test_ok.lua": GREEN}).items():
        write(root / "tests" / name, text)
    subprocess.run(["git", "init", "-q", str(root)], check=True)
    subprocess.run(["git", "-C", str(root), "add", "-A"], check=True)
    return root


def run(root, *extra):
    proc = subprocess.run([sys.executable, TOOL, "--repo", str(root), "--lua", LUA, *extra],
                          capture_output=True, text=True)
    return proc.returncode, proc.stdout + proc.stderr


def tree_hashes(root):
    files = subprocess.run(["git", "-C", str(root), "ls-files", "-z"], capture_output=True, text=True,
                           check=True).stdout.split("\0")
    return {f: hashlib.sha256((Path(root) / f).read_bytes()).hexdigest() for f in files if f}


class NextVersions(unittest.TestCase):
    def test_next_versions(self):
        self.assertEqual(cvb.next_versions("1.1.0"), {"patch": "1.1.1", "minor": "1.2.0", "major": "2.0.0"})
        self.assertEqual(cvb.next_versions("1.9.9"), {"patch": "1.9.10", "minor": "1.10.0", "major": "2.0.0"})


class Refusals(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name) / "repo"

    def tearDown(self):
        self.tmp.cleanup()

    def test_refuses_when_a_version_line_is_missing(self):
        make_repo(self.root, core='local CORE_VERSION = "1.1.0"')
        rc, out = run(self.root)
        self.assertEqual(rc, 2, out)
        self.assertIn("beast.core.lua", out)

    def test_refuses_two_version_lines(self):
        make_repo(self.root, core='local VERSION  = "1.1.0"\nlocal VERSION  = "1.1.0"')
        rc, out = run(self.root)
        self.assertEqual(rc, 2, out)
        self.assertIn("beast.core.lua", out)

    def test_accepts_realigned_spacing(self):
        make_repo(self.root, core='local VERSION = "1.1.0"')
        rc, out = run(self.root)
        self.assertEqual(rc, 0, out)
        self.assertIn("patch 1.1.1: 1 Lua suites, 0 failed", out)

    def test_refuses_when_the_files_disagree(self):
        make_repo(self.root, js="export const VERSION = '1.1.1';")
        rc, out = run(self.root)
        self.assertEqual(rc, 2, out)
        self.assertIn("1.1.1", out)

    def test_refuses_an_untracked_suite(self):
        make_repo(self.root)
        write(self.root / "tests" / "test_new.lua", GREEN)
        rc, out = run(self.root)
        self.assertEqual(rc, 2, out)
        self.assertIn("tests/test_new.lua", out)

    def test_refuses_node_without_page_tests(self):
        make_repo(self.root)
        rc, out = run(self.root, "--node", "node")
        self.assertEqual(rc, 2, out)
        self.assertIn(".test.mjs", out)


class Legs(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name) / "repo"

    def tearDown(self):
        self.tmp.cleanup()

    def test_green_when_suites_read_the_version(self):
        make_repo(self.root)
        rc, out = run(self.root)
        self.assertEqual(rc, 0, out)
        for line in ("patch 1.1.1: 1 Lua suites, 0 failed", "minor 1.2.0: 1 Lua suites, 0 failed",
                     "major 2.0.0: 1 Lua suites, 0 failed"):
            self.assertIn(line, out)

    def test_red_when_a_suite_types_the_version(self):
        make_repo(self.root, suites={"test_ok.lua": GREEN, "test_typed.lua": TYPED, "test_failline.lua": FAIL_LINE})
        rc, out = run(self.root)
        self.assertEqual(rc, 1, out)
        for leg in ("patch 1.1.1", "minor 1.2.0", "major 2.0.0"):
            line = next((l for l in out.splitlines() if l.startswith(leg + ":")), "")
            self.assertIn("2 failed", line, out)
            self.assertIn("test_typed", line, out)
        self.assertIn("assertion failed", out)
        self.assertIn("FAIL: planted failure", out)
        self.assertNotIn("ok one", out)

    def test_major_leg_edits_companions(self):
        make_repo(self.root, suites={"test_ok.lua": GREEN, "test_comp.lua": COMPANION}, companions={"Comp": "1.0"})
        comp = "packs/Comp/Main/database.compluadatabase.lua"
        major = Path(self.tmp.name) / "major"
        patch = Path(self.tmp.name) / "patch"
        shutil.copytree(self.root, major)
        shutil.copytree(self.root, patch)
        self.assertIn(comp, cvb.bump_tree(major, "1.1.0", "2.0.0", True))
        self.assertIn('needsBEAST = "2.0"', (major / comp).read_text(encoding="utf-8"))
        self.assertNotIn(comp, cvb.bump_tree(patch, "1.1.0", "1.1.1", False))
        self.assertIn('needsBEAST = "1.0"', (patch / comp).read_text(encoding="utf-8"))
        self.assertIn('"1.1.1"', (patch / CORE).read_text(encoding="utf-8"))
        rc, out = run(self.root)
        self.assertEqual(rc, 0, out)

    def test_prints_each_leg_as_it_ends(self):
        make_repo(self.root, suites={"test_ok.lua": GREEN, "test_wait.lua": WAITS_ON_MINOR})
        flag = Path(self.tmp.name) / "patch-leg-seen"
        env = dict(os.environ, BUMP_TEST_FLAG=str(flag))
        env.pop("PYTHONUNBUFFERED", None)
        proc = subprocess.Popen([sys.executable, TOOL, "--repo", str(self.root), "--lua", LUA,
                                 "--legs", "patch,minor", "--timeout", "20"],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env)
        first = proc.stdout.readline()
        flag.write_text("")
        rest = proc.stdout.read()
        proc.wait()
        self.assertIn("patch 1.1.1: 2 Lua suites, 0 failed", first, first + rest)
        self.assertNotIn("timed out", rest, "the patch leg's line came out only when the guard exited")
        self.assertEqual(proc.returncode, 0, first + rest)

    def test_survives_output_that_is_not_text(self):
        make_repo(self.root, suites={"test_ok.lua": GREEN, "test_bytes.lua": NOT_TEXT})
        rc, out = run(self.root, "--legs", "patch")
        self.assertEqual(rc, 0, out)
        self.assertIn("patch 1.1.1: 2 Lua suites, 0 failed", out)

    def test_leaves_the_tree_untouched(self):
        make_repo(self.root, suites={"test_ok.lua": GREEN, "test_typed.lua": TYPED})
        before = tree_hashes(self.root)
        status = self.status()
        rc, out = run(self.root)
        self.assertEqual(rc, 1, out)
        self.assertEqual(tree_hashes(self.root), before)
        self.assertEqual(self.status(), status)

    def status(self):
        return subprocess.run(["git", "-C", str(self.root), "status", "--porcelain", "--untracked-files=all"],
                              capture_output=True, text=True, check=True).stdout


if __name__ == "__main__":
    unittest.main()
