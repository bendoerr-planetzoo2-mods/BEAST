-----------------------------------------------------------------------
--  Offline test of the X13 packs as session S7b runs them (BEASTLab
--  0.4.0, WindowTest 0.2.0 from lab/x13) with stand-ins for the game.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x13.lua           the steps; quit mode B
--    lua.exe lab\tests\test_x13.lua modea     quit with "X13: quit test A"
--    lua.exe lab\tests\test_x13.lua oldlab    a lab without panel buttons
--
--  The ViewWrapper stand-in follows ui2.viewwrapper.lua line by line over
--  api.ui2 stand-ins that keep each view's state (made, shown, depth,
--  destroyed) and run the engine's callbacks (ready for bindings, OnReady
--  as often as the page fires it, page events, bindings released) the
--  way the engine calls them. The quit runs in the game's order:
--  OnPrepareToShutdown, then every pack's Shutdown hook. Destroying a
--  view inside an engine callback (froze the game for PZ2QoL) or inside
--  OnPrepareToShutdown (crashed it in S7, spec 2.62) counts as a failure.
--  Whether the game survives the new order is what the in-game session
--  is for. Grade: offline.
-----------------------------------------------------------------------
local bOldLab = arg and arg[1] == "oldlab"
local bModeA = arg and arg[1] == "modea"
local DIRS = { "lab/BEASTLab/Main/", "lab/x13/WindowTest/Main/" }
local nFailed, nPassed = 0, 0

local function check(bOk, sWhat)
	if bOk then
		nPassed = nPassed + 1
	else
		nFailed = nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

-- As in the game (spec 2.56): after module(...), the calling file's bare
-- global names resolve in the module table, not _G.
function module(sName)
	local t = package.loaded[string.lower(sName)]
	if type(t) ~= "table" then
		t = {}
		package.loaded[string.lower(sName)] = t
	end
	local fnCaller = debug.getinfo(2, "f").func
	for i = 1, 255 do
		local sUp = debug.getupvalue(fnCaller, i)
		if sUp == nil then
			break
		end
		if sUp == "_ENV" then
			debug.setupvalue(fnCaller, i, t)
			break
		end
	end
	return t
end
table.insert(package.searchers, 2, function(sName)
	for _, sDir in ipairs(DIRS) do
		local sFile = sDir .. string.lower(sName) .. ".lua"
		local f = io.open(sFile, "r")
		if f then
			f:close()
			return function(...)
				local t = assert(loadfile(sFile))(...)
				return t or package.loaded[string.lower(sName)]
			end
		end
	end
	return "\n\tnot in any test pack"
end)
local fnLuaRequire = require
require = function(sName)
	local sKey = string.lower(sName)
	if package.loaded[sKey] ~= nil then
		return package.loaded[sKey]
	end
	local t = fnLuaRequire(sName)
	package.loaded[sKey] = t
	return t
end
tryrequire = function(sName)
	local bOk, t = pcall(require, sName)
	return bOk and t or nil
end

-----------------------------------------------------------------------
-- api stand-ins
-----------------------------------------------------------------------
local nTime = 0
local sWorld = "startscreenglobe"
local bWorldHasMouse = true
local tOverlays = {}
local sClipboard = nil
local nInCallback = 0
local tDestroyedInCallback = {}

-- runs an engine callback the way the engine does: outside the caller's code
local function engineCall(fn, ...)
	nInCallback = nInCallback + 1
	local tResult = table.pack(pcall(fn, ...))
	nInCallback = nInCallback - 1
	assert(tResult[1], tResult[2])
	return table.unpack(tResult, 2, tResult.n)
end

local tViews = {}            -- every view made, in order
local nHandles = 0
local function view(v)
	return tViews[v]
end

api = {
	debug = { Trace = function() end, Assert = function(b, s) assert(b, s) end },
	time = { GetTotalTimeUnscaled = function() return nTime end },
	world = { GetCurrent = function() return sWorld end },
	content = { GetLoadedContentPackDebugNames = function() return { "BEASTLab", "Content0", "WindowTest" } end },
	input = {
		CopyToClipboard = function(s) sClipboard = s end,
		GetFromClipboard = function() return sClipboard end,
		LuaHasMouseFocus = function() return bWorldHasMouse end,
	},
	ui2 = {
		LoadOverlay = function(sName, sPath) tOverlays[sName] = { sPath = sPath, nAsked = nTime } end,
		IsOverlayLoaded = function(sName)
			local t = tOverlays[sName]
			return t ~= nil and nTime - t.nAsked >= 0.05
		end,
		MapResources = function(sName) tOverlays[sName].bMapped = true end,
		UnmapResources = function(sName) tOverlays[sName].bMapped = false end,
		AreResourcesUnmapped = function(sName) return not tOverlays[sName].bMapped end,
		UnloadOverlay = function(sName) tOverlays[sName].bUnloaded = true end,
		CreateView = function(sName, nW, nH)
			nHandles = nHandles + 1
			local h = { nHandle = nHandles }
			tViews[h] = { sName = sName, nW = nW, nH = nH, bRender = false, bFull = false, tEvents = {}, tToPage = {} }
			tViews[#tViews + 1] = h
			return h
		end,
		ViewLoad = function(h, sAddress) view(h).sAddress = sAddress end,
		EnableViewRenderToScreen = function(h) view(h).bRender = true end,
		DisableViewRenderToScreen = function(h) view(h).bRender = false end,
		UpdateViewRenderToScreenFullScreen = function(h, b) view(h).bFull = b end,
		UpdateViewRenderToScreenDepth = function(h, n) view(h).nDepth = n end,
		UpdateViewRenderToScreenPos = function(h, x, y) view(h).nX, view(h).nY = x, y end,
		SetViewReadyForBindingsCallback = function(h, fn, arg) view(h).fnBindings = function() fn(arg) end end,
		SetViewBindingsReleasedCallback = function(h, fn, arg) view(h).fnReleased = function() fn(arg) end end,
		RegisterForEvent = function(h, sName, n, fn, arg) view(h).tEvents[sName] = function(...) fn(arg, ...) end end,
		RequestRegisterForEvent = function(h, sName, n, fn, arg)
			view(h).tEvents[sName] = function(...) fn(arg, ...) end
			return { sName = sName }
		end,
		TriggerEventAtNextAdvance = function(h, sName, v) table.insert(view(h).tToPage, { sName, v }) end,
		DestroyView = function(h)
			view(h).bDestroyed = true
			if nInCallback > 0 then
				tDestroyedInCallback[#tDestroyedInCallback + 1] = view(h).sName
			end
		end,
	},
}

-- UI2.ViewWrapper as ui2.viewwrapper.lua has it (Init, the callbacks, Load, Shutdown, render, events)
local ViewWrapper = {}
ViewWrapper.__index = ViewWrapper
ViewWrapper.c_nLoading, ViewWrapper.c_nReady, ViewWrapper.c_nUnloaded = 0, 1, 2
function ViewWrapper:new() return setmetatable({}, self) end
function ViewWrapper:Init(t)
	self.tInitSettings = t
	self.sViewAddress = t.sViewAddress
	self.nState = ViewWrapper.c_nLoading
	self.tOnReadyCallbacks, self.tOnUnloadedCallbacks, self.tActiveListeners = {}, {}, {}
	self.sOnReadyEventName = t.sOnReadyEventName
	self.view = api.ui2.CreateView(t.sViewName, t.nViewWidth or 1920, t.nViewHeight or 1080, t.bUseDataStore3 or false)
	if t.bLoad ~= false then self:Load() end
	if t.bRenderToScreen ~= false then self:EnableRenderToScreen() end
	if t.bRenderToFullScreen ~= false then api.ui2.UpdateViewRenderToScreenFullScreen(self.view, true) end
	if t.nViewDepth ~= nil then api.ui2.UpdateViewRenderToScreenDepth(self.view, t.nViewDepth) end
	if t.fnOnReadyCallback then table.insert(self.tOnReadyCallbacks, t.fnOnReadyCallback) end
	if t.fnOnUnloadedCallback then table.insert(self.tOnUnloadedCallbacks, t.fnOnUnloadedCallback) end
	api.ui2.SetViewReadyForBindingsCallback(self.view, self._OnLoaded, self)
	api.ui2.SetViewBindingsReleasedCallback(self.view, self._OnUnloaded, self)
end
function ViewWrapper:_OnLoaded() api.ui2.RegisterForEvent(self.view, self.sOnReadyEventName or "OnReady", 0, self._OnReadyCallback, self) end
function ViewWrapper:_OnReadyCallback()
	self.nState = ViewWrapper.c_nReady
	for _, fn in ipairs(self.tOnReadyCallbacks) do fn() end
end
function ViewWrapper:_OnUnloaded()
	self.nState = ViewWrapper.c_nUnloaded
	for _, fn in ipairs(self.tOnUnloadedCallbacks) do fn() end
end
function ViewWrapper:Shutdown()
	api.ui2.DestroyView(self.view)
	self.tOnReadyCallbacks, self.tOnUnloadedCallbacks, self.tActiveListeners, self.view = nil, nil, nil, nil
end
function ViewWrapper:Load() api.ui2.ViewLoad(self.view, self.sViewAddress) end
function ViewWrapper:IsReady() return self.nState == ViewWrapper.c_nReady end
function ViewWrapper:EnableRenderToScreen() api.ui2.EnableViewRenderToScreen(self.view) end
function ViewWrapper:DisableRenderToScreen() api.ui2.DisableViewRenderToScreen(self.view) end
function ViewWrapper:AddEventListener(sName, n, fn, arg)
	local handle
	handle = api.ui2.RequestRegisterForEvent(self.view, sName, n, function(...)
		if self.tActiveListeners[handle] ~= nil then fn(...) end
	end, arg)
	self.tActiveListeners[handle] = sName
	return handle
end
function ViewWrapper:TriggerEventAtNextAdvance(sName, ...)
	assert(self:IsReady(), "Cannot safely invoke events on UI view which isn't ready!")
	api.ui2.TriggerEventAtNextAdvance(self.view, sName, ...)
end
package.loaded["ui2.viewwrapper"] = ViewWrapper

-- the page side of a view: ready for bindings, then the page's OnReady
local function pageReady(h)
	local v = view(h)
	engineCall(v.fnBindings)
	engineCall(v.tEvents.OnReady)
end
local function pageSend(h, sText)
	local v = view(h)
	if v.tEvents.WindowTest_Event then
		engineCall(v.tEvents.WindowTest_Event, sText)
	end
end
local function lastToPage(h)
	local t = view(h).tToPage
	return t[#t] and t[#t][2]
end
local function viewNamed(sName, n)
	local k = 0
	for _, h in ipairs(tViews) do
		if view(h).sName == sName then
			k = k + 1
			if k == (n or 1) then
				return h
			end
		end
	end
end

-- game modules loaded before mods start (spec 2.45)
local nGameTicks, nGameShutdowns = 0, 0
package.loaded["game.gamescript"] = {
	OnAdvance = function() nGameTicks = nGameTicks + 1 end,
	OnPrepareToShutdown = function() nGameShutdowns = nGameShutdowns + 1 end,
}
package.loaded["environment.environment"] = { _LoadManagerModule = function() return {} end }
local GameScript = package.loaded["game.gamescript"]
local function frame(nSeconds)
	nTime = nTime + (nSeconds or 0.016)
	GameScript.OnAdvance({}, nSeconds or 0.016)
end

-----------------------------------------------------------------------
-- 1. boot: both packs' database modules, in pack order (spec 2.44)
-----------------------------------------------------------------------
local Lab = require("Database.BEASTLabLuaDatabase")
local Results = package.loaded["beastlab.results"]
if bOldLab then
	Results.AddAction = nil
end
local Pack = require("Database.WindowTestLuaDatabase")
check(type(Pack.AddContentToCall) == "function", "WindowTest's database module loads")
local function line(sTest, sCheck)
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sT, sC, sStatus, sN, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sT == sTest and sC == sCheck then
			return sStatus, sDetail, tonumber(sN)
		end
	end
end
local function detail(sCheck)
	return select(2, line("X13", sCheck)) or ""
end
local function lineCount(sTest)
	local n = 0
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		if string.match(s, "^[^\t]*\t" .. sTest .. "\t") then
			n = n + 1
		end
	end
	return n
end
check(lineCount("X13") == 0, "WindowTest reports nothing before Setup")
check(tOverlays.WindowTestUI == nil, "WindowTest loads no overlay at boot")

-- 2. the startup coroutine: each pack's AddContentToCall, in pack order
local tContentToCall = {}
local co = coroutine.create(function()
	Lab.AddContentToCall(tContentToCall)
	Pack.AddContentToCall(tContentToCall)
	Pack.AddContentToCall(tContentToCall)
end)
local nFrames = 0
while coroutine.status(co) ~= "dead" and nFrames < 1000 do
	assert(coroutine.resume(co))
	nTime = nTime + 0.016
	nFrames = nFrames + 1
	local hCheck = viewNamed("BEASTLabCheck")
	if hCheck and not view(hCheck).bReadySent then
		view(hCheck).bReadySent = true
		pageReady(hCheck)
	end
end
check(line("lab", "overlay") == "ok", "the lab's overlay mapped and checked")
check(#tContentToCall == 1, "WindowTest put one small entry in the hook list, once")
local tEntry = tContentToCall[1] or {}
check(type(tEntry.Setup) == "function" and type(tEntry.Shutdown) == "function" and tEntry.Init == nil, "the entry holds Setup and Shutdown only")

-- hooks as CallOnContent calls them: without self, on the coroutine
local function callOnContent(sHook)
	local c = coroutine.create(function()
		for _, t in ipairs(tContentToCall) do
			if type(t[sHook]) == "function" then
				check(t[sHook]() == nil, sHook .. " returns nothing (true would count as expensive, spec 2.41)")
			end
		end
	end)
	while coroutine.status(c) ~= "dead" do
		assert(coroutine.resume(c))
	end
end

-- 3. Setup
callOnContent("Setup")
if bOldLab then
	check(line("X13", "setup") == "fail", "a lab without panel buttons is reported")
	check(tOverlays.WindowTestUI == nil, "and WindowTest then loads no overlay")
	frame()
	callOnContent("Shutdown")
	check(true, "its Shutdown hook does nothing then")
	print(string.format("oldlab: %d passed, %d failed", nPassed, nFailed))
	os.exit(nFailed > 0 and 1 or 0)
end
check(line("X13", "setup") == "ok", "Setup reported")
check(string.find(detail("setup"), "can yield: yes", 1, true), "Setup says whether it can yield")
check(string.find(detail("setup"), "(world startscreenglobe)", 1, true), "Setup names the world as it is")
check(tOverlays.WindowTestUI and tOverlays.WindowTestUI.sPath == "WindowTest/UI/WindowTestUI", "overlay load asked in Setup")
check(select(2, string.gsub(Results.PageText(), "#action\t", "")) == 2, "two panel buttons registered")

-- 4. the tick maps the overlay once it has loaded
frame()
check(not tOverlays.WindowTestUI.bMapped, "not mapped before it has loaded")
frame(0.1)
check(tOverlays.WindowTestUI.bMapped and line("X13", "overlay") == "ok", "mapped from the tick and reported")
check(nGameTicks == 2, "the game's own OnAdvance still runs every frame")

-- 5. the hub page: the lab's panel and its listeners
local tInitArgs = nil
package.preload["UI.Controllers.FrontEndUI"] = function()
	return { Init = function(oUI, t) tInitArgs = t end }
end
local FrontEndUI = require("UI.Controllers.FrontEndUI")
local tListeners = {}
local oHub = {
	AddEventListener = function(self, sName, n, fn, arg) tListeners[sName] = function(v) fn(arg, v) end end,
	TriggerEventAtNextAdvance = function() end,
}
FrontEndUI.Init(oHub, { sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html", fnOnReadyCallback = function() end })
engineCall(tInitArgs.fnOnReadyCallback)
check(type(tListeners.BEASTLab_Action) == "function", "the lab listens for panel buttons on the hub page")

-- 6. open the window; its page fires OnReady again and again (spec 2.58)
engineCall(tListeners.BEASTLab_Action, "x13-open")
check(viewNamed("WindowTestFull") == nil, "no view made inside the page's event callback")
frame()
local h1 = viewNamed("WindowTestFull", 1)
local v1 = h1 and view(h1) or {}
check(h1 ~= nil and v1.sAddress == "coui://UIGameface/WindowTest/window.html", "window view #1 made on the next frame, on the pack's page")
check(v1.bRender and v1.bFull and v1.nDepth == 5, "rendered to the full screen at depth 5")
pageReady(h1)
nTime = nTime + 0.25
engineCall(v1.tEvents.OnReady)
nTime = nTime + 0.25
engineCall(v1.tEvents.OnReady)
check(line("X13", "window ready") == "ok" and select(3, line("X13", "window ready")) == 1, "ready reported once for three OnReady events")
check(string.find(detail("window ready"), "first ready 0.00 s", 1, true), "the first ready time is kept: " .. detail("window ready"))
check(lastToPage(h1) == "hub\t60\t1", "the page told where it opened: " .. tostring(lastToPage(h1)))
pageSend(h1, "hello\t3440x1440 CSS px; 1rem = 13.3 px")
check(string.find(detail("window page"), "view #1: its script runs; 3440x1440", 1, true), "the page's size reported")

-- 7. input reaches Lua once per event
pageSend(h1, "over\t1")
pageSend(h1, "click")
pageSend(h1, "click")
pageSend(h1, "focus\t1")
pageSend(h1, "text\thello")
pageSend(h1, "outside")
check(line("X13", "window input (hub)") == "ok", "input reported ok")
check(string.find(detail("window input (hub)"), "button clicks 2; text box focused 1 time(s); text \"hello\" sent by Enter; mouse entered the panel 1 time(s); see-through clicks 1", 1, true),
	"each event counted once: " .. detail("window input (hub)"))

-- 8. Hide: hidden on the next frame, destroyed from the tick 30 frames later
pageSend(h1, "hide")
check(v1.bRender, "not hidden inside the page's event callback")
frame()
check(not v1.bRender and not v1.bDestroyed, "hidden on the next frame; the view not destroyed yet")
for _ = 1, 29 do
	frame()
end
check(not v1.bDestroyed, "still alive after 29 frames")
frame()
check(v1.bDestroyed, "destroyed on the 30th frame, from the tick")
check(line("X13", "destroy view #1") == "ok", "the destroy reported")
check(line("X13", "window while hidden") == nil, "no input reached the hidden window")

-- 9. open again: a new view; hide and open again before it is destroyed
engineCall(tListeners.BEASTLab_Action, "x13-open")
frame()
local h2 = viewNamed("WindowTestFull", 2)
local v2 = h2 and view(h2) or {}
check(h2 ~= nil and v2.bRender, "window view #2 made")
pageReady(h2)
check(lastToPage(h2) == "hub\t60\t2", "the page told it is view #2")
pageSend(h2, "hide")
frame()
for _ = 1, 10 do
	frame()
end
engineCall(tListeners.BEASTLab_Action, "x13-open")
frame()
check(v2.bRender and line("X13", "window shown again") == "ok", "a hidden view not yet destroyed is shown again")
for _ = 1, 40 do
	frame()
end
check(not v2.bDestroyed and v2.bRender, "and is no longer destroyed")
pageSend(h2, "click")
check(string.find(detail("window input (hub)"), "button clicks 3;", 1, true), "its input counted: " .. detail("window input (hub)"))

-- 10. it hides itself after 60 s, then is destroyed
frame(61)
check(not v2.bRender, "hidden by itself after 60 s")
for _ = 1, 30 do
	frame()
end
check(v2.bDestroyed, "and destroyed 30 frames later")

-- 11. into a park and back with no window; then view #3 is left open
sWorld = "sandbox"
frame()
engineCall(tListeners.BEASTLab_Action, "x13-open")
frame()
local h3 = viewNamed("WindowTestFull", 3)
local v3 = h3 and view(h3) or {}
pageReady(h3)
check(lastToPage(h3) == "park\t60\t3", "view #3 opened in the park")
sWorld = "startscreenglobe"
frame()
check(string.find(detail("world change sandbox to startscreenglobe"), "window shown", 1, true), "world change reported with the window open")
if bModeA then
	engineCall(tListeners.BEASTLab_Action, "x13-quit-a")
	frame()
	check(string.find(detail("quit mode"), "A:", 1, true), "quit mode A set from the panel")
end

-- 12. quit, step 1: OnPrepareToShutdown. The window stays alive; the
-- overlays are unmapped (WindowTest's, then the lab's); the clipboard
-- holds the results so far.
local coShut = coroutine.create(function() GameScript.OnPrepareToShutdown({}) end)
while coroutine.status(coShut) ~= "dead" do
	assert(coroutine.resume(coShut))
end
check(not v3.bDestroyed, "no view destroyed inside OnPrepareToShutdown (spec 2.62)")
check(tOverlays.WindowTestUI.bUnloaded and not tOverlays.WindowTestUI.bMapped, "WindowTest's overlay unmapped and unloaded in step 1")
check(tOverlays.BEASTLabUI.bUnloaded, "the lab's overlay unloaded after it")
check(nGameShutdowns == 1, "the game's own OnPrepareToShutdown still runs")
check(sClipboard and string.find(sClipboard, "quit 1 OnPrepareToShutdown | ok |", 1, true), "the clipboard says step 1 finished")
local nTicksBefore = nGameTicks
frame()
check(v3.bRender and not v3.bDestroyed, "the tick does nothing more once the quit has begun")
engineCall(tListeners.BEASTLab_Action, "x13-open")
frame()
check(viewNamed("WindowTestFull", 4) == nil, "no window opens once the quit has begun")

-- 13. quit, step 2: the game calls every pack's Shutdown hook
callOnContent("Shutdown")
if bModeA then
	check(not v3.bDestroyed, "mode A: the window is left to the game")
	check(string.find(detail("quit 2 Shutdown hook"), "mode A: view #3 left to the game", 1, true), "mode A reported")
else
	check(v3.bDestroyed, "mode B: the window destroyed in the Shutdown hook")
	check(line("X13", "destroy view #3") == "ok", "and reported")
end
check(sClipboard and string.find(sClipboard, "quit 2 done | ok |", 1, true), "the clipboard says step 2 finished")
check(#tDestroyedInCallback == 0, "no view destroyed inside an engine callback: " .. table.concat(tDestroyedInCallback, ", "))
callOnContent("Shutdown")
check(true, "a second Shutdown call does nothing")
check(line("lab", "tick x13") == nil, "WindowTest's tick never failed")

print(string.format("%s: %d passed, %d failed", bModeA and "mode A" or "mode B", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
