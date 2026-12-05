-----------------------------------------------------------------------
--  Offline test of the store (phase 2 plan step 4, 3.12, 3.13, G6; spec
--  4.12): the text form (Lilith's integers, floats and mixed keys; 3.0 a
--  float, deviation 9.4), a round trip through the profile across a
--  restart, parts, budgets, set-aside copies (the first and the newest,
--  Kitten), migrations, paced saves and the save at a world close,
--  RemovePlayer with a change waiting (Old Man), handles (A can't reach
--  B), the order of the packs' LoadPlayer hooks, other keys left alone,
--  and what BEAST Debug shows and copies.
--  The profile is the stand-in's (standins.lua G.loadPlayer, G.savePlayer,
--  G.removePlayer): G.tDisk is what a save wrote; a restart is a new
--  game started on it.
--  Run from the repo root:  lua.exe tests\test_store.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
local check = G.check

local tHandles = {}
local QUIET_FRAMES = 60 * 4  -- Store.QUIET s at 60 frames a second; checked against Store.QUIET below

local function storeMod(sName, tStore, tMore)
	local t = { name = sName, version = "0.1.0", needsBEAST = "0.1", store = tStore }
	for k, v in pairs(tMore or {}) do
		t[k] = v
	end
	return t
end

-- a game start with these mods; each one's handle in tHandles (false: skipped)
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

-----------------------------------------------------------------------
-- 1. The text form (BEAST.StoreText)
-----------------------------------------------------------------------
game({})
local Text = require("BEAST.StoreText")

check(Text.Serialise({ b = 1, a = 2 }) == "{\"a\"=2,\"b\"=1}", "string keys in byte order: " .. tostring(Text.Serialise({ b = 1, a = 2 })))
local tA, tB = {}, {}
tA.x, tA.y, tA[3], tA[1], tA.list = 1, "two", true, false, { 5, 6 }
tB.list, tB[1], tB[3], tB.y, tB.x = { 5, 6 }, false, true, "two", 1
check(Text.Serialise(tA) == Text.Serialise(tB) and Text.Checksum(Text.Serialise(tA)) == Text.Checksum(Text.Serialise(tB)),
	"the same table filled in another order gives the same text and checksum")
local tMixed = { [2] = "b", [1] = "a", z = true, [1.5] = 0, a = false }
local sMixed = Text.Serialise(tMixed)
check(sMixed == "{1=\"a\",1.5=0,2=\"b\",\"a\"=false,\"z\"=true}", "number keys first, in numeric order, then string keys (Lilith): " .. tostring(sMixed))
check(Text.Serialise(tMixed) == sMixed, "and the same every time")

local nBig = 9007199254740993 -- 2^53 + 1: not exact as a double
local tNums = { id = nBig, max = math.maxinteger, min = math.mininteger, f = 0.07, h = 2.5, n = -1.25, tiny = 1e-07, whole = 3.0, huge = 1e20, neg0 = -3.0 }
local sNums = Text.Serialise(tNums)
check(string.find(sNums, "\"id\"=9007199254740993", 1, true) ~= nil, "an integer is written as %d (Lilith): " .. sNums)
check(string.find(sNums, "\"whole\"=3.0", 1, true) ~= nil and string.find(sNums, "\"neg0\"=-3.0", 1, true) ~= nil,
	"a whole-number float gets .0 (deviation 9.4)")
local tBack = Text.Parse(sNums)
check(same(tBack, tNums), "integers, floats and fractions read back exactly, each its own type")
check(math.type(tBack.id) == "integer" and tBack.id == nBig and math.type(tBack.whole) == "float" and math.type(tBack.huge) == "float",
	"a 64-bit id stays an integer; 3.0 and 1e20 stay floats")

local sOdd = "quote \" back \\ newline \n nul \0 del \127 high \200\255 tab \t end"
local sOddText = Text.Serialise({ [sOdd] = sOdd })
check(not string.find(sOddText, "[^\32-\126]"), "the text is printable ASCII (X11's kind): " .. sOddText)
check(same(Text.Parse(sOddText), { [sOdd] = sOdd }), "quotes, backslashes, control and high bytes read back, in keys and values")

local tShared = { 1 }
check(Text.Serialise({ a = tShared, b = tShared }) == "{\"a\"={1=1},\"b\"={1=1}}", "a table met twice, not inside itself, is written twice")

local function refused(v, sPart, sWhat)
	local s, sWhy = Text.Serialise(v)
	check(s == nil and type(sWhy) == "string" and string.find(sWhy, sPart, 1, true) ~= nil, sWhat .. ": " .. tostring(sWhy))
end
local tSelf = {}
tSelf.inner = { back = tSelf }
refused({ f = print }, "a function can't be stored (at f)", "a function is refused, with where")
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
check(Text.Parse(Text.Serialise(tOk)) ~= nil, "nesting to MAX_DEPTH reads back")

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
	"the checksum is 32-bit FNV-1a (its test values)")
check(Text.Checksum(string.rep("ab", 5000)) ~= Text.Checksum(string.rep("ab", 4999) .. "ba"), "the checksum reads across its chunks")

-----------------------------------------------------------------------
-- 2. A round trip through the profile, across a restart
-----------------------------------------------------------------------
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
check(type(h) == "table" and type(h.store) == "table" and type(h.store.Get) == "function", "fnAdd returns the mod's handle, with its store (3.13)")
local v, sWhy = h.store.Get()
check(v == nil and sWhy == "not loaded", "Get before LoadPlayer: nil, \"not loaded\"")
local bSet, sWhySet = h.store.Set({ a = 1 })
check(bSet == nil and sWhySet == "not loaded" and G.logHas("Keeper: store Set refused: not loaded"), "Set before LoadPlayer is refused and logged")
check(h.store.Ready() == false, "Ready is false before LoadPlayer")
local tEarly = { tData = {} }
G.Main.CallOnContent("SavePlayer", tEarly, {})
check(tEarly.tData.BEAST == nil, "a save before LoadPlayer writes nothing")

G.loadPlayer({})
check(h.store.Ready() == true and same(h.store.Get(), {}) and nReady == 1 and same(tReadyGot, {}),
	"an empty profile: Ready, Get gives {}, onReady ran once with {}")
local tValue = { fraction = 0.07, half = 2.5, whole = 3.0, id = nBig, name = "Fola", list = { 10, 20, 30 }, on = true, [7] = "seven" }
check(h.store.Set(tValue) == true, "Set takes the table")
tValue.name = "changed after Set"
check(h.store.Get().name == "Fola", "Set stored a copy: a later change to the mod's table isn't in the slot")
local tGot = h.store.Get()
tGot.name = "changed after Get"
check(h.store.Get().name == "Fola", "Get gives a fresh copy each time")
local tDisk = G.savePlayer()
local tRecord = tDisk.BEAST and tDisk.BEAST.Keeper
check(type(tRecord) == "table" and allStrings(tRecord) and tRecord.v == "1" and tRecord.N == "1" and #tRecord.sum == 8
	and tRecord.n == tostring(#tRecord.P1), "the slot is a record of strings, X11's shape: v, sum, n, N, P1")
check(not string.find(tRecord.P1, "[^\32-\126]"), "the stored text is printable ASCII")

nReady = 0
game({ keeper() })
G.loadPlayer(G.deepCopy(tDisk))
local tLoaded = tHandles.Keeper.store.Get()
tValue.name = "Fola"
check(same(tLoaded, tValue), "after a restart the slot reads back exactly")
check(math.type(tLoaded.fraction) == "float" and tLoaded.fraction == 0.07, "a fractional value")
check(math.type(tLoaded.whole) == "float", "3.0 comes back a float (deviation 9.4)")
check(math.type(tLoaded.id) == "integer" and tLoaded.id == nBig, "a 64-bit integer id comes back exact")
check(nReady == 1 and same(tReadyGot, tValue), "onReady got the loaded table")
check(G.logHas("store: profile loaded (load 1): 1 slots"), "the load is logged")

-- the game's own LoadPlayer after BEAST's: BEAST reads the loader's data
game({ keeper() })
G.bMainPlayerLast = true
G.loadPlayer(G.deepCopy(tDisk))
check(same(tHandles.Keeper.store.Get(), tValue), "BEAST reads the loader's data, whichever pack's LoadPlayer runs first")
tHandles.Keeper.store.Set({ after = true })
check(G.savePlayer().BEAST.Keeper ~= nil and same(tHandles.Keeper.store.Get(), { after = true }) and G.tDisk.BEAST.Keeper.n == tostring(#"{\"after\"=true}"),
	"and its save lands in the table the game saves")

-----------------------------------------------------------------------
-- 3. Parts, budgets, bad registrations
-----------------------------------------------------------------------
game({ keeper() })
G.loadPlayer({})
local sLong = string.rep("0123456789", 7000)
check(tHandles.Keeper.store.Set({ s = sLong }) == true, "a slot over 65,535 characters is taken within its budget")
tDisk = G.savePlayer()
tRecord = tDisk.BEAST.Keeper
local nParts = tonumber(tRecord.N)
local bPartsOk = nParts == math.ceil(tonumber(tRecord.n) / 4000)
for i = 1, nParts do
	bPartsOk = bPartsOk and #tRecord["P" .. i] <= 4000
end
check(bPartsOk and nParts == 18, "it is stored in parts of at most 4,000 characters: " .. tostring(tRecord.N))
game({ keeper() })
G.loadPlayer(G.deepCopy(tDisk))
check(tHandles.Keeper.store.Get().s == sLong, "and reads back whole after a restart")

game({ storeMod("Small", { budget = 100 }) })
G.loadPlayer({})
local hSmall = tHandles.Small
check(hSmall.store.Set({ s = "short" }) == true, "within budget: taken")
local bOver, sOver = hSmall.store.Set({ s = string.rep("x", 200) })
check(bOver == nil and sOver == "over budget: 208 characters, the budget is 100", "over budget: refused, with the size: " .. tostring(sOver))
check(hSmall.store.Get().s == "short" and G.logHas("Small: store Set refused: over budget"), "the slot keeps its value; the refusal is logged")
for _ = 1, 5 do
	hSmall.store.Set({ f = print })
end
local nLogged = select(2, string.gsub(G.logText(), "Small: store Set refused", ""))
check(nLogged == 3 and require("BEAST.Core").Mod("Small").tStore.nRefused == 6, "refusals: the first 3 logged, every one counted: " .. nLogged)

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
check(tHandles._aside == false and G.logHas("skipped mod _aside: name must"), "a mod named _aside is refused (_ names are BEAST's, 3.12)")
check(tHandles.Huge == false and G.logHas("skipped mod Huge: store's budget must be a whole number of characters from 1 to 262144"), "a budget over the most is refused")
check(tHandles.Typo == false and G.logHas("store has a field BEAST doesn't know: budgett"), "an unknown store field is refused")
check(tHandles.Text == false and G.logHas("skipped mod Text: store is a string, not a table"), "a store that isn't a table is refused")
check(tHandles.BadMigrate == false and tHandles.BadVersion == false and tHandles.BadReady == false, "bad migrate, version and onReady are refused")
check(type(tHandles.Fine) == "table" and require("BEAST.Core").Mod("Fine").tStore.nBudget == 4000
	and math.type(require("BEAST.Core").Mod("Fine").tStore.nBudget) == "integer", "a budget written 4e3 is taken as 4000")
check(type(tHandles.NoStore) == "table" and tHandles.NoStore.store == nil, "a mod without a store gets a handle without one")

-----------------------------------------------------------------------
-- 4. Handles: A can't reach B; . and :; a dropped mod's handle
-----------------------------------------------------------------------
game({ storeMod("Alpha", {}), storeMod("Beta", {}) })
G.loadPlayer({})
local hA, hB = tHandles.Alpha, tHandles.Beta
hB.store.Set({ mine = "beta" })
hA.store.Set({ x = 1 }, "Beta")
check(same(hB.store.Get(), { mine = "beta" }) and same(hA.store.Get(), { x = 1 }), "A's handle writes A's slot only, whatever else it is given")
check(hA.store:Set({ y = 2 }) == true and same(hA.store:Get(), { y = 2 }), "the handle works called with : too")
local bNil, sNil = hA.store:Set()
check(bNil == nil and sNil == "Set takes a table, not a nil", "Set() with nothing is refused, not the handle stored")
tDisk = G.savePlayer()
check(same(Text.Parse(tDisk.BEAST.Alpha.P1), { y = 2 }) and same(Text.Parse(tDisk.BEAST.Beta.P1), { mine = "beta" }), "each slot under its own mod's name")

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
	"a mod its pack dropped (AddBEASTMod threw after it) has a handle that refuses")
check(G.savePlayer().BEAST == nil, "and nothing of it is saved")

-----------------------------------------------------------------------
-- 5. Bad slots set aside: the first and the newest (Kitten)
-----------------------------------------------------------------------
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
check(same(tHandles.Keeper.store.Get(), {}) and tHandles.Keeper.store.Ready(), "a bad checksum: the mod starts empty")
check(G.logHas("Keeper: store: slot set aside as the first copy") and G.logHas("its checksum is"), "it is reported, with why")
local tAside = G.tPlayer.tData.BEAST._aside.Keeper
check(same(tAside.first.record, tBad1) and tAside.first.why ~= nil and tAside.newest == nil and G.tPlayer.tData.BEAST.Keeper == nil,
	"the bad slot is moved, unchanged, to _aside as the first copy")
check(G.nSaveRequests == 0, "no save asked for at once")
G.advance(QUIET_FRAMES + 1)
check(G.nSaveRequests == 1, "the move is saved once things are quiet")
tHandles.Keeper.store.Set({ round = 2 })
tDisk = corrupt(G.savePlayer(), "Keeper")
check(same(tDisk.BEAST._aside.Keeper.first.record, tBad1), "a save keeps the set-aside copy")
local tBad2 = G.deepCopy(tDisk.BEAST.Keeper)
game({ keeper() })
G.loadPlayer(tDisk)
tAside = G.tPlayer.tData.BEAST._aside.Keeper
check(same(tAside.first.record, tBad1) and same(tAside.newest.record, tBad2), "a second bad slot: the newest copy, the first kept")
tHandles.Keeper.store.Set({ round = 3 })
tDisk = corrupt(G.savePlayer(), "Keeper", "{not even close")
local tBad3 = G.deepCopy(tDisk.BEAST.Keeper)
game({ keeper() })
G.loadPlayer(tDisk)
tAside = G.tPlayer.tData.BEAST._aside.Keeper
check(same(tAside.first.record, tBad1) and same(tAside.newest.record, tBad3) and not same(tAside.newest.record, tBad2),
	"a third bad slot keeps the first and the newest; never more than two")
local Store = require("BEAST.Store")
local sDescribe = Store.Describe(require("BEAST.Core").Mod("Keeper"))
check(string.find(sDescribe, "set aside: first ", 1, true) ~= nil and string.find(sDescribe, "newest ", 1, true) ~= nil,
	"BEAST Debug shows the set-aside copies' sizes: " .. sDescribe)

-- other bad records
local function badLoad(tRecordIn, sReason, sWhat)
	game({ keeper() })
	G.loadPlayer({ BEAST = { Keeper = tRecordIn } })
	local tMine = G.tPlayer.tData.BEAST._aside and G.tPlayer.tData.BEAST._aside.Keeper
	check(type(tMine) == "table" and same(tMine.first.record, tRecordIn) and string.find(tMine.first.why, sReason, 1, true) ~= nil,
		sWhat .. ": set aside, unchanged: " .. tostring(tMine and tMine.first.why))
end
badLoad("junk", "the slot is a string", "a slot that isn't a table")
badLoad({ v = "1", n = "2", N = "1", P1 = "{}" }, "missing", "a record without its checksum")
badLoad({ v = "1", sum = Text.Checksum("{}"), n = "3", N = "1", P1 = "{}" }, "the record says 3", "a length that doesn't match")
badLoad({ v = "1", sum = Text.Checksum("{}"), n = "2", N = "2", P1 = "{}" }, "part 2 of 2 is a nil", "a missing part")
badLoad({ v = "1", sum = Text.Checksum("{x}"), n = "3", N = "1", P1 = "{x}" }, "its text doesn't read", "text that doesn't read")
badLoad({ v = "1", sum = Text.Checksum("{}"), n = "2", N = "5000", P1 = "{}" }, "claims 5000 parts", "a record claiming too many parts")

-- _aside that isn't BEAST's: the bad slot stays where it is, and is never written over
game({ keeper() })
local tWeird = { BEAST = { Keeper = "junk", _aside = "someone else's" } }
G.loadPlayer(tWeird)
local bWeird, sWeird = tHandles.Keeper.store.Set({ a = 1 })
check(G.logHas("can't be set aside") and bWeird == nil and string.find(sWeird, "couldn't be set aside", 1, true) ~= nil,
	"the slot can't be set aside: logged, and Set is refused, not taken in memory only (Kitten on #24): " .. tostring(sWeird))
check(same(tHandles.Keeper.store.Get(), {}), "Get gives the empty slot")
local sWeirdState = require("BEAST.Store").Describe(require("BEAST.Core").Mod("Keeper"))
check(string.find(sWeirdState, "at load: bad, left in place (not saved over): the slot is a string", 1, true) ~= nil
	and not G.logHas("1 set aside"), "BEAST Debug says it was left in place, not set aside (Kitten on #24): " .. sWeirdState)
tDisk = G.savePlayer()
check(tDisk.BEAST.Keeper == "junk" and tDisk.BEAST._aside == "someone else's", "and the bad slot is never written over")

-----------------------------------------------------------------------
-- 6. Versions and migrations
-----------------------------------------------------------------------
local function diskWith(sMod, tStored, nVersion)
	local sText = Text.Serialise(tStored)
	return { BEAST = { [sMod] = { v = tostring(nVersion), sum = Text.Checksum(sText), n = tostring(#sText), N = "1", P1 = sText } } }
end

local tSeen = nil
game({ keeper({ version = 2, migrate = function(t, nFrom, nTo) tSeen = { nFrom, nTo }; t.added = "in 2"; return t end }) })
G.loadPlayer(diskWith("Keeper", { old = true }, 1))
check(same(tHandles.Keeper.store.Get(), { old = true, added = "in 2" }) and same(tSeen, { 1, 2 }), "an older version is migrated (from, to)")
check(G.logHas("store: slot migrated from data version 1 to 2"), "the migration is logged")
check(same(tReadyGot, { old = true, added = "in 2" }), "onReady gets the migrated table")
local tPre = G.tPlayer.tData.BEAST._aside.Keeper.premigrate
local tPreWant = diskWith("Keeper", { old = true }, 1).BEAST.Keeper
check(type(tPre) == "table" and tPre.from == "1" and same(tPre.record, tPreWant) and allStrings({ from = tPre.from, beast = tPre.beast }),
	"the record from before the migration is kept, unchanged, in _aside (Kitten on #24)")
local sPreDescribe = require("BEAST.Store").Describe(require("BEAST.Core").Mod("Keeper"))
check(string.find(sPreDescribe, "kept from before the migration from v1: ", 1, true) ~= nil, "BEAST Debug shows it: " .. sPreDescribe)
tDisk = G.savePlayer()
check(tDisk.BEAST.Keeper.v == "2", "and it is saved as the new version")
check(same(tDisk.BEAST._aside.Keeper.premigrate.record, tPreWant) and tDisk.BEAST._aside.Keeper.first == nil,
	"the save keeps the pre-migration record, not counted as a set-aside copy")
check(string.find(require("BEAST.Store").DataText(), "Before migration Keeper (from v1, BEAST 0.1.0): v1, ", 1, true) ~= nil,
	"Copy BEAST data copies it")
-- the next migration replaces it
game({ keeper({ version = 3, migrate = function(t) t.three = true; return t end }) })
G.loadPlayer(G.deepCopy(tDisk))
tPre = G.tPlayer.tData.BEAST._aside.Keeper.premigrate
check(tPre.from == "2" and same(tPre.record, tDisk.BEAST.Keeper), "the next migration replaces it with its own starting record")

local tOld = diskWith("Keeper", { old = true }, 1)
local tOldRecord = G.deepCopy(tOld.BEAST.Keeper)
game({ keeper({ version = 2, migrate = function() error("migration boom") end }) })
G.loadPlayer(tOld)
local tMine = G.tPlayer.tData.BEAST._aside.Keeper
check(same(tHandles.Keeper.store.Get(), {}) and same(tMine.first.record, tOldRecord) and string.find(tMine.first.why, "migration boom", 1, true),
	"a migration that throws: set aside untouched, the mod starts empty (Lilith M6)")
game({ keeper({ version = 2, migrate = function() return "not a table" end }) })
G.loadPlayer(diskWith("Keeper", { old = true }, 1))
check(string.find(G.tPlayer.tData.BEAST._aside.Keeper.first.why, "returned a string", 1, true), "a migration that returns no table: set aside")
game({ keeper({ version = 2 }) })
G.loadPlayer(diskWith("Keeper", { old = true }, 1))
check(string.find(G.tPlayer.tData.BEAST._aside.Keeper.first.why, "has no migrate", 1, true), "an older version and no migrate: set aside")
game({ keeper({ version = 1 }) })
G.loadPlayer(diskWith("Keeper", { new = true }, 3))
check(string.find(G.tPlayer.tData.BEAST._aside.Keeper.first.why, "newer than the mod's 1", 1, true), "a newer version (the mod downgraded): set aside")
game({ storeMod("Small", { budget = 20, version = 2, migrate = function(t) t.pad = string.rep("x", 50); return t end }) })
G.loadPlayer(diskWith("Small", { a = 1 }, 1))
check(string.find(G.tPlayer.tData.BEAST._aside.Small.first.why, "over the budget of 20", 1, true), "migrated data over budget: set aside")

-----------------------------------------------------------------------
-- 7. Paced saves (4.12d): one for a burst, at most 30 s, unchanged Sets
-----------------------------------------------------------------------
check(QUIET_FRAMES == 60 * Store.QUIET and Store.MAX_WAIT == 30 and Store.RETRY == 30, "the waits are 4.12d's: 4 s quiet, at most 30 s")
game({ keeper() })
G.loadPlayer({})
G.advance(1)
h = tHandles.Keeper
for i = 1, 50 do
	h.store.Set({ n = i })
end
G.advance(QUIET_FRAMES - 2)
check(G.nSaveRequests == 0, "no save while changes may go on")
G.advance(3)
check(G.nSaveRequests == 1 and G.logHas("store: a profile save asked for (changes stopped for 4 s)"), "one save for a burst of 50 changes, once they stop for 4 s")
G.savePlayer()
G.advance(60 * 60)
check(G.nSaveRequests == 1, "and none after the save came")
check(same(Text.Parse(G.tDisk.BEAST.Keeper.P1), { n = 50 }), "the save has the last change")

for i = 1, 40 do
	h.store.Set({ tick = i })
	G.advance(60)
end
check(G.nSaveRequests == 2 and G.logHas("(changes for 30 s)"), "changes every second: one save at 30 s, not one per change: " .. G.nSaveRequests)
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
check(G.nSaveRequests == nAsked + 1 and G.logHas("no profile save came 30 s after the last ask"), "no save came: asked again after 30 s")

-- a request made between the ask and the save doesn't bring another save
h.store.Set({ fresh = 2 })
G.advance(QUIET_FRAMES + 1)
h.store.Set({ fresh = 3 })
G.savePlayer()
nAsked = G.nSaveRequests
G.advance(60 * 40)
check(G.nSaveRequests == nAsked and same(Text.Parse(G.tDisk.BEAST.Keeper.P1), { fresh = 3 }), "a change the save already carried asks for nothing more")

-- the save request throws: logged, the game goes on
G.bSaveThrows = true
h.store.Set({ fresh = 4 })
G.advance(QUIET_FRAMES + 1)
check(G.logHas("store: RequestSaveMainPlayer failed (changes stopped for 4 s): "), "a throwing save request is logged")
G.bSaveThrows = false

-- no clock: paced by frames
game({ keeper() })
G.loadPlayer({})
G.bNoClock = true
tHandles.Keeper.store.Set({ a = 1 })
G.advance(QUIET_FRAMES + 1)
check(G.nSaveRequests == 1 and G.logHas("store saves are paced by frames"), "without the clock, saves are paced by frames, logged")

-- no require every frame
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
check(nRequires == 0, "the store's frame check calls require " .. nRequires .. " times in ten frames")

-----------------------------------------------------------------------
-- 8. A save at every world close, after the mods' close handlers
-----------------------------------------------------------------------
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
check(G.nSaveRequests == 0, "a world close with nothing waiting asks for no save")
G.advance(1)
tHandles.Keeper.store.Set({ inPark = true })
G.advance(10)
check(G.nSaveRequests == 0, "a change in the park waits for quiet")
G.GameScript:TransitionToNewWorld("franchise", "startscreenglobe")
check(G.nSaveRequests == 1 and G.logHas("store: a profile save asked for (world close: park-close)"), "a world close asks for a save at once")
G.savePlayer()
check(same(Text.Parse(G.tDisk.BEAST.Closer.P1), { closedAt = "park-close" }), "a change made in a mod's close handler is in that save")

-- mods off (a fail-safe stage): the store still saves at a close
G.advance(1)
tHandles.Keeper.store.Set({ late = true })
require("BEAST.FailSafe").Stage("e", "test")
G.GameScript:TransitionToNewWorld("startscreenglobe", "franchise")
check(G.nSaveRequests == 2, "with mods off, the store still saves at a world close")

-- the quit: its closes come first, then shutdown
game({ keeper() })
G.loadPlayer({})
G.advance(1)
tHandles.Keeper.store.Set({ quitting = true })
G.quit()
check(G.nSaveRequests == 1 and G.logHas("(world close: hub-close, quitting, at shutdown)"), "the quit's world close asks for a save (the fallback at OnPrepareToShutdown)")
G.advance(5)
check(G.nDriven == 0 and not G.logHas("store: the save driven at once"),
	"the fallback inside OnPrepareToShutdown only asks: no save is started in the exit window (Kitten on #29)")

-- the quit's first sign (2.83; plan deviation 9.7): the world goes to none, outside a switch.
-- The closes come then, with the save asked for, while the game still saves; every page view goes
game({ keeper() })
G.loadPlayer({})
G.advance(1)
local oQuitView = { tSent = {} }
oQuitView.TriggerEventAtNextAdvance = function(self, sName, v) self.tSent[#self.tSent + 1] = { sName, v } end
require("BEAST.Store").AttachView(oQuitView, "hub")
tHandles.Keeper.store.Set({ beforeQuit = true })
G.sWorld, G.bNoWorldScript = "", true
G.advance(1)
check(G.nSaveRequests == 1 and G.logHas("store: a profile save asked for (world close: hub-close, quitting)"),
	"the world goes to none: the hub closes and the save is asked for at once (S20 Q5's fix)")
check(G.nDriven >= 1 and G.logHas("store: the save driven at once (world close: hub-close, quitting): no save started yet"),
	"and driven: the game's scheduler step is called at once; here no save started (logged)")
local nDrivenThen = G.nDriven
G.advance(3)
check(G.nDriven == nDrivenThen + 3, "while the change waits, the scheduler step is called every frame")
check(next(require("BEAST.Store").State().tViews) == nil, "every page view is dropped then")
G.savePlayer()
check(G.tDisk.BEAST._last.after == "hub-close" and same(Text.Parse(G.tDisk.BEAST.Keeper.P1), { beforeQuit = true }),
	"a save then carries the change, after the quit's close")
nDrivenThen = G.nDriven
G.advance(30)
check(G.nDriven == nDrivenThen, "once nothing waits, the step isn't called any more")
G.quit()
check(G.nSaveRequests == 1 and G.logHas("world event shutdown (none, quitting)"), "OnPrepareToShutdown then sends only shutdown; nothing more to save")

-- a none-close whose save never starts, then the quit: the drive stops at OnPrepareToShutdown (Kitten on #29)
game({ keeper() })
G.loadPlayer({})
G.advance(1)
tHandles.Keeper.store.Set({ neverSaved = true })
G.sWorld, G.bNoWorldScript = "", true
G.advance(3)
check(G.nDriven >= 3, "the save never starts: the step is called every frame in the none window")
G.quit()
local nDrivenAtQuit = G.nDriven
G.advance(12)
check(G.nDriven == nDrivenAtQuit, "after OnPrepareToShutdown it isn't called again, though the change still waits: "
	.. nDrivenAtQuit .. " then " .. G.nDriven)
-- and if BeforeShutdown fails before it sends shutdown, the drive stops all the same
game({ keeper() })
G.loadPlayer({})
G.advance(1)
tHandles.Keeper.store.Set({ neverSaved = true })
G.sWorld, G.bNoWorldScript = "", true
G.advance(2)
require("BEAST.World").State().tSent = nil
G.quit()
local nDrivenAtBrokenQuit = G.nDriven
G.advance(12)
check(G.logHas("world closes failed before the quit") and G.nDriven == nDrivenAtBrokenQuit,
	"a BeforeShutdown that throws before shutdown: the drive stops anyway (World marks the start first)")

-- a scheduler that starts the save at once (api.gamesave.lua _TryFulfilSaveRequests): the quit's
-- change is in a save before the world-none frame ends, after the close; a park quit's close too
game({ keeper() })
G.loadPlayer({})
G.advance(1)
G.GameScript:TransitionToNewWorld("startscreenglobe", "franchise")
G.sWorld, G.bNoWorldScript = "franchise", false
G.advance(1)
tHandles.Keeper.store.Set({ inPark = true })
G.bDriveSaves = true
local nSavesBefore = G.nSaves
G.sWorld, G.bNoWorldScript = "", true
G.advance(1)
check(G.nSaves == nSavesBefore + 1 and G.logHas("store: the save driven at once (world close: park-close, quitting): a save started (SavePlayer ran)"),
	"a park quit: the park closes and its save runs in the same frame")
check(G.tDisk.BEAST._last.after == "park-close" and same(Text.Parse(G.tDisk.BEAST.Keeper.P1), { inPark = true }),
	"the save holds the change, after the quit's park-close (what the next start would read)")

-----------------------------------------------------------------------
-- 9. RemovePlayer, and loading again (Old Man)
-----------------------------------------------------------------------
nReady = 0
game({ keeper() })
G.loadPlayer({})
tHandles.Keeper.store.Set({ waiting = true })
local tOldPlayer = G.tPlayer
G.removePlayer()
check(tOldPlayer.tData.BEAST.Keeper ~= nil and same(Text.Parse(tOldPlayer.tData.BEAST.Keeper.P1), { waiting = true }),
	"RemovePlayer with a change waiting: copied in")
check(G.nSaveRequests == 1 and G.logHas("store: RemovePlayer with 1 slots changed since the last save: copied in, and a save asked for"),
	"and a save asked for, logged")
check(select(2, tHandles.Keeper.store.Get()) == "not loaded" and tHandles.Keeper.store.Set({ a = 1 }) == nil and not tHandles.Keeper.store.Ready(),
	"after RemovePlayer: not loaded; Set refused")
G.loadPlayer(G.deepCopy(tOldPlayer.tData))
check(same(tHandles.Keeper.store.Get(), { waiting = true }) and nReady == 2, "LoadPlayer again: the slot loads again, onReady runs again")
check(G.logHas("store: profile loaded (load 2)"), "the second load is logged")
G.Main.CallOnContent("LoadPlayer", { tData = {} }, { Data = {} })
check(G.logHas("store: LoadPlayer for a second player without RemovePlayer") and same(tHandles.Keeper.store.Get(), { waiting = true }),
	"a LoadPlayer for another player while one is loaded is ignored")
G.Main.CallOnContent("RemovePlayer", { tData = {} })
check(tHandles.Keeper.store.Ready(), "and so is RemovePlayer for a player BEAST didn't load")

-----------------------------------------------------------------------
-- 10. Other keys left alone; nothing written without stores; a bad area
-----------------------------------------------------------------------
local tOtherDisk = {
	BEAST = { Gone = { v = "1", sum = "00000000", n = "2", N = "1", P1 = "{}" }, NotAMod = "x" },
	Settings = { 1, 2, 3 },
}
game({ keeper() })
G.loadPlayer(G.deepCopy(tOtherDisk))
tHandles.Keeper.store.Set({ mine = 1 })
tDisk = G.savePlayer()
check(same(tDisk.BEAST.Gone, tOtherDisk.BEAST.Gone) and tDisk.BEAST.NotAMod == "x" and same(tDisk.Settings, { 1, 2, 3 }),
	"a removed mod's slot, unknown keys and the game's own data are left alone (4.12j)")

game({ { name = "NoStore", version = "0.1.0", needsBEAST = "0.1" } })
G.loadPlayer({})
check(G.savePlayer().BEAST == nil, "with no store in use, tData.BEAST isn't made")

game({ keeper() })
G.loadPlayer({ BEAST = "not a table" })
check(G.logHas("tData.BEAST in the profile is a string, not BEAST's; left alone") and not tHandles.Keeper.store.Ready(),
	"a tData.BEAST that isn't a table: logged, the stores stay unloaded")
check(tHandles.Keeper.store.Set({ a = 1 }) == nil and G.savePlayer().BEAST == "not a table", "and it is never written over")

local nThrowReady = 0
game({ storeMod("Thrower", { onReady = function() nThrowReady = nThrowReady + 1; error("ready boom") end }), keeper() })
nReady = 0
G.loadPlayer({})
check(nThrowReady == 1 and nReady == 1 and G.logHas("Thrower: store onReady failed: "), "an onReady that throws is logged; the other mods' run")

-----------------------------------------------------------------------
-- 11. What BEAST Debug shows and copies
-----------------------------------------------------------------------
game({ keeper(), storeMod("Small", { budget = 100 }) })
G.loadPlayer(G.deepCopy({ BEAST = { Small = "junk", Other = "x" } }))
tHandles.Keeper.store.Set({ shown = "yes" })
Store = require("BEAST.Store")
local Core = require("BEAST.Core")
local sKeeper = Store.Describe(Core.Mod("Keeper"))
check(sKeeper == "v1, 15 of 100,000 characters; at load: empty; not saved yet; 1 sets",
	"a slot's line: version, size of budget, state at load, sets: " .. sKeeper)
local sSmall = Store.Describe(Core.Mod("Small"))
check(string.find(sSmall, "at load: set aside: the slot is a string", 1, true) ~= nil and string.find(sSmall, "set aside: first 4 characters", 1, true) ~= nil,
	"a set-aside slot's line names why and the copy's size: " .. sSmall)
G.savePlayer()
local sData = Store.DataText()
check(string.find(sData, "BEAST data: 4 keys under tData.BEAST, ", 1, true) ~= nil and string.find(sData, " characters in all (X11 proved 1048576)", 1, true) ~= nil,
	"Copy BEAST data counts the keys (Keeper, Other, _aside, _last) and the characters in all: " .. string.sub(sData, 1, 90))
check(string.find(sData, "\nBEAST's last save before this load: none recorded\n", 1, true) ~= nil
	and string.find(sData, "BEAST's last save: start 1, load 1, SavePlayer call 1 that start, after the world event none (BEAST 0.1.0)", 1, true) ~= nil,
	"Copy BEAST data shows the last save before this load, and BEAST's last save")

-- the total under tData.BEAST: a warning past the 1 MB X11 proved (Kitten on #24)
game({ keeper() })
G.loadPlayer({ BEAST = { Other = string.rep("x", 1048576) } })
check(not G.logHas("characters under tData.BEAST"), "exactly 1 MB: no warning")
tHandles.Keeper.store.Set({ more = "y" })
G.savePlayer()
check(G.logHas("store: 1048600 characters under tData.BEAST (at a save), past the 1048576 X11 proved (S5)"),
	"past it at a save: a warning (the record's 24 characters: v, sum, n, N, P1)")
game({ keeper() })
G.loadPlayer({ BEAST = { Other = string.rep("x", 1048577) } })
check(G.logHas("store: 1048577 characters under tData.BEAST (at load), past the 1048576"), "past it at load: a warning")
check(string.find(sData, "Slot Keeper: v1, 15 characters, checksum ok\n{\"shown\"=\"yes\"}", 1, true) ~= nil, "a slot's text, checked")
check(string.find(sData, "Set aside Small (first, BEAST 0.1.0): the slot is a string", 1, true) ~= nil, "set-aside copies, with why")
check(string.find(sData, "Slot Other: bad record: the slot is a string", 1, true) ~= nil, "a key that isn't a record is shown as it is")

-----------------------------------------------------------------------
-- 12. The page store: a page gets its mods' slots, writes, and answers
-----------------------------------------------------------------------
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
	"after the list, the page gets its mods' slots (only mods with scripts there): not loaded yet")
check(oView.tListeners.BEAST_StoreSet ~= nil, "the page's writes are listened for")
G.loadPlayer(diskWith("Paged", { dim = true }, 1))
G.advance(1)
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].ready == true and tMsgs[1].text == "{\"dim\"=true}", "once the profile loads, the slot is pushed")

oView.tListeners.BEAST_StoreSet[1]("Paged\t7\t{\"n\"=2.5,\"dim\"=false}")
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].id == 7 and tMsgs[1].ok == true and tMsgs[1].why == "" and tMsgs[1].text == "{\"dim\"=false,\"n\"=2.5}",
	"a page write is taken and answered at once with Lua's value, in BEAST's order")
check(same(tHandles.Paged.store.Get(), { dim = false, n = 2.5 }), "Lua's Get sees the page's write")
-- the page writes Lua's number keys back bare (storecore.js, Kitten on #25): Lua keeps them numbers
oView.tListeners.BEAST_StoreSet[1]("Paged\t12\t{\"byId\"={12=\"Zed\",9007199254740993=\"Fola\"}}")
storeMsgs()
local tById = tHandles.Paged.store.Get().byId
check(tById[12] == "Zed" and tById["12"] == nil and tById[9007199254740993] == "Fola" and math.type(next(tById)) == "integer",
	"number keys from the page stay integer keys in Lua, a 64-bit id key exact")
tHandles.Paged.store.Set({ dim = false, n = 2.5 })
G.advance(1)
storeMsgs()
oView.tListeners.BEAST_StoreSet[1]("Paged\t8\t{\"long\"=\"" .. string.rep("x", 60) .. "\"}")
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].id == 8 and tMsgs[1].ok == false and string.find(tMsgs[1].why, "over budget", 1, true) ~= nil
	and tMsgs[1].text == "{\"dim\"=false,\"n\"=2.5}", "a refused write is answered with why and Lua's value, so the page can tell its mod (Old Man)")
oView.tListeners.BEAST_StoreSet[1]("Paged\t9\t{oops")
tMsgs = storeMsgs()
check(tMsgs[1].ok == false and string.find(tMsgs[1].why, "the page's text doesn't read", 1, true) ~= nil, "text that doesn't read is refused")
tHandles.Keeper.store.Set({ lua = "kept" })
oView.tListeners.BEAST_StoreSet[1]("Keeper\t10\t{\"from\"=\"the hub page\"}")
oView.tListeners.BEAST_StoreSet[1]("Nobody\t11\t{}")
tMsgs = storeMsgs()
check(#tMsgs == 2 and tMsgs[1].mod == "Keeper" and tMsgs[1].ok == false and tMsgs[1].why == "Keeper has no scripts on the hub page"
	and tMsgs[1].text == "{}" and tMsgs[1].ready == false, "a write for a mod with no scripts on this page is refused, its value not sent (Kitten on #25)")
check(same(tHandles.Keeper.store.Get(), { lua = "kept" }) and G.logHas("store: a write for Keeper from the hub page, where it has no scripts: refused"),
	"its slot is untouched, and the refusal is logged")
check(tMsgs[2].mod == "Nobody" and tMsgs[2].ok == false and tMsgs[2].why == "no store slot for Nobody",
	"a write for a mod without a slot is answered, refused")
G.advance(1)
storeMsgs()
oView.tListeners.BEAST_StoreSet[1]("garbage")
check(#storeMsgs() == 0 and G.logHas("store: a page write that isn't one: garbage"), "a write that isn't one is logged, unanswered")

for i = 1, 5 do
	tHandles.Paged.store.Set({ n = i })
end
check(#storeMsgs() == 0, "Lua's Sets aren't pushed at once")
G.advance(1)
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].text == "{\"n\"=5}" and tMsgs[1].id == nil, "they are pushed once, the next frame, with the last value")
tHandles.Keeper.store.Set({ lua = "only" })
G.advance(1)
check(#storeMsgs() == 0, "a mod with no script on the page pushes nothing there")
oView.tListeners.BEAST_Hello[1]()
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].mod == "Paged" and tMsgs[1].ready == true, "a page asking for the list again gets its slots again")
G.removePlayer()
G.advance(1)
tMsgs = storeMsgs()
check(#tMsgs == 1 and tMsgs[1].ready == false, "RemovePlayer: the page hears the slot isn't loaded")
check(getmetatable(require("BEAST.Store").State().tViews).__mode == "k", "views are held weakly (4.18)")

-----------------------------------------------------------------------
-- 13. Review point A (Kitten on #27): mods off; BEAST's last save
-----------------------------------------------------------------------
-- mods off (a fail-safe stage before LoadPlayer, as stages a and b): slots
-- load and are checked, but no mod code runs and no mod write is taken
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
check(nMigrations == 0 and nReadies == 0, "mods off: no migrate and no onReady runs (Kitten on #27)")
check(G.logHas("store: mods are off (4.18): slots loaded and checked, but no migrate or onReady runs, and Sets are refused"), "logged once at the load")
local sOff = require("BEAST.Store").Describe(require("BEAST.Core").Mod("Keeper"))
check(string.find(sOff, "at load: not migrated: mods are off (data version 1, the mod's 2)", 1, true) ~= nil, "the slot's state says so: " .. sOff)
check(type(G.tPlayer.tData.BEAST._aside.Small) == "table", "a bad slot is still set aside (BEAST's own work, no mod code)")
local bOffSet, sOffSet = tHandles.Keeper.store.Set({ new = true })
check(bOffSet == nil and sOffSet == "mods are off (BEAST's fail-safe, 4.18)", "Set is refused: " .. tostring(sOffSet))
tDisk = G.savePlayer()
check(same(tDisk.BEAST.Keeper, tOldKeeper), "the older slot is left in place, unread and unchanged, after a save")
game({ keeper({ version = 2, migrate = function(t) nMigrations = nMigrations + 1; t.migrated = true; return t end }) })
G.loadPlayer(G.deepCopy(tDisk))
check(nMigrations == 1 and tHandles.Keeper.store.Get().migrated == true, "the next load with mods on migrates it")

-- a mod skipped after fnAdd gave it its handle (its overlay fails at start): no store code, no writes (Old Man on #27)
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
	"a skipped mod: no migrate, no onReady, Set refused: " .. tostring(sGhost))
check(string.find(require("BEAST.Store").Describe(require("BEAST.Core").Mod("Ghost")), "at load: not migrated: the mod was skipped", 1, true) ~= nil
	and same(G.savePlayer().BEAST.Ghost, tGhostRecord), "its older slot stays in place, unread and unchanged")

-- mods off, then the game loads the profile again: onReady doesn't run again (Old Man on #27)
nReadies = 0
game({ keeper({ onReady = function() nReadies = nReadies + 1 end }) })
G.loadPlayer({})
require("BEAST.FailSafe").Stage("e", "test")
local tReloadDisk = G.savePlayer()
G.removePlayer()
G.loadPlayer(G.deepCopy(tReloadDisk))
check(nReadies == 1, "after mods off, a reload runs no onReady: " .. nReadies)

-- BEAST's own record of each save: the last world event it had sent
game({ keeper() })
G.loadPlayer({})
G.advance(1)
tDisk = G.savePlayer()
local tLast = tDisk.BEAST._last
check(type(tLast) == "table" and allStrings(tLast) and tLast.load == "1" and tLast.after == "hub-open" and tLast.beast == "0.1.0",
	"each save writes BEAST's _last, strings only: load, saves, the last world event")
tHandles.Keeper.store.Set({ quitting = true })
G.quit()
tDisk = G.savePlayer()
check(tDisk.BEAST._last.after == "shutdown" and tDisk.BEAST._last.saves == "2", "a save after the quit's world events says after = shutdown")
game({ { name = "NoStore", version = "0.1.0", needsBEAST = "0.1" } })
G.loadPlayer({})
check(G.savePlayer().BEAST == nil, "no mod uses the store: no _last, nothing added to the profile")

-- the record the quit's save wrote is kept at the next load, before that start's own saves replace it (Old Man on #27)
game({ keeper() })
G.loadPlayer({})
G.advance(1)
tHandles.Keeper.store.Set({ last = "before the quit" })
G.quit()
local tQuitDisk = G.savePlayer()
check(tQuitDisk.BEAST._last.after == "shutdown" and tQuitDisk.BEAST._last.start == "1", "the quit's save: start 1, after shutdown")
game({ keeper() })
G.loadPlayer(G.deepCopy(tQuitDisk))
check(G.logHas("store: the last save before this load: start 1, load 1, SavePlayer call 1 that start, after the world event shutdown (BEAST 0.1.0); this is start 2"),
	"the next load logs the kept record, once, and counts this start on from it")
tHandles.Keeper.store.Set({ last = "after the restart" })
G.advance(QUIET_FRAMES + 1)
local tNextDisk = G.savePlayer()
check(tNextDisk.BEAST._last.after == "hub-open" and tNextDisk.BEAST._last.start == "2", "this start's first save replaces the record on disk (start 2)")
check(string.find(require("BEAST.Store").DataText(), "\nBEAST's last save before this load: start 1, load 1, SavePlayer call 1 that start, after the world event shutdown", 1, true) ~= nil,
	"Copy BEAST data still shows the kept record after that save")
-- a profile reload in the same start keeps the start count
G.removePlayer()
G.loadPlayer(G.deepCopy(tNextDisk))
check(G.logHas("store: the last save before this load: start 2, load 1,") and G.logHas("; this is start 2"), "a reload in the same start: still start 2")

-- page views that may be gone get no pushes (Lilith on #27): a park's at its close, all at shutdown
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
-- a full world change through a loading screen (as test_world.lua)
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
check(sentCount(oHubView) == 1 and sentCount(oParkView) == 1, "both pages get the push while the park is open")
transition("franchise", "startscreenglobe", 1)
tHandles.Both.store.Set({ n = 2 })
G.advance(1)
check(sentCount(oHubView) == 1 and sentCount(oParkView) == 0, "after park-close, the park's page gets nothing more")
G.quit()
tHandles.Both.store.Set({ n = 3 })
G.advance(1)
Store.AttachView(fakeView(), "hub")
check(sentCount(oHubView) == 0 and next(Store.State().tViews) == nil and Store.State().bStopped == true,
	"after shutdown, no page gets a push and none attaches")

G.done("test_store")
