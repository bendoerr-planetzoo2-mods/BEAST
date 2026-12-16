-- Test SettingsTest: it logs its settings, BEAST's pause, and every change to them.
--
-- Usage: lua5.3 tests/test_settingstest.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/SettingsTest/Main/"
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
check(lines("reads mode calm, level 3, loud false; BEAST's action pause 1.5 s") == 1, "SettingsTest reads its defaults and BEAST's pause")
local Settings = require("BEAST.Settings")
Settings.Set("SettingsTest", "level", 7)
Settings.Set("BEAST", "actionPause", 0.2)
check(lines("own setting changed: level = 7") == 1, "it hears its own change")
check(lines("BEAST's setting changed: actionPause = 1") == 1, "it hears BEAST's change, kept to at least 1 s")

G.done("settingstest")
