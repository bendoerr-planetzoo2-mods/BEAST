-----------------------------------------------------------------------
--  Offline test of the X18 packs as session S8 runs them (BEASTLab
--  0.4.0, SaveTest 0.1.1 from lab/x18) with stand-ins for the game.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x18.lua           the session; the engine calls
--                                              the SavePlayer hooks a frame
--                                              after a save starts
--    lua.exe lab\tests\test_x18.lua incall    the hooks run inside the save's
--                                              start call
--    lua.exe lab\tests\test_x18.lua noclass   the game's save class is not in
--                                              package.loaded: counted by the
--                                              SavePlayer hook alone
--    lua.exe lab\tests\test_x18.lua error     the first save of case a fails
--
--  The save scheduler stand-in follows api.gamesave.lua: its Init puts a
--  table over api.save whose functions call the scheduler object's methods
--  by name, the object looks them up on its class at call time
--  (common.object.lua), RequestSaveMainPlayer only sets a flag, and
--  ScheduledSaveAdvance starts one save at a time unless saving is
--  suspended. The engine stand-in runs ScheduledSaveAdvance every frame,
--  calls the game's SavePlayer hook list for each save (MainPlayer first,
--  then the packs' entries) and finishes a save 0.3 s after it started.
--  The ViewWrapper and api.ui2 stand-ins are test_x13.lua's, for the
--  lab's own pages. Whether the real engine behaves so is what the
--  in-game session is for. Grade: offline.
-----------------------------------------------------------------------
local sMode = arg and arg[1] or ""
local bInCall = sMode == "incall"
local bNoClass = sMode == "noclass"
local bError = sMode == "error"
local DIRS = { "lab/BEASTLab/Main/", "lab/x18/SaveTest/Main/" }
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
local FRAME = 1 / 60
local SAVE_SECONDS = 0.3
local nTime = 0
local nPerf = 0              -- the performance timer, in ms
local sWorld = "startscreenglobe"
local tOverlays = {}
local sClipboard = nil
local nInCallback = 0
local bSuspended = false
local bFailNext = false
local bRaiseAfterStart = false   -- the game's start call raises once, after starting a save

local function engineCall(fn, ...)
	nInCallback = nInCallback + 1
	local tResult = table.pack(pcall(fn, ...))
	nInCallback = nInCallback - 1
	assert(tResult[1], tResult[2])
	return table.unpack(tResult, 2, tResult.n)
end

local tViews = {}
local nHandles = 0
local function view(v)
	return tViews[v]
end

-- the engine's saves: one entry per RequestSave
local tEngineSaves = {}
local fnSavePlayerHooks      -- set below: the game's SavePlayer pass over the hook list

local raw = {
	ID_Player = 7,
	GetIdentForSaveID = function(n) return "save-ident-" .. tostring(n) end,
	IsSavingSuspended = function() return bSuspended end,
	RequestSave = function(oPlayer, tInfo)
		assert(oPlayer == "owner" and tInfo.type == "save-ident-7" and type(tInfo.oncomplete) == "function", "a player save as the game asks for it")
		local e = { nAsked = nTime, tInfo = tInfo, bFail = bFailNext }
		bFailNext = false
		tEngineSaves[#tEngineSaves + 1] = e
		if bInCall then
			fnSavePlayerHooks()
			e.bHooked = true
		end
		return true
	end,
}

api = {
	debug = { Trace = function() end, Assert = function(b, s) assert(b, s) end },
	time = {
		GetTotalTimeUnscaled = function() return nTime end,
		GetPerformanceTimer = function() return nPerf end,
		DiffPerformanceTimers = function(a, b) return a - b end,
		PerformanceTimeToMilliseconds = function(n) return n end,
	},
	world = { GetCurrent = function() return sWorld end },
	player = { GetGameOwner = function() return "owner" end },
	content = { GetLoadedContentPackDebugNames = function() return { "BEASTLab", "Content0", "SaveTest" } end },
	input = {
		CopyToClipboard = function(s) sClipboard = s end,
		GetFromClipboard = function() return sClipboard end,
	},
	save = raw,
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
			tViews[h] = { sName = sName, nW = nW, nH = nH, tEvents = {}, tToPage = {} }
			tViews[#tViews + 1] = h
			return h
		end,
		ViewLoad = function(h, sAddress) view(h).sAddress = sAddress end,
		EnableViewRenderToScreen = function(h) view(h).bRender = true end,
		DisableViewRenderToScreen = function(h) view(h).bRender = false end,
		UpdateViewRenderToScreenFullScreen = function(h, b) view(h).bFull = b end,
		UpdateViewRenderToScreenDepth = function(h, n) view(h).nDepth = n end,
		SetViewReadyForBindingsCallback = function(h, fn, arg) view(h).fnBindings = function() fn(arg) end end,
		SetViewBindingsReleasedCallback = function(h, fn, arg) view(h).fnReleased = function() fn(arg) end end,
		RegisterForEvent = function(h, sName, n, fn, arg) view(h).tEvents[sName] = function(...) fn(arg, ...) end end,
		RequestRegisterForEvent = function(h, sName, n, fn, arg)
			view(h).tEvents[sName] = function(...) fn(arg, ...) end
			return { sName = sName }
		end,
		TriggerEventAtNextAdvance = function(h, sName, v) table.insert(view(h).tToPage, { sName, v }) end,
		DestroyView = function(h) view(h).bDestroyed = true end,
	},
}

-- UI2.ViewWrapper as ui2.viewwrapper.lua has it (for the lab's check page)
local ViewWrapper = {}
ViewWrapper.__index = ViewWrapper
ViewWrapper.c_nLoading, ViewWrapper.c_nReady, ViewWrapper.c_nUnloaded = 0, 1, 2
function ViewWrapper:new() return setmetatable({}, self) end
function ViewWrapper:Init(t)
	self.tInitSettings = t
	self.sViewAddress = t.sViewAddress
	self.nState = ViewWrapper.c_nLoading
	self.tOnReadyCallbacks, self.tOnUnloadedCallbacks, self.tActiveListeners = {}, {}, {}
	self.view = api.ui2.CreateView(t.sViewName, t.nViewWidth or 1920, t.nViewHeight or 1080, false)
	if t.bLoad ~= false then self:Load() end
	if t.bRenderToScreen ~= false then self:EnableRenderToScreen() end
	if t.fnOnReadyCallback then table.insert(self.tOnReadyCallbacks, t.fnOnReadyCallback) end
	api.ui2.SetViewReadyForBindingsCallback(self.view, self._OnLoaded, self)
	api.ui2.SetViewBindingsReleasedCallback(self.view, self._OnUnloaded, self)
end
function ViewWrapper:_OnLoaded() api.ui2.RegisterForEvent(self.view, "OnReady", 0, self._OnReadyCallback, self) end
function ViewWrapper:_OnReadyCallback()
	self.nState = ViewWrapper.c_nReady
	for _, fn in ipairs(self.tOnReadyCallbacks) do fn() end
end
function ViewWrapper:_OnUnloaded() self.nState = ViewWrapper.c_nUnloaded end
function ViewWrapper:Shutdown() api.ui2.DestroyView(self.view); self.view = nil end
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
	api.ui2.TriggerEventAtNextAdvance(self.view, sName, ...)
end
package.loaded["ui2.viewwrapper"] = ViewWrapper

local function viewNamed(sName)
	for _, h in ipairs(tViews) do
		if view(h).sName == sName then
			return h
		end
	end
end

-----------------------------------------------------------------------
-- The game's save scheduler, as api.gamesave.lua has it; made and
-- initialised by the game before any mod pack loads
-----------------------------------------------------------------------
local GameSave = {}
GameSave.__index = GameSave
function GameSave:new() return setmetatable({}, self) end
function GameSave.Init(self)
	local r = api.save
	api.save = setmetatable({
		RequestSaveMainPlayer = function(...) return self:Api_RequestSaveMainPlayer(r, ...) end,
		ScheduledSaveAdvance = function(...) return self:Api_ScheduledSaveAdvance(r, ...) end,
	}, { __index = r })
	self.bSaveInProgress = false
	self.bSaveRequested = false
end
function GameSave.Api_RequestSaveMainPlayer(self, _raw)
	self.bSaveRequested = true
end
function GameSave.Api_ScheduledSaveAdvance(self, _raw)
	if self.bSaveRequested then
		self:_TryFulfilSaveRequests()
	end
end
function GameSave._TryFulfilSaveRequests(self)
	if self.bSaveRequested and not self.bSaveInProgress then
		local oPlayer = api.player.GetGameOwner()
		local oType = api.save.GetIdentForSaveID(api.save.ID_Player)
		if not api.save.IsSavingSuspended(oPlayer, oType) then
			self.bSaveInProgress = true
			self.bSaveRequested = false
			api.save.RequestSave(oPlayer, { type = oType, unique = true, oncomplete = function(tResult) self:_OnSaveComplete(tResult) end })
			if bRaiseAfterStart then
				bRaiseAfterStart = false
				error("stand-in: error after the save started")
			end
		end
	end
end
function GameSave._OnSaveComplete(self, tResult)
	assert(self.bSaveInProgress, "a save completed with none in progress")
	if tResult.exception then
		api.debug.Trace("Error in player save")
	end
	self.bSaveInProgress = false
end
local oGameSave = GameSave:new()
oGameSave:Init()
if not bNoClass then
	package.loaded["api.gamesave"] = GameSave
end
local fnGameRequestSave = api.save.RequestSaveMainPlayer   -- how the game's own code asks

-- the profile: MainPlayer's tData, saved whole (database.mainplayer.lua)
local tPlayer = { tData = { bSaveGameExists = true, Settings = { sKeep = "the game's own data" } } }
local tDataBefore = nil
local tSavers = {}
local tContentToCall = {}
local MainPlayer = {
	SavePlayer = function(tP, saver) tP.tData.bSaveGameExists = true; saver.Data = tP.tData end,
}
fnSavePlayerHooks = function()
	local saver = {}
	for _, t in ipairs({ MainPlayer, table.unpack(tContentToCall) }) do
		if type(t.SavePlayer) == "function" then
			check(t.SavePlayer(tPlayer, saver) == nil, "SavePlayer returns nothing")
		end
	end
	tSavers[#tSavers + 1] = saver
end

local function engineAdvance()
	for _, e in ipairs(tEngineSaves) do
		if not e.bHooked and nTime > e.nAsked then
			e.bHooked = true
			fnSavePlayerHooks()
		end
		if not e.bDone and nTime - e.nAsked >= SAVE_SECONDS then
			e.bDone = true
			e.nDone = nTime
			e.tInfo.oncomplete(e.bFail and { exception = "disk full" } or {})
		end
	end
end

-- game modules loaded before mods start (spec 2.45)
local nGameTicks = 0
package.loaded["game.gamescript"] = {
	OnAdvance = function() nGameTicks = nGameTicks + 1 end,
	OnPrepareToShutdown = function() end,
}
package.loaded["environment.environment"] = { _LoadManagerModule = function() return {} end }
local GameScript = package.loaded["game.gamescript"]
local fnEachFrame = nil
local function frame(nSeconds, nExtraMs)
	local dt = nSeconds or FRAME
	nTime = nTime + dt
	nPerf = nPerf + dt * 1000 + (nExtraMs or 0)
	api.save.ScheduledSaveAdvance()
	engineAdvance()
	GameScript.OnAdvance({}, dt)
	if fnEachFrame then
		fnEachFrame()
	end
end
local function frames(nSeconds)
	local nEnd = nTime + nSeconds
	while nTime < nEnd do
		frame()
	end
end

-----------------------------------------------------------------------
-- 1. boot: both packs' database modules, in pack order (spec 2.44)
-----------------------------------------------------------------------
local Lab = require("Database.BEASTLabLuaDatabase")
local Results = package.loaded["beastlab.results"]
local Pack = require("Database.SaveTestLuaDatabase")
check(type(Pack.AddContentToCall) == "function", "SaveTest's database module loads")

local function line(sTest, sCheck)
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sT, sC, sStatus, sN, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sT == sTest and sC == sCheck then
			return sStatus, sDetail, tonumber(sN)
		end
	end
end
local function detail(sCheck)
	return select(2, line("X18", sCheck)) or ""
end
local function has(sCheck, sText)
	return string.find(detail(sCheck), sText, 1, true) ~= nil
end
local function savesIn(sCheck)
	return tonumber(string.match(detail(sCheck), "%-> (%d+) saves"))
end

-- 2. the startup coroutine: each pack's AddContentToCall, in pack order
local co = coroutine.create(function()
	Lab.AddContentToCall(tContentToCall)
	Pack.AddContentToCall(tContentToCall)
	Pack.AddContentToCall(tContentToCall)
end)
local nFrames = 0
while coroutine.status(co) ~= "dead" and nFrames < 1000 do
	assert(coroutine.resume(co))
	nTime = nTime + FRAME
	nFrames = nFrames + 1
	local hCheck = viewNamed("BEASTLabCheck")
	if hCheck and not view(hCheck).bReadySent then
		view(hCheck).bReadySent = true
		engineCall(view(hCheck).fnBindings)
		engineCall(view(hCheck).tEvents.OnReady)
	end
end
check(line("lab", "overlay") == "ok", "the lab's overlay mapped and checked")
local tEntry = tContentToCall[#tContentToCall] or {}
check(#tContentToCall == 1, "SaveTest put one entry in the hook list, once (the lab adds none)")
check(type(tEntry.Setup) == "function" and type(tEntry.SavePlayer) == "function" and type(tEntry.Shutdown) == "function"
	and tEntry.LoadPlayer == nil and tEntry.Init == nil, "the entry holds Setup, SavePlayer and Shutdown only")

-- the profile is saved once before Setup (the game's own request at start-up)
tDataBefore = string.format("%s", tostring(tPlayer.tData.Settings.sKeep))
fnGameRequestSave()
frame()
frame()
frames(0.4)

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
check(line("X18", "setup") == "ok" and has("setup", "SaveTest 0.1.1"), "Setup reported: " .. detail("setup"))
check(has("setup", "saves before Setup (SavePlayer hook): 1"), "the save before Setup counted apart: " .. detail("setup"))
if bNoClass then
	check(line("X18", "hooks") == "fail" and has("hooks", "counted by the SavePlayer hook alone"), "no save class: reported: " .. detail("hooks"))
else
	check(line("X18", "hooks") == "ok" and has("hooks", "on api.gamesave (module table #1, at Setup)"), "the save class wrapped at Setup: " .. detail("hooks"))
end
check(select(2, string.gsub(Results.PageText(), "#action\t", "")) == 1, "one panel button registered")

-- the hub page (the lab listens for its panel buttons there)
local tInitArgs, tListeners = nil, {}
package.preload["UI.Controllers.FrontEndUI"] = function()
	local c = { Init = function(oUI, t) tInitArgs = t end, Shutdown = function() end }
	c.__index = c
	return c
end
local FrontEndUI = require("UI.Controllers.FrontEndUI")
local oHub = setmetatable({
	AddEventListener = function(self, sName, n, fn, arg) tListeners[sName] = function(v) fn(arg, v) end end,
	TriggerEventAtNextAdvance = function() end,
}, FrontEndUI)
FrontEndUI.Init(oHub, { sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html", fnOnReadyCallback = function() end })
engineCall(tInitArgs.fnOnReadyCallback)
check(type(tListeners.BEASTLab_Action) == "function", "the lab listens for panel buttons on the hub page")

-- 4. idle on the main menu: one request from the game's own code
frames(2)
fnGameRequestSave()
frames(11)
if bNoClass then
	check(has("game saves (hub)", "outside the cases: 0 game request(s), 1 save(s)"), "no class: the save seen, the request not: " .. detail("game saves (hub)"))
else
	check(has("game saves (hub)", "outside the cases: 1 game request(s), 1 save(s)"), "the game's own save outside the cases: " .. detail("game saves (hub)"))
	check(has("scheduler (hub)", "(1.00 a frame)"), "the scheduler runs once a frame: " .. detail("scheduler (hub)"))
end

-- 5. the run on the main menu
local S = _G.SaveTestState
local nBeforeRun = #tEngineSaves
local bGameAskedInB, bLongFrame = false, false
fnEachFrame = function()
	local r = S.run
	if r ~= nil and r.nCase == 2 and r.sPhase == "case" and nTime - r.nPhaseAt > 5 and not bGameAskedInB then
		bGameAskedInB = true
		fnGameRequestSave()
	end
	if r ~= nil and r.nCase == 2 and r.sPhase == "case" and nTime - r.nPhaseAt > 6 and not bLongFrame then
		bLongFrame = true
		frame(FRAME, 40)
	end
end
if bError then
	bFailNext = true
end
engineCall(tListeners.BEASTLab_Action, "x18-run")
check(S.run == nil, "nothing runs inside the page's event callback")
local nStart = nTime
while (S.run ~= nil or nTime == nStart) and nTime - nStart < 300 do
	frame()
end
fnEachFrame = nil
local nRunSaves = #tEngineSaves - nBeforeRun
local nA, nB, nC = savesIn("case a (hub)"), savesIn("case b (hub)"), savesIn("case c (hub)")
check(line("X18", "run (hub)") == "ok", "the hub run finished: " .. detail("run (hub)"))
check(nA == 1, "case a: 50 requests in one frame cost one save: " .. detail("case a (hub)"))
check(nB ~= nil and nB >= 28 and nB <= 36, "case b: one save after another for 10 s (" .. tostring(nB) .. "): " .. detail("case b (hub)"))
if bNoClass then
	check(has("case a (hub)", "0 requests (0 while"), "no class: requests can't be seen: " .. detail("case a (hub)"))
else
	check(has("case a (hub)", "50 requests (49 while a save was wanted or running)"), "case a: 49 merged: " .. detail("case a (hub)"))
	check(has("case b (hub)", "game requests meanwhile 1"), "case b: the game's request counted apart: " .. detail("case b (hub)"))
end
check(nC == 14, "case c: each request 2 s apart costs a save; the end merges into a follow-up: " .. detail("case c (hub)"))
check(nA and nB and nC and nA + nB + nC == nRunSaves, "the cases' saves add up to the engine's (" .. nRunSaves .. ")")
if bError then
	check(line("X18", "case a (hub)") == "fail" and has("case a (hub)", "(1 finished, 1 failed)"), "a failed save fails its case: " .. detail("case a (hub)"))
	check(has("totals", "failed 1 (disk full)"), "and shows in the totals: " .. detail("totals"))
	check(line("X18", "case b (hub)") == "ok", "the game's flag cleared: the next case runs normally")
else
	check(line("X18", "case a (hub)") == "ok" and line("X18", "case b (hub)") == "ok" and line("X18", "case c (hub)") == "ok", "every case ok")
end
check(string.find(detail("case b (hub) timing"), "longest frame 57 ms", 1, true), "the long frame in case b seen: " .. detail("case b (hub) timing"))
-- 0.3 s ends on the 19th frame (0.32 s); by the hook alone a save takes no time
check(has("case a (hub) timing", bNoClass and "save took 0.00/0.00/0.00 s" or "save took 0.32/0.32/0.32 s"), "save time measured: " .. detail("case a (hub) timing"))
if bInCall then
	check(has("case c (hub) timing", "SavePlayer hook 14 (14 inside the start call)"), "hooks inside the start call: " .. detail("case c (hub) timing"))
elseif not bNoClass then
	check(has("case c (hub) timing", "SavePlayer hook 14 (0 inside the start call)"), "hooks after the start call: " .. detail("case c (hub) timing"))
else
	check(has("case a (hub)", "counted by the SavePlayer hook alone"), "no class: counted by the hook: " .. detail("case a (hub)"))
end
check(sClipboard and string.find(sClipboard, "X18 run (hub) ended", 1, true), "the results copied at the run's end")
if not bNoClass then
	check(has("game saves (hub)", "outside the cases: 1 game request(s)"), "a game request inside a case is not counted outside: " .. detail("game saves (hub)"))
end

-- 6. in a park, with saving suspended for a while in case a
sWorld = "sandbox"
frames(1)
local bSuspendDone = false
fnEachFrame = function()
	local r = S.run
	if r ~= nil and r.nCase == 1 and r.sPhase == "settle" and not bSuspendDone then
		bSuspendDone = true
		bSuspended = true
		frames(0.5)
		bSuspended = false
	end
end
engineCall(tListeners.BEASTLab_Action, "x18-run")
nStart = nTime
while (S.run ~= nil or nTime == nStart) and nTime - nStart < 300 do
	frame()
end
fnEachFrame = nil
check(line("X18", "run (park)") == "ok", "the park run finished: " .. detail("run (park)"))
check(savesIn("case a (park)") == 1 and savesIn("case c (park)") == 14, "park cases counted: " .. detail("case a (park)"))
if not bNoClass then
	local nHeld = tonumber(string.match(detail("case a (park) timing"), "held back (%d+) frame"))
	check(nHeld ~= nil and nHeld >= 25, "requests held back while saving was suspended: " .. detail("case a (park) timing"))
end

-- 7. a run cut short by a world change, then a press on the loading screen
engineCall(tListeners.BEASTLab_Action, "x18-run")
frames(1)
sWorld = "loadingscreen"
frame()
check(line("X18", "run (park)") == "fail" and has("run (park)", "interrupted at case a"), "a world change stops the run: " .. detail("run (park)"))
check(S.run == nil, "and clears it")
engineCall(tListeners.BEASTLab_Action, "x18-run")
frame()
check(line("X18", "run") == "fail" and has("run", "loadingscreen"), "no run off the main menu or a park")
sWorld = "startscreenglobe"
frames(5)

-- 8. the game's own behaviour and the profile
check(not oGameSave.bSaveInProgress and not oGameSave.bSaveRequested, "the game's scheduler ends idle")
local nStarted = tonumber(string.match(detail("totals"), "saves started (%d+)"))
check(nStarted == #tEngineSaves - 1, "every engine save after Setup counted: " .. tostring(nStarted) .. " of " .. (#tEngineSaves - 1))
for _, e in ipairs(tEngineSaves) do
	check(e.bDone, "every save finished")
end
local bOnlyData = true
for _, saver in ipairs(tSavers) do
	for k in pairs(saver) do
		if k ~= "Data" then
			bOnlyData = false
		end
	end
end
check(bOnlyData, "SaveTest writes nothing into the profile saver")
local nKeys = 0
for _ in pairs(tPlayer.tData) do
	nKeys = nKeys + 1
end
check(nKeys == 2 and tPlayer.tData.Settings.sKeep == tDataBefore, "the profile's tData untouched")
check(nGameTicks > 0, "the game's own OnAdvance still runs")

-- 8b. the game's start call raises after starting a save (review of PR #8):
-- the error reaches the engine unchanged, and the next scheduler call
-- clears the start-call flag, so the save's SavePlayer hook isn't taken
-- for "inside the start call" (the pack loses track of that one save)
if not bNoClass then
	local nOutside = S.nHooksOutside
	bRaiseAfterStart = true
	fnGameRequestSave()
	local bOk, sErr = pcall(frame)
	check(not bOk and string.find(tostring(sErr), "stand-in: error after the save started", 1, true) ~= nil,
		"the game's error reaches the engine unchanged: " .. tostring(sErr))
	frames(1)
	check(S.bInTry == false and (S.nTryHooks or 0) == 0, "the next scheduler call clears the start-call flag")
	if not bInCall then
		check(S.nHooksOutside == nOutside + 1, "the save's SavePlayer hook counted outside a save: " .. S.nHooksOutside - nOutside)
	end
	frames(1)
	check(not oGameSave.bSaveInProgress and not oGameSave.bSaveRequested, "the game's scheduler idle again")
end

-- 9. quit: OnPrepareToShutdown (the lab's wrapper runs SaveTest's step), then the Shutdown hooks
local coShut = coroutine.create(function() GameScript.OnPrepareToShutdown({}) end)
while coroutine.status(coShut) ~= "dead" do
	assert(coroutine.resume(coShut))
end
check(line("X18", "at quit: 1 OnPrepareToShutdown") == "info", "totals at quit step 1")
callOnContent("Shutdown")
check(line("X18", "at quit: 2 Shutdown hook") == "info", "totals at quit step 2")
check(sClipboard and string.find(sClipboard, "Copied X18 2 Shutdown hook", 1, true), "the clipboard holds the last quit step")
check(line("lab", "tick x18") == nil, "SaveTest's tick never failed")

print(string.format("%s: %d passed, %d failed", sMode == "" and "session" or sMode, nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
