-----------------------------------------------------------------------
--  Database.SpeedTestLuaDatabase  (session S9, experiments X14 and X15)
--
--  X14: is it faster for a page to read animal data from the screen's
--  DataStore or to get it from Lua? X15: which Lua-to-page format is
--  cheapest? (docs/2026-12-01 Initial Spec.md 4.17, 5.4, X14, X15.)
--
--  The test runs on the lab's own pages (the game's hub and park pages
--  plus the lab's panel), driven by this pack's page script
--  (js/mods/speedtest/page.js, imported by the lab's panel, BEASTLab
--  0.5.0). One panel button, "X14/X15: run the speed tests", starts a
--  run where it was pressed. The page script then works through the
--  cases, for 50, 250, 1,000 and 2,500 made-up animals shaped like the
--  Storage list's rows (17 fields and 4 genes, as PZ2QoL reads them):
--    screen-each   Lua writes the animals into a DataStore list; the page
--                  reads every field with DataStore.getValue
--    screen-batch  the same list, one DataStore.getValues per row
--    json          the page asks; Lua encodes one JSON string and sends it
--    chunks        the same JSON in 12,000-character events (PZ2QoL's Kin)
--    table         the page asks; Lua sends the Lua table itself
--                  (TriggerEventAtNextAdvance carries tables)
--  The page times each read or ask until the data is in a page object,
--  and the longest page frame; this file times the DataStore writes, the
--  encoding, the send calls and the longest Lua frame, and reports one
--  line per case. With no run going, the page also times reading the
--  game's own Storage, Market and park Animals lists when they show.
--
--  The animals are made up; nothing is written to saves or the profile.
--  The DataStore list lives under "beastSpeedTest" and is deleted when a
--  run ends, is stopped or the game quits.
--  0.1.1 (review of PR #9): the JSON size a table case reports is counted
--  at the size's write, outside every case window (0.1.0 counted it in
--  the first table trial, so ~27 ms of encoding fell in that case's
--  longest frame); an interrupted run deletes its list. Uninstall: delete Win64\ovldata\SpeedTest while the game is
--  closed.
-----------------------------------------------------------------------
local global    = _G
local api       = global.api
local pcall     = global.pcall
local type      = global.type
local tostring  = global.tostring
local tonumber  = global.tonumber
local ipairs    = global.ipairs
local pairs     = global.pairs
local next      = global.next
local string    = global.string
local table     = global.table
local math      = global.math
local coroutine = global.coroutine

-- After module(...), bare global names resolve in the module table, not
-- _G (spec 2.56): every global this file uses is a local above. A Lua
-- error at this file's top level crashes the game at start-up (2.55).
local Pack = module(...)

local VERSION      = "0.1.1"
local PACK         = "SpeedTest"
local OVERLAY_NAME = PACK .. "UI"
local OVERLAY_PATH = PACK .. "/UI/" .. PACK .. "UI"
local PAGE_SCRIPT  = "/js/mods/speedtest/page.js"
local ROOT         = "beastSpeedTest"   -- the DataStore context the screen cases use
local MAX_N        = 2500
local CHUNK        = 12000              -- characters per chunk event (PZ2QoL's Kin)
local RUN_MAX      = 600                -- seconds; a run with no end by then is dropped

-- Kept in a global table: a module file can run more than once during
-- start-up (spec 2.46), and a second run must not start over.
local S = global.SpeedTestState
if type(S) ~= "table" then
	S = { sOverlay = "none", bEntryAdded = false, bSetup = false, bScript = false, nFileRuns = 0,
		nRun = 0, run = nil, tCases = {}, tSets = {}, tAll = {}, win = nil, tLastTick = nil }
	global.SpeedTestState = S
end
S.nFileRuns = S.nFileRuns + 1
S.tBytes = S.tBytes or {}       -- JSON size per size of set, counted outside the cases

-----------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------
local function trace(sMsg)
	pcall(function() api.debug.Trace("[SpeedTest] " .. sMsg) end)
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

local function report(sTest, sCheck, sStatus, vDetail)
	local R = results()
	if R ~= nil then
		R.Report(sTest, sCheck, sStatus, vDetail)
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

local function canYield()
	local co, bMain = coroutine.running()
	return co ~= nil and not bMain
end

local function clean(v, nMax)
	local s = (string.gsub(tostring(v == nil and "" or v), "[^\32-\126]", "?"))
	if #s > nMax then
		s = string.sub(s, 1, nMax) .. "~"
	end
	return s
end

-- the event's argument, split at "|"
local function fields(sArg)
	local t = {}
	for s in string.gmatch(tostring(sArg or "") .. "|", "([^|]*)|") do
		t[#t + 1] = s
	end
	return t
end

-- median and max of a list of numbers, as "m/x" (ms, one decimal)
local function spreadText(t)
	if #t == 0 then
		return "-"
	end
	local c = {}
	for i, v in ipairs(t) do
		c[i] = v
	end
	table.sort(c)
	return string.format("%.1f/%.1f", c[(#c + 1) // 2], c[#c])
end

-- All results to the clipboard, so a crash or quit leaves them there.
local function copyAll(sStamp)
	local R = results()
	if R == nil or type(R.CopyText) ~= "function" then
		return
	end
	pcall(function() api.input.CopyToClipboard(R.CopyText(sStamp)) end)
end

local function send(sWhere, sEvent, ...)
	local R = results()
	if R == nil or type(R.SendToPage) ~= "function" then
		return false
	end
	return R.SendToPage(sWhere, sEvent, ...)
end

-----------------------------------------------------------------------
-- Overlay: loaded in Setup, mapped from the tick once it has loaded,
-- then the page script goes on the lab's list (WindowTest's recipe)
-----------------------------------------------------------------------
local function loadOverlay()
	local bOk, sErr = pcall(api.ui2.LoadOverlay, OVERLAY_NAME, OVERLAY_PATH)
	if bOk then
		S.sOverlay = "loading"
		S.nOverlayAsked = now()
	else
		S.sOverlay = "failed"
		report("X14", "overlay", "fail", "LoadOverlay failed in Setup: " .. tostring(sErr))
	end
end

local function tryMap()
	if S.sOverlay ~= "loading" then
		return S.sOverlay == "mapped"
	end
	local bOk, bLoaded = pcall(api.ui2.IsOverlayLoaded, OVERLAY_NAME)
	if not bOk or not bLoaded then
		return false
	end
	local bMapped, sErr = pcall(api.ui2.MapResources, OVERLAY_NAME)
	if not bMapped then
		S.sOverlay = "failed"
		report("X14", "overlay", "fail", "MapResources failed: " .. tostring(sErr))
		return false
	end
	S.sOverlay = "mapped"
	report("X14", "overlay", "ok", string.format("mapped at %s, %.1f s after the load was asked", timeText(), now() - (S.nOverlayAsked or 0)))
	return true
end

local function unloadOverlay()
	if S.sOverlay ~= "mapped" and S.sOverlay ~= "loading" then
		return
	end
	pcall(api.ui2.UnmapResources, OVERLAY_NAME)
	local nFrames = 0
	if canYield() then
		while nFrames < 300 do
			local bOk, bDone = pcall(api.ui2.AreResourcesUnmapped, OVERLAY_NAME)
			if not bOk or bDone then
				break
			end
			nFrames = nFrames + 1
			coroutine.yield()
		end
	end
	pcall(api.ui2.UnloadOverlay, OVERLAY_NAME)
	S.sOverlay = "unloaded"
end

-----------------------------------------------------------------------
-- The made-up animals: the Storage list's row fields as PZ2QoL reads
-- them (game.js readAnimal), genes under "genetics"
-----------------------------------------------------------------------
local SPECIES = { "Common Warthog", "Thomson's Gazelle", "Meerkat", "African Wild Dog", "Springbok", "Plains Zebra", "Ostrich", "Aardvark" }
local RATINGS = { "none", "bronze", "silver", "gold" }
local GENES = { "size", "longevity", "fertility", "immunity" }

local function makeAnimal(i)
	return {
		id = 100000 + i,
		name = "Animal " .. i,
		species = SPECIES[(i % #SPECIES) + 1],
		gender = (i % 2 == 0) and "female" or "male",
		maturity = (i % 3 == 0) and "juvenile" or "adult",
		isShoal = false,
		isExhibit = (i % 17 == 0),
		isPregnant = (i % 11 == 0),
		isAlpha = (i % 13 == 0),
		storageTag = "tag" .. (i % 5),
		auctionPrice = 1000 + (i * 37) % 9000,
		auctionIsConservationCredits = (i % 4 == 0),
		auctionTimerSeconds = (i * 7) % 86400,
		isMoving = false,
		ratings = RATINGS[(i % 4) + 1],
		colormorphLabel = (i % 9 == 0) and "[ColourMorph_Leucistic]" or "",
		source = "storage",
		genetics = {
			size = ((i * 7) % 101) / 100,
			longevity = ((i * 11) % 101) / 100,
			fertility = ((i * 13) % 101) / 100,
			immunity = ((i * 17) % 101) / 100,
		},
	}
end

-- the first n animals, as a Lua array a mod already holds (made once)
local function animalsFor(n)
	local t = S.tSets[n]
	if t ~= nil then
		return t
	end
	for i = #S.tAll + 1, n do
		S.tAll[i] = makeAnimal(i)
	end
	t = {}
	for i = 1, n do
		t[i] = S.tAll[i]
	end
	S.tSets[n] = t
	return t
end

-- the page checks this against the ids it got
local function idSum(n)
	return 100000 * n + n * (n + 1) // 2
end

local function clampN(v)
	local n = math.floor(tonumber(v) or 0)
	if n < 1 then
		return 1
	end
	return n > MAX_N and MAX_N or n
end

-----------------------------------------------------------------------
-- JSON, as a mod would write it: any Lua value, ASCII only (other bytes
-- as \u00XX, as PZ2QoL does)
-----------------------------------------------------------------------
local function escapeChar(c)
	return string.format("\\u%04x", string.byte(c))
end

local function quote(s)
	return '"' .. (string.gsub(s, '[%c"\\\128-\255]', escapeChar)) .. '"'
end

local function encodeInto(v, tOut)
	local sType = type(v)
	if sType == "string" then
		tOut[#tOut + 1] = quote(v)
	elseif sType == "number" then
		if math.type(v) == "integer" then
			tOut[#tOut + 1] = string.format("%d", v)
		elseif v ~= v or v == math.huge or v == -math.huge then
			tOut[#tOut + 1] = "null"
		else
			tOut[#tOut + 1] = string.format("%.14g", v)
		end
	elseif sType == "boolean" then
		tOut[#tOut + 1] = v and "true" or "false"
	elseif sType == "table" then
		local n = #v
		if n > 0 or next(v) == nil then
			tOut[#tOut + 1] = "["
			for i = 1, n do
				if i > 1 then
					tOut[#tOut + 1] = ","
				end
				encodeInto(v[i], tOut)
			end
			tOut[#tOut + 1] = "]"
		else
			tOut[#tOut + 1] = "{"
			local bFirst = true
			for k, x in pairs(v) do
				if not bFirst then
					tOut[#tOut + 1] = ","
				end
				bFirst = false
				tOut[#tOut + 1] = quote(tostring(k)) .. ":"
				encodeInto(x, tOut)
			end
			tOut[#tOut + 1] = "}"
		end
	else
		tOut[#tOut + 1] = "null"
	end
end

local function encode(v)
	local tOut = {}
	encodeInto(v, tOut)
	return table.concat(tOut)
end

-----------------------------------------------------------------------
-- The DataStore list the screen cases read: one row per animal, made
-- the way the game makes rows (CreateDataStoreContext with the row's
-- fields), genes as child contexts "genetics/<gene>" with a "value"
-----------------------------------------------------------------------
local function deleteList()
	local ui2 = api.ui2
	local tStart = perfNow()
	pcall(function() ui2.DeleteDataStoreContext(ui2.GetDataStoreContext(ROOT, "list")) end)
	S.bList = false
	return perfDiffMs(perfNow(), tStart)
end

local function writeList(n)
	local ui2 = api.ui2
	local nDelete = deleteList()
	local tStart = perfNow()
	local listCtx = ui2.GetDataStoreContext(ROOT, "list")
	S.bList = true
	local tSet = animalsFor(n)
	for i = 1, n do
		local a = tSet[i]
		local tRow = {}
		for k, v in pairs(a) do
			if k ~= "genetics" then
				tRow[k] = v
			end
		end
		local rowCtx = ui2.CreateDataStoreContext(tRow, listCtx, "a" .. i)
		local genCtx = ui2.GetDataStoreContext(rowCtx, "genetics")
		for _, sGene in ipairs(GENES) do
			ui2.CreateDataStoreContext({ value = a.genetics[sGene] }, genCtx, sGene)
		end
	end
	return perfDiffMs(perfNow(), tStart), nDelete
end

-----------------------------------------------------------------------
-- Per-case numbers from this side, merged with the page's in one report
-----------------------------------------------------------------------
local function caseKey(sRun, sCase)
	return sRun .. "|" .. sCase
end

local function caseStats(sRun, sCase)
	local sKey = caseKey(sRun, sCase)
	local c = S.tCases[sKey]
	if c == nil then
		c = { tEncode = {}, tSend = {}, nSendFails = 0, nBytes = nil, nChunks = nil, nWrite = nil, nDelete = nil, sWriteErr = nil }
		S.tCases[sKey] = c
	end
	return c
end

local function luaText(c, w)
	local tParts = {}
	if c.nWrite ~= nil then
		tParts[#tParts + 1] = string.format("Lua write %.1f ms (delete %.1f ms)", c.nWrite, c.nDelete or 0)
	end
	if c.sWriteErr ~= nil then
		tParts[#tParts + 1] = "write failed: " .. c.sWriteErr
	end
	if #c.tEncode > 0 then
		tParts[#tParts + 1] = "Lua encode " .. spreadText(c.tEncode) .. " ms, send call " .. spreadText(c.tSend) .. " ms"
			.. (c.nChunks and (" (" .. c.nChunks .. " chunks)") or "")
	end
	if c.nBytes ~= nil then
		tParts[#tParts + 1] = string.format("JSON %.0f KB", c.nBytes / 1024)
	end
	if c.nSendFails > 0 then
		tParts[#tParts + 1] = c.nSendFails .. " sends failed"
	end
	if w ~= nil then
		tParts[#tParts + 1] = string.format("longest Lua frame %.0f ms (quiet %.0f ms)", w.nMax, w.nQuietMax or 0)
	end
	return table.concat(tParts, "; ")
end

-----------------------------------------------------------------------
-- Page events (the lab passes them in: Results.AddPageEvent). Each has
-- one string argument, fields split by "|", the run number first.
-- Answers go back with Results.SendToPage.
-----------------------------------------------------------------------
local function currentRun(sRun, sWhere)
	local r = S.run
	return r ~= nil and tostring(r.n) == sRun and r.sWhere == sWhere
end

-- "run|N": write the list for the screen cases
local function onWrite(sWhere, sArg)
	local f = fields(sArg)
	if not currentRun(f[1], sWhere) then
		return
	end
	local n = clampN(f[2])
	local c = caseStats(f[1], f[3] or ("screen-each " .. n))
	local bOk, nWrite, nDelete = pcall(writeList, n)
	-- the set's JSON size, for the reports: counted here, before this
	-- size's cases and outside their windows, never inside a table case
	if S.tBytes[n] == nil then
		pcall(function() S.tBytes[n] = #encode(animalsFor(n)) end)
	end
	if bOk then
		c.nWrite, c.nDelete = nWrite, nDelete
		send(sWhere, "SpeedTest_Written", f[1], n, nWrite)
	else
		c.sWriteErr = clean(nWrite, 120)
		send(sWhere, "SpeedTest_Written", f[1], n, -1, c.sWriteErr)
	end
end

-- "run|trial|N|format|case": send the first N animals in that format
local function onAsk(sWhere, sArg)
	local f = fields(sArg)
	if not currentRun(f[1], sWhere) then
		return
	end
	local sTrial, n, sFormat, sCase = f[2], clampN(f[3]), f[4], f[5] or ""
	local c = caseStats(f[1], sCase)
	local tSet = animalsFor(n)
	local nCheck = idSum(n)
	local tStart, nEncode, bSent
	if sFormat == "table" then
		c.nBytes = S.tBytes[n]
		nEncode = 0
		tStart = perfNow()
		bSent = send(sWhere, "SpeedTest_Table", sTrial, nCheck, tSet)
	else
		tStart = perfNow()
		local sJson = encode(tSet)
		local tParts = nil
		if sFormat == "chunks" then
			tParts = {}
			for i = 1, math.max(1, math.ceil(#sJson / CHUNK)) do
				tParts[i] = string.sub(sJson, (i - 1) * CHUNK + 1, i * CHUNK)
			end
		end
		nEncode = perfDiffMs(perfNow(), tStart)
		c.nBytes = #sJson
		S.tBytes[n] = #sJson
		tStart = perfNow()
		if tParts == nil then
			bSent = send(sWhere, "SpeedTest_Json", sTrial, nCheck, sJson)
		else
			bSent = true
			for i, sPart in ipairs(tParts) do
				bSent = send(sWhere, "SpeedTest_Chunk", sTrial, nCheck, i, #tParts, sPart) and bSent
			end
			c.nChunks = #tParts
		end
	end
	c.tEncode[#c.tEncode + 1] = nEncode
	c.tSend[#c.tSend + 1] = perfDiffMs(perfNow(), tStart)
	if not bSent then
		c.nSendFails = c.nSendFails + 1
	end
end

-- "run|case|phase": the page's quiet time before a case, then the case;
-- the tick keeps the longest Lua frame of each
local function onWin(sWhere, sArg)
	local f = fields(sArg)
	if not currentRun(f[1], sWhere) then
		return
	end
	local w = S.win
	if f[3] == "case" and w ~= nil and w.sCase == f[2] then
		w.nQuietMax = w.nMax
		w.nMax = 0
		w.sPhase = "case"
	else
		S.win = { sCase = f[2], sPhase = "quiet", nMax = 0, nQuietMax = nil }
	end
end

-- "run|case|status|page text": the case is done; one line with both sides
local function onCase(sWhere, sArg)
	local f = fields(sArg)
	if not currentRun(f[1], sWhere) then
		return
	end
	local sCase = f[2]
	local w = (S.win ~= nil and S.win.sCase == sCase) and S.win or nil
	S.win = nil
	local c = caseStats(f[1], sCase)
	local sStatus = (f[3] == "ok" or f[3] == "fail") and f[3] or "info"
	local sTest = string.find(sCase, "^screen") and "X14" or "X15"
	local sPage = table.concat(f, "|", 4)
	report(sTest, sCase .. " (" .. sWhere .. ")", sStatus, sPage .. "; " .. luaText(c, w))
	S.tCases[caseKey(f[1], sCase)] = nil
end

-- "stamp": results to the clipboard before a case that may stop the game
local function onCopy(sWhere, sArg)
	copyAll("X14 " .. clean(sArg, 60) .. " (" .. sWhere .. ")")
end

-- "run|status|text": the page finished the run
local function onDone(sWhere, sArg)
	local f = fields(sArg)
	if not currentRun(f[1], sWhere) then
		return
	end
	local r = S.run
	S.run = nil
	S.win = nil
	local nDelete = deleteList()
	local sStatus = f[2] == "ok" and "ok" or "fail"
	report("X14", "run (" .. sWhere .. ")", sStatus, string.format("run #%d: %s; done at %s (%.0f s); list deleted (%.1f ms); press Copy results",
		r.n, table.concat(f, "|", 3), timeText(), now() - r.nStarted, nDelete))
	copyAll("X14 run (" .. sWhere .. ") ended")
end

-----------------------------------------------------------------------
-- The panel button
-----------------------------------------------------------------------
local function startRun(sWhere)
	if sWhere ~= "hub" and sWhere ~= "park" then
		report("X14", "run", "fail", "pressed on the " .. tostring(sWhere) .. " page: run it on the main menu or in a park")
		return
	end
	if not S.bScript then
		report("X14", "run (" .. sWhere .. ")", "fail", "the page script isn't ready (overlay " .. S.sOverlay .. "); wait a few seconds and press again")
		return
	end
	local r = S.run
	if r ~= nil and now() - r.nStarted < RUN_MAX then
		report("X14", "run (" .. r.sWhere .. ")", "info", "run #" .. r.n .. " still going; click at " .. timeText() .. " ignored")
		return
	end
	S.nRun = S.nRun + 1
	S.run = { n = S.nRun, sWhere = sWhere, sWorld = worldName(), nStarted = now() }
	S.tCases = {}
	S.win = nil
	if not send(sWhere, "SpeedTest_Start", tostring(S.nRun)) then
		S.run = nil
		report("X14", "run (" .. sWhere .. ")", "fail", "no lab page listening on the " .. sWhere .. " page")
		return
	end
	report("X14", "run (" .. sWhere .. ")", "info", "run #" .. S.nRun .. " started at " .. timeText() .. " (world " .. S.run.sWorld
		.. "); takes about a minute; leave the screen alone")
end

-----------------------------------------------------------------------
-- The tick (the lab's, every frame): overlay, frame times, a world change
-----------------------------------------------------------------------
local function tick()
	local tNow = perfNow()
	local nFrameMs = S.tLastTick ~= nil and perfDiffMs(tNow, S.tLastTick) or 0
	S.tLastTick = tNow
	if S.sOverlay == "loading" then
		tryMap()
	end
	if S.sOverlay == "mapped" and not S.bScript then
		local R = results()
		if R ~= nil and type(R.AddPageScript) == "function" and R.AddPageScript(PAGE_SCRIPT) then
			S.bScript = true
			report("X14", "page script", "info", "on the lab's list at " .. timeText() .. "; the panel imports it")
		end
	end
	local w = S.win
	if w ~= nil and nFrameMs > w.nMax then
		w.nMax = nFrameMs
	end
	local r = S.run
	if r ~= nil then
		if worldName() ~= r.sWorld then
			S.run = nil
			S.win = nil
			if S.bList then
				deleteList()
			end
			report("X14", "run (" .. r.sWhere .. ")", "fail", "run #" .. r.n .. " interrupted at " .. timeText() .. ": the world changed from "
				.. r.sWorld .. " to " .. worldName() .. "; press the button again")
			send(r.sWhere, "SpeedTest_Stop", tostring(r.n))
		elseif now() - r.nStarted > RUN_MAX then
			S.run = nil
			S.win = nil
			if S.bList then
				deleteList()
			end
			report("X14", "run (" .. r.sWhere .. ")", "fail", "run #" .. r.n .. " had no end after " .. RUN_MAX .. " s; dropped")
			send(r.sWhere, "SpeedTest_Stop", tostring(r.n))
		end
	end
end

-----------------------------------------------------------------------
-- Registration: a small entry in the game's hook list (spec 4.1) with
-- Setup (after every pack has joined, 2.35)
-----------------------------------------------------------------------
local function setup()
	if S.bSetup then
		return
	end
	S.bSetup = true
	local R = results()
	if R == nil or type(R.AddPageScript) ~= "function" or type(R.AddPageEvent) ~= "function" then
		trace("needs BEASTLab 0.5.0 or newer; doing nothing")
		if R ~= nil then
			R.Report("X14", "setup", "fail", "BEASTLab " .. tostring(R.VERSION) .. " has no page services: needs 0.5.0")
		end
		return
	end
	report("X14", "setup", "ok", "SpeedTest " .. VERSION .. ": Setup at " .. timeText() .. " (world " .. worldName() .. "); file ran "
		.. S.nFileRuns .. " time(s)")
	loadOverlay()
	R.AddPageEvent("SpeedTest_Write", onWrite)
	R.AddPageEvent("SpeedTest_Ask", onAsk)
	R.AddPageEvent("SpeedTest_Win", onWin)
	R.AddPageEvent("SpeedTest_Case", onCase)
	R.AddPageEvent("SpeedTest_Copy", onCopy)
	R.AddPageEvent("SpeedTest_Done", onDone)
	R.AddAction("x14-run", "X14/X15: run the speed tests", function(sWhere) startRun(sWhere) end)
	R.AddTick("x14", tick)
	R.AddShutdown("x14", function()
		if S.bList then
			pcall(deleteList)
		end
		unloadOverlay()
	end)
end

local Entry = {
	Setup = function()
		local bOk, sErr = pcall(setup)
		if not bOk then
			report("X14", "setup", "fail", tostring(sErr))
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
