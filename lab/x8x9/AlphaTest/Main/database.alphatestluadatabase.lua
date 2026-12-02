-----------------------------------------------------------------------
--  Database.AlphaTestLuaDatabase  (session S3)
--
--  BEAST phase 0 test pack for session S3, experiment X9 (docs/2026-12-01
--  Initial Spec.md 4.10a, section 5): two mods hook the same game
--  function and both tick; one of the hooks throws on every call.
--  AlphaTest and ZuluTest are the same code; only CONFIG differs:
--   - AlphaTest: order 0, a before and an after hook that count calls;
--   - ZuluTest: order -1, so it runs first; its before hook throws.
--  The function is GameHelpers.ModeHelper.Advance, which the game calls
--  every frame for each screen's mode helper (hub and parks).
--  BEAST (the S3 test build) should run ZuluTest's hook, then
--  AlphaTest's, switch ZuluTest's off after 3 errors, and keep the
--  game and AlphaTest running. Reports go to the BEAST lab.
--  State lives in a global table (spec 2.46). Writes nothing to saves.
--  Uninstall: delete Win64\ovldata\AlphaTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local error    = global.error
local table    = global.table

local Pack = module(...)

local PACK = "AlphaTest"
local CONFIG = { nOrder = 0, bThrows = false }

global.BEASTTestMods = global.BEASTTestMods or {}
local M = global.BEASTTestMods[PACK]
if type(M) ~= "table" then
	M = { nBefore = 0, nAfter = 0, nTicks = 0, nLastReport = 0 }
	global.BEASTTestMods[PACK] = M
end

-- reports to the lab's store, or a timed queue the lab empties (as in S2)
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

-- the order the two mods' hooks ran in on the first call that ran both
local function recordOrder()
	local tOrder = global.BEASTX9Order
	if type(tOrder) ~= "table" then
		tOrder = {}
		global.BEASTX9Order = tOrder
	end
	if #tOrder < 2 then
		tOrder[#tOrder + 1] = PACK
		if #tOrder == 2 then
			report("X9", "hook order", (tOrder[1] == "ZuluTest" and tOrder[2] == "AlphaTest") and "ok" or "fail",
				"first call ran " .. table.concat(tOrder, ", ") .. "; expected ZuluTest (order -1) then AlphaTest (order 0)")
		end
	end
end

local function reportProgress()
	if CONFIG.bThrows then
		report("X9", "hook " .. PACK, "info", "before ran " .. M.nBefore .. " times, throwing each time")
		return
	end
	report("X9", "hook " .. PACK, M.nBefore > 0 and "ok" or "fail",
		"before ran " .. M.nBefore .. " times, after " .. M.nAfter .. " times")
	local Z = global.BEASTTestMods.ZuluTest
	if type(Z) == "table" and Z.nBefore > 0 then
		local bContained = Z.nBefore == 3 and M.nBefore > 3 and M.nAfter == M.nBefore
		report("X9", "throwing hook contained", bContained and "ok" or "fail",
			"ZuluTest's hook ran " .. Z.nBefore .. " times (expected 3, then off); AlphaTest's kept running: "
			.. M.nBefore .. " before, " .. M.nAfter .. " after")
	end
end

local BEASTEntry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({ name = PACK, version = "0.0.3" })
	end,
	AddBEASTHooks = function(fnAdd)
		fnAdd(PACK, {
			module = "GameHelpers.ModeHelper", func = "Advance", order = CONFIG.nOrder,
			before = function()
				M.nBefore = M.nBefore + 1
				recordOrder()
				if CONFIG.bThrows then
					error(PACK .. " throws on purpose (X9)")
				end
			end,
			after = (not CONFIG.bThrows) and function()
				M.nAfter = M.nAfter + 1
			end or nil,
		})
		fnAdd(PACK, {
			tick = function(nDeltaTime, sPlace)
				M.nTicks = M.nTicks + 1
				local nNow = now()
				if nNow - M.nLastReport >= 2 then
					M.nLastReport = nNow
					reportProgress()
				end
			end,
		})
	end,
}

-- The game runs this on its startup coroutine, in pack order (spec 2.35).
Pack.AddContentToCall = function(tContentToCall)
	table.insert(tContentToCall, BEASTEntry)
end
