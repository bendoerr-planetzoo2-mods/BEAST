-- BEAST.Log: BEAST's log, kept in memory.
--
-- Lua can't write files in the released game, so BEAST Debug shows and copies the log.
-- The log holds the newest LOG_MAX entries, and counts the older ones it drops.
--
-- The log is in the global BEASTState because the game can run a module's file more than
-- once while starting, and the file's locals start empty each time.

local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local string   = global.string

local Log = module(...)

local LOG_MAX  = 500
local TEXT_MAX = 400
local LEVELS   = { info = true, warn = true, error = true }

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tLog) ~= "table" then
	S.tLog = { tItems = {}, nSeq = 0 }
end

Log.MAX = LOG_MAX

local function clean(v, nMax)
	local s = string.gsub(tostring(v), "%c", " ")
	if #s > nMax then
		s = string.sub(s, 1, nMax - 3) .. "..."
	end
	return s
end

local function now()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	return (bOk and type(n) == "number") and n or nil
end

local function append(sLevel, sSource, sText)
	local L = S.tLog
	L.nSeq = L.nSeq + 1
	L.tItems[(L.nSeq - 1) % LOG_MAX + 1] = {
		nSeq = L.nSeq,
		nTime = now(),
		sLevel = LEVELS[sLevel] and sLevel or "info",
		sSource = clean(sSource, 40),
		sText = clean(sText, TEXT_MAX),
	}
end

-- sLevel is "info", "warn" or "error"; anything else becomes "info". Never throws, so it
-- needs no pcall.
Log.Append = function(sLevel, sSource, sText)
	pcall(append, sLevel, sSource, sText)
end

-- Returns a log function for one source: Log.Logger("overlays")("warn", "text")
Log.Logger = function(sSource)
	return function(sLevel, sText)
		Log.Append(sLevel, sSource, sText)
	end
end

-- Returns the entries, oldest first, and how many older ones were dropped
Log.ReadAll = function()
	local L = S.tLog
	local nFirst = L.nSeq - LOG_MAX + 1
	if nFirst < 1 then
		nFirst = 1
	end
	local t = {}
	for i = nFirst, L.nSeq do
		t[#t + 1] = L.tItems[(i - 1) % LOG_MAX + 1]
	end
	return t, nFirst - 1
end

Log.Count = function()
	return S.tLog.nSeq
end
