-----------------------------------------------------------------------
--  Offline test of FileTest 0.1.1 (lab/x10) with BEASTLab 0.5.2, as
--  session S16 runs them, with stand-ins for the game: the three
--  api.debug file calls over an in-memory file system (some folders
--  writable, some not), the lab's page, worlds and the clipboard.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x10.lua
--  Grade: offline.
-----------------------------------------------------------------------
local DIRS = { "lab/BEASTLab/Main/", "lab/x10/FileTest/Main/" }
local nFailed, nPassed = 0, 0

local function check(bOk, sWhat)
	if bOk then
		nPassed = nPassed + 1
	else
		nFailed = nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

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
local FRAME = 1 / 30
local nTime = 0
local sWorld = "startscreenglobe"
local tOverlays, sClipboard = {}, nil
local tViews, nHandles = {}, 0
local function view(v) return tViews[v] end

-- the file system: path -> text. FAKE_ID stands in for a Steam id.
local FAKE_ID = "12345678901234567"
local tFiles = {
	["/run/Win64/ovldata/FileTest/Manifest.xml"] = "<ContentPack version=\"1\">\n  <Name>FileTest</Name>",
	["/usr/data/Config_Local/Game_local.config.xml"] = "<?xml version=\"1.0\"?>\n<Game/>",
	["/usr/save/" .. FAKE_ID .. "/Config/Save_remote.config.xml"] = "<?xml version=\"1.0\"?>\n<Save/>",
	["/usr/save/" .. FAKE_ID .. "/Saves/player"] = "PK\3\4binary",
}
local tWritable = {}          -- path prefix -> true
local tWriteAsks = {}         -- every path a write asked for
local bListings = false       -- GetFilesOfType returns nil until true
local sMode = "normal"        -- "throw": the calls raise; "textonly": a read returns the text alone

local function listFolder(sExt, sDir)
	local t, tSeen = {}, {}
	for sPath in pairs(tFiles) do
		if string.sub(sPath, 1, #sDir) == sDir then
			local sRest = string.sub(sPath, #sDir + 1)
			local sFolder = string.match(sRest, "^([^/]+)/")
			local sName = sFolder or sRest
			local bTake = (sFolder ~= nil and sExt == "") or (sFolder == nil and (sExt == "" or string.match(sRest, "%." .. sExt .. "$")))
			if bTake and not tSeen[sName] then
				tSeen[sName] = true
				t[#t + 1] = sName
			end
		end
	end
	table.sort(t)
	return t
end

api = {
	debug = {
		Trace = function() end,
		Assert = function(b, s) assert(b, s) end,
		ReadStringFromFile = function(sPath)
			if sMode == "throw" then
				error("stub raised")
			end
			local s = tFiles[sPath]
			if s == nil then
				return false
			end
			if sMode == "textonly" then
				return s
			end
			return true, s
		end,
		WriteStringToFile = function(sText, sPath, bAppend)
			if sMode == "throw" then
				error("stub raised")
			end
			tWriteAsks[#tWriteAsks + 1] = sPath
			for sPre in pairs(tWritable) do
				if string.sub(sPath, 1, #sPre) == sPre then
					tFiles[sPath] = sText
					return true
				end
			end
			return false
		end,
		GetFilesOfType = function(sExt, sDir)
			if sMode == "throw" then
				error("stub raised")
			end
			if not bListings then
				return nil
			end
			return listFolder(sExt, sDir)
		end,
	},
	player = { GetGameOwner = function() return 1 end },
	time = {
		GetTotalTimeUnscaled = function() return nTime end,
		GetPerformanceTimer = function() return math.floor(nTime * 1000000) end,
		DiffPerformanceTimers = function(a, b) return a - b end,
		PerformanceTimeToMilliseconds = function(n) return n / 1000 end,
	},
	world = { GetCurrent = function() return sWorld end },
	content = { GetLoadedContentPackDebugNames = function() return { "BEASTLab", "Content0", "FileTest" } end },
	input = {
		CopyToClipboard = function(s) sClipboard = s end,
		GetFromClipboard = function() return sClipboard end,
	},
	ui2 = {
		LoadOverlay = function(sName, sPath) tOverlays[sName] = { sPath = sPath, nAsked = nTime } end,
		IsOverlayLoaded = function(sName) local t = tOverlays[sName]; return t ~= nil and nTime - t.nAsked >= 0.05 end,
		MapResources = function(sName) tOverlays[sName].bMapped = true end,
		UnmapResources = function(sName) tOverlays[sName].bMapped = false end,
		AreResourcesUnmapped = function(sName) return not tOverlays[sName].bMapped end,
		UnloadOverlay = function(sName) tOverlays[sName].bUnloaded = true end,
		CreateView = function(sName)
			nHandles = nHandles + 1
			local h = { nHandle = nHandles }
			tViews[h] = { sName = sName, tEvents = {} }
			tViews[#tViews + 1] = h
			return h
		end,
		ViewLoad = function() end,
		EnableViewRenderToScreen = function() end,
		DisableViewRenderToScreen = function() end,
		SetViewReadyForBindingsCallback = function(h, fn, arg) view(h).fnBindings = function() fn(arg) end end,
		SetViewBindingsReleasedCallback = function() end,
		RegisterForEvent = function(h, sName, n, fn, arg) view(h).tEvents[sName] = function(...) fn(arg, ...) end end,
		RequestRegisterForEvent = function(h, sName, n, fn, arg) view(h).tEvents[sName] = function(...) fn(arg, ...) end; return { sName = sName } end,
		TriggerEventAtNextAdvance = function() end,
		DestroyView = function(h) view(h).bDestroyed = true end,
	},
}

-- UI2.ViewWrapper (for the lab's check page)
local ViewWrapper = {}
ViewWrapper.__index = ViewWrapper
function ViewWrapper:new() return setmetatable({}, self) end
function ViewWrapper:Init(t)
	self.sViewAddress = t.sViewAddress
	self.tOnReadyCallbacks, self.tActiveListeners = {}, {}
	self.view = api.ui2.CreateView(t.sViewName)
	if t.fnOnReadyCallback then table.insert(self.tOnReadyCallbacks, t.fnOnReadyCallback) end
	api.ui2.SetViewReadyForBindingsCallback(self.view, self._OnLoaded, self)
end
function ViewWrapper:_OnLoaded() api.ui2.RegisterForEvent(self.view, "OnReady", 0, self._OnReadyCallback, self) end
function ViewWrapper:_OnReadyCallback() for _, fn in ipairs(self.tOnReadyCallbacks) do fn() end end
function ViewWrapper:Shutdown() api.ui2.DestroyView(self.view); self.view = nil end
function ViewWrapper:AddEventListener(sName, n, fn, arg)
	local handle
	handle = api.ui2.RequestRegisterForEvent(self.view, sName, n, function(...) if self.tActiveListeners[handle] then fn(...) end end, arg)
	self.tActiveListeners[handle] = sName
	return handle
end
function ViewWrapper:TriggerEventAtNextAdvance() end
package.loaded["ui2.viewwrapper"] = ViewWrapper
local function viewNamed(sName)
	for _, h in ipairs(tViews) do
		if view(h).sName == sName then
			return h
		end
	end
end
package.loaded["game.gamescript"] = { OnAdvance = function() end, OnPrepareToShutdown = function() end }
package.loaded["environment.environment"] = { _LoadManagerModule = function() return {} end }
local GameScript = package.loaded["game.gamescript"]
local function frame()
	nTime = nTime + FRAME
	GameScript.OnAdvance({}, FRAME)
end

-----------------------------------------------------------------------
-- 1. boot, Setup
-----------------------------------------------------------------------
local Lab = require("Database.BEASTLabLuaDatabase")
local Results = package.loaded["beastlab.results"]
local function line(sCheck, sTest)
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sT, sC, sStatus, _, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sT == (sTest or "X10") and sC == sCheck then
			return sStatus, sDetail
		end
	end
end
local function detail(sCheck) return select(2, line(sCheck)) or "" end
local function has(sCheck, sText) return string.find(detail(sCheck), sText, 1, true) ~= nil end
local function status(sCheck) return (line(sCheck)) end

local tContent = {}
local Pack
local function bootPack()
	Pack = require("Database.FileTestLuaDatabase")
	tContent = {}
	Pack.AddContentToCall(tContent)
	Pack.AddContentToCall(tContent)
	tContent[1].Setup()
end
local co = coroutine.create(function()
	Lab.AddContentToCall(tContent)
end)
for _ = 1, 1000 do
	if coroutine.status(co) == "dead" then
		break
	end
	assert(coroutine.resume(co))
	nTime = nTime + FRAME
	local h = viewNamed("BEASTLabCheck")
	if h and not view(h).bSent then
		view(h).bSent = true
		view(h).fnBindings()
		view(h).tEvents.OnReady()
	end
end
bootPack()
check(type(Pack.AddContentToCall) == "function", "FileTest's database module loads")
check(#tContent == 1, "FileTest put one entry in the hook list, once")
check(status("setup") == "ok" and has("setup", "FileTest 0.1.1"), "Setup reported: " .. detail("setup"))
check(has("setup", "ReadStringFromFile yes, WriteStringToFile yes, GetFilesOfType yes"), "Setup names the three file calls: " .. detail("setup"))
check(select(2, string.gsub(Results.PageText(), "#action\tx10%-read\tX10: read files back", "")) == 1, "the read button")
check(select(2, string.gsub(Results.PageText(), "#action\tx10%-write\tX10: write test files", "")) == 1, "the write button")
check(#tWriteAsks == 0 and status("reads") == nil, "nothing read or written before a button")

local function press(sId)
	Results.QueueAction(sId, "hub")
	frame()
	frame()
end

-----------------------------------------------------------------------
-- 2. read #1: no listings, no Steam id, nothing written yet
-----------------------------------------------------------------------
press("x10-read")
check(status("known pack manifest") == "ok" and has("known pack manifest", "starts \"<ContentPack"), "the pack's manifest reads: " .. detail("known pack manifest"))
check(status("known game config local") == "ok", "the game's local config reads: " .. detail("known game config local"))
check(status("known game config remote") == "info" and has("known game config remote", "skipped: no Steam id"), "the remote config waits for the id: " .. detail("known game config remote"))
check(status("list *.xml in /usr/data/Config_Local/") == "fail" and has("list *.xml in /usr/data/Config_Local/", "returned nil"), "a nil listing reported: " .. detail("list *.xml in /usr/data/Config_Local/"))
check(status("file save") == "info" and has("file save", "not there (/usr/save/BEAST_X10_save.txt): read false"), "a missing test file: " .. detail("file save"))
check(status("file save config") == "info" and has("file save config", "skipped: no Steam id"), "an id path skipped: " .. detail("file save config"))
check(status("reads") == "info" and has("reads", "read #1 at") and has("reads", "known files read 2 of 2; test files found 0, from an earlier start 0"), "read #1 summary: " .. detail("reads"))
check(has("reads", "Steam id not found (GetGameOwner gave number 1)"), "the id source reported: " .. detail("reads"))
check(sClipboard ~= nil and string.find(sClipboard, "read #1 at", 1, true) ~= nil, "read #1 copied to the clipboard")
check(#tWriteAsks == 0, "a read writes nothing")

-----------------------------------------------------------------------
-- 3. read #2: listings work; the id comes from the /usr/save/ listing
-----------------------------------------------------------------------
bListings = true
press("x10-read")
check(status("list (any) in /usr/save/") == "ok" and has("list (any) in /usr/save/", "1 entries: <id>"), "the save folder listing, id masked: " .. detail("list (any) in /usr/save/"))
check(status("list *.xml in /usr/save/<id>/Config/") == "ok" and has("list *.xml in /usr/save/<id>/Config/", "Save_remote.config.xml"), "the id folder listed: " .. detail("list *.xml in /usr/save/<id>/Config/"))
check(status("known game config remote") == "ok", "the remote config reads with the id: " .. detail("known game config remote"))
check(has("reads", "read #2 at") and has("reads", "known files read 3 of 3") and has("reads", "Steam id found (from a listing)"), "read #2 summary: " .. detail("reads"))

-----------------------------------------------------------------------
-- 4. write #1: /usr/data/Config_Local/ and /usr/save/ writable
-----------------------------------------------------------------------
tWritable["/usr/data/Config_Local/"] = true
tWritable["/usr/save/"] = true
press("x10-write")
check(#tWriteAsks == 11, "one write per target: " .. #tWriteAsks)
local bSaves = false
for _, s in ipairs(tWriteAsks) do
	if string.find(s, "/Saves", 1, true) then
		bSaves = true
	end
end
check(not bSaves, "no write into Saves")
check(status("write config local") == "ok" and has("write config local", "write true; read back: read true") and has("write config local", ", same text"), "a write that reads back: " .. detail("write config local"))
check(status("write save config") == "ok" and has("write save config", "/usr/save/<id>/Config/BEAST_X10_saveconfig.txt"), "the id path written, shown masked: " .. detail("write save config"))
check(status("write run") == "fail" and has("write run", "write false; read back: read false"), "a refused write: " .. detail("write run"))
check(status("writes") == "ok" and has("writes", "3 of 11 written, 3 read back the same"), "write #1 summary: " .. detail("writes"))
check(tFiles["/usr/data/Config_Local/BEAST_X10_configlocal.txt"] ~= nil and string.sub(tFiles["/usr/data/Config_Local/BEAST_X10_configlocal.txt"], 1, 9) == "BEAST X10", "the file text starts with the mark")
check(sClipboard ~= nil and string.find(sClipboard, "write #1 at", 1, true) ~= nil, "write #1 copied to the clipboard")

-- read in the same start: found, but not from an earlier start
press("x10-read")
check(status("file config local") == "info" and has("file config local", "found, written this start"), "a file of this start is not a pass: " .. detail("file config local"))
check(status("reads") == "info" and has("reads", "test files found 3, from an earlier start 0"), "read #3 summary: " .. detail("reads"))

-----------------------------------------------------------------------
-- 5. a restart: the pack's state goes, the files stay
-----------------------------------------------------------------------
FileTestState = nil
package.loaded["database.filetestluadatabase"] = nil
package.loaded["Database.FileTestLuaDatabase"] = nil
bootPack()
check(#tContent == 1 and status("setup") == "ok", "Setup again after the restart")
press("x10-read")
check(status("file config local") == "ok" and has("file config local", "FOUND from an earlier start: \"BEAST X10 config local: write #1"), "the pass: " .. detail("file config local"))
check(status("reads") == "ok" and has("reads", "read #1 at") and has("reads", "from an earlier start 3"), "the restart's summary: " .. detail("reads"))
check(status("file run") == "info" and has("file run", "not there"), "a refused path stays not there: " .. detail("file run"))

-- a write that fails while a file from the earlier start is there must
-- not hide that file (review of PR #13)
tWritable["/usr/data/Config_Local/"] = nil
press("x10-write")
check(status("write config local") == "fail" and has("write config local", "write false; read back: read true") and has("write config local", ", DIFFERENT text"), "a failed write over an earlier file: " .. detail("write config local"))
check(status("write save") == "ok", "a write that worked in the same press: " .. detail("write save"))
press("x10-read")
check(status("file config local") == "ok" and has("file config local", "FOUND from an earlier start: \"BEAST X10 config local: write #1"), "the earlier file still counts after a failed write: " .. detail("file config local"))
check(status("file save") == "info" and has("file save", "found, written this start"), "the file written this start: " .. detail("file save"))
check(status("reads") == "ok" and has("reads", "test files found 3, from an earlier start 1"), "the summary after a failed write: " .. detail("reads"))

-----------------------------------------------------------------------
-- 6. the calls returning text alone, then raising errors
-----------------------------------------------------------------------
sMode = "textonly"
press("x10-read")
check(status("known pack manifest") == "ok", "a read that returns the text alone counts: " .. detail("known pack manifest"))
sMode = "throw"
press("x10-read")
press("x10-write")
check(status("known pack manifest") == "fail" and has("known pack manifest", "error: "), "a raising read reported: " .. detail("known pack manifest"))
check(status("write data") == "fail" and has("write data", "error: "), "a raising write reported: " .. detail("write data"))
check(status("list *.txt in /usr/docs/") == "fail" and has("list *.txt in /usr/docs/", "error: "), "a raising listing reported: " .. detail("list *.txt in /usr/docs/"))
check(status("writes") == "fail" and has("writes", "write #2 at") and has("writes", "0 of 11 written"), "write summary after errors: " .. detail("writes"))
check(line("action x10-read", "lab") ~= "fail" and line("action x10-write", "lab") ~= "fail", "no error escaped to the lab")
sMode = "normal"

-----------------------------------------------------------------------
-- 7. the Steam id never shows
-----------------------------------------------------------------------
check(string.find(Results.PageText(), FAKE_ID, 1, true) == nil, "the panel never shows the Steam id")
check(sClipboard ~= nil and string.find(sClipboard, FAKE_ID, 1, true) == nil, "the clipboard never holds the Steam id")

-----------------------------------------------------------------------
-- 8. no api.debug at all
-----------------------------------------------------------------------
local tDebug = api.debug
api.debug = nil
press("x10-read")
check(status("known pack manifest") == "fail" and has("known pack manifest", "error: "), "no api.debug reported: " .. detail("known pack manifest"))
api.debug = tDebug

print(string.format("session: %d passed, %d failed", nPassed, nFailed))
os.exit(nFailed == 0 and 0 or 1)
