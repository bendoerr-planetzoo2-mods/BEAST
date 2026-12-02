-----------------------------------------------------------------------
--  Offline test of session S4's packs (BEASTLab 0.3.3, the BEAST S4
--  test build, AlphaTest and ZuluTest from lab/x3x4) with stand-ins.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x3x4.lua            BEAST swaps the pages
--    lua.exe lab\tests\test_x3x4.lua failsafe   BEAST's overlay never loads
--    lua.exe lab\tests\test_x3x4.lua early      the hub's controller exists before
--                                                BEAST boots, so it keeps the unhooked Load
--
--  The class stand-in copies a parent's functions into a subclass when
--  the subclass is created, as the game's common.object does; the page
--  controllers load after mods start (spec 2.45). A ViewWrapper stand-in
--  follows ui2.viewwrapper.lua: Init stores sViewAddress, makes the ready
--  callback list and calls self:Load(). Grade: offline.
-----------------------------------------------------------------------
local bFailSafe = arg and arg[1] == "failsafe"
local bEarly = arg and arg[1] == "early"
local DIRS = { "lab/BEASTLab/Main/", "lab/x3x4/BEAST/Main/", "lab/x3x4/AlphaTest/Main/", "lab/x3x4/ZuluTest/Main/" }
local PACKS = { "AlphaTest", "BEAST", "BEASTLab", "Content0", "ZuluTest" }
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
	-- a module already loaded keeps its table (spec 2.46)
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

-- the game's class rule (common.object _object_class): copy the parent's fields at creation
local function subclass(super)
	local class = {}
	class.__index = class
	for k, v in pairs(super) do
		if class[k] == nil then
			class[k] = v
		end
	end
	return setmetatable(class, { __index = super })
end

-- api stand-ins
local nTime = 0
local tOverlays = {}
local sClipboard = nil
api = {
	debug = { Trace = function() end, Warning = function() end },
	time = { GetTotalTimeUnscaled = function() return nTime end },
	world = { GetCurrent = function() return "startscreenglobe" end },
	content = { GetLoadedContentPackDebugNames = function() return PACKS end },
	ui2 = {
		LoadOverlay = function(sName)
			tOverlays[sName] = { nAsked = nTime, bNeverLoads = bFailSafe and sName == "BEASTUI" }
		end,
		IsOverlayLoaded = function(sName)
			local t = tOverlays[sName]
			return t ~= nil and not t.bNeverLoads and nTime - t.nAsked >= 0.03
		end,
		MapResources = function(sName) tOverlays[sName].bMapped = true end,
		UnmapResources = function(sName) tOverlays[sName].bMapped = false end,
		AreResourcesUnmapped = function(sName) return not tOverlays[sName].bMapped end,
		UnloadOverlay = function(sName) tOverlays[sName].bUnloaded = true end,
	},
	input = {
		CopyToClipboard = function(s) sClipboard = s end,
		GetFromClipboard = function() return sClipboard end,
	},
}

-- UI2.ViewWrapper as ui2.viewwrapper.lua has it (the parts used here)
local tAllViews = {}
local ViewWrapper = {}
ViewWrapper.__index = ViewWrapper
function ViewWrapper:new() return setmetatable({}, self) end
function ViewWrapper:Init(t)
	self.tInitSettings = t
	self.sViewAddress = t.sViewAddress
	self.tOnReadyCallbacks = {}
	self.tListeners = {}
	self.tSent = {}
	if t.bLoad ~= false then
		self:Load()
	end
	if t.fnOnReadyCallback then
		table.insert(self.tOnReadyCallbacks, t.fnOnReadyCallback)
	end
	tAllViews[#tAllViews + 1] = self
end
function ViewWrapper:Load() self.sLoaded = self.sViewAddress end
function ViewWrapper:RunWhenReady(fn) table.insert(self.tOnReadyCallbacks, fn) end
function ViewWrapper:Shutdown() self.bShut = true end
function ViewWrapper:IsReady() return self.bReady == true end
function ViewWrapper:AddEventListener(sName, nArgs, fn, arg)
	self.tListeners[sName] = function(v) fn(arg, v) end
end
function ViewWrapper:TriggerEventAtNextAdvance(sName, v) self.tSent[#self.tSent + 1] = { sName, v } end
function ViewWrapper:_Ready()
	self.bReady = true
	for _, fn in ipairs(self.tOnReadyCallbacks) do fn() end
end
-- loaded after mods start (an engine module's local require would load it; here: later, by the lab or BEAST)
package.preload["UI2.ViewWrapper"] = function() return ViewWrapper end

local GameScript = { OnAdvance = function() end, OnPrepareToShutdown = function() end }
package.loaded["game.gamescript"] = GameScript
package.loaded["environment.environment"] = { _LoadManagerModule = function() return {} end }

-- Database.Main as the game has it
local tContentToCall = {}
local Main = {}
Main.CallOnContent = function(sMethod, ...)
	for _, value in pairs(tContentToCall) do
		if value[sMethod] ~= nil then
			value[sMethod](...)
		end
	end
end
Main.CallOnContentEx = Main.CallOnContent
package.loaded["database.main"] = Main

local function frame()
	nTime = nTime + 1 / 60
	for _, o in ipairs(tAllViews) do
		if not o.bReady and not o.bShut and o.tInitSettings and o.tInitSettings.sViewName and string.find(o.tInitSettings.sViewName, "Check$") then
			-- check pages answer OnReady when their overlay serves them
			local sPack = string.match(o.sLoaded or "", "^coui://UIGameface/(%w+)/check%.html$")
			local sOverlay = sPack and (sPack .. "UI")
			if sOverlay and tOverlays[sOverlay] and tOverlays[sOverlay].bMapped then
				o:_Ready()
			end
		end
	end
end

-- early mode: the hub's controller is created before BEAST boots, so it
-- copies ViewWrapper's Load before BEAST hooks it (spec 2.52)
local FrontEndUIEarly = nil
if bEarly then
	FrontEndUIEarly = subclass(require("UI2.ViewWrapper"))
	package.loaded["ui.controllers.frontendui"] = FrontEndUIEarly
end

-- start-up
table.insert(tContentToCall, { Init = function() end })
local co = coroutine.create(function()
	for _, sPack in ipairs(PACKS) do
		local db = tryrequire("Database." .. sPack .. "LuaDatabase")
		if db ~= nil and db.AddContentToCall ~= nil then
			db.AddContentToCall(tContentToCall)
		end
	end
	Main.CallOnContentEx("Init")
	Main.CallOnContent("Setup")
end)
local nGuard = 0
while coroutine.status(co) ~= "dead" and nGuard < 5000 do
	assert(coroutine.resume(co))
	frame()
	nGuard = nGuard + 1
end
check(coroutine.status(co) == "dead", "startup finished")

-- the page controllers load now (after mods), copying ViewWrapper's Load as it is
local ViewWrapperNow = require("UI2.ViewWrapper")
local FrontEndUI = FrontEndUIEarly or subclass(ViewWrapperNow)
package.loaded["ui.controllers.frontendui"] = FrontEndUI
local HUDUI = subclass(ViewWrapperNow)
package.loaded["ui.controllers.hudui"] = HUDUI
-- the lab patches them on require (its hook), as the game's modes would load them
package.loaded["ui.controllers.frontendui"] = nil
package.loaded["ui.controllers.hudui"] = nil
package.preload["UI.Controllers.FrontEndUI"] = function() return FrontEndUI end
package.preload["UI.Controllers.HUDUI"] = function() return HUDUI end
require("UI.Controllers.FrontEndUI")
require("UI.Controllers.HUDUI")

local function openView(Controller, sAddress, sName)
	local o = setmetatable({}, Controller)
	local bGameReady = false
	o:Init({ sViewName = sName, sViewAddress = sAddress, fnOnReadyCallback = function() bGameReady = true end })
	o:_Ready()
	return o, function() return bGameReady end
end
local oHub, fnHubGameReady = openView(FrontEndUI, "coui://UIGameface/Frontend.html", "FrontEnd")
local oPark, fnParkGameReady = openView(HUDUI, "coui://UIGameface/HUD.html", "HUD")

local Results = package.loaded["beastlab.results"]
local tLines = {}
local function readLines()
	tLines = {}
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sTest, sCheck, sStatus, _, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sTest then
			tLines[sTest .. "|" .. sCheck] = { sStatus, sDetail }
		end
	end
end
readLines()
local function status(sKey) return tLines[sKey] and tLines[sKey][1] end
local function detail(sKey) return tLines[sKey] and tLines[sKey][2] or "" end
local function dump()
	for k, v in pairs(tLines) do print(k, v[1], v[2]) end
end

check(fnHubGameReady() and fnParkGameReady(), "the game's own ready callbacks still run")
if bEarly then
	check(status("X3|page controllers at boot") == "fail" and string.find(detail("X3|page controllers at boot"), "ui.controllers.frontendui", 1, true),
		"a controller loaded before BEAST's boot is reported: " .. detail("X3|page controllers at boot"))
else
	check(status("X3|page controllers at boot") == "ok", "controllers not loaded at BEAST's boot")
end
check(status("X7|registration") == "ok" and detail("X7|registration") == "3 mods: AlphaTest, BEASTLab, ZuluTest", "registration: " .. detail("X7|registration"))
-- in early mode the hub's page never goes through the hooked Load
check((string.find(detail("X3|pages opened through ViewWrapper.Load"), "Frontend.html") ~= nil) == not bEarly, "pages opened listed: " .. detail("X3|pages opened through ViewWrapper.Load"))

if bEarly then
	-- the early subclass kept the unhooked Load: the game's page, not BEAST's;
	-- the park's controller, created after the hook, is swapped
	check(oHub.sLoaded == "coui://UIGameface/Frontend.html", "early controller kept the game's page: " .. tostring(oHub.sLoaded))
	check(oPark.sLoaded == "coui://UIGameface/BEASTHUD.html", "later controller swapped: " .. tostring(oPark.sLoaded))
	check(status("X3|swap hub") == nil, "no swap reported for the hub")
elseif not bFailSafe then
	check(oHub.sLoaded == "coui://UIGameface/BEASTFrontend.html", "hub loaded BEAST's launcher: " .. tostring(oHub.sLoaded))
	check(oPark.sLoaded == "coui://UIGameface/BEASTHUD.html", "park loaded BEAST's launcher: " .. tostring(oPark.sLoaded))
	check(status("X3|swap hub") == "ok" and status("X3|swap park") == "ok", "both swaps reported")
	check(status("lab|hub page") == "ok" and string.find(detail("lab|hub page"), "^BEAST's page ready"), "lab listening on BEAST's hub page: " .. detail("lab|hub page"))
	check(status("lab|park page") == "ok", "lab listening on BEAST's park page")
	check(oHub.tListeners.BEASTLab_Query and oHub.tListeners.BEASTLab_Copy and oHub.tListeners.BEAST_Hello, "lab and BEAST page events registered on the hub view")
	local tPush = oHub.tSent[#oHub.tSent]
	check(tPush and tPush[1] == "BEAST_Mods" and string.find(tPush[2], '"via":"push"', 1, true), "list pushed at ready")
	check(tPush and tPush[2] == '{"where":"hub","via":"push","mods":[{"name":"AlphaTest","scripts":["js/mods/alphatest/mark.js"]},{"name":"BEASTLab","scripts":["js/mods/beastlab/panel.js"]},{"name":"ZuluTest","scripts":["js/mods/zulutest/mark.js"]}]}',
		"hub list: " .. tostring(tPush and tPush[2]))
	oHub.tListeners.BEAST_Hello("S4")
	local tAnswer = oHub.tSent[#oHub.tSent]
	check(tAnswer and string.find(tAnswer[2], '"via":"ask"', 1, true), "asking answers with the list")
	check(status("X4|list pushed (hub)") == "ok" and string.find(detail("X4|list pushed (hub)"), "onPage called: BEASTLab"), "list pushed reported: " .. detail("X4|list pushed (hub)"))
	-- the panel reports from the page; no auto-copy then
	oHub.tListeners.BEASTLab_Report("lab\tpanel (hub)\tok\tpanel 0.3.3 shown")
	for _ = 1, 60 * 60 do
		nTime = nTime + 1 / 60
		GameScript.OnAdvance({}, 1 / 60)
	end
	check(sClipboard == nil, "no auto-copy once a panel has shown")
else
	check(oHub.sLoaded == "coui://UIGameface/Frontend.html", "fail-safe: hub kept the game's page: " .. tostring(oHub.sLoaded))
	check(oPark.sLoaded == "coui://UIGameface/HUD.html", "fail-safe: park kept the game's page")
	check(status("X3|swap hub") == "fail" and string.find(detail("X3|swap hub"), "fail%-safe 4.18"), "fail-safe reported: " .. detail("X3|swap hub"))
	check(status("lab|hub page") == "info", "lab left the page to BEAST")
	for _ = 1, 60 * 60 do
		nTime = nTime + 1 / 60
		GameScript.OnAdvance({}, 1 / 60)
	end
	readLines()
	check(sClipboard ~= nil and string.find(sClipboard, "BEAST lab results", 1, true), "no panel: results auto-copied to the clipboard")
	check(status("lab|auto-copy") == "info", "auto-copy reported")
end

if nFailed > 0 then
	dump()
end
print(string.format("%s: %d passed, %d failed", bFailSafe and "failsafe" or bEarly and "early" or "swap", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
