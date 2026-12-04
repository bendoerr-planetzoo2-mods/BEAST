-----------------------------------------------------------------------
--  BEAST.Tick: a tick per mod (spec 4.11; phase 2 plan step 2, 3.3).
--
--  A mod registers  tick = { fn = function(nDelta, sWhere) end,
--  where = "hub" | "park" | "any", budgetMs = 0.25 }  in AddBEASTMod.
--  BEAST calls it from its own before-hook on Game.GameScript.OnAdvance,
--  which the game calls every frame everywhere (2.37, 2.49), after the
--  fail-safe's frame watch.
--
--  - sWhere: "intro" (world introsequence), "hub" (startscreenglobe: the
--    main menu, franchise screens, and Trading & Storage from a park,
--    2.50), "loading" (another world with no script), else "park". In the
--    intro and on a loading screen only where = "any" ticks run. The name
--    and the script check use one world handle a frame (GetActive). BEAST
--    logs each world change with its name (S20 checks the names).
--  - nDelta: OnAdvance's argument, summed over any frames the budget
--    deferred the tick, so a mod adding it up loses no time.
--  - Budget (3.3): every mod's ticks share TICK_FRAME_MS a game frame.
--    They run in turn from a rotating start: once the frame's budget is
--    spent, the rest wait and go first next frame (the first one always
--    runs). Times come from the game's performance timer, never
--    GetTotalTimeUnscaled, which may not move within a frame.
--  - Off for the run, reported: a tick that throws MAX_ERRORS times, or
--    runs over twice its budget on OVERRUN_LIMIT of its last
--    OVERRUN_WINDOW runs. A frame whose ticks take over FRAME_REPORT_MS
--    (5.4b) is reported, at most once every REPORT_EVERY frames.
--  - Each tick in its own pcall; BEAST's own code in one more (4.11): an
--    error here never reaches the game's frame.
--  - Mods off (a fail-safe stage, 4.18) or skipped: their ticks don't run.
--  State lives in BEASTState.tTick (2.46).
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local string   = global.string

local Tick = module(...)

local TICK_FRAME_MS   = 2     -- every mod's ticks together, per game frame (3.3)
local DEFAULT_BUDGET  = 0.25  -- a tick's own budget, ms
local MAX_ERRORS      = 3
local OVERRUN_WINDOW  = 30    -- runs looked at
local OVERRUN_LIMIT   = 20    -- of them over twice the budget: off
local FRAME_REPORT_MS = 5     -- 5.4b
local REPORT_EVERY    = 600   -- frames between two reports of slow frames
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

local Log = nil
local function log(sLevel, sSource, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or nil
	end
	if Log ~= nil then
		pcall(Log.Append, sLevel, sSource, sText)
	end
end

-- BEAST's modules, looked up once: require is BEAST's own wrapper, which
-- re-checks every hooked module after each call, so a require every frame
-- would cost a sweep outside the tick budget (Kitten on #22)
local tModules = {}
local function need(sName)
	local t = tModules[sName]
	if t ~= nil then
		return t
	end
	local bOk, tLoaded = pcall(global.require, sName)
	if bOk and type(tLoaded) == "table" then
		tModules[sName] = tLoaded
		return tLoaded
	end
	return nil
end

-----------------------------------------------------------------------
-- Registration (called by BEAST.Core's checkMod)
-----------------------------------------------------------------------

-- the tick a mod's AddBEASTMod gave: BEAST's record, or nil and why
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

-----------------------------------------------------------------------
-- Where the player is
-----------------------------------------------------------------------
-- one world a frame, asked once: its name and its script come from the same
-- handle, so a frame mid-change never mixes two worlds (Kitten on #22).
-- GetActive gives the name (2.80: introsequence); GetCurrent if it gives nothing
local function activeWorld()
	local bOk, w = pcall(function() return api.world.GetActive() end)
	if bOk and w ~= nil then
		return w
	end
	bOk, w = pcall(function() return api.world.GetCurrent() end)
	return (bOk and w ~= nil) and w or nil
end

local function hasScript(w)
	local bOk, script = pcall(function() return api.world.GetScript(w) end)
	return bOk and script ~= nil
end

local function whereNow()
	local w = activeWorld()
	local sWorld = w ~= nil and tostring(w) or "?"
	local sWhere
	if sWorld == "introsequence" then
		sWhere = "intro"
	elseif sWorld == "startscreenglobe" then
		sWhere = "hub"
	elseif w == nil or not hasScript(w) then
		sWhere = "loading"
	else
		sWhere = "park"
	end
	if sWorld ~= T.sWorld or sWhere ~= T.sWhere then
		log("info", "BEAST", "world " .. sWorld .. " (ticks see \"" .. sWhere .. "\")")
		T.sWorld, T.sWhere = sWorld, sWhere
	end
	return sWhere
end

-----------------------------------------------------------------------
-- The performance timer (3.3)
-----------------------------------------------------------------------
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
-- Running the ticks
-----------------------------------------------------------------------

-- the mods with a tick, in registration order; rebuilt when the mod list changes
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

-- after a run: errors and the overrun window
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
	-- the last OVERRUN_WINDOW runs, as a ring: true when over twice the budget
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
	local tList = ticks()
	local n = #tList
	if n == 0 then
		return
	end
	nDelta = type(nDelta) == "number" and nDelta or 0
	local sWhere = whereNow()
	local nSpent = 0
	local nFirstDeferred = nil
	local nRan = 0
	for k = 0, n - 1 do
		local i = (T.nStart - 1 + k) % n + 1
		local tRec = tList[i]
		local t = tRec.tTick
		local bRuns = not t.bOff and tRec.sStatus ~= "skipped"
			and (t.sWhere == "any" or t.sWhere == sWhere)
		if bRuns then
			if nRan > 0 and nSpent >= TICK_FRAME_MS then
				-- the frame's budget is spent: wait, and go first next frame
				t.nPending = t.nPending + nDelta
				t.nDeferred = t.nDeferred + 1
				nFirstDeferred = nFirstDeferred or i
			else
				local nGive = t.nPending + nDelta
				t.nPending = 0
				local tStart = perfNow()
				local bOk, sErr = pcall(t.fn, nGive, sWhere)
				local nMs = perfMs(tStart)
				nSpent = nSpent + nMs
				nRan = nRan + 1
				judge(tRec, t, bOk, sErr, nMs)
			end
		else
			-- not its place: frames there aren't owed to it
			t.nPending = 0
		end
	end
	-- round robin: the deferred go first next frame; otherwise the start moves on
	T.nStart = nFirstDeferred or (T.nStart % n + 1)
	if nSpent > FRAME_REPORT_MS then
		T.nSlow = T.nSlow + 1
		if T.nLastReport == nil or T.nFrames - T.nLastReport >= REPORT_EVERY then
			log("warn", "BEAST", "mods' ticks took " .. string.format("%.2f", nSpent) .. " ms in one game frame, over 5.4b's "
				.. FRAME_REPORT_MS .. " ms (" .. T.nSlow .. " such frames so far)")
			T.nLastReport = T.nFrames
		end
	end
end

-- every game frame, from BEAST's before-hook on Game.GameScript.OnAdvance
Tick.Run = function(nDelta)
	local bOk, sErr = pcall(run, nDelta)
	if not bOk and not T.bFailedLogged then
		T.bFailedLogged = true
		log("error", "BEAST", "the tick runner failed (logged once): " .. tostring(sErr))
	end
end

-- for BEAST Debug and tests: { { sMod, sWhere, nBudget, nCalls, nMaxMs, nErrors, nDeferred, bOff } }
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
