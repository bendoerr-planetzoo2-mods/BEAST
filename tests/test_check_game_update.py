"""Offline test of tools/check_game_update.py (phase 1 plan step 10; spec 4.19), on two small made-up packs.

Run from the repo root with any Python 3:  python tests/test_check_game_update.py
"""
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import check_game_update as cgu  # noqa: E402

PAGES = '''
Pages.tPages = {
	{ sWhere = "hub", sAddress = "x", sController = "UI.Controllers.FrontEndUI", sGameFile = "ui/Frontend.html", sEntryScript = "ui/js/project/apps/Frontend.js" },
}
Pages.tHooks = {
	{ sModule = "UI2.ViewWrapper", sFunc = "Load" },
	{ sModule = "UI.Controllers.FrontEndUI", sFunc = "Load" },
}
Pages.tDepends = { { sModule = "Database.Main", sWhy = "x" } }
Pages.tPageFiles = { { sFile = "ui/js/common/lib/preact.js", sWhy = "x" } }
'''


def write(root, rel, text):
    path = os.path.join(root, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def lua(build, body):
    return (f"-- Decompiled using luadec 2.2 rev:  for Lua 5.3\n"
            f"-- Command line: C:\\packs\\pz2-game-source-{build}\\lua\\GameMain\\x.lua.bin \n\n{body}")


class CheckGameUpdate(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        self.old, self.new = os.path.join(t, "old"), os.path.join(t, "new")
        self.pages = os.path.join(t, "beast.pages.lua")
        write(t, "beast.pages.lua", PAGES)
        for root, build in ((self.old, "1"), (self.new, "2")):
            write(root, "MANIFEST.json", '{"steam_build": "%s"}' % build)
            write(root, "lua/GameMain/ui2.viewwrapper.lua", lua(build, "ViewWrapper.Load = function() end\n"))
            write(root, "lua/GameMain/database.main.lua", lua(build, "Main.CallOnContent = function() end\n"))
            write(root, "ui/Frontend.html", "<script></script>\n")
            write(root, "ui/js/project/apps/Frontend.js", "import x;\n")
        write(self.old, "lua/Content0/ui.controllers.frontendui.lua", lua("1", "FrontEndUI.Init = 1\n"))
        write(self.new, "lua/Content0/ui.controllers.frontendui.lua", lua("2", "FrontEndUI.Init = 2\n"))
        write(self.old, "ui/js/common/lib/preact.js", "export const options = {};\n")

    def tearDown(self):
        self.tmp.cleanup()

    def results(self):
        return {name: result for name, _, result in cgu.compare(self.old, self.new, self.pages)}

    def test_list_comes_from_beast_pages(self):
        modules, files = cgu.dependencies(self.pages)
        self.assertEqual(modules, ["UI.Controllers.FrontEndUI", "UI2.ViewWrapper", "Database.Main"])
        self.assertEqual(files, ["ui/Frontend.html", "ui/js/project/apps/Frontend.js", "ui/js/common/lib/preact.js"])

    def test_headers_alone_are_not_a_change(self):
        r = self.results()
        self.assertEqual(r["UI2.ViewWrapper"], "same")
        self.assertEqual(r["Database.Main"], "same")
        self.assertEqual(r["ui/Frontend.html"], "same")

    def test_a_real_change_and_a_missing_file(self):
        r = self.results()
        self.assertEqual(r["UI.Controllers.FrontEndUI"], "changed")
        self.assertEqual(r["ui/js/common/lib/preact.js"], "missing in new")

    def test_a_moved_module(self):
        os.remove(os.path.join(self.new, "lua/GameMain/database.main.lua"))
        write(self.new, "lua/Content1/database.main.lua", lua("2", "Main.CallOnContent = function() end\n"))
        self.assertTrue(self.results()["Database.Main"].startswith("changed (moved from lua/GameMain/"))

    def test_exit_codes(self):
        self.assertEqual(cgu.main(["--old", self.old, "--new", self.new, "--pages", self.pages]), 1)
        self.assertEqual(cgu.main(["--old", self.old, "--new", self.old, "--pages", self.pages]), 0)
        self.assertEqual(cgu.main(["--old", self.old, "--new", os.path.join(self.tmp.name, "nope"), "--pages", self.pages]), 2)

    def test_a_mods_own_modules(self):
        # --module: a module a mod hooks joins the comparison (phase 2 plan G11)
        write(self.old, "lua/Content0/managers.testmanager.lua", lua("1", "M.Advance = 1\n"))
        write(self.new, "lua/Content0/managers.testmanager.lua", lua("2", "M.Advance = 2\n"))
        r = {name: result for name, _, result in cgu.compare(self.old, self.new, self.pages, ["Managers.TestManager", "UI2.ViewWrapper"])}
        self.assertEqual(r["Managers.TestManager"], "changed")
        self.assertEqual(list(r).count("UI2.ViewWrapper"), 1)
        self.assertEqual(cgu.main(["--old", self.old, "--new", self.old, "--pages", self.pages, "--module", "Managers.TestManager"]), 0)

    def test_beast_pages_lists_every_hook(self):
        # the real data module: every hooked module and the page files are in the list
        modules, files = cgu.dependencies(cgu.DEFAULT_PAGES)
        for m in ("UI2.ViewWrapper", "UI.Controllers.FrontEndUI", "UI.Controllers.HUDUI", "Game.GameScript", "Database.Main",
                  "Environment.Environment", "GameHelpers.ModeHelper",
                  # the park guard's (phase 4 plan 3.12)
                  "Managers.HeatMapManager", "StartScreen.Shared.StartScreenHUD"):
            self.assertIn(m, modules)
        for f in ("ui/Frontend.html", "ui/HUD.html", "ui/js/common/lib/preact.js"):
            self.assertIn(f, files)


if __name__ == "__main__":
    unittest.main(verbosity=1)
