"""Test the bare-global check in tools/build_pack.py on small Lua files.

Usage:
  python tests/test_build_pack.py [LUAC]   (default luac5.3; locally cobra-tools' luac.exe)
"""
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import build_pack as bp  # noqa: E402

LUAC = sys.argv.pop(1) if len(sys.argv) > 1 else "luac5.3"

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
        self.assertEqual(unsafe(text + "print(t)\n"), ["(unnamed: the function has over 256 constants)"])
        self.assertEqual(unsafe(text + "x = t\n"), ["(unnamed: the function has over 256 constants)"])

    def test_ENV_and_upvalue_tables_are_not_globals(self):
        self.assertEqual(unsafe("local global = _G\nlocal M = global.module(...)\nlocal e = _ENV\n"
                                "local t = {x = 1}\nM.f = function() return t.x, e end\n"), [])


if __name__ == "__main__":
    unittest.main()
