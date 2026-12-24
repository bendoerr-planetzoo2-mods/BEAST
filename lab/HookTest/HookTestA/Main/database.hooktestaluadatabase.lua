-- HookTest: two mods that hook the same game function, GameHelpers.ModeHelper.Advance, which the
-- game calls every frame in the hub and in parks. Not for players.
--
-- HookTestA and HookTestB are the same code, and only CONFIG differs (tests/test_hooktest.lua checks
-- that). A has a before and an after hook, B an around hook. B also has the probes:
-- - At Setup, the yield check: does a yield cross pcall in the game's Lua? BEAST runs the game's
--   function inside a pcall, and game code can yield.
-- - At Shutdown, the quit trace: BEAST's log and the store's counters go to the clipboard, because
--   nothing can read the log once the game has quit.
-- - A hub page script (js/mods/hooktestb/hub.js) that uses the same store slot from the page.
--
-- Each also has a tick, onWorld and a store slot with a fraction and a 64-bit integer. Each load of
-- the player profile counts as a run. It logs whether the slot read back exactly, and the last world
-- close that the run before stored, to show whether the close at a quit reached the disk. Each
-- world close is stored before BEAST's own save at that close.
--
-- Each world event logs the hook, tick and place counts so far. A's tick keeps the CPU busy for
-- CONFIG.nSpinMs, a known cost for the profiler to find.

local global    = _G
local api       = global.api
local pcall     = global.pcall
local type      = global.type
local tostring  = global.tostring
local pairs     = global.pairs
local ipairs    = global.ipairs
local string    = global.string
local table     = global.table
local math      = global.math
local coroutine = global.coroutine

local Database = module(...)

local CONFIG = { sName = "HookTestA", sForm = "before-after", bProbes = false, nSpinMs = 0.1 }

local VERSION  = "0.2.0"
local FRACTION = 0.07               -- a 32-bit float needs %.9g
local ID       = 9007199254740993   -- 2^53 + 1: exact only as a 64-bit integer
local PLACES   = { "intro", "hub", "loading", "park" }

local S = global.HookTestState
if type(S) ~= "table" then
	S = {}
	global.HookTestState = S
end
local M = S[CONFIG.sName]
if type(M) ~= "table" then
	M = { nBefore = 0, nAfter = 0, nAround = 0, nTicks = 0, nDelta = 0, tPlaces = {}, tEvents = {}, hHandle = nil, tSlot = nil }
	S[CONFIG.sName] = M
end

local Log = nil
local function log(sLevel, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or false
	end
	if Log then
		pcall(Log.Append, sLevel, CONFIG.sName, sText)
	end
end

local function counts()
	local tPlaces = {}
	for _, s in ipairs(PLACES) do
		tPlaces[#tPlaces + 1] = s .. " " .. (M.tPlaces[s] or 0)
	end
	local sHook = CONFIG.sForm == "around" and ("around " .. M.nAround) or ("before " .. M.nBefore .. ", after " .. M.nAfter)
	return "Advance hook " .. sHook .. "; ticks " .. M.nTicks .. " (" .. table.concat(tPlaces, ", ") .. "), nDelta "
		.. string.format("%.1f", M.nDelta) .. " s"
end

-----------------------------------------------------------------------
-- The store slot
-----------------------------------------------------------------------
local function save(sWhy)
	local tStore = M.hHandle and M.hHandle.store or nil
	if tStore == nil or M.tSlot == nil then
		return
	end
	-- the slot's current value with Lua's fields over it, so fields the hub
	-- page wrote (pageWrites) survive Lua's next write
	local tNow = tStore.Get()
	local t = type(tNow) == "table" and tNow or {}
	for k, v in pairs(M.tSlot) do
		t[k] = v
	end
	t.fraction, t.id = FRACTION, ID
	local bOk, sWhyNot = tStore.Set(t)
	if not bOk then
		log("error", "store Set refused (" .. sWhy .. "): " .. tostring(sWhyNot))
	end
end

local function onReady(t)
	if type(t) ~= "table" then
		log("error", "store onReady got a " .. type(t))
		return
	end
	if t.runs == nil then
		log("info", "store: empty (the first run with this slot)")
	else
		local bFraction = t.fraction == FRACTION and math.type(t.fraction) == "float"
		local bId = t.id == ID and math.type(t.id) == "integer"
		local bOk = bFraction and bId
		log(bOk and "info" or "error", "store round trip " .. (bOk and "ok" or "FAILED") .. ": fraction " .. tostring(t.fraction)
			.. " (" .. tostring(math.type(t.fraction)) .. "), id " .. tostring(t.id) .. " (" .. tostring(math.type(t.id)) .. "); run "
			.. tostring(t.runs) .. "; the last world close it stored: " .. tostring(t.last) .. " (close " .. tostring(t.closes) .. ")"
			.. (CONFIG.bProbes and ("; page writes " .. tostring(t.pageWrites or 0)) or ""))
	end
	M.tSlot = { runs = (math.type(t.runs) == "integer" and t.runs or 0) + 1, closes = 0, last = "none yet" }
	save("load")
end

-----------------------------------------------------------------------
-- Tick, world events, the hook
-----------------------------------------------------------------------
-- the CPU kept busy for nMs on the performance timer; bounded (10,000 reads
-- is far more than 0.1 ms, and a frozen timer costs a hitch, not a stall),
-- quiet if the timer is missing, and no closure a tick, so the GC adds no
-- noise to the known cost
local function spinBody(nMs)
	local t0 = api.time.GetPerformanceTimer()
	for _ = 1, 10000 do
		if api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), t0)) >= nMs then
			return
		end
	end
end

local function spin(nMs)
	pcall(spinBody, nMs)
end

local function tick(nDelta, sWhere)
	M.nTicks = M.nTicks + 1
	M.nDelta = M.nDelta + (type(nDelta) == "number" and nDelta or 0)
	M.tPlaces[sWhere] = (M.tPlaces[sWhere] or 0) + 1
	if CONFIG.nSpinMs > 0 then
		spin(CONFIG.nSpinMs)
	end
end

local function onWorld(sEvent, tInfo)
	M.tEvents[#M.tEvents + 1] = sEvent
	log("info", "world " .. sEvent .. " (" .. tostring(tInfo.world) .. (tInfo.parkKept and ", park kept" or "")
		.. (tInfo.quitting and ", quitting" or "") .. "): " .. counts())
	if (sEvent == "hub-close" or sEvent == "park-close") and M.tSlot ~= nil then
		M.tSlot.closes = M.tSlot.closes + 1
		-- with the run, so the next load names which run's close reached the disk
		-- (a main-menu quit's close is hub-close every run)
		M.tSlot.last = sEvent .. " " .. tostring(tInfo.world) .. " (run " .. M.tSlot.runs .. ")"
		save(sEvent)
	end
end

local function hookSpec()
	local t = { module = "GameHelpers.ModeHelper", func = "Advance" }
	if CONFIG.sForm == "around" then
		t.around = function(fnNext, ...)
			M.nAround = M.nAround + 1
			return fnNext(...)
		end
	else
		t.before = function()
			M.nBefore = M.nBefore + 1
		end
		t.after = function()
			M.nAfter = M.nAfter + 1
		end
	end
	return t
end

-- does a yield cross pcall in the game's Lua? Its own coroutine, resumed
-- twice. Lua 5.1 would stop the yield at pcall ("attempt to yield across a
-- C-call boundary"), so the first resume would end the coroutine instead
local function yieldCheck()
	local co = coroutine.create(function()
		return pcall(function()
			local v = coroutine.yield("yielded inside pcall")
			return "resumed with " .. tostring(v)
		end)
	end)
	local bOk1, v1 = coroutine.resume(co)
	local bOk2, bInner, v2 = coroutine.resume(co, "x")
	local bYes = bOk1 == true and v1 == "yielded inside pcall" and bOk2 == true and bInner == true and v2 == "resumed with x"
	log(bYes and "info" or "error", "yield across pcall: " .. (bYes and "yes" or "NO") .. " (first resume " .. tostring(bOk1) .. ", "
		.. tostring(v1) .. "; second " .. tostring(bOk2) .. ", " .. tostring(bInner) .. ", " .. tostring(v2) .. "); "
		.. tostring(global._VERSION) .. ", math.type " .. (math.type ~= nil and "present" or "missing"))
end

-- the quit trace: at the game's Shutdown pack hook, after
-- OnPrepareToShutdown, BEAST's whole log and the store's counters to
-- the clipboard. Nothing can read the log once the game has quit, so this
-- is how a quit save that didn't reach the disk says why: RemovePlayer
-- first, a request never served, or a save that didn't finish
local function quitTrace()
	local bClock, nNow = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	local tLines = { CONFIG.sName .. " quit trace at " .. ((bClock and type(nNow) == "number") and string.format("%.2f", nNow) or "?") .. " s" }
	local S0 = global.BEASTState
	local St = type(S0) == "table" and S0.tStore or nil
	if type(St) == "table" then
		local nWaiting = 0
		for _, tRec in ipairs(type(S0.tMods) == "table" and S0.tMods or {}) do
			if type(tRec.tStore) == "table" and tRec.tStore.bDirty then
				nWaiting = nWaiting + 1
			end
		end
		tLines[#tLines + 1] = "store: loaded " .. tostring(St.bLoaded) .. ", loads " .. tostring(St.nLoads) .. ", SavePlayer calls "
			.. tostring(St.nSaves) .. ", save requests " .. tostring(St.nRequests) .. ", slots waiting " .. nWaiting
	end
	-- the quit's world events, and the game frames since
	local W = type(S0) == "table" and S0.tWorld or nil
	if type(W) == "table" then
		local tSent = type(W.tSent) == "table" and W.tSent or {}
		local tLast = {}
		for i = math.max(1, #tSent - 5), #tSent do
			tLast[#tLast + 1] = tostring(tSent[i])
		end
		tLines[#tLines + 1] = "world: last events " .. table.concat(tLast, ", ") .. "; frames after shutdown "
			.. tostring(W.nAfterShutdown or 0) .. "; last world " .. tostring(W.sWorld)
	end
	log("info", "quit trace taken")
	if Log then
		local tAll = Log.ReadAll()
		for _, e in ipairs(tAll) do
			tLines[#tLines + 1] = e.nSeq .. "\t" .. (e.nTime and string.format("%.2f", e.nTime) or "?") .. "\t" .. e.sLevel
				.. "\t" .. e.sSource .. "\t" .. e.sText
		end
	end
	api.input.CopyToClipboard(table.concat(tLines, "\n"))
end

-----------------------------------------------------------------------
-- Registration
-----------------------------------------------------------------------
local Entry = {
	AddBEASTMod = function(fnAdd)
		M.hHandle = fnAdd({
			name = CONFIG.sName,
			version = VERSION,
			needsBEAST = "0.1",
			-- the default budget: at 0.05 ms, a GC step inside the tick's pcall
			-- could switch it off mid-run and look like a world problem
			tick = { fn = tick, where = "any", budgetMs = 0.25 },
			onWorld = onWorld,
			store = { budget = 1000, version = 1, onReady = onReady },
			-- the probes' hub page script: the page store in game
			overlay = CONFIG.bProbes and (CONFIG.sName .. "/UI/" .. CONFIG.sName .. "UI") or nil,
			hub = CONFIG.bProbes and { scripts = { "js/mods/" .. string.lower(CONFIG.sName) .. "/hub.js" } } or nil,
		})
		log("info", "registered " .. VERSION .. ": handle " .. ((M.hHandle and M.hHandle.store) and "with a store" or "missing")
			.. ", hook form " .. CONFIG.sForm)
	end,
	AddBEASTHooks = function(fnAdd)
		fnAdd(hookSpec())
	end,
}
-- game hook names: the game calls them on every pack, without self
if CONFIG.bProbes then
	Entry.Setup = function()
		local bOk, sErr = pcall(yieldCheck)
		if not bOk then
			log("error", "the yield check failed: " .. tostring(sErr))
		end
	end
	Entry.Shutdown = function()
		pcall(quitTrace)
	end
end

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
