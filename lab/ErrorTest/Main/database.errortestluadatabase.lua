-- ErrorTest: tries BEAST's server errors. Not for players.
--
-- Two listeners on the mod's handle each log every franchise server error they hear: its name or
-- code and its request type, with the count so far.

local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local table    = global.table

local Database = module(...)

local VERSION = "0.1.0"

local S = global.ErrorTestState
if type(S) ~= "table" then
	S = { nFirst = 0, nSecond = 0 }
	global.ErrorTestState = S
end

local Log = nil
local function log(sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or false
	end
	if Log then
		pcall(Log.Append, "info", "ErrorTest", sText)
	end
end

local function describe(nError, sName, nRequestType)
	return (sName or ("code " .. tostring(nError))) .. ", request " .. tostring(nRequestType)
end

local Entry = {
	AddBEASTMod = function(fnAdd)
		local handle = fnAdd({ name = "ErrorTest", version = VERSION, needsBEAST = "0.1" })
		if type(handle) ~= "table" or type(handle.AddServerErrorListener) ~= "function" then
			return
		end
		handle:AddServerErrorListener(function(nError, sName, nRequestType)
			S.nFirst = S.nFirst + 1
			log("first listener heard " .. describe(nError, sName, nRequestType) .. " (" .. S.nFirst .. " so far)")
		end)
		handle:AddServerErrorListener(function(nError, sName, nRequestType)
			S.nSecond = S.nSecond + 1
			log("second listener heard " .. describe(nError, sName, nRequestType) .. " (" .. S.nSecond .. " so far)")
		end)
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
