-- BEAST.World: tell mods when the hub and parks open and close, and BEAST where the player is.
--
-- A mod registers onWorld = function(event, info) end in AddBEASTMod.
-- event  "hub-open", "hub-close", "park-open", "park-close" or "shutdown"
-- info   { world    = the world's name, in lower case,
--          parkKept = true if the hub opened while a park stays loaded,
--          quitting = true if the game is quitting }
--
-- What the player does, and what a mod hears:
--   starts the game                       hub-open
--   opens a park                          hub-close, park-open
--   Trading & Storage, Exit to Main Menu  hub-open (parkKept): the park stays loaded
--   goes back to that park                hub-close
--   opens another park, or reloads        park-close, hub-close if the hub is open, park-open
--   quits                                 hub-close and park-close if open, shutdown: all quitting
--
-- Closes come while the old world still exists, except when quitting. Then the world is already
-- gone, and the game starts no more saves, so what a mod stores at that point is lost.
--
-- A handler that throws MAX_ERRORS times is switched off until the game restarts. None run
-- while BEAST's mods are off.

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
	S.tWorld = { sWorld = nil, sWhere = nil, nWhereAt = nil, bHubOpen = false, sPark = nil,
		bShutdown = false, tSent = {}, bFailedLogged = false, bCloseFailedLogged = false }
end
local W = S.tWorld
-- BEAST's own listeners, { sName, fn }
if type(W.tListeners) ~= "table" then
	W.tListeners = {}
end
-- For World.ParkSafe. Added separately, because W may already exist.
if type(W.tGuard) ~= "table" then
	W.tGuard = { nHeatAt = nil, bStartScreen = false, nAdvances = 0, nActivates = 0, nDeactivates = 0, nMissing = 0,
		tTold = {}, sLast = "not asked", bInstalled = false }
end
local Gd = W.tGuard

local GUARD_FRESH_MS = 1000    -- how recently the park's heat map must have been updated
local GUARD_MISSING_FRAMES = 60 -- frames a guard function may be missing in an open park before BEAST says so
World.GUARD_FRESH_MS = GUARD_FRESH_MS
World.GUARD_MISSING_FRAMES = GUARD_MISSING_FRAMES
-- The game functions that World.ParkSafe needs. BEAST.Pages.tHooks lists them too.
local GUARD_FUNCS = {
	{ sModule = "Managers.HeatMapManager", sFunc = "Advance" },
	{ sModule = "StartScreen.Shared.StartScreenHUD", sFunc = "Activate" },
	{ sModule = "StartScreen.Shared.StartScreenHUD", sFunc = "Deactivate" },
}
World.GUARD_FUNCS = GUARD_FUNCS

local log = global.require("BEAST.Log").Append
local need = global.require("BEAST.Modules").Loader()

-- Whether the game is between worlds. An open event then could be for the world that is closing.
local function inWorldSwitch()
	local bOk, b = pcall(function() return api.game.IsInWorldSwitch() end)
	return bOk and b == true
end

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

-- Returns the place, the world's name in lower case, and the name as the game spells it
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

local sendToMods

local function send(sEvent, tInfo)
	if sEvent == "park-close" then
		-- The next park must not use this park's last heat-map update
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
	-- After the mods' handlers, so that BEAST.Store saves what they changed. Also when the mods are
	-- off.
	for _, tListener in ipairs(W.tListeners) do
		local bOk, sErr = pcall(tListener.fn, sEvent, tInfo)
		if not bOk then
			log("error", "BEAST", "BEAST's " .. tListener.sName .. " world listener failed (" .. sEvent .. "): " .. tostring(sErr))
		end
	end
end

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

-- Send the close events of the hub and the park, if they are open.
-- bAtShutdown: called from OnPrepareToShutdown. Only BEAST's own listeners are told.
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

-- Every game frame: find the active world, and send what has opened or closed
local function frame()
	local w = activeWorld()
	local sWhere, sWorld, sRaw = placeOf(w)
	local FailSafe = need("BEAST.FailSafe")
	W.nWhereAt = FailSafe and FailSafe.Frames() or nil
	local Dispatcher = need("BEAST.Dispatcher")
	if Dispatcher ~= nil and Dispatcher.CheckWaits ~= nil then
		Dispatcher.CheckWaits()
	end
	if sWorld ~= W.sWorld or sWhere ~= W.sWhere then
		log("info", "BEAST", "world " .. sRaw .. " (ticks see \"" .. sWhere .. "\")")
		W.sWorld, W.sWhere = sWorld, sWhere
	end
	if W.bShutdown then
		-- Counted for the tests
		W.nAfterShutdown = (W.nAfterShutdown or 0) + 1
		return
	end
	if inWorldSwitch() then
		W.bInSwitch = true
		W.nSwitchFrames = (W.nSwitchFrames or 0) + 1
		return
	end
	if W.bInSwitch then
		log("info", "BEAST", "world switch over: " .. tostring(W.nSwitchFrames) .. " frames ran during it")
		W.bInSwitch, W.nSwitchFrames = false, 0
	end
	-- The player is quitting: the active world is gone, 0.9 to 2.8 s before OnPrepareToShutdown.
	-- This happens at no other time after the game has started.
	if w == nil or sRaw == "" then
		if not W.bQuitClosed and (W.bHubOpen or W.sPark ~= nil) then
			W.bQuitClosed = true
			log("info", "BEAST", "the world went to none: the quit's first sign (2.83); the open worlds close now")
			closeAll(true)
		end
		return
	end
	if W.bQuitClosed then
		-- Not seen so far: a world came back, so the game isn't quitting
		W.bQuitClosed = false
		log("warn", "BEAST", "a world came back after the world went to none: not a quit after all; world events go on, "
			.. "but the closes were sent as quitting, a kept park now reads as closed, and the store's page views were dropped")
	end
	if sWhere == "hub" then
		if not W.bHubOpen then
			W.bHubOpen = true
			-- If a park is still loaded, the player came from it
			send("hub-open", { world = HUB_WORLD, parkKept = W.sPark ~= nil })
		end
	elseif sWhere == "park" then
		if W.bHubOpen then
			-- Back from the hub to the park that stayed loaded
			W.bHubOpen = false
			send("hub-close", { world = HUB_WORLD })
		end
		if W.sPark ~= nil and W.sPark ~= sWorld then
			-- Not seen so far: another park without a full world change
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

-- Before the game unloads the old world and loads the new one
World.BeforeTransition = function(_, sOld, sNew)
	local bOk, sErr = pcall(function()
		local sNewLower = string.lower(tostring(sNew or ""))
		log("info", "BEAST", "world change " .. tostring(sOld) .. " -> " .. tostring(sNew))
		-- The park always closes, also when the new one has the same name (a reload, or another save)
		if W.sPark ~= nil then
			local sPark = W.sPark
			W.sPark = nil
			send("park-close", { world = sPark })
		end
		-- The hub stays open if the new world is the hub. Mods then get no second hub-open.
		if W.bHubOpen and sNewLower ~= HUB_WORLD then
			W.bHubOpen = false
			send("hub-close", { world = HUB_WORLD })
		end
	end)
	if not bOk then
		closeFailed("before a world change", sErr)
	end
end

-- Before the game shuts down. The worlds were normally closed already, in frame().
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

-- Where the player is: what frame() found in this game frame, or else looked up now
World.Where = function()
	local FailSafe = need("BEAST.FailSafe")
	if W.sWhere ~= nil and W.nWhereAt ~= nil and FailSafe ~= nil and W.nWhereAt == FailSafe.Frames() then
		return W.sWhere
	end
	return (placeOf(activeWorld()))
end

-- Whether a place is open, from its open event to its close event. The intro and the loading
-- screen have no events, and always count as open.
World.Open = function(sWhere)
	if sWhere == "hub" then
		return W.bHubOpen == true
	elseif sWhere == "park" then
		return W.sPark ~= nil
	end
	return true
end

-- Whether the shutdown event has been sent
World.ShutDown = function()
	return W.bShutdown == true
end

-- The park guard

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

-- Report a missing function once, in the log and in the banner on BEAST's pages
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

-- The park's heat map is about to update. Without a timer nHeatAt is nil, so ParkSafe stays
-- false.
World.HeatMapAdvanced = function()
	Gd.nAdvances = Gd.nAdvances + 1
	Gd.nHeatAt = perfNow()
	if Gd.nHeatAt == nil then
		Gd.bNoTimer = true
		tellMissing("api.time.GetPerformanceTimer")
	end
end

-- The start screen came up (bUp) or went away. Only heat-map updates after it came up count.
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

-- The first of GUARD_FUNCS without a working BEAST hook, or nil. A hook that was switched off
-- counts as missing.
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

-- bLook: for BEAST Debug. Nothing is counted or logged.
local function guard(sWhere, bLook)
	if sWhere ~= "park" or W.sPark == nil then
		return false, "no open park"
	end
	if inWorldSwitch() then
		return false, "world switch"
	end
	-- This comes before bStartScreen, which would stay true if Deactivate is missing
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

-- Whether a park tick may run in this frame: true, or false and the reason.
--
-- The park must be open, with no world change or start screen, and its heat map must have been
-- updated in the last GUARD_FRESH_MS, which shows that the park is running. Exit to Main Menu
-- leaves the park loaded, but code that read it then has crashed the game.
--
-- Always false if one of GUARD_FUNCS is missing.
World.ParkSafe = function(sWhere)
	local bOk, bSafe, sWhy = pcall(guard, sWhere)
	if not bOk then
		-- Don't use the park if the check itself fails
		bSafe, sWhy = false, "guard failed: " .. tostring(bSafe)
	end
	Gd.sLast = bSafe and "open" or sWhy
	return bSafe, sWhy
end

-- For BEAST Debug. Asks again, because the last answer is old when no tick has asked.
World.GuardText = function()
	local bOk, bSafe, sWhy = pcall(guard, W.sWhere, true)
	local sNow = not bOk and ("shut: guard failed: " .. tostring(bSafe)) or (bSafe and "open" or ("shut: " .. tostring(sWhy)))
	local nAge = msSince(Gd.nHeatAt)
	return "park guard: " .. sNow .. "; heat map " .. (nAge and string.format("%.0f ms ago", nAge)
		or (Gd.bNoTimer and "unknown: the performance timer gives nothing" or "not since the start screen or the last park"))
		.. " (" .. Gd.nAdvances .. " frames); start screen " .. (Gd.bStartScreen and "up" or "down") .. " (" .. Gd.nActivates .. " up, "
		.. Gd.nDeactivates .. " down)"
end

World.Check = function(v)
	if type(v) ~= "function" then
		return nil, "onWorld is a " .. type(v) .. ", not a function"
	end
	return { fn = v, nCalls = 0, nErrors = 0, bOff = false }
end

-- Add a listener for BEAST itself, which hears every event after the mods. One per name, because
-- the game can run a file more than once.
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
