-- BEAST.Store: save each mod's data in the player profile.
--
-- A mod declares its slot in AddBEASTMod:
--   store = { budget = 4000, version = 1,
--             migrate = function(t, from, to) return t end,
--             onReady = function(t) end }
-- budget   the most characters the data may take as text. Default 4000, at most 262144
-- version  the version of the data's layout, a whole number from 1. Default 1
-- migrate  gets data of an older version, and returns it in the current one
-- onReady  gets the data each time the player profile loads
--
-- It uses the slot through the handle that add() returned, so it can't reach another mod's:
--   handle.store.Get()
--       Returns a new copy of the data, {} if there is none, or nil and the reason. Call it once
--       and keep the table, not every frame.
--   handle.store.Set(t)
--       Keeps a copy of t, to be saved later (see below). t can hold numbers, strings, booleans
--       and tables (BEAST.StoreText). Returns true, or nil and the reason.
--   handle.store.Ready()
--       Whether the data has loaded. The profile loads after all mods have registered. Until then
--       Get and Set return nil and the reason.
-- The mod's pages use the same slot through js/beast/storecore.js.
--
-- When it is saved: BEAST asks the game to save the profile when changes have stopped for QUIET
-- seconds, at the latest MAX_WAIT seconds after the first one, and when a world closes. If the
-- player quits or the game crashes, changes since the last save are lost, also those that a mod
-- makes when the worlds close for the quit.
--
-- In the profile, where every value is a string:
--   tData.BEAST.<mod>         { v = version, sum = checksum, n = length, N = number of parts,
--                             P1, P2 ... = the text, PART characters each }
--   tData.BEAST._aside.<mod>  { first, newest, premigrate }
--   tData.BEAST._last         BEAST's note about the last save
--   tData.BEAST._settings     BEAST.Settings
--
-- Data that is damaged, can't be migrated or has a newer version than the mod declares moves
-- unchanged to _aside, and the mod starts empty. first is never replaced, newest is. premigrate
-- is the data from before the last migration. BEAST never writes over data that it hasn't
-- loaded.
--
-- While the mods are off, the data is loaded, but migrate and onReady don't run and Set is refused.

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

local PART            = 4000     -- characters per part. The game stores a string's length in 2 bytes
local MAX_PARTS       = 1000     -- a record that says it has more is damaged
local DEFAULT_BUDGET  = 4000     -- characters, for a mod that doesn't declare a budget
local MAX_BUDGET      = 262144   -- characters, the most a mod can declare
local QUIET           = 4        -- s without a change before BEAST asks for a save
local MAX_WAIT        = 30       -- s after the first unsaved change, at the latest
local RETRY           = 30       -- s before asking again if no save came
local REFUSALS_LOGGED = 3        -- refused Sets to log per mod. Later ones are only counted
local TOTAL_WARN      = 1048576  -- characters in all of tData.BEAST: the most that was tested in the game. Above it BEAST warns
local FIELDS          = { budget = true, version = true, migrate = true, onReady = true }
local ASIDE           = "_aside"
local LAST            = "_last"    -- BEAST's note about its last save (writeLast)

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
-- The page views that get store data: view -> "hub" or "park"
if type(St.tViews) ~= "table" then
	St.tViews = setmetatable({}, { __mode = "k" })
	St.bPushDue, St.nPushes, St.nPageSets = false, 0, 0
end

local log = global.require("BEAST.Log").Append
local need = global.require("BEAST.Modules").Loader()

local function whole(v)
	return type(v) == "number" and v == math.floor(v) and v or nil
end

-- In seconds. If the game's clock gives no time, count the frames, 60 to a second.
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

-- While the mods are off, the store runs none of their code and refuses their changes
local function modsOff()
	local FailSafe = need("BEAST.FailSafe")
	return FailSafe ~= nil and FailSafe.ModsOff() == true
end

-- Why this mod's migrate and onReady must not run now, or nil
local function noModCode(tRec)
	if tRec.sStatus == "skipped" then
		return "the mod was skipped"
	elseif modsOff() then
		return "mods are off"
	end
	return nil
end

-- tData.BEAST, made if bMake is true and it is missing. nil if it isn't a table.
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

-- Sending data to the pages

-- Whether the mod has scripts on this page. While the mods are off, pages still get the data, but
-- Set refuses their changes.
local function onPage(tRec, sWhere)
	local tSpec = (sWhere == "hub" and tRec.tHub) or (sWhere == "park" and tRec.tPark) or nil
	return tSpec ~= nil and tRec.sStatus == "ready" and type(tSpec.tScripts) == "table" and #tSpec.tScripts > 0
end

-- Send a mod's data to a page. nId is set if this answers a change from that page.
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

-- Send the slots that have changed to the pages that use them, at most once a frame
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

-- Saving

local function changed()
	local nNow = now()
	St.nFirstUnsaved = St.nFirstUnsaved or nNow
	St.nLastChange = nNow
end

-- Whether BEAST.Settings has something to save
local function settingsDirty()
	local Settings = need("BEAST.Settings")
	return Settings ~= nil and Settings.Dirty ~= nil and Settings.Dirty() == true
end

local function waiting()
	local n = 0
	for _, tRec in ipairs(storeMods()) do
		if tRec.tStore.bDirty then
			n = n + 1
		end
	end
	if settingsDirty() then
		n = n + 1
	end
	return n
end

-- Which mods have unsaved changes, for the log
local function waitingNames()
	local t = {}
	for _, tRec in ipairs(storeMods()) do
		if tRec.tStore.bDirty then
			t[#t + 1] = tRec.sName
		end
	end
	if settingsDirty() then
		t[#t + 1] = "settings"
	end
	return #t > 0 and table.concat(t, ", ") or "none marked"
end

-- Ask the game to save the profile. It only notes this, and starts the save later.
-- bQuitting: the world is already gone, so no save will start. The log says whose changes are
-- lost.
local function requestSave(sWhy, bQuitting)
	local sMods = bQuitting and waitingNames() or nil
	St.nFirstUnsaved, St.nLastChange = nil, nil
	St.nAskedAt = now()
	St.nRequests = St.nRequests + 1
	local bOk, sErr = pcall(function() api.save.RequestSaveMainPlayer() end)
	if bOk and bQuitting then
		log("warn", "BEAST", "store: changes waiting at the quit are lost (" .. sWhy .. "; mods: " .. sMods
			.. "): a save was asked for, but none starts once the world has gone to none (4.12d)")
	elseif bOk then
		log("info", "BEAST", "store: a profile save asked for (" .. sWhy .. ")")
	else
		log("error", "BEAST", "store: RequestSaveMainPlayer failed (" .. sWhy .. "): " .. tostring(sErr))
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

-- Copy the changed slots and settings into tData.BEAST. Returns how many.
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
	if settingsDirty() then
		local tArea = area(true)
		local Settings = need("BEAST.Settings")
		if tArea ~= nil and Settings ~= nil then
			local bOk, sErr = pcall(Settings.SaveInto, tArea)
			if bOk then
				nCopied = nCopied + 1
			else
				log("error", "BEAST", "store: the settings weren't copied in: " .. tostring(sErr))
			end
		end
	end
	St.nCopied = St.nCopied + nCopied
	return nCopied
end

-- For BEAST.Settings: something outside the slots has to be saved
Store.Changed = function()
	if St.bLoaded then
		changed()
	end
end

-- Loading

-- Check a record's parts, length and checksum. Returns its text, nil and its version, or nil and
-- the reason.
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

-- Count the characters of everything in tData.BEAST, and warn once if it is over TOTAL_WARN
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

-- tData.BEAST._aside.<mod>, made if it is missing. nil if something else is there.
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

-- Keep the record from before a migration, in case migrate returned wrong data
local function keepPremigrate(tRec, tRecord, nFrom)
	local tMine = asideOf(tRec)
	if tMine == nil then
		log("warn", tRec.sName, "store: the record from before the migration can't be kept (tData.BEAST._aside isn't BEAST's)")
		return
	end
	tMine.premigrate = { from = string.format("%d", nFrom), beast = beastVersion(), record = tRecord }
end

-- Move a bad record to _aside. If that isn't possible, return false: the record then stays where
-- it is, and the mod's Sets are refused.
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
	-- So that the move is saved
	changed()
	return true
end

-- The _last record as one line
local function lastText(t)
	return "start " .. tostring(t.start or "?") .. ", load " .. tostring(t.load) .. ", SavePlayer call " .. tostring(t.saves)
		.. " that start, after the world event " .. tostring(t.after) .. " (BEAST " .. tostring(t.beast) .. ")"
end

-- Read what _last says about the previous save, before a new save replaces it. Also counts how
-- often the game has started.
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
			-- migrate is the mod's code. The record stays as it is until the mod runs again.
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

-- handle.store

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
	-- The bad record is still in place, and is never written over, so nothing can be saved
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

-- A mod's handle.store. Works with a dot or a colon, and never throws into the mod's code.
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

-- Called when a mod registers. If the profile has already loaded (not seen so far), load its data
-- now.
Store.Added = function(tRec)
	if St.bLoaded and tRec.tStore ~= nil then
		loadSlot(tRec)
		readyNow(tRec)
	end
end

-- Called from the game, through BEAST.Core

Store.LoadPlayer = function(tPlayer, loader)
	if St.bLoaded then
		log("warn", "BEAST", "store: LoadPlayer " .. (rawequal(tPlayer, St.tPlayer) and "again for the loaded player" or "for a second player")
			.. " without RemovePlayer; the loaded slots are kept")
		return
	end
	-- The game also puts loader.Data in tPlayer.tData, but maybe only after this call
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
	local Settings = need("BEAST.Settings")
	if Settings ~= nil and Settings.Load ~= nil then
		local bSet, sErr = pcall(Settings.Load, tData.BEAST)
		if not bSet then
			log("error", "BEAST", "store: the saved settings weren't read: " .. tostring(sErr))
		end
	end
end

-- Write tData.BEAST._last. Its "after" is the last world event that BEAST had sent: "shutdown"
-- means that a save still ran after that.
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
	-- The game saves this table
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
	-- If no mod uses the store, add nothing to the profile
	if #storeMods() > 0 then
		writeLast()
	end
	-- This save has everything that was waiting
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

-- Every game frame: update the pages, and ask for a save if it is time
local function frame()
	St.nFrames = St.nFrames + 1
	if St.bPushDue then
		pushAll()
	end
	if not St.bLoaded then
		return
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

-- The pages

-- Send a new page its mods' data, and remember it for later changes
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
		-- Take changes only from a page where the mod has scripts. This isn't for security: it keeps some
		-- mistakes in one mod from changing another's data.
		local sWhere = St.tViews[oView]
		if not onPage(tRec, sWhere) then
			sWhyNot = sName .. " has no scripts on the " .. tostring(sWhere) .. " page"
			log("warn", "BEAST", "store: a write for " .. sName .. " from the " .. tostring(sWhere) .. " page, where it has no scripts: refused")
		end
	end
	if sWhyNot ~= nil then
		-- Answer anyway, because the page is waiting for it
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

-- Handle BEAST_StoreSet, "mod<TAB>id<TAB>text", from storecore.js
Store.PageSet = function(oView, v)
	local bOk, sErr = pcall(pageSet, oView, v)
	if not bOk then
		log("error", "BEAST", "store: a page write failed: " .. tostring(sErr))
	end
end

-- Stop sending to the pages of sWhere, or to all of them, because they may be gone
local function dropViews(sWhere)
	for oView, s in pairs(St.tViews) do
		if sWhere == nil or s == sWhere then
			St.tViews[oView] = nil
		end
	end
end

-- When a world closes, ask for a save if data has changed. Stop sending to the park page when the
-- park closes, and to every page when the game quits. The hub page stays loaded in a park.
Store.OnWorld = function(sEvent, tInfo)
	local bQuitting = type(tInfo) == "table" and tInfo.quitting == true
	local bAtShutdown = type(tInfo) == "table" and tInfo.atShutdown == true
	if (sEvent == "hub-close" or sEvent == "park-close") and St.bLoaded and (St.nFirstUnsaved ~= nil or waiting() > 0) then
		requestSave("world close: " .. sEvent .. (bQuitting and ", quitting" or "") .. (bAtShutdown and ", at shutdown" or ""), bQuitting)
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

-- For BEAST Debug

local function number(n)
	local s = string.format("%d", n)
	local sOut = string.gsub(string.reverse(s), "(%d%d%d)", "%1,")
	sOut = string.reverse(sOut)
	return (string.gsub(sOut, "^,", ""))
end

-- One line about a mod's slot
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
	-- A damaged record: show its fields as they are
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

-- Everything in tData.BEAST as text, with the data set aside and the changes not saved yet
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
		-- Read when the profile loaded, before new saves replaced it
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
