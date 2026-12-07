-----------------------------------------------------------------------
--  Database.ParkTickLuaDatabase: ParkTick 0.1.0, test equipment for
--  BEAST phase 4 step A0's park guard (plan 3.12; session S24). Not a
--  product.
--
--  One tick, where = "park", that only counts its calls. BEAST's log gets
--  a line every 600 calls and one at each world event, with the count so
--  far, so S24 can see where park ticks ran and where they stopped:
--  Trading & Storage from a park, Exit to Main Menu over the kept park,
--  and the quit. Nothing every frame; no store, no page.
--  State lives in the global ParkTickState (BEAST spec 2.46).
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local table    = global.table

local Database = module(...)

local VERSION   = "0.1.0"
local LOG_EVERY = 600   -- calls between two count lines

local S = global.ParkTickState
if type(S) ~= "table" then
	S = { nCalls = 0, nLogged = 0 }
	global.ParkTickState = S
end

local Log = nil
local function log(sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or false
	end
	if Log then
		pcall(Log.Append, "info", "ParkTick", sText)
	end
end

local function tick(_, sWhere)
	S.nCalls = S.nCalls + 1
	if S.nCalls - S.nLogged >= LOG_EVERY then
		S.nLogged = S.nCalls
		log("park tick calls: " .. S.nCalls .. " (" .. tostring(sWhere) .. ")")
	end
end

local function onWorld(sEvent, tInfo)
	tInfo = type(tInfo) == "table" and tInfo or {}
	log(tostring(sEvent) .. " (" .. tostring(tInfo.world) .. (tInfo.parkKept and ", park kept" or "")
		.. (tInfo.quitting and ", quitting" or "") .. "): park tick calls so far " .. S.nCalls)
end

local Entry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "ParkTick",
			version = VERSION,
			needsBEAST = "0.1",
			tick = { fn = tick, where = "park", budgetMs = 0.25 },
			onWorld = onWorld,
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
