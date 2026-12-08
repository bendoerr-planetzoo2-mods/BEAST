-----------------------------------------------------------------------
--  Offline test of SettingsTest (lab/p4/SettingsTest; Trade Center
--  Master release 1 plan B2) with BEAST's settings: it reads its defaults
--  and BEAST's action pause at registration, and logs each change it
--  hears, its own and BEAST's.
--  Run from the repo root:  lua.exe tests\test_settingstest.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/p4/SettingsTest/Main/"
local check = G.check

local function lines(sPlain)
	local n = 0
	for _, e in ipairs((require("BEAST.Log").ReadAll())) do
		if e.sSource == "SettingsTest" and string.find(e.sText, sPlain, 1, true) then
			n = n + 1
		end
	end
	return n
end

G.reset()
G.start({ "BEAST", "SettingsTest" })
check(lines("reads mode calm, level 3, loud false; BEAST's action pause 1.5 s") == 1, "it reads its defaults and the pause")
local Settings = require("BEAST.Settings")
Settings.Set("SettingsTest", "level", 7)
Settings.Set("BEAST", "actionPause", 0.2)
check(lines("own setting changed: level = 7") == 1, "it hears its own change")
check(lines("BEAST's setting changed: actionPause = 1") == 1, "and BEAST's, held to the 1 s floor")

G.done("settingstest")
