-----------------------------------------------------------------------
--  Database.AlphaTestLuaDatabase
--
--  BEAST phase 0 test pack for session S4: experiments X3 and X4
--  (docs/2026-12-01 Initial Spec.md 4.3, 4.4, section 5), built on the S2
--  pack. AlphaTest and ZuluTest are the same code under two names; the
--  game lists packs by name (spec 2.44), so AlphaTest starts before the
--  BEAST test pack and ZuluTest after every other pack.
--   X3: registers a page script for the hub and the park; BEAST's page
--       loader imports it into BEAST's page, and the script marks the
--       page (js/mods/<pack>/mark.js). The pack swaps no page itself.
--  As in S2 it still maps its own overlay (so its script is served),
--  probes it, unmaps it at shutdown, and reports its start (X1, X2, X6).
--   X2: reports when its Lua starts, numbered across the test packs.
--   X7: puts a small registration table in the game's list of hook
--       modules (spec 4.1); its AddBEASTMod registers this pack with the
--       BEAST test pack, which collects in Setup.
--   X1: loads and maps its own UI overlay and proves it serves a page.
--   X6: unmaps that overlay before the game shuts its UI down.
--  Reports go to the BEAST lab (BEASTLab.Results). Writes nothing to saves.
--  Uninstall: delete Win64\ovldata\AlphaTest while the game is closed.
-----------------------------------------------------------------------
local global    = _G
local api       = global.api
local pcall     = global.pcall
local type      = global.type
local tostring  = global.tostring
local ipairs    = global.ipairs
local string    = global.string
local table     = global.table
local coroutine = global.coroutine

local Pack = module(...)

local PACK         = "AlphaTest"
local OVERLAY_NAME = PACK .. "UI"
local OVERLAY_PATH = PACK .. "/UI/" .. PACK .. "UI"
local CHECK_PAGE   = "coui://UIGameface/" .. PACK .. "/check.html"

-- Reports reach the lab's store through require, even before the lab
-- pack's own Lua has started; if require can't find it they wait in a
-- global queue that the lab empties when it starts.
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

-- Lua 5.3: coroutine.running() returns (thread, isMain).
local function canYield()
	local co, bMain = coroutine.running()
	return co ~= nil and not bMain
end

-----------------------------------------------------------------------
-- X2: when this pack's Lua starts
-----------------------------------------------------------------------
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
-- X7: registration. Only BEAST's names in the table the game walks:
-- the game asks every entry for every hook name it calls (spec 4.1).
-----------------------------------------------------------------------
local BEASTEntry = {
	AddBEASTMod = function(fnAdd, ...)
		if type(fnAdd) ~= "function" then
			report("X7", "AddBEASTMod " .. PACK, "fail", "first argument is a " .. type(fnAdd) .. ", not BEAST's function (called with self?)")
			return
		end
		local sScript = "js/mods/" .. string.lower(PACK) .. "/mark.js"
		fnAdd({ name = PACK, version = "0.0.4", hub = { scripts = { sScript } }, park = { scripts = { sScript } } })
		report("X7", "AddBEASTMod " .. PACK, "ok", "called without self; registered")
	end,
}

-----------------------------------------------------------------------
-- X1: overlay, X6: unmap at shutdown
-----------------------------------------------------------------------
local tState = { sOverlay = "none", bCheckOk = false, bWaited = false, oCheck = nil }

local function tryMap()
	if tState.sOverlay ~= "loading" then
		return tState.sOverlay == "mapped"
	end
	local bOk, bLoaded = pcall(api.ui2.IsOverlayLoaded, OVERLAY_NAME)
	if not bOk or not bLoaded then
		return false
	end
	local bMapped, sErr = pcall(api.ui2.MapResources, OVERLAY_NAME)
	if not bMapped then
		tState.sOverlay = "failed"
		report("X1", "overlay " .. PACK, "fail", "MapResources failed: " .. tostring(sErr))
		return false
	end
	tState.sOverlay = "mapped"
	return true
end

local function startCheck()
	local bOk, sErr = pcall(function()
		local ViewWrapper = global.require("UI2.ViewWrapper")
		local oView = ViewWrapper:new()
		oView:Init({
			sViewName = PACK .. "Check",
			sViewAddress = CHECK_PAGE,
			bRenderToScreen = false,
			bRenderToFullScreen = false,
			nViewWidth = 16,
			nViewHeight = 16,
			fnOnReadyCallback = function()
				tState.bCheckOk = true
			end,
		})
		tState.oCheck = oView
	end)
	if not bOk then
		report("X1", "overlay " .. PACK, "fail", "check page failed to start: " .. tostring(sErr))
	end
end

-- only from a coroutine or a shutdown hook, never inside a view callback
local function stopCheck()
	if tState.oCheck ~= nil then
		pcall(function() tState.oCheck:Shutdown() end)
		tState.oCheck = nil
	end
end

local function unloadOverlay()
	if tState.sOverlay ~= "mapped" and tState.sOverlay ~= "loading" then
		return
	end
	stopCheck()
	pcall(api.ui2.UnmapResources, OVERLAY_NAME)
	if canYield() then
		local nFrames = 0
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
	tState.sOverlay = "unloaded"
end

do
	local bOk, sErr = pcall(api.ui2.LoadOverlay, OVERLAY_NAME, OVERLAY_PATH)
	if bOk then
		tState.sOverlay = "loading"
		report("X1", "overlay " .. PACK, "info", "load requested")
	else
		tState.sOverlay = "failed"
		report("X1", "overlay " .. PACK, "fail", "LoadOverlay failed: " .. tostring(sErr))
	end
	-- Game.GameScript is loaded before mods start (spec 2.45)
	local GameScript = global.package.loaded["game.gamescript"]
	if type(GameScript) == "table" and type(GameScript.OnPrepareToShutdown) == "function" then
		local fnPrepare = GameScript.OnPrepareToShutdown
		GameScript.OnPrepareToShutdown = function(...)
			pcall(unloadOverlay)
			return fnPrepare(...)
		end
		report("X6", "unmap at exit " .. PACK, "ok", "hooked GameScript.OnPrepareToShutdown")
	else
		report("X6", "unmap at exit " .. PACK, "fail", "Game.GameScript not loaded when the pack started")
	end
end

-- The game runs this on its startup coroutine, in pack order (spec 2.35).
Pack.AddContentToCall = function(tContentToCall)
	local bOk, sErr = pcall(table.insert, tContentToCall, BEASTEntry)
	report("X7", "insert " .. PACK, bOk and "ok" or "fail",
		bOk and ("registration table is entry " .. #tContentToCall .. " of the hook list") or tostring(sErr))
	if tState.bWaited or not canYield() then
		return
	end
	tState.bWaited = true
	local nFrames = 0
	while tState.sOverlay == "loading" and nFrames < 300 do
		if tryMap() then
			break
		end
		nFrames = nFrames + 1
		coroutine.yield()
	end
	if tState.sOverlay ~= "mapped" then
		report("X1", "overlay " .. PACK, "fail", "not mapped after " .. nFrames .. " frames: " .. tState.sOverlay)
		return
	end
	startCheck()
	local nCheck = 0
	while not tState.bCheckOk and nCheck < 180 do
		nCheck = nCheck + 1
		coroutine.yield()
	end
	if tState.bCheckOk then
		stopCheck()
		report("X1", "overlay " .. PACK, "ok", "mapped after " .. nFrames .. " frames; its page served after " .. nCheck)
	else
		report("X1", "overlay " .. PACK, "fail", "mapped, but its page sent no OnReady in " .. nCheck .. " frames")
	end
end
