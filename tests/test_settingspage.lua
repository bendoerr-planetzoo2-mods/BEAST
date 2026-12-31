local G = dofile("tests/standins.lua")
local check = G.check

local HUB, PARK = "coui://UIGameface/Frontend.html", "coui://UIGameface/HUD.html"
local FIELDS = {
	{ key = "priceRule", type = "choice", options = { "recommended", "fixed", "odd;one" }, default = "recommended" },
	{ key = "recommendedPct", type = "number", default = -3, min = -50, max = 50 },
	{ key = "quiet", type = "boolean", default = false },
}
local QUIET_FRAMES = 4 * 60

local tHeard = {}
local function mod(sName)
	return G.modPack(function(fnAdd)
		local h = fnAdd({ name = sName, version = "0.1.0", needsBEAST = G.NEEDS, settings = FIELDS, hub = { scripts = { "js/mods/x/x.js" } } })
		h.settings.OnChange(function(k, v) tHeard[#tHeard + 1] = k .. "=" .. tostring(v) end)
	end)
end

local function page(sController, sViewName, sAddress)
	package.preload[sController] = function() return G.subclass(require("UI2.ViewWrapper")) end
	local o = require(sController):new()
	o:Init({ sViewName = sViewName, sViewAddress = sAddress })
	o:_Ready()
	return o
end

local function hubPage()
	return page("UI.Controllers.FrontEndUI", "FrontEnd", HUB)
end

local function fire(o, sEvent, sLine)
	for _, fn in ipairs(o.tListeners[sEvent] or {}) do
		fn(sLine)
	end
end

local function done(o)
	local t = nil
	for _, e in ipairs(o.tSent) do
		if e[1] == "BEAST_SettingsDone" then
			t = e[2]
		end
	end
	return t
end

local function game(tPacks)
	G.reset()
	tHeard = {}
	local tNames = { "BEAST" }
	for _, p in ipairs(tPacks) do
		G.addPack(p[1], p[2])
		tNames[#tNames + 1] = p[1]
	end
	G.start(tNames)
	return require("BEAST.Settings")
end

local Settings = game({})
G.loadPlayer({})
G.advance(QUIET_FRAMES + 2)
G.savePlayer()
check(G.tDisk.BEAST == nil, "BEAST's default values add nothing to the profile")

Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer({})
local oHub = hubPage()
fire(oHub, "BEAST_SettingsSet", "BEAST\tactionPause\t2.5")
check(Settings.Get("BEAST", "actionPause") == 2.5, "the page can set BEAST's pause")
check(done(oHub).ok == true and done(oHub).op == "Set", "the page is told it worked")
fire(oHub, "BEAST_SettingsSet", "Tcm\trecommendedPct\t-80")
check(Settings.Get("Tcm", "recommendedPct") == -50, "a number below its limit becomes the limit")
fire(oHub, "BEAST_SettingsSet", "Tcm\tpriceRule\todd%3Bone")
check(Settings.Get("Tcm", "priceRule") == "odd;one", "a choice with a ; in it is read correctly")
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\tyes")
check(Settings.Get("Tcm", "quiet") == false and done(oHub).ok == false and string.find(done(oHub).why, "can't take yes", 1, true) ~= nil,
	"a value of the wrong type is refused, and the page is told why")
fire(oHub, "BEAST_SettingsSet", "Tcm\tnope\t1")
check(done(oHub).ok == false, "an unknown setting is refused")

-- The hub page stays loaded in a park, so only the page that asked may get the answer
local oPark = page("UI.Controllers.HUDUI", "HUD", PARK)
oHub.tSent, oPark.tSent = {}, {}
fire(oPark, "BEAST_SettingsSet", "Tcm\tquiet\tyes")
check(done(oPark) ~= nil and done(oPark).ok == false and string.find(done(oPark).why, "can't take yes", 1, true) ~= nil,
	"in a park, the park page is told why a value is refused")
check(done(oHub) == nil, "the hub page isn't told")
oPark.tSent = {}
fire(oPark, "BEAST_SettingsReset", "BEAST2")
check(done(oPark) ~= nil and done(oPark).op == "Reset" and done(oPark).ok == false, "the park page gets the answer to Reset too")
oPark.tSent = {}
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\tyes")
check(done(oHub) ~= nil and done(oPark) == nil, "a value from the hub page is answered there")
check(table.concat(tHeard, ",") == "recommendedPct=-50,priceRule=odd;one", "the mod hears its changes")
check(Settings.Dirty() == true and G.nSaveRequests == 0, "the change isn't saved yet")
G.advance(QUIET_FRAMES + 2)
check(G.nSaveRequests == 1, "a save is asked for once the changes stop")
local tDisk = G.savePlayer()
check(Settings.Dirty() == false, "nothing is left to save")
local tSaved = tDisk.BEAST._settings
check(type(tSaved) == "table" and tSaved.BEAST == "actionPause=2.5", "the profile has BEAST's settings")
check(tSaved.Tcm == "priceRule=odd%3Bone; recommendedPct=-50; quiet=false", "the profile has every setting of the mod, with ; escaped")

tDisk.BEAST._settings.Gone = "x=1"
tDisk.BEAST._settings.Tcm = "priceRule=fixed; recommendedPct=abc; quiet=true; extra=1"
Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer(tDisk)
check(Settings.Get("BEAST", "actionPause") == 2.5 and Settings.Get("Tcm", "priceRule") == "fixed" and Settings.Get("Tcm", "quiet") == true,
	"the next load reads the saved values")
check(Settings.Get("Tcm", "recommendedPct") == -3 and G.logHas("saved settings BEAST can't take, defaults kept: recommendedPct, extra"),
	"a value BEAST can't read goes back to its default, and that is logged")
check(table.concat(tHeard, ",") == "priceRule=fixed,quiet=true", "the mod hears the loaded values")
oHub = hubPage()
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\tfalse")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST._settings.Gone == "x=1", "a mod that isn't registered keeps its saved text")
check(tDisk.BEAST._settings.Tcm == "priceRule=fixed; recommendedPct=-3; quiet=false", "the registered mod's text is written again")

tHeard = {}
fire(oHub, "BEAST_SettingsReset", "Tcm")
check(Settings.Get("Tcm", "priceRule") == "recommended" and Settings.Get("BEAST", "actionPause") == 2.5, "Reset puts one mod's settings back to their defaults")
check(done(oHub).ok == true and done(oHub).op == "Reset", "the page is told it worked")
check(table.concat(tHeard, ",") == "priceRule=recommended", "the mod hears the value that changed")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST._settings.Tcm == nil and tDisk.BEAST._settings.BEAST == "actionPause=2.5", "the next save drops the reset settings")
fire(oHub, "BEAST_SettingsReset", "Nobody")
check(done(oHub).ok == false and done(oHub).why == "no settings for Nobody", "Reset is refused for a mod without settings")

local tKeep = { BEAST = { _settings = { Tcm = "priceRule=fixed; recommendedPct=12; quiet=true" } } }
for _, sHow in ipairs({ "dropped", "overlay skipped" }) do
	Settings = game({ { "Tcm", mod("Tcm") } })
	local tRec = require("BEAST.Core").Mod("Tcm")
	if sHow == "dropped" then
		tRec.bDropped = true
	else
		tRec.sStatus = "skipped"
	end
	G.loadPlayer(G.deepCopy(tKeep))
	oHub = hubPage()
	fire(oHub, "BEAST_SettingsSet", "BEAST\tactionPause\t3")
	G.advance(QUIET_FRAMES + 2)
	tDisk = G.savePlayer()
	check(tDisk.BEAST._settings.Tcm == "priceRule=fixed; recommendedPct=12; quiet=true" and tDisk.BEAST._settings.BEAST == "actionPause=3",
		"a mod that registered but was then left out keeps its saved text: " .. sHow)
end

Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer(G.deepCopy(tKeep))
check(Settings.Get("Tcm", "recommendedPct") == 12, "the first profile has its own value")
G.removePlayer()
tHeard = {}
G.loadPlayer({})
check(Settings.Get("Tcm", "recommendedPct") == -3 and Settings.Get("Tcm", "priceRule") == "recommended" and Settings.Get("Tcm", "quiet") == false,
	"a profile without settings gets every default")
check(table.concat(tHeard, ",") == "priceRule=recommended,recommendedPct=-3,quiet=false", "the mod hears its values go back to the defaults")
oHub = hubPage()
fire(oHub, "BEAST_SettingsSet", "BEAST\tactionPause\t4")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST._settings.Tcm == nil, "the second profile gets none of the first one's values")
G.removePlayer()
G.loadPlayer({ BEAST = { _settings = { Tcm = "quiet=true" } } })
check(Settings.Get("Tcm", "quiet") == true and Settings.Get("Tcm", "recommendedPct") == -3, "a setting that isn't in the text gets its default")
check(Settings.Get("BEAST", "actionPause") == 1.5, "so does BEAST's")

Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer({ BEAST = { _settings = { Tcm = "quiet=true" } } })
oHub = hubPage()
fire(oHub, "BEAST_SettingsReset", "Tcm")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST == nil or tDisk.BEAST._settings == nil, "with every value at its default the key is removed, not left empty")
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\tfalse")
check(Settings.Dirty() == false and done(oHub).ok == true, "setting the same value again works, and asks for no save")

Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer({})
oHub = hubPage()
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\ttrue")
G.advance(QUIET_FRAMES + 2)
check(G.nSaveRequests == 1, "a save is asked for once the change stops")
G.advance(31 * 60)
check(G.nSaveRequests == 2, "if no save comes, BEAST asks again")

G.done("settingspage")
