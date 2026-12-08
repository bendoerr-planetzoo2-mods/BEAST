-----------------------------------------------------------------------
--  BEAST.Dispatcher: BEAST's hooks on game functions (spec 4.10, 4.10a;
--  phase 1 plan 3.2). Ported from S3's dispatcher (X8, X9) and the lab's
--  repatch rules (lab 0.3.3).
--
--  - Each hooked function gets one dispatcher. It runs the hooks' before
--    code, then the around chain with the game's original innermost, then
--    their after code (phase 2 plan 3.11, step 1). Each hook runs in its
--    own pcall. With no around hook the original runs outside any pcall,
--    so the game's own errors reach the caller exactly as without BEAST
--    (4.10a).
--  - around(fnNext, ...) wraps the call: lower order outside. fnNext runs
--    the next around or the original and returns its results. The
--    original runs at most once a call. An around that throws before
--    fnNext: BEAST calls fnNext itself; after: the caller gets fnNext's
--    results, as though that around were absent; either way it counts
--    against the mod. The original's own error passes through unchanged:
--    BEAST records it, re-raises it with error(e, 0) and counts it against
--    no mod, also when a mod caught it and rethrew it with a plain
--    error(e), which prefixes a string with a position; a different error
--    an around raises instead is the mod's.
--  - A hook that throws 3 times is switched off and logged. A mod that is
--    skipped, or every mod when the fail-safe switches them off, has its
--    hooks switched off too.
--  - Hooks run in a stated order: order (lower first), then mod name;
--    never registration order (the engine's pack order, 2.35).
--  - BEAST also re-checks after each environment manager load and around
--    ModeHelper.SetModes (4.10), through its own hooks (InstallRoutes).
--  - A mod's hook on a module that is already loaded is logged as a
--    warning: callers that cached the function before may never reach it
--    (2.40). Its call count shows whether it runs.
--  - After every require and tryrequire, BEAST checks each hooked module
--    and puts its dispatcher back where it is missing (2.57): the table
--    is new; the function is back to the original; or the module's file
--    ran again into the same table (its other functions are new too).
--    A function another mod wrapped over (only it changed) is logged
--    once and never wrapped again (4.10).
--  - Mods hook through AddBEASTHooks, collected by BEAST.Core in Setup.
--  State lives in BEASTState.tDispatch (2.46).
-----------------------------------------------------------------------
local global       = _G
local pcall        = global.pcall
local type         = global.type
local tostring     = global.tostring
local tonumber     = global.tonumber
local pairs        = global.pairs
local next         = global.next
local ipairs       = global.ipairs
local error        = global.error
local rawequal     = global.rawequal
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
-- functions hooks wait for, told as an error only if still missing WAIT_FRAMES
-- game frames on (S24 10.8 j); nFrames counts CheckWaits' calls, one a game frame
if type(S.tDispatch.tWaits) ~= "table" then
	S.tDispatch.tWaits, S.tDispatch.nFrames = {}, 0
end
local D = S.tDispatch

-- the profiler's flag (BEAST.Profile, phase 2 step 8): off, a call costs
-- this one check and no timer read (3.8)
if type(S.tProfile) ~= "table" then
	S.tProfile = { bOn = false }
end
local P = S.tProfile
local Prof = nil
local function prof()
	if Prof == nil then
		local bOk, t = pcall(global.require, "BEAST.Profile")
		Prof = (bOk and type(t) == "table") and t or false
	end
	return Prof or nil
end
local function profBegin()
	local Pr = prof()
	if Pr then
		return Pr.Begin()
	end
	return nil
end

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
		target.tActive = nil
		log("error", h.sMod .. "'s hook on " .. target.sName .. " switched off after " .. h.nErrors
			.. " errors (" .. sWhen .. "); last: " .. h.sLastError)
	end
end

local function runHooks(target, sWhen, ...)
	for _, h in ipairs(target.tList) do
		local fn = h[sWhen]
		if fn ~= nil and not h.bOff then
			h.nCalls = h.nCalls + 1
			local tStart, nAt = nil, nil
			if P.bOn then
				tStart, nAt = profBegin()
			end
			local bOk, sErr = pcall(fn, ...)
			if tStart ~= nil then
				prof().End(tStart, nAt, h.sMod, target.sName .. " " .. sWhen)
			end
			if not bOk then
				fault(target, h, sWhen, sErr)
			end
		end
	end
end

-- the around hooks still on, outermost first (tList is sorted), or nil.
-- Kept on the target and built again only when a hook is added or goes
-- off (target.tActive = nil), not on every call (Kitten on #21; step 8)
local function activeArounds(target)
	if target.tActive ~= nil then
		return target.tActive or nil
	end
	local t = nil
	for _, h in ipairs(target.tList) do
		if h.around ~= nil and not h.bOff then
			t = t or {}
			t[#t + 1] = h
		end
	end
	target.tActive = t or false
	return t
end

-- e is the original's error coming back up: the same value, or (a string)
-- the same text after a position prefix, as a mod's plain error(e) adds
-- when it catches the original's error and rethrows it (Kitten on #21)
local function isOriginalError(e, origErr)
	if rawequal(e, origErr) then
		return true
	end
	if type(e) == "string" and type(origErr) == "string" and #e > #origErr then
		return string.sub(e, -#origErr) == origErr
	end
	return false
end

-- the around chain for one call (phase 2 plan 3.11, step 1). Returns the
-- call's results packed, or raises the original's own error unchanged
local function runAround(target, fnOriginal, tArounds, ...)
	local call = { bOrigCalled = false, bOrigFailed = false }
	-- the original, at most once a call; its error is recorded, so it can be
	-- told from a mod's when it comes back up through a mod's pcall
	local function original(...)
		if call.bOrigCalled then
			if call.bOrigFailed then
				error(call.origErr, 0)
			end
			return table.unpack(call.tOrig, 1, call.tOrig.n)
		end
		call.bOrigCalled = true
		local tR = table.pack(pcall(fnOriginal, ...))
		if not tR[1] then
			call.bOrigFailed, call.origErr = true, tR[2]
			error(tR[2], 0)
		end
		call.tOrig = table.pack(table.unpack(tR, 2, tR.n))
		return table.unpack(tR, 2, tR.n)
	end
	local step
	step = function(i, ...)
		local h = tArounds[i]
		if h == nil then
			return original(...)
		end
		local bNext, tNext = false, nil
		local nGame = 0   -- profiling: the game code fnNext ran (BEAST.Profile.Skip)
		local function fnNext(...)
			if bNext then
				if tNext == nil then
					error(call.origErr, 0)
				end
				return table.unpack(tNext, 1, tNext.n)
			end
			bNext = true
			-- profiling: what fnNext runs (the next arounds, the game's
			-- original) is taken off this around's time (BEAST.Profile.Skip)
			local tIn, nIn = nil, nil
			if P.bOn then
				tIn, nIn = profBegin()
			end
			if tIn == nil then
				tNext = table.pack(step(i + 1, ...))
			else
				local tS = table.pack(pcall(step, i + 1, ...))
				nGame = nGame + prof().Skip(tIn, nIn)
				if not tS[1] then
					error(tS[2], 0)
				end
				tNext = table.pack(table.unpack(tS, 2, tS.n))
			end
			return table.unpack(tNext, 1, tNext.n)
		end
		h.nCalls = h.nCalls + 1
		local tStart, nAt = nil, nil
		if P.bOn then
			tStart, nAt = profBegin()
		end
		local tR = table.pack(pcall(h.around, fnNext, ...))
		if tStart ~= nil then
			prof().End(tStart, nAt, h.sMod, target.sName .. " around", nGame)
		end
		if tR[1] then
			return table.unpack(tR, 2, tR.n)
		end
		local e = tR[2]
		if call.bOrigFailed and isOriginalError(e, call.origErr) then
			-- the original's own error, passing through: not the mod's. The
			-- caller gets the original's value, without any prefix a rethrow added
			error(call.origErr, 0)
		end
		fault(target, h, "around", e)
		if not bNext then
			-- it threw before fnNext: BEAST calls it once itself
			return step(i + 1, ...)
		end
		if tNext == nil then
			-- fnNext raised the original's error and the mod raised another
			-- instead: the caller gets the original's, as without this around
			error(call.origErr, 0)
		end
		-- it threw after fnNext: the caller gets fnNext's results
		return table.unpack(tNext, 1, tNext.n)
	end
	return table.pack(step(1, ...))
end

-- one per (table, function): it keeps the original it wrapped, so a
-- module's new table gets a dispatcher of its own
local function makeDispatcher(target, fnOriginal)
	return function(...)
		if target.nBefore > 0 then
			pcall(runHooks, target, "before", ...)
		end
		local tArounds = target.nAround > 0 and activeArounds(target) or nil
		local tResult
		if tArounds ~= nil then
			tResult = runAround(target, fnOriginal, tArounds, ...)
		else
			-- no around: the original outside any pcall (4.10a)
			tResult = table.pack(fnOriginal(...))
		end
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
				-- often it appears in the same frame (a manager's module loads before its functions are set,
				-- every park load in S24): an info line now, an error only if it is still missing later
				rec = { sState = "absent", sName = target.sName, sRoute = sRoute, nAbsentAt = D.nFrames, tMod = tMod, sFunc = sFunc }
				tTab.tFn[sFunc] = rec
				D.tWaits[rec] = true
				log("info", target.sName .. " is a " .. type(fnNow) .. ", not a function (" .. sRoute .. "); hooks wait for it")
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

-- once a game frame (BEAST.World): a function hooks still wait for WAIT_FRAMES
-- frames after it was first missing is told as an error, once. Whether it is
-- still missing is asked of the module's current table, not of the record: the
-- dispatcher replaces a record when the module gets a new table, or when the
-- function arrives and is declined (Lilith, Kitten, Old Man on #58).
-- The clock is World's frame(), BEAST's hook on GameScript.OnAdvance: a missing
-- OnAdvance never ages, so it gets only the info line. The update check still
-- lists it (beast.pages.lua) (Lilith on #58)
local WAIT_FRAMES = 60
Dispatcher.CheckWaits = function()
	D.nFrames = D.nFrames + 1
	if next(D.tWaits) == nil then
		return
	end
	for rec in pairs(D.tWaits) do
		local tModule = loadedModule(rec.tMod)
		if rec.sState ~= "absent" or (type(tModule) == "table" and type(tModule[rec.sFunc]) == "function") then
			D.tWaits[rec] = nil
		elseif D.nFrames - rec.nAbsentAt >= WAIT_FRAMES then
			D.tWaits[rec] = nil
			log("error", rec.sName .. " is still not a function " .. WAIT_FRAMES .. " frames on (" .. rec.sRoute .. "); hooks wait for it")
		end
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

local function fnOrNil(v)
	return v == nil or type(v) == "function"
end

-- tSpec: { module = "UI2.ViewWrapper", func = "Load", before = fn, after = fn, around = fn(fnNext, ...), order = n,
--          wrapOnly = fn(fnNow) -> bool, wrapOnlyWhy = "text" }
-- wrapOnly (set by the target's first hook): the function is wrapped
-- only while it returns true, checked again on every sweep
-- Returns true, or false and the reason. Never raises.
Dispatcher.Hook = function(sMod, tSpec)
	if type(sMod) ~= "string" or type(tSpec) ~= "table" or type(tSpec.module) ~= "string" or type(tSpec.func) ~= "string"
		or not fnOrNil(tSpec.before) or not fnOrNil(tSpec.after) or not fnOrNil(tSpec.around)
		or (tSpec.before == nil and tSpec.after == nil and tSpec.around == nil) or not fnOrNil(tSpec.wrapOnly) then
		local sWhy = "a hook needs a mod name, module, func, and a before, after or around function"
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
		target = { sFunc = tSpec.func, sName = tSpec.module .. "." .. tSpec.func, tList = {}, nBefore = 0, nAfter = 0, nAround = 0,
			nInstalls = 0, tOriginals = {}, fnWrapOnly = tSpec.wrapOnly, sWrapOnly = tostring(tSpec.wrapOnlyWhy or "its wrapOnly test said no") }
		tMod.tTargets[tSpec.func] = target
	end
	D.nSeq = D.nSeq + 1
	target.tList[#target.tList + 1] = {
		sMod = sMod, nOrder = tonumber(tSpec.order) or 0, nSeq = D.nSeq,
		before = tSpec.before, after = tSpec.after, around = tSpec.around, nCalls = 0, nErrors = 0, bOff = false,
	}
	if tSpec.before ~= nil then
		target.nBefore = target.nBefore + 1
	end
	if tSpec.after ~= nil then
		target.nAfter = target.nAfter + 1
	end
	if tSpec.around ~= nil then
		target.nAround = target.nAround + 1
	end
	sortHooks(target.tList)
	target.tActive = nil
	local tLoaded = loadedModule(tMod)
	if sMod ~= "BEAST" and tLoaded ~= nil then
		-- 2.40: an environment that already ran may hold the function from before
		log("warn", sMod .. "'s hook on " .. target.sName .. ": the module was already loaded, so callers that cached the function"
			.. " before now may never reach it (2.40); its call count in BEAST Debug shows whether it runs")
	end
	ensure(tMod, tLoaded, "already loaded")
	return true
end

-- switches a mod's hooks off for the run (the mod was skipped, or the
-- fail-safe switched the mods off). Returns how many
local function switchOff(fnWhich, sWhy)
	local n = 0
	for _, tMod in pairs(D.tModules) do
		for _, target in pairs(tMod.tTargets) do
			for _, h in ipairs(target.tList) do
				if fnWhich(h.sMod) and not h.bOff then
					h.bOff, h.sLastError = true, tostring(sWhy)
					target.tActive = nil
					n = n + 1
				end
			end
		end
	end
	return n
end

Dispatcher.SwitchOffMod = function(sMod, sWhy)
	local n = switchOff(function(s) return s == sMod end, sWhy)
	if n > 0 then
		log("warn", sMod .. "'s hooks switched off (" .. n .. "): " .. tostring(sWhy))
	end
	return n
end

-- every mod's hooks, never BEAST's own
Dispatcher.SwitchOffMods = function(sWhy)
	local n = switchOff(function(s) return s ~= "BEAST" end, sWhy)
	if n > 0 then
		log("warn", "every mod's hooks switched off (" .. n .. "): " .. tostring(sWhy))
	end
	return n
end

-- 4.10: re-check every hooked module after each environment manager load
-- and around ModeHelper.SetModes (the lab's routes, lab 0.3.x), through
-- BEAST's own hooks, which the same rules keep in place
Dispatcher.InstallRoutes = function()
	if D.bRoutes then
		return
	end
	D.bRoutes = true
	Dispatcher.Hook("BEAST", { module = "Environment.Environment", func = "_LoadManagerModule", order = -1000,
		after = function() ensureAll("manager load") end })
	Dispatcher.Hook("BEAST", { module = "GameHelpers.ModeHelper", func = "SetModes", order = -1000,
		before = function() ensureAll("before SetModes") end,
		after = function() ensureAll("after SetModes") end })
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

-- true when sMod has a hook on sModule.sFunc that isn't switched off (the
-- park guard: a switched-off hook of BEAST's counts as missing; Lilith on #54)
Dispatcher.HookOn = function(sMod, sModule, sFunc)
	local tMod = D.tModules[string.lower(tostring(sModule))]
	local target = tMod and tMod.tTargets[sFunc]
	if target == nil then
		return false
	end
	for _, h in ipairs(target.tList) do
		if h.sMod == sMod and not h.bOff then
			return true
		end
	end
	return false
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

-- what BEAST hooked: { sName, nInstalls, tHooks = { { sMod, sForms, nCalls, nErrors, bOff, sLastError } } }
Dispatcher.Status = function()
	local t = {}
	for _, tMod in pairs(D.tModules) do
		for _, target in pairs(tMod.tTargets) do
			local tHooks = {}
			for _, h in ipairs(target.tList) do
				local tForms = {}
				for _, s in ipairs({ "before", "around", "after" }) do
					if h[s] ~= nil then
						tForms[#tForms + 1] = s
					end
				end
				tHooks[#tHooks + 1] = { sMod = h.sMod, sForms = table.concat(tForms, "+"), nCalls = h.nCalls, nErrors = h.nErrors,
					bOff = h.bOff, sLastError = h.sLastError }
			end
			t[#t + 1] = { sName = target.sName, nInstalls = target.nInstalls, tHooks = tHooks }
		end
	end
	table.sort(t, function(a, b) return a.sName < b.sName end)
	return t
end
