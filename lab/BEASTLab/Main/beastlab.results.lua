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
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local tostring = global.tostring
local type     = global.type
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table

local Results = module(...)

Results.VERSION = "0.1.1"

local MAX_ENTRIES = 400
local MAX_TEST = 40
local MAX_CHECK = 80
local MAX_DETAIL = 400

local tEntries = {}   -- in the order first reported
local tByKey = {}
local nVersion = 0
local nDropped = 0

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

Results.Report = function(sTest, sCheck, sStatus, vDetail)
	pcall(function()
		local sT = clean(sTest, MAX_TEST)
		local sC = clean(sCheck, MAX_CHECK)
		local sKey = sT .. "\t" .. sC
		local t = tByKey[sKey]
		if t == nil then
			if #tEntries >= MAX_ENTRIES then
				nDropped = nDropped + 1
				nVersion = nVersion + 1
				return
			end
			t = { sTest = sT, sCheck = sC, n = 0 }
			tEntries[#tEntries + 1] = t
			tByKey[sKey] = t
		end
		t.sStatus = (sStatus == "ok" or sStatus == "fail") and sStatus or "info"
		t.sDetail = clean(vDetail, MAX_DETAIL)
		t.nTime = now()
		if t.sStatus ~= "info" then
			t.n = t.n + 1
		end
		nVersion = nVersion + 1
	end)
end

-- changes on every report: the page asks again only when it differs
Results.Version = function()
	return nVersion
end

Results.Counts = function()
	local tCount = { ok = 0, fail = 0, info = 0 }
	for _, t in ipairs(tEntries) do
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
	for _, t in ipairs(tEntries) do
		tLines[#tLines + 1] = table.concat({ timeText(t.nTime), t.sTest, t.sCheck, t.sStatus, tostring(t.n), t.sDetail }, "\t")
	end
	if nDropped > 0 then
		tLines[#tLines + 1] = table.concat({ timeText(now()), "lab", "store full", "fail", "1", nDropped .. " reports dropped" }, "\t")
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
			.. #tEntries .. " checks: " .. tCount.ok .. " ok, " .. tCount.fail .. " fail, " .. tCount.info .. " info",
		"time | test | check | status | detail",
	}
	for _, t in ipairs(tEntries) do
		local sRepeats = t.n > 1 and (" (x" .. t.n .. ")") or ""
		tLines[#tLines + 1] = timeText(t.nTime) .. " | " .. t.sTest .. " | " .. t.sCheck .. " | " .. t.sStatus .. " | " .. t.sDetail .. sRepeats
	end
	if nDropped > 0 then
		tLines[#tLines + 1] = "store full: " .. nDropped .. " reports dropped"
	end
	return table.concat(tLines, "\n") .. "\n"
end
