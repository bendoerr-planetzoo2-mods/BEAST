-----------------------------------------------------------------------
--  Offline test of session S5's StoreTest pack (lab/x11) with the lab,
--  over six simulated starts of the game.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x11.lua            the planned session
--    lua.exe lab\tests\test_x11.lua corrupt    one character changed on disk after start 2
--
--  Each start gets fresh globals and freshly loaded packs. The profile
--  goes through the game's path (database.gamedatabase.lua,
--  database.mainplayer.lua): LoadPlayer is called on every entry of the
--  hook list, the game's MainPlayer first, which sets tPlayer.tData from
--  the loader; SavePlayer likewise, MainPlayer putting tPlayer.tData in
--  the saver. Between starts the saved table is deep-copied, standing in
--  for the file. Grade: offline.
-----------------------------------------------------------------------
local bCorrupt = arg and arg[1] == "corrupt"
local nFailed, nPassed = 0, 0
local function check(bOk, sWhat)
	if bOk then
		nPassed = nPassed + 1
	else
		nFailed = nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local t = {}
	for k, x in pairs(v) do
		t[k] = deepCopy(x)
	end
	return t
end

local fnLuaRequire = require
local tDisk = { Data = { bSaveGameExists = true, Settings = { sKeep = "the game's own data" } } }
local nSaveRequests = 0

local function start(tPacks, bBegin)
	-- a fresh game: globals and modules from the packs reset
	for _, k in ipairs({ "BEASTStoreTest", "BEASTLabStore", "BEASTLabState", "BEASTLabQueue", "BEASTPageLayer" }) do
		_G[k] = nil
	end
	-- both key forms: Lua's own require caches the name as given
	local tDrop = {}
	for k in pairs(package.loaded) do
		local sLower = string.lower(k)
		if string.find(sLower, "^database%.") or string.find(sLower, "^beastlab") then
			tDrop[#tDrop + 1] = k
		end
	end
	for _, k in ipairs(tDrop) do
		package.loaded[k] = nil
	end
	local DIRS = {}
	for _, sPack in ipairs(tPacks) do
		DIRS[#DIRS + 1] = (sPack == "BEASTLab" and "lab/BEASTLab/Main/") or ("lab/x11/" .. sPack .. "/Main/")
	end
	package.searchers[2] = function(sName)
		for _, sDir in ipairs(DIRS) do
			local sFile = sDir .. string.lower(sName) .. ".lua"
			local f = io.open(sFile, "r")
			if f then
				f:close()
				return function(...)
					-- StoreTest's start-1 build differs only in BEGIN
					local fh = assert(io.open(sFile, "r"))
					local sSrc = fh:read("a")
					fh:close()
					if bBegin then
						local n
						sSrc, n = string.gsub(sSrc, "local BEGIN = false", "local BEGIN = true", 1)
						assert(n == 1 or not string.find(sFile, "storetest"), "BEGIN not found")
					end
					local t = assert(load(sSrc, "@" .. sFile))(...)
					return t or package.loaded[string.lower(sName)]
				end
			end
		end
		return "\n\tnot in a pack"
	end
	-- as in the game (spec 2.56): after module(...), the calling file's
	-- bare global names resolve in the module table, not _G
	_G.module = function(sName)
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
	_G.require = function(sName)
		local sKey = string.lower(sName)
		if package.loaded[sKey] ~= nil then
			return package.loaded[sKey]
		end
		local t = fnLuaRequire(sName)
		package.loaded[sKey] = t
		return t
	end
	_G.tryrequire = function(sName)
		local bOk, t = pcall(_G.require, sName)
		return bOk and t or nil
	end
	local nTime = 0
	_G.api = {
		debug = { Trace = function() end },
		time = {
			GetTotalTimeUnscaled = function() nTime = nTime + 0.1; return nTime end,
			GetPerformanceTimer = function() return os.clock() end,
			DiffPerformanceTimers = function(a, b) return a - b end,
			PerformanceTimeToMilliseconds = function(n) return n * 1000 end,
		},
		content = { GetLoadedContentPackDebugNames = function() return tPacks end },
		ui2 = {
			LoadOverlay = function() end, IsOverlayLoaded = function() return true end,
			MapResources = function() end, UnmapResources = function() end,
			AreResourcesUnmapped = function() return true end, UnloadOverlay = function() end,
		},
		save = { RequestSaveMainPlayer = function() nSaveRequests = nSaveRequests + 1 end },
		input = { CopyToClipboard = function() end, GetFromClipboard = function() return "" end },
	}
	package.loaded["game.gamescript"] = { OnPrepareToShutdown = function() end, OnAdvance = function() end }
	package.loaded["environment.environment"] = { _LoadManagerModule = function() return {} end }
	-- the game's hook list: MainPlayer first, then each pack's entries
	local MainPlayer = {
		AddPlayer = function(tPlayer) tPlayer.tData = {} end,
		LoadPlayer = function(tPlayer, loader) tPlayer.tData = loader.Data end,
		SavePlayer = function(tPlayer, saver) tPlayer.tData.bSaveGameExists = true; saver.Data = tPlayer.tData end,
	}
	local tList = { MainPlayer }
	for _, sPack in ipairs(tPacks) do
		local db = _G.tryrequire("Database." .. sPack .. "LuaDatabase")
		if db and db.AddContentToCall then
			db.AddContentToCall(tList)
		end
	end
	local function call(sMethod, ...)
		for _, v in pairs(tList) do
			if v[sMethod] ~= nil then
				v[sMethod](...)
			end
		end
	end
	local tPlayer = {}
	call("AddPlayer", tPlayer)
	call("LoadPlayer", tPlayer, deepCopy(tDisk))
	local saver = {}
	call("SavePlayer", tPlayer, saver)
	tDisk = deepCopy(saver)
	local Results = package.loaded["beastlab.results"]
	local tLines = {}
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sTest, sCheck, sStatus, _, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sTest then
			tLines[sTest .. "|" .. sCheck] = { sStatus, sDetail }
		end
	end
	return tLines
end

local function status(t, k) return t[k] and t[k][1] end
local function detail(t, k) return t[k] and t[k][2] or "" end

local L
-- a start-2 build on an empty profile: nothing written, a fail reported
L = start({ "BEASTLab", "StoreTest" })
check(status(L, "X11|begin") == "fail" and tDisk.Data.BEAST == nil, "without BEGIN an empty area is a fail, not a start: " .. detail(L, "X11|begin"))
L = start({ "BEASTLab", "StoreTest" }, true)
check(status(L, "X11|stage 1") == "info" and string.find(detail(L, "X11|stage 1"), "^wrote 64 KB and a 4 KB survivor"), "start 1 writes: " .. detail(L, "X11|stage 1"))
check(status(L, "X11|save requested") == "ok", "start 1 asks for a save")
check(string.find(detail(L, "X11|profile saves"), "1 since the last write"), "start 1 save counted: " .. detail(L, "X11|profile saves"))
check(tDisk.Data.BEAST and tDisk.Data.BEAST.X11 and tDisk.Data.BEAST.X11.N == "17", "64 KB saved in 17 parts")

L = start({ "BEASTLab", "StoreTest" })
check(status(L, "X11|stage 1") == "ok", "start 2 reads 64 KB back: " .. detail(L, "X11|stage 1"))
check(string.find(detail(L, "X11|stage 2"), "^wrote 256 KB"), "start 2 writes 256 KB")
check(status(L, "X11|survivor") == "ok", "survivor fine at start 2")

if bCorrupt then
	local P = tDisk.Data.BEAST.X11.P10
	tDisk.Data.BEAST.X11.P10 = string.sub(P, 1, 99) .. "~" .. string.sub(P, 101)
	L = start({ "BEASTLab", "StoreTest" })
	check(status(L, "X11|stage 2") == "fail" and string.find(detail(L, "X11|stage 2"), "part 10 differs at character 100"), "corruption found: " .. detail(L, "X11|stage 2"))
	check(tDisk.Data.BEAST == nil, "test data removed after the failure")
	check(tDisk.Data.Settings.sKeep == "the game's own data", "the game's own data untouched")
	-- the next start after a failure doesn't begin again
	L = start({ "BEASTLab", "StoreTest" })
	check(status(L, "X11|begin") == "fail" and tDisk.Data.BEAST == nil, "after a failure nothing is written again: " .. detail(L, "X11|begin"))
else
	L = start({ "BEASTLab", "StoreTest" })
	check(status(L, "X11|stage 2") == "ok", "start 3 reads 256 KB back")
	check(string.find(detail(L, "X11|stage 3"), "^wrote 1024 KB"), "start 3 writes 1 MB")
	L = start({ "BEASTLab", "StoreTest" })
	check(status(L, "X11|stage 3") == "ok", "start 4 reads 1 MB back: " .. detail(L, "X11|stage 3"))
	check(status(L, "X11|removed") == "ok" and tDisk.Data.BEAST.X11 == nil and tDisk.Data.BEAST.X11Survivor ~= nil, "start 4 removes X11, keeps the survivor")
	-- start 5: without StoreTest; the game saves a profile with tData.BEAST it knows nothing about
	L = start({ "BEASTLab" })
	check(L["X11|survivor"] == nil, "start 5: no X11 lines without the pack")
	check(tDisk.Data.BEAST and tDisk.Data.BEAST.X11Survivor ~= nil, "the survivor round-trips through a save without the pack")
	L = start({ "BEASTLab", "StoreTest" })
	check(status(L, "X11|survivor") == "ok", "start 6 reads the survivor back: " .. detail(L, "X11|survivor"))
	check(status(L, "X11|done") == "ok" and tDisk.Data.BEAST == nil, "start 6 removes the survivor and the BEAST area")
	check(tDisk.Data.Settings.sKeep == "the game's own data", "the game's own data untouched")
	-- a corrupted survivor: "done" says fail, not ok
	tDisk.Data.BEAST = { X11Survivor = { N = "1", P1 = "garbage", label = "survivor" } }
	L = start({ "BEASTLab", "StoreTest" })
	check(status(L, "X11|survivor") == "fail" and status(L, "X11|done") == "fail", "a bad survivor makes done fail: " .. detail(L, "X11|done"))
end
check(nSaveRequests >= 1, "saves were requested")

print(string.format("%s: %d passed, %d failed", bCorrupt and "corrupt" or "session", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
