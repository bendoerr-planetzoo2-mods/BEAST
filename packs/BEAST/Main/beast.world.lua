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
--    OnPrepareToShutdown, and never anywhere else (2.83). The frame check
--    closes the open worlds then (tInfo.quitting), the first sign of the
--    quit; the close before OnPrepareToShutdown is the fallback (plan
--    deviation 9.7). A close handler at the quit runs after the world it
--    closes is gone, and no save starts after none (2.83): what it writes
--    to the store is lost (4.12d; runbook 8.11).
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
--
--  The park guard (phase 4 plan 3.12, A0): a "park" tick runs only when
--  World.ParkSafe says so: the park is the active world and open, no world
--  switch is under way, the start screen isn't up, and the park's own
--  per-frame work (Managers.HeatMapManager.Advance, stamped by BEAST's
--  before-hook) ran within GUARD_FRESH_MS, after the start screen last
--  came up (StartScreenHUD.Activate clears the stamp). Exit to Main Menu
--  never shuts the park's heat-map manager down, and PZ2QoL's 2026-10-18
--  crash came 0.5 s after Activate (kin.lua:293-299). It fails closed: if
--  any of the three game functions isn't hooked (absent, renamed, or its
--  module never loaded), park ticks don't run, BEAST logs it once and the
--  pages' banner says park features are off (BEAST.Swap.Notice).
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
-- the park guard (3.12): added after the table may already exist (2.46)
if type(W.tGuard) ~= "table" then
	W.tGuard = { nHeatAt = nil, bStartScreen = false, nAdvances = 0, nActivates = 0, nDeactivates = 0, nMissing = 0,
		tTold = {}, sLast = "not asked", bInstalled = false }
end
local Gd = W.tGuard

local GUARD_FRESH_MS = 1000    -- the heat map's last Advance counts this long (3.12; PZ2QoL's nTickFresh)
local GUARD_MISSING_FRAMES = 60 -- frames in an open park with a guard function missing before it is told
World.GUARD_FRESH_MS = GUARD_FRESH_MS
World.GUARD_MISSING_FRAMES = GUARD_MISSING_FRAMES
-- the game functions the guard stands on (also in BEAST.Pages.tHooks, for the update check)
local GUARD_FUNCS = {
	{ sModule = "Managers.HeatMapManager", sFunc = "Advance" },
	{ sModule = "StartScreen.Shared.StartScreenHUD", sFunc = "Activate" },
	{ sModule = "StartScreen.Shared.StartScreenHUD", sFunc = "Deactivate" },
}
World.GUARD_FUNCS = GUARD_FUNCS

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
	if sEvent == "park-close" then
		-- the stamp belongs to the park that closes: the next park's first frames
		-- never count its last Advance, however short the switch (Old Man on #54)
		Gd.nHeatAt = nil
	end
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
	local Dispatcher = need("BEAST.Dispatcher")
	if Dispatcher ~= nil and Dispatcher.CheckWaits ~= nil then
		Dispatcher.CheckWaits()
	end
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

-----------------------------------------------------------------------
-- The park guard (phase 4 plan 3.12)
-----------------------------------------------------------------------
local function perfNow()
	local bOk, t = pcall(function() return api.time.GetPerformanceTimer() end)
	return (bOk and t ~= nil) and t or nil
end

local function msSince(tStart)
	if tStart == nil then
		return nil
	end
	local bOk, n = pcall(function()
		return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), tStart))
	end)
	return (bOk and type(n) == "number") and n or nil
end

-- once per function: the log, and the pages' banner
local function tellMissing(sFunc)
	if Gd.tTold[sFunc] then
		return
	end
	Gd.tTold[sFunc] = true
	log("error", "BEAST", "park features are off: the game's " .. sFunc .. " isn't hooked or gives nothing (absent, renamed, or its "
		.. "module never loaded), so BEAST's park guard keeps every park tick from running (phase 4 plan 3.12); the update check lists it")
	local Swap = need("BEAST.Swap")
	if Swap ~= nil and Swap.Notice ~= nil then
		pcall(Swap.Notice, "BEAST", "park features are off: " .. sFunc .. " is missing")
	end
end

-- before Managers.HeatMapManager.Advance: the park's own per-frame work ran.
-- A timer that gives nothing leaves no stamp, so the guard stays closed: said
-- once, as a missing function is (Old Man on #54)
World.HeatMapAdvanced = function()
	Gd.nAdvances = Gd.nAdvances + 1
	Gd.nHeatAt = perfNow()
	if Gd.nHeatAt == nil then
		Gd.bNoTimer = true
		tellMissing("api.time.GetPerformanceTimer")
	end
end

-- before StartScreenHUD.Activate (bUp) and Deactivate: the start screen came
-- up or went away. Coming up clears the stamp, so only an Advance after it
-- counts (3.12)
World.StartScreen = function(bUp)
	if bUp then
		Gd.nActivates = Gd.nActivates + 1
		Gd.bStartScreen = true
		Gd.nHeatAt = nil
	else
		Gd.nDeactivates = Gd.nDeactivates + 1
		Gd.bStartScreen = false
	end
end

-- BEAST's before-hooks on the guard's three game functions (BEAST.Core, at boot)
World.InstallGuard = function(Dispatcher)
	if Gd.bInstalled or Dispatcher == nil then
		return
	end
	Gd.bInstalled = true
	Dispatcher.Hook("BEAST", { module = GUARD_FUNCS[1].sModule, func = GUARD_FUNCS[1].sFunc,
		before = function() World.HeatMapAdvanced() end })
	Dispatcher.Hook("BEAST", { module = GUARD_FUNCS[2].sModule, func = GUARD_FUNCS[2].sFunc,
		before = function() World.StartScreen(true) end })
	Dispatcher.Hook("BEAST", { module = GUARD_FUNCS[3].sModule, func = GUARD_FUNCS[3].sFunc,
		before = function() World.StartScreen(false) end })
end

-- the first guard function BEAST's hook isn't on, or nil when all three are.
-- A hook the dispatcher switched off counts as missing: an Activate hook off
-- would leave the 1 s window open (Lilith on #54)
local function missingGuardFunc()
	local Dispatcher = need("BEAST.Dispatcher")
	if Dispatcher == nil or Dispatcher.InPlace == nil or Dispatcher.HookOn == nil then
		return "BEAST.Dispatcher"
	end
	for _, f in ipairs(GUARD_FUNCS) do
		if not Dispatcher.InPlace(f.sModule, f.sFunc) or not Dispatcher.HookOn("BEAST", f.sModule, f.sFunc) then
			return f.sModule .. "." .. f.sFunc
		end
	end
	return nil
end

-- bLook: only look (BEAST Debug's line), so nothing is counted or told
local function guard(sWhere, bLook)
	if sWhere ~= "park" or W.sPark == nil then
		return false, "no open park"
	end
	if inWorldSwitch() then
		return false, "world switch"
	end
	-- before the start screen's flag: with no Deactivate it would stay up and
	-- hide what is missing
	local sMissing = missingGuardFunc()
	if sMissing ~= nil then
		if not bLook then
			Gd.nMissing = Gd.nMissing + 1
			if Gd.nMissing >= GUARD_MISSING_FRAMES then
				tellMissing(sMissing)
			end
		end
		return false, "no " .. sMissing
	end
	if not bLook then
		Gd.nMissing = 0
	end
	if Gd.bStartScreen then
		return false, "start screen up"
	end
	local nAge = msSince(Gd.nHeatAt)
	if nAge == nil then
		return false, Gd.bNoTimer and "no performance timer" or "no heat-map frame since the start screen or the last park"
	end
	if nAge > GUARD_FRESH_MS then
		return false, "heat map stale"
	end
	return true, "open"
end

-- whether a "park" tick may run this frame (3.12): true, or false and why.
-- BEAST.Tick asks once a frame, only when a park tick is due
World.ParkSafe = function(sWhere)
	local bOk, bSafe, sWhy = pcall(guard, sWhere)
	if not bOk then
		-- fails closed
		bSafe, sWhy = false, "guard failed: " .. tostring(bSafe)
	end
	Gd.sLast = bSafe and "open" or sWhy
	return bSafe, sWhy
end

-- for BEAST Debug: the guard's answer now and what it stands on. Not the last
-- park tick's answer: off the park no tick asks, so that one went stale (S24 10.8 i)
World.GuardText = function()
	local bOk, bSafe, sWhy = pcall(guard, W.sWhere, true)
	local sNow = not bOk and ("shut: guard failed: " .. tostring(bSafe)) or (bSafe and "open" or ("shut: " .. tostring(sWhy)))
	local nAge = msSince(Gd.nHeatAt)
	return "park guard: " .. sNow .. "; heat map " .. (nAge and string.format("%.0f ms ago", nAge)
		or (Gd.bNoTimer and "unknown: the performance timer gives nothing" or "not since the start screen or the last park"))
		.. " (" .. Gd.nAdvances .. " frames); start screen " .. (Gd.bStartScreen and "up" or "down") .. " (" .. Gd.nActivates .. " up, "
		.. Gd.nDeactivates .. " down)"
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
