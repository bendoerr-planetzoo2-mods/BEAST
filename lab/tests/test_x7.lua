-----------------------------------------------------------------------
--  Offline test of session S2's packs (BEASTLab, the BEAST X7 test pack,
--  AlphaTest, ZuluTest) with stand-ins for the game.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x7.lua          packs reach the lab through require
--    lua.exe lab\tests\test_x7.lua queue    they can't until the lab starts
--
--  The stand-in for Database.Main follows the game's own code
--  (database.main.lua: InitContentToCall, CallOnContent, CallOnContentEx;
--  database.gamedatabase.lua InitImpl): packs start in list order, each
--  pack's AddContentToCall runs on the startup coroutine, then Init,
--  AddDatabaseFunctions, AddPlayerMethods and Setup are called on every
--  entry of the list, without self. Grade: offline.
-----------------------------------------------------------------------
local bQueue = arg and arg[1] == "queue"
local DIRS = { "lab/BEASTLab/Main/", "lab/x7/BEAST/Main/", "lab/x7/AlphaTest/Main/", "lab/x7/ZuluTest/Main/" }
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

-- the game's module(...) and case-insensitive module loading across packs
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
	local sKey = string.lower(sName)
	if bQueue and string.find(sKey, "^beastlab%.") and package.loaded["database.beastlabluadatabase"] == nil then
		return nil
	end
	local bOk, t = pcall(require, sName)
	return bOk and t or nil
end

-- api stand-ins: overlays load two frames after the request
local nFrame = 0
local tOverlays = {}
local tViews = {}
local sClipboard = nil
api = {
	debug = { Trace = function() end, Warning = function() end },
	time = { GetTotalTimeUnscaled = function() return nFrame / 60 end },
	content = { GetLoadedContentPackDebugNames = function() return PACKS end },
	ui2 = {
		LoadOverlay = function(sName) tOverlays[sName] = { nAsked = nFrame, bMapped = false, bUnloaded = false } end,
		IsOverlayLoaded = function(sName) return tOverlays[sName] ~= nil and nFrame - tOverlays[sName].nAsked >= 2 end,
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
package.loaded["ui2.viewwrapper"] = {
	new = function()
		local o = { bShut = false, bReady = false }
		function o:Init(t) self.t = t; self.nMade = nFrame; tViews[#tViews + 1] = self end
		function o:Shutdown() self.bShut = true end
		return o
	end,
}
local nGameShutdowns = 0
package.loaded["game.gamescript"] = { OnPrepareToShutdown = function() nGameShutdowns = nGameShutdowns + 1 end }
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

-- a frame: check pages become ready three frames after they open
local function frame()
	nFrame = nFrame + 1
	for _, o in ipairs(tViews) do
		if not o.bReady and not o.bShut and nFrame - o.nMade >= 3 then
			o.bReady = true
			o.t.fnOnReadyCallback()
		end
	end
end

-- InitContentToCall: the game's own module first, then every pack in list order
table.insert(tContentToCall, { Init = function() end })
local co = coroutine.create(function()
	for _, sPack in ipairs(PACKS) do
		local db = tryrequire("Database." .. sPack .. "LuaDatabase")
		if db ~= nil and db.AddContentToCall ~= nil then
			db.AddContentToCall(tContentToCall)
		end
	end
	-- InitImpl
	Main.CallOnContentEx("Init")
	Main.CallOnContent("AddDatabaseFunctions", {})
	Main.CallOnContent("AddPlayerMethods", {})
	Main.CallOnContent("Setup")
end)
-- Session S2 saw BEASTLab.Results' file run a second time during start-up
-- (starts 1 and 2: while AlphaTest waited for its overlay). Replay that.
local nLoadOverlayLab = 0
local fnLoadOverlay = api.ui2.LoadOverlay
api.ui2.LoadOverlay = function(sName, ...)
	if sName == "BEASTLabUI" then nLoadOverlayLab = nLoadOverlayLab + 1 end
	return fnLoadOverlay(sName, ...)
end
local bRerun = false
while coroutine.status(co) ~= "dead" and nFrame < 5000 do
	assert(coroutine.resume(co))
	frame()
	-- (in queue mode nothing has loaded it yet at that point: rerun it later)
	if nFrame == 1 and not bRerun and not bQueue then
		bRerun = true
		assert(loadfile("lab/BEASTLab/Main/beastlab.results.lua"))("BEASTLab.Results")
	end
end
check(coroutine.status(co) == "dead", "startup finished")
if not bRerun then
	assert(loadfile("lab/BEASTLab/Main/beastlab.results.lua"))("BEASTLab.Results")
end
-- and the lab's own file running again later
assert(loadfile("lab/BEASTLab/Main/database.beastlabluadatabase.lua"))("Database.BEASTLabLuaDatabase")
check(nLoadOverlayLab == 1, "lab overlay requested once despite the rerun: " .. nLoadOverlayLab)
-- later: the player profile loads and saves twice
Main.CallOnContent("AddPlayer", {})
Main.CallOnContent("LoadPlayer", {}, {})
Main.CallOnContent("SavePlayer", {}, {})
Main.CallOnContent("SavePlayer", {}, {})

local Results = package.loaded["beastlab.results"]
check(type(Results) == "table", "lab results store loaded")
local tLines = {}
for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
	local _, sTest, sCheck, sStatus, _, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
	if sTest then
		tLines[sTest .. "|" .. sCheck] = { sStatus, sDetail }
	end
end
local function status(sKey) return tLines[sKey] and tLines[sKey][1] end
local function detail(sKey) return tLines[sKey] and tLines[sKey][2] or "" end

-- the reruns: nothing lost, both counted
check(string.find(detail("lab|results store"), "^module file ran 2 times %(store kept%)"), "results store rerun counted: " .. detail("lab|results store"))
check(detail("lab|database file") == "ran 2 times; boot kept from the first run", "lab file rerun counted: " .. detail("lab|database file"))
check(status("lab|boot") == "ok", "first boot's result kept")

-- X2
check(string.find(detail("X2|start AlphaTest"), "^Lua started #1 of the test packs; position 1 of 5"), "AlphaTest starts first: " .. detail("X2|start AlphaTest"))
check(string.find(detail("X2|start BEAST"), "^Lua started #2 .*position 2 of 5"), "BEAST starts second")
check(string.find(detail("X2|start ZuluTest"), "^Lua started #3 .*position 5 of 5"), "ZuluTest starts last")
if bQueue then
	check(detail("X2|AlphaTest reaches the lab") == "through queue when its Lua started", "AlphaTest queues: " .. detail("X2|AlphaTest reaches the lab"))
	check(detail("X2|BEAST reaches the lab") == "through queue when its Lua started", "BEAST queues")
	check(string.find(detail("lab|queue"), "reports from packs that started before the lab"), "lab emptied the queue")
	check(_G.BEASTLabQueue == nil, "queue removed")
else
	check(detail("X2|AlphaTest reaches the lab") == "through tryrequire when its Lua started", "AlphaTest reaches the lab through tryrequire: " .. detail("X2|AlphaTest reaches the lab"))
	check(detail("X2|BEAST reaches the lab") == "through already loaded when its Lua started", "BEAST finds the store loaded")
	check(status("lab|queue") == nil, "nothing queued")
end
check(detail("X2|ZuluTest reaches the lab") == "through already loaded when its Lua started", "ZuluTest finds the store loaded")

-- X7
check(status("X7|insert AlphaTest") == "ok" and detail("X7|insert AlphaTest") == "registration table is entry 2 of the hook list", "AlphaTest inserted 2nd: " .. detail("X7|insert AlphaTest"))
check(detail("X7|insert BEAST") == "registration table is entry 3 of the hook list", "BEAST inserted 3rd")
check(detail("X7|insert ZuluTest") == "registration table is entry 4 of the hook list", "ZuluTest inserted 4th")
check(status("X7|Setup") == "ok" and string.find(detail("X7|Setup"), "with 0 arguments"), "Setup called without self: " .. detail("X7|Setup"))
check(status("X7|registration") == "ok" and string.find(detail("X7|registration"), "^2 registered, in call order: AlphaTest, ZuluTest"), "both registered: " .. detail("X7|registration"))
check(status("X7|AddBEASTMod AlphaTest") == "ok" and status("X7|AddBEASTMod ZuluTest") == "ok", "AddBEASTMod called without self")
check(detail("X7|hooks asked 1") == "Init 1, AddDatabaseFunctions 1, AddPlayerMethods 1, Setup 1, AddBEASTMod 1, AddPlayer 1, LoadPlayer 1, SavePlayer 2",
	"hooks asked: " .. detail("X7|hooks asked 1"))

-- X1
check(status("X1|overlay AlphaTest") == "ok" and status("X1|overlay ZuluTest") == "ok", "both test overlays serve a page")
check(status("lab|overlay") == "ok", "lab overlay ok")
for _, sName in ipairs({ "AlphaTestUI", "ZuluTestUI", "BEASTLabUI" }) do
	check(tOverlays[sName] and tOverlays[sName].bMapped, sName .. " mapped")
end
local nOpen = 0
for _, o in ipairs(tViews) do
	if not o.bShut then nOpen = nOpen + 1 end
end
check(#tViews == 3 and nOpen == 0, "three check pages opened and all closed")

-- X6
check(status("X6|unmap at exit AlphaTest") == "ok" and status("X6|unmap at exit ZuluTest") == "ok", "both hooked the shutdown")
local coShut = coroutine.create(function() package.loaded["game.gamescript"].OnPrepareToShutdown({}) end)
while coroutine.status(coShut) ~= "dead" do
	assert(coroutine.resume(coShut))
end
for _, sName in ipairs({ "AlphaTestUI", "ZuluTestUI", "BEASTLabUI" }) do
	check(tOverlays[sName] and tOverlays[sName].bUnloaded and not tOverlays[sName].bMapped, sName .. " unmapped and unloaded at shutdown")
end
check(nGameShutdowns == 1, "game's own shutdown ran once")

print(string.format("%s: %d passed, %d failed", bQueue and "queue" or "require", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
