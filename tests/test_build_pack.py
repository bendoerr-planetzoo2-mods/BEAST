"""Test tools/build_pack.py: its bare-global check on small Lua files, and its DLL step with a stand-in compiler.

Usage:
  python tests/test_build_pack.py [LUAC]   (default luac5.3; locally cobra-tools' luac.exe)
"""
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import build_pack as bp  # noqa: E402

LUAC = sys.argv.pop(1) if len(sys.argv) > 1 else "luac5.3"

UNNAMED = "(unnamed: _ENV[k], or a name past the function's 256th constant)"
MANY_CONSTANTS = "local t = {\n" + "".join(f'  "k{i}",\n' for i in range(300)) + "}\n"


def unsafe(text):
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "probe.lua")
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
        proc = subprocess.run([LUAC, "-l", "-p", path], capture_output=True, text=True, check=True)
    return sorted(bp.unsafe_globals(proc.stdout))


class UnsafeGlobals(unittest.TestCase):
    def test_clean_file(self):
        self.assertEqual(unsafe("local global = _G\nlocal pcall = global.pcall\nlocal M = module(...)\n"
                                "M.Go = function() return pcall(function() end) end\n"), [])

    def test_bare_globals_after_module(self):
        self.assertEqual(unsafe("local M = module(...)\nprint(1)\nM.Go = function() return os.time() end\n"),
                         ["os", "print"])

    def test_G_after_module(self):
        self.assertEqual(unsafe("local M = module(...)\nlocal g = _G\n"), ["_G"])

    def test_G_after_module_taken_through_a_local(self):
        self.assertEqual(unsafe("local global = _G\nlocal module = global.module\nlocal M = module(...)\n"
                                "local g = _G\n"), ["_G"])

    def test_global_past_256_constants(self):
        text = "local global = _G\nlocal M = global.module(...)\n" + MANY_CONSTANTS
        self.assertEqual(unsafe(text + "print(t)\n"), [UNNAMED])
        self.assertEqual(unsafe(text + "x = t\n"), [UNNAMED])

    def test_ENV_and_upvalue_tables_are_not_globals(self):
        self.assertEqual(unsafe("local global = _G\nlocal M = global.module(...)\nlocal e = _ENV\n"
                                "local t = {x = 1}\nM.f = function(k) return t.x, t[k], e end\n"), [])

    def test_ENV_indexed_by_a_variable(self):
        self.assertEqual(unsafe("local global = _G\nlocal M = global.module(...)\n"
                                "M.f = function(k) return _ENV[k] end\n"), [UNNAMED])


class CompileNative(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.src, self.tmp, self.out = self.root / "native", self.root / "tmp", self.root / "out"
        self.src.mkdir()
        self.tmp.mkdir()
        (self.src / "genes.pas").write_text("library genes;")

    def build(self, returncode=0, writes=True, found="fpc.exe"):
        def fpc(cmd, **_):
            self.cmd = [str(c) for c in cmd]
            target = next(Path(c[2:]) for c in self.cmd if c.startswith("-o"))
            if writes:
                target.write_bytes(b"MZ")
                target.with_suffix(".o").write_bytes(b"object")
            return subprocess.CompletedProcess(cmd, returncode, "Fatal: Syntax error", "")

        with mock.patch.object(bp.shutil, "which", return_value=found), \
                mock.patch.object(bp.subprocess, "run", fpc), mock.patch.object(bp.sys, "stderr") as err:
            try:
                bp.compile_native("fpc", bp.native_files(self.src), self.out, self.tmp)
            finally:
                self.shown = "".join(c.args[0] for c in err.write.call_args_list)

    def test_only_the_dll_reaches_the_build(self):
        self.build()
        self.assertEqual([f.name for f in self.out.iterdir()], ["genes.dll"])
        self.assertEqual([f.name for f in self.src.iterdir()], ["genes.pas"])
        self.assertIn("-Px86_64", self.cmd)

    def test_a_compile_error_stops_the_build(self):
        with self.assertRaisesRegex(SystemExit, "does not compile genes.pas"):
            self.build(returncode=1, writes=False)
        self.assertIn("Syntax error", self.shown)

    def test_a_failing_compiler_that_still_writes_a_dll_stops_the_build(self):
        with self.assertRaisesRegex(SystemExit, "does not compile genes.pas"):
            self.build(returncode=1)

    def test_a_missing_dll_stops_the_build(self):
        with self.assertRaisesRegex(SystemExit, "does not compile genes.pas"):
            self.build(writes=False)

    def test_a_missing_compiler_stops_the_build(self):
        with self.assertRaisesRegex(SystemExit, "fpc not found: genes.pas needs"):
            self.build(found=None)

    def test_a_pack_without_a_native_folder_has_no_sources(self):
        self.assertEqual(bp.native_files(self.root / "none"), [])


if __name__ == "__main__":
    unittest.main()
