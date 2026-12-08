-----------------------------------------------------------------------
--  Stand-ins for the game, shared by BEAST's offline tests.
--
--  Run a test from the repo root with a Lua 5.3 interpreter, e.g.
--  cobra-tools' lua.exe:  lua.exe tests\test_core.lua
--  A test file starts with:  local G = dofile("tests/standins.lua")
--
--  What stands in, and what it follows in the game:
--   - module(): a module file's bare globals resolve in its module table
--     after module(...) (spec 2.56); a loaded module keeps its table when
--     its file runs again (2.46);
--   - require keyed in lower case, tryrequire, and a searcher over the
--     packs' Main folders;
--   - Database.Main: InitContentToCall and CallOnContent as in the game's
--     database.main.lua (each pack's AddContentToCall gets the same list;
--     CallOnContent calls each entry without self and without pcall,
--     and counts hooks that return true, 2.41);
--   - api: time, content (the loaded pack names), debug.
--  Grade: offline. These can hide game behaviour.
-----------------------------------------------------------------------
local G = {}

G.DIRS = { "packs/BEAST/Main/" }
G.nPassed, G.nFailed = 0, 0
G.nTime = 0             -- api.time.GetTotalTimeUnscaled
G.nPerf = 0             -- api.time.GetPerformanceTimer, in ms
G.sWorld = "startscreenglobe"
G.tPacks = {}           -- api.content.GetLoadedContentPackDebugNames
G.nExpensive = 0        -- hooks that returned true

function G.check(bOk, sWhat)
	if bOk then
		G.nPassed = G.nPassed + 1
	else
		G.nFailed = G.nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

function G.done(sName)
	print(string.format("%s: %d passed, %d failed", sName, G.nPassed, G.nFailed))
	os.exit(G.nFailed == 0 and 0 or 1)
end

-- the keys in package.loaded before any test module, kept by reset()
local tBaseLoaded = {}
for k in pairs(package.loaded) do
	tBaseLoaded[k] = true
end

function module(sName)
	local sKey = string.lower(sName)
	local t = package.loaded[sKey]
	if type(t) ~= "table" then
		t = {}
		package.loaded[sKey] = t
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

local function findFile(sName)
	for _, sDir in ipairs(G.DIRS) do
		local sFile = sDir .. string.lower(sName) .. ".lua"
		local f = io.open(sFile, "r")
		if f then
			f:close()
			return sFile
		end
	end
	return nil
end

table.insert(package.searchers, 2, function(sName)
	local sFile = findFile(sName)
	if sFile == nil then
		return "\n\tnot in any test pack"
	end
	return function(...)
		local t = assert(loadfile(sFile))(...)
		return t or package.loaded[string.lower(sName)]
	end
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
-- BEAST wraps both at boot; reset() puts these back
G.fnRequire, G.fnTryRequire = require, tryrequire

-- overlays: G.tOverlayRules[sName] = { bLoadThrows, bNeverLoads, bMapThrows, nLoadFrames (default 2) }
G.tOverlays = {}
G.tOverlayRules = {}
G.tUiCalls = {}
local function uiCall(s)
	G.tUiCalls[#G.tUiCalls + 1] = s
end

api = {
	time = {
		GetTotalTimeUnscaled = function() if G.bNoClock then return nil end return G.nTime end,
		-- the performance timer (ticks' budgets, 3.3): G.nPerf in ms, moved by test code
		-- (a tick's cost) and by G.nPerfStep on every read
		GetPerformanceTimer = function()
			if G.bNoPerfTimer then
				return nil
			end
			G.nPerf = G.nPerf + (G.nPerfStep or 0)
			return G.nPerf
		end,
		DiffPerformanceTimers = function(a, b) return a - b end,
		PerformanceTimeToMilliseconds = function(n) return n end,
	},
	content = { GetLoadedContentPackDebugNames = function() return G.tPacks end },
	-- the profile save request (api.gamesave.lua): counted; G.bSaveThrows makes it throw
	save = {
		RequestSaveMainPlayer = function()
			if G.bSaveThrows then
				error("no save scheduler")
			end
			G.nSaveRequests = G.nSaveRequests + 1
		end,
		-- the game's scheduler step (api.gamesave.lua): only counted, so a
		-- test can check that BEAST never calls it (runbook 8.11)
		ScheduledSaveAdvance = function()
			G.nDriven = G.nDriven + 1
		end,
	},
	-- G.bInWorldSwitch: the game is between worlds (BaseGame's bInWorldSwitch)
	game = { IsInWorldSwitch = function() return G.bInWorldSwitch == true end },
	debug = { IsDebugAllowed = function() return false end, Trace = function() end, Warning = function() end },
	-- the game's global message receivers (BEAST.Errors): RegisterGlobalReceiver
	-- keeps each for the run; G.serverError delivers a database error message to them
	messaging = {
		MsgType_DatabaseErrorMessage = 41,
		RegisterGlobalReceiver = function(nType, fn)
			if G.bNoMessaging then
				error("no messaging")
			end
			G.tReceivers[#G.tReceivers + 1] = { nType = nType, fn = fn }
		end,
	},
	-- the world and its dialog stack (the fail-safe notice, 3.13)
	world = {
		-- the world's APIs: the franchise API's DatabaseError_* values (BEAST.Errors)
		GetWorldAPIs = function() return { franchise = G.tFranchise } end,
		GetActive = function() return G.sWorld end,
		GetCurrent = function() return G.sWorld end,
		GetScript = function()
			if G.bNoWorldScript then
				return nil
			end
			if G.bNoDialogStack then
				error("no world script yet")
			end
			return { tEnvironment = { RequireInterface = function(_, sName)
				return sName == "Interfaces.IDialogStack" and G.DialogStack or nil
			end } }
		end,
	},
	ui2 = {
		LoadOverlay = function(sName, sPath)
			uiCall("load " .. sName)
			local tRule = G.tOverlayRules[sName] or {}
			if tRule.bLoadThrows then
				error("no such overlay " .. tostring(sPath))
			end
			G.tOverlays[sName] = { sPath = sPath, nFrames = 0, tRule = tRule }
		end,
		IsOverlayLoaded = function(sName)
			local t = G.tOverlays[sName]
			return t ~= nil and not t.tRule.bNeverLoads and t.nFrames >= (t.tRule.nLoadFrames or 2)
		end,
		MapResources = function(sName)
			uiCall("map " .. sName)
			if G.tOverlays[sName].tRule.bMapThrows then
				error("map failed")
			end
			G.tOverlays[sName].bMapped = true
		end,
		UnmapResources = function(sName)
			uiCall("unmap " .. sName)
			if G.tOverlays[sName] then
				G.tOverlays[sName].bMapped = false
			end
		end,
		AreResourcesUnmapped = function(sName)
			return not (G.tOverlays[sName] and G.tOverlays[sName].bMapped)
		end,
		UnloadOverlay = function(sName)
			uiCall("unload " .. sName)
			if G.tOverlays[sName] then
				G.tOverlays[sName].bUnloaded = true
			end
		end,
	},
}

-- the franchise API's error codes, as the game numbers them (stand-ins)
G.tFranchise = {
	DatabaseError_Ok = 0, DatabaseError_Unknown = 1, DatabaseError_DidNotGetResponse = 2,
	DatabaseError_CouldNotParseResponse = 3, DatabaseError_InternalServerError = 4,
	DatabaseError_MaintainanceMode = 5, DatabaseError_NotAllowed = 6, DatabaseError_NotAuthorised = 7,
	DatabaseError_NotEnoughCC = 8, DatabaseError_NotImplemented = 9, DatabaseError_PlayerBanned = 10,
	DatabaseError_ProfanityFilter = 11, DatabaseError_UnprocessableContent = 12,
}
G.tReceivers = {}

-- the server answers with errors: { { nError, nRequestType }, ... } to every
-- receiver registered for database error messages
function G.serverError(tMessages)
	for _, t in ipairs(G.tReceivers) do
		if t.nType == api.messaging.MsgType_DatabaseErrorMessage then
			t.fn(tMessages)
		end
	end
end

-- the game's class rule (common.object _object_class, 2.52): a subclass
-- copies its parent's functions when it is created
function G.subclass(super)
	local class = {}
	class.__index = class
	for k, v in pairs(super) do
		if class[k] == nil then
			class[k] = v
		end
	end
	return setmetatable(class, { __index = super })
end

-- UI2.ViewWrapper as ui2.viewwrapper.lua has it (the parts BEAST uses):
-- Init stores sViewAddress, calls self:Load() and then adds the game's
-- ready callback; Load opens the address; ready runs every callback, on
-- every ready event (2.58)
G.tViews = {}
local function makeViewWrapper()
	local ViewWrapper = {}
	ViewWrapper.__index = ViewWrapper
	function ViewWrapper:new() return setmetatable({}, self) end
	function ViewWrapper:Init(t)
		self.tInitSettings = t
		self.sViewAddress = t.sViewAddress
		self.tOnReadyCallbacks = {}
		self.tListeners = {}
		self.tSent = {}
		self:Load()
		if t.fnOnReadyCallback then
			table.insert(self.tOnReadyCallbacks, t.fnOnReadyCallback)
		end
		G.tViews[#G.tViews + 1] = self
	end
	function ViewWrapper:Load() self.sLoaded = self.sViewAddress end
	function ViewWrapper:RunWhenReady(fn) table.insert(self.tOnReadyCallbacks, fn) end
	function ViewWrapper:Shutdown() self.bShut = true end
	function ViewWrapper:AddEventListener(sName, nArgs, fn, arg)
		self.tListeners[sName] = self.tListeners[sName] or {}
		table.insert(self.tListeners[sName], function(v) fn(arg, v) end)
	end
	function ViewWrapper:TriggerEventAtNextAdvance(sName, v) self.tSent[#self.tSent + 1] = { sName, v } end
	function ViewWrapper:_Ready()
		self.bReady = true
		for _, fn in ipairs(self.tOnReadyCallbacks) do
			fn()
		end
	end
	return ViewWrapper
end

G.tDialogs = {}
G.DialogStack = {
	ShowDialog = function(self, nPriority, tData, tSelf, fnCallback)
		assert(type(nPriority) == "number" and type(tData.header) == "string", "ShowDialog's asserts (dialogstackmanager.lua)")
		G.tDialogs[#G.tDialogs + 1] = { nPriority = nPriority, tData = tData, tSelf = tSelf, fnCallback = fnCallback }
		return #G.tDialogs
	end,
}

-- n game frames: G.frame() and the game's call to GameScript.OnAdvance (2.37)
function G.advance(n)
	for _ = 1, n do
		G.frame()
		G.GameScript.OnAdvance(G.GameScript, 1 / 60)
	end
end

-- a park world: not the hub, the intro or a loading screen, and it has a script
function G.inPark()
	local s = string.lower(tostring(G.sWorld or ""))
	return s ~= "" and s ~= "startscreenglobe" and s ~= "introsequence" and s ~= "loadingscreen" and not G.bNoWorldScript
end

-- one frame: time moves, the park's heat map advances (a park manager: only in
-- a park, unless G.bHeatMapStopped), overlays load, check pages answer when
-- their overlay is mapped
function G.frame()
	G.nTime = G.nTime + 1 / 60
	if G.inPark() and not G.bHeatMapStopped then
		local HM = package.loaded["managers.heatmapmanager"]
		if type(HM) == "table" and type(HM.Advance) == "function" then
			HM.Advance(G.oHeatMap)
		end
	end
	for _, t in pairs(G.tOverlays) do
		t.nFrames = t.nFrames + 1
	end
	for _, o in ipairs(G.tViews) do
		if not o.bReady and not o.bShut and not G.bCheckSilent then
			local sPack = string.match(o.sLoaded or "", "^coui://UIGameface/(%w+)/check%.html$")
			local t = sPack and G.tOverlays[sPack .. "UI"]
			if t and t.bMapped then
				o:_Ready()
			end
		end
	end
end

-- runs fn on a coroutine like the game's start-up one: each yield is a frame
function G.onCoroutine(fn)
	local co = coroutine.create(fn)
	for _ = 1, 100000 do
		local bOk, sErr = coroutine.resume(co)
		if not bOk then
			error(sErr, 0)
		end
		if coroutine.status(co) == "dead" then
			return
		end
		G.nFrames = (G.nFrames or 0) + 1
		G.frame()
	end
	error("coroutine never finished")
end

-- Database.Main, after the game's database.main.lua
local tContentToCall = {}
local Main = {}
Main.InitContentToCall = function()
	tContentToCall = {}
	for _, sPack in ipairs(api.content.GetLoadedContentPackDebugNames()) do
		local database = tryrequire("Database." .. sPack .. "LuaDatabase")
		if database ~= nil and database.AddContentToCall ~= nil then
			database.AddContentToCall(tContentToCall)
		end
	end
end
Main.CallOnContent = function(sMethod, ...)
	for _, value in pairs(tContentToCall) do
		if value[sMethod] ~= nil then
			if value[sMethod](...) == true then
				G.nExpensive = G.nExpensive + 1
			end
		end
	end
end
G.Main = Main

function G.contentList()
	return tContentToCall
end

-- a mod pack: its LuaDatabase inserts a table holding only AddBEASTMod (spec 4.1)
function G.modPack(fnAddMod)
	return {
		AddContentToCall = function(t)
			table.insert(t, { AddBEASTMod = fnAddMod })
		end,
	}
end

-- a pack's database module, as the game would find it for sPack
function G.addPack(sPack, tDatabase)
	package.loaded[string.lower("Database." .. sPack .. "LuaDatabase")] = tDatabase
end

-- a fresh game: no BEAST state, no test modules loaded
function G.reset()
	for k in pairs(package.loaded) do
		if not tBaseLoaded[k] then
			package.loaded[k] = nil
		end
	end
	for k in pairs(package.preload) do
		package.preload[k] = nil
	end
	package.loaded["database.main"] = Main
	require, tryrequire = G.fnRequire, G.fnTryRequire
	BEASTState = nil
	api.beast = nil
	G.nTime = 0
	G.bNoClock = false      -- true: the clock gives no time (nil)
	G.nPerf, G.nPerfStep, G.bNoPerfTimer = 0, 0, false
	G.sWorld = "startscreenglobe" -- api.world.GetCurrent / GetActive
	G.bNoWorldScript = false      -- true: the world has no script (the intro, 2.80)
	G.bInWorldSwitch = false      -- true: api.game.IsInWorldSwitch()
	G.nFrames = 0
	G.nExpensive = 0
	G.nSaveRequests, G.bSaveThrows = 0, false
	G.nDriven = 0
	G.tPlayer, G.tDisk, G.nSaves, G.bMainPlayerLast = nil, nil, 0, false
	G.tOverlays, G.tOverlayRules, G.tUiCalls, G.tViews = {}, {}, {}, {}
	G.bCheckSilent = false
	G.bNoDialogStack = false
	G.tDialogs = {}
	G.tReceivers, G.bNoMessaging = {}, false
	package.preload["Interfaces.IDialogStack"] = function() return { Priority_Gameplay = 4 } end
	tContentToCall = {}
	-- game modules: loaded before mods (2.45) or later, through require
	G.ViewWrapper = makeViewWrapper()
	package.preload["UI2.ViewWrapper"] = function() return G.ViewWrapper end
	G.GameScript = { OnAdvance = function() end, OnPrepareToShutdown = function() G.tUiCalls[#G.tUiCalls + 1] = "game prepares to shut down" end,
		-- a full world change (BaseGame.TransitionToNewWorld): the old world runs to its end, then the new one is active
		TransitionToNewWorld = function(self, sOld, sNew)
			G.tUiCalls[#G.tUiCalls + 1] = "transition " .. tostring(sOld) .. " -> " .. tostring(sNew)
			G.sWorld = sNew
			return sNew
		end }
	package.loaded["game.gamescript"] = G.GameScript
	-- the park guard's game functions (phase 4 plan 3.12): the heat map's
	-- Advance (G.frame calls it in a park) and the start screen's Activate and
	-- Deactivate (tests call G.startScreen). A test removes a function before
	-- G.start to see the guard fail closed
	G.nHeatAdvances, G.bHeatMapStopped = 0, false
	G.HeatMapManager = { Advance = function() G.nHeatAdvances = G.nHeatAdvances + 1 end }
	G.oHeatMap = setmetatable({}, { __index = G.HeatMapManager })
	package.loaded["managers.heatmapmanager"] = G.HeatMapManager
	G.StartScreenHUD = { Activate = function() end, Deactivate = function() end }
	package.loaded["startscreen.shared.startscreenhud"] = G.StartScreenHUD
end

-- the start screen comes up (true) or goes away (false), as the game calls it
function G.startScreen(bUp)
	local HUD = package.loaded["startscreen.shared.startscreenhud"]
	local fn = HUD and (bUp and HUD.Activate or HUD.Deactivate)
	if type(fn) == "function" then
		fn(HUD)
	end
end

-- a game start on the start-up coroutine: InitContentToCall (each pack's
-- database file runs at its first tryrequire there, in pack order), then
-- fnBetween (if any), then Setup on every entry
function G.start(tPacks, fnBetween)
	G.tPacks = tPacks
	G.onCoroutine(function()
		Main.InitContentToCall()
		if fnBetween ~= nil then
			fnBetween()
		end
		Main.CallOnContent("Setup")
	end)
end

-- a deep copy (tables only), as a profile written to disk and read back
function G.deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local t = {}
	for k, x in pairs(v) do
		t[k] = G.deepCopy(x)
	end
	return t
end

-- The player profile, as database.gamedatabase.lua and
-- database.mainplayer.lua have it. G.loadPlayer(tDisk): a new player table
-- (the game's own AddPlayer gives it tData = {}), every pack's AddPlayer,
-- then LoadPlayer(tPlayer, loader) with loader.Data = tDisk. The game's own
-- LoadPlayer, which puts loader.Data in tPlayer.tData, runs before the
-- packs' hooks, or after them when G.bMainPlayerLast (the order isn't
-- promised). G.savePlayer(): every pack's SavePlayer(tPlayer, saver), then
-- the game's (saver.Data = tPlayer.tData); G.tDisk is a copy of what was
-- written. G.removePlayer(): every pack's RemovePlayer(tPlayer).
function G.loadPlayer(tDisk)
	local tPlayer = { tData = {} }
	Main.CallOnContent("AddPlayer", tPlayer)
	local loader = { Data = tDisk }
	if not G.bMainPlayerLast then
		tPlayer.tData = loader.Data
	end
	Main.CallOnContent("LoadPlayer", tPlayer, loader)
	if G.bMainPlayerLast then
		tPlayer.tData = loader.Data
	end
	G.tPlayer = tPlayer
	return tPlayer
end

function G.savePlayer()
	local saver = {}
	Main.CallOnContent("SavePlayer", G.tPlayer, saver)
	G.tPlayer.tData.bSaveGameExists = true
	saver.Data = G.tPlayer.tData
	G.tDisk = G.deepCopy(saver.Data)
	G.nSaves = G.nSaves + 1
	return G.tDisk
end

function G.removePlayer()
	Main.CallOnContent("RemovePlayer", G.tPlayer)
	G.tPlayer = nil
end

-- the quit's first step: the game calls GameScript.OnPrepareToShutdown
function G.quit()
	G.onCoroutine(function()
		G.GameScript.OnPrepareToShutdown(G.GameScript)
	end)
end

-- runs a module's file again into its existing table (spec 2.46)
function G.rerun(sName)
	local sFile = assert(findFile(sName), "no file for " .. sName)
	assert(loadfile(sFile))(sName)
end

-- the log's texts joined, for searching
function G.logText()
	local Log = require("BEAST.Log")
	local t = {}
	for _, e in ipairs((Log.ReadAll())) do
		t[#t + 1] = e.sLevel .. " " .. e.sSource .. ": " .. e.sText
	end
	return table.concat(t, "\n")
end

function G.logHas(sPlain)
	return string.find(G.logText(), sPlain, 1, true) ~= nil
end

return G
