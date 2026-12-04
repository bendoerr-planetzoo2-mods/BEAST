-----------------------------------------------------------------------
--  BEAST.World: where the player is, and world events for mods (spec
--  4.13; phase 2 plan step 3, deviation 9.3).
--
--  A mod registers  onWorld = function(sEvent, tInfo) end  in AddBEASTMod.
--  Events: hub-open, hub-close, park-open, park-close, shutdown.
--  tInfo: { world = <the world's name>, parkKept = true when the hub opened
--  over a park that stays loaded }.
--
--  How the game changes worlds (game source, build 27037565):
--  - A full change runs BaseGame.TransitionToNewWorld(old, new) on the
--    game script: it runs the old world to its end, then unloads it and
--    loads the new one. BEAST's before-hook there sends the close events,
--    while the old world is still there to read.
--  - Trading & Storage from a park doesn't: the park's HUD calls
--    api.world.Activate("StartScreenGlobe") and the park stays loaded (2.50,
--    2.81). The way back activates the park again. The hub world stays
--    resident (GameScript's tResidentWorlds), so its close coming a frame
--    after the change tears nothing down.
--  - Open events come from the frame check, once the new world is active
--    and has a script. The intro and the loading screen send none.
--  Sequence: hub-open (main menu) -> to a park: hub-close (before), then
--  park-open -> Trading & Storage: hub-open { parkKept } -> back:
--  hub-close, no new park-open -> to the menu: park-close (before), then
--  hub-open -> quit: the open worlds' closes, then shutdown.
--
--  Where (for ticks, 4.11): "intro" (introsequence), "hub"
--  (startscreenglobe), "loading" (loadingscreen, or another world with no
--  script), else "park". One world handle a frame (GetActive), so a frame
--  mid-change never mixes two worlds. Each change is logged by name.
--  Each mod's handler in its own pcall, off after MAX_ERRORS; mods off
--  (a fail-safe stage) or skipped get nothing. State: BEASTState.tWorld.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table

local World = module(...)

local MAX_ERRORS = 3
local HUB_WORLD  = "startscreenglobe"
World.MAX_ERRORS = MAX_ERRORS

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tWorld) ~= "table" then
	S.tWorld = { sWorld = nil, sWhere = nil, nFrame = 0, nWhereAt = nil, bHubOpen = false, sPark = nil, bParkOpen = false,
		bShutdown = false, tSent = {}, bFailedLogged = false }
end
local W = S.tWorld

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

-- BEAST's modules, looked up once (no require every frame: BEAST's require
-- wrapper re-checks every hooked module after each call)
local tModules = {}
local function need(sName)
	local t = tModules[sName]
	if t ~= nil then
		return t
	end
	local bOk, tLoaded = pcall(global.require, sName)
	if bOk and type(tLoaded) == "table" then
		tModules[sName] = tLoaded
		return tLoaded
	end
	return nil
end

-----------------------------------------------------------------------
-- Where the player is
-----------------------------------------------------------------------
local function activeWorld()
	local bOk, w = pcall(function() return api.world.GetActive() end)
	if bOk and w ~= nil then
		return w
	end
	bOk, w = pcall(function() return api.world.GetCurrent() end)
	return (bOk and w ~= nil) and w or nil
end

local function hasScript(w)
	local bOk, script = pcall(function() return api.world.GetScript(w) end)
	return bOk and script ~= nil
end

local function placeOf(w)
	local sWorld = w ~= nil and string.lower(tostring(w)) or "?"
	if sWorld == "introsequence" then
		return "intro", sWorld
	elseif sWorld == HUB_WORLD then
		return "hub", sWorld
	elseif sWorld == "loadingscreen" or w == nil or not hasScript(w) then
		return "loading", sWorld
	end
	return "park", sWorld
end

-----------------------------------------------------------------------
-- Sending events
-----------------------------------------------------------------------
local function send(sEvent, tInfo)
	W.tSent[#W.tSent + 1] = sEvent
	if #W.tSent > 50 then
		table.remove(W.tSent, 1)
	end
	log("info", "BEAST", "world event " .. sEvent .. " (" .. tostring(tInfo.world) .. (tInfo.parkKept and ", park kept" or "") .. ")")
	local FailSafe = need("BEAST.FailSafe")
	if FailSafe ~= nil and FailSafe.ModsOff() then
		return
	end
	local Core = need("BEAST.Core")
	for _, tRec in ipairs(Core and Core.Mods() or {}) do
		local h = tRec.tOnWorld
		if h ~= nil and not h.bOff and tRec.sStatus ~= "skipped" then
			local bOk, sErr = pcall(h.fn, sEvent, { world = tInfo.world, parkKept = tInfo.parkKept == true })
			h.nCalls = h.nCalls + 1
			if not bOk then
				h.nErrors = h.nErrors + 1
				log("error", tRec.sName, "onWorld (" .. sEvent .. ") failed: " .. tostring(sErr))
				if h.nErrors >= MAX_ERRORS then
					h.bOff = true
					log("error", tRec.sName, "onWorld switched off for this run after " .. MAX_ERRORS .. " errors")
				end
			end
		end
	end
end

-- the closes before a full world change or the quit: the hub, then a park
-- (kept or open), each only if open
local function closeAll()
	if W.bHubOpen then
		W.bHubOpen = false
		send("hub-close", { world = HUB_WORLD })
	end
	if W.sPark ~= nil then
		local sPark = W.sPark
		W.sPark, W.bParkOpen = nil, false
		send("park-close", { world = sPark })
	end
end

-----------------------------------------------------------------------
-- From the game
-----------------------------------------------------------------------

-- every game frame (BEAST's before-hook on GameScript.OnAdvance): the
-- active world, and the open events once it has a script
local function frame()
	W.nFrame = W.nFrame + 1
	local w = activeWorld()
	local sWhere, sWorld = placeOf(w)
	local FailSafe = need("BEAST.FailSafe")
	W.nWhereAt = FailSafe and FailSafe.Frames() or nil
	if sWorld ~= W.sWorld or sWhere ~= W.sWhere then
		log("info", "BEAST", "world " .. sWorld .. " (ticks see \"" .. sWhere .. "\")")
		W.sWorld, W.sWhere = sWorld, sWhere
	end
	if W.bShutdown then
		return
	end
	if sWhere == "hub" then
		if not W.bHubOpen then
			W.bHubOpen = true
			-- a park still loaded under the hub: Trading & Storage from a park (2.50)
			send("hub-open", { world = HUB_WORLD, parkKept = W.sPark ~= nil })
			W.bParkOpen = false
		end
	elseif sWhere == "park" then
		if W.bHubOpen then
			-- back from the hub to the kept park, or a hub left without a full change
			W.bHubOpen = false
			send("hub-close", { world = HUB_WORLD })
		end
		if W.sPark ~= nil and W.sPark ~= sWorld then
			-- another park without a full change (not seen; closed to keep the pairs)
			local sOld = W.sPark
			W.sPark = nil
			send("park-close", { world = sOld })
		end
		if W.sPark == nil then
			W.sPark, W.bParkOpen = sWorld, true
			send("park-open", { world = sWorld })
		end
		W.bParkOpen = true
	end
end

World.Frame = function()
	local bOk, sErr = pcall(frame)
	if not bOk and not W.bFailedLogged then
		W.bFailedLogged = true
		log("error", "BEAST", "the world check failed (logged once): " .. tostring(sErr))
	end
end

-- before GameScript.TransitionToNewWorld(old, new): the old world still runs
World.BeforeTransition = function(_, sOld, sNew)
	pcall(function()
		local sNewLower = string.lower(tostring(sNew or ""))
		log("info", "BEAST", "world change " .. tostring(sOld) .. " -> " .. tostring(sNew))
		-- a park, open or kept under the hub, that the change takes away: it closes first
		if W.sPark ~= nil and sNewLower ~= W.sPark then
			local sPark = W.sPark
			W.sPark, W.bParkOpen = nil, false
			send("park-close", { world = sPark })
		end
		-- the hub closes unless the change leads to it (leaving a kept park for the
		-- menu: the hub stays the open world, no new hub-open)
		if W.bHubOpen and sNewLower ~= HUB_WORLD then
			W.bHubOpen = false
			send("hub-close", { world = HUB_WORLD })
		end
	end)
end

-- before GameScript.OnPrepareToShutdown: the open worlds close, then shutdown
World.BeforeShutdown = function()
	pcall(function()
		if W.bShutdown then
			return
		end
		closeAll(false)
		W.bShutdown = true
		send("shutdown", { world = W.sWorld })
	end)
end

-- where the player is this frame (ticks, 4.11): the frame check's answer
-- when it ran this game frame (the fail-safe counts them), else worked out now
World.Where = function()
	local FailSafe = need("BEAST.FailSafe")
	if W.sWhere ~= nil and W.nWhereAt ~= nil and FailSafe ~= nil and W.nWhereAt == FailSafe.Frames() then
		return W.sWhere
	end
	return (placeOf(activeWorld()))
end

World.FrameCount = function()
	return W.nFrame
end

-----------------------------------------------------------------------
-- Registration (called by BEAST.Core's checkMod)
-----------------------------------------------------------------------
World.Check = function(v)
	if type(v) ~= "function" then
		return nil, "onWorld is a " .. type(v) .. ", not a function"
	end
	return { fn = v, nCalls = 0, nErrors = 0, bOff = false }
end

World.State = function()
	return W
end
