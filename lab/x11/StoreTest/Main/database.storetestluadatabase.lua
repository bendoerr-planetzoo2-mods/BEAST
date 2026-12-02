-----------------------------------------------------------------------
--  Database.StoreTestLuaDatabase  (session S5, experiment X11)
--
--  How much mod text can the player profile hold? (docs/2026-12-01
--  Initial Spec.md 4.12, X11, 5.3). Writes test data into the game's
--  player profile under BEAST's area, tData.BEAST (4.12a), one stage per
--  start, and reads the previous stage back on the next start:
--    start 1: 64 KB under tData.BEAST.X11, and a 4 KB survivor under
--             tData.BEAST.X11Survivor
--    start 2: 64 KB read back exactly, then 256 KB written
--    start 3: 256 KB read back, then 1 MB written
--    start 4: 1 MB read back, then X11 removed (the survivor stays)
--    (start 5 runs without this pack: the game saves the profile
--     without anything that knows tData.BEAST)
--    start 6: the survivor read back, then removed: the profile ends as
--             it began
--  Stops at the first stage that doesn't read back exactly, and writes
--  nothing more.
--  BEGIN: true only in the build for start 1. Nothing under tData.BEAST
--  never means "begin" by itself: with BEGIN false it is reported as a
--  fail (the data lost, or a stage failed earlier) and nothing is written.
--  (S5 ran one build with the begin inferred from an empty area; changed
--  after the review of 2026-12-02.)
--  The data is pseudo-random printable text (so the game's own file
--  compression can't hide its size), in 4,000-character parts (strings
--  are stored with a 2-byte length; PZ2QoL stores 4,000-character parts),
--  regenerated from a stored seed to check every character. Numbers are
--  stored as strings, as PZ2QoL does.
--  It works only through the game's own pack hooks (2.28, 4.11a): its
--  table in the hook list gets LoadPlayer (when the profile has loaded)
--  and SavePlayer (before each profile save, counted). It asks for a
--  save with api.save.RequestSaveMainPlayer after writing (2.30).
--  Reports go to the BEAST lab. State lives in a global table (2.46).
--  Uninstall: delete Win64\ovldata\StoreTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local tonumber = global.tonumber
local ipairs   = global.ipairs
local next     = global.next
local string   = global.string
local table    = global.table
local math     = global.math

local Pack = module(...)

local STAGES = { 65536, 262144, 1048576 }
local PART = 4000
local SURVIVOR_BYTES = 4000
local BEGIN = false   -- true only in the build for start 1

local S = global.BEASTStoreTest
if type(S) ~= "table" then
	S = { bLoaded = false, nSaves = 0, nWrittenAt = nil }
	global.BEASTStoreTest = S
end

local function report(sTest, sCheck, sStatus, vDetail)
	local Results = global.package.loaded["beastlab.results"]
	if type(Results) ~= "table" then
		local bOk, t = pcall(global.tryrequire, "BEASTLab.Results")
		Results = (bOk and type(t) == "table") and t or nil
	end
	if Results ~= nil then
		Results.Report(sTest, sCheck, sStatus, vDetail)
	else
		local bOk, nTime = pcall(function() return api.time.GetTotalTimeUnscaled() end)
		global.BEASTLabQueue = global.BEASTLabQueue or {}
		table.insert(global.BEASTLabQueue, { sTest, sCheck, sStatus, vDetail, bOk and nTime or nil })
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

local function perfMs(tStart)
	if tStart == nil then
		return 0
	end
	local bOk, n = pcall(function()
		return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), tStart))
	end)
	return (bOk and type(n) == "number") and n or 0
end

-- pseudo-random printable ASCII (33..126) from a seed, in parts
local function makeParts(nSeed, nBytes)
	local tParts = {}
	local x = nSeed & 0xFFFFFFFF
	local nLeft = nBytes
	local tChars = {}
	while nLeft > 0 do
		local n = math.min(PART, nLeft)
		for i = 1, n do
			x = (x * 1103515245 + 12345) & 0xFFFFFFFF
			tChars[i] = 33 + ((x >> 16) % 94)
		end
		for i = n + 1, #tChars do
			tChars[i] = nil
		end
		tParts[#tParts + 1] = string.char(table.unpack(tChars, 1, n))
		nLeft = nLeft - n
	end
	return tParts
end

local function writeBlock(nSeed, nBytes, sLabel)
	local tParts = makeParts(nSeed, nBytes)
	local t = { seed = tostring(nSeed), size = tostring(nBytes), N = tostring(#tParts), label = sLabel }
	for i, s in ipairs(tParts) do
		t["P" .. i] = s
	end
	return t
end

-- "" when it reads back exactly, else what differs
local function checkBlock(t)
	if type(t) ~= "table" then
		return "missing (a " .. type(t) .. ")"
	end
	local nSeed, nBytes, nParts = tonumber(t.seed), tonumber(t.size), tonumber(t.N)
	if nSeed == nil or nBytes == nil or nParts == nil then
		return "seed, size or N missing or not a number"
	end
	local tWant = makeParts(nSeed, nBytes)
	if #tWant ~= nParts then
		return "N is " .. nParts .. ", expected " .. #tWant
	end
	for i, sWant in ipairs(tWant) do
		local sGot = t["P" .. i]
		if type(sGot) ~= "string" then
			return "part " .. i .. " is a " .. type(sGot)
		end
		if sGot ~= sWant then
			local nAt = 1
			while nAt <= #sWant and string.byte(sGot, nAt) == string.byte(sWant, nAt) do
				nAt = nAt + 1
			end
			return "part " .. i .. " differs at character " .. nAt .. " (length " .. #sGot .. ", expected " .. #sWant .. ")"
		end
	end
	return ""
end

local function kb(n)
	return string.format("%d KB", n // 1024)
end

local function requestSave(sWhy)
	local bOk, sErr = pcall(function() api.save.RequestSaveMainPlayer() end)
	S.nWrittenAt = S.nSaves
	report("X11", "save requested", bOk and "ok" or "fail", bOk and sWhy or ("RequestSaveMainPlayer failed: " .. tostring(sErr)))
end

local function onProfileLoaded(tPlayer)
	local tData = type(tPlayer) == "table" and tPlayer.tData or nil
	if type(tData) ~= "table" then
		report("X11", "profile", "fail", "the player table has no tData")
		return
	end
	report("X11", "profile loaded", "info", string.format("at game time %.1f s", now()))
	local tB = tData.BEAST
	if tB ~= nil and type(tB) ~= "table" then
		report("X11", "BEAST area", "fail", "tData.BEAST is a " .. type(tB) .. "; leaving it alone")
		return
	end
	if tB == nil then
		tB = {}
		tData.BEAST = tB
	end
	-- the removal check's survivor (written at start 1)
	local tSurvivor = tB.X11Survivor
	local sSurvivorWhy = nil
	if tSurvivor ~= nil then
		sSurvivorWhy = checkBlock(tSurvivor)
		report("X11", "survivor", sSurvivorWhy == "" and "ok" or "fail", sSurvivorWhy == ""
			and ("4 KB written at start 1 read back exactly (" .. tostring(tSurvivor.label) .. ")")
			or ("does not read back: " .. sSurvivorWhy))
	end
	local tX = tB.X11
	if tX == nil and tSurvivor == nil then
		if not BEGIN then
			if next(tB) == nil then
				tData.BEAST = nil
			end
			report("X11", "begin", "fail", "nothing under tData.BEAST to read back (the survivor lost, or a stage failed"
				.. " earlier) and this is not the start-1 build: nothing written")
			return
		end
		local tStart = perfNow()
		tB.X11 = writeBlock(1001, STAGES[1], "stage 1")
		tB.X11.stage = "1"
		tB.X11Survivor = writeBlock(7, SURVIVOR_BYTES, "survivor")
		report("X11", "stage 1", "info", "wrote " .. kb(STAGES[1]) .. " and a 4 KB survivor in "
			.. string.format("%.0f ms", perfMs(tStart)) .. "; restart to read them back")
		requestSave("after writing stage 1")
		return
	end
	if tX == nil then
		-- after start 4 (X11 removed) and start 5 (without the pack): the
		-- survivor was checked above; remove it so the profile ends as it began
		tB.X11Survivor = nil
		if next(tB) == nil then
			tData.BEAST = nil
		end
		local sArea = "tData.BEAST " .. (tData.BEAST == nil and "removed" or "kept (other keys)")
		if sSurvivorWhy == "" then
			report("X11", "done", "ok", "survivor read back and removed; " .. sArea)
		else
			report("X11", "done", "fail", "survivor did not read back; removed anyway; " .. sArea)
		end
		requestSave("after removing the survivor")
		return
	end
	local nStage = tonumber(tX.stage) or 0
	local tStart = perfNow()
	local sWhy = checkBlock(tX)
	local nMs = perfMs(tStart)
	if sWhy ~= "" then
		report("X11", "stage " .. nStage, "fail", kb(STAGES[nStage] or 0) .. " does not read back: " .. sWhy
			.. "; test data removed, nothing more written")
		tB.X11 = nil
		tB.X11Survivor = nil
		if next(tB) == nil then
			tData.BEAST = nil
		end
		requestSave("after a failed stage")
		return
	end
	report("X11", "stage " .. nStage, "ok", kb(STAGES[nStage]) .. " read back exactly after a restart (checked in "
		.. string.format("%.0f ms", nMs) .. ")")
	local nNext = nStage + 1
	if STAGES[nNext] ~= nil then
		tStart = perfNow()
		tB.X11 = writeBlock(1000 + nNext, STAGES[nNext], "stage " .. nNext)
		tB.X11.stage = tostring(nNext)
		report("X11", "stage " .. nNext, "info", "wrote " .. kb(STAGES[nNext]) .. " in "
			.. string.format("%.0f ms", perfMs(tStart)) .. "; restart to read it back")
		requestSave("after writing stage " .. nNext)
	else
		tB.X11 = nil
		report("X11", "removed", "ok", "X11 data removed after the 1 MB stage; the 4 KB survivor stays for the removal check")
		requestSave("after removing X11")
	end
end

-- Only the game's own hook names in the table it walks (spec 4.1, 2.28).
local StoreEntry = {
	LoadPlayer = function(tPlayer, loader)
		if S.bLoaded then
			return
		end
		S.bLoaded = true
		local bOk, sErr = pcall(onProfileLoaded, tPlayer)
		if not bOk then
			report("X11", "error", "fail", tostring(sErr))
		end
	end,
	SavePlayer = function(tPlayer, saver)
		S.nSaves = S.nSaves + 1
		local sSince = S.nWrittenAt ~= nil and ("; " .. (S.nSaves - S.nWrittenAt) .. " since the last write") or ""
		report("X11", "profile saves", "info", S.nSaves .. " this start" .. sSince)
	end,
}

-- The game runs this on its startup coroutine, in pack order (spec 2.35).
Pack.AddContentToCall = function(tContentToCall)
	if not S.bEntryAdded then
		S.bEntryAdded = true
		table.insert(tContentToCall, StoreEntry)
	end
end
