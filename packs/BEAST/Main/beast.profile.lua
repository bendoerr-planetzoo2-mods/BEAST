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
--    out what fnNext ran: the next arounds (their own mods' time) and the
--    game's original (Skip() measures that game time). The game time stays
--    with the regions around the around: a mod's hook that calls a
--    function another mod wraps still pays for the game code it caused
--    (Old Man on #37). On and Reset leave the count alone, so a region open
--    at that moment stays right (Kitten on #36); it goes back to 0 only
--    when no region is open, so it stays small: the game's Lua numbers are
--    32-bit floats (2.73), and a large count would round short regions
--    away (Old Man on #37).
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
P.nOpen = P.nOpen or 0   -- regions open now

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

-- a top-level function, so a timed call builds no closure (Old Man on #37)
local function diffMs(tStart)
	return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), tStart))
end

-- ms since tStart, or nil when the timer read fails (then a region leaves the
-- count alone, so the regions inside it aren't counted twice: Lilith on #37)
local function ms(tStart)
	if tStart == nil then
		return 0
	end
	local bOk, n = pcall(diffMs, tStart)
	if not bOk or type(n) ~= "number" then
		return nil
	end
	return n > 0 and n or 0
end

-- a region closes; with none open, the count goes back to 0
local function close()
	P.nOpen = P.nOpen - 1
	if P.nOpen <= 0 then
		P.nOpen = 0
		P.nInner = 0
	end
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
	P.nOpen = P.nOpen + 1
	return t, P.nInner
end

-- after it: its self time goes to (sMod, sWhat). tStart, nAt: Begin's two values;
-- nGame (an around's): the game code its fnNext ran (Skip), left out of its self
-- time and left for the regions around it
Profile.End = function(tStart, nAt, sMod, sWhat, nGame)
	if tStart == nil then
		return
	end
	nGame = nGame or 0
	local nTotal = ms(tStart)
	if nTotal == nil then
		close()
		return
	end
	local nSelf = nTotal - (P.nInner - nAt) - nGame
	if nSelf < 0 then
		nSelf = 0
	end
	P.nInner = nAt + nTotal - nGame
	close()
	if not P.bOn then
		return
	end
	local sKey = sMod .. "\t" .. sWhat
	local r = P.tRows[sKey]
	if r == nil then
		r = { sMod = sMod, sWhat = sWhat, nCalls = 0, nMs = 0, nComp = 0, nMaxMs = 0 }
		P.tRows[sKey] = r
	end
	r.nCalls = r.nCalls + 1
	-- a compensated sum: in the game's 32-bit floats (2.73) a plain total of
	-- many tiny times stops growing once it is large (Lilith on #37)
	local y = nSelf - r.nComp
	local s = r.nMs + y
	r.nComp = (s - r.nMs) - y
	r.nMs = s
	if nSelf > r.nMaxMs then
		r.nMaxMs = nSelf
	end
end

-- after fnNext inside an around: the game code it ran, its time less the
-- mods' regions inside it (the next arounds), for the around's End. The count
-- isn't changed here: the regions around the around still pay for that game
-- code, as they would without the around (Old Man on #37)
Profile.Skip = function(tStart, nAt)
	if tStart == nil then
		return 0
	end
	local nTotal = ms(tStart)
	if nTotal == nil then
		close()
		return 0
	end
	local nGame = nTotal - (P.nInner - nAt)
	close()
	if nGame < 0 then
		nGame = 0
	end
	return nGame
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
--   nMods, nBEAST (ms a game frame on average over the window, mods' code and BEAST's own; nMaxMs is
--   the slowest single call, not the worst frame), tPages = { hub = ms, park = ms } (the sum of the page's
--   last timing reports, the row helper's and the data layer's, each over its own window: an estimate, not
--   one window; Kitten on #39),
--   nOpen (regions open now: 0 between frames; more means a region that never closed, Kitten on #37) }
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
	if bOk and type(W) == "table" then
		-- a page's work: the row helper's and the data layer's last timing reports
		for _, tTimings in ipairs({ W.tTiming, W.tDataTiming }) do
			for _, sWhere in ipairs({ "hub", "park" }) do
				local t = type(tTimings) == "table" and tTimings[sWhere] or nil
				if type(t) == "table" and t.nPerFrame ~= nil then
					tPages[sWhere] = (tPages[sWhere] or 0) + t.nPerFrame
				end
			end
		end
	end
	return { bOn = P.bOn == true, nFrames = nFrames, tRows = tRows, nMods = nMods, nBEAST = nBEAST, tPages = tPages, nOpen = P.nOpen }
end

-- the report as lines (BEAST Debug's Copy, and its panel)
Profile.Lines = function(nMax)
	local t = Profile.Report()
	local tLines = { string.format("profiler %s: %d game frames; mods %.3f ms a game frame on average, BEAST %.3f ms; open regions %d",
		t.bOn and "on" or "off", t.nFrames, t.nMods, t.nBEAST, t.nOpen or 0) }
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
		tLines[#tLines + 1] = string.format("%s %s: %.4f ms a game frame on average, %d calls, %.3f ms in all, slowest call %.3f ms",
			r.sMod, r.sWhat, r.nPerFrame, r.nCalls, r.nMs, r.nMaxMs)
	end
	return tLines
end

Profile.State = function()
	return P
end
