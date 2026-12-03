-----------------------------------------------------------------------
--  Offline test of FrameWatch 0.1.0 (lab/x16) as session S10 runs it,
--  with stand-ins for the game: Game.GameScript loaded before the pack,
--  GameHelpers.ModeHelper loaded later (and replaced once), mode helper
--  objects that look methods up on the class, worlds, the clipboard.
--  No lab: FrameWatch runs alone beside PZ2QoL.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x16.lua
--  Grade: offline.
-----------------------------------------------------------------------
local DIR = "lab/x16/FrameWatch/Main/"
local nFailed, nPassed = 0, 0

local function check(bOk, sWhat)
	if bOk then
		nPassed = nPassed + 1
	else
		nFailed = nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

-- As in the game (spec 2.56): after module(...), the calling file's bare
-- global names resolve in the module table, not _G.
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

-----------------------------------------------------------------------
-- api stand-ins
-----------------------------------------------------------------------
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

-- Game.GameScript: loaded before mod packs (spec 2.45)
local nGameTicks = 0
local GameScript = { OnAdvance = function() nGameTicks = nGameTicks + 1 end }
package.loaded["game.gamescript"] = GameScript

-- GameHelpers.ModeHelper: a class; its objects look methods up on it at call time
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

-----------------------------------------------------------------------
-- 1. load, register, Setup
-----------------------------------------------------------------------
local Pack = assert(loadfile(DIR .. "database.framewatchluadatabase.lua"))("Database.FrameWatchLuaDatabase")
Pack = Pack or package.loaded["database.framewatchluadatabase"]
check(type(Pack.AddContentToCall) == "function", "FrameWatch's database module loads")
check(GameScript.OnAdvance ~= nil and FrameWatchState.tWrapped[GameScript] == true, "OnAdvance wrapped at load")
local tContent = {}
Pack.AddContentToCall(tContent)
Pack.AddContentToCall(tContent)
check(#tContent == 1 and type(tContent[1].Setup) == "function" and type(tContent[1].Shutdown) == "function", "one entry with Setup and Shutdown, once")
check(tContent[1].Setup() == nil, "Setup returns nothing (true would count as expensive, spec 2.41)")
check(nCopies == 1 and string.find(sClipboard, "copy #1 at", 1, true) and string.find(sClipboard, "Setup (FrameWatch is running)", 1, true), "a first copy at Setup")
check(string.find(sClipboard, "mods: FrameWatch, PZ2Guardian, PZ2QoL", 1, true) ~= nil, "the mods listed")
frames(3)
check(nGameTicks == 3, "the game's own OnAdvance still runs every frame")

-----------------------------------------------------------------------
-- 2. ModeHelper loads later; the next check wraps it
-----------------------------------------------------------------------
package.loaded["gamehelpers.modehelper"] = ModeHelper
sWorld = "startscreenglobe"
local nCopiesBefore = nCopies
frame()
check(nCopies == nCopiesBefore + 1 and string.find(sClipboard, "world introsequence -> startscreenglobe", 1, true), "a copy when the world changes")
frames(150)
check(FrameWatchState.tWrapped[ModeHelper] == true, "ModeHelper.Advance wrapped by a later check")
check(string.find(table.concat(FrameWatchState.tHooks, ";"), "ModeHelper.Advance wrapped (checked again", 1, true) ~= nil, "the hook recorded")
tHelpers = { helper("HubAnimalMarket") }
frames(60)
check(nAdvances == 60, "the game's own Advance still runs")
tHelpers[1].sMode = "HubAnimalStorage"
frame()
frame(120)
frames(10)
-- a frame with no helper advancing keeps the label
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
check(tMarket and tMarket.nFrames == 60 and tMarket.nVisits == 1, "the Market's frames counted: " .. tostring(tMarket and tMarket.nFrames))
check(tStorage and tStorage.nMax >= 119 and tStorage.n100 == 1 and tStorage.n33 == 1 and tStorage.nFrames == 17,
	"the Storage screen: 17 frames, one of 120 ms (frames without a helper keep the label): " .. tostring(tStorage and tStorage.nFrames))
check(screenRow("startscreenglobe / HubAnimalStorage+Overlay") ~= nil, "two helpers make one label")
check(screenRow("startscreenglobe / HubTradeHistory") ~= nil, "a helper that raises is skipped, the other still names the screen")
local tSpike = FrameWatchState.tSpikes[#FrameWatchState.tSpikes]
check(tSpike and tSpike[2] >= 119 and tSpike[3] == "startscreenglobe / HubAnimalStorage" and tSpike[4] > 0.1 and tSpike[4] < 0.2,
	"the 120 ms frame listed with its screen and time since the screen began")

-----------------------------------------------------------------------
-- 3. the world changes: a copy, and that frame left out
-----------------------------------------------------------------------
tHelpers = { helper("Select") }
sWorld = "sandbox"
nCopiesBefore = nCopies
frame()
check(nCopies == nCopiesBefore + 1 and string.find(sClipboard, "world startscreenglobe -> sandbox", 1, true), "a copy when the park opens")
local nSkipped = FrameWatchState.nSkipped
frame(400)
check(FrameWatchState.nSkipped == nSkipped + 1, "the frame after a copy is left out")
check((screenRow("sandbox / Select") or {}).nMax < 400, "the copy frame is not in the screen's numbers")
frames(30)

-----------------------------------------------------------------------
-- 4. a replaced ModeHelper table is wrapped again
-----------------------------------------------------------------------
local ModeHelper2 = makeModeHelper()
package.loaded["gamehelpers.modehelper"] = ModeHelper2
tHelpers = { setmetatable({ sMode = "SelectMode" }, ModeHelper2) }
frames(150)
check(FrameWatchState.tWrapped[ModeHelper2] == true, "the new ModeHelper table wrapped")
check(screenRow("sandbox / SelectMode") ~= nil, "its helpers name the screen")

-----------------------------------------------------------------------
-- 5. the quit: the Shutdown hook copies the whole report
-----------------------------------------------------------------------
sWorld = "nil"
frame()
check(string.find(sClipboard, "world sandbox -> nil", 1, true) ~= nil, "a copy when the world ends at the quit")
check(tContent[1].Shutdown() == nil, "Shutdown returns nothing")
check(string.find(sClipboard, "quit: Shutdown hook", 1, true) ~= nil, "the last copy at the Shutdown hook")
check(string.find(sClipboard, "\nstartscreenglobe / HubAnimalStorage | 1 | 17 | ", 1, true) ~= nil, "the report's screen row: " .. (string.match(sClipboard, "\n(startscreenglobe / HubAnimalStorage |[^\n]*)") or "missing"))
check(string.find(sClipboard, "| 120 | startscreenglobe / HubAnimalStorage | +0.1", 1, true) ~= nil, "the report's long frame line")
check(string.find(sClipboard, "screen changes (game time s | screen)", 1, true) ~= nil and string.find(sClipboard, "| sandbox / Select\n", 1, true) ~= nil, "the screen changes listed")
check(string.find(sClipboard, "skipped (copy frames)", 1, true) ~= nil, "the copy frames counted in the header")

print(string.format("session: %d passed, %d failed", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
