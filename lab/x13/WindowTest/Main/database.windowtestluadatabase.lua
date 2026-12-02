-----------------------------------------------------------------------
--  Database.WindowTestLuaDatabase
--
--  BEAST phase 0 test pack for session S7: experiment X13, a mod's own
--  window over the game (docs/2026-12-01 Initial Spec.md option D, 4.9a,
--  section 5). Two windows, each a view of its own on window.html from
--  this pack's overlay:
--   full:  a full-screen view, as the game makes its own pages, holding a
--          small panel on a see-through page: do clicks on the
--          see-through part still reach the game?
--   small: a view the panel's size placed at one spot on the screen, as
--          the game makes its world widgets.
--  Both at view depth 5: above the park HUD (1) and the hub (2), below
--  the loading screen (10).
--  Buttons on the lab panel open and hide them; each window has its own
--  Hide button and hides itself after 60 s, in case it can't be reached.
--  The page reports clicks, typing and the mouse; while a window shows,
--  the tick samples who has the mouse (api.input.LuaHasMouseFocus: true
--  when the game world has it, false when a page has it). It records
--  whether a window survives a hub/park switch.
--  It loads its overlay in Setup, after every pack has joined, as BEAST
--  will load registered mods' overlays (spec 4.1, 4.2), not at boot.
--  Its buttons, tick and shutdown are the lab's services (BEASTLab.Results
--  0.4.0): it patches nothing in the game. Views are made, shown, hidden
--  and destroyed only from the tick or shutdown, never inside a view
--  callback (destroying a view there froze the game, PZ2QoL 2026-10).
--  Reports go to the lab. Writes nothing to saves.
--  Uninstall: delete Win64\ovldata\WindowTest while the game is closed.
-----------------------------------------------------------------------
local global    = _G
local api       = global.api
local pcall     = global.pcall
local type      = global.type
local tostring  = global.tostring
local tonumber  = global.tonumber
local ipairs    = global.ipairs
local string    = global.string
local table     = global.table
local coroutine = global.coroutine

-- After module(...), bare global names resolve in the module table, not
-- _G (spec 2.56): every global this file uses is a local above. A Lua
-- error at this file's top level crashes the game at start-up (2.55).
local Pack = module(...)

local VERSION      = "0.1.0"
local PACK         = "WindowTest"
local OVERLAY_NAME = PACK .. "UI"
local OVERLAY_PATH = PACK .. "/UI/" .. PACK .. "UI"
local PAGE         = "coui://UIGameface/WindowTest/window.html"
local TEST         = "X13"
local DEPTH        = 5
local AUTO_HIDE    = 60     -- seconds a window stays open at most
local READY_WAIT   = 15     -- seconds to wait for a window's OnReady

local KEYS = { "full", "small" }
local WINDOWS = {
	full = { sName = "WindowTestFull", sLabel = "full-screen", bFull = true },
	small = { sName = "WindowTestSmall", sLabel = "small", bFull = false, nWidth = 560, nHeight = 330, nX = 700, nY = 260 },
}

-- Kept in a global table: a module file can run more than once during
-- start-up (spec 2.46), and a second run must not start over.
local S = global.WindowTestState
if type(S) ~= "table" then
	S = { sOverlay = "none", bEntryAdded = false, bSetup = false, bShutDown = false, tWin = {}, nRuns = 0 }
	global.WindowTestState = S
end
S.nRuns = S.nRuns + 1

-----------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------
local function trace(sMsg)
	pcall(function() api.debug.Trace("[WindowTest] " .. sMsg) end)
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

local function timeText(n)
	return string.format("%.1f s", n or now())
end

local function worldName()
	local bOk, s = pcall(function() return api.world.GetCurrent() end)
	return bOk and tostring(s) or "?"
end

-- hub for the start-screen world (main menu and hub screens, also when
-- opened from a park, spec 2.50), else park
local function placeName()
	return worldName() == "startscreenglobe" and "hub" or "park"
end

-- Lua 5.3: coroutine.running() returns (thread, isMain).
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

-----------------------------------------------------------------------
-- Overlay: loaded in Setup, mapped from the tick once it has loaded
-----------------------------------------------------------------------
local function loadOverlay()
	local bOk, sErr = pcall(api.ui2.LoadOverlay, OVERLAY_NAME, OVERLAY_PATH)
	if bOk then
		S.sOverlay = "loading"
		S.nOverlayAsked = now()
	else
		S.sOverlay = "failed"
		report("overlay", "fail", "LoadOverlay failed in Setup: " .. tostring(sErr))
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
		report("overlay", "fail", "MapResources failed: " .. tostring(sErr))
		return false
	end
	S.sOverlay = "mapped"
	report("overlay", "ok", string.format("loaded in Setup (as BEAST will), mapped from the tick at %s, %.1f s after the load was asked; place: %s",
		timeText(), now() - (S.nOverlayAsked or 0), placeName()))
	return true
end

local function unloadOverlay()
	if S.sOverlay ~= "mapped" and S.sOverlay ~= "loading" then
		return
	end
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
	S.sOverlay = "unloaded"
end

-----------------------------------------------------------------------
-- Per window and place: what reached the page, and who had the mouse
-----------------------------------------------------------------------
local function stats(w)
	local sPlace = w.sPlace or "?"
	w.tStats = w.tStats or {}
	local t = w.tStats[sPlace]
	if t == nil then
		t = { nClicks = 0, nKeys = 0, nFocus = 0, nEnter = 0, sText = nil, nOver = 0, nOutside = 0,
			tMouse = { over = { n = 0, nLua = 0 }, out = { n = 0, nLua = 0 } }, sOdd = nil }
		w.tStats[sPlace] = t
	end
	return t
end

local function reportInput(key)
	local w = S.tWin[key]
	local t = stats(w)
	local sText = t.sText and ("text \"" .. t.sText .. "\" sent by Enter") or "no text sent"
	local bPass = t.nClicks > 0 and t.sText ~= nil
	report(WINDOWS[key].sLabel .. " window input (" .. w.sPlace .. ")", bPass and "ok" or "info",
		"button clicks " .. t.nClicks .. "; text box focused " .. t.nFocus .. " time(s), keys " .. t.nKeys .. ", " .. sText
		.. "; mouse entered the panel " .. t.nOver .. " time(s); see-through clicks " .. t.nOutside)
end

local function reportMouse(key)
	local w = S.tWin[key]
	local t = stats(w).tMouse
	if t.over.n + t.out.n == 0 then
		return
	end
	local function part(tPart, sWhere)
		if tPart.n == 0 then
			return sWhere .. ": no frames"
		end
		return string.format("%s: the world had it in %d of %d frames", sWhere, tPart.nLua, tPart.n)
	end
	report(WINDOWS[key].sLabel .. " window mouse (" .. w.sPlace .. ")", "info",
		part(t.over, "over the panel") .. "; " .. part(t.out, "elsewhere") .. (stats(w).sOdd and ("; " .. stats(w).sOdd) or ""))
end

-----------------------------------------------------------------------
-- Page events (in a view callback: record only, act in the tick)
-----------------------------------------------------------------------
local function onPageEvent(key, sLine)
	local w = S.tWin[key]
	if w == nil or type(sLine) ~= "string" then
		return
	end
	local sKind, sDetail = string.match(sLine, "^([^\t]*)\t?(.*)$")
	local sLabel = WINDOWS[key].sLabel
	if w.sState ~= "shown" and sKind ~= "hello" then
		w.nWhileHidden = (w.nWhileHidden or 0) + 1
		report(sLabel .. " window while hidden", "fail", w.nWhileHidden .. " page event(s) reached the hidden window; last: "
			.. clean(sKind, 20) .. " at " .. timeText() .. " (" .. placeName() .. ")")
		return
	end
	local t = stats(w)
	if sKind == "hello" then
		if not w.bHello then
			w.bHello = true
			report(sLabel .. " window page", "ok", "its script runs; view " .. clean(sDetail, 20) .. " (CSS pixels)")
		end
		return
	elseif sKind == "click" then
		t.nClicks = t.nClicks + 1
	elseif sKind == "focus" then
		if sDetail == "1" then
			t.nFocus = t.nFocus + 1
		end
	elseif sKind == "key" then
		t.nKeys = t.nKeys + 1
	elseif sKind == "text" then
		t.nEnter = t.nEnter + 1
		t.sText = clean(sDetail, 40)
	elseif sKind == "over" then
		w.bOver = sDetail == "1"
		if w.bOver then
			t.nOver = t.nOver + 1
		end
	elseif sKind == "outside" then
		t.nOutside = t.nOutside + 1
	elseif sKind == "hide" then
		w.bWantHide = true
		return
	else
		return
	end
	reportInput(key)
end

-----------------------------------------------------------------------
-- Windows: open, hide, close (from the tick or shutdown only)
-----------------------------------------------------------------------
local function showText(key)
	local w = S.tWin[key]
	return WINDOWS[key].sLabel .. "\t" .. w.sPlace .. "\t" .. AUTO_HIDE
end

local function tellPage(key)
	local w = S.tWin[key]
	if w.oUI ~= nil and w.bReady then
		pcall(w.oUI.TriggerEventAtNextAdvance, w.oUI, "WindowTest_Show", showText(key))
	end
end

local function onReady(key)
	local w = S.tWin[key]
	if w == nil or w.oUI == nil then
		return
	end
	w.bReady = true
	local bOk, sErr = pcall(function()
		w.oUI:AddEventListener("WindowTest_Event", 1, function(a, b)
			-- callbacks get (callback argument, event argument); take the event's
			local v = b
			if v == nil and type(a) ~= "table" then
				v = a
			end
			pcall(onPageEvent, key, v)
		end, w.oUI)
	end)
	if w.sState == "creating" then
		w.sState = "shown"
		w.nOpenedAt = now()
	end
	report(WINDOWS[key].sLabel .. " window ready", bOk and "ok" or "fail", string.format(
		"%s; ready %.1f s after it was made (%s)", bOk and "page ready, listening" or ("listen failed: " .. tostring(sErr)),
		now() - (w.nCreatedAt or 0), placeName()))
	tellPage(key)
end

local function onUnloaded(key)
	local w = S.tWin[key]
	if w == nil then
		return
	end
	w.sState = "unloaded"
	w.bReady = false
	report(WINDOWS[key].sLabel .. " window unloaded", "info", "the game released the view's page at " .. timeText()
		.. " (" .. placeName() .. "); it is closed on the next frame and made again when opened")
end

local function close(key, sWhy)
	local w = S.tWin[key]
	if w == nil then
		return
	end
	if w.oUI ~= nil then
		local bOk, sErr = pcall(w.oUI.Shutdown, w.oUI)
		if not bOk then
			report(WINDOWS[key].sLabel .. " window close", "fail", "Shutdown failed: " .. tostring(sErr))
		end
	end
	w.oUI = nil
	w.bReady = false
	w.sState = "none"
	if sWhy ~= nil then
		report(WINDOWS[key].sLabel .. " window close", "info", "closed at " .. timeText() .. ": " .. sWhy)
	end
end

local function create(key, sPlace)
	local tDef = WINDOWS[key]
	local w = S.tWin[key]
	w.nCreatedAt = now()
	w.sState = "creating"
	w.bReady = false
	w.bOver = false
	w.sPlace = sPlace
	w.nMade = (w.nMade or 0) + 1
	w.sMadeIn = placeName()
	local bOk, sErr = pcall(function()
		local ViewWrapper = global.require("UI2.ViewWrapper")
		local oUI = ViewWrapper:new()
		w.oUI = oUI
		local tInit = {
			sViewName = tDef.sName,
			sViewAddress = PAGE,
			bRenderToScreen = true,
			bRenderToFullScreen = tDef.bFull,
			nViewDepth = DEPTH,
			fnOnReadyCallback = function() pcall(onReady, key) end,
			fnOnUnloadedCallback = function() pcall(onUnloaded, key) end,
		}
		if not tDef.bFull then
			tInit.nViewWidth = tDef.nWidth
			tInit.nViewHeight = tDef.nHeight
		end
		oUI:Init(tInit)
		if not tDef.bFull then
			api.ui2.UpdateViewRenderToScreenPos(oUI.view, tDef.nX, tDef.nY)
		end
	end)
	if not bOk then
		report(tDef.sLabel .. " window made", "fail", "could not make the view: " .. tostring(sErr))
		close(key, nil)
		return
	end
	report(tDef.sLabel .. " window made", "ok", "view made (#" .. w.nMade .. ") at " .. timeText() .. " in the "
		.. w.sMadeIn .. ", depth " .. DEPTH .. (tDef.bFull and ", full screen" or (", " .. tDef.nWidth .. "x" .. tDef.nHeight
		.. " at screen " .. tDef.nX .. "," .. tDef.nY)) .. "; waiting for its page")
end

local function open(key, sPlace)
	local tDef = WINDOWS[key]
	if S.sOverlay ~= "mapped" and not tryMap() then
		report(tDef.sLabel .. " window open", "fail", "the pack's overlay is " .. S.sOverlay .. " at " .. timeText())
		return
	end
	S.tWin[key] = S.tWin[key] or { sState = "none" }
	local w = S.tWin[key]
	w.nOpens = (w.nOpens or 0) + 1
	w.bWantHide = false
	if w.sState == "unloaded" then
		close(key, "its page had been released")
	end
	if w.sState == "none" then
		create(key, sPlace)
		return
	end
	if w.sState == "creating" or w.sState == "shown" then
		report(tDef.sLabel .. " window open", "info", "already open at " .. timeText())
		return
	end
	-- hidden: show the same view again
	w.sPlace = sPlace
	w.bOver = false
	local bOk, sErr = pcall(function()
		w.oUI:EnableRenderToScreen()
		if not tDef.bFull then
			api.ui2.UpdateViewRenderToScreenPos(w.oUI.view, tDef.nX, tDef.nY)
		end
	end)
	if not bOk then
		report(tDef.sLabel .. " window open", "fail", "could not show it again: " .. tostring(sErr))
		return
	end
	w.sState = "shown"
	w.nOpenedAt = now()
	local sSame = w.sMadeIn ~= placeName() and (" (made in the " .. w.sMadeIn .. ", shown in the " .. placeName() .. ")") or ""
	report(tDef.sLabel .. " window shown again", "ok", "the same view, open #" .. w.nOpens .. " at " .. timeText() .. sSame)
	tellPage(key)
end

local function hide(key, sWhy)
	local w = S.tWin[key]
	if w == nil or (w.sState ~= "shown" and w.sState ~= "creating") then
		return
	end
	local bOk, sErr = pcall(function() w.oUI:DisableRenderToScreen() end)
	w.sState = bOk and "hidden" or w.sState
	w.bWantHide = false
	w.bOver = false
	report(WINDOWS[key].sLabel .. " window hide", bOk and "info" or "fail", (bOk and "hidden" or ("hide failed: " .. tostring(sErr)))
		.. " at " .. timeText() .. " by " .. sWhy .. string.format(" after %.0f s open", now() - (w.nOpenedAt or now())))
	reportMouse(key)
end

local function hideAll(sWhy)
	for _, key in ipairs(KEYS) do
		hide(key, sWhy)
	end
end

-----------------------------------------------------------------------
-- Tick (the lab's, every frame) and shutdown (the lab's, at quit)
-----------------------------------------------------------------------
local function sampleMouse(key)
	local w = S.tWin[key]
	local bOk, v = pcall(function() return api.input.LuaHasMouseFocus() end)
	local t = stats(w)
	if not bOk or type(v) ~= "boolean" then
		t.sOdd = "LuaHasMouseFocus gave " .. (bOk and type(v) or ("an error: " .. tostring(v)))
		return
	end
	local tPart = w.bOver and t.tMouse.over or t.tMouse.out
	tPart.n = tPart.n + 1
	if v then
		tPart.nLua = tPart.nLua + 1
	end
end

local function tick()
	if S.bShutDown then
		return
	end
	if S.sOverlay == "loading" then
		tryMap()
	end
	local sWorld = worldName()
	if sWorld ~= S.sWorld then
		if S.sWorld ~= nil then
			local tState = {}
			for _, key in ipairs(KEYS) do
				local w = S.tWin[key]
				if w ~= nil and w.sState ~= "none" then
					tState[#tState + 1] = WINDOWS[key].sLabel .. " " .. w.sState
				end
			end
			if #tState > 0 then
				report("world change " .. S.sWorld .. " to " .. sWorld, "info", "at " .. timeText() .. "; windows: " .. table.concat(tState, ", "))
			end
		end
		S.sWorld = sWorld
	end
	local nNow = now()
	for _, key in ipairs(KEYS) do
		local w = S.tWin[key]
		if w ~= nil then
			if w.sState == "creating" and nNow - (w.nCreatedAt or nNow) > READY_WAIT then
				report(WINDOWS[key].sLabel .. " window ready", "fail", "its page sent no OnReady in " .. READY_WAIT .. " s")
				close(key, "no OnReady")
			elseif w.sState == "unloaded" then
				close(key, "its page was released")
			elseif w.sState == "shown" then
				if w.bWantHide then
					hide(key, "its Hide button")
				elseif nNow - (w.nOpenedAt or nNow) > AUTO_HIDE then
					hide(key, "itself (" .. AUTO_HIDE .. " s)")
				else
					sampleMouse(key)
					if nNow - (w.nMouseReported or 0) >= 1 then
						w.nMouseReported = nNow
						reportMouse(key)
					end
				end
			end
		end
	end
end

local function shutdown()
	if S.bShutDown then
		return
	end
	S.bShutDown = true
	for _, key in ipairs(KEYS) do
		if S.tWin[key] ~= nil then
			close(key, nil)
		end
	end
	unloadOverlay()
end

-----------------------------------------------------------------------
-- Registration: a small entry in the game's hook list (spec 4.1); the
-- game calls its Setup after every pack has joined (2.35)
-----------------------------------------------------------------------
local function setup()
	if S.bSetup then
		return
	end
	S.bSetup = true
	local R = results()
	if R == nil or type(R.AddAction) ~= "function" then
		trace("needs BEASTLab 0.4.0 or newer; doing nothing")
		if R ~= nil then
			R.Report(TEST, "setup", "fail", "BEASTLab " .. tostring(R.VERSION) .. " has no panel buttons: needs 0.4.0")
		end
		return
	end
	report("setup", "ok", "WindowTest " .. VERSION .. ": Setup at " .. timeText() .. " (" .. placeName() .. "); "
		.. "on a coroutine that can yield: " .. (canYield() and "yes" or "no") .. "; file ran " .. S.nRuns .. " time(s)")
	-- the place comes from the current world, not from which lab page was clicked
	R.AddAction("x13-full", "X13: open full-screen window", function() open("full", placeName()) end)
	R.AddAction("x13-small", "X13: open small window", function() open("small", placeName()) end)
	R.AddAction("x13-hide", "X13: hide windows", function() hideAll("the lab button") end)
	R.AddTick("x13", tick)
	R.AddShutdown("x13", shutdown)
	loadOverlay()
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
