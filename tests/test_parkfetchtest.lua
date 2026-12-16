-- Test ParkFetchTest: its script is on the park page's list.
--
-- Usage: lua5.3 tests/test_parkfetchtest.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/ParkFetchTest/Main/"
local check = G.check

G.reset()
G.start({ "BEAST", "ParkFetchTest" })
local tRec = require("BEAST.Core").Mod("ParkFetchTest")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.1.0", "ParkFetchTest is registered and ready")
local tPark = require("BEAST.Swap").ListFor("park", "push")
check(#tPark.mods == 1 and tPark.mods[1].scripts[1] == "js/mods/parkfetchtest/park.js", "the park page's list has its park script")

G.done("parkfetchtest")
