local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/PanelHookTest/Main/"
local check = G.check

G.reset()
G.start({ "BEAST", "PanelHookTest" })
local Core = require("BEAST.Core")
local tRec = Core.Mod("PanelHookTest")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.2.0", "PanelHookTest is registered and ready")
check(G.tOverlays.PanelHookTestUI and G.tOverlays.PanelHookTestUI.bMapped, "its overlay is mapped")
local tList = require("BEAST.Swap").ListFor("hub", "push")
check(#tList.mods == 1 and tList.mods[1].name == "PanelHookTest" and tList.mods[1].scripts[1] == "js/mods/panelhooktest/hub.js",
	"the hub page's list has its hub script")
local tPark = require("BEAST.Swap").ListFor("park", "push")
check(#tPark.mods == 1 and tPark.mods[1].scripts[1] == "js/mods/panelhooktest/hub.js", "the park page's list has the same script")

G.done("panelhooktest")
