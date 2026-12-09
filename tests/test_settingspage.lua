-----------------------------------------------------------------------
--  Offline test of BEAST.Settings' writes and keeping (Trade Center
--  Master release 1 plan B5): the settings page's events; the values kept
--  in the profile (tData.BEAST._settings), saved on the store's pace and
--  read back at the next load; BEAST alone at its defaults adds nothing;
--  an owner not registered keeps its text; Copy, Paste, Forget.
--  Run from the repo root:  lua.exe tests\test_settingspage.lua
-----------------------------------------------------------------------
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

-----------------------------------------------------------------------
-- 1. BEAST alone at its defaults adds nothing to the profile
-----------------------------------------------------------------------
local Settings = game({})
G.loadPlayer({})
G.advance(QUIET_FRAMES + 2)
G.savePlayer()
check(G.tDisk.BEAST == nil, "BEAST alone at its defaults: nothing in the profile")

-----------------------------------------------------------------------
-- 2. The page's writes: checked, pushed, saved on the store's pace
-----------------------------------------------------------------------
Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer({})
local oHub = hubPage()
fire(oHub, "BEAST_SettingsSet", "BEAST\tactionPause\t2.5")
check(Settings.Get("BEAST", "actionPause") == 2.5, "the page sets BEAST's pause")
check(done(oHub).ok == true and done(oHub).op == "Set", "answered: done")
fire(oHub, "BEAST_SettingsSet", "Tcm\trecommendedPct\t-80")
check(Settings.Get("Tcm", "recommendedPct") == -50, "a number is held to its min")
fire(oHub, "BEAST_SettingsSet", "Tcm\tpriceRule\todd%3Bone")
check(Settings.Get("Tcm", "priceRule") == "odd;one", "a choice's escaped ; read back")
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\tyes")
check(Settings.Get("Tcm", "quiet") == false and done(oHub).ok == false and string.find(done(oHub).why, "can't take yes", 1, true) ~= nil,
	"a value that isn't the field's type: refused, with why")
fire(oHub, "BEAST_SettingsSet", "Tcm\tnope\t1")
check(done(oHub).ok == false, "an unknown key: refused")
check(table.concat(tHeard, ",") == "recommendedPct=-50,priceRule=odd;one", "the mod hears its own changes")
check(Settings.Dirty() == true and G.nSaveRequests == 0, "changed, not saved yet")
G.advance(QUIET_FRAMES + 2)
check(G.nSaveRequests == 1, "a save asked for once the changes stop (4.12d)")
local tDisk = G.savePlayer()
check(Settings.Dirty() == false, "saved")
local tSaved = tDisk.BEAST._settings
check(type(tSaved) == "table" and tSaved.BEAST == "actionPause=2.5", "BEAST's own text")
check(tSaved.Tcm == "priceRule=odd%3Bone; recommendedPct=-50; quiet=false", "the mod's, every field, ; escaped")

-----------------------------------------------------------------------
-- 3. Read back at the next load; a bad value keeps its default; an owner
--    not registered keeps its text
-----------------------------------------------------------------------
tDisk.BEAST._settings.Gone = "x=1"
tDisk.BEAST._settings.Tcm = "priceRule=fixed; recommendedPct=abc; quiet=true; extra=1"
Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer(tDisk)
check(Settings.Get("BEAST", "actionPause") == 2.5 and Settings.Get("Tcm", "priceRule") == "fixed" and Settings.Get("Tcm", "quiet") == true,
	"the saved values are read at load")
check(Settings.Get("Tcm", "recommendedPct") == -3 and G.logHas("saved settings BEAST can't take, defaults kept: recommendedPct, extra"),
	"a value BEAST can't read keeps its default, logged")
check(table.concat(tHeard, ",") == "priceRule=fixed,quiet=true", "the mod hears the loaded values")
oHub = hubPage()
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\tfalse")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST._settings.Gone == "x=1", "an owner not registered now keeps its text")
check(tDisk.BEAST._settings.Tcm == "priceRule=fixed; recommendedPct=-3; quiet=false", "the mod's text rewritten")

-----------------------------------------------------------------------
-- 4. Copy, Paste, Forget
-----------------------------------------------------------------------
fire(oHub, "BEAST_SettingsCopy", "Tcm")
check(G.sClipboard == "BEAST settings Tcm: priceRule=fixed; recommendedPct=-3; quiet=false", "Copy puts the owner's text on the clipboard")
check(done(oHub).ok == true and done(oHub).op == "Copy", "answered")
fire(oHub, "BEAST_SettingsForget", "Tcm")
check(Settings.Get("Tcm", "priceRule") == "recommended" and done(oHub).ok == true, "Forget: back to the defaults")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST._settings.Tcm == nil and tDisk.BEAST._settings.BEAST == "actionPause=2.5", "a forgotten owner's text is dropped at the save")
fire(oHub, "BEAST_SettingsPaste", "Tcm\t  BEAST settings Tcm: priceRule=fixed; recommendedPct=12; quiet=maybe")
check(Settings.Get("Tcm", "priceRule") == "fixed" and Settings.Get("Tcm", "recommendedPct") == 12, "Paste takes Copy's text back")
check(done(oHub).ok == true and done(oHub).why == "left out: quiet", "and names what it left out")
fire(oHub, "BEAST_SettingsPaste", "Tcm\tBEAST settings Other: priceRule=fixed")
check(done(oHub).ok == false and done(oHub).why == "these are Other's settings, not Tcm's", "another owner's text is refused")
fire(oHub, "BEAST_SettingsPaste", "Tcm\trecommendedPct=7")
check(Settings.Get("Tcm", "recommendedPct") == 7, "the parts alone, without the header, work too")
fire(oHub, "BEAST_SettingsPaste", "Tcm\tnonsense")
check(done(oHub).ok == false and done(oHub).why == "no setting of Tcm's in the text", "text with no setting: refused")
fire(oHub, "BEAST_SettingsCopy", "Nobody")
check(done(oHub).ok == false, "Copy for an owner with no settings: refused")

-----------------------------------------------------------------------
-- 5. An owner dropped, or skipped after registering (its overlay failed),
--    keeps its saved text (Old Man, Kitten, Lilith on #77)
-----------------------------------------------------------------------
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
		"an owner " .. sHow .. " after registering keeps its text")
end

-----------------------------------------------------------------------
-- 6. A second profile starts from the defaults, not the first's values
-----------------------------------------------------------------------
Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer(G.deepCopy(tKeep))
check(Settings.Get("Tcm", "recommendedPct") == 12, "the first profile's value")
G.removePlayer()
tHeard = {}
G.loadPlayer({})
check(Settings.Get("Tcm", "recommendedPct") == -3 and Settings.Get("Tcm", "priceRule") == "recommended" and Settings.Get("Tcm", "quiet") == false,
	"a profile with no text: every value at its default")
check(table.concat(tHeard, ",") == "priceRule=recommended,recommendedPct=-3,quiet=false", "the mod hears the defaults come back")
oHub = hubPage()
fire(oHub, "BEAST_SettingsSet", "BEAST\tactionPause\t4")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST._settings.Tcm == nil, "and the second profile gets none of the first's")
G.removePlayer()
G.loadPlayer({ BEAST = { _settings = { Tcm = "quiet=true" } } })
check(Settings.Get("Tcm", "quiet") == true and Settings.Get("Tcm", "recommendedPct") == -3, "a key the text doesn't name: its default")
check(Settings.Get("BEAST", "actionPause") == 1.5, "BEAST's own too")

-----------------------------------------------------------------------
-- 7. The last off-default owner forgotten: no _settings key at all; a
--    write that changes nothing asks for no save
-----------------------------------------------------------------------
Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer({ BEAST = { _settings = { Tcm = "quiet=true" } } })
oHub = hubPage()
fire(oHub, "BEAST_SettingsForget", "Tcm")
G.advance(QUIET_FRAMES + 2)
tDisk = G.savePlayer()
check(tDisk.BEAST == nil or tDisk.BEAST._settings == nil, "nothing off its default: the key is gone, not an empty table")
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\tfalse")
check(Settings.Dirty() == false and done(oHub).ok == true, "a write to the value already held: done, nothing to save")

-----------------------------------------------------------------------
-- 8. Only settings waiting: a save that doesn't come is asked for again
-----------------------------------------------------------------------
Settings = game({ { "Tcm", mod("Tcm") } })
G.loadPlayer({})
oHub = hubPage()
fire(oHub, "BEAST_SettingsSet", "Tcm\tquiet\ttrue")
G.advance(QUIET_FRAMES + 2)
check(G.nSaveRequests == 1, "asked for once the change stops")
G.advance(31 * 60)
check(G.nSaveRequests == 2, "no save came: asked for again (the store's retry counts waiting settings)")

G.done("settingspage")
