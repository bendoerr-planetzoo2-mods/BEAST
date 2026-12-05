-----------------------------------------------------------------------
--  BEAST.Store: a save slot per mod in the player profile (spec 4.12;
--  phase 2 plan step 4, 3.12, 3.13, G6).
--
--  A mod registers, in AddBEASTMod,
--    store = { budget = 4000, version = 1,
--              migrate = function(t, nFrom, nTo) return t end,
--              onReady = function(t) end }
--  and reaches its slot only through the handle fnAdd returns:
--  handle.store.Get(), .Set(t), .Ready(). There is no lookup by name, so
--  one mod can't open another's slot (3.13).
--  - Get() gives a fresh copy of the slot's table ({} when empty), read
--    from the slot's text, so it is what a restart would give; or nil and
--    why ("not loaded"). Call it once and keep the table, not every frame.
--  - Set(t) stores a copy of t at once, in one call (4.12c): true, or nil
--    and why (not loaded, over budget, a value that can't be stored). A
--    refusal is logged (the first REFUSALS_LOGGED a mod, then counted).
--  - Ready() is true once the slot has loaded.
--  - budget: the slot's most characters of text (4.12b), DEFAULT_BUDGET
--    when absent, at most MAX_BUDGET. version: the data's version, a whole
--    number from 1 (4.12f). migrate(t, nFrom, nTo) returns the table for a
--    slot stored by an older version. onReady(t) runs after each load.
--
--  Where: tData.BEAST.<mod> in the player profile (4.12a), which the game
--  saves and loads whole (2.29). A slot is text (BEAST.StoreText) in a
--  record of strings only, the shape X11 proved (S5): { v = the data
--  version, sum = the checksum, n = the text's length, N = the number of
--  parts, P1 .. PN = parts of at most PART characters } (profile strings
--  carry a 2-byte length). Plan deviation 9.4.
--  Set-aside copies (3.12): tData.BEAST._aside.<mod> = { first = copy,
--  newest = copy }, each copy { why, beast = BEAST's version, record =
--  the slot's record unchanged }. The first is never replaced; a later bad
--  slot replaces the newest. After a migration, the record from before it
--  is kept once as _aside.<mod>.premigrate { from, beast, record }, replaced
--  by the next migration. Other keys under tData.BEAST are left alone.
--  Past TOTAL_WARN characters under tData.BEAST in all, a warning (once).
--  Each save also writes BEAST's own tData.BEAST._last { load, saves,
--  after, beast }: whether a save ran after the quit's world events.
--  Mods off (a fail-safe stage, 4.18): slots still load and are checked (a
--  bad one is still set aside), but no migrate or onReady runs (an older
--  slot stays in place, unread, never saved over) and Sets are refused.
--
--  Load: BEAST's LoadPlayer pack hook (2.28, 4.11a), after Setup (S2). The
--  data comes from the loader, which the game's own LoadPlayer also puts
--  in tPlayer.tData, in an order the game doesn't promise
--  (database.mainplayer.lua). Per mod: the record's parts, length and
--  checksum, then the text read, then its version (migrate from an older
--  one), then onReady. A slot that fails any of these is set aside
--  unchanged, reported, and the mod starts empty (4.12c). Before the load,
--  Get gives nil, "not loaded" and Set is refused: BEAST never writes a slot
--  it hasn't loaded.
--
--  Save (4.12d): a Set changes the slot in memory only. BEAST asks for a
--  profile save (api.save.RequestSaveMainPlayer, 2.30) once changes have
--  stopped for QUIET s, at most MAX_WAIT s after the first unsaved one,
--  and at once at every world close (BEAST.World, after the mods' own
--  close handlers, so their last changes go too). The game merges requests
--  only while a save runs (2.65), so this keeps a busy mod from saving the
--  profile every frame. The SavePlayer pack hook copies the changed slots
--  into tData.BEAST; the game's saver gets that same table
--  (database.mainplayer.lua), so the order of the packs' hooks doesn't
--  matter. At the quit, a save asked for inside OnPrepareToShutdown is
--  lost (S20 Q5, 2.83); the game's own quit save, where there is one, runs
--  earlier (from a park, S8; from the main menu with no park there was
--  none). So BEAST.World closes the open worlds earlier, when the world
--  goes to none (0.9-2.8 s before OnPrepareToShutdown), and at those closes
--  (tInfo.quitting) the save is asked for and driven at once: the game's
--  scheduler step (api.save.ScheduledSaveAdvance), then every frame while
--  changes wait (plan deviation 9.7). Whether it lands before the exit is
--  S20's rerun (runbook 8). Every change made before a game save is in it
--  (SavePlayer copies it in). Nothing more is asked for at shutdown.
--
--  RemovePlayer (the game loading the profile again, or the exit): changes
--  still waiting are copied in and a save is asked for, logged; then the
--  slots are dropped until the next LoadPlayer, which loads them again and
--  runs onReady again.
--
--  The page store (D3; js/beast/storecore.js): a mod with page scripts
--  reaches the same slot on its pages. BEAST.Swap attaches each view
--  (AttachView), which gets { mod, ready, text } for each of its mods'
--  slots, and again whenever the slot loads, is dropped, or Lua code
--  changes it (at most once a frame, from the frame hook). A page's write
--  comes as BEAST_StoreSet "mod\tid\ttext" (PageSet): read with
--  BEAST.StoreText, then Set like Lua's, and answered to that view with
--  { mod, id, ok, why, ready, text }, Lua's value after the write. Views
--  are held only weakly (4.18).
--  State: BEASTState.tStore, and each mod record's tStore (2.46).
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local tonumber = global.tonumber
local pairs    = global.pairs
local ipairs   = global.ipairs
local rawequal = global.rawequal
local setmetatable = global.setmetatable
local string   = global.string
local table    = global.table
local math     = global.math

local Store = module(...)

local PART            = 4000     -- characters a part (X11; profile strings carry a 2-byte length)
local MAX_PARTS       = 1000     -- a record claiming more is bad
local DEFAULT_BUDGET  = 4000     -- a slot's characters when the mod declares none
local MAX_BUDGET      = 262144   -- one mod's most; X11 read back 1 MB in all (S5)
local QUIET           = 4        -- s without a change before a save is asked for (4.12d)
local MAX_WAIT        = 30       -- s after the first unsaved change, at most
local RETRY           = 30       -- s: ask again when a save asked for hasn't come
local REFUSALS_LOGGED = 3        -- a mod's refused Sets that are logged; later ones are counted
local TOTAL_WARN      = 1048576  -- characters under tData.BEAST in all: X11 read back 1 MB (S5); past it, a warning
local FIELDS          = { budget = true, version = true, migrate = true, onReady = true }
local ASIDE           = "_aside"
local LAST            = "_last"    -- BEAST's record of its last save (writeLast)

Store.PART = PART
Store.DEFAULT_BUDGET = DEFAULT_BUDGET
Store.MAX_BUDGET = MAX_BUDGET
Store.QUIET = QUIET
Store.MAX_WAIT = MAX_WAIT
Store.RETRY = RETRY
Store.ASIDE = ASIDE
Store.TOTAL_WARN = TOTAL_WARN

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tStore) ~= "table" then
	S.tStore = { bLoaded = false, tPlayer = nil, tData = nil, nLoads = 0, nSaves = 0, nCopied = 0, nRequests = 0,
		nFirstUnsaved = nil, nLastChange = nil, nAskedAt = nil, nFrames = 0, bNoClockLogged = false,
		bFailedLogged = false, bOtherTableLogged = false }
end
local St = S.tStore
-- the page store's views (view -> "hub" or "park"), held weakly (4.18)
if type(St.tViews) ~= "table" then
	St.tViews = setmetatable({}, { __mode = "k" })
	St.bPushDue, St.nPushes, St.nPageSets = false, 0, 0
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

-- BEAST's modules, looked up once: BEAST's require wrapper re-checks every
-- hooked module after each call, so no require every frame (Kitten on #22);
-- a failed lookup is kept too (Kitten on #23)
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
	log("error", "BEAST", "the store can't load " .. sName .. ": " .. tostring(tLoaded))
	return nil
end

local function whole(v)
	return type(v) == "number" and v == math.floor(v) and v or nil
end

-- the game's clock; without one, frames at 60 a second (logged once)
local function now()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	if bOk and type(n) == "number" then
		return n
	end
	if not St.bNoClockLogged then
		St.bNoClockLogged = true
		log("warn", "BEAST", "the clock gave no time: store saves are paced by frames, 60 to a second")
	end
	return St.nFrames / 60
end

local function storeMods()
	local Core = need("BEAST.Core")
	local tOut = {}
	for _, tRec in ipairs(Core and Core.Mods() or {}) do
		if tRec.tStore ~= nil then
			tOut[#tOut + 1] = tRec
		end
	end
	return tOut
end

-- mods off (a fail-safe stage, 4.18; stages a and b are decided at Setup,
-- before LoadPlayer): the store runs no mod code (migrate, onReady) and
-- takes no mod writes, as hooks, ticks, world events and pages don't
-- (Kitten on #27)
local function modsOff()
	local FailSafe = need("BEAST.FailSafe")
	return FailSafe ~= nil and FailSafe.ModsOff() == true
end

-- why this mod's store code mustn't run now, or nil: mods are off, or the
-- mod was skipped after fnAdd gave it its handle (an overlay that failed;
-- 3.13: a skipped mod gets nothing; Old Man on #27)
local function noModCode(tRec)
	if tRec.sStatus == "skipped" then
		return "the mod was skipped"
	elseif modsOff() then
		return "mods are off"
	end
	return nil
end

-- tData.BEAST, made when bMake and missing; nil when it isn't a table
local function area(bMake)
	local tData = St.tData
	if type(tData) ~= "table" then
		return nil
	end
	local tArea = tData.BEAST
	if tArea == nil and bMake then
		tArea = {}
		tData.BEAST = tArea
	end
	return type(tArea) == "table" and tArea or nil
end

-----------------------------------------------------------------------
-- The page store's pushes
-----------------------------------------------------------------------

-- the mod has scripts on this page. With mods off, a page that loaded
-- before the stage keeps getting its slot's pushes (reading changes
-- nothing), but its writes are refused by Set (Old Man on #27)
local function onPage(tRec, sWhere)
	local tSpec = (sWhere == "hub" and tRec.tHub) or (sWhere == "park" and tRec.tPark) or nil
	return tSpec ~= nil and tRec.sStatus == "ready" and type(tSpec.tScripts) == "table" and #tSpec.tScripts > 0
end

-- the slot as the page gets it; with an answer to its write when nId
local function pushTo(oView, tRec, nId, bOk, sWhy)
	local t = tRec.tStore
	local tMsg = { mod = tRec.sName, ready = St.bLoaded and t.bReady and not tRec.bDropped, text = t.sText or "{}" }
	if nId ~= nil then
		tMsg.id, tMsg.ok, tMsg.why = nId, bOk == true, sWhy or ""
	end
	St.nPushes = St.nPushes + 1
	pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_Store", tMsg)
end

local function pushDue(tRec)
	tRec.tStore.bPushDue = true
	St.bPushDue = true
end

-- every slot due, to every view with the mod's page (the frame hook)
local function pushAll()
	St.bPushDue = false
	if St.bStopped then
		return
	end
	local Core = need("BEAST.Core")
	for _, tRec in ipairs(Core and Core.Mods() or {}) do
		if tRec.tStore ~= nil and tRec.tStore.bPushDue then
			tRec.tStore.bPushDue = false
			for oView, sWhere in pairs(St.tViews) do
				if onPage(tRec, sWhere) then
					pushTo(oView, tRec)
				end
			end
		end
	end
end

-----------------------------------------------------------------------
-- Saving
-----------------------------------------------------------------------
local function changed()
	local nNow = now()
	St.nFirstUnsaved = St.nFirstUnsaved or nNow
	St.nLastChange = nNow
end

-- no save may be started any more: the store has stopped, or the quit's
-- OnPrepareToShutdown has begun (BEAST.World marks it before anything there
-- can throw; Kitten on #29)
local function driveStopped()
	if St.bStopped then
		return true
	end
	local World = need("BEAST.World")
	return World ~= nil and World.ShutdownStarted()
end

local function waiting()
	local n = 0
	for _, tRec in ipairs(storeMods()) do
		if tRec.tStore.bDirty then
			n = n + 1
		end
	end
	return n
end

-- bDrive (the quit's closes): the game's own scheduler step is called at
-- once, so the save starts in this frame rather than whenever the engine
-- next runs it: api.save.ScheduledSaveAdvance starts a wanted save when
-- none is running and saving isn't suspended (api.gamesave.lua
-- _TryFulfilSaveRequests), and SavePlayer runs as it starts (S8). Logged
-- with whether a save started (SavePlayer ran; not yet that it's on disk).
-- Never once the quit's OnPrepareToShutdown has begun: a save started in
-- the exit window could be cut mid-write, and whether the profile write is
-- atomic isn't known (Kitten on #29)
local function requestSave(sWhy, bDrive)
	St.nFirstUnsaved, St.nLastChange = nil, nil
	St.nAskedAt = now()
	St.nRequests = St.nRequests + 1
	local bOk, sErr = pcall(function() api.save.RequestSaveMainPlayer() end)
	if bOk then
		log("info", "BEAST", "store: a profile save asked for (" .. sWhy .. ")")
	else
		log("error", "BEAST", "store: RequestSaveMainPlayer failed (" .. sWhy .. "): " .. tostring(sErr))
		return
	end
	if bDrive and not driveStopped() then
		-- and every frame after while changes wait (Store.Frame): a second
		-- close's change waits for the save the first one started
		St.bQuitDrive = true
		local nBefore = St.nSaves
		local bDriven, sDriveErr = pcall(function() api.save.ScheduledSaveAdvance() end)
		St.nDriven = (St.nDriven or 0) + 1
		if bDriven then
			log("info", "BEAST", "store: the save driven at once (" .. sWhy .. "): "
				.. (St.nSaves > nBefore and "a save started (SavePlayer ran)"
					or "no save started yet (a save already running, or saving suspended)"))
		else
			log("error", "BEAST", "store: ScheduledSaveAdvance failed (" .. sWhy .. "): " .. tostring(sDriveErr))
		end
	end
end

local function record(t)
	local sText = t.sText
	local tRecord = { v = string.format("%d", t.nVersion), sum = t.sSum, n = string.format("%d", #sText) }
	local nParts = 0
	for i = 1, #sText, PART do
		nParts = nParts + 1
		tRecord["P" .. nParts] = string.sub(sText, i, i + PART - 1)
	end
	tRecord.N = string.format("%d", nParts)
	return tRecord
end

-- the changed slots into tData.BEAST; how many
local function copyIn()
	local nCopied = 0
	for _, tRec in ipairs(storeMods()) do
		local t = tRec.tStore
		if t.bDirty and t.sText ~= nil then
			local tArea = area(true)
			if tArea == nil then
				return nCopied
			end
			tArea[tRec.sName] = record(t)
			t.bDirty = false
			nCopied = nCopied + 1
		end
	end
	St.nCopied = St.nCopied + nCopied
	return nCopied
end

-----------------------------------------------------------------------
-- Loading
-----------------------------------------------------------------------

-- the record's text, or nil and why
local function readRecord(tRecord)
	if type(tRecord) ~= "table" then
		return nil, "the slot is a " .. type(tRecord) .. ", not BEAST's record"
	end
	local nVersion = whole(tonumber(tRecord.v))
	local nLen = whole(tonumber(tRecord.n))
	local nParts = whole(tonumber(tRecord.N))
	if nVersion == nil or nLen == nil or nParts == nil or type(tRecord.sum) ~= "string" then
		return nil, "the record's v, n, N or sum is missing or not a whole number"
	end
	if nParts < 0 or nParts > MAX_PARTS then
		return nil, "the record claims " .. nParts .. " parts"
	end
	local tParts = {}
	for i = 1, nParts do
		local s = tRecord["P" .. i]
		if type(s) ~= "string" then
			return nil, "part " .. i .. " of " .. nParts .. " is a " .. type(s)
		end
		tParts[i] = s
	end
	local sText = table.concat(tParts)
	if #sText ~= nLen then
		return nil, "the text is " .. #sText .. " characters; the record says " .. nLen
	end
	local Text = need("BEAST.StoreText")
	if Text == nil then
		return nil, "BEAST's store text module didn't load"
	end
	local sSum = Text.Checksum(sText)
	if sSum ~= tRecord.sum then
		return nil, "its checksum is " .. sSum .. "; the record says " .. tostring(tRecord.sum)
	end
	return sText, nil, nVersion
end

local function recordSize(v)
	local n = 0
	if type(v) == "table" then
		for _, x in pairs(v) do
			n = n + recordSize(x)
		end
	elseif type(v) == "string" then
		n = #v
	end
	return n
end

-- every character under tData.BEAST, set-aside copies included; a warning
-- once past TOTAL_WARN, the most X11 proved (Kitten on #24)
local function checkTotal(sWhen)
	local n = recordSize(area(false))
	St.nTotal = n
	if n > TOTAL_WARN then
		if not St.bTotalWarned then
			St.bTotalWarned = true
			log("warn", "BEAST", "store: " .. n .. " characters under tData.BEAST (" .. sWhen .. "), past the "
				.. TOTAL_WARN .. " X11 proved (S5); BEAST Debug shows each slot's size")
		end
	else
		St.bTotalWarned = false
	end
end

local function beastVersion()
	local Core = need("BEAST.Core")
	return Core and Core.VERSION or "?"
end

-- the mod's table under tData.BEAST._aside, made when missing; nil when
-- _aside or the mod's entry there isn't BEAST's (a table)
local function asideOf(tRec)
	local tArea = area(true)
	local tAside = tArea and tArea[ASIDE]
	if tArea ~= nil and tAside == nil then
		tAside = {}
		tArea[ASIDE] = tAside
	end
	local tMine = type(tAside) == "table" and tAside[tRec.sName] or nil
	if type(tAside) == "table" and tMine == nil then
		tMine = {}
		tAside[tRec.sName] = tMine
	end
	return type(tMine) == "table" and tMine or nil
end

-- the record as it was before a migration, kept once and replaced by the
-- next migration: a way back from a migrate that returns wrong data
-- (Kitten on #24). Copy BEAST data shows it
local function keepPremigrate(tRec, tRecord, nFrom)
	local tMine = asideOf(tRec)
	if tMine == nil then
		log("warn", tRec.sName, "store: the record from before the migration can't be kept (tData.BEAST._aside isn't BEAST's)")
		return
	end
	tMine.premigrate = { from = string.format("%d", nFrom), beast = beastVersion(), record = tRecord }
end

-- the slot moved, unchanged, to tData.BEAST._aside.<mod>; false when it
-- can't be (then it stays where it is, and is never written over: the
-- mod's Sets are refused)
local function setAside(tRec, tRecord, sWhy)
	local tArea = area(true)
	local tMine = asideOf(tRec)
	if tMine == nil then
		log("error", tRec.sName, "store: the slot is bad (" .. sWhy .. ") and can't be set aside ("
			.. "tData.BEAST._aside isn't BEAST's): it stays as it is, and this mod's Sets are refused")
		return false
	end
	local tCopy = { why = sWhy, beast = beastVersion(), record = tRecord }
	local sWhich = "first"
	if tMine.first == nil then
		tMine.first = tCopy
	else
		sWhich = "newest"
		tMine.newest = tCopy
	end
	tArea[tRec.sName] = nil
	log("error", tRec.sName, "store: slot set aside as the " .. sWhich .. " copy, " .. recordSize(tRecord)
		.. " characters, unchanged: " .. sWhy .. ". The mod starts empty; BEAST Debug's Copy BEAST data copies it")
	-- the move reaches the disk with the next save
	changed()
	return true
end

-- BEAST's _last record as one line
local function lastText(t)
	return "start " .. tostring(t.start or "?") .. ", load " .. tostring(t.load) .. ", SavePlayer call " .. tostring(t.saves)
		.. " that start, after the world event " .. tostring(t.after) .. " (BEAST " .. tostring(t.beast) .. ")"
end

-- the _last record the last save before this load wrote, kept before any
-- save here can replace it (the first ordinary save comes a few seconds
-- after the load) and logged once: how the previous run's quit save went
-- (Old Man on #27). The start count goes on from it, once a game start
local function keepPrevLast()
	local tArea = area(false)
	local tLast = tArea and tArea[LAST] or nil
	St.tPrevLast = nil
	if type(tLast) == "table" then
		St.tPrevLast = { start = tostring(tLast.start or "?"), load = tostring(tLast.load), saves = tostring(tLast.saves),
			after = tostring(tLast.after), beast = tostring(tLast.beast) }
	end
	if St.nStart == nil then
		St.nStart = ((St.tPrevLast and whole(tonumber(St.tPrevLast.start))) or 0) + 1
	end
	log("info", "BEAST", "store: the last save before this load: " .. (St.tPrevLast and lastText(St.tPrevLast) or "none recorded")
		.. "; this is start " .. St.nStart)
end

local function loadSlot(tRec)
	local t = tRec.tStore
	t.sText, t.sSum, t.bDirty, t.bReady, t.bNoSave = nil, nil, false, false, false
	local Text = need("BEAST.StoreText")
	local tArea = area(false)
	local tRecord = tArea and tArea[tRec.sName] or nil
	if tRecord == nil then
		t.bReady, t.sState = true, "empty"
		return
	end
	local sText, sWhy, nFrom = readRecord(tRecord)
	local tValue = nil
	if sText ~= nil then
		tValue, sWhy = Text.Parse(sText)
		if tValue == nil then
			sWhy = "its text doesn't read: " .. tostring(sWhy)
		end
	end
	local bMigrated = false
	if tValue ~= nil and nFrom ~= t.nVersion then
		if nFrom > t.nVersion then
			sWhy = "its data version " .. nFrom .. " is newer than the mod's " .. t.nVersion
		elseif t.fnMigrate == nil then
			sWhy = "its data version " .. nFrom .. " is older than the mod's " .. t.nVersion .. ", and the mod has no migrate"
		elseif noModCode(tRec) then
			-- a migration is mod code: the slot stays in place, unread, never
			-- saved over; the next load with the mod running migrates it
			t.bNoSave, t.bReady = true, true
			t.sState = "not migrated: " .. noModCode(tRec) .. " (data version " .. nFrom .. ", the mod's " .. t.nVersion .. ")"
			return
		else
			local bOk, tNew = pcall(t.fnMigrate, tValue, nFrom, t.nVersion)
			local sNew, sWhyNew = nil, nil
			if not bOk then
				sWhy = "its migration from version " .. nFrom .. " threw: " .. tostring(tNew)
			elseif type(tNew) ~= "table" then
				sWhy = "its migration from version " .. nFrom .. " returned a " .. type(tNew) .. ", not a table"
			else
				sNew, sWhyNew = Text.Serialise(tNew)
				if sNew == nil then
					sWhy = "its migrated data can't be stored: " .. sWhyNew
				elseif #sNew > t.nBudget then
					sWhy = "its migrated data is " .. #sNew .. " characters, over the budget of " .. t.nBudget
				else
					sText, bMigrated = sNew, true
				end
			end
		end
	end
	if sWhy ~= nil then
		if setAside(tRec, tRecord, sWhy) then
			t.sState = "set aside: " .. sWhy
		else
			t.bNoSave, t.sState = true, "bad, left in place (not saved over): " .. sWhy
		end
		t.bReady = true
		return
	end
	t.sText, t.sSum = sText, Text.Checksum(sText)
	t.bReady = true
	if bMigrated then
		keepPremigrate(tRec, tRecord, nFrom)
		t.bDirty, t.sState = true, "migrated from version " .. nFrom
		changed()
		log("info", tRec.sName, "store: slot migrated from data version " .. nFrom .. " to " .. t.nVersion)
	else
		t.sState = "loaded"
	end
end

local function get(tRec)
	local t = tRec.tStore
	if tRec.bDropped then
		return nil, "the mod was skipped"
	end
	if not St.bLoaded or not t.bReady then
		return nil, "not loaded"
	end
	if t.sText == nil then
		return {}
	end
	local Text = need("BEAST.StoreText")
	local tValue, sWhy = Text.Parse(t.sText)
	if tValue == nil then
		log("error", tRec.sName, "store: BEAST's own text doesn't read back: " .. tostring(sWhy))
		return nil, "unreadable: " .. tostring(sWhy)
	end
	return tValue
end

local function readyNow(tRec)
	local t = tRec.tStore
	if t.fnOnReady == nil or noModCode(tRec) then
		return
	end
	local tValue = get(tRec)
	local bOk, sErr = pcall(t.fnOnReady, tValue)
	if not bOk then
		t.nReadyErrors = t.nReadyErrors + 1
		log("error", tRec.sName, "store onReady failed: " .. tostring(sErr))
	end
end

-----------------------------------------------------------------------
-- The handle's functions
-----------------------------------------------------------------------
local function refuse(tRec, sWhy)
	local t = tRec.tStore
	t.nRefused = t.nRefused + 1
	t.sLastRefusal = sWhy
	if t.nRefused <= REFUSALS_LOGGED then
		log("warn", tRec.sName, "store Set refused: " .. sWhy
			.. (t.nRefused == REFUSALS_LOGGED and " (later refusals are counted in BEAST Debug, not logged)" or ""))
	end
	return nil, sWhy
end

local function set(tRec, tValue)
	local t = tRec.tStore
	if tRec.bDropped then
		return refuse(tRec, "the mod was skipped")
	end
	if not St.bLoaded or not t.bReady then
		return refuse(tRec, "not loaded")
	end
	if tRec.sStatus == "skipped" then
		return refuse(tRec, "the mod was skipped (see BEAST Debug's Mods view)")
	end
	if modsOff() then
		return refuse(tRec, "mods are off (BEAST's fail-safe, 4.18)")
	end
	-- the bad record stays in place and is never written over, so a change
	-- could never be saved: refused, not taken in memory only (Kitten on #24)
	if t.bNoSave then
		return refuse(tRec, "the slot's bad record couldn't be set aside, so nothing is saved over it (see BEAST Debug)")
	end
	if type(tValue) ~= "table" then
		return refuse(tRec, "Set takes a table, not a " .. type(tValue))
	end
	local Text = need("BEAST.StoreText")
	local sText, sWhy = Text.Serialise(tValue)
	if sText == nil then
		return refuse(tRec, sWhy)
	end
	if #sText > t.nBudget then
		return refuse(tRec, "over budget: " .. #sText .. " characters, the budget is " .. t.nBudget)
	end
	t.nSets = t.nSets + 1
	if sText == t.sText then
		return true
	end
	t.sText, t.sSum = sText, Text.Checksum(sText)
	t.bDirty = true
	changed()
	pushDue(tRec)
	return true
end

-- a mod's handle.store: Get, Set and Ready, called with . or :. Never
-- raises into the mod's code
Store.Handle = function(tRec)
	local tHandle = {}
	local function guarded(fn, ...)
		local bOk, a, b = pcall(fn, ...)
		if bOk then
			return a, b
		end
		log("error", tRec.sName, "store: BEAST failed: " .. tostring(a))
		return nil, "BEAST failed: " .. tostring(a)
	end
	tHandle.Get = function()
		return guarded(get, tRec)
	end
	tHandle.Set = function(a, b)
		if rawequal(a, tHandle) then
			a = b
		end
		return guarded(set, tRec, a)
	end
	tHandle.Ready = function()
		return St.bLoaded and tRec.tStore.bReady and not tRec.bDropped
	end
	return tHandle
end

-----------------------------------------------------------------------
-- Registration (called by BEAST.Core's checkMod)
-----------------------------------------------------------------------
Store.Check = function(v)
	if type(v) ~= "table" then
		return nil, "store is a " .. type(v) .. ", not a table"
	end
	for k in pairs(v) do
		if not FIELDS[k] then
			return nil, "store has a field BEAST doesn't know: " .. tostring(k)
		end
	end
	local nBudget = v.budget
	if nBudget == nil then
		nBudget = DEFAULT_BUDGET
	end
	nBudget = whole(nBudget)
	if nBudget == nil or nBudget < 1 or nBudget > MAX_BUDGET then
		return nil, "store's budget must be a whole number of characters from 1 to " .. MAX_BUDGET
	end
	local nVersion = v.version
	if nVersion == nil then
		nVersion = 1
	end
	nVersion = whole(nVersion)
	if nVersion == nil or nVersion < 1 then
		return nil, "store's version must be a whole number from 1"
	end
	if v.migrate ~= nil and type(v.migrate) ~= "function" then
		return nil, "store's migrate is a " .. type(v.migrate) .. ", not a function"
	end
	if v.onReady ~= nil and type(v.onReady) ~= "function" then
		return nil, "store's onReady is a " .. type(v.onReady) .. ", not a function"
	end
	return { nBudget = math.floor(nBudget), nVersion = math.floor(nVersion), fnMigrate = v.migrate, fnOnReady = v.onReady,
		sText = nil, sSum = nil, bDirty = false, bReady = false, bNoSave = false, sState = "not loaded",
		nSets = 0, nRefused = 0, sLastRefusal = nil, nReadyErrors = 0 }
end

-- a mod registered after the profile loaded (not seen: Setup comes first, S2)
Store.Added = function(tRec)
	if St.bLoaded and tRec.tStore ~= nil then
		loadSlot(tRec)
		readyNow(tRec)
	end
end

-----------------------------------------------------------------------
-- From the game (BEAST's pack hooks and frame hook; BEAST.Core)
-----------------------------------------------------------------------
Store.LoadPlayer = function(tPlayer, loader)
	if St.bLoaded then
		log("warn", "BEAST", "store: LoadPlayer " .. (rawequal(tPlayer, St.tPlayer) and "again for the loaded player" or "for a second player")
			.. " without RemovePlayer; the loaded slots are kept")
		return
	end
	local tData = nil
	local bOk, v = pcall(function() return loader.Data end)
	if bOk and type(v) == "table" then
		tData = v
	elseif type(tPlayer) == "table" and type(tPlayer.tData) == "table" then
		tData = tPlayer.tData
	end
	if tData == nil then
		log("error", "BEAST", "store: LoadPlayer gave no profile data; the stores stay unloaded")
		return
	end
	if tData.BEAST ~= nil and type(tData.BEAST) ~= "table" then
		log("error", "BEAST", "store: tData.BEAST in the profile is a " .. type(tData.BEAST) .. ", not BEAST's; left alone, and the stores stay unloaded")
		return
	end
	St.tPlayer, St.tData = tPlayer, tData
	St.bLoaded = true
	St.nLoads = St.nLoads + 1
	keepPrevLast()
	St.nFirstUnsaved, St.nLastChange, St.nAskedAt = nil, nil, nil
	local tMods = storeMods()
	local nChars, nAside = 0, 0
	for _, tRec in ipairs(tMods) do
		loadSlot(tRec)
		pushDue(tRec)
		nChars = nChars + (tRec.tStore.sText and #tRec.tStore.sText or 0)
		if string.find(tRec.tStore.sState, "^set aside") then
			nAside = nAside + 1
		end
	end
	log("info", "BEAST", "store: profile loaded (load " .. St.nLoads .. "): " .. #tMods .. " slots, " .. nChars .. " characters"
		.. (nAside > 0 and (", " .. nAside .. " set aside") or ""))
	checkTotal("at load")
	if modsOff() then
		log("warn", "BEAST", "store: mods are off (4.18): slots loaded and checked, but no migrate or onReady runs, and Sets are refused")
	end
	for _, tRec in ipairs(tMods) do
		readyNow(tRec)
	end
end

-- BEAST's own record of each save, tData.BEAST._last { start, load, saves,
-- after, beast }: the game start (counted on from the record), the load
-- count and SavePlayer calls of that start, and the last world event BEAST
-- had sent. Whether a save ran after the quit's world events (after =
-- "shutdown") tells a lost quit save's two causes apart (Kitten on #27)
local function writeLast()
	local tArea = area(true)
	if tArea == nil then
		return
	end
	local World = need("BEAST.World")
	local tSent = World and World.State().tSent or {}
	tArea[LAST] = { start = string.format("%d", St.nStart or 0), load = string.format("%d", St.nLoads),
		saves = string.format("%d", St.nSaves), after = tostring(tSent[#tSent] or "none"), beast = beastVersion() }
end

Store.SavePlayer = function(tPlayer, saver)
	St.nSaves = St.nSaves + 1
	if not St.bLoaded or not rawequal(tPlayer, St.tPlayer) then
		return
	end
	-- the table the game's saver gets (database.mainplayer.lua SavePlayer)
	local tData = type(tPlayer) == "table" and tPlayer.tData or nil
	if type(tData) == "table" and not rawequal(tData, St.tData) then
		if not St.bOtherTableLogged then
			St.bOtherTableLogged = true
			log("warn", "BEAST", "store: the player's tData isn't the table LoadPlayer gave; BEAST saves into the player's")
		end
		St.tData = tData
	end
	if copyIn() > 0 then
		checkTotal("at a save")
	end
	-- only where a mod uses the store: BEAST alone adds nothing to the profile
	if #storeMods() > 0 then
		writeLast()
	end
	-- everything waiting is in this save, set-aside moves included
	St.nFirstUnsaved, St.nLastChange, St.nAskedAt = nil, nil, nil
end

Store.RemovePlayer = function(tPlayer)
	if not St.bLoaded or not rawequal(tPlayer, St.tPlayer) then
		return
	end
	local nWaiting = copyIn()
	if nWaiting > 0 then
		log("warn", "BEAST", "store: RemovePlayer with " .. nWaiting .. " slots changed since the last save: copied in, and a save asked for")
		requestSave("RemovePlayer")
	end
	St.bLoaded, St.tPlayer, St.tData = false, nil, nil
	St.nFirstUnsaved, St.nLastChange, St.nAskedAt = nil, nil, nil
	for _, tRec in ipairs(storeMods()) do
		local t = tRec.tStore
		t.sText, t.sSum, t.bDirty, t.bReady, t.bNoSave = nil, nil, false, false, false
		t.sState = "not loaded (RemovePlayer)"
		pushDue(tRec)
	end
	log("info", "BEAST", "store: player removed; slots dropped until the next LoadPlayer")
end

-- every game frame (BEAST's before-hook on GameScript.OnAdvance): the paced save
local function frame()
	St.nFrames = St.nFrames + 1
	if St.bPushDue then
		pushAll()
	end
	if not St.bLoaded then
		return
	end
	-- the quit: the game's scheduler step every frame while changes wait, so
	-- the next save starts as soon as the last ends (requestSave's bDrive)
	if St.bQuitDrive and not driveStopped() then
		if waiting() > 0 then
			pcall(function() api.save.ScheduledSaveAdvance() end)
			St.nDriven = (St.nDriven or 0) + 1
		else
			St.bQuitDrive = false
		end
	end
	if St.nFirstUnsaved ~= nil then
		local nNow = now()
		if nNow - St.nLastChange >= QUIET then
			requestSave("changes stopped for " .. QUIET .. " s")
		elseif nNow - St.nFirstUnsaved >= MAX_WAIT then
			requestSave("changes for " .. MAX_WAIT .. " s")
		end
	elseif St.nAskedAt ~= nil and now() - St.nAskedAt >= RETRY and waiting() > 0 then
		requestSave("no profile save came " .. RETRY .. " s after the last ask")
	end
end

Store.Frame = function()
	local bOk, sErr = pcall(frame)
	if not bOk and not St.bFailedLogged then
		St.bFailedLogged = true
		log("error", "BEAST", "the store's save check failed (logged once): " .. tostring(sErr))
	end
end

-----------------------------------------------------------------------
-- The page store (BEAST.Swap)
-----------------------------------------------------------------------

-- a page view BEAST serves: its mods' slots now, and later pushes
Store.AttachView = function(oView, sWhere)
	if St.bStopped then
		return
	end
	local bOk, sErr = pcall(function()
		St.tViews[oView] = sWhere
		for _, tRec in ipairs(storeMods()) do
			if onPage(tRec, sWhere) then
				pushTo(oView, tRec)
			end
		end
	end)
	if not bOk then
		log("error", "BEAST", "store: attaching the " .. tostring(sWhere) .. " page failed: " .. tostring(sErr))
	end
end

local function pageSet(oView, v)
	St.nPageSets = St.nPageSets + 1
	local sName, sId, sText = nil, nil, nil
	if type(v) == "string" then
		sName, sId, sText = string.match(v, "^([^\t]*)\t(%d+)\t(.*)$")
	end
	if sName == nil then
		log("warn", "BEAST", "store: a page write that isn't one: " .. string.sub(tostring(v), 1, 80))
		return
	end
	local nId = tonumber(sId)
	local Core = need("BEAST.Core")
	local tRec = Core and Core.Mod(sName) or nil
	local sWhyNot = nil
	if tRec == nil or tRec.tStore == nil then
		sWhyNot = "no store slot for " .. sName
	else
		-- a mod's slot is written only from a page its scripts are on: not a
		-- guard (one page, one engine), one less way for one mod's bug to land
		-- in another's slot (Kitten on #25)
		local sWhere = St.tViews[oView]
		if not onPage(tRec, sWhere) then
			sWhyNot = sName .. " has no scripts on the " .. tostring(sWhere) .. " page"
			log("warn", "BEAST", "store: a write for " .. sName .. " from the " .. tostring(sWhere) .. " page, where it has no scripts: refused")
		end
	end
	if sWhyNot ~= nil then
		-- answered anyway, so the page's promise settles; the slot's value isn't sent
		pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_Store",
			{ mod = sName, id = nId, ok = false, why = sWhyNot, ready = false, text = "{}" })
		return
	end
	local Text = need("BEAST.StoreText")
	local tValue, sWhy = Text.Parse(sText)
	local bSet
	if tValue == nil then
		bSet, sWhy = refuse(tRec, "the page's text doesn't read: " .. tostring(sWhy))
	else
		bSet, sWhy = set(tRec, tValue)
	end
	pushTo(oView, tRec, nId, bSet, sWhy)
end

-- a page's write, BEAST_StoreSet "mod\tid\ttext" (storecore.js)
Store.PageSet = function(oView, v)
	local bOk, sErr = pcall(pageSet, oView, v)
	if not bOk then
		log("error", "BEAST", "store: a page write failed: " .. tostring(sErr))
	end
end

-- no more pushes to page views that may be gone (Lilith on #27): a park's
-- views at its close (its page goes with its world; the next park's view
-- attaches at its own ready), and every view at shutdown, after which the
-- page store stops (a view alive into the quit crashes it, 2.62)
local function dropViews(sWhere)
	for oView, s in pairs(St.tViews) do
		if sWhere == nil or s == sWhere then
			St.tViews[oView] = nil
		end
	end
end

-- BEAST.World, after the mods' handlers: a save at every world close (4.12d).
-- A quit's closes (tInfo.quitting) come when the world goes to none (plan
-- deviation 9.7); their save is driven at once, not only asked for, since
-- the engine's own scheduler may not run in that window, and from the main
-- menu there may be no game quit save to join (2.83; Kitten on #28, #29).
-- The fallback closes inside OnPrepareToShutdown (tInfo.atShutdown) only ask:
-- no save is started in the exit window (Kitten on #29).
-- Every page view goes then too: the hub page has shut down before
-- OnPrepareToShutdown (2.63; Lilith on #27)
Store.OnWorld = function(sEvent, tInfo)
	local bQuitting = type(tInfo) == "table" and tInfo.quitting == true
	local bAtShutdown = type(tInfo) == "table" and tInfo.atShutdown == true
	if bAtShutdown then
		-- stops the per-frame drive before the closes ask (Store.Frame)
		St.bStopped = true
	end
	if (sEvent == "hub-close" or sEvent == "park-close") and St.bLoaded and (St.nFirstUnsaved ~= nil or waiting() > 0) then
		requestSave("world close: " .. sEvent .. (bQuitting and ", quitting" or "") .. (bAtShutdown and ", at shutdown" or ""),
			bQuitting and not bAtShutdown)
	end
	if sEvent == "shutdown" then
		dropViews(nil)
		St.bStopped = true
	elseif bQuitting then
		dropViews(nil)
	elseif sEvent == "park-close" then
		dropViews("park")
	end
end

-----------------------------------------------------------------------
-- For BEAST Debug
-----------------------------------------------------------------------
local function number(n)
	local s = string.format("%d", n)
	local sOut = string.gsub(string.reverse(s), "(%d%d%d)", "%1,")
	sOut = string.reverse(sOut)
	return (string.gsub(sOut, "^,", ""))
end

-- one line on a mod's slot
Store.Describe = function(tRec)
	local t = tRec.tStore
	if t == nil then
		return ""
	end
	local tOut = { "v" .. t.nVersion .. ", " .. number(t.sText and #t.sText or 0) .. " of " .. number(t.nBudget) .. " characters",
		"at load: " .. t.sState }
	if t.bDirty then
		tOut[#tOut + 1] = "not saved yet"
	end
	tOut[#tOut + 1] = t.nSets .. " sets"
	if t.nRefused > 0 then
		tOut[#tOut + 1] = t.nRefused .. " refused (last: " .. tostring(t.sLastRefusal) .. ")"
	end
	if t.nReadyErrors > 0 then
		tOut[#tOut + 1] = "onReady failed " .. t.nReadyErrors .. " times"
	end
	local tArea = area(false)
	local tMine = tArea and type(tArea[ASIDE]) == "table" and tArea[ASIDE][tRec.sName] or nil
	if type(tMine) == "table" then
		local tSizes = {}
		if tMine.first ~= nil then
			tSizes[#tSizes + 1] = "first " .. number(recordSize(tMine.first.record))
		end
		if tMine.newest ~= nil then
			tSizes[#tSizes + 1] = "newest " .. number(recordSize(tMine.newest.record))
		end
		if #tSizes > 0 then
			tOut[#tOut + 1] = "set aside: " .. table.concat(tSizes, ", ") .. " characters"
		end
		if type(tMine.premigrate) == "table" then
			tOut[#tOut + 1] = "kept from before the migration from v" .. tostring(tMine.premigrate.from) .. ": "
				.. number(recordSize(tMine.premigrate.record)) .. " characters"
		end
	end
	return table.concat(tOut, "; ")
end

local function recordText(tRecord)
	local sText, sWhy, nVersion = readRecord(tRecord)
	if sText ~= nil then
		return "v" .. nVersion .. ", " .. #sText .. " characters, checksum ok\n" .. sText
	end
	-- a bad record: its parts as they are
	local tLines = { "bad record: " .. tostring(sWhy) }
	if type(tRecord) == "table" then
		local tKeys = {}
		for k in pairs(tRecord) do
			tKeys[#tKeys + 1] = tostring(k)
		end
		table.sort(tKeys)
		for _, k in ipairs(tKeys) do
			local v = tRecord[k]
			if v == nil then
				v = tRecord[tonumber(k)]
			end
			tLines[#tLines + 1] = k .. " = " .. (type(v) == "string" and v or ("a " .. type(v)))
		end
	end
	return table.concat(tLines, "\n")
end

-- everything under tData.BEAST as text, set-aside copies included (3.5);
-- a slot changed since the last save as it is in memory, marked so
Store.DataText = function()
	if not St.bLoaded then
		return "BEAST data: the profile isn't loaded"
	end
	local tArea = area(false) or {}
	local tWaiting = {}
	for _, tRec in ipairs(storeMods()) do
		if tRec.tStore.bDirty and tRec.tStore.sText ~= nil then
			tWaiting[tRec.sName] = tRec.tStore
		end
	end
	local tNames, tSeen = {}, {}
	for k in pairs(tArea) do
		tNames[#tNames + 1] = tostring(k)
		tSeen[tostring(k)] = true
	end
	for sName in pairs(tWaiting) do
		if not tSeen[sName] then
			tNames[#tNames + 1] = sName
		end
	end
	if #tNames == 0 then
		return "BEAST data: nothing stored yet"
	end
	table.sort(tNames)
	local tOut = { "BEAST data: " .. #tNames .. " keys under tData.BEAST, " .. recordSize(area(false)) .. " characters in all (X11 proved "
		.. TOTAL_WARN .. ")",
		-- kept at the load, before this start's saves replaced it (Old Man on #27)
		"BEAST's last save before this load: " .. (St.tPrevLast and lastText(St.tPrevLast) or "none recorded") }
	for _, sName in ipairs(tNames) do
		local v = tArea[sName]
		if tWaiting[sName] ~= nil then
			local t = tWaiting[sName]
			tOut[#tOut + 1] = "Slot " .. sName .. ": v" .. t.nVersion .. ", " .. #t.sText .. " characters, not saved yet\n" .. t.sText
		elseif sName == LAST and type(v) == "table" then
			tOut[#tOut + 1] = "BEAST's last save: " .. lastText(v)
		elseif sName == ASIDE and type(v) == "table" then
			local tMods = {}
			for k in pairs(v) do
				tMods[#tMods + 1] = tostring(k)
			end
			table.sort(tMods)
			for _, sMod in ipairs(tMods) do
				local tMine = v[sMod]
				for _, sWhich in ipairs({ "first", "newest" }) do
					local tCopy = type(tMine) == "table" and tMine[sWhich] or nil
					if type(tCopy) == "table" then
						tOut[#tOut + 1] = "Set aside " .. sMod .. " (" .. sWhich .. ", BEAST " .. tostring(tCopy.beast) .. "): "
							.. tostring(tCopy.why) .. "\n" .. recordText(tCopy.record)
					end
				end
				local tPre = type(tMine) == "table" and tMine.premigrate or nil
				if type(tPre) == "table" then
					tOut[#tOut + 1] = "Before migration " .. sMod .. " (from v" .. tostring(tPre.from) .. ", BEAST " .. tostring(tPre.beast)
						.. "): " .. recordText(tPre.record)
				end
			end
		else
			tOut[#tOut + 1] = "Slot " .. sName .. ": " .. recordText(v)
		end
	end
	return table.concat(tOut, "\n")
end

Store.State = function()
	return St
end
