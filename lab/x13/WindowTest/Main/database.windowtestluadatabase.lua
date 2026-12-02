-----------------------------------------------------------------------
--  Database.WindowTestLuaDatabase
--
--  BEAST phase 0 test pack for experiment X13, a mod's own window over
--  the game (docs/2026-12-01 Initial Spec.md option D, 4.9a, section 5).
--  0.1.0 ran in session S7: a full-screen mod view works as a window,
--  but destroying it inside OnPrepareToShutdown crashed the game (2.62).
--  0.2.0 ran in session S7b: hiding the window and destroying its view
--  from the tick during play is safe, but a view still alive when the
--  quit begins crashed the game whether it was destroyed in the pack's
--  Shutdown hook or left to the game (2.62). The game destroys its own
--  hub page earlier, in StartScreenHUD.Shutdown (2.63).
--  0.3.0, session S7c: destroy the window together with the game's own
--  page. WindowTest wraps Shutdown on the game's hub and park page
--  classes (UI.Controllers.FrontEndUI, UI.Controllers.HUDUI; objects
--  look methods up on their class, common.object.lua) and destroys its
--  window right after the game's own page has shut down, in the same
--  call. Wrapped when the window opens (from the tick), on the current
--  module tables (the hub's is replaced during start-up, 2.57), and
--  checked again every 2 s.
--   - During play: Hide hides the window and destroys its view 30 frames
--     later, from the tick, as in 0.2.0. Leaving a park does not shut the
--     park page down (S7c, spec 2.64): a window opened in a park stays
--     open on the main menu until Hide or the quit.
--   - At quit: the quit steps (OnPrepareToShutdown, the pack's Shutdown
--     hook) destroy nothing; they record whether a window is still
--     alive and unmap the overlay.
--   - Every page shutdown and quit step is reported and all results are
--     copied to the clipboard as it happens, so after the game has gone
--     (or crashed) the clipboard tells how far the quit got.
--  One window: a full-screen view at depth 5 on window.html, which
--  scales itself to the screen (2.59). The placed view of 0.1.0 is gone
--  (2.60). Page listeners are added once per view (2.58).
--  It loads its overlay in Setup, as BEAST will (4.2). Its buttons, tick
--  and the OnPrepareToShutdown step are the lab's services
--  (BEASTLab.Results 0.4.0); its only patches are the two Shutdown
--  wrappers. Views are made, hidden and destroyed only from the tick or
--  right after the game's own page shuts down, never inside a view
--  callback (PZ2QoL, 2026-10) and never in the quit steps (2.62).
--  Writes nothing to saves.
--  Uninstall: delete Win64\ovldata\WindowTest while the game is closed.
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

-- After module(...), bare global names resolve in the module table, not
-- _G (spec 2.56): every global this file uses is a local above. A Lua
-- error at this file's top level crashes the game at start-up (2.55).
local Pack = module(...)

local VERSION      = "0.3.0"
local PACK         = "WindowTest"
local OVERLAY_NAME = PACK .. "UI"
local OVERLAY_PATH = PACK .. "/UI/" .. PACK .. "UI"
local PAGE         = "coui://UIGameface/WindowTest/window.html"
local TEST         = "X13"
local VIEW_NAME    = "WindowTestFull"
local DEPTH        = 5
local AUTO_HIDE    = 60     -- seconds the window stays open at most
local READY_WAIT   = 15     -- seconds to wait for the window's OnReady
local DESTROY_AFTER = 30    -- frames between hiding the window and destroying its view

-- Kept in a global table: a module file can run more than once during
-- start-up (spec 2.46), and a second run must not start over.
local S = global.WindowTestState
if type(S) ~= "table" then
	S = { sOverlay = "none", bEntryAdded = false, bSetup = false, bQuitting = false, tHooks = {},
		w = { sState = "none", nMade = 0, nDestroyed = 0, nOpens = 0 }, nRuns = 0 }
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

-- All results to the clipboard, so a quit that ends the game (cleanly or
-- not) leaves its last step there for the agent to read.
local function copyAll(sStamp)
	local R = results()
	if R == nil or type(R.CopyText) ~= "function" then
		return
	end
	pcall(function() api.input.CopyToClipboard(R.CopyText(sStamp)) end)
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
	report("overlay", "ok", string.format("loaded in Setup, mapped from the tick at %s, %.1f s after the load was asked (world %s)",
		timeText(), now() - (S.nOverlayAsked or 0), worldName()))
	return true
end

local function unloadOverlay()
	if S.sOverlay ~= "mapped" and S.sOverlay ~= "loading" then
		return "not mapped (" .. S.sOverlay .. ")"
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
	return "unmapped and unloaded after " .. nFrames .. " frame(s)" .. (canYield() and "" or " (could not wait)")
end

-----------------------------------------------------------------------
-- What reached the page, per place
-----------------------------------------------------------------------
local function place()
	return worldName() == "startscreenglobe" and "hub" or "park"
end

local function stats()
	local w = S.w
	local sPlace = w.sPlace or "?"
	w.tStats = w.tStats or {}
	local t = w.tStats[sPlace]
	if t == nil then
		t = { nClicks = 0, nFocus = 0, sText = nil, nOver = 0, nOutside = 0 }
		w.tStats[sPlace] = t
	end
	return t
end

local function reportInput()
	local t = stats()
	report("window input (" .. (S.w.sPlace or "?") .. ")", (t.nClicks > 0 and t.sText ~= nil) and "ok" or "info",
		"button clicks " .. t.nClicks .. "; text box focused " .. t.nFocus .. " time(s); "
		.. (t.sText and ("text \"" .. t.sText .. "\" sent by Enter") or "no text sent")
		.. "; mouse entered the panel " .. t.nOver .. " time(s); see-through clicks " .. t.nOutside)
end

-- in a view callback: record only; the tick acts
local function onPageEvent(sLine)
	local w = S.w
	if type(sLine) ~= "string" then
		return
	end
	local sKind, sDetail = string.match(sLine, "^([^\t]*)\t?(.*)$")
	if w.sState ~= "shown" and sKind ~= "hello" then
		w.nWhileHidden = (w.nWhileHidden or 0) + 1
		report("window while hidden", "fail", w.nWhileHidden .. " page event(s) reached the hidden window; last: "
			.. clean(sKind, 20) .. " at " .. timeText())
		return
	end
	local t = stats()
	if sKind == "hello" then
		if w.nHelloView ~= w.nMade then
			w.nHelloView = w.nMade
			report("window page", "ok", "view #" .. w.nMade .. ": its script runs; " .. clean(sDetail, 60))
		end
		return
	elseif sKind == "click" then
		t.nClicks = t.nClicks + 1
	elseif sKind == "focus" then
		if sDetail == "1" then
			t.nFocus = t.nFocus + 1
		end
	elseif sKind == "text" then
		t.sText = clean(sDetail, 40)
	elseif sKind == "over" then
		if sDetail == "1" then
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
	reportInput()
end

-----------------------------------------------------------------------
-- The window: open, hide, destroy (from the tick or the quit steps)
-----------------------------------------------------------------------
local function tellPage()
	local w = S.w
	if w.oUI ~= nil and w.bReady then
		pcall(w.oUI.TriggerEventAtNextAdvance, w.oUI, "WindowTest_Show", w.sPlace .. "\t" .. AUTO_HIDE .. "\t" .. w.nMade)
	end
end

-- The view's ready callbacks run on every OnReady its page fires (spec
-- 2.58), and the page repeats OnReady: listen and report once per view.
local function onReady(nView)
	local w = S.w
	if w.oUI == nil or w.nMade ~= nView or w.nReadyView == nView then
		return
	end
	w.nReadyView = nView
	w.bReady = true
	local bOk, sErr = pcall(function()
		w.oUI:AddEventListener("WindowTest_Event", 1, function(a, b)
			-- callbacks get (callback argument, event argument); take the event's
			local v = b
			if v == nil and type(a) ~= "table" then
				v = a
			end
			pcall(onPageEvent, v)
		end, w.oUI)
	end)
	if w.sState == "creating" then
		w.sState = "shown"
		w.nOpenedAt = now()
	end
	report("window ready", bOk and "ok" or "fail", string.format("view #%d: %s; first ready %.2f s after it was made (%s)", nView,
		bOk and "page ready, listening once" or ("listen failed: " .. tostring(sErr)), now() - (w.nCreatedAt or 0), place()))
	tellPage()
end

local function onUnloaded(nView)
	local w = S.w
	if w.nMade ~= nView then
		return
	end
	w.sState = "unloaded"
	w.bReady = false
	report("window unloaded", "info", "view #" .. nView .. ": the game released its page at " .. timeText() .. " (" .. place() .. ")")
end

-- Destroys the view. Never inside a view callback; S7 showed it must not
-- run inside OnPrepareToShutdown either (2.62).
local function destroy(sWhen)
	local w = S.w
	if w.oUI == nil then
		return false
	end
	local nView = w.nMade
	report("destroy view #" .. nView, "info", "about to destroy (" .. sWhen .. ") at " .. timeText() .. ", world " .. worldName())
	local bOk, sErr = pcall(w.oUI.Shutdown, w.oUI)
	w.oUI = nil
	w.bReady = false
	w.sState = "none"
	w.nDestroyIn = nil
	if bOk then
		w.nDestroyed = w.nDestroyed + 1
	end
	report("destroy view #" .. nView, bOk and "ok" or "fail", (bOk and "destroyed" or ("Shutdown failed: " .. tostring(sErr)))
		.. " (" .. sWhen .. ") at " .. timeText() .. "; the game carried on")
	return bOk
end

local function create()
	local w = S.w
	w.nMade = w.nMade + 1
	local nView = w.nMade
	w.nCreatedAt = now()
	w.sState = "creating"
	w.bReady = false
	w.sPlace = place()
	local bOk, sErr = pcall(function()
		local ViewWrapper = global.require("UI2.ViewWrapper")
		local oUI = ViewWrapper:new()
		w.oUI = oUI
		oUI:Init({
			sViewName = VIEW_NAME,
			sViewAddress = PAGE,
			bRenderToScreen = true,
			bRenderToFullScreen = true,
			nViewDepth = DEPTH,
			fnOnReadyCallback = function() pcall(onReady, nView) end,
			fnOnUnloadedCallback = function() pcall(onUnloaded, nView) end,
		})
	end)
	if not bOk then
		report("window made", "fail", "view #" .. nView .. ": could not make it: " .. tostring(sErr))
		w.sState = "none"
		w.oUI = nil
		return
	end
	report("window made", "ok", "view #" .. nView .. " made at " .. timeText() .. " (" .. w.sPlace .. "), full screen, depth " .. DEPTH)
end

-----------------------------------------------------------------------
-- Close the window with the game's own page: wrap Shutdown on the hub
-- and park page classes. The game's page object looks Shutdown up on its
-- class at call time, so wrapping the class reaches the page that exists.
-----------------------------------------------------------------------
local GAME_PAGES = {
	{ sKey = "ui.controllers.frontendui", sWhere = "hub" },
	{ sKey = "ui.controllers.hudui", sWhere = "park" },
}

-- runs right after the game's own page has shut down (not in a view callback)
local function onGamePageShutdown(sWhere)
	local w = S.w
	S.nPageShutdowns = (S.nPageShutdowns or 0) + 1
	local sAlive = w.oUI ~= nil and ("view #" .. w.nMade .. " alive (" .. w.sState .. "): destroying it now") or "no view alive"
	report("game page shutdown (" .. sWhere .. ")", "info", "the game shut its " .. sWhere .. " page down at " .. timeText()
		.. ", world " .. worldName() .. "; " .. sAlive)
	copyAll(sWhere .. " page shut down")
	if w.oUI ~= nil then
		destroy("right after the game's " .. sWhere .. " page shut down")
		copyAll("window destroyed with the " .. sWhere .. " page")
	end
end

-- Test equipment only: this wraps again whenever anything sits on top of
-- its wrapper, another mod's wrapper included. Harmless alone (a second
-- layer only calls onGamePageShutdown twice, and the second call finds no
-- window), but two mods doing this would wrap each other every 2 s. BEAST
-- must follow the lab's rule instead (spec 4.10): wrap again only for a
-- new module table or when the original function comes back.
local function hookGamePages(sWhy)
	for _, tPage in ipairs(GAME_PAGES) do
		local tModule = global.package.loaded[tPage.sKey]
		local tHook = S.tHooks[tPage.sKey]
		if type(tModule) == "table" and type(tModule.Shutdown) == "function"
			and (tHook == nil or tHook.tModule ~= tModule or tModule.Shutdown ~= tHook.fnWrapper) then
			local fnOld = tModule.Shutdown
			local sWhere = tPage.sWhere
			local fnWrapper = function(oUI, ...)
				local tResult = table.pack(fnOld(oUI, ...))
				pcall(onGamePageShutdown, sWhere)
				return table.unpack(tResult, 1, tResult.n)
			end
			tModule.Shutdown = fnWrapper
			local nTables = (tHook and tHook.nTables or 0) + ((tHook == nil or tHook.tModule ~= tModule) and 1 or 0)
			S.tHooks[tPage.sKey] = { tModule = tModule, fnWrapper = fnWrapper, nTables = nTables }
			report("hook " .. sWhere .. " page", "ok", "wrapped " .. tPage.sKey .. ".Shutdown (" .. sWhy .. ") at " .. timeText()
				.. "; module table #" .. nTables)
		end
	end
end

local function open()
	local w = S.w
	if S.bQuitting then
		return
	end
	pcall(hookGamePages, "window opened")
	if S.sOverlay ~= "mapped" and not tryMap() then
		report("window open", "fail", "the pack's overlay is " .. S.sOverlay .. " at " .. timeText())
		return
	end
	w.nOpens = w.nOpens + 1
	w.bWantHide = false
	if w.sState == "unloaded" then
		destroy("its page had been released")
	end
	if w.sState == "none" then
		create()
		return
	end
	if w.sState == "creating" or w.sState == "shown" then
		report("window open", "info", "already open at " .. timeText())
		return
	end
	-- hidden and waiting to be destroyed: show it again instead
	local bOk, sErr = pcall(function() w.oUI:EnableRenderToScreen() end)
	if not bOk then
		report("window open", "fail", "could not show it again: " .. tostring(sErr))
		return
	end
	w.nDestroyIn = nil
	w.sState = "shown"
	w.nOpenedAt = now()
	w.sPlace = place()
	report("window shown again", "ok", "view #" .. w.nMade .. " shown again before it was destroyed, at " .. timeText())
	tellPage()
end

local function hide(sWhy)
	local w = S.w
	if w.sState ~= "shown" then
		return
	end
	local bOk, sErr = pcall(function() w.oUI:DisableRenderToScreen() end)
	w.bWantHide = false
	if not bOk then
		report("window hide", "fail", "hide failed: " .. tostring(sErr))
		return
	end
	w.sState = "hidden"
	w.nDestroyIn = DESTROY_AFTER
	report("window hide", "info", string.format("view #%d hidden at %s by %s after %.0f s open; destroyed in %d frames",
		w.nMade, timeText(), sWhy, now() - (w.nOpenedAt or now()), DESTROY_AFTER))
end

-----------------------------------------------------------------------
-- The tick (the lab's, every frame)
-----------------------------------------------------------------------
local function tick()
	if S.bQuitting then
		return
	end
	if S.sOverlay == "loading" then
		tryMap()
	end
	local sWorld = worldName()
	if sWorld ~= S.sWorld then
		if S.sWorld ~= nil and S.w.sState ~= "none" then
			report("world change " .. S.sWorld .. " to " .. sWorld, "info", "at " .. timeText() .. "; window " .. S.w.sState)
		end
		S.sWorld = sWorld
	end
	local w = S.w
	local nNow = now()
	-- keep the Shutdown wrappers in place once a window has been opened
	if w.nMade > 0 and nNow - (S.nHooksChecked or 0) >= 2 then
		S.nHooksChecked = nNow
		pcall(hookGamePages, "checked again")
	end
	if w.sState == "creating" and nNow - (w.nCreatedAt or nNow) > READY_WAIT then
		report("window ready", "fail", "view #" .. w.nMade .. ": its page sent no OnReady in " .. READY_WAIT .. " s")
		destroy("no OnReady")
	elseif w.sState == "unloaded" then
		destroy("its page was released")
	elseif w.sState == "shown" then
		if w.bWantHide then
			hide("its Hide button")
		elseif nNow - (w.nOpenedAt or nNow) > AUTO_HIDE then
			hide("itself (" .. AUTO_HIDE .. " s)")
		end
	elseif w.sState == "hidden" and w.nDestroyIn ~= nil then
		w.nDestroyIn = w.nDestroyIn - 1
		if w.nDestroyIn <= 0 then
			destroy("from the tick, during play, hidden " .. DESTROY_AFTER .. " frames")
		end
	end
end

-----------------------------------------------------------------------
-- Quit, in the game's order. Step 1: OnPrepareToShutdown (through the
-- lab's wrapper). Step 2: the pack's Shutdown hook (from
-- BaseGame.Shutdown). Neither destroys a view (2.62): by then the window
-- should be gone with the game's own page. They record whether it is,
-- and step 1 unmaps the overlay.
-----------------------------------------------------------------------
local function aliveText()
	local w = S.w
	return w.oUI ~= nil and ("view #" .. w.nMade .. " STILL ALIVE (" .. w.sState .. ")") or "no view alive"
end

local function quitStep1()
	if S.bQuitting then
		return
	end
	S.bQuitting = true
	local sAlive = aliveText()
	report("quit 1 OnPrepareToShutdown", "info", "at " .. timeText() .. ", world " .. worldName() .. "; " .. sAlive
		.. "; game pages shut down before: " .. (S.nPageShutdowns or 0) .. "; unmapping the overlay")
	copyAll("quit 1 started")
	local sDone = unloadOverlay()
	report("quit 1 OnPrepareToShutdown", S.w.oUI == nil and "ok" or "fail", "at " .. timeText() .. "; " .. sAlive .. "; overlay " .. sDone)
	copyAll("quit 1 done")
end

local function quitStep2()
	if S.bStep2 then
		return
	end
	S.bStep2 = true
	report("quit 2 Shutdown hook", "info", "called at " .. timeText() .. ", world " .. worldName() .. "; " .. aliveText()
		.. "; quit 1 " .. (S.bQuitting and "ran" or "did not run") .. "; nothing destroyed here")
	report("quit 2 done", "ok", "at " .. timeText() .. "; nothing after this is ours")
	copyAll("quit 2 done")
end

-----------------------------------------------------------------------
-- Registration: a small entry in the game's hook list (spec 4.1) with
-- Setup (runs after every pack has joined, 2.35) and Shutdown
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
	report("setup", "ok", "WindowTest " .. VERSION .. ": Setup at " .. timeText() .. " (world " .. worldName() .. "); "
		.. "can yield: " .. (canYield() and "yes" or "no") .. "; file ran " .. S.nRuns .. " time(s)")
	R.AddAction("x13-open", "X13: open window", function() open() end)
	R.AddTick("x13", tick)
	R.AddShutdown("x13", quitStep1)
	loadOverlay()
end

local Entry = {
	Setup = function()
		local bOk, sErr = pcall(setup)
		if not bOk then
			report("setup", "fail", tostring(sErr))
		end
	end,
	Shutdown = function()
		if not S.bSetup then
			return
		end
		local bOk, sErr = pcall(quitStep2)
		if not bOk then
			report("quit 2 Shutdown hook", "fail", tostring(sErr))
			copyAll("quit 2 failed")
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
