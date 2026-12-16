-- Test how BEAST.Settings saves to the player's profile and reads it back.
--
-- Usage: lua5.3 tests/test_settingspage.lua

local G = dofile("tests/standins.lua")
local check = G.check

local HUB = "coui://UIGameface/Frontend.html"
local FIELDS = {
	{ key = "priceRule", type = "choice", options = { "recommended", "fixed", "odd;one" }, default = "recommended" },
	{ key = "recommendedPct", type = "number", default = -3, min = -50, max = 50 },
	{ key = "quiet", type = "boolean", default = false },
}
local QUIET_FRAMES = 4 * 60

local tHeard = {}
local function mod(sName)
	return G.modPack(function(fnAdd)
		local h = fnAdd({ name = sName, version = "0.1.0", needsBEAST = "0.1", settings = FIELDS, hub = { scripts = { "js/mods/x/x.js" } } })
		h.settings.OnChange(function(k, v) tHeard[#tHeard + 1] = k .. "=" .. tostring(v) end)
	end)
end

local function hubPage()
	package.preload["UI.Controllers.FrontEndUI"] = function() return G.subclass(require("UI2.ViewWrapper")) end
	local o = require("UI.Controllers.FrontEndUI"):new()
	o:Init({ sViewName = "FrontEnd", sViewAddress = HUB })
	o:_Ready()
	return o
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
	api.input = { CopyToClipboard = function(s) G.sClipboard = s end }
	return require("BEAST.Settings")
end

-- Default values aren't saved
local Settings = game({})
G.loadPlayer({})
G.advance(QUIET_FRAMES + 2)
G.savePlayer()
check(G.tDisk.BEAST == nil, "BEAST's default values add nothing to the profile")

-- A change from the page is checked, sent to the open pages and saved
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
check(table.concat(tHeard, ",") == "recommendedPct=-50,priceRule=odd;one", "the mod hears its changes")
check(Settings.Dirty() == true and G.nSaveRequests == 0, "the change isn't saved yet")
G.advance(QUIET_FRAMES + 2)
check(G.nSaveRequests == 1, "a save is asked for once the changes stop")
local tDisk = G.savePlayer()
check(Settings.Dirty() == false, "nothing is left to save")
local tSaved = tDisk.BEAST._settings
check(type(tSaved) == "table" and tSaved.BEAST == "actionPause=2.5", "the profile has BEAST's settings")
check(tSaved.Tcm == "priceRule=odd%3Bone; recommendedPct=-50; quiet=false", "the profile has every setting of the mod, with ; escaped")

-- The next load reads the values back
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

-- A mod's settings can be copied, pasted and forgotten
fire(oHub, "BEAST_SettingsCopy", "Tcm")
check(G.sClipboard == "BEAST settings Tcm: priceRule=fixed; recommendedPct=-3; quiet=false", "Copy puts the mod's settings on the clipboard")
check(done(oHub).ok == true and done(oHub).op == "Copy", "the page is told it worked")
fire(oHub, "BEAST_SettingsForget", "Tcm")
check(Settings.Get("Tcm", "priceRule") == "recommended" and done(oHub).ok == true, "Forget goes back to the defaults")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST._settings.Tcm == nil and tDisk.BEAST._settings.BEAST == "actionPause=2.5", "the next save drops the forgotten settings")
fire(oHub, "BEAST_SettingsPaste", "Tcm\t  BEAST settings Tcm: priceRule=fixed; recommendedPct=12; quiet=maybe")
check(Settings.Get("Tcm", "priceRule") == "fixed" and Settings.Get("Tcm", "recommendedPct") == 12, "Paste takes back what Copy copied")
check(done(oHub).ok == true and done(oHub).why == "left out: quiet", "the page is told what Paste left out")
fire(oHub, "BEAST_SettingsPaste", "Tcm\tBEAST settings Other: priceRule=fixed")
check(done(oHub).ok == false and done(oHub).why == "these are Other's settings, not Tcm's", "another mod's text is refused")
fire(oHub, "BEAST_SettingsPaste", "Tcm\trecommendedPct=7")
check(Settings.Get("Tcm", "recommendedPct") == 7, "Paste also takes settings without the heading")
fire(oHub, "BEAST_SettingsPaste", "Tcm\tnonsense")
check(done(oHub).ok == false and done(oHub).why == "no setting of Tcm's in the text", "text without any setting is refused")
fire(oHub, "BEAST_SettingsCopy", "Nobody")
check(done(oHub).ok == false, "Copy is refused for a mod without settings")

-- Dropped and skipped mods keep their saved settings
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

-- A second profile starts from the defaults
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

-- Forgetting the last changed value leaves nothing in the profile
Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer({ BEAST = { _settings = { Tcm = "quiet=true" } } })
oHub = hubPage()
fire(oHub, "BEAST_SettingsForget", "Tcm")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST == nil or tDisk.BEAST._settings == nil, "with every value at its default the key is removed, not left empty")
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\tfalse")
check(Settings.Dirty() == false and done(oHub).ok == true, "setting the same value again works, and asks for no save")

-- If a save doesn't come, BEAST asks again
Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer({})
oHub = hubPage()
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\ttrue")
G.advance(QUIET_FRAMES + 2)
check(G.nSaveRequests == 1, "a save is asked for once the change stops")
G.advance(31 * 60)
check(G.nSaveRequests == 2, "if no save comes, BEAST asks again")

G.done("settingspage")
