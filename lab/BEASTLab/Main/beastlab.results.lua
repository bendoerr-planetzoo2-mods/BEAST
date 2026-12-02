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
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local tostring = global.tostring
local tonumber = global.tonumber
local type     = global.type
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table

local Results = module(...)

Results.VERSION = "0.3.0.1"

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

-- For the panel: one entry per line, fields split by tabs:
-- time, test, check, status, repeats, detail.
Results.PageText = function()
	local tLines = {}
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
