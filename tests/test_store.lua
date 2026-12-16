-- Test BEAST.Store: mods' data in the player's profile. G.tDisk is the last save; loading it
-- in a new game is a restart.
--
-- Usage: lua5.3 tests/test_store.lua

local G = dofile("tests/standins.lua")
local check = G.check

local tHandles = {}
local QUIET_FRAMES = 60 * 4  -- Store.QUIET in frames

local function storeMod(sName, tStore, tMore)
	local t = { name = sName, version = "0.1.0", needsBEAST = "0.1", store = tStore }
	for k, v in pairs(tMore or {}) do
		t[k] = v
	end
	return t
end

-- Starts a game with these mods. tHandles[name] is false if the mod was skipped.
local function game(tMods)
	G.reset()
	tHandles = {}
	G.addPack("StoreMods", G.modPack(function(fnAdd)
		for _, m in ipairs(tMods) do
			local h = fnAdd(m)
			if h == nil then
				tHandles[m.name] = false
			else
				tHandles[m.name] = h
			end
		end
	end))
	G.start({ "BEAST", "StoreMods" })
	return require("BEAST.Store")
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b and (type(a) ~= "number" or math.type(a) == math.type(b))
	end
	for k, v in pairs(a) do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function allStrings(t)
	for k, v in pairs(t) do
		if type(k) ~= "string" or type(v) ~= "string" then
			return false
		end
	end
	return true
end

-- Values turn into text and back exactly
game({})
local Text = require("BEAST.StoreText")

check(Text.Serialise({ b = 1, a = 2 }) == "{\"a\"=2,\"b\"=1}", "text keys are written in byte order: " .. tostring(Text.Serialise({ b = 1, a = 2 })))
local tA, tB = {}, {}
tA.x, tA.y, tA[3], tA[1], tA.list = 1, "two", true, false, { 5, 6 }
tB.list, tB[1], tB[3], tB.y, tB.x = { 5, 6 }, false, true, "two", 1
check(Text.Serialise(tA) == Text.Serialise(tB) and Text.Checksum(Text.Serialise(tA)) == Text.Checksum(Text.Serialise(tB)),
	"a table filled in another order gives the same text and checksum")
local tMixed = { [2] = "b", [1] = "a", z = true, [1.5] = 0, a = false }
local sMixed = Text.Serialise(tMixed)
check(sMixed == "{1=\"a\",1.5=0,2=\"b\",\"a\"=false,\"z\"=true}", "number keys come first, in order, then text keys: " .. tostring(sMixed))
check(Text.Serialise(tMixed) == sMixed, "the text is the same every time")

local nBig = 9007199254740993 -- 2^53 + 1, which a double can't hold
local tNums = { id = nBig, max = math.maxinteger, min = math.mininteger, f = 0.07, h = 2.5, n = -1.25, tiny = 1e-07, whole = 3.0, huge = 1e20, neg0 = -3.0 }
local sNums = Text.Serialise(tNums)
check(string.find(sNums, "\"id\"=9007199254740993", 1, true) ~= nil, "a large integer is written in full: " .. sNums)
check(string.find(sNums, "\"whole\"=3.0", 1, true) ~= nil and string.find(sNums, "\"neg0\"=-3.0", 1, true) ~= nil,
	"a whole float is written with .0")
local tBack = Text.Parse(sNums)
check(same(tBack, tNums), "integers, floats and fractions read back exactly, with the same type")
check(math.type(tBack.id) == "integer" and tBack.id == nBig and math.type(tBack.whole) == "float" and math.type(tBack.huge) == "float",
	"a 64-bit ID stays an integer, and 3.0 and 1e20 stay floats")

local sOdd = "quote \" back \\ newline \n nul \0 del \127 high \200\255 tab \t end"
local sOddText = Text.Serialise({ [sOdd] = sOdd })
check(not string.find(sOddText, "[^\32-\126]"), "the text is printable ASCII: " .. sOddText)
check(same(Text.Parse(sOddText), { [sOdd] = sOdd }), "quotes, backslashes, control and high bytes read back, in keys and values")

local tShared = { 1 }
check(Text.Serialise({ a = tShared, b = tShared }) == "{\"a\"={1=1},\"b\"={1=1}}", "a table used in two places is written twice")

local function refused(v, sPart, sWhat)
	local s, sWhy = Text.Serialise(v)
	check(s == nil and type(sWhy) == "string" and string.find(sWhy, sPart, 1, true) ~= nil, sWhat .. ": " .. tostring(sWhy))
end
local tSelf = {}
tSelf.inner = { back = tSelf }
refused({ f = print }, "a function can't be stored (at f)", "a function is refused, and the error says where")
refused({ co = coroutine.create(function() end) }, "a thread can't be stored", "a thread is refused")
refused({ n = 0 / 0 }, "NaN", "NaN is refused")
refused({ n = math.huge }, "infinite", "infinity is refused")
refused({ [math.huge] = 1 }, "infinite number can't be stored as a key", "an infinite key is refused")
refused(tSelf, "a table inside itself (at inner.back)", "a table inside itself is refused")
refused({ [true] = 1 }, "a key that is a boolean", "a boolean key is refused")
refused({ [{}] = 1 }, "a key that is a table", "a table key is refused")
refused("text", "holds a table", "only a table is stored")
local tDeep, tAt = {}, nil
tAt = tDeep
for _ = 1, Text.MAX_DEPTH do
	tAt.d = {}
	tAt = tAt.d
end
refused(tDeep, "nested deeper than " .. Text.MAX_DEPTH, "nesting deeper than MAX_DEPTH is refused")
local tOk = {}
tAt = tOk
for _ = 1, Text.MAX_DEPTH - 1 do
	tAt.d = {}
	tAt = tAt.d
end
check(Text.Parse(Text.Serialise(tOk)) ~= nil, "tables nested MAX_DEPTH deep read back")

local function bad(s, sWhat)
	local t, sWhy = Text.Parse(s)
	check(t == nil and type(sWhy) == "string", sWhat .. " is refused: " .. tostring(sWhy))
end
check(same(Text.Parse("{}"), {}), "{} reads as an empty table")
bad("", "empty text")
bad("x", "not a table")
bad("{", "an open table")
bad("{1=}", "an entry without a value")
bad("{1=2", "a table that never closes")
bad("{\"a\"=1,}", "a trailing comma")
bad("{1=2}x", "text after the table")
bad("{\"a=1}", "a string that never ends")
bad("{\"\\9\"=1}", "a bad escape")
bad("{\"\\999\"=1}", "an escape over 255")
bad("{1=1,1=2}", "a key twice")
bad("{1=99999999999999999999}", "an integer too big to read back exactly")
bad("{1=nope}", "a bad value")
bad("{1 =2}", "a space")
bad(5, "a number instead of text")

check(Text.Checksum("") == "811c9dc5" and Text.Checksum("a") == "e40c292c" and Text.Checksum("foobar") == "bf9cf968",
	"the checksum matches known FNV-1a values")
check(Text.Checksum(string.rep("ab", 5000)) ~= Text.Checksum(string.rep("ab", 4999) .. "ba"), "the checksum covers text longer than one chunk")

-- A slot reads back exactly after a restart
local nReady = 0
local tReadyGot = nil
local function keeper(tMore)
	local tStore = { budget = 100000, onReady = function(t) nReady = nReady + 1; tReadyGot = t end }
	for k, v in pairs(tMore or {}) do
		tStore[k] = v
	end
	return storeMod("Keeper", tStore)
end

game({ keeper() })
local h = tHandles.Keeper
check(type(h) == "table" and type(h.store) == "table" and type(h.store.Get) == "function", "fnAdd returns the mod's handle with its store")
local v, sWhy = h.store.Get()
check(v == nil and sWhy == "not loaded", "before the profile loads, Get says \"not loaded\"")
local bSet, sWhySet = h.store.Set({ a = 1 })
check(bSet == nil and sWhySet == "not loaded" and G.logHas("Keeper: store Set refused: not loaded"), "before the profile loads, Set is refused and logged")
check(h.store.Ready() == false, "before the profile loads, Ready is false")
local tEarly = { tData = {} }
G.Main.CallOnContent("SavePlayer", tEarly, {})
check(tEarly.tData.BEAST == nil, "a save before the profile loads writes nothing")

G.loadPlayer({})
check(h.store.Ready() == true and same(h.store.Get(), {}) and nReady == 1 and same(tReadyGot, {}),
	"with an empty profile the store is ready, and onReady runs once")
local tValue = { fraction = 0.07, half = 2.5, whole = 3.0, id = nBig, name = "Fola", list = { 10, 20, 30 }, on = true, [7] = "seven" }
check(h.store.Set(tValue) == true, "Set takes a table")
tValue.name = "changed after Set"
check(h.store.Get().name == "Fola", "changing that table later doesn't change the slot")
local tGot = h.store.Get()
tGot.name = "changed after Get"
check(h.store.Get().name == "Fola", "Get returns a new copy each time")
local tDisk = G.savePlayer()
local tRecord = tDisk.BEAST and tDisk.BEAST.Keeper
check(type(tRecord) == "table" and allStrings(tRecord) and tRecord.v == "1" and tRecord.N == "1" and #tRecord.sum == 8
	and tRecord.n == tostring(#tRecord.P1), "the slot is saved as text fields: v, sum, n, N and P1")
check(not string.find(tRecord.P1, "[^\32-\126]"), "the saved text is printable ASCII")

nReady = 0
game({ keeper() })
G.loadPlayer(G.deepCopy(tDisk))
local tLoaded = tHandles.Keeper.store.Get()
tValue.name = "Fola"
check(same(tLoaded, tValue), "the slot reads back exactly after a restart")
check(math.type(tLoaded.fraction) == "float" and tLoaded.fraction == 0.07, "a fraction is exact")
check(math.type(tLoaded.whole) == "float", "3.0 comes back as a float")
check(math.type(tLoaded.id) == "integer" and tLoaded.id == nBig, "a 64-bit ID is exact")
check(nReady == 1 and same(tReadyGot, tValue), "onReady gets the loaded table")
check(G.logHas("store: profile loaded (load 1): 1 slots"), "the load is logged")

-- BEAST loads the right data even if the game's own LoadPlayer runs last
game({ keeper() })
G.bMainPlayerLast = true
G.loadPlayer(G.deepCopy(tDisk))
check(same(tHandles.Keeper.store.Get(), tValue), "BEAST loads its data whichever LoadPlayer runs first")
tHandles.Keeper.store.Set({ after = true })
check(G.savePlayer().BEAST.Keeper ~= nil and same(tHandles.Keeper.store.Get(), { after = true }) and G.tDisk.BEAST.Keeper.n == tostring(#"{\"after\"=true}"),
	"its next save goes into the table the game saves")

-- Long slots are split into parts, and slots over their budget are refused
game({ keeper() })
G.loadPlayer({})
local sLong = string.rep("0123456789", 7000)
check(tHandles.Keeper.store.Set({ s = sLong }) == true, "a slot of over 65,535 characters is fine within its budget")
tDisk = G.savePlayer()
tRecord = tDisk.BEAST.Keeper
local nParts = tonumber(tRecord.N)
local bPartsOk = nParts == math.ceil(tonumber(tRecord.n) / 4000)
for i = 1, nParts do
	bPartsOk = bPartsOk and #tRecord["P" .. i] <= 4000
end
check(bPartsOk and nParts == 18, "it is saved in parts of at most 4,000 characters: " .. tostring(tRecord.N))
game({ keeper() })
G.loadPlayer(G.deepCopy(tDisk))
check(tHandles.Keeper.store.Get().s == sLong, "it reads back whole after a restart")

game({ storeMod("Small", { budget = 100 }) })
G.loadPlayer({})
local hSmall = tHandles.Small
check(hSmall.store.Set({ s = "short" }) == true, "a value within the budget is taken")
local bOver, sOver = hSmall.store.Set({ s = string.rep("x", 200) })
check(bOver == nil and sOver == "over budget: 208 characters, the budget is 100", "a value over the budget is refused, with its size: " .. tostring(sOver))
check(hSmall.store.Get().s == "short" and G.logHas("Small: store Set refused: over budget"), "the slot keeps its old value, and the refusal is logged")
for _ = 1, 5 do
	hSmall.store.Set({ f = print })
end
local nLogged = select(2, string.gsub(G.logText(), "Small: store Set refused", ""))
check(nLogged == 3 and require("BEAST.Core").Mod("Small").tStore.nRefused == 6, "every refusal is counted, but only the first 3 are logged: " .. nLogged)

game({
	storeMod("_aside", {}),
	storeMod("Huge", { budget = 262145 }),
	storeMod("Typo", { budgett = 10 }),
	storeMod("Text", "a lot"),
	storeMod("BadMigrate", { migrate = 5 }),
	storeMod("BadVersion", { version = 0 }),
	storeMod("BadReady", { onReady = "soon" }),
	storeMod("Fine", { budget = 4e3 }),
	{ name = "NoStore", version = "0.1.0", needsBEAST = "0.1" },
})
check(tHandles._aside == false and G.logHas("skipped mod _aside: name must"), "a mod's name can't start with _, because BEAST uses those names")
check(tHandles.Huge == false and G.logHas("skipped mod Huge: store's budget must be a whole number of characters from 1 to 262144"), "a budget over the limit is refused")
check(tHandles.Typo == false and G.logHas("store has a field BEAST doesn't know: budgett"), "a store with an unknown field is refused")
check(tHandles.Text == false and G.logHas("skipped mod Text: store is a string, not a table"), "a store that isn't a table is refused")
check(tHandles.BadMigrate == false and tHandles.BadVersion == false and tHandles.BadReady == false, "a bad migrate, version or onReady is refused")
check(type(tHandles.Fine) == "table" and require("BEAST.Core").Mod("Fine").tStore.nBudget == 4000
	and math.type(require("BEAST.Core").Mod("Fine").tStore.nBudget) == "integer", "a budget of 4e3 counts as 4000")
check(type(tHandles.NoStore) == "table" and tHandles.NoStore.store == nil, "a mod without a store gets a handle without one")

-- A mod can reach only its own slot
game({ storeMod("Alpha", {}), storeMod("Beta", {}) })
G.loadPlayer({})
local hA, hB = tHandles.Alpha, tHandles.Beta
hB.store.Set({ mine = "beta" })
hA.store.Set({ x = 1 }, "Beta")
check(same(hB.store.Get(), { mine = "beta" }) and same(hA.store.Get(), { x = 1 }), "A's handle writes only A's slot, whatever it is given")
check(hA.store:Set({ y = 2 }) == true and same(hA.store:Get(), { y = 2 }), "the handle also works with :")
local bNil, sNil = hA.store:Set()
check(bNil == nil and sNil == "Set takes a table, not a nil", "Set() with nothing is refused, and doesn't store the handle")
tDisk = G.savePlayer()
check(same(Text.Parse(tDisk.BEAST.Alpha.P1), { y = 2 }) and same(Text.Parse(tDisk.BEAST.Beta.P1), { mine = "beta" }), "each slot is saved under its mod's name")

G.reset()
local hDropped = nil
G.addPack("Thrower", G.modPack(function(fnAdd)
	hDropped = fnAdd(storeMod("Dropped", {}))
	error("halfway")
end))
G.start({ "BEAST", "Thrower" })
G.loadPlayer({})
local bDrop, sDrop = hDropped.store.Set({ a = 1 })
check(bDrop == nil and sDrop == "the mod was skipped" and select(2, hDropped.store.Get()) == "the mod was skipped",
	"a dropped mod's handle refuses everything")
check(G.savePlayer().BEAST == nil, "none of its data is saved")

-- A bad slot is set aside, not lost. BEAST keeps the first and the newest.
local function corrupt(tDiskIn, sMod, sNew)
	local t = G.deepCopy(tDiskIn)
	t.BEAST[sMod].P1 = sNew or (string.sub(t.BEAST[sMod].P1, 1, -2) .. "]")
	return t
end

game({ keeper() })
G.loadPlayer({})
tHandles.Keeper.store.Set({ round = 1 })
tDisk = corrupt(G.savePlayer(), "Keeper")
local tBad1 = G.deepCopy(tDisk.BEAST.Keeper)
game({ keeper() })
G.loadPlayer(tDisk)
check(same(tHandles.Keeper.store.Get(), {}) and tHandles.Keeper.store.Ready(), "after a bad checksum the mod starts empty")
check(G.logHas("Keeper: store: slot set aside as the first copy") and G.logHas("its checksum is"), "the log says why")
local tAside = G.tPlayer.tData.BEAST._aside.Keeper
check(same(tAside.first.record, tBad1) and tAside.first.why ~= nil and tAside.newest == nil and G.tPlayer.tData.BEAST.Keeper == nil,
	"the bad slot is kept unchanged, as the first copy")
check(G.nSaveRequests == 0, "no save is asked for at once")
G.advance(QUIET_FRAMES + 1)
check(G.nSaveRequests == 1, "a save is asked for after a quiet time")
tHandles.Keeper.store.Set({ round = 2 })
tDisk = corrupt(G.savePlayer(), "Keeper")
check(same(tDisk.BEAST._aside.Keeper.first.record, tBad1), "the save has the copy")
local tBad2 = G.deepCopy(tDisk.BEAST.Keeper)
game({ keeper() })
G.loadPlayer(tDisk)
tAside = G.tPlayer.tData.BEAST._aside.Keeper
check(same(tAside.first.record, tBad1) and same(tAside.newest.record, tBad2), "a second bad slot becomes the newest copy, and the first stays")
tHandles.Keeper.store.Set({ round = 3 })
tDisk = corrupt(G.savePlayer(), "Keeper", "{not even close")
local tBad3 = G.deepCopy(tDisk.BEAST.Keeper)
game({ keeper() })
G.loadPlayer(tDisk)
tAside = G.tPlayer.tData.BEAST._aside.Keeper
check(same(tAside.first.record, tBad1) and same(tAside.newest.record, tBad3) and not same(tAside.newest.record, tBad2),
	"a third bad slot replaces the newest copy, so there are never more than two")
local Store = require("BEAST.Store")
local sDescribe = Store.Describe(require("BEAST.Core").Mod("Keeper"))
check(string.find(sDescribe, "set aside: first ", 1, true) ~= nil and string.find(sDescribe, "newest ", 1, true) ~= nil,
	"BEAST Debug shows the copies' sizes: " .. sDescribe)

-- Other bad records
local function badLoad(tRecordIn, sReason, sWhat)
	game({ keeper() })
	G.loadPlayer({ BEAST = { Keeper = tRecordIn } })
	local tMine = G.tPlayer.tData.BEAST._aside and G.tPlayer.tData.BEAST._aside.Keeper
	check(type(tMine) == "table" and same(tMine.first.record, tRecordIn) and string.find(tMine.first.why, sReason, 1, true) ~= nil,
		sWhat .. " is set aside unchanged: " .. tostring(tMine and tMine.first.why))
end
badLoad("junk", "the slot is a string", "a slot that isn't a table")
badLoad({ v = "1", n = "2", N = "1", P1 = "{}" }, "missing", "a record without its checksum")
badLoad({ v = "1", sum = Text.Checksum("{}"), n = "3", N = "1", P1 = "{}" }, "the record says 3", "a length that doesn't match")
badLoad({ v = "1", sum = Text.Checksum("{}"), n = "2", N = "2", P1 = "{}" }, "part 2 of 2 is a nil", "a missing part")
badLoad({ v = "1", sum = Text.Checksum("{x}"), n = "3", N = "1", P1 = "{x}" }, "its text doesn't read", "text BEAST can't read")
badLoad({ v = "1", sum = Text.Checksum("{}"), n = "2", N = "5000", P1 = "{}" }, "claims 5000 parts", "a record claiming too many parts")

-- _aside isn't BEAST's, so the bad slot stays where it is
game({ keeper() })
local tWeird = { BEAST = { Keeper = "junk", _aside = "someone else's" } }
G.loadPlayer(tWeird)
local bWeird, sWeird = tHandles.Keeper.store.Set({ a = 1 })
check(G.logHas("can't be set aside") and bWeird == nil and string.find(sWeird, "couldn't be set aside", 1, true) ~= nil,
	"the slot can't be set aside, so Set is refused and that is logged: " .. tostring(sWeird))
check(same(tHandles.Keeper.store.Get(), {}), "Get returns an empty table")
local sWeirdState = require("BEAST.Store").Describe(require("BEAST.Core").Mod("Keeper"))
check(string.find(sWeirdState, "at load: bad, left in place (not saved over): the slot is a string", 1, true) ~= nil
	and not G.logHas("1 set aside"), "BEAST Debug says the slot was left in place: " .. sWeirdState)
tDisk = G.savePlayer()
check(tDisk.BEAST.Keeper == "junk" and tDisk.BEAST._aside == "someone else's", "the bad slot is never overwritten")

-- Older data is migrated, and the record from before is kept
local function diskWith(sMod, tStored, nVersion)
	local sText = Text.Serialise(tStored)
	return { BEAST = { [sMod] = { v = tostring(nVersion), sum = Text.Checksum(sText), n = tostring(#sText), N = "1", P1 = sText } } }
end

local tSeen = nil
game({ keeper({ version = 2, migrate = function(t, nFrom, nTo) tSeen = { nFrom, nTo }; t.added = "in 2"; return t end }) })
G.loadPlayer(diskWith("Keeper", { old = true }, 1))
check(same(tHandles.Keeper.store.Get(), { old = true, added = "in 2" }) and same(tSeen, { 1, 2 }), "older data is migrated, and migrate gets both versions")
check(G.logHas("store: slot migrated from data version 1 to 2"), "the migration is logged")
check(same(tReadyGot, { old = true, added = "in 2" }), "onReady gets the migrated table")
local tPre = G.tPlayer.tData.BEAST._aside.Keeper.premigrate
local tPreWant = diskWith("Keeper", { old = true }, 1).BEAST.Keeper
check(type(tPre) == "table" and tPre.from == "1" and same(tPre.record, tPreWant) and allStrings({ from = tPre.from, beast = tPre.beast }),
	"the record from before the migration is kept unchanged")
local sPreDescribe = require("BEAST.Store").Describe(require("BEAST.Core").Mod("Keeper"))
check(string.find(sPreDescribe, "kept from before the migration from v1: ", 1, true) ~= nil, "BEAST Debug shows it: " .. sPreDescribe)
tDisk = G.savePlayer()
check(tDisk.BEAST.Keeper.v == "2", "the data is saved as the new version")
check(same(tDisk.BEAST._aside.Keeper.premigrate.record, tPreWant) and tDisk.BEAST._aside.Keeper.first == nil,
	"the save keeps the old record, and doesn't count it as a bad copy")
check(string.find(require("BEAST.Store").DataText(), "Before migration Keeper (from v1, BEAST 0.1.0): v1, ", 1, true) ~= nil,
	"Copy BEAST data copies the old record")
game({ keeper({ version = 3, migrate = function(t) t.three = true; return t end }) })
G.loadPlayer(G.deepCopy(tDisk))
tPre = G.tPlayer.tData.BEAST._aside.Keeper.premigrate
check(tPre.from == "2" and same(tPre.record, tDisk.BEAST.Keeper), "the next migration replaces it with its own old record")

local tOld = diskWith("Keeper", { old = true }, 1)
local tOldRecord = G.deepCopy(tOld.BEAST.Keeper)
game({ keeper({ version = 2, migrate = function() error("migration boom") end }) })
G.loadPlayer(tOld)
local tMine = G.tPlayer.tData.BEAST._aside.Keeper
check(same(tHandles.Keeper.store.Get(), {}) and same(tMine.first.record, tOldRecord) and string.find(tMine.first.why, "migration boom", 1, true),
	"if migrate throws, the slot is set aside and the mod starts empty")
game({ keeper({ version = 2, migrate = function() return "not a table" end }) })
G.loadPlayer(diskWith("Keeper", { old = true }, 1))
check(string.find(G.tPlayer.tData.BEAST._aside.Keeper.first.why, "returned a string", 1, true), "if migrate returns no table, the slot is set aside")
game({ keeper({ version = 2 }) })
G.loadPlayer(diskWith("Keeper", { old = true }, 1))
check(string.find(G.tPlayer.tData.BEAST._aside.Keeper.first.why, "has no migrate", 1, true), "older data is set aside if the mod has no migrate")
game({ keeper({ version = 1 }) })
G.loadPlayer(diskWith("Keeper", { new = true }, 3))
check(string.find(G.tPlayer.tData.BEAST._aside.Keeper.first.why, "newer than the mod's 1", 1, true), "data newer than the mod is set aside")
game({ storeMod("Small", { budget = 20, version = 2, migrate = function(t) t.pad = string.rep("x", 50); return t end }) })
G.loadPlayer(diskWith("Small", { a = 1 }, 1))
check(string.find(G.tPlayer.tData.BEAST._aside.Small.first.why, "over the budget of 20", 1, true), "migrated data over the budget is set aside")

-- BEAST asks for a save 4 s after the last change, or after 30 s of changes
check(QUIET_FRAMES == 60 * Store.QUIET and Store.MAX_WAIT == 30 and Store.RETRY == 30, "BEAST waits for 4 s without changes, and 30 s at most")
game({ keeper() })
G.loadPlayer({})
G.advance(1)
h = tHandles.Keeper
for i = 1, 50 do
	h.store.Set({ n = i })
end
G.advance(QUIET_FRAMES - 2)
check(G.nSaveRequests == 0, "no save while more changes may come")
G.advance(3)
check(G.nSaveRequests == 1 and G.logHas("store: a profile save asked for (changes stopped for 4 s)"), "50 quick changes ask for one save, 4 s after the last")
G.savePlayer()
G.advance(60 * 60)
check(G.nSaveRequests == 1, "nothing more is asked for after the save")
check(same(Text.Parse(G.tDisk.BEAST.Keeper.P1), { n = 50 }), "the save has the last change")

for i = 1, 40 do
	h.store.Set({ tick = i })
	G.advance(60)
end
check(G.nSaveRequests == 2 and G.logHas("(changes for 30 s)"), "with a change every second, one save is asked for after 30 s: " .. G.nSaveRequests)
G.savePlayer()
G.advance(QUIET_FRAMES + 1)
local nAfter = G.nSaveRequests
h.store.Set({ tick = 40 })
G.advance(QUIET_FRAMES + 1)
check(G.nSaveRequests == nAfter, "a Set that changes nothing asks for no save")

h.store.Set({ fresh = 1 })
G.advance(QUIET_FRAMES + 1)
local nAsked = G.nSaveRequests
G.advance(60 * Store.RETRY + 2)
check(G.nSaveRequests == nAsked + 1 and G.logHas("no profile save came 30 s after the last ask"), "if no save comes, BEAST asks again after 30 s")

-- A change the save already has doesn't ask for another
h.store.Set({ fresh = 2 })
G.advance(QUIET_FRAMES + 1)
h.store.Set({ fresh = 3 })
G.savePlayer()
nAsked = G.nSaveRequests
G.advance(60 * 40)
check(G.nSaveRequests == nAsked and same(Text.Parse(G.tDisk.BEAST.Keeper.P1), { fresh = 3 }), "a change the save already has asks for nothing more")

-- If the save request throws, the game goes on
G.bSaveThrows = true
h.store.Set({ fresh = 4 })
G.advance(QUIET_FRAMES + 1)
check(G.logHas("store: RequestSaveMainPlayer failed (changes stopped for 4 s): "), "a save request that throws is logged")
G.bSaveThrows = false

-- Without a clock, BEAST counts frames
game({ keeper() })
G.loadPlayer({})
G.bNoClock = true
tHandles.Keeper.store.Set({ a = 1 })
G.advance(QUIET_FRAMES + 1)
check(G.nSaveRequests == 1 and G.logHas("store saves are paced by frames"), "without a clock BEAST counts frames, and logs it")

-- The store mustn't call require every frame, because BEAST's re-checks every hook
game({ keeper() })
G.loadPlayer({})
tHandles.Keeper.store.Set({ a = 1 })
G.advance(2)
local fnRequire = require
local nRequires = 0
require = function(...)
	nRequires = nRequires + 1
	return fnRequire(...)
end
G.advance(10)
require = fnRequire
check(nRequires == 0, "the store calls require " .. nRequires .. " times in ten frames")

-- Closing a world asks for a save at once
local hCloser = nil
game({
	keeper(),
	storeMod("Closer", {}, { onWorld = function(sEvent)
		if sEvent == "park-close" then
			hCloser.store.Set({ closedAt = "park-close" })
		end
	end }),
})
hCloser = tHandles.Closer
G.loadPlayer({})
G.advance(1)
check(G.logHas("world event hub-open"), "the hub is open")
G.GameScript:TransitionToNewWorld("startscreenglobe", "franchise")
check(G.nSaveRequests == 0, "closing a world with nothing waiting asks for no save")
G.advance(1)
tHandles.Keeper.store.Set({ inPark = true })
G.advance(10)
check(G.nSaveRequests == 0, "a change in the park isn't saved at once")
G.GameScript:TransitionToNewWorld("franchise", "startscreenglobe")
check(G.nSaveRequests == 1 and G.logHas("store: a profile save asked for (world close: park-close)"), "closing a world asks for a save at once")
G.savePlayer()
check(same(Text.Parse(G.tDisk.BEAST.Closer.P1), { closedAt = "park-close" }), "that save has what the mod stored as the park closed")

-- Closing a world also asks for a save with mods off
G.advance(1)
tHandles.Keeper.store.Set({ late = true })
require("BEAST.FailSafe").Stage("e", "test")
G.GameScript:TransitionToNewWorld("startscreenglobe", "franchise")
check(G.nSaveRequests == 2, "with mods off, closing a world still asks for a save")

-- If the world never goes to none, a quit closes it at the shutdown
game({ keeper() })
G.loadPlayer({})
G.advance(1)
tHandles.Keeper.store.Set({ quitting = true })
G.quit()
check(G.nSaveRequests == 1 and G.logHas("warn BEAST: store: changes waiting at the quit are lost (world close: hub-close, quitting, at shutdown; mods: Keeper)"),
	"at the quit BEAST asks for a save, and warns which mod's change is lost")
G.advance(5)
check(G.nDriven == 0, "BEAST never runs the game's save scheduler itself")

-- A quit first sets the world to none. The game starts no save after that, so waiting changes
-- are lost.
game({ keeper() })
G.loadPlayer({})
G.advance(1)
local oQuitView = { tSent = {} }
oQuitView.TriggerEventAtNextAdvance = function(self, sName, v) self.tSent[#self.tSent + 1] = { sName, v } end
require("BEAST.Store").AttachView(oQuitView, "hub")
tHandles.Keeper.store.Set({ beforeQuit = true })
G.sWorld, G.bNoWorldScript = "", true
G.advance(1)
check(G.nSaveRequests == 1 and G.logHas("warn BEAST: store: changes waiting at the quit are lost (world close: hub-close, quitting; mods: Keeper)")
	and not G.logHas("store: a profile save asked for (world close: hub-close, quitting"),
	"when the world goes to none BEAST asks for a save, and warns which mod's change is lost")
G.advance(3)
check(G.nDriven == 0 and not G.logHas("driven"), "BEAST doesn't run the game's save scheduler then either")
check(next(require("BEAST.Store").State().tViews) == nil, "BEAST forgets every page")
G.savePlayer()
check(G.tDisk.BEAST._last.after == "hub-close" and same(Text.Parse(G.tDisk.BEAST.Keeper.P1), { beforeQuit = true }),
	"a save that still came would have the change")
G.quit()
check(G.nSaveRequests == 1 and G.logHas("world event shutdown (none, quitting)"), "the shutdown then has nothing more to save")

-- A quit from a park does the same
game({ keeper() })
G.loadPlayer({})
G.advance(1)
G.GameScript:TransitionToNewWorld("startscreenglobe", "franchise")
G.sWorld, G.bNoWorldScript = "franchise", false
G.advance(1)
tHandles.Keeper.store.Set({ inPark = true })
local nRequestsBefore = G.nSaveRequests
G.sWorld, G.bNoWorldScript = "", true
G.advance(3)
check(G.nSaveRequests == nRequestsBefore + 1 and G.logHas("warn BEAST: store: changes waiting at the quit are lost (world close: park-close, quitting; mods: Keeper)"),
	"a quit from a park asks for a save, and warns that the change is lost")
G.quit()
G.advance(12)
check(G.nDriven == 0, "BEAST doesn't run the game's save scheduler in a park quit either")

-- RemovePlayer keeps waiting changes, and the profile can load again
nReady = 0
game({ keeper() })
G.loadPlayer({})
tHandles.Keeper.store.Set({ waiting = true })
local tOldPlayer = G.tPlayer
G.removePlayer()
check(tOldPlayer.tData.BEAST.Keeper ~= nil and same(Text.Parse(tOldPlayer.tData.BEAST.Keeper.P1), { waiting = true }),
	"RemovePlayer writes a waiting change to the profile")
check(G.nSaveRequests == 1 and G.logHas("store: RemovePlayer with 1 slots changed since the last save: copied in, and a save asked for"),
	"it also asks for a save, and logs it")
check(select(2, tHandles.Keeper.store.Get()) == "not loaded" and tHandles.Keeper.store.Set({ a = 1 }) == nil and not tHandles.Keeper.store.Ready(),
	"after RemovePlayer the store isn't loaded, and Set is refused")
G.loadPlayer(G.deepCopy(tOldPlayer.tData))
check(same(tHandles.Keeper.store.Get(), { waiting = true }) and nReady == 2, "loading the profile again loads the slot and runs onReady again")
check(G.logHas("store: profile loaded (load 2)"), "the second load is logged")
G.Main.CallOnContent("LoadPlayer", { tData = {} }, { Data = {} })
check(G.logHas("store: LoadPlayer for a second player without RemovePlayer") and same(tHandles.Keeper.store.Get(), { waiting = true }),
	"a second player is ignored while one is loaded")
G.Main.CallOnContent("RemovePlayer", { tData = {} })
check(tHandles.Keeper.store.Ready(), "removing a player BEAST didn't load does nothing")

-- BEAST leaves data that isn't its own alone
local tOtherDisk = {
	BEAST = { Gone = { v = "1", sum = "00000000", n = "2", N = "1", P1 = "{}" }, NotAMod = "x" },
	Settings = { 1, 2, 3 },
}
game({ keeper() })
G.loadPlayer(G.deepCopy(tOtherDisk))
tHandles.Keeper.store.Set({ mine = 1 })
tDisk = G.savePlayer()
check(same(tDisk.BEAST.Gone, tOtherDisk.BEAST.Gone) and tDisk.BEAST.NotAMod == "x" and same(tDisk.Settings, { 1, 2, 3 }),
	"a removed mod's slot, unknown keys and the game's own data stay as they are")

game({ { name = "NoStore", version = "0.1.0", needsBEAST = "0.1" } })
G.loadPlayer({})
check(G.savePlayer().BEAST == nil, "if no mod has a store, BEAST adds nothing to the profile")

game({ keeper() })
G.loadPlayer({ BEAST = "not a table" })
check(G.logHas("tData.BEAST in the profile is a string, not BEAST's; left alone") and not tHandles.Keeper.store.Ready(),
	"if tData.BEAST isn't a table, that is logged and nothing loads")
check(tHandles.Keeper.store.Set({ a = 1 }) == nil and G.savePlayer().BEAST == "not a table", "BEAST never overwrites it")

local nThrowReady = 0
game({ storeMod("Thrower", { onReady = function() nThrowReady = nThrowReady + 1; error("ready boom") end }), keeper() })
nReady = 0
G.loadPlayer({})
check(nThrowReady == 1 and nReady == 1 and G.logHas("Thrower: store onReady failed: "), "an onReady that throws is logged, and the other mods' still run")

-- BEAST Debug shows and copies every slot
game({ keeper(), storeMod("Small", { budget = 100 }) })
G.loadPlayer(G.deepCopy({ BEAST = { Small = "junk", Other = "x" } }))
tHandles.Keeper.store.Set({ shown = "yes" })
Store = require("BEAST.Store")
local Core = require("BEAST.Core")
local sKeeper = Store.Describe(Core.Mod("Keeper"))
check(sKeeper == "v1, 15 of 100,000 characters; at load: empty; not saved yet; 1 sets",
	"BEAST Debug shows a slot's version, size, budget and state: " .. sKeeper)
local sSmall = Store.Describe(Core.Mod("Small"))
check(string.find(sSmall, "at load: set aside: the slot is a string", 1, true) ~= nil and string.find(sSmall, "set aside: first 4 characters", 1, true) ~= nil,
	"for a slot that was set aside, it shows why and the copy's size: " .. sSmall)
G.savePlayer()
local sData = Store.DataText()
check(string.find(sData, "BEAST data: 4 keys under tData.BEAST, ", 1, true) ~= nil and string.find(sData, " characters in all (1048576 tested in the game)", 1, true) ~= nil,
	"Copy BEAST data counts the keys (Keeper, Other, _aside, _last) and the characters: " .. string.sub(sData, 1, 90))
check(string.find(sData, "\nBEAST's last save before this load: none recorded\n", 1, true) ~= nil
	and string.find(sData, "BEAST's last save: start 1, load 1, SavePlayer call 1 that start, after the world event none (BEAST 0.1.0)", 1, true) ~= nil,
	"Copy BEAST data shows the last save, and the last one before this load")

-- BEAST warns when its data passes 1 MB, the most tested in the game
game({ keeper() })
G.loadPlayer({ BEAST = { Other = string.rep("x", 1048576) } })
check(not G.logHas("characters under tData.BEAST"), "exactly 1 MB gives no warning")
tHandles.Keeper.store.Set({ more = "y" })
G.savePlayer()
check(G.logHas("store: 1048600 characters under tData.BEAST (at a save), more than the 1048576 tested in the game"),
	"a save over 1 MB gives a warning (Keeper's record adds 24 characters)")
game({ keeper() })
G.loadPlayer({ BEAST = { Other = string.rep("x", 1048577) } })
check(G.logHas("store: 1048577 characters under tData.BEAST (at load), more than the 1048576"), "loading over 1 MB gives a warning")
check(string.find(sData, "Slot Keeper: v1, 15 characters, checksum ok\n{\"shown\"=\"yes\"}", 1, true) ~= nil, "Copy BEAST data shows a slot's text, and that its checksum is right")
check(string.find(sData, "Set aside Small (first, BEAST 0.1.0): the slot is a string", 1, true) ~= nil, "Copy BEAST data shows the copies that were set aside, and why")
check(string.find(sData, "Slot Other: bad record: the slot is a string", 1, true) ~= nil, "Copy BEAST data shows a key that isn't a record")

-- A page can read and write its mods' slots
local function pageMod(sName, tStore)
	return storeMod(sName, tStore, { hub = { scripts = { "js/mods/" .. string.lower(sName) .. "/main.js" } } })
end
game({ pageMod("Paged", { budget = 50 }), keeper() })
local Swap = require("BEAST.Swap")
local tListed = {}
for _, m in ipairs(Swap.ListFor("hub", "push").mods) do
	tListed[m.name] = m
end
check(tListed.Paged ~= nil and tListed.Paged.store == true and tListed.Keeper == nil, "the page's list says which mods have a store")
local oView = G.ViewWrapper:new()
oView:Init({ sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html" })
Swap.OnReady(oView, "hub")
local function storeMsgs()
	local tOut = {}
	for _, e in ipairs(oView.tSent) do
		if e[1] == "BEAST_Store" then
			tOut[#tOut + 1] = e[2]
		end
	end
	oView.tSent = {}
	return tOut
end
local tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].mod == "Paged" and tMsgs[1].ready == false and tMsgs[1].text == "{}" and tMsgs[1].id == nil,
	"the page then gets the slots of the mods with scripts there, not loaded yet")
check(oView.tListeners.BEAST_StoreSet ~= nil, "BEAST listens for the page's writes")
G.loadPlayer(diskWith("Paged", { dim = true }, 1))
G.advance(1)
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].ready == true and tMsgs[1].text == "{\"dim\"=true}", "the page gets the slot once the profile loads")

oView.tListeners.BEAST_StoreSet[1]("Paged\t7\t{\"n\"=2.5,\"dim\"=false}")
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].id == 7 and tMsgs[1].ok == true and tMsgs[1].why == "" and tMsgs[1].text == "{\"dim\"=false,\"n\"=2.5}",
	"a page's write is answered at once, with Lua's value")
check(same(tHandles.Paged.store.Get(), { dim = false, n = 2.5 }), "Lua reads what the page wrote")
-- The page sends number keys without quotes
oView.tListeners.BEAST_StoreSet[1]("Paged\t12\t{\"byId\"={12=\"Zed\",9007199254740993=\"Fola\"}}")
storeMsgs()
local tById = tHandles.Paged.store.Get().byId
check(tById[12] == "Zed" and tById["12"] == nil and tById[9007199254740993] == "Fola" and math.type(next(tById)) == "integer",
	"number keys from the page stay numbers in Lua, and a 64-bit ID is exact")
tHandles.Paged.store.Set({ dim = false, n = 2.5 })
G.advance(1)
storeMsgs()
oView.tListeners.BEAST_StoreSet[1]("Paged\t8\t{\"long\"=\"" .. string.rep("x", 60) .. "\"}")
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].id == 8 and tMsgs[1].ok == false and string.find(tMsgs[1].why, "over budget", 1, true) ~= nil
	and tMsgs[1].text == "{\"dim\"=false,\"n\"=2.5}", "a refused write is answered with the reason and Lua's value, so the page can tell its mod")
oView.tListeners.BEAST_StoreSet[1]("Paged\t9\t{oops")
tMsgs = storeMsgs()
check(tMsgs[1].ok == false and string.find(tMsgs[1].why, "the page's text doesn't read", 1, true) ~= nil, "text BEAST can't read is refused")
tHandles.Keeper.store.Set({ lua = "kept" })
oView.tListeners.BEAST_StoreSet[1]("Keeper\t10\t{\"from\"=\"the hub page\"}")
oView.tListeners.BEAST_StoreSet[1]("Nobody\t11\t{}")
tMsgs = storeMsgs()
check(#tMsgs == 2 and tMsgs[1].mod == "Keeper" and tMsgs[1].ok == false and tMsgs[1].why == "Keeper has no scripts on the hub page"
	and tMsgs[1].text == "{}" and tMsgs[1].ready == false, "a page can't write for a mod without scripts there, and doesn't get its value")
check(same(tHandles.Keeper.store.Get(), { lua = "kept" }) and G.logHas("store: a write for Keeper from the hub page, where it has no scripts: refused"),
	"that mod's slot doesn't change, and the refusal is logged")
check(tMsgs[2].mod == "Nobody" and tMsgs[2].ok == false and tMsgs[2].why == "no store slot for Nobody",
	"a write for a mod without a slot is refused")
G.advance(1)
storeMsgs()
oView.tListeners.BEAST_StoreSet[1]("garbage")
check(#storeMsgs() == 0 and G.logHas("store: a page write BEAST can't read: garbage"), "a garbled write is logged and gets no answer")

for i = 1, 5 do
	tHandles.Paged.store.Set({ n = i })
end
check(#storeMsgs() == 0, "Lua's changes don't go to the page at once")
G.advance(1)
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].text == "{\"n\"=5}" and tMsgs[1].id == nil, "the page gets them once, in the next frame, with the last value")
tHandles.Keeper.store.Set({ lua = "only" })
G.advance(1)
check(#storeMsgs() == 0, "a mod without scripts on the page sends nothing there")
oView.tListeners.BEAST_Hello[1]()
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].mod == "Paged" and tMsgs[1].ready == true, "a page that asks for the list again gets its slots again")
G.removePlayer()
G.advance(1)
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].ready == false, "after RemovePlayer the page hears that the slot isn't loaded")
check(getmetatable(require("BEAST.Store").State().tViews).__mode == "k", "BEAST doesn't keep closed pages in memory")

-- With mods off, slots load but no mod code runs
local nMigrations, nReadies = 0, 0
local tOldDisk = diskWith("Keeper", { old = true }, 1)
tOldDisk.BEAST.Small = "junk"
local tOldKeeper = G.deepCopy(tOldDisk.BEAST.Keeper)
game({
	keeper({ version = 2, migrate = function(t) nMigrations = nMigrations + 1; t.migrated = true; return t end,
		onReady = function() nReadies = nReadies + 1 end }),
	storeMod("Small", { budget = 100, onReady = function() nReadies = nReadies + 1 end }),
})
require("BEAST.FailSafe").Stage("a", "test: registration threw")
G.loadPlayer(G.deepCopy(tOldDisk))
check(nMigrations == 0 and nReadies == 0, "with mods off, no migrate or onReady runs")
check(G.logHas("store: mods are off: slots loaded and checked, but no migrate or onReady runs, and Sets are refused"), "that is logged")
local sOff = require("BEAST.Store").Describe(require("BEAST.Core").Mod("Keeper"))
check(string.find(sOff, "at load: not migrated: mods are off (data version 1, the mod's 2)", 1, true) ~= nil, "the slot's state says so: " .. sOff)
check(type(G.tPlayer.tData.BEAST._aside.Small) == "table", "a bad slot is still set aside")
local bOffSet, sOffSet = tHandles.Keeper.store.Set({ new = true })
check(bOffSet == nil and sOffSet == "mods are off (BEAST's fail-safe)", "Set is refused: " .. tostring(sOffSet))
tDisk = G.savePlayer()
check(same(tDisk.BEAST.Keeper, tOldKeeper), "the older slot stays unchanged after a save")
game({ keeper({ version = 2, migrate = function(t) nMigrations = nMigrations + 1; t.migrated = true; return t end }) })
G.loadPlayer(G.deepCopy(tDisk))
check(nMigrations == 1 and tHandles.Keeper.store.Get().migrated == true, "the next load with mods on migrates it")

-- The same for a mod skipped after it got its handle
nMigrations, nReadies = 0, 0
G.reset()
tHandles = {}
G.tOverlayRules.GhostUI = { bLoadThrows = true }
G.addPack("StoreMods", G.modPack(function(fnAdd)
	tHandles.Ghost = fnAdd(storeMod("Ghost", { version = 2, migrate = function(t) nMigrations = nMigrations + 1; return t end,
		onReady = function() nReadies = nReadies + 1 end }, { overlay = "Ghost/UI/GhostUI" }))
end))
G.start({ "BEAST", "StoreMods" })
check(require("BEAST.Core").Mod("Ghost").sStatus == "skipped" and type(tHandles.Ghost) == "table", "the mod is skipped after it got its handle")
local tGhostDisk = diskWith("Ghost", { old = true }, 1)
local tGhostRecord = G.deepCopy(tGhostDisk.BEAST.Ghost)
G.loadPlayer(G.deepCopy(tGhostDisk))
local bGhost, sGhost = tHandles.Ghost.store.Set({ a = 1 })
check(nMigrations == 0 and nReadies == 0 and bGhost == nil and sGhost == "the mod was skipped (see BEAST Debug's Mods view)",
	"a skipped mod's migrate and onReady don't run, and Set is refused: " .. tostring(sGhost))
check(string.find(require("BEAST.Store").Describe(require("BEAST.Core").Mod("Ghost")), "at load: not migrated: the mod was skipped", 1, true) ~= nil
	and same(G.savePlayer().BEAST.Ghost, tGhostRecord), "its older slot stays unchanged")

-- With mods off, loading the profile again doesn't run onReady again
nReadies = 0
game({ keeper({ onReady = function() nReadies = nReadies + 1 end }) })
G.loadPlayer({})
require("BEAST.FailSafe").Stage("e", "test")
local tReloadDisk = G.savePlayer()
G.removePlayer()
G.loadPlayer(G.deepCopy(tReloadDisk))
check(nReadies == 1, "with mods off, loading the profile again doesn't run onReady again: " .. nReadies)

-- Each save records the last world event
game({ keeper() })
G.loadPlayer({})
G.advance(1)
tDisk = G.savePlayer()
local tLast = tDisk.BEAST._last
check(type(tLast) == "table" and allStrings(tLast) and tLast.load == "1" and tLast.after == "hub-open" and tLast.beast == "0.1.0",
	"each save records its load, its number and the last world event")
tHandles.Keeper.store.Set({ quitting = true })
G.quit()
tDisk = G.savePlayer()
check(tDisk.BEAST._last.after == "shutdown" and tDisk.BEAST._last.saves == "2", "a save after the quit records \"shutdown\" as the last event")
game({ { name = "NoStore", version = "0.1.0", needsBEAST = "0.1" } })
G.loadPlayer({})
check(G.savePlayer().BEAST == nil, "if no mod has a store, no record is added to the profile")

-- The next load keeps that record until its own first save
game({ keeper() })
G.loadPlayer({})
G.advance(1)
tHandles.Keeper.store.Set({ last = "before the quit" })
G.quit()
local tQuitDisk = G.savePlayer()
check(tQuitDisk.BEAST._last.after == "shutdown" and tQuitDisk.BEAST._last.start == "1", "the quit's save is from start 1, after the shutdown")
game({ keeper() })
G.loadPlayer(G.deepCopy(tQuitDisk))
check(G.logHas("store: the last save before this load: start 1, load 1, SavePlayer call 1 that start, after the world event shutdown (BEAST 0.1.0); this is start 2"),
	"the next load logs that record, and counts itself as start 2")
tHandles.Keeper.store.Set({ last = "after the restart" })
G.advance(QUIET_FRAMES + 1)
local tNextDisk = G.savePlayer()
check(tNextDisk.BEAST._last.after == "hub-open" and tNextDisk.BEAST._last.start == "2", "this start's first save replaces the record")
check(string.find(require("BEAST.Store").DataText(), "\nBEAST's last save before this load: start 1, load 1, SavePlayer call 1 that start, after the world event shutdown", 1, true) ~= nil,
	"Copy BEAST data still shows the old record")
-- Loading the profile again isn't a new start
G.removePlayer()
G.loadPlayer(G.deepCopy(tNextDisk))
check(G.logHas("store: the last save before this load: start 2, load 1,") and G.logHas("; this is start 2"), "loading again in the same start is still start 2")

-- A closed page gets no pushes
local function fakeView()
	local o = { tSent = {} }
	o.TriggerEventAtNextAdvance = function(self, sName, v) self.tSent[#self.tSent + 1] = { sName, v } end
	return o
end
local function sentCount(o)
	local n = #o.tSent
	o.tSent = {}
	return n
end
-- A world change, through a loading screen
local function transition(sOld, sNew, nLoading)
	G.GameScript:TransitionToNewWorld(sOld, sNew)
	G.sWorld, G.bNoWorldScript = "loadingscreen", true
	G.advance(nLoading)
	G.sWorld, G.bNoWorldScript = sNew, false
	G.advance(1)
end
game({ storeMod("Both", {}, { hub = { scripts = { "js/mods/both/hub.js" } }, park = { scripts = { "js/mods/both/park.js" } } }) })
Store = require("BEAST.Store")
G.loadPlayer({})
G.advance(1)
local oHubView, oParkView = fakeView(), fakeView()
Store.AttachView(oHubView, "hub")
transition("startscreenglobe", "franchise", 1)
Store.AttachView(oParkView, "park")
sentCount(oHubView)
sentCount(oParkView)
tHandles.Both.store.Set({ n = 1 })
G.advance(1)
check(sentCount(oHubView) == 1 and sentCount(oParkView) == 1, "both pages get the change while the park is open")
transition("franchise", "startscreenglobe", 1)
tHandles.Both.store.Set({ n = 2 })
G.advance(1)
check(sentCount(oHubView) == 1 and sentCount(oParkView) == 0, "after the park closes, its page gets nothing more")
G.quit()
tHandles.Both.store.Set({ n = 3 })
G.advance(1)
Store.AttachView(fakeView(), "hub")
check(sentCount(oHubView) == 0 and next(Store.State().tViews) == nil and Store.State().bStopped == true,
	"after the shutdown no page gets anything, and none can join")

G.done("test_store")
