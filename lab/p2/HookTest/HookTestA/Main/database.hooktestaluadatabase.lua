-----------------------------------------------------------------------
--  Database.HookTestALuaDatabase and Database.HookTestBLuaDatabase:
--  HookTest, test equipment for BEAST phase 2 (plan step 4a; G1, G5, G6;
--  session S20). Not a product.
--
--  HookTestA and HookTestB are the same code; only CONFIG differs
--  (tests/test_hooktest.lua checks that):
--  - HookTestA: a before and an after hook on
--    GameHelpers.ModeHelper.Advance, which the game calls every frame in
--    the hub and in parks (S3, 2.51);
--  - HookTestB: an around hook on the same function, and at Setup the
--    yield check: does a yield cross pcall in the game's Lua? Step 1's
--    around runs the original inside a pcall, and game code can yield
--    (2.41); the offline Lua 5.3.6 says yes. It logs _VERSION too.
--  Each also has a tick (where "any"), onWorld, and a store slot holding a
--  fractional value and a 64-bit integer:
--  - at each load: whether the slot read back exactly (0.07 a float,
--    9007199254740993 an integer), the run count, and the last world
--    close the previous run stored, so S20 can see that the quit's close
--    reached the disk (spec 4.12d). A "run" is a profile load (onReady
--    runs after every LoadPlayer), not a game start: if the game reloads
--    the profile mid-session (RemovePlayer, then LoadPlayer), one start
--    counts two runs (Kitten on #26);
--  - at each world close: the close is stored with Set, with its run,
--    before BEAST's own save at that close (plan deviation 9.4 k).
--  Reports are lines in BEAST's log under the pack's name (BEAST Debug's
--  Copy): one at each world event, with the hook, tick and place counts so
--  far; nothing every frame. State lives in the global HookTestState
--  (2.46). Writes only its own store slot, tData.BEAST.<pack>.
--  Uninstall: delete Win64\ovldata\HookTestA (or B) while the game is
--  closed; the slot stays in the profile, unread (4.12j).
-----------------------------------------------------------------------
local global    = _G
local pcall     = global.pcall
local type      = global.type
local tostring  = global.tostring
local ipairs    = global.ipairs
local string    = global.string
local table     = global.table
local math      = global.math
local coroutine = global.coroutine

local Database = module(...)

local CONFIG = { sName = "HookTestA", sForm = "before-after", bYieldCheck = false }

local VERSION  = "0.1.0"
local FRACTION = 0.07               -- 2.73's example: a 32-bit float needs %.9g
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
	M.tSlot.fraction, M.tSlot.id = FRACTION, ID
	local bOk, sWhyNot = tStore.Set(M.tSlot)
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
			.. tostring(t.runs) .. "; the last world close it stored: " .. tostring(t.last) .. " (close " .. tostring(t.closes) .. ")")
	end
	M.tSlot = { runs = (math.type(t.runs) == "integer" and t.runs or 0) + 1, closes = 0, last = "none yet" }
	save("load")
end

-----------------------------------------------------------------------
-- Tick, world events, the hook
-----------------------------------------------------------------------
local function tick(nDelta, sWhere)
	M.nTicks = M.nTicks + 1
	M.nDelta = M.nDelta + (type(nDelta) == "number" and nDelta or 0)
	M.tPlaces[sWhere] = (M.tPlaces[sWhere] or 0) + 1
end

local function onWorld(sEvent, tInfo)
	M.tEvents[#M.tEvents + 1] = sEvent
	log("info", "world " .. sEvent .. " (" .. tostring(tInfo.world) .. (tInfo.parkKept and ", park kept" or "") .. "): " .. counts())
	if (sEvent == "hub-close" or sEvent == "park-close") and M.tSlot ~= nil then
		M.tSlot.closes = M.tSlot.closes + 1
		-- with the run, so the next load names which run's close reached the disk
		-- (a main-menu quit's close is hub-close every run; Kitten on #26)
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

-----------------------------------------------------------------------
-- Registration (spec 4.1; plan 5a)
-----------------------------------------------------------------------
local Entry = {
	AddBEASTMod = function(fnAdd)
		M.hHandle = fnAdd({
			name = CONFIG.sName,
			version = VERSION,
			needsBEAST = "0.1",
			tick = { fn = tick, where = "any", budgetMs = 0.05 },
			onWorld = onWorld,
			store = { budget = 1000, version = 1, onReady = onReady },
		})
		log("info", "registered " .. VERSION .. ": handle " .. ((M.hHandle and M.hHandle.store) and "with a store" or "missing")
			.. ", hook form " .. CONFIG.sForm)
	end,
	AddBEASTHooks = function(fnAdd)
		fnAdd(hookSpec())
	end,
}
-- a game hook name (2.28): the game calls it on every pack, without self (2.41)
if CONFIG.bYieldCheck then
	Entry.Setup = function()
		local bOk, sErr = pcall(yieldCheck)
		if not bOk then
			log("error", "the yield check failed: " .. tostring(sErr))
		end
	end
end

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
