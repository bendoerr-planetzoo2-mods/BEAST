-----------------------------------------------------------------------
--  Offline test of the park guard (phase 4 plan 3.12, step A0) and the
--  hub page's world events (plan 5a a): a "park" tick runs only while the
--  park is open, no world switch is under way, the start screen isn't up,
--  and the heat map advanced within the last second, after the start
--  screen last came up. It fails closed when HeatMapManager.Advance or
--  StartScreenHUD.Activate / Deactivate is missing: told once in the log
--  and on every page's banner. The hub page hears hub-open and hub-close.
--  Run from the repo root:  lua.exe tests\test_parkguard.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
local check = G.check

local HUB, PARK = "coui://UIGameface/Frontend.html", "coui://UIGameface/HUD.html"

local tCalls = {}

local function parkMod()
	return G.modPack(function(fnAdd)
		fnAdd({ name = "ParkMod", version = "0.1.0", needsBEAST = "0.1",
			tick = { where = "park", fn = function() tCalls[#tCalls + 1] = "park" end } })
	end)
end

-- a page controller module, as the game's: a subclass of ViewWrapper (2.52)
local function controller(sName)
	package.preload[sName] = function() return G.subclass(require("UI2.ViewWrapper")) end
	return require(sName)
end

local function page(sController, sAddress)
	local Class = controller(sController)
	local o = Class:new()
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

local function game(fnBefore)
	G.reset()
	tCalls = {}
	if fnBefore ~= nil then
		fnBefore()
	end
	G.addPack("ParkMod", parkMod())
	G.start({ "BEAST", "ParkMod" })
	return require("BEAST.World")
end

-- park tick calls over n frames
local function runs(n)
	tCalls = {}
	G.advance(n or 1)
	return #tCalls
end

local function reason()
	return require("BEAST.World").State().tGuard.sLast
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

-- the main menu (the start screen up), then a park loaded by a full change
local function toPark()
	G.sWorld = "startscreenglobe"
	G.startScreen(true)
	G.advance(3)
	G.GameScript.TransitionToNewWorld(G.GameScript, "startscreenglobe", "franchise")
	G.startScreen(false)
end

-----------------------------------------------------------------------
-- 1. The guard holds: a park tick runs every frame
-----------------------------------------------------------------------
local World = game()
local oHub = page("UI.Controllers.FrontEndUI", HUB)
local tList = sent(oHub, "BEAST_List")[1]
check(tList ~= nil and tList.hubOpen == nil, "before the first frame the hub page's list gives no word on the hub (nil: the page counts it open)")
check(type(tList.notices) == "table" and #tList.notices == 0, "no notices")
G.sWorld = "startscreenglobe"
G.startScreen(true)
check(runs(3) == 0, "the main menu: no park tick")
local tWorld = sent(oHub, "BEAST_World")
check(#tWorld == 1 and tWorld[1].event == "hub-open" and tWorld[1].hubOpen == true, "the hub page hears hub-open (5a a)")
G.GameScript.TransitionToNewWorld(G.GameScript, "startscreenglobe", "franchise")
G.startScreen(false)
tWorld = sent(oHub, "BEAST_World")
check(#tWorld == 2 and tWorld[2].event == "hub-close" and tWorld[2].hubOpen == false, "and hub-close when the park loads")
check(runs(5) == 5, "in the park, with the heat map advancing: the park tick runs every frame")
check(reason() == "open", "the guard's answer: open (" .. tostring(reason()) .. ")")
check(G.nHeatAdvances > 0 and World.State().tGuard.nAdvances == G.nHeatAdvances, "BEAST's hook on the heat map's Advance stamps each frame")
local oPark = page("UI.Controllers.HUDUI", PARK)
check(sent(oPark, "BEAST_List")[1].hubOpen == nil, "the park page's list has no hub gate")

-----------------------------------------------------------------------
-- 2. During a world switch: no park tick
-----------------------------------------------------------------------
G.bInWorldSwitch = true
check(runs(3) == 0, "a world switch under way: no park tick, the heat map fresh or not")
check(reason() == "world switch", "reason: " .. tostring(reason()))
G.bInWorldSwitch = false
check(runs(1) == 1, "the switch over: it runs again")

-----------------------------------------------------------------------
-- 3. A stale heat map: no park tick
-----------------------------------------------------------------------
G.bHeatMapStopped = true
G.nPerf = G.nPerf + World.GUARD_FRESH_MS - 1
check(runs(1) == 1, "the heat map's last Advance within the last second: it runs")
G.nPerf = G.nPerf + 2
check(runs(2) == 0, "over a second since the heat map's last Advance: no park tick")
check(reason() == "heat map stale", "reason: " .. tostring(reason()))
G.bHeatMapStopped = false
check(runs(1) == 1, "the heat map advancing again: it runs")

-----------------------------------------------------------------------
-- 4. The start screen up: no park tick
-----------------------------------------------------------------------
G.startScreen(true)
check(runs(2) == 0, "the start screen up (the heat map still fresh): no park tick")
check(reason() == "start screen up", "reason: " .. tostring(reason()))
G.startScreen(false)
check(runs(1) == 1, "the start screen gone and the heat map advancing: it runs")

-----------------------------------------------------------------------
-- 5. The start screen comes up less than 1 s after the last Advance
--    (kin.lua:293-299; the 2026-10-18 crash came 0.5 s after Activate):
--    Activate clears the stamp, so only an Advance after it counts
-----------------------------------------------------------------------
G.bHeatMapStopped = true
G.startScreen(true)
G.startScreen(false)
check(runs(2) == 0, "the start screen came and went with no Advance since: no park tick, though the last Advance is under 1 s old")
check(reason() == "no heat-map frame since the start screen or the last park", "reason: " .. tostring(reason()))
G.bHeatMapStopped = false
check(runs(1) == 1, "an Advance after it: it runs")

-----------------------------------------------------------------------
-- 6. Trading & Storage from the park, and Exit to Main Menu: the hub page
--    hears hub-open again; park ticks don't run there (where = hub)
-----------------------------------------------------------------------
G.startScreen(true)
G.sWorld = "startscreenglobe"
check(runs(2) == 0, "Trading & Storage from the park: no park tick")
-- S24 10.8 i: the line gives the guard's answer now, not the last park tick's "open"
check(string.find(World.GuardText(), "park guard: shut: ", 1, true) == 1, "BEAST Debug's text off the park: " .. World.GuardText())
tWorld = sent(oHub, "BEAST_World")
check(#tWorld == 3 and tWorld[3].event == "hub-open", "the hub page hears hub-open over the kept park")
oHub.tListeners.BEAST_Hello[1]("hello")
local tAsk = sent(oHub, "BEAST_List")
check(tAsk[#tAsk].hubOpen == true, "a list asked for now says the hub is open")
G.sWorld = "franchise"
G.startScreen(false)
check(runs(2) == 2, "back in the park: it runs")
tWorld = sent(oHub, "BEAST_World")
check(#tWorld == 4 and tWorld[4].event == "hub-close", "the hub page hears hub-close")
check(#sent(oPark, "BEAST_World") == 0, "the park page hears no world event")
local sText = World.GuardText()
check(string.find(sText, "park guard: open; heat map ", 1, true) == 1 and string.find(sText, "start screen down", 1, true) ~= nil,
	"BEAST Debug's text: " .. sText)
check(count("park features are off") == 0, "nothing told while all three functions are there")

-----------------------------------------------------------------------
-- 7. HeatMapManager.Advance absent: fails closed, told once in the log
--    and on every page's banner
-----------------------------------------------------------------------
World = game(function() G.HeatMapManager.Advance = nil end)
oPark = page("UI.Controllers.HUDUI", PARK)
toPark()
check(runs(World.GUARD_MISSING_FRAMES - 2) == 0, "no Advance: no park tick")
check(reason() == "no Managers.HeatMapManager.Advance", "reason: " .. tostring(reason()))
check(count("park features are off") == 0, "not told before GUARD_MISSING_FRAMES frames")
check(runs(5) == 0, "still none")
check(count("park features are off: the game's Managers.HeatMapManager.Advance isn't hooked") == 1, "told in the log")
local tNotices = sent(oPark, "BEAST_Notice")
check(#tNotices == 1 and tNotices[1].mod == "BEAST" and tNotices[1].text == "park features are off: Managers.HeatMapManager.Advance is missing",
	"the banner line went to the park page")
G.advance(200)
check(count("park features are off") == 1 and #sent(oPark, "BEAST_Notice") == 1, "told once")
oHub = page("UI.Controllers.FrontEndUI", HUB)
tList = sent(oHub, "BEAST_List")[1]
check(#tList.notices == 1 and tList.notices[1].text == "park features are off: Managers.HeatMapManager.Advance is missing",
	"a page that loads later gets it in its list")

-----------------------------------------------------------------------
-- 8. StartScreenHUD.Activate absent: fails closed, told once
-----------------------------------------------------------------------
World = game(function() G.StartScreenHUD.Activate = nil end)
oPark = page("UI.Controllers.HUDUI", PARK)
toPark()
check(runs(World.GUARD_MISSING_FRAMES + 5) == 0, "no Activate: no park tick, the heat map advancing")
check(reason() == "no StartScreen.Shared.StartScreenHUD.Activate", "reason: " .. tostring(reason()))
check(count("park features are off: the game's StartScreen.Shared.StartScreenHUD.Activate isn't hooked") == 1, "told in the log")
tNotices = sent(oPark, "BEAST_Notice")
check(#tNotices == 1 and tNotices[1].text == "park features are off: StartScreen.Shared.StartScreenHUD.Activate is missing",
	"and on the banner")

-----------------------------------------------------------------------
-- 9. Deactivate absent, and the heat map's module never loaded
-----------------------------------------------------------------------
World = game(function() G.StartScreenHUD.Deactivate = nil end)
toPark()
check(runs(World.GUARD_MISSING_FRAMES + 5) == 0 and reason() == "no StartScreen.Shared.StartScreenHUD.Deactivate",
	"no Deactivate: fails closed (" .. tostring(reason()) .. ")")
World = game(function() package.loaded["managers.heatmapmanager"] = nil end)
toPark()
check(runs(World.GUARD_MISSING_FRAMES + 5) == 0 and reason() == "no Managers.HeatMapManager.Advance",
	"the heat map's module never loaded: fails closed (" .. tostring(reason()) .. ")")
check(count("isn't hooked or gives nothing (absent, renamed, or its module never loaded)") == 1, "told")

-----------------------------------------------------------------------
-- 9a. A guard hook the dispatcher switched off counts as missing: with
--     Activate's off, the stamp wouldn't clear (Lilith on #54)
-----------------------------------------------------------------------
World = game()
toPark()
check(runs(2) == 2, "all three hooked: it runs")
local tTarget = BEASTState.tDispatch.tModules["startscreen.shared.startscreenhud"].tTargets.Activate
for _, h in ipairs(tTarget.tList) do
	if h.sMod == "BEAST" then
		h.bOff = true
	end
end
tTarget.tActive = nil
check(runs(World.GUARD_MISSING_FRAMES + 5) == 0 and reason() == "no StartScreen.Shared.StartScreenHUD.Activate",
	"BEAST's Activate hook switched off: fails closed (" .. tostring(reason()) .. ")")
check(count("park features are off: the game's StartScreen.Shared.StartScreenHUD.Activate") == 1, "and it is told")

-----------------------------------------------------------------------
-- 9b. A performance timer that gives nothing: closed, and told once (Old Man on #54)
-----------------------------------------------------------------------
World = game()
toPark()
check(runs(2) == 2, "with the timer: it runs")
G.bNoPerfTimer = true
check(runs(3) == 0 and reason() == "no performance timer", "the timer gives nothing: no park tick (" .. tostring(reason()) .. ")")
G.advance(20)
check(count("park features are off: the game's api.time.GetPerformanceTimer") == 1, "told once in the log")
check(string.find(World.GuardText(), "the performance timer gives nothing", 1, true) ~= nil, "Debug's text says why: " .. World.GuardText())
G.bNoPerfTimer = false

-----------------------------------------------------------------------
-- 9c. The stamp belongs to its park: a full change to another park clears
--     it, however short the switch (Old Man on #54)
-----------------------------------------------------------------------
World = game()
toPark()
check(runs(1) == 1, "in the first park: it runs")
G.bHeatMapStopped = true
G.GameScript.TransitionToNewWorld(G.GameScript, "franchise", "franchise2")
G.sWorld = "franchise2"
check(runs(2) == 0 and reason() == "no heat-map frame since the start screen or the last park",
	"the next park, its heat map not advanced yet: no park tick on the first park's stamp (" .. tostring(reason()) .. ")")
G.bHeatMapStopped = false
check(runs(1) == 1, "its own Advance: it runs")

-----------------------------------------------------------------------
-- 10. The update check covers the three functions (4.19)
-----------------------------------------------------------------------
local tHooked = {}
for _, h in ipairs(require("BEAST.Pages").tHooks) do
	tHooked[h.sModule .. "." .. h.sFunc] = true
end
check(tHooked["Managers.HeatMapManager.Advance"] and tHooked["StartScreen.Shared.StartScreenHUD.Activate"]
	and tHooked["StartScreen.Shared.StartScreenHUD.Deactivate"], "BEAST.Pages.tHooks lists the guard's three functions")

G.done("test_parkguard")
