-- Test PanelHookTest: its overlay loads, and its script is on the hub page's list.
--
-- Usage: lua5.3 tests/test_panelhooktest.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/PanelHookTest/Main/"
local check = G.check

G.reset()
G.start({ "BEAST", "PanelHookTest" })
local Core = require("BEAST.Core")
local tRec = Core.Mod("PanelHookTest")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.1.0", "PanelHookTest is registered and ready")
check(G.tOverlays.PanelHookTestUI and G.tOverlays.PanelHookTestUI.bMapped, "its overlay is mapped")
local tList = require("BEAST.Swap").ListFor("hub", "push")
check(#tList.mods == 1 and tList.mods[1].name == "PanelHookTest" and tList.mods[1].scripts[1] == "js/mods/panelhooktest/hub.js",
	"the hub page's list has its hub script")
check(#require("BEAST.Swap").ListFor("park", "push").mods == 0, "it has nothing on the park page's list")

G.done("panelhooktest")
