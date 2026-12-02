-----------------------------------------------------------------------
--  Database.BEASTLuaDatabase  (S3 TEST BUILD: not BEAST)
--
--  BEAST phase 0 test pack for session S3: experiments X8 (the tick and
--  patch timing) and X9 (two mods hook one game function; one throws).
--  docs/2026-12-01 Initial Spec.md 4.10, 4.10a, 4.11, section 5.
--  A first cut of BEAST's game-code layer, only as far as the tests need:
--   - registration as in X7 (S2): a small table in the game's hook list
--     whose Setup collects AddBEASTMod and AddBEASTHooks from every pack;
--   - hooks (4.10, 4.10a): a mod adds { module, func, before, after,
--     order }. BEAST wraps the function once with a dispatcher: the
--     mods' before hooks (order, then mod name), the game's function
--     (outside any pcall), the after hooks. Each hook runs in its own
--     pcall; after 3 errors it is switched off and reported. The
--     dispatcher goes in when the module loads (require, tryrequire,
--     environment manager load), or at once if it is already loaded.
--     Each load of the module is checked again: a new table gets its own
--     dispatcher; a dispatcher dropped (the game's original back) is put
--     back; a function wrapped over by another mod, or replaced, is
--     reported once and never re-wrapped (two re-wrapping mods would
--     wrap each other without end). Review of 2026-12-02;
--   - the tick (4.11): GameScript.OnAdvance, BEAST's code in one pcall,
--     each mod's tick in its own pcall, timed, off after 3 errors.
--  X8 (a): counts ticks per place (world and current modes) against the
--  game's ModeHelper.Advance calls. X8 (b): a BEAST hook on
--  HeatMapManager.Advance from before the park's first frame; once the
--  park has run, a raw re-wrap of that function and a BEAST hook added
--  late, to see which still run (spec 2.40).
--  State lives in one global table, BEASTTestState: a module's file can
--  run twice during start-up (spec 2.46). Writes nothing to saves.
--  Uninstall: delete Win64\ovldata\BEAST while the game is closed.
-----------------------------------------------------------------------
local global       = _G
local api          = global.api
local pcall        = global.pcall
local type         = global.type
local tostring     = global.tostring
local tonumber     = global.tonumber
local ipairs       = global.ipairs
local pairs        = global.pairs
local select       = global.select
local string       = global.string
local table        = global.table
local math         = global.math

local Pack = module(...)

local PACK = "BEAST"
local MAX_ERRORS = 3
local REPORT_EVERY = 2          -- seconds of real time between progress reports
local LATE_AFTER = 300          -- park frames before the late patches go in
local MAX_PLACES = 24

local S = global.BEASTTestState
if type(S) ~= "table" then
	S = {
		nRuns = 0, bBooted = false,
		tMods = {}, tTicks = {}, tTargets = {}, tPatchedBy = {},
		tPlaces = {}, nPlaces = 0, sLastPlace = nil, nLastNow = nil, nLastReport = 0,
		tModesSeen = {}, nModeAdvances = 0,
		nHookA = 0, nRawB1 = 0, nHookB2 = 0, bLate = false,
	}
	global.BEASTTestState = S
end
S.nRuns = S.nRuns + 1

-- reports to the lab's store, or a timed queue the lab empties (as in S2)
local function report(sTest, sCheck, sStatus, vDetail)
	local Results = global.package.loaded["beastlab.results"]
	if type(Results) ~= "table" then
		local bOk, t = pcall(global.tryrequire, "BEASTLab.Results")
		Results = (bOk and type(t) == "table") and t or nil
	end
	if Results ~= nil then
		Results.Report(sTest, sCheck, sStatus, vDetail)
	else
		local bOk, nTime = pcall(function() return api.time.GetTotalTimeUnscaled() end)
		global.BEASTLabQueue = global.BEASTLabQueue or {}
		table.insert(global.BEASTLabQueue, { sTest, sCheck, sStatus, vDetail, bOk and nTime or nil })
	end
end

local function now()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	return (bOk and type(n) == "number") and n or 0
end

local function perfNow()
	local bOk, t = pcall(function() return api.time.GetPerformanceTimer() end)
	return bOk and t or nil
end

local function perfMs(tStart)
	if tStart == nil then
		return 0
	end
	local bOk, n = pcall(function()
		return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), tStart))
	end)
	return (bOk and type(n) == "number") and n or 0
end

-----------------------------------------------------------------------
-- Hooks (4.10, 4.10a)
-----------------------------------------------------------------------
local function sortHooks(tList)
	table.sort(tList, function(a, b)
		if a.nOrder ~= b.nOrder then
			return a.nOrder < b.nOrder
		end
		if a.sMod ~= b.sMod then
			return a.sMod < b.sMod
		end
		return a.nSeq < b.nSeq
	end)
end

local function fault(target, h, sWhen, sErr)
	h.nErrors = h.nErrors + 1
	h.sLastError = tostring(sErr)
	if h.nErrors >= MAX_ERRORS and not h.bOff then
		h.bOff = true
		report("hooks", "off: " .. h.sMod .. " " .. target.sName, "info",
			"switched off after " .. h.nErrors .. " errors (" .. sWhen .. "); last: " .. h.sLastError)
	end
end

local function runHooks(target, sWhen, ...)
	for _, h in ipairs(target.tList) do
		local fn = h[sWhen]
		if fn ~= nil and not h.bOff then
			h.nCalls = h.nCalls + 1
			local bOk, sErr = pcall(fn, ...)
			if not bOk then
				fault(target, h, sWhen, sErr)
			end
		end
	end
end

-- each dispatcher keeps the original it wrapped: a module's new table
-- gets a dispatcher of its own, and the old one still calls its own
local function makeDispatcher(target, fnOriginal)
	return function(...)
		pcall(runHooks, target, "before", ...)
		local tResult = table.pack(fnOriginal(...))
		pcall(runHooks, target, "after", ...)
		return table.unpack(tResult, 1, tResult.n)
	end
end

-- Called on every load of the module, not once: missing means the table
-- is new, or the function is back to the original the dispatcher wrapped.
local function installTarget(target, tModule, sRoute)
	if type(tModule) ~= "table" then
		return
	end
	local fn = tModule[target.sFunc]
	local sWhy = "dispatcher in place"
	if target.tModule == tModule then
		if fn == target.fnDispatcher or target.bLeft then
			return
		end
		if fn ~= target.fnOriginal then
			target.bLeft = true
			report("hooks", "left alone " .. target.sName, "info", "wrapped over by another mod or replaced on the same table ("
				.. sRoute .. "); never re-wrapped")
			return
		end
		sWhy = "dispatcher put back: the original was back"
	elseif target.tModule ~= nil then
		sWhy = "dispatcher on the module's new table"
	end
	if type(fn) ~= "function" then
		target.tModule, target.fnOriginal, target.fnDispatcher, target.bLeft = tModule, nil, nil, true
		report("hooks", "install " .. target.sName, "fail", target.sFunc .. " is a " .. type(fn) .. ", not a function")
		return
	end
	target.tModule, target.fnOriginal, target.bLeft = tModule, fn, false
	target.fnDispatcher = makeDispatcher(target, fn)
	tModule[target.sFunc] = target.fnDispatcher
	target.nInstalls = (target.nInstalls or 0) + 1
	report("hooks", "install " .. target.sName, "ok", sWhy .. " (" .. sRoute .. ", #" .. target.nInstalls .. "); " .. #target.tList .. " hooks")
end

local function loadedModule(sKey)
	local tLoaded = global.package and global.package.loaded
	return type(tLoaded) == "table" and tLoaded[sKey] or nil
end

local function installFor(sKey, tModule, sRoute)
	for _, target in pairs(S.tTargets) do
		if target.sKey == sKey then
			installTarget(target, tModule, sRoute)
		end
	end
end

local nSeq = 0
local function addHook(sMod, tSpec)
	if type(tSpec) ~= "table" or type(tSpec.module) ~= "string" or type(tSpec.func) ~= "string"
		or (type(tSpec.before) ~= "function" and type(tSpec.after) ~= "function") then
		report("hooks", "refused from " .. tostring(sMod), "fail", "a hook needs module, func and before or after")
		return
	end
	local sKey = string.lower(tSpec.module)
	local sName = tSpec.module .. "." .. tSpec.func
	local target = S.tTargets[sKey .. "|" .. tSpec.func]
	if target == nil then
		target = { sKey = sKey, sFunc = tSpec.func, sName = sName, tList = {} }
		S.tTargets[sKey .. "|" .. tSpec.func] = target
	end
	nSeq = nSeq + 1
	target.tList[#target.tList + 1] = {
		sMod = tostring(sMod), nOrder = tonumber(tSpec.order) or 0, nSeq = nSeq,
		before = tSpec.before, after = tSpec.after, nCalls = 0, nErrors = 0, bOff = false,
	}
	sortHooks(target.tList)
	installTarget(target, loadedModule(sKey), "already loaded")
	return target
end

local function addTick(sMod, fn)
	S.tTicks[#S.tTicks + 1] = { sMod = tostring(sMod), fn = fn, nCalls = 0, nErrors = 0, bOff = false, nMaxMs = 0 }
end

-----------------------------------------------------------------------
-- The tick (4.11) and X8 (a): ticks per place
-----------------------------------------------------------------------
local function worldName()
	local bOk, s = pcall(function() return api.world.GetCurrent() end)
	return bOk and tostring(s) or "?"
end

local function placeLabel()
	local tModes = {}
	for sMode in pairs(S.tModesSeen) do
		tModes[#tModes + 1] = sMode
	end
	table.sort(tModes)
	S.tModesSeen = {}
	local sLabel = worldName() .. ": " .. (#tModes > 0 and table.concat(tModes, "+") or "no mode")
	if #sLabel > 70 then
		sLabel = string.sub(sLabel, 1, 70) .. "~"
	end
	return sLabel
end

local function reportProgress()
	local tCurrent = S.tPlaces[S.sLastPlace]
	if tCurrent ~= nil and tCurrent.nSecs > 0 then
		report("X8", "tick " .. S.sLastPlace, "ok", string.format(
			"%d ticks in %.1f s = %.0f/s; ModeHelper.Advance %d (%.2f per tick); mean frame %.1f ms",
			tCurrent.nTicks, tCurrent.nSecs, tCurrent.nTicks / tCurrent.nSecs, tCurrent.nModeAdvances,
			tCurrent.nTicks > 0 and tCurrent.nModeAdvances / tCurrent.nTicks or 0,
			tCurrent.nTicks > 0 and 1000 * tCurrent.nSecs / tCurrent.nTicks or 0))
	end
	for _, t in ipairs(S.tTicks) do
		report("X9", "tick " .. t.sMod, t.bOff and "fail" or "ok", t.nCalls .. " calls; slowest " .. string.format("%.2f", t.nMaxMs)
			.. " ms; " .. t.nErrors .. " errors" .. (t.bOff and " (switched off)" or ""))
	end
	if S.nHookA > 0 or S.bLate then
		report("X8", "HeatMapManager hook from before the park's first frame", S.nHookA > 0 and "ok" or "fail",
			"ran " .. S.nHookA .. " times")
	end
	if S.bLate then
		report("X8", "raw re-wrap after the first frame", S.nRawB1 == 0 and "ok" or "fail",
			"ran " .. S.nRawB1 .. " times (spec 2.40 expects 0: the park cached the function it had)")
		report("X8", "BEAST hook added after the first frame", S.nHookB2 > 0 and "ok" or "fail",
			"ran " .. S.nHookB2 .. " times (expected > 0: the dispatcher was already cached)")
	end
end

local function applyLatePatches()
	S.bLate = true
	local HeatMapManager = loadedModule("managers.heatmapmanager")
	if type(HeatMapManager) ~= "table" or type(HeatMapManager.Advance) ~= "function" then
		report("X8", "late patches", "fail", "HeatMapManager not loaded")
		return
	end
	local fnCurrent = HeatMapManager.Advance
	HeatMapManager.Advance = function(...)
		S.nRawB1 = S.nRawB1 + 1
		return fnCurrent(...)
	end
	addHook(PACK, { module = "Managers.HeatMapManager", func = "Advance", order = -100,
		before = function() S.nHookB2 = S.nHookB2 + 1 end })
	report("X8", "late patches", "info", "applied after " .. S.nHookA .. " park frames")
end

local function beastTick(nDeltaTime)
	local nNow = now()
	local sPlace = placeLabel()
	local P = S.tPlaces[sPlace]
	if P == nil then
		if S.nPlaces >= MAX_PLACES then
			sPlace = "other places"
			P = S.tPlaces[sPlace]
		end
		if P == nil then
			P = { nTicks = 0, nSecs = 0, nModeAdvances = 0 }
			S.tPlaces[sPlace] = P
			S.nPlaces = S.nPlaces + 1
		end
	end
	P.nTicks = P.nTicks + 1
	P.nModeAdvances = P.nModeAdvances + S.nModeAdvances
	S.nModeAdvances = 0
	if S.sLastPlace == sPlace and S.nLastNow ~= nil and nNow >= S.nLastNow then
		P.nSecs = P.nSecs + (nNow - S.nLastNow)
	elseif S.sLastPlace ~= nil and S.sLastPlace ~= sPlace then
		pcall(reportProgress)   -- the place we just left
	end
	S.sLastPlace = sPlace
	S.nLastNow = nNow
	for _, t in ipairs(S.tTicks) do
		if not t.bOff then
			local tStart = perfNow()
			local bOk, sErr = pcall(t.fn, nDeltaTime, sPlace)
			local nMs = perfMs(tStart)
			t.nCalls = t.nCalls + 1
			if nMs > t.nMaxMs then
				t.nMaxMs = nMs
			end
			if not bOk then
				t.nErrors = t.nErrors + 1
				if t.nErrors >= MAX_ERRORS then
					t.bOff = true
				end
				report("X9", "tick error " .. t.sMod, "fail", tostring(sErr))
			end
		end
	end
	if not S.bLate and S.nHookA >= LATE_AFTER then
		pcall(applyLatePatches)
	end
	if nNow - S.nLastReport >= REPORT_EVERY then
		S.nLastReport = nNow
		pcall(reportProgress)
	end
end

-----------------------------------------------------------------------
-- Registration (X7, S2) collecting AddBEASTMod and AddBEASTHooks
-----------------------------------------------------------------------
local BEASTEntry = {
	Setup = function(...)
		local nArgs = select("#", ...)
		local bOk, sErr = pcall(function()
			local Main = global.require("Database.Main")
			Main.CallOnContent("AddBEASTMod", function(tMod)
				if type(tMod) == "table" then
					S.tMods[#S.tMods + 1] = tostring(tMod.name)
				end
			end)
			-- hooks and ticks, named by the mod each AddBEASTHooks call belongs to
			Main.CallOnContent("AddBEASTHooks", function(sMod, tSpec)
				if type(tSpec) == "table" and type(tSpec.tick) == "function" then
					addTick(sMod, tSpec.tick)
				else
					addHook(sMod, tSpec)
				end
			end)
		end)
		local nHooks = 0
		for _, target in pairs(S.tTargets) do
			nHooks = nHooks + #target.tList
		end
		report("X7", "registration", bOk and "ok" or "fail", bOk and (#S.tMods .. " mods: " .. table.concat(S.tMods, ", ")
			.. "; " .. nHooks .. " hooks, " .. #S.tTicks .. " ticks (Setup got " .. nArgs .. " arguments)") or tostring(sErr))
	end,
}

-----------------------------------------------------------------------
-- Boot (once)
-----------------------------------------------------------------------
if S.bBooted then
	report("BEAST", "file runs", "info", "database file ran " .. S.nRuns .. " times; boot kept from the first run")
else
	S.bBooted = true
	local bBootOk, sBootErr = pcall(function()
		-- the patch points (4.10)
		local fnRequire = global.require
		global.require = function(sName, ...)
			local tModule = fnRequire(sName, ...)
			if type(sName) == "string" then
				pcall(installFor, string.lower(sName), tModule, "require")
			end
			return tModule
		end
		local fnTryRequire = global.tryrequire
		if type(fnTryRequire) == "function" then
			global.tryrequire = function(sName, ...)
				local tModule = fnTryRequire(sName, ...)
				if type(sName) == "string" then
					pcall(installFor, string.lower(sName), tModule, "tryrequire")
				end
				return tModule
			end
		end
		local Environment = loadedModule("environment.environment")
		if type(Environment) == "table" and type(Environment._LoadManagerModule) == "function" then
			local fnLoad = Environment._LoadManagerModule
			Environment._LoadManagerModule = function(oEnv, sName, ...)
				local tModule = fnLoad(oEnv, sName, ...)
				if type(sName) == "string" then
					pcall(installFor, string.lower(sName), tModule, "manager load")
				end
				return tModule
			end
		else
			report("hooks", "patch point Environment._LoadManagerModule", "fail", "Environment not loaded at boot")
		end
		-- BEAST's own hooks: X8 (a) modes seen per tick, X8 (b) the park hook
		addHook(PACK, { module = "GameHelpers.ModeHelper", func = "Advance", order = -100,
			before = function(oHelper)
				S.nModeAdvances = S.nModeAdvances + 1
				if type(oHelper) == "table" and oHelper.currentModeName ~= nil then
					S.tModesSeen[tostring(oHelper.currentModeName)] = true
				end
			end })
		addHook(PACK, { module = "Managers.HeatMapManager", func = "Advance", order = -100,
			before = function() S.nHookA = S.nHookA + 1 end })
		-- the tick (4.11): Game.GameScript is loaded before mods start (2.45)
		local GameScript = loadedModule("game.gamescript")
		if type(GameScript) == "table" and type(GameScript.OnAdvance) == "function" then
			local fnOnAdvance = GameScript.OnAdvance
			GameScript.OnAdvance = function(oGame, nDeltaTime, ...)
				pcall(beastTick, nDeltaTime)
				return fnOnAdvance(oGame, nDeltaTime, ...)
			end
			report("X8", "tick hook", "ok", "GameScript.OnAdvance patched")
		else
			report("X8", "tick hook", "fail", "Game.GameScript not loaded at boot")
		end
	end)
	report("BEAST", "boot", bBootOk and "ok" or "fail", bBootOk and "S3 test build loaded" or tostring(sBootErr))
end

-- The game runs this on its startup coroutine, in pack order (spec 2.35).
Pack.AddContentToCall = function(tContentToCall)
	table.insert(tContentToCall, BEASTEntry)
end
