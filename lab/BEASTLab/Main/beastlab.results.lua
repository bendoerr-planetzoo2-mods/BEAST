-----------------------------------------------------------------------
--  BEASTLab.Results
--
--  The store BEAST's test packs report into (docs/2026-12-01 Phase 0
--  prep.md 2.1). The game runs one Lua state from start to exit, so the
--  results survive every hub and park switch until the game closes.
--
--    local Results = tryrequire("BEASTLab.Results")
--    if Results then
--        Results.Report("X7", "registration", "ok", "2 mods collected in Setup")
--    end
--
--  Report(test, check, status, detail): status "ok", "fail" or "info"
--  (anything else counts as "info"). A later report of the same test and
--  check replaces the earlier one in place. The repeat count ("x3") counts
--  only ok and fail reports, so an "info" progress step before the result
--  doesn't look like a second run. Never raises.
--
--  ReportFromPage(test, check, status, detail): the same, for lines from a
--  page (the BEASTLab_Report event). Pages send each line again for a few
--  seconds in case the first send came before the lab listened, so a line
--  identical to the stored one is not counted again there. Lua reports
--  always count: a hook applied twice must show as "x2".
--
--  Services for test packs (0.4.0), from their Setup hook on (spec 2.48).
--  The same id registered again replaces the earlier entry (a module file
--  can run again, spec 2.46). None of them raises.
--    AddAction(id, label, fnRun): a button on the panel. A click queues
--      fnRun(where) ("hub" or "park"); it runs on the next game frame
--      from the lab's tick, never inside the page's event callback
--      (destroying a view inside a view callback deadlocks the UI).
--    AddTick(id, fnTick): fnTick() on every game frame, from the lab's
--      tick (Game.GameScript.OnAdvance); switched off after 3 errors.
--    AddShutdown(id, fnShutdown): runs when the game prepares to shut
--      down (inside OnPrepareToShutdown), before the lab unmaps its own
--      overlay. It may yield. For unmapping a pack's overlay; never
--      destroy a view in it, nor leave one alive into it (spec 2.62).
--      A pack's views go right after the game's hub page shuts down
--      (2.64; WindowTest 0.3.0 wraps FrontEndUI's Shutdown for this).
--
--  Page services (0.5.0), for test packs with code on the lab's pages:
--    AddPageScript(path): a script the panel imports on every lab page
--      (hub and park), e.g. "/js/mods/speedtest/page.js". The pack's own
--      overlay must be mapped first, so add it once mapped. Paths are
--      only added, never removed; each page imports each path once.
--    AddPageEvent(event, fnHandler): the lab listens for this page event
--      on every lab page, once per page object, and calls
--      fnHandler(where, arg) with the event's one argument (a string),
--      inside the event callback: keep it short, and never destroy a
--      view there.
--    SendToPage(where, event, ...): a Lua-to-page event to the latest lab
--      page in that place ("hub" or "park"); it arrives a frame or more
--      later (TriggerEventAtNextAdvance). False if no page listens there,
--      or the game has shut that page down (its view is gone: the page is
--      then forgotten, 0.5.1).
-----------------------------------------------------------------------
local global   = _G
local setmetatable = global.setmetatable
local api      = global.api
local pcall    = global.pcall
local tostring = global.tostring
local tonumber = global.tonumber
local type     = global.type
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table

local Results = module(...)

Results.VERSION = "0.5.2"

local MAX_ENTRIES = 400
local MAX_TEST = 40
local MAX_CHECK = 80
local MAX_DETAIL = 400

-- The store lives in a global table, not in this file's locals: in
-- session S2 this module's file ran more than once during start-up
-- (at a different moment each start), and each run began an empty
-- store, losing what packs that start before the lab had reported.
-- A rerun now keeps the store and is counted (S.tLoads).
local S = global.BEASTLabStore
if type(S) ~= "table" then
	S = { tEntries = {}, tByKey = {}, nVersion = 0, nDropped = 0, tLoads = {} }
	global.BEASTLabStore = S
end
S.tActions = S.tActions or {}
S.tQueued = S.tQueued or {}
S.tTicks = S.tTicks or {}
S.tShutdowns = S.tShutdowns or {}
S.tPageScripts = S.tPageScripts or {}
S.tPageEvents = S.tPageEvents or {}
S.nPageEvents = S.nPageEvents or 0
-- the page objects by place, held weakly (0.5.2): the lab must never keep
-- a page the game has dropped (S9 and S11 crashed at the quit from a park
-- with 0.5.0 and 0.5.1, which held them strongly; S8's 0.4.0 didn't)
S.tPages = S.tPages or setmetatable({}, { __mode = "v" })

-- seconds since the game started (the Lua side has no clock time: no os.date)
local function now()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	if bOk and type(n) == "number" then
		return n
	end
	return 0
end

-- one line of printable ASCII: no tabs or line ends, so the page can split it
local function clean(v, nMax)
	local s = v == nil and "" or tostring(v)
	s = (string.gsub(s, "%c", " "))
	s = (string.gsub(s, "[^\32-\126]", "?"))
	if #s > nMax then
		s = string.sub(s, 1, nMax) .. "~"
	end
	return s
end

-- nTime (optional): when the report was made, for reports replayed from
-- the queue (database.beastlabluadatabase.lua); one not newer than the
-- line already stored is skipped (on a tie the stored line stays: it
-- reached the store first). A defence: in game a pack queues only when
-- the lab's module can't be loaded, so a stored line seldom exists.
local function store(sTest, sCheck, sStatus, vDetail, nTime, bResent)
	pcall(function()
		local sT = clean(sTest, MAX_TEST)
		local sC = clean(sCheck, MAX_CHECK)
		local sKey = sT .. "\t" .. sC
		local t = S.tByKey[sKey]
		if t ~= nil and type(nTime) == "number" and t.nTime ~= nil and t.nTime >= nTime then
			return
		end
		if t == nil then
			if #S.tEntries >= MAX_ENTRIES then
				S.nDropped = S.nDropped + 1
				S.nVersion = S.nVersion + 1
				return
			end
			t = { sTest = sT, sCheck = sC, n = 0 }
			S.tEntries[#S.tEntries + 1] = t
			S.tByKey[sKey] = t
		end
		local sNewStatus = (sStatus == "ok" or sStatus == "fail") and sStatus or "info"
		local sNewDetail = clean(vDetail, MAX_DETAIL)
		-- the same line sent again by a page (in case it was early) is not a repeat
		if bResent and t.n > 0 and t.sStatus == sNewStatus and t.sDetail == sNewDetail then
			return
		end
		t.sStatus = sNewStatus
		t.sDetail = sNewDetail
		t.nTime = type(nTime) == "number" and nTime or now()
		if t.sStatus ~= "info" then
			t.n = t.n + 1
		end
		S.nVersion = S.nVersion + 1
	end)
end

Results.Report = function(sTest, sCheck, sStatus, vDetail, nTime)
	store(sTest, sCheck, sStatus, vDetail, nTime, false)
end

Results.ReportFromPage = function(sTest, sCheck, sStatus, vDetail)
	store(sTest, sCheck, sStatus, vDetail, nil, true)
end

-- changes on every report: the page asks again only when it differs
Results.Version = function()
	return S.nVersion
end

Results.Counts = function()
	local tCount = { ok = 0, fail = 0, info = 0 }
	for _, t in ipairs(S.tEntries) do
		tCount[t.sStatus] = tCount[t.sStatus] + 1
	end
	return tCount
end

local function timeText(n)
	return string.format("%.1fs", n or 0)
end

-----------------------------------------------------------------------
-- Services for test packs: panel actions, a per-frame tick, shutdown
-----------------------------------------------------------------------
local function upsert(tList, tItem)
	for i, t in ipairs(tList) do
		if t.sId == tItem.sId then
			tList[i] = tItem
			return
		end
	end
	tList[#tList + 1] = tItem
end

Results.AddAction = function(sId, sLabel, fnRun)
	if type(sId) ~= "string" or type(fnRun) ~= "function" then
		return false
	end
	local bOk = pcall(function()
		upsert(S.tActions, { sId = clean(sId, 40), sLabel = clean(sLabel or sId, 40), fnRun = fnRun, nClicks = 0 })
		S.nVersion = S.nVersion + 1
	end)
	return bOk
end

-- From the page (the BEASTLab_Action event): queue the action's function
-- for the next frame and record the click.
Results.QueueAction = function(sId, sWhere)
	local bQueued = false
	pcall(function()
		local sKey = clean(sId, 40)
		for _, t in ipairs(S.tActions) do
			if t.sId == sKey then
				t.nClicks = t.nClicks + 1
				S.tQueued[#S.tQueued + 1] = { tAction = t, sWhere = clean(sWhere, 20) }
				store("lab", "action " .. t.sId, "info", "clicked " .. t.nClicks .. " time(s); last on the "
					.. clean(sWhere, 20) .. " page at " .. timeText(now()), nil, false)
				bQueued = true
				return
			end
		end
		store("lab", "action " .. sKey, "fail", "clicked, but no test pack registered it", nil, false)
	end)
	return bQueued
end

Results.AddTick = function(sId, fnTick)
	if type(sId) ~= "string" or type(fnTick) ~= "function" then
		return false
	end
	return (pcall(upsert, S.tTicks, { sId = clean(sId, 40), fnTick = fnTick, nErrors = 0, bOff = false }))
end

Results.AddShutdown = function(sId, fnShutdown)
	if type(sId) ~= "string" or type(fnShutdown) ~= "function" then
		return false
	end
	return (pcall(upsert, S.tShutdowns, { sId = clean(sId, 40), fnShutdown = fnShutdown }))
end

-- The lab's tick calls this on every game frame: queued actions first,
-- then each test pack's tick.
Results.RunFrame = function()
	if #S.tQueued > 0 then
		local tQueued = S.tQueued
		S.tQueued = {}
		for _, q in ipairs(tQueued) do
			local bOk, sErr = pcall(q.tAction.fnRun, q.sWhere)
			if not bOk then
				store("lab", "action " .. q.tAction.sId, "fail", "error: " .. tostring(sErr), nil, false)
			end
		end
	end
	for _, t in ipairs(S.tTicks) do
		if not t.bOff then
			local bOk, sErr = pcall(t.fnTick)
			if not bOk then
				t.nErrors = t.nErrors + 1
				if t.nErrors >= 3 then
					t.bOff = true
					store("lab", "tick " .. t.sId, "fail", "switched off after 3 errors; last: " .. tostring(sErr), nil, false)
				end
			end
		end
	end
end

-- The lab's OnPrepareToShutdown wrapper calls this before it unmaps its
-- own overlay. A function here may yield (pcall allows it in Lua 5.3).
Results.RunShutdowns = function()
	for _, t in ipairs(S.tShutdowns) do
		local bOk, sErr = pcall(t.fnShutdown)
		if not bOk then
			store("lab", "shutdown " .. t.sId, "fail", "error: " .. tostring(sErr), nil, false)
		end
	end
end

-----------------------------------------------------------------------
-- Page services (0.5.0): scripts, events and sends for test packs
-----------------------------------------------------------------------
Results.AddPageScript = function(sPath)
	if type(sPath) ~= "string" or sPath == "" then
		return false
	end
	return (pcall(function()
		local sClean = clean(sPath, 120)
		for _, s in ipairs(S.tPageScripts) do
			if s == sClean then
				return
			end
		end
		S.tPageScripts[#S.tPageScripts + 1] = sClean
	end))
end

-- the scripts, one per line, and how many there are
Results.PageScripts = function()
	return table.concat(S.tPageScripts, "\n"), #S.tPageScripts
end

Results.AddPageEvent = function(sEvent, fnHandler)
	if type(sEvent) ~= "string" or type(fnHandler) ~= "function" then
		return false
	end
	return (pcall(function()
		if S.tPageEvents[sEvent] == nil then
			S.nPageEvents = S.nPageEvents + 1
		end
		S.tPageEvents[sEvent] = fnHandler
	end))
end

-- the events registered so far, and a count that grows with each new one
Results.PageEvents = function()
	local tNames = {}
	for sEvent in global.pairs(S.tPageEvents) do
		tNames[#tNames + 1] = sEvent
	end
	table.sort(tNames)
	return tNames, S.nPageEvents
end

-- From the lab's listener: the handler as registered now (a module file
-- run again replaces it)
Results.HandlePageEvent = function(sEvent, sWhere, sArg)
	local fn = S.tPageEvents[sEvent]
	if type(fn) ~= "function" then
		return
	end
	local bOk, sErr = pcall(fn, sWhere, sArg)
	if not bOk then
		store("lab", "page event " .. tostring(sEvent), "fail", "error: " .. tostring(sErr), nil, false)
	end
end

-- From the lab's page-ready callback: the page object now listening there
Results.SetPage = function(sWhere, oUI)
	S.tPages[clean(sWhere, 20)] = oUI
end

Results.SendToPage = function(sWhere, sEvent, ...)
	local sKey = clean(sWhere, 20)
	local oUI = S.tPages[sKey]
	if type(oUI) ~= "table" or type(oUI.TriggerEventAtNextAdvance) ~= "function" then
		return false
	end
	if oUI.view == nil then
		S.tPages[sKey] = nil
		return false
	end
	return (pcall(oUI.TriggerEventAtNextAdvance, oUI, sEvent, ...))
end

-- For the panel: first the actions, one line each: "#action", id, label;
-- then one entry per line, fields split by tabs:
-- time, test, check, status, repeats, detail.
Results.PageText = function()
	local tLines = {}
	for _, t in ipairs(S.tActions) do
		tLines[#tLines + 1] = "#action\t" .. t.sId .. "\t" .. t.sLabel
	end
	for _, t in ipairs(S.tEntries) do
		tLines[#tLines + 1] = table.concat({ timeText(t.nTime), t.sTest, t.sCheck, t.sStatus, tostring(t.n), t.sDetail }, "\t")
	end
	if S.nDropped > 0 then
		tLines[#tLines + 1] = table.concat({ timeText(now()), "lab", "store full", "fail", "1", S.nDropped .. " reports dropped" }, "\t")
	end
	return table.concat(tLines, "\n")
end

-- For pasting into chat: a header, then one readable line per entry.
-- sStamp: the page's clock time (Lua has none).
Results.CopyText = function(sStamp)
	local tCount = Results.Counts()
	local tLines = {
		"BEAST lab results (BEASTLab " .. Results.VERSION .. ")",
		"Copied " .. clean(sStamp, 40) .. " | game running " .. timeText(now()) .. " | "
			.. #S.tEntries .. " checks: " .. tCount.ok .. " ok, " .. tCount.fail .. " fail, " .. tCount.info .. " info",
		"time | test | check | status | detail",
	}
	for _, t in ipairs(S.tEntries) do
		local sRepeats = t.n > 1 and (" (x" .. t.n .. ")") or ""
		tLines[#tLines + 1] = timeText(t.nTime) .. " | " .. t.sTest .. " | " .. t.sCheck .. " | " .. t.sStatus .. " | " .. t.sDetail .. sRepeats
	end
	if S.nDropped > 0 then
		tLines[#tLines + 1] = "store full: " .. S.nDropped .. " reports dropped"
	end
	return table.concat(tLines, "\n") .. "\n"
end

-- Count this file's runs: when, and how many test packs had started.
S.tLoads[#S.tLoads + 1] = string.format("%.1fs after %d test pack starts", now(), tonumber(global.BEASTTestStarts) or 0)
Results.Report("lab", "results store", #S.tLoads > 1 and "info" or "ok",
	"module file ran " .. #S.tLoads .. (#S.tLoads > 1 and " times (store kept): " or " time: ") .. table.concat(S.tLoads, "; "))
