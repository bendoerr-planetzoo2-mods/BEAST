-----------------------------------------------------------------------
--  Database.FetchTestLuaDatabase  (session S11, experiment X19)
--
--  X19: how long does Lua take to fetch animal data from the game?
--  (docs/2026-12-01 Initial Spec.md X19.) S9 timed Lua sending data it
--  already holds (2.67) and the page reading the screen (2.66); this
--  times the step before: Lua getting the data in the first place.
--
--  One panel button, "X19: time Lua's fetches" (BEASTLab 0.5.1), runs
--  where it was pressed, each measurement 5 times, one per frame, with
--  gaps between:
--    in a park, the animal API calls PZ2QoL's Kin makes (its _Step and
--    _Static): the habitat animals (animalsDataHelpers:
--    GetAllAnimalEntities), their list data (animals:
--    GetUIAnimalListDataForIDs, all at once and in 50s as the game and
--    Kin ask), their genes (animals:GetGenes) and their parents
--    (animals:EntityIDToAnimalGUID, animals:GetParents);
--    in a park or the hub, every game list on screen read from Lua with
--    api.ui2.GetDataStoreContextAsTable, as PZ2QoL's Lister reads them:
--    the park's Animals list, Storage and the Market.
--  GetDataStoreContextAsTable crashed the game natively when PZ2QoL called
--  it while the game rebuilt the Storage list after a sale (PZ2QoL
--  lister.lua): this pack reads a list only when the player presses the
--  button with the list open and still, only a list the game made
--  (GetNoCreateDataStoreContext), and copies the results to the clipboard
--  before its first read.
--
--  0.1.1 (after S11's first starts): the place comes from the game's world,
--  not from the page that was clicked (in S11 the park's clicks came
--  through the hub page's panel), and a later "not on screen" no longer
--  replaces a list's earlier result.
--
--  Reads only; writes nothing to saves, the profile or the DataStore.
--  Uninstall: delete Win64\ovldata\FetchTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local pairs    = global.pairs
local string   = global.string
local table    = global.table
local math     = global.math

-- After module(...), bare global names resolve in the module table, not
-- _G (spec 2.56): every global this file uses is a local above. A Lua
-- error at this file's top level crashes the game at start-up (2.55).
local Pack = module(...)

local VERSION   = "0.1.1"
local TEST      = "X19"
local REPEATS   = 5
local GAP       = 15       -- frames between two measurements
local QUIET     = 30       -- frames of quiet before the first, for the frame baseline
local BATCH     = 50       -- ids per GetUIAnimalListDataForIDs call (the game's and Kin's)
local LISTS = {
	{ sName = "park animals", tPath = { "management", "animals", "animals", "list" } },
	{ sName = "storage", tPath = { "hubAnimalsData", "animalStorageData", "list" } },
	{ sName = "market", tPath = { "hubAnimalsData", "animalMarketData", "list" } },
}

-- Kept in a global table: a module file can run more than once during
-- start-up (spec 2.46), and a second run must not start over.
local S = global.FetchTestState
if type(S) ~= "table" then
	S = { bEntryAdded = false, bSetup = false, nFileRuns = 0, nRun = 0, run = nil, tLastTick = nil, tListOk = {} }
	global.FetchTestState = S
end
S.nFileRuns = S.nFileRuns + 1
S.tListOk = S.tListOk or {}

-----------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------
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

local function clean(v, nMax)
	local s = (string.gsub(tostring(v == nil and "" or v), "[^\32-\126]", "?"))
	if #s > nMax then
		s = string.sub(s, 1, nMax) .. "~"
	end
	return s
end

-- median and max of a list of ms, as "m/x"
local function spreadText(t)
	if #t == 0 then
		return "-"
	end
	local c = {}
	for i, v in ipairs(t) do
		c[i] = v
	end
	table.sort(c)
	return string.format("%.2f/%.2f", c[(#c + 1) // 2], c[#c])
end

local function median(t)
	if #t == 0 then
		return 0
	end
	local c = {}
	for i, v in ipairs(t) do
		c[i] = v
	end
	table.sort(c)
	return c[(#c + 1) // 2]
end

local function usEach(t, n)
	if n == nil or n <= 0 then
		return "-"
	end
	return string.format("%.1f us", median(t) * 1000 / n)
end

local function copyAll(sStamp)
	local R = results()
	if R == nil or type(R.CopyText) ~= "function" then
		return
	end
	pcall(function() api.input.CopyToClipboard(R.CopyText(sStamp)) end)
end

-- time fn() in ms; returns ms, ok, result
local function timed(fn)
	local tStart = perfNow()
	local bOk, v = pcall(fn)
	return perfDiffMs(perfNow(), tStart), bOk, v
end

-----------------------------------------------------------------------
-- The measurements. Each is a list of steps; a step runs in one frame.
-----------------------------------------------------------------------
-- values and nested tables in one row of GetDataStoreContextAsTable, at
-- any depth (a row's genes sit in child contexts)
local function countValues(t, tCount, nDepth)
	for k, v in pairs(t) do
		if type(v) == "table" then
			tCount.nTables = tCount.nTables + 1
			if nDepth < 6 then
				countValues(v, tCount, nDepth + 1)
			end
		else
			tCount.nValues = tCount.nValues + 1
		end
	end
end

local function rowsOf(t)
	local tRows = {}
	for k, v in pairs(t) do
		if type(v) == "table" then
			tRows[#tRows + 1] = { k, v }
		end
	end
	return tRows
end

-- one game list on screen, read from Lua
local function listSteps(r, tList)
	local ui2 = api.ui2
	local bOk, ctx = pcall(ui2.GetNoCreateDataStoreContext, table.unpack(tList.tPath))
	if not bOk or ctx == nil then
		local sCheck = "lua list " .. tList.sName .. " (" .. r.sWhere .. ")"
		if not S.tListOk[sCheck] then
			report(sCheck, "info", "not on screen (the game hasn't made the list): open it and press again to time it")
		end
		return {}
	end
	local m = { tTimes = {}, nRows = nil, sShape = nil, nValues = nil, nTables = nil, nGenes = 0, sErr = nil }
	local tSteps = {}
	tSteps[#tSteps + 1] = function()
		if not r.bCopied then
			r.bCopied = true
			copyAll("X19 before the first list read (" .. r.sWhere .. ")")
		end
	end
	for i = 1, REPEATS do
		tSteps[#tSteps + 1] = function()
			-- the context again, right before the read: the game may have
			-- rebuilt or dropped the list since the button was pressed
			local bNow, ctxNow = pcall(ui2.GetNoCreateDataStoreContext, table.unpack(tList.tPath))
			if not bNow or ctxNow == nil then
				m.sErr = "the list went away during the run"
				return
			end
			local nMs, bRead, t = timed(function() return ui2.GetDataStoreContextAsTable(ctxNow) end)
			if not bRead or type(t) ~= "table" then
				m.sErr = clean(t, 120)
				return
			end
			m.tTimes[#m.tTimes + 1] = nMs
			if i == 1 then
				local tRows = rowsOf(t)
				m.nRows = #tRows
				local tCount = { nValues = 0, nTables = 0 }
				local tKeys = {}
				for j, e in ipairs(tRows) do
					local row = e[2]
					if row.genetics ~= nil or row.geneticsTooltip ~= nil then
						m.nGenes = m.nGenes + 1
					end
					if j == 1 then
						countValues(row, tCount, 1)
						for k in pairs(row) do
							tKeys[#tKeys + 1] = tostring(k)
						end
					end
				end
				table.sort(tKeys)
				m.nValues, m.nTables = tCount.nValues, tCount.nTables
				m.sShape = clean(table.concat(tKeys, ",", 1, math.min(#tKeys, 12)), 160)
			end
		end
	end
	tSteps[#tSteps + 1] = function()
		local sCheck = "lua list " .. tList.sName .. " (" .. r.sWhere .. ")"
		if m.sErr ~= nil or #m.tTimes == 0 then
			report(sCheck, "fail", "GetDataStoreContextAsTable failed: " .. tostring(m.sErr))
			return
		end
		S.tListOk[sCheck] = true
		report(sCheck, "ok", string.format("%d rows: GetDataStoreContextAsTable %s ms (median/max of %d) = %s a row; a row has %d values in %d nested tables; genes in %d of %d rows; first row's keys: %s",
			m.nRows or 0, spreadText(m.tTimes), #m.tTimes, usEach(m.tTimes, m.nRows), m.nValues or 0, m.nTables or 0, m.nGenes, m.nRows or 0, m.sShape or ""))
	end
	return tSteps
end

-- the animal API calls, as Kin makes them
local function animalSteps(r)
	local bOk, tAPIs = pcall(function() return api.world.GetWorldAPIs() end)
	local animals = bOk and type(tAPIs) == "table" and tAPIs.animals or nil
	local helpers = bOk and type(tAPIs) == "table" and tAPIs.animalsDataHelpers or nil
	if animals == nil or helpers == nil then
		report("animal api (" .. r.sWhere .. ")", "fail", "no world APIs (api.world.GetWorldAPIs: " .. clean(tAPIs, 80) .. ")")
		return {}
	end
	local m = { tIDs = nil, nEnum = nil, tAll = {}, tBatch = {}, tGenes = {}, tParents = {}, nFields = nil, nRecords = nil, nGeneTables = 0, nParents = 0, sErr = nil }
	local tSteps = {}
	tSteps[#tSteps + 1] = function()
		local nMs, bEnum, tAll = timed(function() return helpers:GetAllAnimalEntities(helpers.AnimalListType_Habitat) end)
		if bEnum and type(tAll) == "table" then
			m.tIDs, m.nEnum = tAll, nMs
		else
			m.sErr = "GetAllAnimalEntities: " .. clean(tAll, 100)
		end
	end
	for i = 1, REPEATS do
		tSteps[#tSteps + 1] = function()
			if m.tIDs == nil then
				return
			end
			local nMs, bData, tData = timed(function() return animals:GetUIAnimalListDataForIDs(m.tIDs) end)
			if not bData or type(tData) ~= "table" then
				m.sErr = "GetUIAnimalListDataForIDs: " .. clean(tData, 100)
				return
			end
			m.tAll[#m.tAll + 1] = nMs
			if i == 1 then
				local nRecords, nFields = 0, nil
				for _, rec in pairs(tData) do
					nRecords = nRecords + 1
					if nFields == nil and type(rec) == "table" then
						nFields = 0
						for _ in pairs(rec) do
							nFields = nFields + 1
						end
					end
				end
				m.nRecords, m.nFields = nRecords, nFields
			end
		end
	end
	for _ = 1, REPEATS do
		tSteps[#tSteps + 1] = function()
			if m.tIDs == nil then
				return
			end
			local nMs = timed(function()
				local tSlice = {}
				for _, e in ipairs(m.tIDs) do
					tSlice[#tSlice + 1] = e
					if #tSlice == BATCH then
						animals:GetUIAnimalListDataForIDs(tSlice)
						tSlice = {}
					end
				end
				if #tSlice > 0 then
					animals:GetUIAnimalListDataForIDs(tSlice)
				end
			end)
			m.tBatch[#m.tBatch + 1] = nMs
		end
	end
	for i = 1, REPEATS do
		tSteps[#tSteps + 1] = function()
			if m.tIDs == nil then
				return
			end
			local nGot = 0
			local nMs = timed(function()
				for _, e in ipairs(m.tIDs) do
					local bG, t = pcall(animals.GetGenes, animals, e)
					if bG and type(t) == "table" then
						nGot = nGot + 1
					end
				end
			end)
			m.tGenes[#m.tGenes + 1] = nMs
			if i == 1 then
				m.nGeneTables = nGot
			end
		end
	end
	for i = 1, REPEATS do
		tSteps[#tSteps + 1] = function()
			if m.tIDs == nil then
				return
			end
			local nGot = 0
			local nMs = timed(function()
				for _, e in ipairs(m.tIDs) do
					local bU, guid = pcall(animals.EntityIDToAnimalGUID, animals, e)
					if bU and guid ~= nil then
						local bP, t = pcall(animals.GetParents, animals, guid)
						if bP and t ~= nil then
							nGot = nGot + 1
						end
					end
				end
			end)
			m.tParents[#m.tParents + 1] = nMs
			if i == 1 then
				m.nParents = nGot
			end
		end
	end
	tSteps[#tSteps + 1] = function()
		local sWhere = " (" .. r.sWhere .. ")"
		if m.tIDs == nil or m.sErr ~= nil then
			report("animal api" .. sWhere, "fail", tostring(m.sErr))
			return
		end
		local n = #m.tIDs
		report("animal api" .. sWhere, "ok", string.format("%d habitat animals (GetAllAnimalEntities %.2f ms). List data (GetUIAnimalListDataForIDs): all at once %s ms = %s an animal, in 50s %s ms = %s; %d records of %d fields",
			n, m.nEnum or 0, spreadText(m.tAll), usEach(m.tAll, n), spreadText(m.tBatch), usEach(m.tBatch, n), m.nRecords or 0, m.nFields or 0))
		report("animal genes and parents" .. sWhere, "ok", string.format("%d animals: GetGenes %s ms = %s an animal (%d tables); EntityIDToAnimalGUID + GetParents %s ms = %s an animal (%d found)",
			n, spreadText(m.tGenes), usEach(m.tGenes, n), m.nGeneTables, spreadText(m.tParents), usEach(m.tParents, n), m.nParents))
	end
	return tSteps
end

-----------------------------------------------------------------------
-- A run: the steps for this place, one per frame after a gap; the tick
-- keeps the longest Lua frame against the quiet time before
-----------------------------------------------------------------------
-- the place from the game's world: the hub world is the main menu and
-- Animal Trading & Storage; any other playable world is a park
local function placeOfWorld()
	local s = worldName()
	if s == "startscreenglobe" then
		return "hub"
	elseif s == "loadingscreen" or s == "introsequence" or s == "nil" or s == "?" then
		return nil
	end
	return "park"
end

local function startRun(sPage)
	local sWhere = placeOfWorld()
	if sWhere == nil then
		report("run", "fail", "pressed in world " .. worldName() .. " (on the " .. tostring(sPage) .. " page): press it in a park or in Animal Trading & Storage")
		return
	end
	if S.run ~= nil then
		report("run (" .. S.run.sWhere .. ")", "info", "run #" .. S.run.n .. " still going; click at " .. timeText() .. " ignored")
		return
	end
	S.nRun = S.nRun + 1
	local r = { n = S.nRun, sWhere = sWhere, sWorld = worldName(), nStarted = now(), tSteps = {}, nStep = 0, nWait = QUIET,
		bQuiet = true, nQuietMax = 0, nMax = 0, bCopied = false, sLists = "" }
	S.run = r
	if sWhere == "park" then
		for _, f in ipairs(animalSteps(r)) do
			r.tSteps[#r.tSteps + 1] = f
		end
	end
	local tFound = {}
	for _, tList in ipairs(LISTS) do
		local tSteps = listSteps(r, tList)
		if #tSteps > 0 then
			tFound[#tFound + 1] = tList.sName
		end
		for _, f in ipairs(tSteps) do
			r.tSteps[#r.tSteps + 1] = f
		end
	end
	r.sLists = #tFound > 0 and table.concat(tFound, ", ") or "none on screen"
	report("run (" .. sWhere .. ")", "info", string.format("run #%d started at %s in world %s (clicked on the %s page): %d steps (lists: %s); about %d s; leave the screen still",
		r.n, timeText(), r.sWorld, tostring(sPage), #r.tSteps, r.sLists, math.ceil((QUIET + #r.tSteps * (GAP + 1)) / 30)))
end

local function endRun(r, bOk, sText)
	S.run = nil
	report("run (" .. r.sWhere .. ")", bOk and "ok" or "fail", string.format("run #%d: %s at %s; longest Lua frame %.0f ms (quiet %.0f ms); press Copy results",
		r.n, sText, timeText(), r.nMax, r.nQuietMax))
	copyAll("X19 run (" .. r.sWhere .. ") ended")
end

local function tick()
	local tNow = perfNow()
	local nFrameMs = S.tLastTick ~= nil and perfDiffMs(tNow, S.tLastTick) or 0
	S.tLastTick = tNow
	local r = S.run
	if r == nil then
		return
	end
	if worldName() ~= r.sWorld then
		endRun(r, false, "interrupted: the world changed from " .. r.sWorld .. " to " .. worldName() .. "; press the button again")
		return
	end
	if r.bQuiet then
		if nFrameMs > r.nQuietMax then
			r.nQuietMax = nFrameMs
		end
	elseif nFrameMs > r.nMax then
		r.nMax = nFrameMs
	end
	if r.nWait > 0 then
		r.nWait = r.nWait - 1
		return
	end
	r.bQuiet = false
	r.nStep = r.nStep + 1
	local f = r.tSteps[r.nStep]
	if f == nil then
		endRun(r, true, "done")
		return
	end
	local bOk, sErr = pcall(f)
	if not bOk then
		report("step " .. r.nStep .. " (" .. r.sWhere .. ")", "fail", "error: " .. tostring(sErr))
	end
	r.nWait = GAP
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
	if R == nil or type(R.AddAction) ~= "function" or type(R.AddTick) ~= "function" then
		if R ~= nil then
			R.Report(TEST, "setup", "fail", "BEASTLab " .. tostring(R.VERSION) .. " has no panel buttons: needs 0.4.0 or newer")
		end
		return
	end
	report("setup", "ok", "FetchTest " .. VERSION .. ": Setup at " .. timeText() .. " (world " .. worldName() .. "); file ran " .. S.nFileRuns .. " time(s)")
	-- the game's Lua number types: 32-bit floats would print 0.07 with
	-- long tails (0.0700000002980232) and make JSON text longer
	pcall(function()
		report("lua numbers", "info", string.format("0.07 prints as %.17g (%%.17g), %.14g (%%.14g), %s (tostring); 0.1 + 0.2 == 0.3: %s; math.maxinteger %s; math.type(1) %s",
			0.07, 0.07, tostring(0.07), tostring(0.1 + 0.2 == 0.3), tostring(math.maxinteger), tostring(math.type(1))))
	end)
	R.AddAction("x19-fetch", "X19: time Lua's fetches", function(sPage) startRun(sPage) end)
	R.AddTick("x19", tick)
end

local Entry = {
	Setup = function()
		local bOk, sErr = pcall(setup)
		if not bOk then
			report("setup", "fail", tostring(sErr))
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
