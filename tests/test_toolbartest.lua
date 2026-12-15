-----------------------------------------------------------------------
--  Offline test of ToolbarTest (lab/p4/ToolbarTest; Zoo Breeding Master
--  release 1 plan B7) with BEAST: it registers, and its park script is on
--  the park page's list and not the hub page's.
--  Run from the repo root:  lua.exe tests\test_toolbartest.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/p4/ToolbarTest/Main/"
local check = G.check

G.reset()
G.start({ "BEAST", "ToolbarTest" })
local tRec = require("BEAST.Core").Mod("ToolbarTest")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.1.0", "ToolbarTest registered and ready")
check(G.tOverlays.ToolbarTestUI and G.tOverlays.ToolbarTestUI.bMapped, "its overlay mapped")
local Swap = require("BEAST.Swap")
local tPark = Swap.ListFor("park", "push")
check(#tPark.mods == 1 and tPark.mods[1].scripts[1] == "js/mods/toolbartest/park.js", "its park script on the park page's list")
check(#Swap.ListFor("hub", "push").mods == 0, "nothing on the hub page")

G.done("toolbartest")
