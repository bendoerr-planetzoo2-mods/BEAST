-----------------------------------------------------------------------
--  Offline test of ParkFetchTest (lab/p4/ParkFetchTest; Zoo Breeding
--  Master release 1 plan B8) with BEAST: it registers, and its park script
--  is on the park page's list.
--  Run from the repo root:  lua.exe tests\test_parkfetchtest.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/p4/ParkFetchTest/Main/"
local check = G.check

G.reset()
G.start({ "BEAST", "ParkFetchTest" })
local tRec = require("BEAST.Core").Mod("ParkFetchTest")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.1.0", "ParkFetchTest registered and ready")
local tPark = require("BEAST.Swap").ListFor("park", "push")
check(#tPark.mods == 1 and tPark.mods[1].scripts[1] == "js/mods/parkfetchtest/park.js", "its park script on the park page's list")

G.done("parkfetchtest")
