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

api = {
	time = { GetTotalTimeUnscaled = function() return G.nTime end },
	content = { GetLoadedContentPackDebugNames = function() return G.tPacks end },
	debug = { IsDebugAllowed = function() return false end, Trace = function() end, Warning = function() end },
}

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
	G.nExpensive = 0
	tContentToCall = {}
end

-- a game start: InitContentToCall (each pack's database file runs at its
-- first tryrequire there, in pack order), then fnBetween (if any), then
-- Setup on every entry
function G.start(tPacks, fnBetween)
	G.tPacks = tPacks
	Main.InitContentToCall()
	if fnBetween ~= nil then
		fnBetween()
	end
	Main.CallOnContent("Setup")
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
