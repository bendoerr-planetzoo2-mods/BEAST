-- Test FrameWatch, which times each screen's frames and copies its report to the clipboard. It
-- runs without BEAST, so it has its own stand-ins here.
--
-- Usage: lua5.3 tests/test_framewatch.lua

local DIR = "lab/FrameWatch/Main/"
local nFailed, nPassed = 0, 0

local function check(bOk, sWhat)
	if bOk then
		nPassed = nPassed + 1
	else
		nFailed = nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

-- As in the game, a file's bare globals go to its module table after module()
function module(sName)
	local t = package.loaded[string.lower(sName)]
	if type(t) ~= "table" then
		t = {}
		package.loaded[string.lower(sName)] = t
	end
	local fnCaller = debug.getinfo(2, "f").func
	for i = 1, 255 do
		local sUp = debug.getupvalue(fnCaller, i)
		if sUp == nil then
			break
		end
		if sUp == "_ENV" then
			debug.setupvalue(fnCaller, i, t)
			break
		end
	end
	return t
end

local nTime, nPerf = 0, 0
local sWorld = "introsequence"
local sClipboard, nCopies = nil, 0
api = {
	time = {
		GetTotalTimeUnscaled = function() return nTime end,
		GetPerformanceTimer = function() return nPerf end,
		DiffPerformanceTimers = function(a, b) return a - b end,
		PerformanceTimeToMilliseconds = function(n) return n end,
	},
	world = { GetCurrent = function() return sWorld end },
	content = { GetLoadedContentPackDebugNames = function() return { "Content0", "FrameWatch", "PZ2Guardian", "PZ2QoL" } end },
	input = { CopyToClipboard = function(s) sClipboard = s; nCopies = nCopies + 1 end },
}

-- Game.GameScript loads before mods
local nGameTicks = 0
local GameScript = { OnAdvance = function() nGameTicks = nGameTicks + 1 end }
package.loaded["game.gamescript"] = GameScript

-- As in the game, objects look methods up on their class at each call
local nAdvances = 0
local function makeModeHelper()
	local C = {}
	C.__index = C
	C.Advance = function(self) nAdvances = nAdvances + 1 end
	C.GetCurrentModeName = function(self)
		if self.bBroken then
			error("no mode")
		end
		return self.sMode
	end
	return C
end
local ModeHelper = makeModeHelper()
local function helper(sMode)
	return setmetatable({ sMode = sMode }, ModeHelper)
end

local tHelpers = {}
local function frame(nMs)
	nTime = nTime + (nMs or 16.7) / 1000
	nPerf = nPerf + (nMs or 16.7)
	for _, h in ipairs(tHelpers) do
		h:Advance()
	end
	package.loaded["game.gamescript"].OnAdvance({}, (nMs or 16.7) / 1000)
end
local function frames(n, nMs)
	for _ = 1, n do
		frame(nMs)
	end
end

-- FrameWatch loads and makes its first copy
local Pack = assert(loadfile(DIR .. "database.framewatchluadatabase.lua"))("Database.FrameWatchLuaDatabase")
Pack = Pack or package.loaded["database.framewatchluadatabase"]
check(type(Pack.AddContentToCall) == "function", "FrameWatch's database file loads")
check(GameScript.OnAdvance ~= nil and FrameWatchState.tWrapped[GameScript] == true, "FrameWatch wraps OnAdvance as it loads")
local tContent = {}
Pack.AddContentToCall(tContent)
Pack.AddContentToCall(tContent)
check(#tContent == 1 and type(tContent[1].Setup) == "function" and type(tContent[1].Shutdown) == "function", "it adds itself once, with Setup and Shutdown")
check(tContent[1].Setup() == nil, "Setup returns nothing, because the game counts true as slow")
check(nCopies == 1 and string.find(sClipboard, "copy #1 at", 1, true) and string.find(sClipboard, "Setup (FrameWatch is running)", 1, true), "Setup makes the first copy")
check(string.find(sClipboard, "mods: FrameWatch, PZ2Guardian, PZ2QoL", 1, true) ~= nil, "the copy lists the mods")
frames(3)
check(nGameTicks == 3, "the game's own OnAdvance still runs every frame")

-- ModeHelper loads later and is still hooked
package.loaded["gamehelpers.modehelper"] = ModeHelper
sWorld = "startscreenglobe"
local nCopiesBefore = nCopies
frame()
check(nCopies == nCopiesBefore + 1 and string.find(sClipboard, "world introsequence -> startscreenglobe", 1, true), "a world change makes a copy")
frames(150)
check(FrameWatchState.tWrapped[ModeHelper] == true, "ModeHelper.Advance is wrapped after it loads")
check(string.find(table.concat(FrameWatchState.tHooks, ";"), "ModeHelper.Advance wrapped (checked again", 1, true) ~= nil, "the hook is recorded")
tHelpers = { helper("HubAnimalMarket") }
frames(60)
check(nAdvances == 60, "the game's own Advance still runs")
tHelpers[1].sMode = "HubAnimalStorage"
frame()
frame(120)
frames(10)
-- A frame with no helper keeps the last label
tHelpers = {}
frames(5)
tHelpers = { helper("HubAnimalStorage"), helper("Overlay") }
frames(5)
local broken = helper("Broken")
broken.bBroken = true
tHelpers = { broken, helper("HubTradeHistory") }
frames(3)

local function screenRow(sLabel)
	return FrameWatchState.tScreens[sLabel]
end
local tMarket = screenRow("startscreenglobe / HubAnimalMarket")
local tStorage = screenRow("startscreenglobe / HubAnimalStorage")
check(tMarket and tMarket.nFrames == 60 and tMarket.nVisits == 1, "every frame on the Market is counted: " .. tostring(tMarket and tMarket.nFrames))
check(tStorage and tStorage.nMax >= 119 and tStorage.n100 == 1 and tStorage.n33 == 1 and tStorage.nFrames == 17,
	"the Storage screen has 17 frames, one of them 120 ms: " .. tostring(tStorage and tStorage.nFrames))
check(screenRow("startscreenglobe / HubAnimalStorage+Overlay") ~= nil, "two helpers at once share one label")
check(screenRow("startscreenglobe / HubTradeHistory") ~= nil, "a helper that throws is skipped, and the other names the screen")
local tSpike = FrameWatchState.tSpikes[#FrameWatchState.tSpikes]
check(tSpike and tSpike[2] >= 119 and tSpike[3] == "startscreenglobe / HubAnimalStorage" and tSpike[4] > 0.1 and tSpike[4] < 0.2,
	"the 120 ms frame is listed with its screen and the time since that screen began")

-- A world change copies the report, and the slow frame after the copy isn't counted
tHelpers = { helper("Select") }
sWorld = "sandbox"
nCopiesBefore = nCopies
frame()
check(nCopies == nCopiesBefore + 1 and string.find(sClipboard, "world startscreenglobe -> sandbox", 1, true), "opening a park makes a copy")
local nSkipped = FrameWatchState.nSkipped
frame(400)
check(FrameWatchState.nSkipped == nSkipped + 1, "the frame after a copy isn't counted")
check((screenRow("sandbox / Select") or {}).nMax < 400, "that frame isn't in the screen's numbers")
frames(30)

-- A replaced ModeHelper is hooked again
local ModeHelper2 = makeModeHelper()
package.loaded["gamehelpers.modehelper"] = ModeHelper2
tHelpers = { setmetatable({ sMode = "SelectMode" }, ModeHelper2) }
frames(150)
check(FrameWatchState.tWrapped[ModeHelper2] == true, "the new ModeHelper is wrapped")
check(screenRow("sandbox / SelectMode") ~= nil, "its helpers name the screen")

-- The quit copies the whole report
sWorld = "nil"
frame()
check(string.find(sClipboard, "world sandbox -> nil", 1, true) ~= nil, "the world change at the quit makes a copy")
check(tContent[1].Shutdown() == nil, "Shutdown returns nothing")
check(string.find(sClipboard, "quit: Shutdown hook", 1, true) ~= nil, "Shutdown makes the last copy")
check(string.find(sClipboard, "\nstartscreenglobe / HubAnimalStorage | 1 | 17 | ", 1, true) ~= nil, "the report has the screen's row: " .. (string.match(sClipboard, "\n(startscreenglobe / HubAnimalStorage |[^\n]*)") or "missing"))
check(string.find(sClipboard, "| 120 | startscreenglobe / HubAnimalStorage | +0.1", 1, true) ~= nil, "the report has the long frame")
check(string.find(sClipboard, "screen changes (game time s | screen)", 1, true) ~= nil and string.find(sClipboard, "| sandbox / Select\n", 1, true) ~= nil, "the report has the screen changes")
check(string.find(sClipboard, "skipped (copy frames)", 1, true) ~= nil, "the report says how many frames weren't counted")

print(string.format("session: %d passed, %d failed", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
