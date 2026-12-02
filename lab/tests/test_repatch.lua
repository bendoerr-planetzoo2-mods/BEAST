-----------------------------------------------------------------------
--  Offline test of the lab's patches surviving a replaced module (lab
--  0.3.1; spec 2.54): on game build 27037565 the lab patched
--  UI.Controllers.FrontEndUI early in start-up, yet its Init wrapper
--  never ran for the main menu. Suspected: the module's table was
--  replaced after the patch. This replays that, and a function replaced
--  on the same table, and checks the lab wraps again and swaps the page.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_repatch.lua
--  Grade: offline.
-----------------------------------------------------------------------
local MAIN = "lab/BEASTLab/Main/"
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
	local sFile = MAIN .. string.lower(sName) .. ".lua"
	local f = io.open(sFile, "r")
	if not f then
		return "\n\tno file " .. sFile
	end
	f:close()
	return function(...)
		return assert(loadfile(sFile))(...) or package.loaded[string.lower(sName)]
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

local nTime = 0
local tOverlays = {}
api = {
	debug = { Trace = function() end },
	time = { GetTotalTimeUnscaled = function() return nTime end },
	content = { GetLoadedContentPackDebugNames = function() return { "BEASTLab", "Content0" } end },
	ui2 = {
		LoadOverlay = function(sName) tOverlays[sName] = { bLoaded = true } end,
		IsOverlayLoaded = function(sName) return tOverlays[sName] ~= nil end,
		MapResources = function(sName) tOverlays[sName].bMapped = true end,
		UnmapResources = function() end, AreResourcesUnmapped = function() return true end, UnloadOverlay = function() end,
	},
	input = { CopyToClipboard = function() end, GetFromClipboard = function() return "" end },
}
local tViews = {}
package.loaded["ui2.viewwrapper"] = {
	new = function()
		local o = {}
		function o:Init(t) self.t = t; tViews[#tViews + 1] = self end
		function o:Shutdown() self.bShut = true end
		return o
	end,
}
package.loaded["game.gamescript"] = { OnPrepareToShutdown = function() end, OnAdvance = function() end }
package.loaded["environment.environment"] = { _LoadManagerModule = function() return {} end }

-- boot and the overlay wait
local Lab = require("Database.BEASTLabLuaDatabase")
local co = coroutine.create(function() Lab.AddContentToCall({}) end)
while coroutine.status(co) ~= "dead" do
	assert(coroutine.resume(co))
	nTime = nTime + 1 / 60
	if tViews[1] and not tViews[1].bReady then
		tViews[1].bReady = true
		tViews[1].t.fnOnReadyCallback()
	end
end

-- a page controller as the game builds one: Init copied in, Load etc.
local function makeController()
	local C = {}
	C.Init = function(self, t) self.sLoaded = t.sViewAddress; self.fnReady = t.fnOnReadyCallback end
	C.AddEventListener = function(self, sName, n, fn, arg) self.tListeners = self.tListeners or {}; self.tListeners[sName] = fn end
	C.TriggerEventAtNextAdvance = function() end
	C.__index = C
	return C
end
local function open(C, sAddress)
	local o = setmetatable({}, C)
	o:Init({ sViewName = "FrontEnd", sViewAddress = sAddress, fnOnReadyCallback = function() end })
	if o.fnReady then o.fnReady() end
	return o
end

local Results = package.loaded["beastlab.results"]
local function lines()
	local t = {}
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sTest, sCheck, sStatus, _, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sTest then t[sTest .. "|" .. sCheck] = { sStatus, sDetail } end
	end
	return t
end

-- 1. FrontEndUI loads early through the hooked require and is patched
local T1 = makeController()
package.preload["UI.Controllers.FrontEndUI"] = function() return T1 end
require("UI.Controllers.FrontEndUI")
local L = lines()
check(L["lab|patch ui.controllers.frontendui"] and L["lab|patch ui.controllers.frontendui"][1] == "ok", "first table patched")

-- 2. the module's file runs again outside the lab's require hook: a new table replaces it
local T2 = makeController()
local fnT2Init = T2.Init
package.loaded["ui.controllers.frontendui"] = T2
-- 3. some later require (any module) lets the lab notice
package.preload["StartScreen.Shared.StartScreenHUD"] = function() return {} end
require("StartScreen.Shared.StartScreenHUD")
L = lines()
check(L["lab|repatch ui.controllers.frontendui"] and string.find(L["lab|repatch ui.controllers.frontendui"][2], "table was replaced %(table #2%)"),
	"re-applied to the new table: " .. tostring(L["lab|repatch ui.controllers.frontendui"] and L["lab|repatch ui.controllers.frontendui"][2]))
-- 4. the main menu opens on the new table: the lab's wrapper runs and swaps the page
local oHub = open(T2, "coui://UIGameface/Frontend.html")
check(oHub.sLoaded == "coui://UIGameface/BEASTLabFrontend.html", "main menu swapped on the new table: " .. tostring(oHub.sLoaded))
L = lines()
check(L["lab|hub page"] and L["lab|hub page"][1] == "ok", "hub page ready and listening")
check(oHub.tListeners and oHub.tListeners.BEASTLab_Query, "panel events registered")

-- 5. the module's file runs again into the same table: every function on it is new
local HUD = makeController()
package.preload["UI.Controllers.HUDUI"] = function() return HUD end
require("UI.Controllers.HUDUI")
HUD.Init = function(self, t) self.sLoaded = t.sViewAddress; self.fnReady = t.fnOnReadyCallback end
HUD.AddEventListener = function(self, sName, n, fn, arg) self.tListeners = self.tListeners or {}; self.tListeners[sName] = fn end
HUD.TriggerEventAtNextAdvance = function() end
require("StartScreen.Shared.StartScreenHUD")
L = lines()
check(L["lab|repatch ui.controllers.hudui"] and string.find(L["lab|repatch ui.controllers.hudui"][2], "Init wrapped again: the module's file ran again into the same table", 1, true),
	"re-wrapped Init after a re-run: " .. tostring(L["lab|repatch ui.controllers.hudui"] and L["lab|repatch ui.controllers.hudui"][2]))
local oPark = open(HUD, "coui://UIGameface/HUD.html")
check(oPark.sLoaded == "coui://UIGameface/BEASTLabHUD.html", "park swapped after the re-wrap")

-- 5b. another mod wraps over the lab's Init (only Init changes): left alone,
-- reported once, and the chain doesn't grow however many requires follow
local fnLab = HUD.Init
local nOther = 0
HUD.Init = function(self, t) nOther = nOther + 1; return fnLab(self, t) end
local fnOther = HUD.Init
require("StartScreen.Shared.StartScreenHUD")
L = lines()
check(L["lab|left ui.controllers.hudui"] and string.find(L["lab|left ui.controllers.hudui"][2], "^Init wrapped over by another mod"),
	"wrapped over: reported: " .. tostring(L["lab|left ui.controllers.hudui"] and L["lab|left ui.controllers.hudui"][2]))
local nLeft = Results.Version()
for _ = 1, 5 do
	require("StartScreen.Shared.StartScreenHUD")
end
check(HUD.Init == fnOther and Results.Version() == nLeft, "left alone: the other mod's wrapper stays on top, no new reports")
local oPark2 = open(HUD, "coui://UIGameface/HUD.html")
check(nOther == 1 and oPark2.sLoaded == "coui://UIGameface/BEASTLabHUD.html", "the chain is other -> lab -> game, once each")

-- 5c. the lab's wrapper dropped and the original put back on the same table: wrapped again
T2.Init = fnT2Init
require("StartScreen.Shared.StartScreenHUD")
L = lines()
check(L["lab|repatch ui.controllers.frontendui"] and string.find(L["lab|repatch ui.controllers.frontendui"][2], "Init put back: the original was back", 1, true),
	"original back: wrapped again: " .. tostring(L["lab|repatch ui.controllers.frontendui"] and L["lab|repatch ui.controllers.frontendui"][2]))
check(T2.Init ~= fnT2Init, "the lab's wrapper is on the table again")

-- 6. nothing re-applied without cause: more requires change nothing
local nBefore = Results.Version()
require("StartScreen.Shared.StartScreenHUD")
require("StartScreen.Shared.StartScreenHUD")
check(Results.Version() == nBefore, "no reports when every wrapper is in place")

print(string.format("%d passed, %d failed", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
