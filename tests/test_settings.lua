-- Test BEAST.Settings: mods' settings, BEAST's pause between actions, and listeners for
-- changes.
--
-- Usage: lua5.3 tests/test_settings.lua

local G = dofile("tests/standins.lua")
local check = G.check

local HUB = "coui://UIGameface/Frontend.html"
local FIELDS = {
	{ key = "duration", type = "choice", options = { "longest", "default" }, default = "longest" },
	{ key = "bargainPct", type = "number", default = 30, min = 5, max = 90, help = "Percent under Recommended" },
	{ key = "quiet", type = "boolean", default = false },
}

local tHandles = {}
local tHeard = {}

local function mod(sName, tSettings, fnAfter)
	return G.modPack(function(fnAdd)
		local h = fnAdd({ name = sName, version = "0.1.0", needsBEAST = "0.1", settings = tSettings,
			hub = { scripts = { "js/mods/x/x.js" } } })
		tHandles[sName] = h
		if fnAfter then
			fnAfter(h)
		end
	end)
end

local function controller(sName)
	package.preload[sName] = function() return G.subclass(require("UI2.ViewWrapper")) end
	return require(sName)
end

local function page(sController, sAddress)
	local o = controller(sController):new()
	o:Init({ sViewName = "Test", sViewAddress = sAddress })
	o:_Ready()
	return o
end

local function sent(o, sName)
	local t = {}
	for _, e in ipairs(o.tSent) do
		if e[1] == sName then
			t[#t + 1] = e[2]
		end
	end
	return t
end

local function count(sPlain)
	local n = 0
	for _, e in ipairs((require("BEAST.Log").ReadAll())) do
		if string.find(e.sText, sPlain, 1, true) then
			n = n + 1
		end
	end
	return n
end

local function game(tPacks, fnBefore)
	G.reset()
	tHandles, tHeard = {}, {}
	if fnBefore then
		fnBefore()
	end
	local tNames = { "BEAST" }
	for _, p in ipairs(tPacks) do
		G.addPack(p[1], p[2])
		tNames[#tNames + 1] = p[1]
	end
	G.start(tNames)
	return require("BEAST.Settings")
end

-- Settings start at their defaults
local Settings = game({ { "Tcm", mod("Tcm", FIELDS) }, { "Plain", mod("Plain", nil) } })
local h = tHandles.Tcm
check(h.settings ~= nil and h.beastSettings ~= nil, "a mod with settings can read its own and BEAST's")
check(tHandles.Plain.settings == nil and tHandles.Plain.beastSettings ~= nil, "a mod without settings can still read BEAST's")
check(h.settings.Get("duration") == "longest" and h.settings:Get("bargainPct") == 30 and h.settings.Get("quiet") == false, "settings start at their defaults, read with . or :")
check(h.beastSettings.Get("actionPause") == 1.5, "BEAST's pause starts at 1.5 s")
check(tHandles.Plain.beastSettings:Get("actionPause") == 1.5, "every mod reads the same pause")
check(h.settings.Get("nope") == nil, "an unknown setting is nil")

-- The pause stays between 1 and 10 s, and a value of the wrong type is refused
check(Settings.Set("BEAST", "actionPause", 0.5) == true and Settings.Get("BEAST", "actionPause") == 1, "the pause is never under 1 s")
check(Settings.Set("BEAST", "actionPause", 25) == true and Settings.Get("BEAST", "actionPause") == 10, "the pause is at most 10 s")
check(Settings.Set("BEAST", "actionPause", 2) == true and h.beastSettings.Get("actionPause") == 2, "a pause of 2 s is kept")
local bOk, sWhy = Settings.Set("Tcm", "duration", "forever")
check(bOk == nil and string.find(sWhy, "one of longest, default", 1, true) ~= nil, "a choice must be one of its options")
bOk, sWhy = Settings.Set("Tcm", "bargainPct", "30")
check(bOk == nil and string.find(sWhy, "takes a number", 1, true) ~= nil, "a number setting refuses text")
bOk = Settings.Set("Tcm", "quiet", 1)
check(bOk == nil and Settings.Get("Tcm", "quiet") == false, "a boolean setting refuses 1")
bOk, sWhy = Settings.Set("Nobody", "x", 1)
check(bOk == nil and sWhy == "no settings for Nobody", "a name without settings is refused")
check(Settings.Set("Tcm", "bargainPct", 0 / 0) == nil, "NaN is refused")

-- A change reaches the mod and the open pages
Settings = game({ { "Tcm", mod("Tcm", FIELDS, function(hh)
	hh.settings.OnChange(function(k, v) tHeard[#tHeard + 1] = "own:" .. k .. "=" .. tostring(v) end)
	hh.beastSettings:OnChange(function(k, v) tHeard[#tHeard + 1] = "beast:" .. k .. "=" .. tostring(v) end)
end) } })
local oHub = page("UI.Controllers.FrontEndUI", HUB)
local tList = sent(oHub, "BEAST_List")[1]
check(type(tList.settings) == "table" and tList.settings[1].owner == "BEAST" and tList.settings[2].owner == "Tcm", "the page's list has BEAST's settings, then the mod's")
check(tList.settings[1].values.actionPause == 1.5 and tList.settings[1].fields[1].min == 1 and tList.settings[1].fields[1].max == 10, "it has BEAST's pause and its limits")
check(tList.settings[2].values.duration == "longest" and tList.settings[2].fields[2].help == "Percent under Recommended", "it has the mod's values and fields")
Settings.Set("Tcm", "bargainPct", 40)
Settings.Set("BEAST", "actionPause", 1.2)
check(table.concat(tHeard, ",") == "own:bargainPct=40,beast:actionPause=1.2", "each listener hears the changes it asked for")
local tPush = sent(oHub, "BEAST_Settings")
check(#tPush == 2 and tPush[1].owner == "Tcm" and tPush[1].key == "bargainPct" and tPush[1].value == 40
	and tPush[2].owner == "BEAST" and tPush[2].value == 1.2, "the hub page gets both changes")
tHeard = {}
Settings.Set("Tcm", "bargainPct", 40)
check(#tHeard == 0 and #sent(oHub, "BEAST_Settings") == 2, "setting the same value again changes nothing")
check(count("setting bargainPct = 40") == 1, "a change is logged once")

-- Listeners stop after 3 errors, while mods are off, and when their mod is dropped
local nFails = 0
local fnStop
Settings = game({ { "Tcm", mod("Tcm", FIELDS, function(hh)
	hh.settings.OnChange(function() nFails = nFails + 1; error("bad") end)
	fnStop = hh.settings.OnChange(function(k) tHeard[#tHeard + 1] = k end)
end) } })
for i = 1, 4 do
	Settings.Set("Tcm", "bargainPct", 10 + i)
end
check(nFails == 3 and count("settings listener switched off for this run: 3 errors") == 1, "a listener that throws is switched off after 3 errors")
check(#tHeard == 4, "the other listener hears all four changes")
fnStop()
Settings.Set("Tcm", "bargainPct", 50)
check(#tHeard == 4, "a removed listener hears nothing more")
check(tHandles.Tcm.settings.OnChange("not a function") == false, "OnChange needs a function")
local nTwice = 0
local fnTwice = function() nTwice = nTwice + 1 end
tHandles.Tcm.settings.OnChange(fnTwice)
tHandles.Tcm.settings:OnChange(fnTwice)
Settings.Set("Tcm", "bargainPct", 33)
check(nTwice == 1, "a function added twice is called once")

Settings = game({ { "Tcm", mod("Tcm", FIELDS, function(hh)
	hh.settings.OnChange(function(k) tHeard[#tHeard + 1] = k end)
end) } })
require("BEAST.FailSafe").Stage("e", "a test")
Settings.Set("Tcm", "bargainPct", 60)
check(#tHeard == 0 and Settings.Get("Tcm", "bargainPct") == 60, "while mods are off the value changes, but no listener runs")

local tLate = {}
Settings = game({ { "Late", G.modPack(function(fnAdd)
	local hh = fnAdd({ name = "Late", version = "0.1.0", needsBEAST = "0.1", settings = FIELDS })
	tLate.h = hh
	hh.settings.OnChange(function(k) tHeard[#tHeard + 1] = k end)
	error("throws after registering")
end) } })
Settings.Set("Late", "bargainPct", 70)
check(#tHeard == 0, "a dropped mod hears nothing")
check(tLate.h.settings.OnChange(function() end) == false, "a dropped mod can't listen again")
local bLate, sLate = Settings.Set("Late", "bargainPct", 80)
check(bLate == nil and sLate == "Late was dropped or skipped", "a dropped mod's settings can't be changed")
local bListed = false
for _, t in ipairs(Settings.ListFor()) do
	if t.owner == "Late" then
		bListed = true
	end
end
check(not bListed, "a dropped mod's settings aren't on the page's list")

-- A mod with a bad settings field is skipped, and the log says why
local function skipped(tSettings)
	game({ { "Bad", mod("Bad", tSettings) } })
	local sWhy
	for _, t in ipairs(require("BEAST.Core").Skipped()) do
		if t.sName == "Bad" then
			sWhy = t.sWhy
		end
	end
	return sWhy or ""
end
check(skipped("x"):find("settings is a string", 1, true) ~= nil, "settings must be a list")
check(skipped({ { key = "1x", type = "boolean", default = true } }):find("letters, digits and _", 1, true) ~= nil, "a key must be valid")
check(skipped({ { key = "a", type = "boolean", default = true }, { key = "a", type = "boolean", default = false } }):find("declared twice", 1, true) ~= nil, "two settings can't share a key")
check(skipped({ { key = "a", type = "text", default = "" } }):find("number, choice or boolean", 1, true) ~= nil, "a type must be a known one")
check(skipped({ { key = "a", type = "number", default = 50, min = 0, max = 10 } }):find("outside its min and max", 1, true) ~= nil, "a default must be within its limits")
check(skipped({ { key = "a", type = "choice", options = {}, default = "x" } }):find("needs a list of options", 1, true) ~= nil, "a choice needs options")
check(skipped({ { key = "a", type = "choice", options = { "x" }, default = "y" } }):find("its default is wrong", 1, true) ~= nil, "a choice's default must be one of its options")
check(skipped({ { key = "a", type = "boolean", default = true, colour = "red" } }):find("part BEAST doesn't know: colour", 1, true) ~= nil, "a setting can't have unknown fields")
check(skipped({ { key = "a", type = "number", default = 5, min = 9, max = 1 } }):find("min is over max", 1, true) ~= nil, "min can't be over max")
check(skipped({ pause = { key = "pause", type = "number", default = 2, min = 1, max = 5 } }):find("not keyed by name (pause)", 1, true) ~= nil, "settings can't be keyed by name")
check(skipped({}):find("an empty list", 1, true) ~= nil, "the list can't be empty")
check(skipped({ { key = "a", type = "boolean", default = true }, extra = { key = "b", type = "boolean", default = true } }):find("not keyed by name (extra)", 1, true) ~= nil, "the list can't have named fields as well")
-- Lua can count a table with a hole in two ways, so the reason given can differ
check(skipped({ [1] = { key = "a", type = "boolean", default = true }, [3] = { key = "b", type = "boolean", default = true } }) ~= "", "a list with a gap is skipped")

G.done("settings")
