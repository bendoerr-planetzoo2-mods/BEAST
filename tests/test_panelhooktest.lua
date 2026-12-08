-----------------------------------------------------------------------
--  Offline test of PanelHookTest (lab/p4/PanelHookTest; Trade Center
--  Master release 1 plan B3) with BEAST: it registers, its overlay
--  loads, and its hub script is on the hub page's list.
--  Run from the repo root:  lua.exe tests\test_panelhooktest.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/p4/PanelHookTest/Main/"
local check = G.check

G.reset()
G.start({ "BEAST", "PanelHookTest" })
local Core = require("BEAST.Core")
local tRec = Core.Mod("PanelHookTest")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.1.0", "PanelHookTest registered and ready")
check(G.tOverlays.PanelHookTestUI and G.tOverlays.PanelHookTestUI.bMapped, "its overlay mapped")
local tList = require("BEAST.Swap").ListFor("hub", "push")
check(#tList.mods == 1 and tList.mods[1].name == "PanelHookTest" and tList.mods[1].scripts[1] == "js/mods/panelhooktest/hub.js",
	"its hub script on the hub page's list")
check(#require("BEAST.Swap").ListFor("park", "push").mods == 0, "nothing on the park page")

G.done("panelhooktest")
