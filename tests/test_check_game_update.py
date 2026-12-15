"""Offline test of tools/check_game_update.py (phase 1 plan step 10; spec 4.19), on two small made-up packs.

Run from the repo root with any Python 3:  python tests/test_check_game_update.py
"""
import contextlib
import io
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


# the game variables BEAST's fieldkit.css reads, all defined in Shared.css at build 27123509 (checked with
# missing_variables against that pack); a new one is added here once checked the same way
GAME_VARIABLES = frozenset({
    "black-triplet",
    "blue",
    "brown",
    "brown-filter",
    "brown-triplet",
    "brown20-filter",
    "green",
    "negative",
    "outlineDark-triplet",
    "outlineLight-triplet",
    "pink",
    "pink-triplet",
    "pinkDark",
    "pinkLight",
    "positive",
    "warning",
    "white",
    "white-filter",
    "white-triplet",
    "whiteBrown10",
    "whiteBrown20",
    "whiteDisabled",
    "workshop",
})

def write(root, rel, text):
    path = os.path.join(root, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def write_bytes(root, rel, data):
    path = os.path.join(root, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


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

    def test_field_kit_variables_must_exist_in_shared_css(self):
        css = os.path.join(self.tmp.name, "fieldkit.css")
        write(self.tmp.name, "fieldkit.css",
              ":root { --beast-ink: #000; }\n/* var(--in-a-comment) */\n"
              ".a { color: var(--brown); background-color: rgba(var(--pink-triplet), 0.2); }\n"
              ".b { color: var(--beast-ink); filter: var(--brown-filter); }\n")
        self.assertIsNone(cgu.missing_variables(self.new, css), "no Shared.css in the pack: not checked here")
        write(self.new, cgu.SHARED_CSS, ":root {\n  --brown: #725B4A;\n  --brown-filter: x;\n  --pink-triplet: 231, 124, 152;\n}\n")
        self.assertEqual(cgu.missing_variables(self.new, css), [], "BEAST's own and commented ones aside")
        write(self.new, cgu.SHARED_CSS, ":root {\n  --brown: #725B4A;\n  --brown-filter: x;\n}\n")
        self.assertEqual(cgu.missing_variables(self.new, css), ["pink-triplet"])
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(cgu.main(["--old", self.new, "--new", self.new, "--pages", self.pages, "--fieldkit", css]), 1,
                             "a missing variable fails the check, every file the same")
        self.assertIn("--pink-triplet", out.getvalue())

    def test_beast_field_kit_reads_only_game_variables(self):
        """Every var() in BEAST's own fieldkit.css is defined by fieldkit.css or the game, checked against the game's
        variable names recorded here; run the check against a real pack for the full list."""
        with open(cgu.DEFAULT_FIELDKIT, encoding="utf-8") as f:
            css = cgu.COMMENT.sub("", f.read())
        self.assertEqual(sorted(set(cgu.VAR_USE.findall(css)) - set(cgu.VAR_DEF.findall(css)) - GAME_VARIABLES), [])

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

    # issue #61: a Lua module is judged by its bytecode (<path>.bin) when both packs have it, because the
    # decompiled text both changes without a bytecode change (decompiler noise) and can stay the same across one.
    def basis(self):
        return {name: (result, how) for name, _, result, how in cgu.compare_detailed(self.old, self.new, self.pages)}

    def test_same_text_different_bytecode_is_changed(self):
        # the miss: luadec can print two different bytecodes as the same text (e.g. a line-info-only change)
        for root, code in ((self.old, b"\x1bLua\x53 v1"), (self.new, b"\x1bLua\x53 v2")):
            write_bytes(root, "lua/GameMain/ui2.viewwrapper.lua.bin", code)
        self.assertEqual(self.results()["UI2.ViewWrapper"], "changed")
        self.assertEqual(self.basis()["UI2.ViewWrapper"], ("changed", "bytecode"))

    def test_different_text_same_bytecode_is_same(self):
        # the noise: the same bytecode decompiled differently by a re-export
        for root in (self.old, self.new):
            write_bytes(root, "lua/Content0/ui.controllers.frontendui.lua.bin", b"\x1bLua\x53 same")
        self.assertEqual(self.results()["UI.Controllers.FrontEndUI"], "same")
        self.assertEqual(self.basis()["UI.Controllers.FrontEndUI"], ("same", "bytecode"))
        self.assertEqual(cgu.main(["--old", self.old, "--new", self.old, "--pages", self.pages]), 0)

    def test_a_bin_missing_from_one_pack_falls_back_to_text_and_says_so(self):
        write_bytes(self.old, "lua/Content0/ui.controllers.frontendui.lua.bin", b"\x1bLua\x53 old only")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            cgu.main(["--old", self.old, "--new", self.new, "--pages", self.pages])
        self.assertIn("text: no bytecode in new", out.getvalue())
        self.assertIn("by decompiled text", out.getvalue())
        self.assertEqual(self.basis()["UI.Controllers.FrontEndUI"], ("changed", "text: no bytecode in new"))
        self.assertEqual(self.basis()["UI2.ViewWrapper"], ("same", "text: no bytecode in either"))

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
