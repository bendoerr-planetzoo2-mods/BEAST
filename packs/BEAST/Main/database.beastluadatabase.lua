-----------------------------------------------------------------------
--  Database.BEASTLuaDatabase: BEAST's entry point.
--  BEAST (Bendo's Extension And Script Toolkit) lets several Planet Zoo 2
--  mods share the game's pages. Spec: docs/2026-12-01 Initial Spec.md.
--
--  The game runs this file on its start-up coroutine without catching
--  errors, so an error here crashes the game at start (spec 2.55): every
--  global is a local taken before module(...) (2.56), and everything
--  else runs inside pcall. If BEAST's own modules fail to load, BEAST
--  joins nothing and the game runs as without it (4.18).
--  Uninstall: delete Win64\ovldata\BEAST while the game is closed.
-----------------------------------------------------------------------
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

-- the file's runs, counted (it can run more than once, 2.46)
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
