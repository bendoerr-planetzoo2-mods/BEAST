-- BEAST.Errors: tell mods about the franchise server's errors.
--
-- The game ignores most of these errors, such as a refused listing, unless the open screen
-- handles them. BEAST passes every one on to the mods.
--
-- A mod listens through the handle that add() returned, best while it registers:
--   local stop = handle:AddServerErrorListener(function(code, name, requestType) end)
--
-- code, requestType  the game's numbers for the error and for the request
-- name               the game's DatabaseError_* name without that prefix, such as "NotEnoughCC",
--                    or nil if the code has none
-- stop()             removes the listener. stop is false if the listener was refused
--
-- The same function added twice is one listener. A listener that throws MAX_ERRORS times is
-- switched off until the game restarts. None run while BEAST's mods are off.
--
-- BEAST also logs each error and shows it in the banner on its open pages. A page shows the
-- same text only once, so a mod should tell the player about its own failed requests itself.
--
-- How to receive these errors was learned from PZ2QoL.

local global   = _G
local api      = global.api
local error    = global.error
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local string   = global.string

local Errors = module(...)

local MAX_ERRORS = 3
Errors.MAX_ERRORS = MAX_ERRORS

-- The franchise API's names for the codes
local NAMES = {
	"DatabaseError_Ok", "DatabaseError_Unknown", "DatabaseError_DidNotGetResponse",
	"DatabaseError_CouldNotParseResponse", "DatabaseError_InternalServerError",
	"DatabaseError_MaintainanceMode", "DatabaseError_NotAllowed", "DatabaseError_NotAuthorised",
	"DatabaseError_NotEnoughCC", "DatabaseError_NotImplemented", "DatabaseError_PlayerBanned",
	"DatabaseError_ProfanityFilter", "DatabaseError_UnprocessableContent",
}

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tErrors) ~= "table" then
	S.tErrors = { bInstalled = false, tListeners = {}, nHeard = 0, nPassed = 0 }
end
local E = S.tErrors

local log = global.require("BEAST.Log").Append
local need = global.require("BEAST.Modules").Loader()

-- The code's name, or nil if none matches. Without the franchise API not even Ok has a
-- name, so every code is then treated as an error.
local function nameOf(nError)
	local bOk, tFranchise = pcall(function() return api.world.GetWorldAPIs().franchise end)
	if not bOk or type(tFranchise) ~= "table" or nError == nil then
		return nil
	end
	for _, sName in ipairs(NAMES) do
		local bRead, v = pcall(function() return tFranchise[sName] end)
		if bRead and v ~= nil and v == nError then
			return (string.gsub(sName, "^DatabaseError_", ""))
		end
	end
	return nil
end

local function modsOff()
	local FailSafe = need("BEAST.FailSafe")
	return FailSafe ~= nil and FailSafe.ModsOff() == true
end

local function pass(t, nError, sName, nRequestType)
	if t.bOff or t.bRemoved or (t.tRec ~= nil and t.tRec.bDropped) then
		return
	end
	local bOk, sErr = pcall(t.fn, nError, sName, nRequestType)
	if bOk then
		return
	end
	t.nErrors = t.nErrors + 1
	if t.nErrors == 1 then
		log("error", t.sMod, "server-error listener failed: " .. tostring(sErr))
	end
	if t.nErrors >= MAX_ERRORS then
		t.bOff = true
		log("error", t.sMod, "server-error listener switched off for this run: " .. MAX_ERRORS .. " errors; last: " .. tostring(sErr))
	end
end

-- Log each error, pass it to the listeners, and show it in the banner
Errors.OnMessages = function(tMessages)
	if type(tMessages) ~= "table" then
		return
	end
	for _, tMsg in ipairs(tMessages) do
		if type(tMsg) == "table" then
			local sName = nameOf(tMsg.nError)
			if sName ~= "Ok" then
				E.nHeard = E.nHeard + 1
				local sError = sName or ("code " .. tostring(tMsg.nError))
				log("warn", "BEAST", "server error: " .. sError .. " (request " .. tostring(tMsg.nRequestType) .. ")")
				if not modsOff() then
					for _, t in ipairs(E.tListeners) do
						pass(t, tMsg.nError, sName, tMsg.nRequestType)
					end
					E.nPassed = E.nPassed + 1
				end
				local Swap = need("BEAST.Swap")
				if Swap ~= nil and Swap.Flash ~= nil then
					pcall(Swap.Flash, "BEAST", "Server error: " .. sError)
				end
			end
		end
	end
end

-- Only once: the game keeps the receiver until it exits, so a second one would pass on
-- every error twice
Errors.Install = function()
	if E.bInstalled then
		return true
	end
	local bOk, sErr = pcall(function()
		local nType = api.messaging.MsgType_DatabaseErrorMessage
		if nType == nil then
			error("api.messaging.MsgType_DatabaseErrorMessage is missing")
		end
		api.messaging.RegisterGlobalReceiver(nType, function(tMessages)
			pcall(Errors.OnMessages, tMessages)
		end)
	end)
	if not bOk then
		log("error", "BEAST", "server errors won't reach mods: " .. tostring(sErr))
		return false
	end
	E.bInstalled = true
	return true
end

-- Add a mod's listener. Returns the function that removes it, or false if it was refused.
Errors.AddListener = function(tRec, fn)
	local sMod = tostring(tRec.sName)
	if tRec.bDropped then
		log("warn", sMod, "AddServerErrorListener refused: BEAST dropped this mod")
		return false
	end
	if type(fn) ~= "function" then
		log("warn", sMod, "AddServerErrorListener needs a function, not a " .. type(fn))
		return false
	end
	-- Drop the removed listeners. This builds a new list, because OnMessages may be going
	-- through the old one.
	local tKept = {}
	local t = nil
	for _, tOld in ipairs(E.tListeners) do
		if not tOld.bRemoved then
			tKept[#tKept + 1] = tOld
			if tOld.tRec == tRec and tOld.fn == fn then
				t = tOld
			end
		end
	end
	E.tListeners = tKept
	if t == nil then
		t = { tRec = tRec, sMod = sMod, fn = fn, nErrors = 0, bOff = false, bRemoved = false }
		E.tListeners[#E.tListeners + 1] = t
	end
	return function()
		t.bRemoved = true
	end
end

-- For the tests
Errors.State = function()
	local tList = {}
	for i, t in ipairs(E.tListeners) do
		tList[i] = { sMod = t.sMod, nErrors = t.nErrors, bOff = t.bOff, bRemoved = t.bRemoved }
	end
	return { bInstalled = E.bInstalled, nHeard = E.nHeard, nPassed = E.nPassed, tListeners = tList }
end
