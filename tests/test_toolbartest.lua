-- Test ToolbarTest: its script is on the park page's list only.
--
-- Usage: lua5.3 tests/test_toolbartest.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/ToolbarTest/Main/"
local check = G.check

G.reset()
G.start({ "BEAST", "ToolbarTest" })
local tRec = require("BEAST.Core").Mod("ToolbarTest")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.1.0", "ToolbarTest is registered and ready")
check(G.tOverlays.ToolbarTestUI and G.tOverlays.ToolbarTestUI.bMapped, "its overlay is mapped")
local Swap = require("BEAST.Swap")
local tPark = Swap.ListFor("park", "push")
check(#tPark.mods == 1 and tPark.mods[1].scripts[1] == "js/mods/toolbartest/park.js", "the park page's list has its park script")
check(#Swap.ListFor("hub", "push").mods == 0, "it has nothing on the hub page's list")

G.done("toolbartest")
