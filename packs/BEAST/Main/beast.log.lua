-----------------------------------------------------------------------
--  BEAST.Log: BEAST's log, a ring in memory (phase 1 plan 3.3).
--
--  Lua can't write files in retail builds (spec 2.21, X10), so the log
--  lives here and BEAST Debug shows and copies it. The newest LOG_MAX
--  entries are kept; older ones are dropped and counted.
--  State lives in the global BEASTState (spec 2.46): a module file can
--  run more than once during start-up, and its file-level locals don't
--  survive that.
-----------------------------------------------------------------------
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

-- sLevel: "info", "warn" or "error" (anything else is logged as "info").
-- Never throws: BEAST's files call it unguarded
Log.Append = function(sLevel, sSource, sText)
	pcall(append, sLevel, sSource, sText)
end

-- Returns a log function for one source: Log.Logger("overlays")("warn", "text")
Log.Logger = function(sSource)
	return function(sLevel, sText)
		Log.Append(sLevel, sSource, sText)
	end
end

-- every entry kept, oldest first, and how many were dropped before them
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
