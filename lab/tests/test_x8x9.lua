-----------------------------------------------------------------------
--  Offline test of session S3's packs (BEASTLab, the BEAST S3 test
--  build, AlphaTest and ZuluTest from lab/x8x9) with stand-ins for the
--  game.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x8x9.lua
--
--  Replays: the game's start-up (packs in list order, the hook list,
--  Setup); GameHelpers.ModeHelper loading through require after mods
--  start (spec 2.45); frames where BaseGame.Advance calls
--  self:OnAdvance and each mode helper's Advance runs; then a park whose
--  environment loads HeatMapManager with its own copy of require,
--  creates the manager and caches its Advance before the first frame
--  (spec 2.40). Grade: offline.
-----------------------------------------------------------------------
local DIRS = { "lab/BEASTLab/Main/", "lab/x8x9/BEAST/Main/", "lab/x8x9/AlphaTest/Main/", "lab/x8x9/ZuluTest/Main/" }
local PACKS = { "AlphaTest", "BEAST", "BEASTLab", "Content0", "ZuluTest" }
local nFailed, nPassed = 0, 0

local function check(bOk, sWhat)
	if bOk then
		nPassed = nPassed + 1
	else
		nFailed = nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

-- the game's module(...) and case-insensitive module loading across packs
-- As in the game (spec 2.56): after module(...), the calling file's bare
-- global names resolve in the module table, not _G.
function module(sName)
	-- a module already loaded keeps its table (spec 2.46)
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
table.insert(package.searchers, 2, function(sName)
	for _, sDir in ipairs(DIRS) do
		local sFile = sDir .. string.lower(sName) .. ".lua"
		local f = io.open(sFile, "r")
		if f then
			f:close()
			return function(...)
				local t = assert(loadfile(sFile))(...)
				return t or package.loaded[string.lower(sName)]
			end
		end
	end
	return "\n\tnot in any test pack"
end)
local fnLuaRequire = require
require = function(sName)
	local sKey = string.lower(sName)
	if package.loaded[sKey] ~= nil then
		return package.loaded[sKey]
	end
	local t = fnLuaRequire(sName)
	package.loaded[sKey] = t
	return t
end
tryrequire = function(sName)
	local bOk, t = pcall(require, sName)
	return bOk and t or nil
end
local fnEngineRequire = require   -- what engine modules loaded before mods hold

-- api stand-ins
local nFrame = 0
local sWorld = "startscreenglobe"
local tOverlays = {}
local tViews = {}
api = {
	debug = { Trace = function() end, Warning = function() end },
	time = {
		GetTotalTimeUnscaled = function() return nFrame / 60 end,
		GetPerformanceTimer = function() return os.clock() end,
		DiffPerformanceTimers = function(a, b) return a - b end,
		PerformanceTimeToMilliseconds = function(n) return n * 1000 end,
	},
	world = { GetCurrent = function() return sWorld end },
	content = { GetLoadedContentPackDebugNames = function() return PACKS end },
	ui2 = {
		LoadOverlay = function(sName) tOverlays[sName] = { nAsked = nFrame } end,
		IsOverlayLoaded = function(sName) return tOverlays[sName] ~= nil and nFrame - tOverlays[sName].nAsked >= 2 end,
		MapResources = function(sName) tOverlays[sName].bMapped = true end,
		UnmapResources = function(sName) tOverlays[sName].bMapped = false end,
		AreResourcesUnmapped = function(sName) return not tOverlays[sName].bMapped end,
		UnloadOverlay = function(sName) tOverlays[sName].bUnloaded = true end,
	},
	input = { CopyToClipboard = function() end, GetFromClipboard = function() return "" end },
}
package.loaded["ui2.viewwrapper"] = {
	new = function()
		local o = { bShut = false, bReady = false }
		function o:Init(t) self.t = t; self.nMade = nFrame; tViews[#tViews + 1] = self end
		function o:Shutdown() self.bShut = true end
		return o
	end,
}
-- the game's own modules loaded before mods start
local GameScript = { OnAdvance = function() end, OnPrepareToShutdown = function() end }
package.loaded["game.gamescript"] = GameScript
local oGame = setmetatable({}, { __index = GameScript })   -- BaseGame.Advance calls self:OnAdvance
package.loaded["environment.environment"] = {
	_LoadManagerModule = function(self, sName) return fnEngineRequire(sName) end,
}
-- loaded later: the mode helper (through require, 2.45) and a park manager
local nModeAdvanceOriginal = 0
local bGameThrows = false
package.preload["GameHelpers.ModeHelper"] = function()
	return { Advance = function(self)
		if bGameThrows then
			error("game error")
		end
		nModeAdvanceOriginal = nModeAdvanceOriginal + 1
	end }
end
local nHeatMapOriginal = 0
package.preload["Managers.HeatMapManager"] = function()
	return { Advance = function(self) nHeatMapOriginal = nHeatMapOriginal + 1 end }
end

-- Database.Main as the game has it
local tContentToCall = {}
local Main = {}
Main.CallOnContent = function(sMethod, ...)
	for _, value in pairs(tContentToCall) do
		if value[sMethod] ~= nil then
			value[sMethod](...)
		end
	end
end
Main.CallOnContentEx = Main.CallOnContent
package.loaded["database.main"] = Main

local function uiFrame()
	nFrame = nFrame + 1
	for _, o in ipairs(tViews) do
		if not o.bReady and not o.bShut and nFrame - o.nMade >= 3 then
			o.bReady = true
			o.t.fnOnReadyCallback()
		end
	end
end

-- start-up
table.insert(tContentToCall, { Init = function() end })
-- a third mod whose tick throws on every call: the tick breaker (4.11)
local nThrowerTicks = 0
table.insert(tContentToCall, { AddBEASTHooks = function(fnAdd)
	fnAdd("TickThrower", { tick = function()
		nThrowerTicks = nThrowerTicks + 1
		error("TickThrower throws on purpose")
	end })
end })
local co = coroutine.create(function()
	for _, sPack in ipairs(PACKS) do
		local db = tryrequire("Database." .. sPack .. "LuaDatabase")
		if db ~= nil and db.AddContentToCall ~= nil then
			db.AddContentToCall(tContentToCall)
		end
	end
	Main.CallOnContentEx("Init")
	Main.CallOnContent("AddDatabaseFunctions", {})
	Main.CallOnContent("AddPlayerMethods", {})
	Main.CallOnContent("Setup")
end)
while coroutine.status(co) ~= "dead" and nFrame < 5000 do
	assert(coroutine.resume(co))
	uiFrame()
end
check(coroutine.status(co) == "dead", "startup finished")

-- the hub: the start screen's mode helper, loaded through require
local ModeHelper = require("GameHelpers.ModeHelper")
local oHelper = setmetatable({ currentModeName = "Globe" }, { __index = ModeHelper })
local function hubFrames(sMode, n)
	oHelper.currentModeName = sMode
	for _ = 1, n do
		uiFrame()
		oHelper:Advance(1 / 60)
		oGame:OnAdvance(1 / 60)
	end
end
sWorld = "startscreenglobe"
hubFrames("Globe", 120)
hubFrames("HubAnimalMarket", 120)
hubFrames("HubAnimalStorage", 120)

-- a park: the environment loads the manager, creates it and caches its
-- Advance before the first frame
sWorld = "parkworld"
local Environment = package.loaded["environment.environment"]
local HeatMapManager = Environment._LoadManagerModule({}, "Managers.HeatMapManager")
local oManager = setmetatable({}, { __index = HeatMapManager })
local fnCachedAdvance = oManager.Advance
oHelper.currentModeName = "Select"
local nParkFrames = 420
for _ = 1, nParkFrames do
	uiFrame()
	fnCachedAdvance(oManager)
	oHelper:Advance(1 / 60)
	oGame:OnAdvance(1 / 60)
end
-- one more tick so the last place is reported
nFrame = nFrame + 200
oGame:OnAdvance(1 / 60)

local Results = package.loaded["beastlab.results"]
local tLines = {}
local function collect()
	tLines = {}
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sTest, sCheck, sStatus, _, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sTest then
			tLines[sTest .. "|" .. sCheck] = { sStatus, sDetail }
		end
	end
end
collect()
local function status(sKey) return tLines[sKey] and tLines[sKey][1] end
local function detail(sKey) return tLines[sKey] and tLines[sKey][2] or "" end
local function dump()
	for k, v in pairs(tLines) do print(k, v[1], v[2]) end
end

check(status("BEAST|boot") == "ok", "BEAST test build booted: " .. detail("BEAST|boot"))
check(status("X7|registration") == "ok" and string.find(detail("X7|registration"), "^2 mods: AlphaTest, ZuluTest; 4 hooks, 3 ticks"), "registration: " .. detail("X7|registration"))
check(status("X8|tick hook") == "ok", "tick hook in place")
check(status("hooks|install GameHelpers.ModeHelper.Advance") == "ok" and string.find(detail("hooks|install GameHelpers.ModeHelper.Advance"), "%(require, #1%)"), "ModeHelper dispatcher via require: " .. detail("hooks|install GameHelpers.ModeHelper.Advance"))
check(status("hooks|install Managers.HeatMapManager.Advance") == "ok" and string.find(detail("hooks|install Managers.HeatMapManager.Advance"), "%(manager load, #1%)"), "HeatMapManager dispatcher at manager load: " .. detail("hooks|install Managers.HeatMapManager.Advance"))
check(nModeAdvanceOriginal == 360 + nParkFrames, "the game's ModeHelper.Advance ran every frame: " .. nModeAdvanceOriginal)
check(nHeatMapOriginal == nParkFrames, "the game's HeatMapManager.Advance ran every park frame: " .. nHeatMapOriginal)

-- X8 (a)
check(string.find(detail("X8|tick startscreenglobe: Globe"), "^120 ticks .* ModeHelper.Advance 120 %(1.00 per tick%)"), "globe ticks: " .. detail("X8|tick startscreenglobe: Globe"))
check(string.find(detail("X8|tick startscreenglobe: HubAnimalMarket"), "^120 ticks"), "market ticks: " .. detail("X8|tick startscreenglobe: HubAnimalMarket"))
check(string.find(detail("X8|tick startscreenglobe: HubAnimalStorage"), "^120 ticks"), "storage ticks: " .. detail("X8|tick startscreenglobe: HubAnimalStorage"))
check(string.find(detail("X8|tick parkworld: Select"), "^4%d%d ticks"), "park ticks: " .. detail("X8|tick parkworld: Select"))
-- X8 (b)
check(status("X8|HeatMapManager hook from before the park's first frame") == "ok", "early hook ran: " .. detail("X8|HeatMapManager hook from before the park's first frame"))
check(status("X8|raw re-wrap after the first frame") == "ok" and string.find(detail("X8|raw re-wrap after the first frame"), "^ran 0 times"), "raw late wrap never ran: " .. detail("X8|raw re-wrap after the first frame"))
check(status("X8|BEAST hook added after the first frame") == "ok", "late BEAST hook ran: " .. detail("X8|BEAST hook added after the first frame"))
-- X9
check(status("X9|hook order") == "ok", "hook order: " .. detail("X9|hook order"))
check(status("hooks|off: ZuluTest GameHelpers.ModeHelper.Advance") == "info" and string.find(detail("hooks|off: ZuluTest GameHelpers.ModeHelper.Advance"), "after 3 errors %(before%); last: .*throws on purpose"), "ZuluTest's hook switched off: " .. detail("hooks|off: ZuluTest GameHelpers.ModeHelper.Advance"))
check(status("X9|throwing hook contained") == "ok", "contained: " .. detail("X9|throwing hook contained"))
check(status("X9|tick AlphaTest") == "ok" and status("X9|tick ZuluTest") == "ok", "both ticks ran: " .. detail("X9|tick AlphaTest") .. " / " .. detail("X9|tick ZuluTest"))
-- the tick breaker: a tick that throws is called 3 times, then switched off;
-- the other ticks keep running
check(nThrowerTicks == 3, "the throwing tick ran 3 times, then off: " .. nThrowerTicks)
check(status("X9|tick TickThrower") == "fail" and string.find(detail("X9|tick TickThrower"), "^3 calls"), "throwing tick reported off: " .. detail("X9|tick TickThrower"))
check(string.find(detail("X9|tick AlphaTest"), "^" .. (360 + nParkFrames + 1) .. " calls"), "AlphaTest's tick ran on every frame after it: " .. detail("X9|tick AlphaTest"))
-- the raw re-wrap of X8 (b) sits over BEAST's dispatcher: BEAST leaves it
-- alone instead of wrapping it again (two re-wrapping mods would loop)
check(status("hooks|left alone Managers.HeatMapManager.Advance") == "info", "a function wrapped over is left alone: " .. detail("hooks|left alone Managers.HeatMapManager.Advance"))
check(status("hooks|install Managers.HeatMapManager.Advance") == "ok", "and the install line stays ok")
-- a module's new table gets a dispatcher of its own; the old one keeps its own original
package.loaded["GameHelpers.ModeHelper"], package.loaded["gamehelpers.modehelper"] = nil, nil
local ModeHelper2 = require("GameHelpers.ModeHelper")
collect()
check(ModeHelper2 ~= ModeHelper and string.find(detail("hooks|install GameHelpers.ModeHelper.Advance"), "^dispatcher on the module's new table %(require, #2%)"), "new table: " .. detail("hooks|install GameHelpers.ModeHelper.Advance"))
local nBefore = nModeAdvanceOriginal
ModeHelper.Advance(oHelper)
ModeHelper2.Advance(oHelper)
check(nModeAdvanceOriginal == nBefore + 2, "old and new tables each call their own original")
-- the original put back on the same table (the dispatcher dropped): put back
local fnOriginal2 = nil
for _, target in pairs(_G.BEASTTestState.tTargets) do
	if target.sKey == "gamehelpers.modehelper" then
		fnOriginal2 = target.fnOriginal
		ModeHelper2.Advance = fnOriginal2
	end
end
require("GameHelpers.ModeHelper")
collect()
check(ModeHelper2.Advance ~= fnOriginal2 and string.find(detail("hooks|install GameHelpers.ModeHelper.Advance"), "^dispatcher put back"), "dropped dispatcher put back: " .. detail("hooks|install GameHelpers.ModeHelper.Advance"))

-- the game's own errors still reach the game (the original is called outside any pcall)
bGameThrows = true
local bThrew = not pcall(ModeHelper.Advance, oHelper)
bGameThrows = false
check(bThrew, "a game error inside the dispatched function still propagates")

if nFailed > 0 then
	dump()
end
print(string.format("%d passed, %d failed", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
