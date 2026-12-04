-----------------------------------------------------------------------
--  BEAST.Dispatcher: BEAST's hooks on game functions (spec 4.10, 4.10a;
--  phase 1 plan 3.2). Ported from S3's dispatcher (X8, X9) and the lab's
--  repatch rules (lab 0.3.3).
--
--  - Each hooked function gets one dispatcher. It runs the hooks' before
--    code, the game's original, then their after code. Each hook runs in
--    its own pcall; the original runs outside any pcall, so the game's
--    own errors reach the caller exactly as without BEAST (4.10a).
--  - A hook that throws 3 times is switched off and logged.
--  - Hooks run in a stated order: order (lower first), then mod name;
--    never registration order (the engine's pack order, 2.35).
--  - After every require and tryrequire, BEAST checks each hooked module
--    and puts its dispatcher back where it is missing (2.57): the table
--    is new; the function is back to the original; or the module's file
--    ran again into the same table (its other functions are new too).
--    A function another mod wrapped over (only it changed) is logged
--    once and never wrapped again (4.10).
--  - Closed to mods until phase 2 (no AddBEASTHooks yet).
--  State lives in BEASTState.tDispatch (2.46).
-----------------------------------------------------------------------
local global       = _G
local pcall        = global.pcall
local type         = global.type
local tostring     = global.tostring
local tonumber     = global.tonumber
local pairs        = global.pairs
local ipairs       = global.ipairs
local setmetatable = global.setmetatable
local string       = global.string
local table        = global.table

local Dispatcher = module(...)

local MAX_ERRORS = 3
local SNAP_MAX   = 8

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tDispatch) ~= "table" then
	S.tDispatch = { tModules = {}, nSeq = 0, bRequireHooked = false }
end
local D = S.tDispatch

Dispatcher.MAX_ERRORS = MAX_ERRORS

local Log = nil
local function log(sLevel, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or nil
	end
	if Log ~= nil then
		pcall(Log.Append, sLevel, "dispatcher", sText)
	end
end

-----------------------------------------------------------------------
-- Running the hooks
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
		log("error", h.sMod .. "'s hook on " .. target.sName .. " switched off after " .. h.nErrors
			.. " errors (" .. sWhen .. "); last: " .. h.sLastError)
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

-- one per (table, function): it keeps the original it wrapped, so a
-- module's new table gets a dispatcher of its own
local function makeDispatcher(target, fnOriginal)
	return function(...)
		if target.nBefore > 0 then
			pcall(runHooks, target, "before", ...)
		end
		local tResult = table.pack(fnOriginal(...))
		if target.nAfter > 0 then
			pcall(runHooks, target, "after", ...)
		end
		return table.unpack(tResult, 1, tResult.n)
	end
end

-----------------------------------------------------------------------
-- Keeping the dispatchers in place
-----------------------------------------------------------------------
local function loadedModule(tMod)
	local tLoaded = global.package and global.package.loaded
	if type(tLoaded) ~= "table" then
		return nil
	end
	return tLoaded[tMod.sKey] or tLoaded[tMod.sName]
end

-- up to SNAP_MAX of the table's other functions: they tell a module file
-- that ran again (they are new too) from another mod's wrapper (they aren't)
local function snapshot(tModule, tMod)
	local tSnap, n = {}, 0
	for k, v in pairs(tModule) do
		if type(v) == "function" and tMod.tTargets[k] == nil then
			tSnap[k] = v
			n = n + 1
			if n >= SNAP_MAX then
				break
			end
		end
	end
	return tSnap
end

local function othersChanged(tModule, tSnap)
	for k, v in pairs(tSnap or {}) do
		if tModule[k] ~= v then
			return true
		end
	end
	return false
end

local function wrap(tModule, target, rec, fnNow)
	local fnOurs = makeDispatcher(target, fnNow)
	tModule[target.sFunc] = fnOurs
	rec.sState, rec.fnOriginal, rec.fnOurs = "ours", fnNow, fnOurs
	target.nInstalls = target.nInstalls + 1
	target.tOriginals[fnNow] = true
end

-- a target made with wrapOnly is wrapped only while wrapOnly(fn) is true
local function declined(target, fnNow)
	if target.fnWrapOnly == nil then
		return false
	end
	local bOk, bWrap = pcall(target.fnWrapOnly, fnNow)
	return not (bOk and bWrap)
end

local function ensure(tMod, tModule, sRoute)
	if type(tModule) ~= "table" then
		return
	end
	local tTab = tMod.tTables[tModule]
	local bNewTable = tTab == nil
	if bNewTable then
		tTab = { tFn = {} }
		tMod.tTables[tModule] = tTab
		tMod.nTables = tMod.nTables + 1
	end
	local bRerun = nil
	local nWrapped = 0
	for sFunc, target in pairs(tMod.tTargets) do
		local rec = tTab.tFn[sFunc]
		local fnNow = tModule[sFunc]
		if (rec == nil or rec.sState == "absent" or rec.sState == "declined") and type(fnNow) == "function" and declined(target, fnNow) then
			if rec == nil or rec.sState ~= "declined" or rec.fnSeen ~= fnNow then
				tTab.tFn[sFunc] = { sState = "declined", fnSeen = fnNow }
				log("info", target.sName .. ": not wrapped (" .. sRoute .. "): " .. target.sWrapOnly)
			end
		elseif rec == nil or rec.sState == "absent" or rec.sState == "declined" then
			if type(fnNow) == "function" then
				rec = rec or {}
				tTab.tFn[sFunc] = rec
				local bAppeared = rec.sState == "absent"
				wrap(tModule, target, rec, fnNow)
				nWrapped = nWrapped + 1
				if bNewTable and tMod.nTables > 1 then
					log("info", target.sName .. ": dispatcher on the module's new table (table #" .. tMod.nTables .. ", " .. sRoute .. ")")
				elseif bAppeared then
					log("info", target.sName .. ": dispatcher in place; the function appeared (" .. sRoute .. ")")
				else
					log("info", target.sName .. ": dispatcher in place (" .. sRoute .. "); " .. #target.tList .. " hooks")
				end
			elseif rec == nil then
				tTab.tFn[sFunc] = { sState = "absent" }
				log("error", target.sName .. " is a " .. type(fnNow) .. ", not a function (" .. sRoute .. "); hooks wait for it")
			end
		elseif rec.sState == "ours" and fnNow ~= rec.fnOurs then
			if fnNow == rec.fnOriginal then
				wrap(tModule, target, rec, fnNow)
				nWrapped = nWrapped + 1
				log("info", target.sName .. ": dispatcher put back; the original was back (" .. sRoute .. ")")
			else
				if bRerun == nil then
					bRerun = othersChanged(tModule, tTab.tSnap)
				end
				if bRerun and type(fnNow) == "function" then
					wrap(tModule, target, rec, fnNow)
					nWrapped = nWrapped + 1
					log("info", target.sName .. ": dispatcher put back; the module's file ran again into the same table (" .. sRoute .. ")")
				else
					rec.sState = "left"
					log("warn", target.sName .. " was wrapped over by another mod (" .. sRoute .. "): left alone, never wrapped again")
				end
			end
		end
	end
	if nWrapped > 0 then
		tTab.tSnap = snapshot(tModule, tMod)
	end
end

local function ensureAll(sRoute)
	for _, tMod in pairs(D.tModules) do
		ensure(tMod, loadedModule(tMod), sRoute)
	end
end

local function ensureName(sName, tModule, sRoute)
	if type(sName) ~= "string" then
		return
	end
	local tMod = D.tModules[string.lower(sName)]
	if tMod ~= nil then
		ensure(tMod, tModule, sRoute)
	end
end

-----------------------------------------------------------------------
-- API (internal to BEAST in phase 1)
-----------------------------------------------------------------------

-- tSpec: { module = "UI2.ViewWrapper", func = "Load", before = fn, after = fn, order = n,
--          wrapOnly = fn(fnNow) -> bool, wrapOnlyWhy = "text" }
-- wrapOnly (set by the target's first hook): the function is wrapped
-- only while it returns true, checked again on every sweep
-- Returns true, or false and the reason. Never raises.
Dispatcher.Hook = function(sMod, tSpec)
	if type(sMod) ~= "string" or type(tSpec) ~= "table" or type(tSpec.module) ~= "string" or type(tSpec.func) ~= "string"
		or (tSpec.before ~= nil and type(tSpec.before) ~= "function") or (tSpec.after ~= nil and type(tSpec.after) ~= "function")
		or (tSpec.before == nil and tSpec.after == nil) or (tSpec.wrapOnly ~= nil and type(tSpec.wrapOnly) ~= "function") then
		local sWhy = "a hook needs a mod name, module, func, and a before or after function"
		log("error", "hook refused from " .. tostring(sMod) .. ": " .. sWhy)
		return false, sWhy
	end
	local sKey = string.lower(tSpec.module)
	local tMod = D.tModules[sKey]
	if tMod == nil then
		tMod = { sKey = sKey, sName = tSpec.module, tTargets = {}, tTables = setmetatable({}, { __mode = "k" }), nTables = 0 }
		D.tModules[sKey] = tMod
	end
	local target = tMod.tTargets[tSpec.func]
	if target == nil then
		target = { sFunc = tSpec.func, sName = tSpec.module .. "." .. tSpec.func, tList = {}, nBefore = 0, nAfter = 0, nInstalls = 0,
			tOriginals = {}, fnWrapOnly = tSpec.wrapOnly, sWrapOnly = tostring(tSpec.wrapOnlyWhy or "its wrapOnly test said no") }
		tMod.tTargets[tSpec.func] = target
	end
	D.nSeq = D.nSeq + 1
	target.tList[#target.tList + 1] = {
		sMod = sMod, nOrder = tonumber(tSpec.order) or 0, nSeq = D.nSeq,
		before = tSpec.before, after = tSpec.after, nCalls = 0, nErrors = 0, bOff = false,
	}
	if tSpec.before ~= nil then
		target.nBefore = target.nBefore + 1
	end
	if tSpec.after ~= nil then
		target.nAfter = target.nAfter + 1
	end
	sortHooks(target.tList)
	ensure(tMod, loadedModule(tMod), "already loaded")
	return true
end

-- BEAST's wrappers on require and tryrequire, once per run of the game
Dispatcher.InstallRequireHook = function()
	if D.bRequireHooked then
		return
	end
	D.bRequireHooked = true
	local fnRequire = global.require
	if type(fnRequire) == "function" then
		global.require = function(sName, ...)
			local tResult = table.pack(fnRequire(sName, ...))
			pcall(ensureName, sName, tResult[1], "require")
			pcall(ensureAll, "after a require")
			return table.unpack(tResult, 1, tResult.n)
		end
	end
	local fnTryRequire = global.tryrequire
	if type(fnTryRequire) == "function" then
		global.tryrequire = function(sName, ...)
			local tResult = table.pack(fnTryRequire(sName, ...))
			pcall(ensureName, sName, tResult[1], "tryrequire")
			pcall(ensureAll, "after a tryrequire")
			return table.unpack(tResult, 1, tResult.n)
		end
	end
	log("info", "require" .. (type(fnTryRequire) == "function" and " and tryrequire" or "") .. " hooked")
end

-- true when fn is a game function BEAST wrapped at sModule.sFunc (on any of its tables)
-- fn is a function this target held when BEAST first wrapped it: the game's,
-- unless another mod wrapped the module's function before BEAST booted (then
-- that mod's wrapper; BEAST can't tell them apart)
Dispatcher.IsOriginal = function(sModule, sFunc, fn)
	local tMod = D.tModules[string.lower(tostring(sModule))]
	local target = tMod and tMod.tTargets[sFunc]
	return target ~= nil and fn ~= nil and target.tOriginals[fn] == true
end

-- true when BEAST's dispatcher is on the loaded module's function (or under
-- another mod's wrapper, which still calls it)
Dispatcher.InPlace = function(sModule, sFunc)
	local tMod = D.tModules[string.lower(tostring(sModule))]
	if tMod == nil then
		return false
	end
	local tModule = loadedModule(tMod)
	local tTab = type(tModule) == "table" and tMod.tTables[tModule] or nil
	local rec = tTab and tTab.tFn[sFunc] or nil
	return rec ~= nil and (rec.sState == "ours" or rec.sState == "left")
end

Dispatcher.EnsureAll = function(sRoute)
	pcall(ensureAll, sRoute or "asked")
end

-- what BEAST hooked: { sName, nInstalls, tHooks = { { sMod, nCalls, nErrors, bOff, sLastError } } }
Dispatcher.Status = function()
	local t = {}
	for _, tMod in pairs(D.tModules) do
		for _, target in pairs(tMod.tTargets) do
			local tHooks = {}
			for _, h in ipairs(target.tList) do
				tHooks[#tHooks + 1] = { sMod = h.sMod, nCalls = h.nCalls, nErrors = h.nErrors, bOff = h.bOff, sLastError = h.sLastError }
			end
			t[#t + 1] = { sName = target.sName, nInstalls = target.nInstalls, tHooks = tHooks }
		end
	end
	table.sort(t, function(a, b) return a.sName < b.sName end)
	return t
end
