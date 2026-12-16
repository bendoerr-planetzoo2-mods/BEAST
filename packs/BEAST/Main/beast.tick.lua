-- BEAST.Tick: call each mod's tick function every game frame.
--
-- A mod registers it in AddBEASTMod:
--   tick = { fn = function(delta, where) end, where = "park", budgetMs = 0.25 }
--
-- fn        delta is the game's frame time in seconds, plus that of any frames the tick had to
--           wait. where is "intro", "hub", "loading" or "park". The hub is the main menu and
--           franchise screens, including Trading & Storage opened from a park
-- where     "hub", "park" or "any" (default). Only "any" runs in the intro and while loading
-- budgetMs  how long one call may take: at most 2, default 0.25
--
-- All ticks share 2 ms a frame. Once it is used up, the rest wait for the next frame.
-- A tick that throws 3 times, or takes over twice its budget in 20 of its last 30 runs, is
-- switched off until the game restarts.
-- A park tick runs only while the park is safe to use (BEAST.World.ParkSafe).

local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local string   = global.string

local Tick = module(...)

local TICK_FRAME_MS   = 2     -- for all ticks together, per game frame
local DEFAULT_BUDGET  = 0.25  -- ms
local MAX_ERRORS      = 3
local OVERRUN_WINDOW  = 30    -- how many of a tick's last runs to check
local OVERRUN_LIMIT   = 20    -- switched off if this many took over twice its budget
local FRAME_REPORT_MS = 5     -- log a warning when a frame's ticks take longer
local REPORT_EVERY    = 600   -- frames between these warnings
local WHERE           = { hub = true, park = true, any = true }

Tick.TICK_FRAME_MS = TICK_FRAME_MS
Tick.DEFAULT_BUDGET = DEFAULT_BUDGET
Tick.MAX_ERRORS = MAX_ERRORS
Tick.OVERRUN_WINDOW = OVERRUN_WINDOW
Tick.OVERRUN_LIMIT = OVERRUN_LIMIT
Tick.FRAME_REPORT_MS = FRAME_REPORT_MS
Tick.REPORT_EVERY = REPORT_EVERY

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tTick) ~= "table" then
	S.tTick = { tList = {}, nMods = -1, nStart = 1, nFrames = 0, sWorld = nil, sWhere = nil, nSlow = 0, nLastReport = nil,
		bNoTimer = false, bFailedLogged = false }
end
local T = S.tTick
-- BEAST.Profile sets P.bOn while it measures
if type(S.tProfile) ~= "table" then
	S.tProfile = { bOn = false }
end
local P = S.tProfile

local log = global.require("BEAST.Log").Append
local need = global.require("BEAST.Modules").Loader()

-- Check the tick a mod registered. Returns BEAST's record of it, or nil and the reason.
Tick.Check = function(v)
	if type(v) ~= "table" then
		return nil, "tick is a " .. type(v) .. ", not a table"
	end
	if type(v.fn) ~= "function" then
		return nil, "tick needs fn, a function"
	end
	local sWhere = v.where or "any"
	if not WHERE[sWhere] then
		return nil, "tick's where is \"" .. tostring(sWhere) .. "\"; it must be \"hub\", \"park\" or \"any\""
	end
	local nBudget = v.budgetMs or DEFAULT_BUDGET
	if type(nBudget) ~= "number" or nBudget <= 0 or nBudget > TICK_FRAME_MS then
		return nil, "tick's budgetMs must be a number over 0 and at most " .. TICK_FRAME_MS
	end
	return { fn = v.fn, sWhere = sWhere, nBudget = nBudget, nPending = 0, nErrors = 0, bOff = false,
		tRuns = {}, nRun = 0, nCalls = 0, nMaxMs = 0, nDeferred = 0 }
end

local function whereNow()
	local World = need("BEAST.World")
	return World ~= nil and World.Where() or "loading"
end

-- Don't use GetTotalTimeUnscaled here: it may not change within a frame
local function perfNow()
	local bOk, t = pcall(function() return api.time.GetPerformanceTimer() end)
	if bOk and t ~= nil then
		return t
	end
	if not T.bNoTimer then
		T.bNoTimer = true
		log("warn", "BEAST", "the game's performance timer gave nothing: tick budgets can't be measured, so they aren't enforced")
	end
	return nil
end

-- The ms since tStart, or 0 if the timer doesn't work
local function perfMs(tStart)
	if tStart == nil then
		return 0
	end
	local bOk, n = pcall(function()
		return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), tStart))
	end)
	return (bOk and type(n) == "number") and n or 0
end

-- The mods with a tick, in registration order. Rebuilt when the number of mods changes.
local function ticks()
	local Core = need("BEAST.Core")
	local tMods = Core and Core.Mods() or {}
	if #tMods ~= T.nMods then
		T.nMods = #tMods
		T.tList = {}
		for _, tRec in ipairs(tMods) do
			if tRec.tTick ~= nil then
				T.tList[#T.tList + 1] = tRec
			end
		end
		if T.nStart > #T.tList then
			T.nStart = 1
		end
	end
	return T.tList
end

local function switchOff(tRec, t, sWhy)
	t.bOff = true
	log("error", tRec.sName, "tick switched off for this run: " .. sWhy)
end

-- After a run, count errors and overruns, and switch the tick off at the limit
local function judge(tRec, t, bOk, sErr, nMs)
	t.nCalls = t.nCalls + 1
	if nMs > t.nMaxMs then
		t.nMaxMs = nMs
	end
	if not bOk then
		t.nErrors = t.nErrors + 1
		t.sLastError = tostring(sErr)
		if t.nErrors == 1 then
			log("error", tRec.sName, "tick failed: " .. t.sLastError)
		end
		if t.nErrors >= MAX_ERRORS then
			switchOff(tRec, t, MAX_ERRORS .. " errors; last: " .. t.sLastError)
			return
		end
	end
	-- tRuns holds the last OVERRUN_WINDOW runs: true if over twice the budget
	t.nRun = t.nRun % OVERRUN_WINDOW + 1
	t.tRuns[t.nRun] = nMs > 2 * t.nBudget
	local nOver = 0
	for i = 1, OVERRUN_WINDOW do
		if t.tRuns[i] then
			nOver = nOver + 1
		end
	end
	if nOver >= OVERRUN_LIMIT then
		switchOff(tRec, t, "over twice its budget of " .. t.nBudget .. " ms on " .. nOver .. " of its last " .. OVERRUN_WINDOW
			.. " runs (slowest " .. string.format("%.2f", t.nMaxMs) .. " ms)")
	end
end

local function run(nDelta)
	T.nFrames = T.nFrames + 1
	local FailSafe = need("BEAST.FailSafe")
	if FailSafe ~= nil and FailSafe.ModsOff() then
		return
	end
	local World = need("BEAST.World")
	if World ~= nil and World.ShutDown() then
		return
	end
	local sWhere = whereNow()
	-- False once a place has closed: the game may already be removing its world
	local bPlaceOpen = World == nil or World.Open(sWhere)
	-- ParkSafe is asked at most once a frame, and only when something needs it
	local bParkAsked, bParkSafe = false, false
	local nSpent = 0
	-- BEAST.ParkFetch goes first and uses the same 2 ms. It is called even when the park
	-- isn't safe, so that it drops the job it is working on.
	local ParkFetch = need("BEAST.ParkFetch")
	if ParkFetch ~= nil then
		local bIdleOk, bIdle = pcall(ParkFetch.Idle)
		if not (bIdleOk and bIdle == true) then
			if sWhere == "park" and bPlaceOpen then
				bParkAsked = true
				bParkSafe = World ~= nil and World.ParkSafe ~= nil and (World.ParkSafe(sWhere)) == true
			end
			local bOk, nMs = pcall(ParkFetch.Frame, bParkAsked and bParkSafe)
			if bOk and type(nMs) == "number" then
				nSpent = nSpent + nMs
			end
		end
	end
	local tList = ticks()
	local n = #tList
	if n == 0 then
		return
	end
	nDelta = type(nDelta) == "number" and nDelta or 0
	local nFirstDeferred = nil
	local nRan = 0
	for k = 0, n - 1 do
		local i = (T.nStart - 1 + k) % n + 1
		local tRec = tList[i]
		local t = tRec.tTick
		local bRuns = not t.bOff and tRec.sStatus ~= "skipped"
			and (t.sWhere == "any" or (t.sWhere == sWhere and bPlaceOpen))
		if bRuns and t.sWhere == "park" then
			if not bParkAsked then
				bParkAsked = true
				bParkSafe = World ~= nil and World.ParkSafe ~= nil and (World.ParkSafe(sWhere)) == true
			end
			bRuns = bParkSafe
		end
		if bRuns then
			if nRan > 0 and nSpent >= TICK_FRAME_MS then
				-- No time left: wait, and go first in the next frame
				t.nPending = t.nPending + nDelta
				t.nDeferred = t.nDeferred + 1
				nFirstDeferred = nFirstDeferred or i
			else
				local nGive = t.nPending + nDelta
				t.nPending = 0
				local tStart = perfNow()
				local Profile, tPStart, nPAt = nil, nil, nil
				if P.bOn then
					Profile = need("BEAST.Profile")
					if Profile ~= nil then
						tPStart, nPAt = Profile.Begin()
					end
				end
				local bOk, sErr = pcall(t.fn, nGive, sWhere)
				local nMs = perfMs(tStart)
				if tPStart ~= nil then
					Profile.End(tPStart, nPAt, tRec.sName, "tick")
				end
				nSpent = nSpent + nMs
				nRan = nRan + 1
				judge(tRec, t, bOk, sErr, nMs)
			end
		else
			-- Not allowed to run now, so don't add this frame to its next delta
			t.nPending = 0
		end
	end
	-- Next frame, start with the first tick that had to wait, or else move on by one
	T.nStart = nFirstDeferred or (T.nStart % n + 1)
	if nSpent > FRAME_REPORT_MS then
		T.nSlow = T.nSlow + 1
		if T.nLastReport == nil or T.nFrames - T.nLastReport >= REPORT_EVERY then
			log("warn", "BEAST", "mods' ticks took " .. string.format("%.2f", nSpent) .. " ms in one game frame, over the "
				.. FRAME_REPORT_MS .. " ms limit (" .. T.nSlow .. " such frames so far)")
			T.nLastReport = T.nFrames
		end
	end
end

-- Called every game frame, from BEAST's hook on Game.GameScript.OnAdvance
Tick.Run = function(nDelta)
	local bOk, sErr = pcall(run, nDelta)
	if not bOk and not T.bFailedLogged then
		T.bFailedLogged = true
		log("error", "BEAST", "the tick runner failed (logged once): " .. tostring(sErr))
	end
end

-- One summary per tick, for the tests
Tick.Status = function()
	local t = {}
	for _, tRec in ipairs(T.tList) do
		local k = tRec.tTick
		t[#t + 1] = { sMod = tRec.sName, sWhere = k.sWhere, nBudget = k.nBudget, nCalls = k.nCalls, nMaxMs = k.nMaxMs,
			nErrors = k.nErrors, nDeferred = k.nDeferred, bOff = k.bOff }
	end
	return t
end

Tick.State = function()
	return T
end
