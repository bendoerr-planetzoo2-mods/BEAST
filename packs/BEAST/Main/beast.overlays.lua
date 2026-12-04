-----------------------------------------------------------------------
--  BEAST.Overlays: BEAST's own UI overlay and check page, and the mods'
--  overlays (spec 4.2, 4.18; phase 1 plan step 3). From the lab pack.
--
--  - BEAST's overlay is asked for at boot. In AddContentToCall, on the
--    game's start-up coroutine, BEAST waits for it to map (at most
--    MAP_FRAMES yields), then for a hidden 16x16 check page on it to send
--    OnReady (at most CHECK_FRAMES yields). Only then may BEAST swap the
--    game's launchers (4.18): stage (b) is "didn't map", (c) "the check
--    page didn't answer".
--  - Mods' overlays are loaded and mapped in Setup, after registration.
--    A mod whose overlay fails is skipped and logged; the others load.
--  - Every overlay is unmapped and unloaded in OnPrepareToShutdown,
--    mods' first: one still mapped at shutdown crashed the game (2.6).
--  - The check view is shut down on the start-up coroutine, never in a
--    view callback (destroying a view there deadlocks the UI).
-----------------------------------------------------------------------
local global    = _G
local api       = global.api
local pcall     = global.pcall
local type      = global.type
local tostring  = global.tostring
local ipairs    = global.ipairs
local string    = global.string
local coroutine = global.coroutine

local Overlays = module(...)

local OWN_NAME     = "BEASTUI"
local OWN_PATH     = "BEAST/UI/BEASTUI"
local CHECK_PAGE   = "coui://UIGameface/BEAST/check.html"
local MAP_FRAMES   = 300
local CHECK_FRAMES = 180
local UNMAP_FRAMES = 300

Overlays.OWN_NAME = OWN_NAME
Overlays.CHECK_PAGE = CHECK_PAGE
Overlays.MAP_FRAMES = MAP_FRAMES
Overlays.CHECK_FRAMES = CHECK_FRAMES

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tOverlays) ~= "table" then
	-- tList: sName -> { sName, sPath, sOwner, sState = loading|mapped|failed|unloaded, sWhy }
	-- sOwn: none|loading|mapped|failed|unloaded; sOwnResult: ok|unmapped|nocheck|nowait
	S.tOverlays = { tList = {}, tOrder = {}, sOwn = "none", sOwnResult = nil, bWaited = false,
		bCheckOk = false, bCheckClosed = false, oCheck = nil, bUnloaded = false }
end
local O = S.tOverlays

local Log = nil
local function log(sLevel, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or nil
	end
	if Log ~= nil then
		pcall(Log.Append, sLevel, "overlays", sText)
	end
end

local function stage(sStage, sWhy)
	local bOk, FailSafe = pcall(global.require, "BEAST.FailSafe")
	if bOk and type(FailSafe) == "table" then
		pcall(FailSafe.Stage, sStage, sWhy)
	end
end

local function canYield()
	local co, bMain = coroutine.running()
	return co ~= nil and not bMain
end

-- true once mapped; tracks one overlay record { sName, sState }
local function tryMap(t)
	if t.sState ~= "loading" then
		return t.sState == "mapped"
	end
	local bOk, bLoaded = pcall(api.ui2.IsOverlayLoaded, t.sName)
	if not bOk or not bLoaded then
		return false
	end
	local bMapped, sErr = pcall(api.ui2.MapResources, t.sName)
	if not bMapped then
		t.sState, t.sWhy = "failed", "MapResources failed: " .. tostring(sErr)
		return false
	end
	t.sState = "mapped"
	return true
end

local function load(sName, sPath)
	local bOk, sErr = pcall(api.ui2.LoadOverlay, sName, sPath)
	if bOk then
		return "loading"
	end
	return "failed", "LoadOverlay failed: " .. tostring(sErr)
end

-----------------------------------------------------------------------
-- BEAST's own overlay and check page
-----------------------------------------------------------------------
local OWN = { sName = OWN_NAME }

local function startCheck()
	local bOk, sErr = pcall(function()
		local ViewWrapper = global.require("UI2.ViewWrapper")
		local oView = ViewWrapper:new()
		oView:Init({
			sViewName = "BEASTCheck",
			sViewAddress = CHECK_PAGE,
			bRenderToScreen = false,
			bRenderToFullScreen = false,
			nViewWidth = 16,
			nViewHeight = 16,
			fnOnReadyCallback = function()
				-- an OnReady after the wait gave up counts for nothing
				if not O.bCheckClosed then
					O.bCheckOk = true
				end
			end,
		})
		O.oCheck = oView
	end)
	if not bOk then
		log("error", "the check page didn't start: " .. tostring(sErr))
	end
end

local function stopCheck()
	O.bCheckClosed = true
	if O.oCheck ~= nil then
		local oCheck = O.oCheck
		O.oCheck = nil
		pcall(function() oCheck:Shutdown() end)
	end
end

-- at boot
Overlays.LoadOwn = function()
	if O.sOwn ~= "none" then
		return
	end
	local sWhy
	O.sOwn, sWhy = load(OWN_NAME, OWN_PATH)
	if sWhy ~= nil then
		log("error", "BEAST's overlay: " .. sWhy)
	end
end

-- in AddContentToCall, on the start-up coroutine: once per run
Overlays.WaitOwn = function()
	if O.bWaited then
		return
	end
	if not canYield() then
		O.sOwnResult = "nowait"
		log("error", "BEAST's overlay: AddContentToCall isn't on a coroutine, so BEAST can't wait for its overlay; pages stay the game's")
		stage("b", "BEAST couldn't wait for its overlay (not on the start-up coroutine)")
		return
	end
	O.bWaited = true
	OWN.sState = O.sOwn
	local nFrames = 0
	while OWN.sState == "loading" and nFrames < MAP_FRAMES do
		if tryMap(OWN) then
			break
		end
		nFrames = nFrames + 1
		coroutine.yield()
	end
	O.sOwn = OWN.sState
	if O.sOwn ~= "mapped" then
		O.sOwnResult = "unmapped"
		log("error", "BEAST's overlay not mapped after " .. nFrames .. " frames (" .. O.sOwn
			.. (OWN.sWhy and ("; " .. OWN.sWhy) or "") .. "); pages stay the game's")
		stage("b", "BEAST's overlay didn't map (" .. O.sOwn .. ")")
		return
	end
	startCheck()
	local nCheck = 0
	while not O.bCheckOk and nCheck < CHECK_FRAMES do
		nCheck = nCheck + 1
		coroutine.yield()
	end
	-- stopped either way, on the start-up coroutine: a late OnReady can't
	-- turn the swap on after the check failed
	stopCheck()
	if O.bCheckOk then
		O.sOwnResult = "ok"
		log("info", "BEAST's overlay mapped after " .. nFrames .. " frames; check page ready after " .. nCheck)
	else
		O.sOwnResult = "nocheck"
		log("error", "BEAST's overlay mapped, but the check page sent no OnReady in " .. nCheck .. " frames; pages stay the game's")
		stage("c", "BEAST's check page didn't answer in " .. nCheck .. " frames")
	end
end

-- true when BEAST may swap the game's launchers (4.18)
Overlays.OwnReady = function()
	return O.sOwn == "mapped" and O.sOwnResult == "ok"
end

-----------------------------------------------------------------------
-- Mods' overlays (4.2)
-----------------------------------------------------------------------
local function skip(tRec, sWhy)
	tRec.sStatus, tRec.sWhy = "skipped", sWhy
	log("warn", "skipped mod " .. tRec.sName .. ": " .. sWhy)
	-- a mod skipped after its hooks went in (an overlay that failed late): its hooks go off too
	local bOk, Dispatcher = pcall(global.require, "BEAST.Dispatcher")
	if bOk and type(Dispatcher) == "table" and Dispatcher.SwitchOffMod ~= nil then
		pcall(Dispatcher.SwitchOffMod, tRec.sName, "the mod was skipped: " .. sWhy)
	end
end

local function settle(tRec)
	local t = tRec.sOverlayName and O.tList[tRec.sOverlayName]
	if t == nil or t.sState == "mapped" then
		if tRec.sStatus == "registered" then
			tRec.sStatus = "ready"
		end
	elseif t.sState == "failed" then
		skip(tRec, "its overlay " .. t.sPath .. " failed: " .. tostring(t.sWhy))
	end
end

-- maps what has loaded since; no waiting (also called before a swap)
Overlays.MapPending = function(tMods)
	for _, t in ipairs(O.tOrder) do
		tryMap(t)
	end
	for _, tRec in ipairs(tMods or {}) do
		if tRec.sStatus == "registered" then
			settle(tRec)
		end
	end
end

-- the content packs the game loaded (2.13), lower case; nil when the game
-- won't say, and then only the path's form is checked
local function loadedPacks()
	local bOk, t = pcall(function() return api.content.GetLoadedContentPackDebugNames() end)
	if not bOk or type(t) ~= "table" or #t == 0 then
		return nil
	end
	local tSet = {}
	for _, s in ipairs(t) do
		tSet[string.lower(tostring(s))] = true
	end
	return tSet
end

-- in Setup, after registration: load every mod's overlay, then wait
-- (bounded) for them to map. Asking the game for an overlay file that
-- doesn't exist stops it at start-up (2.79), so BEAST asks only for the
-- overlay its build tool makes, <Pack>/UI/<Pack>UI, of a loaded pack
Overlays.LoadMods = function(tMods)
	local nAsked = 0
	local tPacks = loadedPacks()
	for _, tRec in ipairs(tMods) do
		if tRec.sStatus == "registered" and tRec.sOverlay ~= nil then
			local sPack, sName = string.match(tRec.sOverlay, "^([%w_]+)/UI/([%w_]+)$")
			if sName == nil then
				skip(tRec, "overlay \"" .. tRec.sOverlay .. "\" is not <Pack>/UI/<Pack>UI")
			elseif string.lower(sName) ~= string.lower(sPack) .. "ui" then
				skip(tRec, "overlay \"" .. tRec.sOverlay .. "\" is not <Pack>/UI/<Pack>UI (" .. sPack .. "/UI/" .. sPack .. "UI); BEAST asks for no other name, "
					.. "because a missing overlay file stops the game at start-up")
			elseif tPacks ~= nil and not tPacks[string.lower(sPack)] then
				skip(tRec, "overlay \"" .. tRec.sOverlay .. "\": no content pack " .. sPack .. " is loaded; BEAST doesn't ask for it, "
					.. "because a missing overlay file stops the game at start-up")
			elseif sName == OWN_NAME then
				skip(tRec, "overlay name " .. sName .. " is BEAST's")
			elseif O.tList[sName] ~= nil then
				skip(tRec, "overlay name " .. sName .. " is already used by " .. O.tList[sName].sOwner)
			else
				local t = { sName = sName, sPath = tRec.sOverlay, sOwner = tRec.sName }
				t.sState, t.sWhy = load(sName, tRec.sOverlay)
				O.tList[sName] = t
				O.tOrder[#O.tOrder + 1] = t
				tRec.sOverlayName = sName
				nAsked = nAsked + 1
			end
		end
	end
	local nFrames = 0
	if canYield() then
		while nFrames < MAP_FRAMES do
			local bWaiting = false
			for _, t in ipairs(O.tOrder) do
				if not tryMap(t) and t.sState == "loading" then
					bWaiting = true
				end
			end
			if not bWaiting then
				break
			end
			nFrames = nFrames + 1
			coroutine.yield()
		end
	end
	Overlays.MapPending(tMods)
	local nMapped, tLate = 0, {}
	for _, t in ipairs(O.tOrder) do
		if t.sState == "mapped" then
			nMapped = nMapped + 1
		elseif t.sState == "loading" then
			tLate[#tLate + 1] = t.sName
		end
	end
	if nAsked > 0 then
		log(#tLate == 0 and "info" or "warn", nMapped .. " of " .. nAsked .. " mod overlays mapped after " .. nFrames .. " frames"
			.. (#tLate > 0 and ("; still loading: " .. global.table.concat(tLate, ", ") .. " (tried again before each page)") or ""))
	end
end

-----------------------------------------------------------------------
-- Shutdown (2.6)
-----------------------------------------------------------------------
Overlays.UnloadAll = function()
	if O.bUnloaded then
		return
	end
	O.bUnloaded = true
	stopCheck()
	local tAll = {}
	for _, t in ipairs(O.tOrder) do
		if t.sState == "mapped" or t.sState == "loading" then
			tAll[#tAll + 1] = t
		end
	end
	if O.sOwn == "mapped" or O.sOwn == "loading" then
		tAll[#tAll + 1] = { sName = OWN_NAME, bOwn = true }
	end
	for _, t in ipairs(tAll) do
		pcall(api.ui2.UnmapResources, t.sName)
	end
	if canYield() then
		local nFrames = 0
		while nFrames < UNMAP_FRAMES do
			local bAll = true
			for _, t in ipairs(tAll) do
				local bOk, bDone = pcall(api.ui2.AreResourcesUnmapped, t.sName)
				if bOk and not bDone then
					bAll = false
				end
			end
			if bAll then
				break
			end
			nFrames = nFrames + 1
			coroutine.yield()
		end
	end
	for _, t in ipairs(tAll) do
		pcall(api.ui2.UnloadOverlay, t.sName)
		if t.bOwn then
			O.sOwn = "unloaded"
		else
			t.sState = "unloaded"
		end
	end
	log("info", #tAll .. " overlays unmapped and unloaded")
end

Overlays.State = function()
	return O
end
