-----------------------------------------------------------------------
--  Offline test of the X13 packs as session S7c runs them (BEASTLab
--  0.4.0, WindowTest 0.3.0 from lab/x13) with stand-ins for the game.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x13.lua           the steps; the quit shuts the
--                                              hub page down first, as the game does
--    lua.exe lab\tests\test_x13.lua nohook     the hub page never shuts down
--                                              before the quit steps
--    lua.exe lab\tests\test_x13.lua oldlab    a lab without panel buttons
--
--  The ViewWrapper stand-in follows ui2.viewwrapper.lua line by line over
--  api.ui2 stand-ins that keep each view's state (made, shown, depth,
--  destroyed) and run the engine's callbacks (ready for bindings, OnReady
--  as often as the page fires it, page events, bindings released) the
--  way the engine calls them. The game's hub and park page classes have
--  Shutdown, and their page objects look it up on the class at call time
--  (common.object.lua). The quit runs in the game's order: the hub page
--  shuts down (StartScreenHUD.Shutdown), then the park page if one was
--  opened (leaving a park for the menu does not shut it down, 2.64), then
--  OnPrepareToShutdown, then every pack's Shutdown hook. Destroying a
--  view inside an engine
--  callback (froze the game for PZ2QoL) or in either quit step (crashed
--  it in S7 and S7b, spec 2.62) counts as a failure. Whether the game
--  survives is what the in-game session is for. Grade: offline.
-----------------------------------------------------------------------
local bOldLab = arg and arg[1] == "oldlab"
local bNoHook = arg and arg[1] == "nohook"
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
check(string.find(detail("setup"), "WindowTest 0.3.0", 1, true), "Setup names the version")
check(string.find(detail("setup"), "(world startscreenglobe)", 1, true), "Setup names the world as it is")
check(tOverlays.WindowTestUI and tOverlays.WindowTestUI.sPath == "WindowTest/UI/WindowTestUI", "overlay load asked in Setup")
check(select(2, string.gsub(Results.PageText(), "#action\t", "")) == 1, "one panel button registered")

-- 4. the tick maps the overlay once it has loaded
frame()
check(not tOverlays.WindowTestUI.bMapped, "not mapped before it has loaded")
frame(0.1)
check(tOverlays.WindowTestUI.bMapped and line("X13", "overlay") == "ok", "mapped from the tick and reported")
check(nGameTicks == 2, "the game's own OnAdvance still runs every frame")

-- 5. the game's page classes, as common.object makes them: a page object
-- looks its methods up on its class at call time. The hub's page object
-- is made at start-up; the park's when a park opens.
local nHubShutdowns, nParkShutdowns = 0, 0
local tInitArgs = nil
local function pageClass(fnInit, fnShutdown)
	local c = { Init = fnInit, Shutdown = fnShutdown }
	c.__index = c
	return c
end
package.preload["UI.Controllers.FrontEndUI"] = function()
	return pageClass(function(oUI, t) tInitArgs = t end, function() nHubShutdowns = nHubShutdowns + 1 end)
end
package.preload["UI.Controllers.HUDUI"] = function()
	return pageClass(function() end, function() nParkShutdowns = nParkShutdowns + 1 end)
end
local FrontEndUI = require("UI.Controllers.FrontEndUI")
local HUDUI = require("UI.Controllers.HUDUI")
local tListeners = {}
local oHub = setmetatable({
	AddEventListener = function(self, sName, n, fn, arg) tListeners[sName] = function(v) fn(arg, v) end end,
	TriggerEventAtNextAdvance = function() end,
}, FrontEndUI)
FrontEndUI.Init(oHub, { sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html", fnOnReadyCallback = function() end })
engineCall(tInitArgs.fnOnReadyCallback)
check(type(tListeners.BEASTLab_Action) == "function", "the lab listens for panel buttons on the hub page")
check(line("X13", "hook hub page") == nil, "no page hooked before a window opens")

-- 6. open the window; its page fires OnReady again and again (spec 2.58)
engineCall(tListeners.BEASTLab_Action, "x13-open")
check(viewNamed("WindowTestFull") == nil, "no view made inside the page's event callback")
frame()
local h1 = viewNamed("WindowTestFull", 1)
local v1 = h1 and view(h1) or {}
check(h1 ~= nil and v1.sAddress == "coui://UIGameface/WindowTest/window.html", "window view #1 made on the next frame, on the pack's page")
check(v1.bRender and v1.bFull and v1.nDepth == 5, "rendered to the full screen at depth 5")
check(line("X13", "hook hub page") == "ok" and line("X13", "hook park page") == "ok", "the hub and park page classes hooked when the window opened")
check(FrontEndUI.Shutdown ~= nil and string.find(detail("hook hub page"), "module table #1", 1, true), "hub hook on table #1")
pageReady(h1)
nTime = nTime + 0.25
engineCall(v1.tEvents.OnReady)
check(line("X13", "window ready") == "ok" and select(3, line("X13", "window ready")) == 1, "ready reported once for two OnReady events")
check(lastToPage(h1) == "hub\t60\t1", "the page told where it opened: " .. tostring(lastToPage(h1)))
pageSend(h1, "click")
pageSend(h1, "text\thello")
check(string.find(detail("window input (hub)"), "button clicks 1;", 1, true), "each event counted once: " .. detail("window input (hub)"))

-- 7. Hide: hidden on the next frame, destroyed from the tick 30 frames later
pageSend(h1, "hide")
frame()
check(not v1.bRender and not v1.bDestroyed, "hidden on the next frame; not destroyed yet")
for _ = 1, 30 do
	frame()
end
check(v1.bDestroyed and line("X13", "destroy view #1") == "ok", "destroyed from the tick 30 frames later")

-- 8. into a park: open the window, then leave the park for the main menu.
-- As in S7c start 3 (spec 2.64), the game does not shut the park page down
-- then: the window stays open on the main menu.
sWorld = "sandbox"
frame()
local oPark = setmetatable({}, HUDUI)
engineCall(tListeners.BEASTLab_Action, "x13-open")
frame()
local h2 = viewNamed("WindowTestFull", 2)
local v2 = h2 and view(h2) or {}
pageReady(h2)
check(lastToPage(h2) == "park\t60\t2", "view #2 opened in the park")
sWorld = "startscreenglobe"
frame()
check(v2.bRender and not v2.bDestroyed, "leaving the park: the window stays open on the main menu (no park page shutdown)")
check(line("X13", "game page shutdown (park)") == nil, "no park page shutdown reported on leaving the park")
check(string.find(detail("world change sandbox to startscreenglobe"), "window shown", 1, true), "the world change reported with the window open")

-- 9. the hub module's table is replaced (spec 2.57): the hub page object
-- now uses the new class; the 2 s check wraps it again
local FrontEndUI2 = pageClass(FrontEndUI.Init, function() nHubShutdowns = nHubShutdowns + 1 end)
package.loaded["ui.controllers.frontendui"] = FrontEndUI2
setmetatable(oHub, FrontEndUI2)
frame(2.1)
check(string.find(detail("hook hub page"), "module table #2", 1, true), "the new hub table hooked: " .. detail("hook hub page"))
check(v2.bRender and not v2.bDestroyed, "the window from the park is still open")

-- 10. quit from the main menu, in the game's order (S7c start 3): the
-- world ends, the start-screen mode shuts the hub page down, then the park
-- page goes, then OnPrepareToShutdown, then every pack's Shutdown hook
sWorld = nil
frame()
if not bNoHook then
	oHub:Shutdown()
	check(nHubShutdowns == 1, "the game's own hub page shutdown ran")
	check(v2.bDestroyed, "the window destroyed right after the game's hub page shut down")
	check(string.find(detail("game page shutdown (hub)"), "view #2 alive (shown): destroying it now", 1, true), "reported: " .. detail("game page shutdown (hub)"))
	check(sClipboard and string.find(sClipboard, "Copied window destroyed with the hub page", 1, true), "the clipboard says so")
	oPark:Shutdown()
	check(nParkShutdowns == 1, "the game's own park page shutdown ran")
	check(string.find(detail("game page shutdown (park)"), "no view alive", 1, true), "the park page's shutdown after it finds no window")
end
local coShut = coroutine.create(function() GameScript.OnPrepareToShutdown({}) end)
while coroutine.status(coShut) ~= "dead" do
	assert(coroutine.resume(coShut))
end
check(tOverlays.WindowTestUI.bUnloaded and not tOverlays.WindowTestUI.bMapped, "WindowTest's overlay unmapped and unloaded in step 1")
check(tOverlays.BEASTLabUI.bUnloaded, "the lab's overlay unloaded after it")
check(nGameShutdowns == 1, "the game's own OnPrepareToShutdown still runs")
callOnContent("Shutdown")
check(sClipboard and string.find(sClipboard, "quit 2 done | ok |", 1, true), "the clipboard says step 2 finished")
if bNoHook then
	check(line("X13", "quit 1 OnPrepareToShutdown") == "fail", "a window still alive at quit is reported as a fail")
	check(not v2.bDestroyed, "and neither quit step destroys it")
else
	check(line("X13", "quit 1 OnPrepareToShutdown") == "ok", "no window alive at quit")
end
check(#tDestroyedInCallback == 0, "no view destroyed inside an engine callback: " .. table.concat(tDestroyedInCallback, ", "))
check(line("lab", "tick x13") == nil, "WindowTest's tick never failed")

print(string.format("%s: %d passed, %d failed", bNoHook and "nohook" or "session", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
