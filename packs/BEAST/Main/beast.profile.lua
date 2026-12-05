-----------------------------------------------------------------------
--  BEAST.Profile: BEAST's profiler (spec 4.8; phase 2 plan step 8, 3.8).
--
--  Times each mod's hook and tick code per game frame; BEAST Debug shows
--  the slowest and the totals, and turns it on and off. Off by default.
--  Off, it costs a caller one flag check (P.bOn) and no timer read.
--
--  - Who times what: the dispatcher each before and after hook, and each
--    around's own code; the tick runner each tick (BEAST.Tick). Each is a
--    region: Begin() before the mod's code, End() after. Begin gives two
--    values, not a table, so the profiler makes no garbage of its own
--    for the collector to drop into some mod's time (Kitten on #36).
--  - Self time, not total: a region's time less every region that ran
--    inside it. A running count (P.nInner) does it: each region adds its
--    total when it ends, and an enclosing region takes off what was added
--    while it ran. So BEAST's own OnAdvance hook that runs the ticks shows
--    BEAST's work, not the ticks'; a mod's hook that calls a function
--    another mod hooked shows its own code; and an around's time leaves
--    out what fnNext ran (the next arounds and the game's original, which
--    is no mod's: Skip()). The count is only ever read as a difference,
--    so it is never reset: On and Reset leave it, and a region open at
--    that moment stays right (Kitten on #36).
--  - Per game frame: totals over the window (since On or Reset) divided by
--    the game frames in it (BEAST.FailSafe.Frames). Page work per game
--    frame comes from the pages' own timing reports (BEAST.Swap, C14).
--  - Times come from the game's performance timer, as the ticks' budgets
--    (3.3); with no timer, nothing is timed.
--  State lives in BEASTState.tProfile (2.46); the dispatcher and the tick
--  runner read P.bOn from it directly.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local pairs    = global.pairs
local ipairs   = global.ipairs
local math     = global.math
local string   = global.string
local table    = global.table

local Profile = module(...)

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tProfile) ~= "table" then
	S.tProfile = { bOn = false }
end
local P = S.tProfile
P.tRows = P.tRows or {}
P.nInner = P.nInner or 0

local Log = nil
local function log(sLevel, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or false
	end
	if Log then
		pcall(Log.Append, sLevel, "BEAST", sText)
	end
end

local tModules = {}
local function need(sName)
	local t = tModules[sName]
	if t ~= nil then
		return t or nil
	end
	local bOk, tLoaded = pcall(global.require, sName)
	tModules[sName] = (bOk and type(tLoaded) == "table") and tLoaded or false
	return tModules[sName] or nil
end

local function frames()
	local FailSafe = need("BEAST.FailSafe")
	return FailSafe ~= nil and FailSafe.Frames() or 0
end

local function now()
	local bOk, t = pcall(function() return api.time.GetPerformanceTimer() end)
	return (bOk and t ~= nil) and t or nil
end

local function ms(tStart)
	if tStart == nil then
		return 0
	end
	local bOk, n = pcall(function()
		return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), tStart))
	end)
	return (bOk and type(n) == "number" and n > 0) and n or 0
end

-----------------------------------------------------------------------
-- Regions (the dispatcher and the tick runner)
-----------------------------------------------------------------------

-- before a mod's code: the start time and the running count, or nil when
-- the profiler is off (or has no timer)
Profile.Begin = function()
	if not P.bOn then
		return nil
	end
	local t = now()
	if t == nil then
		return nil
	end
	return t, P.nInner
end

-- after it: its self time goes to (sMod, sWhat). tStart, nAt: Begin's two values
Profile.End = function(tStart, nAt, sMod, sWhat)
	if tStart == nil then
		return
	end
	local nTotal = ms(tStart)
	local nSelf = nTotal - (P.nInner - nAt)
	if nSelf < 0 then
		nSelf = 0
	end
	P.nInner = nAt + nTotal
	if not P.bOn then
		return
	end
	local sKey = sMod .. "\t" .. sWhat
	local r = P.tRows[sKey]
	if r == nil then
		r = { sMod = sMod, sWhat = sWhat, nCalls = 0, nMs = 0, nMaxMs = 0 }
		P.tRows[sKey] = r
	end
	r.nCalls = r.nCalls + 1
	r.nMs = r.nMs + nSelf
	if nSelf > r.nMaxMs then
		r.nMaxMs = nSelf
	end
end

-- after code that is no mod's (the game's original inside an around): its
-- time is taken off the region around it, and counted for no one
Profile.Skip = function(tStart, nAt)
	if tStart == nil then
		return
	end
	P.nInner = nAt + ms(tStart)
end

-----------------------------------------------------------------------
-- On, off, the report (BEAST Debug)
-----------------------------------------------------------------------
Profile.On = function()
	if P.bOn then
		return
	end
	P.bOn = true
	P.tRows = {}
	P.nStartFrame = frames()
	log("info", "profiler on")
end

Profile.Off = function()
	if not P.bOn then
		return
	end
	P.bOn = false
	P.nStopFrame = frames()
	log("info", "profiler off after " .. tostring(P.nStopFrame - (P.nStartFrame or P.nStopFrame)) .. " game frames")
end

Profile.Reset = function()
	P.tRows = {}
	P.nStartFrame = frames()
	P.nStopFrame = nil
end

Profile.IsOn = function()
	return P.bOn == true
end

-- { bOn, nFrames, tRows = { { sMod, sWhat, nCalls, nMs, nMaxMs, nPerFrame } }, slowest first,
--   nMods, nBEAST (ms a game frame, mods' code and BEAST's own), tPages = { hub = ms, park = ms } }
Profile.Report = function()
	local nEnd = P.bOn and frames() or (P.nStopFrame or frames())
	local nFrames = math.max(0, nEnd - (P.nStartFrame or nEnd))
	local tRows = {}
	local nMods, nBEAST = 0, 0
	for _, r in pairs(P.tRows) do
		local nPer = nFrames > 0 and r.nMs / nFrames or 0
		tRows[#tRows + 1] = { sMod = r.sMod, sWhat = r.sWhat, nCalls = r.nCalls, nMs = r.nMs, nMaxMs = r.nMaxMs, nPerFrame = nPer }
		if r.sMod == "BEAST" then
			nBEAST = nBEAST + nPer
		else
			nMods = nMods + nPer
		end
	end
	table.sort(tRows, function(a, b)
		if a.nMs ~= b.nMs then
			return a.nMs > b.nMs
		end
		return a.sMod .. a.sWhat < b.sMod .. b.sWhat
	end)
	local tPages = {}
	local Swap = need("BEAST.Swap")
	local bOk, W = pcall(function() return Swap and Swap.State() end)
	if bOk and type(W) == "table" and type(W.tTiming) == "table" then
		for _, sWhere in ipairs({ "hub", "park" }) do
			local t = W.tTiming[sWhere]
			if type(t) == "table" and t.nPerFrame ~= nil then
				tPages[sWhere] = t.nPerFrame
			end
		end
	end
	return { bOn = P.bOn == true, nFrames = nFrames, tRows = tRows, nMods = nMods, nBEAST = nBEAST, tPages = tPages }
end

-- the report as lines (BEAST Debug's Copy, and its panel)
Profile.Lines = function(nMax)
	local t = Profile.Report()
	local tLines = { string.format("profiler %s: %d game frames; mods %.3f ms a game frame, BEAST %.3f ms", t.bOn and "on" or "off",
		t.nFrames, t.nMods, t.nBEAST) }
	for _, sWhere in ipairs({ "hub", "park" }) do
		if t.tPages[sWhere] ~= nil then
			tLines[#tLines + 1] = string.format("page work on the %s page: %.3f ms a game frame (its last timing report)", sWhere, t.tPages[sWhere])
		end
	end
	for i, r in ipairs(t.tRows) do
		if nMax ~= nil and i > nMax then
			tLines[#tLines + 1] = (#t.tRows - nMax) .. " more"
			break
		end
		tLines[#tLines + 1] = string.format("%s %s: %.4f ms a game frame, %d calls, %.3f ms in all, slowest %.3f ms",
			r.sMod, r.sWhat, r.nPerFrame, r.nCalls, r.nMs, r.nMaxMs)
	end
	return tLines
end

Profile.State = function()
	return P
end
