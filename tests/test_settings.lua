-----------------------------------------------------------------------
--  Offline test of BEAST.Settings (phase 4 plan 5d E4, 3.10; Trade
--  Center Master release 1 plan B2): declared settings and their
--  defaults; BEAST's global action pause (1.5 s, never under 1, at most
--  10); a change heard on the Lua handle and pushed to the open pages;
--  the page's list carrying every owner's fields and values; a bad
--  settings field skipping the mod; listeners off after 3 errors, none
--  while mods are off, none for a dropped mod.
--  Run from the repo root:  lua.exe tests\test_settings.lua
-----------------------------------------------------------------------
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

-----------------------------------------------------------------------
-- 1. Defaults; BEAST's pause; the readers on the handle
-----------------------------------------------------------------------
local Settings = game({ { "Tcm", mod("Tcm", FIELDS) }, { "Plain", mod("Plain", nil) } })
local h = tHandles.Tcm
check(h.settings ~= nil and h.beastSettings ~= nil, "a mod with settings has both readers")
check(tHandles.Plain.settings == nil and tHandles.Plain.beastSettings ~= nil, "a mod without settings still reads BEAST's")
check(h.settings.Get("duration") == "longest" and h.settings:Get("bargainPct") == 30 and h.settings.Get("quiet") == false, "the defaults, dot or colon")
check(h.beastSettings.Get("actionPause") == 1.5, "BEAST's action pause starts at 1.5 s")
check(tHandles.Plain.beastSettings:Get("actionPause") == 1.5, "every mod reads the same pause")
check(h.settings.Get("nope") == nil, "an unknown key: nil")

-----------------------------------------------------------------------
-- 2. The pause's floor and ceiling; types and options
-----------------------------------------------------------------------
check(Settings.Set("BEAST", "actionPause", 0.5) == true and Settings.Get("BEAST", "actionPause") == 1, "never under 1 s")
check(Settings.Set("BEAST", "actionPause", 25) == true and Settings.Get("BEAST", "actionPause") == 10, "at most 10 s")
check(Settings.Set("BEAST", "actionPause", 2) == true and h.beastSettings.Get("actionPause") == 2, "2 s holds")
local bOk, sWhy = Settings.Set("Tcm", "duration", "forever")
check(bOk == nil and string.find(sWhy, "one of longest, default", 1, true) ~= nil, "a choice outside its options is refused")
bOk, sWhy = Settings.Set("Tcm", "bargainPct", "30")
check(bOk == nil and string.find(sWhy, "takes a number", 1, true) ~= nil, "a number setting refuses text")
bOk = Settings.Set("Tcm", "quiet", 1)
check(bOk == nil and Settings.Get("Tcm", "quiet") == false, "a boolean setting refuses 1")
bOk, sWhy = Settings.Set("Nobody", "x", 1)
check(bOk == nil and sWhy == "no settings for Nobody", "an owner with no settings")
check(Settings.Set("Tcm", "bargainPct", 0 / 0) == nil, "NaN refused")

-----------------------------------------------------------------------
-- 3. A change: heard on the Lua handle and pushed to the open pages
-----------------------------------------------------------------------
Settings = game({ { "Tcm", mod("Tcm", FIELDS, function(hh)
	hh.settings.OnChange(function(k, v) tHeard[#tHeard + 1] = "own:" .. k .. "=" .. tostring(v) end)
	hh.beastSettings:OnChange(function(k, v) tHeard[#tHeard + 1] = "beast:" .. k .. "=" .. tostring(v) end)
end) } })
local oHub = page("UI.Controllers.FrontEndUI", HUB)
local tList = sent(oHub, "BEAST_List")[1]
check(type(tList.settings) == "table" and tList.settings[1].owner == "BEAST" and tList.settings[2].owner == "Tcm", "the page's list carries BEAST's settings, then the mod's")
check(tList.settings[1].values.actionPause == 1.5 and tList.settings[1].fields[1].min == 1 and tList.settings[1].fields[1].max == 10, "with BEAST's pause, its floor and ceiling")
check(tList.settings[2].values.duration == "longest" and tList.settings[2].fields[2].help == "Percent under Recommended", "and the mod's values and fields")
Settings.Set("Tcm", "bargainPct", 40)
Settings.Set("BEAST", "actionPause", 1.2)
check(table.concat(tHeard, ",") == "own:bargainPct=40,beast:actionPause=1.2", "each listener hears its own owner's change")
local tPush = sent(oHub, "BEAST_Settings")
check(#tPush == 2 and tPush[1].owner == "Tcm" and tPush[1].key == "bargainPct" and tPush[1].value == 40
	and tPush[2].owner == "BEAST" and tPush[2].value == 1.2, "both pushed to the hub page")
tHeard = {}
Settings.Set("Tcm", "bargainPct", 40)
check(#tHeard == 0 and #sent(oHub, "BEAST_Settings") == 2, "the same value again: no change, no push")
check(count("setting bargainPct = 40") == 1, "a change is logged once")

-----------------------------------------------------------------------
-- 4. Listeners: removable; off after 3 errors; none while mods are off; none for a dropped mod
-----------------------------------------------------------------------
local nFails = 0
local fnStop
Settings = game({ { "Tcm", mod("Tcm", FIELDS, function(hh)
	hh.settings.OnChange(function() nFails = nFails + 1; error("bad") end)
	fnStop = hh.settings.OnChange(function(k) tHeard[#tHeard + 1] = k end)
end) } })
for i = 1, 4 do
	Settings.Set("Tcm", "bargainPct", 10 + i)
end
check(nFails == 3 and count("settings listener switched off for this run: 3 errors") == 1, "a failing listener is off after 3")
check(#tHeard == 4, "the other heard all four")
fnStop()
Settings.Set("Tcm", "bargainPct", 50)
check(#tHeard == 4, "removed, it hears no more")
check(tHandles.Tcm.settings.OnChange("not a function") == false, "OnChange needs a function")
local nTwice = 0
local fnTwice = function() nTwice = nTwice + 1 end
tHandles.Tcm.settings.OnChange(fnTwice)
tHandles.Tcm.settings:OnChange(fnTwice)
Settings.Set("Tcm", "bargainPct", 33)
check(nTwice == 1, "the same function added twice is one listener")

Settings = game({ { "Tcm", mod("Tcm", FIELDS, function(hh)
	hh.settings.OnChange(function(k) tHeard[#tHeard + 1] = k end)
end) } })
require("BEAST.FailSafe").Stage("e", "a test")
Settings.Set("Tcm", "bargainPct", 60)
check(#tHeard == 0 and Settings.Get("Tcm", "bargainPct") == 60, "mods off: the value changes, no listener runs")

local tLate = {}
Settings = game({ { "Late", G.modPack(function(fnAdd)
	local hh = fnAdd({ name = "Late", version = "0.1.0", needsBEAST = "0.1", settings = FIELDS })
	tLate.h = hh
	hh.settings.OnChange(function(k) tHeard[#tHeard + 1] = k end)
	error("throws after registering")
end) } })
Settings.Set("Late", "bargainPct", 70)
check(#tHeard == 0, "a dropped mod hears nothing")
check(tLate.h.settings.OnChange(function() end) == false, "and can't listen again")
local bLate, sLate = Settings.Set("Late", "bargainPct", 80)
check(bLate == nil and sLate == "Late was dropped or skipped", "its settings take no writes")
local bListed = false
for _, t in ipairs(Settings.ListFor()) do
	if t.owner == "Late" then
		bListed = true
	end
end
check(not bListed, "and aren't on the page's list")

-----------------------------------------------------------------------
-- 5. A settings field BEAST can't read skips the mod, saying why
-----------------------------------------------------------------------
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
check(skipped("x"):find("settings is a string", 1, true) ~= nil, "not a list")
check(skipped({ { key = "1x", type = "boolean", default = true } }):find("letters, digits and _", 1, true) ~= nil, "a bad key")
check(skipped({ { key = "a", type = "boolean", default = true }, { key = "a", type = "boolean", default = false } }):find("declared twice", 1, true) ~= nil, "a key twice")
check(skipped({ { key = "a", type = "text", default = "" } }):find("number, choice or boolean", 1, true) ~= nil, "an unknown type")
check(skipped({ { key = "a", type = "number", default = 50, min = 0, max = 10 } }):find("outside its min and max", 1, true) ~= nil, "a default outside its range")
check(skipped({ { key = "a", type = "choice", options = {}, default = "x" } }):find("needs a list of options", 1, true) ~= nil, "a choice without options")
check(skipped({ { key = "a", type = "choice", options = { "x" }, default = "y" } }):find("its default is wrong", 1, true) ~= nil, "a choice whose default isn't an option")
check(skipped({ { key = "a", type = "boolean", default = true, colour = "red" } }):find("part BEAST doesn't know: colour", 1, true) ~= nil, "an unknown part")
check(skipped({ { key = "a", type = "number", default = 5, min = 9, max = 1 } }):find("min is over max", 1, true) ~= nil, "min over max")
check(skipped({ pause = { key = "pause", type = "number", default = 2, min = 1, max = 5 } }):find("not keyed by name (pause)", 1, true) ~= nil, "keyed by name")
check(skipped({}):find("an empty list", 1, true) ~= nil, "an empty list")
check(skipped({ { key = "a", type = "boolean", default = true }, extra = { key = "b", type = "boolean", default = true } }):find("not keyed by name (extra)", 1, true) ~= nil, "a list with a named field too")
-- the reason depends on which border # picks for a table with a hole; skipped is what matters (Lilith on #67)
check(skipped({ [1] = { key = "a", type = "boolean", default = true }, [3] = { key = "b", type = "boolean", default = true } }) ~= "", "a list with a gap is skipped")

G.done("settings")
