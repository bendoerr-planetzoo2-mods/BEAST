-- Test the park guard in BEAST.World. Park ticks run only while the park is open, the start
-- screen is down, no world change is under way, and the heat map advanced in the last second.
--
-- Usage: lua5.3 tests/test_parkguard.lua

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

-- Counts park ticks over n frames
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

-- Goes from the main menu to a park
local function toPark()
	G.sWorld = "startscreenglobe"
	G.startScreen(true)
	G.advance(3)
	G.GameScript.TransitionToNewWorld(G.GameScript, "startscreenglobe", "franchise")
	G.startScreen(false)
end

-- In an open park the tick runs every frame
local World = game()
local oHub = page("UI.Controllers.FrontEndUI", HUB)
local tList = sent(oHub, "BEAST_List")[1]
check(tList ~= nil and tList.hubOpen == nil, "before the first frame, the list doesn't say whether the hub is open")
check(type(tList.notices) == "table" and #tList.notices == 0, "there are no notices")
G.sWorld = "startscreenglobe"
G.startScreen(true)
check(runs(3) == 0, "no park tick on the main menu")
local tWorld = sent(oHub, "BEAST_World")
check(#tWorld == 1 and tWorld[1].event == "hub-open" and tWorld[1].hubOpen == true, "the hub page hears that the hub opened")
G.GameScript.TransitionToNewWorld(G.GameScript, "startscreenglobe", "franchise")
G.startScreen(false)
tWorld = sent(oHub, "BEAST_World")
check(#tWorld == 2 and tWorld[2].event == "hub-close" and tWorld[2].hubOpen == false, "the hub page hears that the hub closed when the park loads")
check(runs(5) == 5, "in the park the tick runs every frame")
check(reason() == "open", "the guard says it is open (" .. tostring(reason()) .. ")")
check(G.nHeatAdvances > 0 and World.State().tGuard.nAdvances == G.nHeatAdvances, "BEAST notes every heat map advance")
local oPark = page("UI.Controllers.HUDUI", PARK)
check(sent(oPark, "BEAST_List")[1].hubOpen == nil, "the park page's list doesn't mention the hub")

-- No park tick runs during a world change
G.bInWorldSwitch = true
check(runs(3) == 0, "no park tick during a world change, even with a fresh heat map")
check(reason() == "world switch", "the guard gives the reason: " .. tostring(reason()))
G.bInWorldSwitch = false
check(runs(1) == 1, "after the change it runs again")

-- No park tick runs when the heat map has stopped
G.bHeatMapStopped = true
G.nPerf = G.nPerf + World.GUARD_FRESH_MS - 1
check(runs(1) == 1, "it runs if the heat map advanced within the last second")
G.nPerf = G.nPerf + 2
check(runs(2) == 0, "it stops when that was over a second ago")
check(reason() == "heat map stale", "the guard gives the reason: " .. tostring(reason()))
G.bHeatMapStopped = false
check(runs(1) == 1, "it runs again when the heat map advances")

-- No park tick runs while the start screen is up
G.startScreen(true)
check(runs(2) == 0, "no park tick while the start screen is up, even with a fresh heat map")
check(reason() == "start screen up", "the guard gives the reason: " .. tostring(reason()))
G.startScreen(false)
check(runs(1) == 1, "it runs again once the start screen is gone")

-- After the start screen, park ticks wait for the heat map to advance again. Reading the park
-- too early has crashed the game.
G.bHeatMapStopped = true
G.startScreen(true)
G.startScreen(false)
check(runs(2) == 0, "after the start screen it waits, though the heat map advanced under 1 s ago")
check(reason() == "no heat-map frame since the start screen or the last park", "the guard gives the reason: " .. tostring(reason()))
G.bHeatMapStopped = false
check(runs(1) == 1, "it runs after the next heat map advance")

-- No park tick runs in Trading & Storage
G.startScreen(true)
G.sWorld = "startscreenglobe"
check(runs(2) == 0, "no park tick in Trading & Storage")
-- The guard's answer now, not at the last park tick
check(string.find(World.GuardText(), "park guard: shut: ", 1, true) == 1, "BEAST Debug says the guard is shut: " .. World.GuardText())
tWorld = sent(oHub, "BEAST_World")
check(#tWorld == 3 and tWorld[3].event == "hub-open", "the hub page hears that the hub opened, with the park still loaded")
oHub.tListeners.BEAST_Hello[1]("hello")
local tAsk = sent(oHub, "BEAST_List")
check(tAsk[#tAsk].hubOpen == true, "a list asked for now says the hub is open")
G.sWorld = "franchise"
G.startScreen(false)
check(runs(2) == 2, "back in the park it runs")
tWorld = sent(oHub, "BEAST_World")
check(#tWorld == 4 and tWorld[4].event == "hub-close", "the hub page hears that the hub closed")
check(#sent(oPark, "BEAST_World") == 0, "the park page doesn't hear the hub open or close")
local sText = World.GuardText()
check(string.find(sText, "park guard: open; heat map ", 1, true) == 1 and string.find(sText, "start screen down", 1, true) ~= nil,
	"BEAST Debug says the guard is open: " .. sText)
check(count("park features are off") == 0, "no warning while the game has every function the guard hooks")

-- If HeatMapManager.Advance is missing, park ticks stay off and the player is told once
World = game(function() G.HeatMapManager.Advance = nil end)
oPark = page("UI.Controllers.HUDUI", PARK)
toPark()
check(runs(World.GUARD_MISSING_FRAMES - 2) == 0, "no park tick without Advance")
check(reason() == "no Managers.HeatMapManager.Advance", "the guard gives the reason: " .. tostring(reason()))
check(count("park features are off") == 0, "no warning before GUARD_MISSING_FRAMES frames")
check(runs(5) == 0, "still no park tick")
check(count("park features are off: the game's Managers.HeatMapManager.Advance isn't hooked") == 1, "the warning is logged")
local tNotices = sent(oPark, "BEAST_Notice")
check(#tNotices == 1 and tNotices[1].mod == "BEAST" and tNotices[1].text == "park features are off: Managers.HeatMapManager.Advance is missing",
	"the park page's banner shows it")
G.advance(200)
check(count("park features are off") == 1 and #sent(oPark, "BEAST_Notice") == 1, "the player is told once")
oHub = page("UI.Controllers.FrontEndUI", HUB)
tList = sent(oHub, "BEAST_List")[1]
check(#tList.notices == 1 and tList.notices[1].text == "park features are off: Managers.HeatMapManager.Advance is missing",
	"a page opened later gets it in its list")

-- The same if StartScreenHUD.Activate is missing
World = game(function() G.StartScreenHUD.Activate = nil end)
oPark = page("UI.Controllers.HUDUI", PARK)
toPark()
check(runs(World.GUARD_MISSING_FRAMES + 5) == 0, "no park tick without Activate, though the heat map advances")
check(reason() == "no StartScreen.Shared.StartScreenHUD.Activate", "the guard gives the reason: " .. tostring(reason()))
check(count("park features are off: the game's StartScreen.Shared.StartScreenHUD.Activate isn't hooked") == 1, "the warning is logged")
tNotices = sent(oPark, "BEAST_Notice")
check(#tNotices == 1 and tNotices[1].text == "park features are off: StartScreen.Shared.StartScreenHUD.Activate is missing",
	"the banner shows it")

-- The same if Deactivate or the heat map's module is missing
World = game(function() G.StartScreenHUD.Deactivate = nil end)
toPark()
check(runs(World.GUARD_MISSING_FRAMES + 5) == 0 and reason() == "no StartScreen.Shared.StartScreenHUD.Deactivate",
	"no park tick without Deactivate (" .. tostring(reason()) .. ")")
World = game(function() package.loaded["managers.heatmapmanager"] = nil end)
toPark()
check(runs(World.GUARD_MISSING_FRAMES + 5) == 0 and reason() == "no Managers.HeatMapManager.Advance",
	"no park tick if the heat map's module never loaded (" .. tostring(reason()) .. ")")
check(count("isn't hooked or gives nothing (absent, renamed, or its module never loaded)") == 1, "the warning is logged")

-- The same if BEAST's hook on Activate is switched off
World = game()
toPark()
check(runs(2) == 2, "it runs with all three functions hooked")
local tTarget = BEASTState.tDispatch.tModules["startscreen.shared.startscreenhud"].tTargets.Activate
for _, h in ipairs(tTarget.tList) do
	if h.sMod == "BEAST" then
		h.bOff = true
	end
end
tTarget.tActive = nil
check(runs(World.GUARD_MISSING_FRAMES + 5) == 0 and reason() == "no StartScreen.Shared.StartScreenHUD.Activate",
	"no park tick once BEAST's hook on Activate is off (" .. tostring(reason()) .. ")")
check(count("park features are off: the game's StartScreen.Shared.StartScreenHUD.Activate") == 1, "the warning is logged")

-- The same if the performance timer gives nothing
World = game()
toPark()
check(runs(2) == 2, "it runs with a timer")
G.bNoPerfTimer = true
check(runs(3) == 0 and reason() == "no performance timer", "no park tick without a timer (" .. tostring(reason()) .. ")")
G.advance(20)
check(count("park features are off: the game's api.time.GetPerformanceTimer") == 1, "the warning is logged once")
check(string.find(World.GuardText(), "the performance timer gives nothing", 1, true) ~= nil, "BEAST Debug says why: " .. World.GuardText())
G.bNoPerfTimer = false

-- In another park, ticks wait for that park's heat map
World = game()
toPark()
check(runs(1) == 1, "it runs in the first park")
G.bHeatMapStopped = true
G.GameScript.TransitionToNewWorld(G.GameScript, "franchise", "franchise2")
G.sWorld = "franchise2"
check(runs(2) == 0 and reason() == "no heat-map frame since the start screen or the last park",
	"in the next park it waits for that park's heat map (" .. tostring(reason()) .. ")")
G.bHeatMapStopped = false
check(runs(1) == 1, "it runs once that heat map advances")

-- The update check covers the functions the guard needs
local tHooked = {}
for _, h in ipairs(require("BEAST.Pages").tHooks) do
	tHooked[h.sModule .. "." .. h.sFunc] = true
end
check(tHooked["Managers.HeatMapManager.Advance"] and tHooked["StartScreen.Shared.StartScreenHUD.Activate"]
	and tHooked["StartScreen.Shared.StartScreenHUD.Deactivate"], "BEAST.Pages lists the guard's three functions")

G.done("test_parkguard")
