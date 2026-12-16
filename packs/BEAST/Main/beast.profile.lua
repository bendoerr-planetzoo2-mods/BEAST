-- BEAST.Profile: measure how much time each mod's hooks and ticks take.
--
-- BEAST Debug turns it on and off and shows the result. While it is off, a call costs only a
-- check of P.bOn.
--
-- Each call of a mod's code is timed from Begin() to End(), as a region. A region's time
-- leaves out the regions inside it, so BEAST's hook that runs the ticks doesn't count the
-- ticks' own time. P.nInner does this: each region adds its time when it ends, and the region
-- around it subtracts what was added while it ran.
--
-- An around hook's time also leaves out the game code that callNext ran, which Skip() measures.
-- A region outside the around still includes that game code.
--
-- P.nInner returns to 0 whenever no region is open, because the game's floats are 32-bit, and
-- adding a short time to a large number loses it. On() and Reset() don't change it, so a region
-- that is open at that moment stays right.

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

local log = global.require("BEAST.Log").Logger("BEAST")
local need = global.require("BEAST.Modules").Loader()

local function frames()
	local FailSafe = need("BEAST.FailSafe")
	return FailSafe ~= nil and FailSafe.Frames() or 0
end

local function now()
	local bOk, t = pcall(function() return api.time.GetPerformanceTimer() end)
	return (bOk and t ~= nil) and t or nil
end

-- Not a function inside ms(), so that timing a call creates no closure
local function diffMs(tStart)
	return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), tStart))
end

-- The ms since tStart, or nil if the timer fails. A region without a time doesn't change
-- P.nInner.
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

-- A region ends
local function close()
	P.nOpen = P.nOpen - 1
	if P.nOpen <= 0 then
		P.nOpen = 0
		P.nInner = 0
	end
end

-- Before a mod's code. Returns the start time and P.nInner, or nil while the profiler is off or
-- if the timer gives nothing. Not a table, because collecting its garbage would add to some
-- mod's time.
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

-- After a mod's code: add its time to the row for sMod and sWhat, which is "tick", or the hooked
-- function and "before", "after" or "around".
-- tStart, nAt  what Begin returned
-- nGame        for an around hook, what Skip returned: the time of the game code it ran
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
	-- Kahan summation. A plain total of 32-bit floats stops growing once it is large.
	local y = nSelf - r.nComp
	local s = r.nMs + y
	r.nComp = (s - r.nMs) - y
	r.nMs = s
	if nSelf > r.nMaxMs then
		r.nMaxMs = nSelf
	end
end

-- After callNext, in an around hook. Returns the time of the game code it ran, without the
-- mods' regions inside it. P.nInner stays as it is, so the regions outside the around still
-- include that game code.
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

-- Returns { bOn, nFrames, tRows, nMods, nBEAST, tPages, nOpen }.
-- tRows          { sMod, sWhat, nCalls, nMs, nMaxMs, nPerFrame }, the largest nMs first.
--                nMaxMs is the slowest single call
-- nMods, nBEAST  average ms per game frame of the mods' code and of BEAST's own
-- tPages         the same for the hub and park pages. An estimate, because it adds up their last
--                timing reports, which cover different periods
-- nOpen          regions open now. If it isn't 0 between frames, one never ended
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
		-- The last timing reports of each page's row badges and animal data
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

-- The report as text, with at most nMax rows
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
