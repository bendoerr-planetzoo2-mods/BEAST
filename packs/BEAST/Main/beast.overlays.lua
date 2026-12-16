-- BEAST.Overlays: load BEAST's UI overlay and the mods'.
--
-- BEAST's own overlay starts loading when BEAST does. AddContentToCall waits for it, and then
-- for a small hidden page in it to answer. Only after that may BEAST swap the game's pages.
--
-- A mod declares its overlay in AddBEASTMod: overlay = "<Pack>/UI/<Pack>UI". The mods' overlays
-- load in Setup. A mod is skipped if its overlay fails or has another name, or if that pack
-- isn't loaded.
--
-- All overlays are unloaded before the game shuts down, because one that is still loaded then
-- crashes the game.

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
	-- tList       overlay name -> { sName, sPath, sOwner, sState, sWhy }. sState is loading, mapped,
	--             failed or unloaded
	-- sOwn        the state of BEAST's own overlay: none, or as sState
	-- sOwnResult  ok, unmapped, nocheck (the check page didn't answer) or nowait (couldn't wait)
	S.tOverlays = { tList = {}, tOrder = {}, sOwn = "none", sOwnResult = nil, bWaited = false,
		bCheckOk = false, bCheckClosed = false, oCheck = nil, bUnloaded = false }
end
local O = S.tOverlays

local log = global.require("BEAST.Log").Logger("overlays")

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

-- Map an overlay if it has loaded. Returns true once it is mapped.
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
				-- Ignore it if BEAST has stopped waiting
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

-- Called when BEAST starts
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

-- Called once, from AddContentToCall, on the game's start-up coroutine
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
	-- Close the check page here and not in its own callback, which would hang the UI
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

-- Whether BEAST may swap the game's pages
Overlays.OwnReady = function()
	return O.sOwn == "mapped" and O.sOwnResult == "ok"
end

local function skip(tRec, sWhy)
	tRec.sStatus, tRec.sWhy = "skipped", sWhy
	log("warn", "skipped mod " .. tRec.sName .. ": " .. sWhy)
	-- If the overlay failed late, the mod's hooks are already in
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

-- Map the overlays that have loaded by now, without waiting. Also called before each page swap.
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

-- The content packs the game loaded, in lower case, or nil if the game doesn't say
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

-- Load the mods' overlays, and wait at most MAP_FRAMES frames for them.
-- The game stops at start-up if it is asked for an overlay file that doesn't exist. So BEAST
-- asks only for <Pack>/UI/<Pack>UI, the name its build tool uses, and only for a loaded pack.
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
