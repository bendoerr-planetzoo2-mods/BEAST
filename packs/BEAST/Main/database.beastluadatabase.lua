-- Database.BEASTLuaDatabase: the file through which the game starts BEAST.
--
-- BEAST (Bendo's Extension And Script Toolkit) lets several Planet Zoo 2 mods share the
-- game's pages and the game code they hook.
--
-- The game runs this file without catching errors, so an error here crashes it at start-up.
-- Copy every global into a local before module(...), because globals can't be reached after
-- it, and run everything else inside pcall. If BEAST's modules don't load, the game runs as
-- if BEAST weren't installed.
--
-- To uninstall, close the game and delete Win64\ovldata\BEAST.

local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring

local Database = module(...)

local function load(sName)
	local bOk, t = pcall(global.require, sName)
	if bOk and type(t) == "table" then
		return t
	end
	return nil, tostring(t)
end

-- Count the runs: the game can run this file more than once
pcall(function()
	local S = global.BEASTState
	if type(S) ~= "table" then
		S = {}
		global.BEASTState = S
	end
	S.nRuns = (S.nRuns or 0) + 1
	local Core, sErr = load("BEAST.Core")
	if Core == nil then
		S.sBootError = "BEAST.Core didn't load: " .. tostring(sErr)
		return
	end
	Core.Boot()
end)

Database.AddContentToCall = function(tContentToCall)
	pcall(function()
		local Core = load("BEAST.Core")
		if Core ~= nil then
			Core.AddContentToCall(tContentToCall)
		end
	end)
end
