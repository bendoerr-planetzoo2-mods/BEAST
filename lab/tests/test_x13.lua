-----------------------------------------------------------------------
--  Offline test of session S7's packs (BEASTLab 0.4.0 and WindowTest
--  from lab/x13) with stand-ins for the game.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x13.lua           the session's steps
--    lua.exe lab\tests\test_x13.lua oldlab    a lab without panel buttons
--
--  The ViewWrapper stand-in follows ui2.viewwrapper.lua line by line over
--  api.ui2 stand-ins that keep each view's state (made, shown, depth,
--  full screen, position, destroyed) and run the engine's callbacks
--  (ready for bindings, OnReady, page events, bindings released) the way
--  the engine calls them. Destroying a view inside one of those callbacks
--  counts as a failure: it froze the game for PZ2QoL. Whether the game
--  shows the window and routes the mouse and keys to it is what the
--  in-game session is for. Grade: offline.
-----------------------------------------------------------------------
local bOldLab = arg and arg[1] == "oldlab"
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
check(#tContentToCall == 1 and type(tContentToCall[1].Setup) == "function", "WindowTest put one small entry in the hook list, once")
check(tContentToCall[1].AddBEASTMod == nil and tContentToCall[1].Init == nil, "the entry holds only Setup")

-- 3. Setup, as CallOnContent calls hooks: without self, on the coroutine
local coSetup = coroutine.create(function()
	for _, tEntry in ipairs(tContentToCall) do
		if type(tEntry.Setup) == "function" then
			check(tEntry.Setup() == nil, "Setup returns nothing (true would count as expensive, spec 2.41)")
		end
	end
end)
assert(coroutine.resume(coSetup))
check(coroutine.status(coSetup) == "dead", "Setup doesn't yield")

if bOldLab then
	check(line("X13", "setup") == "fail", "a lab without panel buttons is reported")
	check(tOverlays.WindowTestUI == nil, "and WindowTest then loads no overlay")
	frame()
	print(string.format("oldlab: %d passed, %d failed", nPassed, nFailed))
	os.exit(nFailed > 0 and 1 or 0)
end

check(line("X13", "setup") == "ok", "Setup reported")
check(select(2, line("X13", "setup")) and string.find(select(2, line("X13", "setup")), "can yield: yes", 1, true), "Setup says whether it can yield")
check(tOverlays.WindowTestUI and tOverlays.WindowTestUI.sPath == "WindowTest/UI/WindowTestUI", "overlay load asked in Setup")
local nActions = select(2, string.gsub(Results.PageText(), "#action\t", ""))
check(nActions == 3, "three panel buttons registered (" .. nActions .. ")")

-- 4. the tick maps the overlay once it has loaded
frame()
check(not tOverlays.WindowTestUI.bMapped, "not mapped before it has loaded")
frame(0.1)
check(tOverlays.WindowTestUI.bMapped, "mapped from the tick")
check(line("X13", "overlay") == "ok", "overlay reported")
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

-- 6. hub: open the full-screen window from the panel
engineCall(tListeners.BEASTLab_Action, "x13-full")
check(viewNamed("WindowTestFull") == nil, "no view made inside the page's event callback")
frame()
local hFull = viewNamed("WindowTestFull")
check(hFull ~= nil, "full-screen window made on the next frame")
local vFull = hFull and view(hFull) or {}
check(vFull.sAddress == "coui://UIGameface/WindowTest/window.html", "it loads the pack's page")
check(vFull.bRender and vFull.bFull and vFull.nDepth == 5, "rendered to the full screen at depth 5")
check(line("X13", "full-screen window made") == "ok", "made reported")
pageReady(hFull)
check(line("X13", "full-screen window ready") == "ok", "ready reported")
check(lastToPage(hFull) == "full-screen\thub\t60", "the page told where it opened: " .. tostring(lastToPage(hFull)))
pageSend(hFull, "hello\t1920x1080")
check(line("X13", "full-screen window page") == "ok", "the page's script reported")

-- 7. input on the full-screen window
pageSend(hFull, "over\t1")
pageSend(hFull, "click")
pageSend(hFull, "click")
pageSend(hFull, "focus\t1")
for _ = 1, 5 do
	pageSend(hFull, "key")
end
pageSend(hFull, "text\thello")
check(line("X13", "full-screen window input (hub)") == "ok", "input reported ok with a click and text")
local sInput = select(2, line("X13", "full-screen window input (hub)")) or ""
check(string.find(sInput, "button clicks 2; text box focused 1 time(s), keys 5, text \"hello\" sent by Enter; mouse entered the panel 1 time(s); see-through clicks 0", 1, true), "input detail: " .. sInput)
bWorldHasMouse = false
for _ = 1, 10 do
	frame()
end
pageSend(hFull, "over\t0")
bWorldHasMouse = true
for _ = 1, 70 do
	frame()
end
pageSend(hFull, "outside")
local sMouse = select(2, line("X13", "full-screen window mouse (hub)")) or ""
check(string.find(sMouse, "over the panel: the world had it in 0 of 10 frames; elsewhere: the world had it in ", 1, true), "mouse samples: " .. sMouse)
check(string.find(select(2, line("X13", "full-screen window input (hub)")) or "", "see-through clicks 1", 1, true), "see-through click counted")

-- 8. its Hide button: acted on in the next frame, not in the callback
pageSend(hFull, "hide")
check(vFull.bRender, "not hidden inside the page's event callback")
frame()
check(not vFull.bRender and not vFull.bDestroyed, "hidden on the next frame; the view is kept")
check(string.find(select(2, line("X13", "full-screen window hide")) or "", "by its Hide button", 1, true), "hide reported")
pageSend(hFull, "click")
check(line("X13", "full-screen window while hidden") == "fail", "input reaching the hidden window is reported")

-- 9. hub: the small window; it hides itself after 60 s
engineCall(tListeners.BEASTLab_Action, "x13-small")
frame()
local hSmall = viewNamed("WindowTestSmall")
local vSmall = hSmall and view(hSmall) or {}
check(hSmall ~= nil and vSmall.nW == 560 and vSmall.nH == 330, "small window made at 560x330")
check(vSmall.bRender and not vSmall.bFull and vSmall.nDepth == 5 and vSmall.nX == 700 and vSmall.nY == 260, "rendered at 700,260, depth 5, not full screen")
pageReady(hSmall)
frame(30)
check(vSmall.bRender, "still shown after 30 s")
frame(31)
check(not vSmall.bRender, "hidden by itself after 60 s")
check(string.find(select(2, line("X13", "small window hide")) or "", "by itself (60 s)", 1, true), "auto-hide reported")

-- 10. into a park: the windows made in the hub are shown again there
sWorld = "sandbox"
frame()
check(string.find(select(2, line("X13", "world change startscreenglobe to sandbox")) or "", "full-screen hidden, small hidden", 1, true), "world change reported with the windows' state")
engineCall(tListeners.BEASTLab_Action, "x13-full")
frame()
check(vFull.bRender and viewNamed("WindowTestFull", 2) == nil, "the same full-screen view shown again in the park")
check(string.find(select(2, line("X13", "full-screen window shown again")) or "", "made in the hub, shown in the park", 1, true), "shown again reported")
check(lastToPage(hFull) == "full-screen\tpark\t60", "the page told it is in the park")
pageSend(hFull, "click")
pageSend(hFull, "text\twasd")
check(line("X13", "full-screen window input (park)") == "ok", "park input reported on its own line")
engineCall(tListeners.BEASTLab_Action, "x13-hide")
frame()
check(not vFull.bRender, "the lab's hide button hides it")

-- 11. the game releases a view's page: closed on the next frame, made again when opened
engineCall(view(hSmall).fnReleased)
check(not vSmall.bDestroyed, "not destroyed inside the release callback")
frame()
check(vSmall.bDestroyed, "destroyed on the next frame")
engineCall(tListeners.BEASTLab_Action, "x13-small")
frame()
local hSmall2 = viewNamed("WindowTestSmall", 2)
check(hSmall2 ~= nil, "a new small view made")
check(string.find(select(2, line("X13", "small window made")) or "", "(#2)", 1, true), "the second view is numbered")

-- 12. a window whose page never sends OnReady is closed after 15 s
frame(16)
check(view(hSmall2).bDestroyed and line("X13", "small window ready") == "fail", "no OnReady in 15 s: closed and reported")

-- 13. quit: WindowTest's views and overlay go first, then the lab's, then the game's own
local coShut = coroutine.create(function() GameScript.OnPrepareToShutdown({}) end)
while coroutine.status(coShut) ~= "dead" do
	assert(coroutine.resume(coShut))
end
check(vFull.bDestroyed, "the full-screen view destroyed at shutdown")
check(tOverlays.WindowTestUI.bUnloaded and not tOverlays.WindowTestUI.bMapped, "WindowTest's overlay unmapped and unloaded")
check(tOverlays.BEASTLabUI.bUnloaded and not tOverlays.BEASTLabUI.bMapped, "the lab's overlay unmapped and unloaded")
check(nGameShutdowns == 1, "the game's own shutdown still runs")
check(#tDestroyedInCallback == 0, "no view destroyed inside an engine callback: " .. table.concat(tDestroyedInCallback, ", "))
frame()
check(true, "a frame after shutdown doesn't fail")
check(line("lab", "tick x13") == nil, "WindowTest's tick never failed")

print(string.format("session: %d passed, %d failed", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
