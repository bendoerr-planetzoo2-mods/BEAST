-----------------------------------------------------------------------
--  BEAST.Errors: the franchise server's errors, for every mod (phase 4
--  plan 5d E7; Trade Center Master release 1 plan step B1).
--
--  The game hands each server error to the global receivers registered
--  for api.messaging.MsgType_DatabaseErrorMessage, as a list of
--  { nError, nRequestType }. The game itself reacts only to "server
--  unreachable", so any other refusal (a listing the server won't take)
--  is dropped unless the screen handles it. BEAST registers one receiver,
--  once per run, and passes each error that isn't Ok to the mods.
--  PZ2QoL's receiver is the reference for this route (proven in play);
--  this module is written new.
--
--  A mod listens on its handle (the table AddBEASTMod's fnAdd returns),
--  once, best when it registers:
--      local fnStop = handle:AddServerErrorListener(function(nError, sName, nRequestType) end)
--  It returns a function that removes the listener (false when refused).
--  The same function added again is one listener. A mod BEAST drops
--  (its pack's AddBEASTMod threw after registering it) hears nothing.
--  sName is the DatabaseError_* name without its prefix ("NotEnoughCC"),
--  read from the franchise API's own values, or nil when none matches.
--  Without the franchise API no code has a name, not even Ok's, so every
--  code is passed on, as PZ2QoL did.
--  Listeners hear an error before anything else, each in its own pcall,
--  in the order they were added: a failing banner can't hide an error
--  from a mod waiting for an answer. A listener that throws MAX_ERRORS
--  times is off for the run, logged. While BEAST's mods are off (the
--  fail-safe, spec 4.18) no listener runs.
--  Then a log line and a banner line on BEAST's open pages, "Server error:
--  <name or code>" (BEAST.Swap.Flash). In the trade centre the hub page
--  is open, so the line shows there; with no page open the error is only
--  logged: unlike PZ2QoL, BEAST shows no game dialog for it. The page
--  shows each line once, so a refusal that recurs is silent there after
--  the first; the mod that acted hears every one and shows its own.
-----------------------------------------------------------------------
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

-- the franchise API's names for the codes (its DatabaseError_* values)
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

local Log = nil
local function log(sLevel, sSource, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or nil
	end
	if Log ~= nil then
		pcall(Log.Append, sLevel, sSource, sText)
	end
end

local tModules = {}
local function need(sName)
	local t = tModules[sName]
	if t ~= nil then
		return t or nil
	end
	local bOk, tLoaded = pcall(global.require, sName)
	tModules[sName] = (bOk and type(tLoaded) == "table") and tLoaded or false
	return tModules[sName] or nil
end

-- the code's name, from the franchise API's own values; nil when none matches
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

-- the receiver's work: each error that isn't Ok to the listeners, then the banner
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

-- once per run: the game keeps a global receiver for the run, so a second
-- registration would hear each error twice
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

-- the mod's listener (from its handle, tRec the mod's record). Returns the
-- function that removes it, or false: a value that isn't a function, or a
-- mod BEAST dropped. The same function added again is the same listener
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
	-- removed listeners leave the list here, so it doesn't grow with each
	-- remove and add (a new table: an error being passed keeps its own)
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

-- for BEAST Debug and tests
Errors.State = function()
	local tList = {}
	for i, t in ipairs(E.tListeners) do
		tList[i] = { sMod = t.sMod, nErrors = t.nErrors, bOff = t.bOff, bRemoved = t.bRemoved }
	end
	return { bInstalled = E.bInstalled, nHeard = E.nHeard, nPassed = E.nPassed, tListeners = tList }
end
