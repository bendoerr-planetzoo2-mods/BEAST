-----------------------------------------------------------------------
--  Database.SaveTestLuaDatabase  (session S8, experiment X18)
--
--  How many profile saves does a burst of save requests cost? (docs/
--  2026-12-01 Initial Spec.md 2.30, 4.12d, X18). BEAST's plan (4.12d) is
--  to ask for a profile save on every change and let the game merge the
--  requests: RequestSaveMainPlayer only sets a "save wanted" flag, and
--  the game's scheduler (API.GameSave, api.gamesave.lua) starts at most
--  one player save at a time. This pack counts what a burst really costs.
--
--  It watches the game's own save scheduler. The game's api.save table
--  calls the scheduler object's methods by name (self:Api_...), and the
--  object looks them up on its class at call time (common.object.lua), so
--  wrappers on the class reach the running scheduler (the method S7c used
--  for the hub page, spec 2.64). Four wrappers, each calling the game's
--  original outside any pcall and changing nothing:
--    Api_RequestSaveMainPlayer   every request (ours and the game's)
--    Api_ScheduledSaveAdvance    how often the engine runs the scheduler
--                                (unknown, 2.30)
--    _TryFulfilSaveRequests      a save starts (bSaveInProgress turns on),
--                                or a request is held back (saving
--                                suspended)
--    _OnSaveComplete             the save finished (and whether it failed)
--  and the game's SavePlayer pack hook (called for every profile save,
--  2.28), as a second count. If the class wrappers are never reached,
--  saves are counted by the SavePlayer hook alone, and the reports say so.
--
--  One panel button, "X18: run the save tests", runs three cases one
--  after another where it was pressed (main menu or park). Before each,
--  it waits until no save is wanted or running for 3 s; after each, until
--  its saves have finished. Then it reports what the case cost:
--    a  50 requests in one frame
--    b  a request on every frame for 10 s
--    c  an Auto-mode-like run: a request when the run starts, one per move
--       (12 moves 2 s apart, PZ2QoL's pace: a move, its confirmation, a
--       0.5 s pause), and one when it ends
--  Also reported: the game's own requests and saves outside the cases,
--  how long each save took, the longest frame in a case against the quiet
--  time before it, and totals at each quit step (copied to the
--  clipboard, as in S7b and S7c).
--
--  Writes nothing to the profile: its saves rewrite what is there. Its
--  buttons and tick are the lab's (BEASTLab.Results 0.4.0).
--  Uninstall: delete Win64\ovldata\SaveTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table
local math     = global.math

-- After module(...), bare global names resolve in the module table, not
-- _G (spec 2.56): every global this file uses is a local above. A Lua
-- error at this file's top level crashes the game at start-up (2.55).
local Pack = module(...)

local VERSION     = "0.1.1"
local TEST        = "X18"
local CLASS_KEYS  = { "api.gamesave", "API.GameSave" }
local QUIET       = 3      -- seconds with no save wanted or running before a case
local QUIET_MAX   = 60     -- a case starts anyway after this long (noted)
local SETTLE      = 1      -- seconds after the last save of a case before its report
local SETTLE_MAX  = 60     -- a case reports anyway after this long (noted)
local A_REQUESTS  = 50
local B_SECONDS   = 10
local C_MOVES     = 12
local C_GAP       = 2      -- seconds between moves

-- Kept in a global table: a module file can run more than once during
-- start-up (spec 2.46), and a second run must not start over.
local S = global.SaveTestState
if type(S) ~= "table" then
	S = { bEntryAdded = false, bSetup = false, nFileRuns = 0, tHooked = {}, nTables = 0,
		nReq = 0, nGameReq = 0, nSched = 0, nHeld = 0, nStarted = 0, nDone = 0, nErrors = 0,
		nHooks = 0, nHooksOutside = 0, tPlaces = {}, nDurMin = nil, nDurMax = 0, nDurSum = 0 }
	global.SaveTestState = S
end
S.nFileRuns = S.nFileRuns + 1

-----------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------
local function trace(sMsg)
	pcall(function() api.debug.Trace("[SaveTest] " .. sMsg) end)
end

-- the lab's store; used from Setup on (spec 2.48)
local function results()
	local R = global.package.loaded["beastlab.results"]
	if type(R) ~= "table" then
		local bOk, t = pcall(global.tryrequire, "BEASTLab.Results")
		R = (bOk and type(t) == "table") and t or nil
	end
	return R
end

local function report(sCheck, sStatus, vDetail)
	local R = results()
	if R ~= nil then
		R.Report(TEST, sCheck, sStatus, vDetail)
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

-- milliseconds from tFrom to tTo (performance timer values)
local function perfDiffMs(tTo, tFrom)
	if tTo == nil or tFrom == nil then
		return 0
	end
	local bOk, n = pcall(function()
		return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(tTo, tFrom))
	end)
	return (bOk and type(n) == "number") and n or 0
end

local function timeText(n)
	return string.format("%.1f s", n or now())
end

local function worldName()
	local bOk, s = pcall(function() return api.world.GetCurrent() end)
	return bOk and tostring(s) or "?"
end

local function place()
	local s = worldName()
	if s == "startscreenglobe" then
		return "hub"
	elseif s == "loadingscreen" then
		return "loading"
	elseif s == "nil" or s == "?" then
		return "none"
	end
	return "park"
end

local function placeStats(sPlace)
	sPlace = sPlace or place()
	local t = S.tPlaces[sPlace]
	if t == nil then
		t = { nFrames = 0, nSched = 0, nHeld = 0, nGameReq = 0, nGameSaves = 0, nFirstSave = nil, nLastSave = nil }
		S.tPlaces[sPlace] = t
	end
	return t
end

local function clean(v, nMax)
	local s = (string.gsub(tostring(v == nil and "" or v), "[^\32-\126]", "?"))
	if #s > nMax then
		s = string.sub(s, 1, nMax) .. "~"
	end
	return s
end

-- All results to the clipboard, so a quit leaves its last step there.
local function copyAll(sStamp)
	local R = results()
	if R == nil or type(R.CopyText) ~= "function" then
		return
	end
	pcall(function() api.input.CopyToClipboard(R.CopyText(sStamp)) end)
end

-- min, median, max of a list of numbers (nil when empty)
local function spread(t)
	if #t == 0 then
		return nil
	end
	local c = {}
	for i, v in ipairs(t) do
		c[i] = v
	end
	table.sort(c)
	return c[1], c[(#c + 1) // 2], c[#c]
end

-----------------------------------------------------------------------
-- What the game's save scheduler does (called from the wrappers and the
-- SavePlayer hook; never raises into the game: callers pcall these)
-----------------------------------------------------------------------
local function caseSaves()
	local r = S.run
	if r ~= nil and r.sPhase ~= "quiet" then
		return r
	end
	return nil
end

local function onStarted(nSyncMs, bHookOnly)
	S.nStarted = S.nStarted + 1
	local nNow = now()
	local rec = { nStart = nNow, nSyncMs = nSyncMs, nHooks = 0, nHooksInCall = 0, bHookOnly = bHookOnly }
	-- SavePlayer hook calls made inside the start call itself (the engine
	-- may write the profile table right there): they belong to this save
	if not bHookOnly and (S.nTryHooks or 0) > 0 then
		rec.nHooks = S.nTryHooks
		rec.nHooksInCall = S.nTryHooks
		rec.nHookAt = 0
		S.nTryHooks = 0
	end
	S.cur = rec
	S.nLastActivity = nNow
	local r = caseSaves()
	if r ~= nil then
		r.tSaves[#r.tSaves + 1] = rec
	else
		local p = placeStats()
		p.nGameSaves = p.nGameSaves + 1
		p.nFirstSave = p.nFirstSave or nNow
		p.nLastSave = nNow
	end
	return rec
end

local function onDone(vResult)
	local rec = S.cur
	S.cur = nil
	S.nDone = S.nDone + 1
	local nNow = now()
	S.nLastEnd = nNow
	S.nLastActivity = nNow
	local bErr = type(vResult) == "table" and vResult.exception ~= nil
	if bErr then
		S.nErrors = S.nErrors + 1
		S.sLastError = clean(vResult.exception, 80)
	end
	if rec ~= nil then
		rec.nEnd = nNow
		rec.bErr = bErr
		local nDur = nNow - rec.nStart
		S.nDurMin = (S.nDurMin == nil or nDur < S.nDurMin) and nDur or S.nDurMin
		S.nDurMax = nDur > S.nDurMax and nDur or S.nDurMax
		S.nDurSum = S.nDurSum + nDur
	end
end

local function onRequest(oSave)
	S.oSave = oSave
	S.nReq = S.nReq + 1
	S.nLastActivity = now()
	local bWanted = oSave.bSaveRequested == true or oSave.bSaveInProgress == true
	local r = S.run
	if S.bOurs then
		if r ~= nil then
			r.nOurs = r.nOurs + 1
			r.nFirstReq = r.nFirstReq or now()
			if bWanted then
				r.nMerged = r.nMerged + 1
			end
		end
	else
		S.nGameReq = S.nGameReq + 1
		if r ~= nil and r.sPhase ~= "quiet" then
			r.nGameReq = r.nGameReq + 1
		else
			local p = placeStats()
			p.nGameReq = p.nGameReq + 1
		end
	end
end

local function onScheduler(oSave)
	S.oSave = oSave
	if S.bInTry then
		-- the last start call raised (its error went on to the engine, 4.10a)
		-- and never cleared the flag; clear it here, on the next scheduler
		-- call (every frame, spec 2.65), so later SavePlayer hooks aren't
		-- taken for "inside the start call" (0.1.1, review of PR #8)
		S.bInTry = false
		S.nTryHooks = 0
	end
	S.nSched = S.nSched + 1
	local p = placeStats()
	p.nSched = p.nSched + 1
end

local function onTried(oSave, bWas, tStart)
	local nMs = perfDiffMs(perfNow(), tStart)
	if not bWas and oSave.bSaveInProgress == true then
		onStarted(nMs, false)
	elseif oSave.bSaveRequested == true and oSave.bSaveInProgress ~= true then
		-- wanted, none running, none started: the game holds it back (saving suspended)
		S.nHeld = S.nHeld + 1
		local p = placeStats()
		p.nHeld = p.nHeld + 1
		local r = caseSaves()
		if r ~= nil then
			r.nHeld = r.nHeld + 1
		end
	end
end

-- the game's SavePlayer pack hook: once per profile save
local function onSavePlayerHook()
	if not S.bSetup then
		S.nHooksBeforeSetup = (S.nHooksBeforeSetup or 0) + 1
		return
	end
	S.nHooks = S.nHooks + 1
	S.nLastActivity = now()
	if S.bInTry then
		-- inside the scheduler's start call: onStarted takes it
		S.nTryHooks = (S.nTryHooks or 0) + 1
		return
	end
	if S.oSave == nil then
		-- the class wrappers were never reached: count by this hook alone
		local rec = onStarted(0, true)
		rec.nHooks = 1
		rec.nHookAt = 0
		onDone(nil)
		return
	end
	local rec = S.cur
	if rec ~= nil then
		rec.nHooks = rec.nHooks + 1
		rec.nHookAt = rec.nHookAt or (now() - rec.nStart)
	else
		S.nHooksOutside = S.nHooksOutside + 1
	end
end

-----------------------------------------------------------------------
-- The wrappers on the game's save scheduler class
-----------------------------------------------------------------------
local function classTable()
	for _, sKey in ipairs(CLASS_KEYS) do
		local t = global.package.loaded[sKey]
		if type(t) == "table" then
			return t, sKey
		end
	end
	return nil
end

local function wrapClass(C)
	local fnRequest = C.Api_RequestSaveMainPlayer
	local fnSched = C.Api_ScheduledSaveAdvance
	local fnTry = C._TryFulfilSaveRequests
	local fnDone = C._OnSaveComplete
	if type(fnRequest) ~= "function" or type(fnSched) ~= "function" or type(fnTry) ~= "function" or type(fnDone) ~= "function" then
		return false, "the class lacks one of Api_RequestSaveMainPlayer, Api_ScheduledSaveAdvance, _TryFulfilSaveRequests, _OnSaveComplete"
	end
	C.Api_RequestSaveMainPlayer = function(self, ...)
		pcall(onRequest, self)
		return fnRequest(self, ...)
	end
	C.Api_ScheduledSaveAdvance = function(self, ...)
		pcall(onScheduler, self)
		return fnSched(self, ...)
	end
	C._TryFulfilSaveRequests = function(self, ...)
		local _, bWas = pcall(function() return self.bSaveInProgress == true end)
		local tStart = perfNow()
		S.nTryHooks = 0
		S.bInTry = true
		local tResult = table.pack(fnTry(self, ...))
		S.bInTry = false
		pcall(onTried, self, bWas, tStart)
		S.nTryHooks = 0
		return table.unpack(tResult, 1, tResult.n)
	end
	C._OnSaveComplete = function(self, vResult, ...)
		pcall(onDone, vResult)
		return fnDone(self, vResult, ...)
	end
	return true
end

-- Wraps the class once per module table (test equipment: no other mod
-- wraps it in this session). Checked again every 2 s, in case the game
-- replaces the module's table (2.57).
local function hookClass(sWhy)
	local C, sKey = classTable()
	if C == nil then
		if not S.bNoClassReported then
			S.bNoClassReported = true
			report("hooks", "fail", "the game's save class (api.gamesave) is not loaded at " .. timeText()
				.. " (" .. sWhy .. "): saves are counted by the SavePlayer hook alone")
		end
		return
	end
	for _, t in ipairs(S.tHooked) do
		if t == C then
			return
		end
	end
	local bOk, sWhyNot = wrapClass(C)
	if not bOk then
		report("hooks", "fail", sWhyNot .. ": saves are counted by the SavePlayer hook alone")
		return
	end
	S.tHooked[#S.tHooked + 1] = C
	S.nTables = S.nTables + 1
	report("hooks", "ok", "wrapped the save scheduler's four methods on " .. sKey .. " (module table #" .. S.nTables .. ", "
		.. sWhy .. ") at " .. timeText() .. "; the game's originals run unchanged")
end

-----------------------------------------------------------------------
-- Reports
-----------------------------------------------------------------------
local function schedulerReport(sPlace)
	local p = placeStats(sPlace)
	if p.nFrames == 0 then
		return
	end
	report("scheduler (" .. sPlace .. ")", S.oSave ~= nil and "info" or "fail", string.format(
		"ScheduledSaveAdvance ran %d times in %d frames (%.2f a frame); requests held back (saving suspended): %d frame(s)",
		p.nSched, p.nFrames, p.nSched / p.nFrames, p.nHeld))
end

local function gameSavesReport(sPlace)
	local p = placeStats(sPlace)
	report("game saves (" .. sPlace .. ")", "info", string.format("outside the cases: %d game request(s), %d save(s)%s",
		p.nGameReq, p.nGameSaves, p.nFirstSave and string.format(", first at %.1f s, last at %.1f s", p.nFirstSave, p.nLastSave) or ""))
end

local function totalsText()
	local nAvg = S.nDone > 0 and S.nDurSum / S.nDone or 0
	return string.format("requests %d (game %d); saves started %d, finished %d, failed %d%s; SavePlayer hook %d (%d outside a save); "
		.. "save took %.2f-%.2f s (mean %.2f)%s", S.nReq, S.nGameReq, S.nStarted, S.nDone, S.nErrors,
		S.sLastError and (" (" .. S.sLastError .. ")") or "", S.nHooks, S.nHooksOutside, S.nDurMin or 0, S.nDurMax, nAvg,
		S.oSave == nil and "; counted by the SavePlayer hook alone" or "")
end

local CASES = {
	{ sId = "a", sText = A_REQUESTS .. " requests in one frame" },
	{ sId = "b", sText = "a request every frame for " .. B_SECONDS .. " s" },
	{ sId = "c", sText = "an Auto-like run (start, " .. C_MOVES .. " moves " .. C_GAP .. " s apart, end)" },
}

local function caseReport(r)
	local c = CASES[r.nCase]
	local sName = "case " .. c.sId .. " (" .. r.sPlace .. ")"
	local nSaves, nFinished, nErr, nHooks = #r.tSaves, 0, 0, 0
	local tDur, tGap, nSyncMax, nHookAtMax, nInCall = {}, {}, 0, 0, 0
	local nPrevEnd = nil
	for _, rec in ipairs(r.tSaves) do
		nHooks = nHooks + rec.nHooks
		nInCall = nInCall + rec.nHooksInCall
		nSyncMax = math.max(nSyncMax, rec.nSyncMs or 0)
		nHookAtMax = math.max(nHookAtMax, rec.nHookAt or 0)
		if rec.nEnd ~= nil then
			nFinished = nFinished + 1
			tDur[#tDur + 1] = rec.nEnd - rec.nStart
		end
		if rec.bErr then
			nErr = nErr + 1
		end
		if nPrevEnd ~= nil then
			tGap[#tGap + 1] = rec.nStart - nPrevEnd
		end
		nPrevEnd = rec.nEnd
	end
	local nFirst = r.tSaves[1] and r.tSaves[1].nStart or nil
	local nLastEnd = nPrevEnd
	local bOk = nSaves >= 1 and nFinished == nSaves and nErr == 0 and not r.bSettleTimeout
		and (S.oSave == nil or nHooks == nSaves)
	report(sName, bOk and "ok" or "fail", string.format("%s: %d requests (%d while a save was wanted or running) -> %d saves "
		.. "(%d finished, %d failed); game requests meanwhile %d; first save %s after the first request; first request to last "
		.. "save's end %s%s%s%s", c.sText, r.nOurs, r.nMerged, nSaves, nFinished, nErr, r.nGameReq,
		nFirst and string.format("%.2f s", nFirst - (r.nFirstReq or nFirst)) or "-",
		nLastEnd and string.format("%.1f s", nLastEnd - (r.nFirstReq or nLastEnd)) or "-",
		r.bQuietTimeout and "; NOT quiet before it" or "", r.bSettleTimeout and "; still saving after 60 s" or "",
		S.oSave == nil and "; counted by the SavePlayer hook alone" or ""))
	local nDMin, nDMed, nDMax = spread(tDur)
	local nGMin, _, nGMax = spread(tGap)
	report(sName .. " timing", "info", string.format("save took %s; gap from one save's end to the next's start %s; "
		.. "start call max %.1f ms; SavePlayer hook %d (%d inside the start call), at most %.2f s after a save started; "
		.. "held back %d frame(s); longest frame %.0f ms (quiet before: %.0f ms)",
		nDMin and string.format("%.2f/%.2f/%.2f s (min/median/max)", nDMin, nDMed, nDMax) or "-",
		nGMin and string.format("%.2f-%.2f s", nGMin, nGMax) or "-", nSyncMax, nHooks, nInCall, nHookAtMax, r.nHeld,
		r.nCaseMaxMs, r.nQuietMaxMs))
end

-----------------------------------------------------------------------
-- The run: three cases, driven by the tick
-----------------------------------------------------------------------
local function request()
	S.bOurs = true
	local bOk, sErr = pcall(function() api.save.RequestSaveMainPlayer() end)
	S.bOurs = false
	if not bOk then
		local r = S.run
		if r ~= nil then
			r.nReqFailed = r.nReqFailed + 1
			r.sReqError = clean(sErr, 80)
		end
	end
end

local function saving()
	local o = S.oSave
	if o == nil then
		return S.cur ~= nil
	end
	return o.bSaveRequested == true or o.bSaveInProgress == true or S.cur ~= nil
end

local function newCase(r, nCase)
	r.nCase = nCase
	r.sPhase = "quiet"
	r.nPhaseAt = now()
	r.nQuietSince = nil
	r.nQuietMaxMs = 0
	r.nCaseMaxMs = 0
	r.tSaves = {}
	r.nOurs, r.nMerged, r.nGameReq, r.nHeld = 0, 0, 0, 0
	r.nReqFailed, r.sReqError = 0, nil
	r.nFirstReq = nil
	r.bQuietTimeout, r.bSettleTimeout = false, false
	r.nSent = 0
end

local function startRun(sWhere)
	if S.run ~= nil then
		report("run (" .. S.run.sPlace .. ")", "info", "already running (case " .. CASES[S.run.nCase].sId .. "); click ignored at " .. timeText())
		return
	end
	local sPlace = place()
	if sPlace ~= "hub" and sPlace ~= "park" then
		report("run", "fail", "pressed in world " .. worldName() .. " (" .. sPlace .. "); run it on the main menu or in a park")
		return
	end
	S.nRunCount = (S.nRunCount or 0) + 1
	local r = { sPlace = sPlace, sWorld = worldName(), nStarted = now(), nNumber = S.nRunCount }
	S.run = r
	newCase(r, 1)
	report("run (" .. sPlace .. ")", "info", "run #" .. r.nNumber .. " started at " .. timeText() .. " from the " .. tostring(sWhere)
		.. " page; cases a, b, c follow, each after " .. QUIET .. " s with no save wanted or running")
end

local function endRun(bOk, sText)
	local r = S.run
	S.run = nil
	report("run (" .. r.sPlace .. ")", bOk and "ok" or "fail", "run #" .. r.nNumber .. ": " .. sText)
	schedulerReport(r.sPlace)
	gameSavesReport(r.sPlace)
	report("totals", "info", totalsText())
	copyAll("X18 run (" .. r.sPlace .. ") ended")
end

local function runFrame(nFrameMs)
	local r = S.run
	if r == nil then
		return
	end
	local nNow = now()
	if worldName() ~= r.sWorld then
		endRun(false, "interrupted at case " .. CASES[r.nCase].sId .. ": the world changed from " .. r.sWorld .. " to "
			.. worldName() .. " at " .. timeText() .. "; press the button again")
		return
	end
	if r.sPhase == "quiet" then
		if saving() then
			r.nQuietSince = nil
			r.nQuietMaxMs = 0
		elseif r.nQuietSince == nil then
			r.nQuietSince = nNow
			r.nQuietMaxMs = 0
		else
			r.nQuietMaxMs = math.max(r.nQuietMaxMs, nFrameMs)
		end
		local bQuiet = r.nQuietSince ~= nil and nNow - r.nQuietSince >= QUIET
		if bQuiet or nNow - r.nPhaseAt >= QUIET_MAX then
			r.bQuietTimeout = not bQuiet
			r.sPhase = "case"
			r.nPhaseAt = nNow
		else
			return
		end
	else
		r.nCaseMaxMs = math.max(r.nCaseMaxMs, nFrameMs)
	end
	local sCase = CASES[r.nCase].sId
	if r.sPhase == "case" then
		local nIn = nNow - r.nPhaseAt
		if sCase == "a" then
			for _ = 1, A_REQUESTS do
				request()
			end
			r.sPhase = "settle"
		elseif sCase == "b" then
			if nIn < B_SECONDS then
				request()
			else
				r.sPhase = "settle"
			end
		else
			-- the run's start at 0 s, a move every C_GAP s, its end one frame after the last move
			local nPlanned = C_MOVES + 2
			if r.nSent == 0 or (r.nSent <= C_MOVES and nIn >= r.nSent * C_GAP) or r.nSent == C_MOVES + 1 then
				request()
				r.nSent = r.nSent + 1
			end
			if r.nSent >= nPlanned then
				r.sPhase = "settle"
			end
		end
		if r.sPhase == "settle" then
			r.nPhaseAt = nNow
		end
		return
	end
	-- settle: wait until the case's saves are done
	local bDone = not saving() and nNow - (S.nLastEnd or 0) >= SETTLE and nNow - r.nPhaseAt >= SETTLE
	if not bDone and nNow - r.nPhaseAt < SETTLE_MAX then
		return
	end
	r.bSettleTimeout = not bDone
	caseReport(r)
	if r.nReqFailed > 0 then
		report("case " .. sCase .. " (" .. r.sPlace .. ") requests", "fail", r.nReqFailed .. " RequestSaveMainPlayer call(s) failed: " .. tostring(r.sReqError))
	end
	if r.nCase < #CASES then
		newCase(r, r.nCase + 1)
		return
	end
	endRun(true, string.format("cases a, b, c done at %s (%.0f s); press Copy results", timeText(), nNow - r.nStarted))
end

-----------------------------------------------------------------------
-- The tick (the lab's, every frame)
-----------------------------------------------------------------------
local function tick()
	local tNow = perfNow()
	local nFrameMs = perfDiffMs(tNow, S.tLastTick)
	if S.tLastTick == nil then
		nFrameMs = 0
	end
	S.tLastTick = tNow
	local sPlace = place()
	local p = placeStats(sPlace)
	p.nFrames = p.nFrames + 1
	local nNow = now()
	if nNow - (S.nHooksChecked or 0) >= 2 then
		S.nHooksChecked = nNow
		pcall(hookClass, "checked again")
	end
	if nNow - (S.nReported or 0) >= 10 and S.run == nil then
		S.nReported = nNow
		schedulerReport(sPlace)
		gameSavesReport(sPlace)
		report("totals", "info", totalsText())
	end
	runFrame(nFrameMs)
end

-----------------------------------------------------------------------
-- Quit: totals at each quit step, copied to the clipboard (saves made
-- while the game shuts down show up between them)
-----------------------------------------------------------------------
local function quitReport(sStep)
	report("at quit: " .. sStep, "info", "at " .. timeText() .. ", world " .. worldName() .. "; " .. totalsText())
	copyAll("X18 " .. sStep)
end

-----------------------------------------------------------------------
-- Registration: a small entry in the game's hook list (spec 4.1) with
-- Setup (after every pack has joined, 2.35), SavePlayer (every profile
-- save, 2.28; writes nothing) and Shutdown
-----------------------------------------------------------------------
local function setup()
	if S.bSetup then
		return
	end
	S.bSetup = true
	local R = results()
	if R == nil or type(R.AddAction) ~= "function" then
		trace("needs BEASTLab 0.4.0 or newer; doing nothing")
		if R ~= nil then
			R.Report(TEST, "setup", "fail", "BEASTLab " .. tostring(R.VERSION) .. " has no panel buttons: needs 0.4.0")
		end
		return
	end
	report("setup", "ok", "SaveTest " .. VERSION .. ": Setup at " .. timeText() .. " (world " .. worldName() .. "); file ran "
		.. S.nFileRuns .. " time(s); saves before Setup (SavePlayer hook): " .. (S.nHooksBeforeSetup or 0))
	hookClass("at Setup")
	R.AddAction("x18-run", "X18: run the save tests", function(sWhere) startRun(sWhere) end)
	R.AddTick("x18", tick)
	R.AddShutdown("x18", function() quitReport("1 OnPrepareToShutdown") end)
end

local Entry = {
	Setup = function()
		local bOk, sErr = pcall(setup)
		if not bOk then
			report("setup", "fail", tostring(sErr))
		end
	end,
	SavePlayer = function()
		pcall(onSavePlayerHook)
	end,
	Shutdown = function()
		if S.bSetup then
			pcall(quitReport, "2 Shutdown hook")
		end
	end,
}

Pack.AddContentToCall = function(tContentToCall)
	if S.bEntryAdded then
		return
	end
	S.bEntryAdded = true
	pcall(table.insert, tContentToCall, Entry)
end
