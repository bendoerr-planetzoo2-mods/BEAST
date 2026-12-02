-----------------------------------------------------------------------
--  Database.BEASTLuaDatabase  (X7 TEST BUILD: not BEAST)
--
--  BEAST phase 0 test pack for session S2, experiment X7 (docs/2026-12-01
--  Initial Spec.md 4.1, 5). It does only BEAST's registration step, under
--  BEAST's pack name so it sits where BEAST will in the game's pack list:
--   - puts a small table in the game's list of hook modules from its
--     AddContentToCall (spec 2.35);
--   - from that table's Setup hook, which the game runs once every pack
--     has joined, collects AddBEASTMod from every pack through the game's
--     own Database.Main.CallOnContent;
--   - records every hook name the game asks that table for, and how
--     often, with an __index that answers nil (so nothing extra is
--     called): checks spec 2.28 in game.
--  X2: reports when its Lua starts. Reports go to the BEAST lab.
--  No UI, writes nothing to saves.
--  Uninstall: delete Win64\ovldata\BEAST while the game is closed.
-----------------------------------------------------------------------
local global       = _G
local api          = global.api
local pcall        = global.pcall
local type         = global.type
local tostring     = global.tostring
local ipairs       = global.ipairs
local select       = global.select
local setmetatable = global.setmetatable
local rawset       = global.rawset
local string       = global.string
local table        = global.table

local Pack = module(...)

local PACK = "BEAST"
local EXPECTED = { "AlphaTest", "ZuluTest" }

-- as in the other test packs: the lab's store through require, else a queue
local sRoute = nil
local function report(sTest, sCheck, sStatus, vDetail)
	local Results = global.package.loaded["beastlab.results"]
	local sHow = "already loaded"
	if type(Results) ~= "table" then
		local bOk, t = pcall(global.tryrequire, "BEASTLab.Results")
		Results = (bOk and type(t) == "table") and t or nil
		sHow = "tryrequire"
	end
	if sRoute == nil then
		sRoute = Results ~= nil and sHow or "queue"
	end
	if Results ~= nil then
		Results.Report(sTest, sCheck, sStatus, vDetail)
	else
		-- with the time, so the lab never lets an older report replace a newer one
		local bOk, nTime = pcall(function() return api.time.GetTotalTimeUnscaled() end)
		global.BEASTLabQueue = global.BEASTLabQueue or {}
		table.insert(global.BEASTLabQueue, { sTest, sCheck, sStatus, vDetail, bOk and nTime or nil })
	end
end

local function listPosition()
	local bOk, tNames = pcall(api.content.GetLoadedContentPackDebugNames)
	if bOk and type(tNames) == "table" then
		for i, sName in ipairs(tNames) do
			if sName == PACK then
				return "position " .. i .. " of " .. #tNames .. " in the game's pack list"
			end
		end
		return "not in the game's pack list"
	end
	return "pack list unknown"
end

global.BEASTTestStarts = (global.BEASTTestStarts or 0) + 1
report("X2", "start " .. PACK, "info", "Lua started #" .. global.BEASTTestStarts .. " of the test packs; " .. listPosition())
report("X2", PACK .. " reaches the lab", "info", "through " .. tostring(sRoute) .. " when its Lua started")

-----------------------------------------------------------------------
-- Hook names the game asks for, in order of first ask, with counts.
-- Re-reported on a new name and at counts 2, 3, 5, 10, 20, 50, 100...
-----------------------------------------------------------------------
local tAskOrder = {}
local tAskCount = {}

local function shouldReport(n)
	if n <= 3 or n == 5 then
		return true
	end
	while n >= 10 and n % 10 == 0 do
		n = n // 10
	end
	return n == 1 or n == 2 or n == 5
end

local function reportAsks()
	local tLines, tLine, nLen = {}, {}, 0
	for _, sName in ipairs(tAskOrder) do
		local sItem = sName .. " " .. tAskCount[sName]
		if nLen + #sItem > 300 and #tLine > 0 then
			tLines[#tLines + 1] = table.concat(tLine, ", ")
			tLine, nLen = {}, 0
		end
		tLine[#tLine + 1] = sItem
		nLen = nLen + #sItem + 2
	end
	if #tLine > 0 then
		tLines[#tLines + 1] = table.concat(tLine, ", ")
	end
	for i, sLine in ipairs(tLines) do
		report("X7", "hooks asked " .. i, "info", sLine)
	end
end

local function recordAsk(sName)
	local n = tAskCount[sName]
	if n == nil then
		tAskOrder[#tAskOrder + 1] = sName
		n = 0
	end
	n = n + 1
	tAskCount[sName] = n
	if shouldReport(n) then
		pcall(reportAsks)
	end
end

-----------------------------------------------------------------------
-- X7: the registration table the game walks
-----------------------------------------------------------------------
local BEASTEntry = setmetatable({}, {
	__index = function(_, k)
		if type(k) == "string" then
			pcall(recordAsk, k)
		end
		return nil
	end,
})

local function has(tList, sName)
	for _, s in ipairs(tList) do
		if s == sName then
			return true
		end
	end
	return false
end

rawset(BEASTEntry, "Setup", function(...)
	pcall(recordAsk, "Setup")
	local nArgs = select("#", ...)
	local tMods = {}
	local bOk, sErr = pcall(function()
		local Main = global.require("Database.Main")
		Main.CallOnContent("AddBEASTMod", function(tMod)
			if type(tMod) == "table" then
				tMods[#tMods + 1] = tostring(tMod.name)
			else
				tMods[#tMods + 1] = "(a " .. type(tMod) .. ")"
			end
		end)
	end)
	report("X7", "Setup", bOk and "ok" or "fail",
		bOk and ("called by the game with " .. nArgs .. " arguments; AddBEASTMod collected") or ("collecting failed: " .. tostring(sErr)))
	local bAll = #tMods == #EXPECTED
	for _, sName in ipairs(EXPECTED) do
		bAll = bAll and has(tMods, sName)
	end
	report("X7", "registration", bAll and "ok" or "fail",
		#tMods .. " registered, in call order: " .. (#tMods > 0 and table.concat(tMods, ", ") or "none")
		.. "; expected " .. table.concat(EXPECTED, ", "))
end)

report("X7", "Setup", "info", "waiting for the game to call Setup")
report("X7", "registration", "info", "waiting for Setup")

-- The game runs this on its startup coroutine, in pack order (spec 2.35).
Pack.AddContentToCall = function(tContentToCall)
	local bOk, sErr = pcall(table.insert, tContentToCall, BEASTEntry)
	report("X7", "insert " .. PACK, bOk and "ok" or "fail",
		bOk and ("registration table is entry " .. #tContentToCall .. " of the hook list") or tostring(sErr))
end
