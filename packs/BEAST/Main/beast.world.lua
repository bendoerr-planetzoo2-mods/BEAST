-----------------------------------------------------------------------
--  BEAST.World: where the player is, and world events for mods (spec
--  4.13; phase 2 plan step 3, deviation 9.3).
--
--  A mod registers  onWorld = function(sEvent, tInfo) end  in AddBEASTMod.
--  Events: hub-open, hub-close, park-open, park-close, shutdown.
--  tInfo: { world = <the world's name>, parkKept = true when the hub opened
--  over a park that stays loaded, quitting = true on the closes of a quit
--  and on shutdown }.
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
--  - A full change always closes the park, open or kept, also into a world
--    of the same name (a park reloaded, another save; Kitten on #23).
--  - Open events come from the frame check, once the new world is active
--    and has a script, and never while the game is between worlds
--    (api.game.IsInWorldSwitch), so the world being closed can't reopen.
--    The intro and the loading screen send none.
--  - "Exit to Main Menu" from a park is the same: the park stays loaded
--    under the menu (2.82), so the hub opens with parkKept.
--  - The quit: the world goes to none, outside a switch, 0.9-2.8 s before
--    OnPrepareToShutdown, and never anywhere else (2.83). A save asked for
--    inside OnPrepareToShutdown is lost (S20 Q5); the game's own quit save,
--    where there is one, runs earlier (from a park, S8; from the main menu
--    with no park there was none, 2.83). So the frame check closes the open
--    worlds when the world goes to none (tInfo.quitting), and the store
--    asks for its save then and drives it; the close before
--    OnPrepareToShutdown is the fallback (plan deviation 9.7). A close
--    handler at the quit runs after the world it closes is gone.
--  Frames that run during a switch, and after shutdown, are counted
--  (W.nSwitchFrames, logged when the switch is over; W.nAfterShutdown).
--  Sequence: hub-open (main menu) -> to a park: hub-close (before), then
--  park-open -> Trading & Storage, or Exit to Main Menu: hub-open
--  { parkKept } -> back: hub-close, no new park-open -> a full change:
--  the kept park's park-close (before) -> quit: the world goes to none,
--  the open worlds' closes { quitting }, then at OnPrepareToShutdown
--  shutdown.
--
--  Where (for ticks, 4.11): "intro" (introsequence), "hub"
--  (startscreenglobe), "loading" (loadingscreen, or another world with no
--  script), else "park". One world handle a frame (GetActive), so a frame
--  mid-change never mixes two worlds. Each change is logged by name.
--  Each mod's handler in its own pcall, off after MAX_ERRORS; mods off
--  (a fail-safe stage) or skipped get nothing. BEAST's own listeners
--  (World.Listen: the store's save at a world close, step 4) run after the
--  mods' handlers, also when mods are off. State: BEASTState.tWorld.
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
	S.tWorld = { sWorld = nil, sWhere = nil, nFrame = 0, nWhereAt = nil, bHubOpen = false, sPark = nil,
		bShutdown = false, tSent = {}, bFailedLogged = false, bCloseFailedLogged = false }
end
local W = S.tWorld
-- BEAST's own listeners ({ sName, fn }, World.Listen): the store's save at a world close
if type(W.tListeners) ~= "table" then
	W.tListeners = {}
end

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
-- wrapper re-checks every hooked module after each call). A failed lookup is
-- kept too (false), so a broken install doesn't bring the per-frame require
-- back (Kitten on #23)
local tModules = {}
local function need(sName)
	local t = tModules[sName]
	if t ~= nil then
		return t or nil
	end
	local bOk, tLoaded = pcall(global.require, sName)
	if bOk and type(tLoaded) == "table" then
		tModules[sName] = tLoaded
		return tLoaded
	end
	tModules[sName] = false
	log("error", "BEAST", "the world check can't load " .. sName .. ": " .. tostring(tLoaded))
	return nil
end

-- the game is between worlds (BaseGame.TransitionToNewWorld's bInWorldSwitch):
-- no open events then, so the world being closed is never opened again
local function inWorldSwitch()
	local bOk, b = pcall(function() return api.game.IsInWorldSwitch() end)
	return bOk and b == true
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

-- the place, the world's name in lower case (for comparing), and as the game spells it (for the log)
local function placeOf(w)
	local sRaw = w ~= nil and tostring(w) or "?"
	local sWorld = string.lower(sRaw)
	if sWorld == "introsequence" then
		return "intro", sWorld, sRaw
	elseif sWorld == HUB_WORLD then
		return "hub", sWorld, sRaw
	elseif sWorld == "loadingscreen" or w == nil or not hasScript(w) then
		return "loading", sWorld, sRaw
	end
	return "park", sWorld, sRaw
end

-----------------------------------------------------------------------
-- Sending events
-----------------------------------------------------------------------
local sendToMods

local function send(sEvent, tInfo)
	W.tSent[#W.tSent + 1] = sEvent
	if #W.tSent > 50 then
		table.remove(W.tSent, 1)
	end
	log("info", "BEAST", "world event " .. sEvent .. " (" .. tostring(tInfo.world) .. (tInfo.parkKept and ", park kept" or "")
		.. (tInfo.quitting and ", quitting" or "") .. ")")
	local FailSafe = need("BEAST.FailSafe")
	if FailSafe == nil or not FailSafe.ModsOff() then
		sendToMods(sEvent, tInfo)
	end
	-- BEAST's own listeners, after the mods' handlers (so a change a mod makes
	-- in its close handler is in the store's save), and also when mods are off
	for _, tListener in ipairs(W.tListeners) do
		local bOk, sErr = pcall(tListener.fn, sEvent, tInfo)
		if not bOk then
			log("error", "BEAST", "BEAST's " .. tListener.sName .. " world listener failed (" .. sEvent .. "): " .. tostring(sErr))
		end
	end
end

-- each mod's handler, in its own pcall
sendToMods = function(sEvent, tInfo)
	local Core = need("BEAST.Core")
	for _, tRec in ipairs(Core and Core.Mods() or {}) do
		local h = tRec.tOnWorld
		if h ~= nil and not h.bOff and tRec.sStatus ~= "skipped" then
			local bOk, sErr = pcall(h.fn, sEvent, { world = tInfo.world, parkKept = tInfo.parkKept == true, quitting = tInfo.quitting == true })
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
-- bAtShutdown: the fallback inside OnPrepareToShutdown. BEAST's own listeners
-- see it (tInfo.atShutdown; mods don't): the store only asks for a save
-- there, never starts one (Kitten on #29)
local function closeAll(bQuitting, bAtShutdown)
	if W.bHubOpen then
		W.bHubOpen = false
		send("hub-close", { world = HUB_WORLD, quitting = bQuitting, atShutdown = bAtShutdown })
	end
	if W.sPark ~= nil then
		local sPark = W.sPark
		W.sPark = nil
		send("park-close", { world = sPark, quitting = bQuitting, atShutdown = bAtShutdown })
	end
end

local function closeFailed(sWhere, sErr)
	if not W.bCloseFailedLogged then
		W.bCloseFailedLogged = true
		log("error", "BEAST", "world closes failed " .. sWhere .. " (logged once): " .. tostring(sErr))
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
	local sWhere, sWorld, sRaw = placeOf(w)
	local FailSafe = need("BEAST.FailSafe")
	W.nWhereAt = FailSafe and FailSafe.Frames() or nil
	if sWorld ~= W.sWorld or sWhere ~= W.sWhere then
		-- the game's own spelling, which S20 checks (Kitten on #23)
		log("info", "BEAST", "world " .. sRaw .. " (ticks see \"" .. sWhere .. "\")")
		W.sWorld, W.sWhere = sWorld, sWhere
	end
	if W.bShutdown then
		-- frames after the quit's events: S20 measures them (Old Man on #27)
		W.nAfterShutdown = (W.nAfterShutdown or 0) + 1
		return
	end
	if inWorldSwitch() then
		W.bInSwitch = true
		W.nSwitchFrames = (W.nSwitchFrames or 0) + 1
		return
	end
	if W.bInSwitch then
		-- how many frames ran between a close and the next open (Old Man on #27)
		log("info", "BEAST", "world switch over: " .. tostring(W.nSwitchFrames) .. " frames ran during it")
		W.bInSwitch, W.nSwitchFrames = false, 0
	end
	-- the quit's first sign (spec 2.83): the world goes to none, outside a
	-- switch, 0.9-2.8 s before OnPrepareToShutdown, and never anywhere else
	-- (S20). A save asked for inside OnPrepareToShutdown is lost (S20 Q5), so
	-- the open worlds close now, while the game still saves; the close at
	-- OnPrepareToShutdown is the fallback (plan deviation 9.7)
	if w == nil or sRaw == "" then
		if not W.bQuitClosed and (W.bHubOpen or W.sPark ~= nil) then
			W.bQuitClosed = true
			log("info", "BEAST", "the world went to none: the quit's first sign (2.83); the open worlds close now")
			closeAll(true)
		end
		return
	end
	if W.bQuitClosed then
		-- not seen (S20): a world after none, so not a quit after all
		W.bQuitClosed = false
		-- what it can't undo is said (Kitten on #29): the closes were sent as
		-- quitting, a kept park now reads as closed, and the page views are gone
		log("warn", "BEAST", "a world came back after the world went to none: not a quit after all; world events go on, "
			.. "but the closes were sent as quitting, a kept park now reads as closed, and the store's page views were dropped")
	end
	if sWhere == "hub" then
		if not W.bHubOpen then
			W.bHubOpen = true
			-- a park still loaded under the hub: Trading & Storage from a park (2.50)
			send("hub-open", { world = HUB_WORLD, parkKept = W.sPark ~= nil })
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
			W.sPark = sWorld
			send("park-open", { world = sWorld })
		end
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
	local bOk, sErr = pcall(function()
		local sNewLower = string.lower(tostring(sNew or ""))
		log("info", "BEAST", "world change " .. tostring(sOld) .. " -> " .. tostring(sNew))
		-- a park, open or kept under the hub, always closes: a full change unloads
		-- the old world, also when the new one has the same name (a park reloaded,
		-- or another save in a park; Kitten on #23). The frame check opens the new
		-- one once the switch is over
		if W.sPark ~= nil then
			local sPark = W.sPark
			W.sPark = nil
			send("park-close", { world = sPark })
		end
		-- the hub closes unless the change leads to it (leaving a kept park for the
		-- menu: the hub stays the open world, no new hub-open)
		if W.bHubOpen and sNewLower ~= HUB_WORLD then
			W.bHubOpen = false
			send("hub-close", { world = HUB_WORLD })
		end
	end)
	if not bOk then
		closeFailed("before a world change", sErr)
	end
end

-- before GameScript.OnPrepareToShutdown: any world still open closes (the
-- fallback: normally the frame check closed them when the world went to
-- none), then shutdown
World.BeforeShutdown = function()
	-- first, before anything that can throw: the store's drive stops on it
	-- (no save started in the exit window; Kitten on #29)
	W.bShutdownStarted = true
	local bOk, sErr = pcall(function()
		if W.bShutdown then
			return
		end
		closeAll(true, true)
		W.bShutdown = true
		send("shutdown", { world = (W.sWorld ~= nil and W.sWorld ~= "") and W.sWorld or "none", quitting = true, atShutdown = true })
	end)
	if not bOk then
		closeFailed("before the quit", sErr)
	end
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

-- the place is open: between its open and close events (BEAST.Tick runs a
-- place's ticks only then; Old Man on #27). "intro" and "loading" have no
-- events and count as open
World.Open = function(sWhere)
	if sWhere == "hub" then
		return W.bHubOpen == true
	elseif sWhere == "park" then
		return W.sPark ~= nil
	end
	return true
end

-- the quit's events have been sent
World.ShutDown = function()
	return W.bShutdown == true
end

-- OnPrepareToShutdown has begun (set before anything there can throw)
World.ShutdownStarted = function()
	return W.bShutdownStarted == true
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

-- BEAST's own listener for every event, after the mods' handlers; one per
-- name, so a re-run file (2.46) doesn't add it twice. Not for mods: they
-- register onWorld
World.Listen = function(sName, fn)
	for _, tListener in ipairs(W.tListeners) do
		if tListener.sName == sName then
			tListener.fn = fn
			return
		end
	end
	W.tListeners[#W.tListeners + 1] = { sName = sName, fn = fn }
end

World.State = function()
	return W
end
