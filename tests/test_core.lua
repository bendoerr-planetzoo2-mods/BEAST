-----------------------------------------------------------------------
--  Offline test of BEAST's core (phase 1 plan step 1): booting once,
--  the log ring, registration (spec 4.1, plan 5a) and the version rule
--  (plan 3.9). Run from the repo root:  lua.exe tests\test_core.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
local check = G.check

local function mod(sName, tMore)
	local t = { name = sName, version = "0.1.0", needsBEAST = "0.1" }
	for k, v in pairs(tMore or {}) do
		t[k] = v
	end
	return t
end

local function names(tList)
	local t = {}
	for _, r in ipairs(tList) do
		t[#t + 1] = r.sName
	end
	return table.concat(t, ",")
end

local function beastEntries()
	local n = 0
	for _, v in ipairs(G.contentList()) do
		if v == BEASTState.tEntry then
			n = n + 1
		end
	end
	return n
end

-----------------------------------------------------------------------
-- 1. Packs before and after BEAST both register; BEAST boots once
-----------------------------------------------------------------------
G.reset()
G.addPack("AlphaMod", G.modPack(function(fnAdd) fnAdd(mod("AlphaMod", { version = "1.0.0" })) end))
G.addPack("ZuluMod", G.modPack(function(fnAdd)
	fnAdd(mod("ZuluMod", { version = "0.2", hub = { css = { "css/mods/zulu.css" }, scripts = { "js/mods/zulu/a.js" } },
		park = { scripts = { "js/mods/zulu/b.js" } }, onPage = function() end }))
end))
G.start({ "AlphaMod", "BEAST", "Content0", "ZuluMod" })
local Core = require("BEAST.Core")
check(names(Core.Mods()) == "AlphaMod,ZuluMod", "packs before and after BEAST registered, in list order: " .. names(Core.Mods()))
check(type(api.beast) == "table" and api.beast.version == "0.1.0", "api.beast.version is 0.1.0")
check(Core.VERSION == "0.1.0", "Core.VERSION is 0.1.0")
check(BEASTState.bBooted == true and BEASTState.nRuns == 1, "booted once, file ran once")
check(beastEntries() == 1, "BEAST's entry is in the content list once")
check(G.nExpensive == 0, "no hook returned true (2.41)")
local tZulu = Core.Mods()[2]
check(tZulu.sVersion == "0.2.0" and tZulu.sNeeds == "0.1.0", "versions kept in normal form")
check(tZulu.tHub.tCss[1] == "css/mods/zulu.css" and tZulu.tHub.tScripts[1] == "js/mods/zulu/a.js" and tZulu.tPark.tScripts[1] == "js/mods/zulu/b.js",
	"hub and park lists copied")
check(Core.Mods()[1].tHub == nil and type(tZulu.fnOnPage) == "function", "no hub table when none given; onPage kept")
check(G.logHas("BEAST 0.1.0 booted") and G.logHas("2 mods registered from 2 AddBEASTMod entries: AlphaMod 1.0.0, ZuluMod 0.2.0"),
	"boot and registration logged")

-- Setup called again: registration kept
G.Main.CallOnContent("Setup")
check(#Core.Mods() == 2 and G.logHas("Setup ran again; registration kept"), "a second Setup keeps the registry")

-- the database file and BEAST.Core run again after registration (2.46)
G.rerun("Database.BEASTLuaDatabase")
G.rerun("BEAST.Core")
G.rerun("Database.BEASTLuaDatabase")
check(BEASTState.nRuns == 3 and BEASTState.bBooted and #require("BEAST.Core").Mods() == 2, "file run again: boot and registry kept")
check(G.logHas("database file ran 3 times; boot kept from the first run"), "the extra runs are logged")

-----------------------------------------------------------------------
-- 2. The files run again between AddContentToCall and Setup
-----------------------------------------------------------------------
G.reset()
G.addPack("AlphaMod", G.modPack(function(fnAdd) fnAdd(mod("AlphaMod")) end))
G.start({ "AlphaMod", "BEAST" }, function()
	G.rerun("Database.BEASTLuaDatabase")
	G.rerun("BEAST.Core")
	G.rerun("BEAST.Log")
	require("Database.BEASTLuaDatabase").AddContentToCall(G.contentList())
end)
check(names(require("BEAST.Core").Mods()) == "AlphaMod", "registration works after the files ran again")
check(beastEntries() == 1, "BEAST's entry inserted once even when AddContentToCall runs twice")
check(BEASTState.nRuns == 2, "two runs counted")

-----------------------------------------------------------------------
-- 3. The version rule (3.9; owner 2026-12-03: same major, at least the version)
-----------------------------------------------------------------------
Core = require("BEAST.Core")
local tParse = {
	{ "0.1", "0.1.0" }, { "0.1.0", "0.1.0" }, { "1", "1.0.0" }, { "00.01", "0.1.0" }, { "0.10", "0.10.0" },
	{ "12.0.345", "12.0.345" },
}
for _, c in ipairs(tParse) do
	check(Core.ParseVersion(c[1]) == c[2], "ParseVersion " .. c[1] .. " = " .. c[2])
end
for _, v in ipairs({ "abc", "v0.1", "0.1.x", "", "1.2.3.4", " 0.1", "0.1 ", "0..1", "1.", ".1", "-1", "0.1-beta" }) do
	local s, sWhy = Core.ParseVersion(v)
	check(s == nil and type(sWhy) == "string", "ParseVersion refuses \"" .. v .. "\"")
end
local s, sWhy = Core.ParseVersion(0.2)
check(s == nil and string.find(sWhy, "is a number", 1, true), "ParseVersion refuses the number 0.2: " .. tostring(sWhy))
check(Core.CompareVersions("0.10", "0.9.0") == 1, "0.10 is newer than 0.9.0")
check(Core.CompareVersions("0.9", "0.10") == -1, "0.9 is older than 0.10")
check(Core.CompareVersions("0.1", "0.1.0") == 0, "0.1 equals 0.1.0")
check(Core.CompareVersions("99999999999.0", "99999999998.9") == 1, "large parts compare exactly")
check(Core.CompareVersions("0.1", 0.1) == nil, "a number can't be compared")

local tRule = {
	{ "0.1", nil, nil },
	{ "0.1.0", nil, nil },
	{ "0", nil, nil },
	{ "0.0.9", nil, nil },
	{ "0.1", "0.9.5", nil },
	{ "0.2", nil, "needs BEAST 0.2.0 or a newer 0.x; this is BEAST 0.1.0" },
	{ "0.1.1", nil, "needs BEAST 0.1.1 or a newer 0.x" },
	{ "0.1", "1.0.0", "written for BEAST 0.x; this is BEAST 1.0.0" },
	{ "0.1.0", "1.0.0", "written for BEAST 0.x" },
	{ "1", "1.2.0", nil },
	{ "1.3", "1.2.0", "needs BEAST 1.3.0 or a newer 1.x" },
	{ "1", nil, "needs BEAST 1.0.0 or a newer 1.x; this is BEAST 0.1.0" },
	{ "0.10", "0.9.0", "needs BEAST 0.10.0 or a newer 0.x" },
	{ 0.2, nil, "needsBEAST is a number" },
	{ nil, nil, "needsBEAST is a nil" },
	{ "abc", nil, "needsBEAST \"abc\" is not" },
}
for _, c in ipairs(tRule) do
	local sProblem = Core.VersionProblem(c[1], c[2])
	local sCase = tostring(c[1]) .. " on " .. tostring(c[2] or "0.1.0")
	if c[3] == nil then
		check(sProblem == nil, "loads: " .. sCase .. " (" .. tostring(sProblem) .. ")")
	else
		check(sProblem ~= nil and string.find(sProblem, c[3], 1, true) ~= nil, "refused: " .. sCase .. " -> " .. tostring(sProblem))
	end
end

-----------------------------------------------------------------------
-- 4. Bad tables are skipped and logged; none raises
-----------------------------------------------------------------------
G.reset()
local tBad = {
	{ nil, "AddBEASTMod gave a nil" },
	{ "GeneLensMaster", "AddBEASTMod gave a string" },
	{ {}, "skipped mod ?: name must be" },
	{ mod("has space"), "skipped mod has space: name must be" },
	{ mod("9Lives"), "skipped mod 9Lives: name must be" },
	{ mod("Good"), nil },
	{ mod("Good", { version = "0.2.0" }), "skipped mod Good: a mod named Good is already registered" },
	{ mod("BadVersion", { version = 1 }), "skipped mod BadVersion: version is a number" },
	{ mod("NoNeeds", { needsBEAST = false }), "skipped mod NoNeeds: needsBEAST is a boolean" },
	{ mod("Needs02", { needsBEAST = "0.2" }), "skipped mod Needs02: needs BEAST 0.2.0 or a newer 0.x" },
	{ mod("NeedsNumber", { needsBEAST = 0.2 }), "skipped mod NeedsNumber: needsBEAST is a number" },
	{ mod("BadOnPage", { onPage = "x" }), "skipped mod BadOnPage: onPage is a string" },
	{ mod("BadOverlay", { overlay = 5 }), "skipped mod BadOverlay: overlay is a number" },
	{ mod("BadHub", { hub = "js/x.js" }), "skipped mod BadHub: hub is a string" },
	{ mod("BadScripts", { hub = { scripts = "js/x.js" } }), "skipped mod BadScripts: hub.scripts is a string" },
	{ mod("BadCss", { park = { css = { 1 } } }), "skipped mod BadCss: park.css holds a number" },
	{ mod("GapScripts", { park = { scripts = { [1] = "a.js", [3] = "b.js" } } }), "skipped mod GapScripts: park.scripts is not a list" },
	{ mod("HubTypo", { hub = { script = { "a.js" } } }), "skipped mod HubTypo: hub has an unknown field script" },
	{ setmetatable({}, { __index = function() error("no reading me") end }), "its table couldn't be read" },
	{ mod("UpPath", { hub = { scripts = { "js/../x.js" } } }), "skipped mod UpPath: hub.scripts \"js/../x.js\" is not a js/....js path" },
	{ mod("CssPath", { park = { css = { "mods/x.css" } } }), "skipped mod CssPath: park.css \"mods/x.css\" is not a css/....css path" },
	{ mod("Extra", { depends = {}, priority = 1 }), "unknown AddBEASTMod fields ignored: depends, priority" },
	{ mod("Last"), nil },
}
G.addPack("BadMod", G.modPack(function(fnAdd)
	for _, c in ipairs(tBad) do
		fnAdd(c[1])
	end
end))
local bOk, sErr = pcall(G.start, { "BadMod", "BEAST" })
check(bOk, "bad tables never raise: " .. tostring(sErr))
Core = require("BEAST.Core")
check(names(Core.Mods()) == "Good,Extra,Last", "only the good mods registered: " .. names(Core.Mods()))
check(#Core.Skipped() == 20, "20 skipped: " .. #Core.Skipped())
for _, c in ipairs(tBad) do
	if c[2] ~= nil then
		check(G.logHas(c[2]), "logged: " .. c[2])
	end
end
check(G.logHas("3 mods registered from 1 AddBEASTMod entries") and G.logHas("20 skipped"), "the summary line counts them")

-----------------------------------------------------------------------
-- 5. A mod whose AddBEASTMod throws doesn't stop the packs after it
-----------------------------------------------------------------------
G.reset()
G.addPack("AlphaMod", G.modPack(function(fnAdd) fnAdd(mod("AlphaMod")) end))
G.addPack("BrokenMod", G.modPack(function(fnAdd)
	fnAdd(mod("BrokenFirst"))
	error("broken on purpose")
end))
G.addPack("ZuluMod", G.modPack(function(fnAdd) fnAdd(mod("ZuluMod")) end))
bOk, sErr = pcall(G.start, { "AlphaMod", "BEAST", "BrokenMod", "ZuluMod" })
check(bOk, "a throwing AddBEASTMod doesn't reach the game: " .. tostring(sErr))
check(names(require("BEAST.Core").Mods()) == "AlphaMod,ZuluMod", "the packs after it still register, and what the broken pack added before it threw is dropped: "
	.. names(require("BEAST.Core").Mods()))
check(BEASTState.tModsByName.BrokenFirst == nil, "the dropped mod isn't found by name")
local bSkippedFirst = false
for _, t in ipairs(require("BEAST.Core").Skipped()) do
	if t.sName == "BrokenFirst" and string.find(t.sWhy, "threw after registering it", 1, true) then
		bSkippedFirst = true
	end
end
check(bSkippedFirst, "and listed as skipped, with why")
check(G.logHas("an AddBEASTMod threw") and G.logHas("BrokenFirst registered before the error included") and G.logHas("broken on purpose"), "the throw is logged, naming the dropped mod")

-----------------------------------------------------------------------
-- 6. BEAST.Core fails to load: the game runs as without BEAST
-----------------------------------------------------------------------
G.reset()
package.preload["BEAST.Core"] = function() error("core broken on purpose") end
G.addPack("AlphaMod", G.modPack(function(fnAdd) fnAdd(mod("AlphaMod")) end))
bOk, sErr = pcall(G.start, { "AlphaMod", "BEAST" })
check(bOk, "a broken BEAST.Core never raises into the game: " .. tostring(sErr))
check(api.beast == nil and BEASTState.bBooted == nil, "nothing booted")
check(string.find(tostring(BEASTState.sBootError), "core broken on purpose", 1, true) ~= nil, "the reason is kept: " .. tostring(BEASTState.sBootError))
check(#G.contentList() == 1, "BEAST joined nothing; only the mod's entry is in the list")

-----------------------------------------------------------------------
-- 7. The log ring
-----------------------------------------------------------------------
G.reset()
G.start({ "BEAST" })
local Log = require("BEAST.Log")
local nBefore = Log.Count()
for i = 1, 600 do
	Log.Append("info", "test", "line " .. i)
end
local tAll, nDropped = Log.ReadAll()
check(#tAll == Log.MAX and Log.MAX == 500, "the ring keeps 500")
check(nDropped == nBefore + 100, "drops counted: " .. nDropped)
check(tAll[1].nSeq == nBefore + 101 and tAll[#tAll].nSeq == nBefore + 600 and tAll[#tAll].sText == "line 600", "oldest first, newest last")
local bOrdered = true
for i = 2, #tAll do
	bOrdered = bOrdered and tAll[i].nSeq == tAll[i - 1].nSeq + 1
end
check(bOrdered, "entries in order")
Log.Append("bogus", "test", string.rep("x", 1000))
Log.Append("warn", "a\tsource", "a\tb\nc")
tAll = Log.ReadAll()
local tLong, tCtrl = tAll[#tAll - 1], tAll[#tAll]
check(tLong.sLevel == "info" and #tLong.sText == 400 and string.sub(tLong.sText, -3) == "...", "unknown level -> info; long text capped")
check(tCtrl.sLevel == "warn" and tCtrl.sText == "a b c" and tCtrl.sSource == "a source", "control characters replaced")
G.nTime = 12.5
Log.Append("info", "test", "timed")
check(select(1, Log.ReadAll())[Log.MAX].nTime == 12.5, "entries carry the game time")

-----------------------------------------------------------------------
-- 8. BEAST.Log can't load: each file tries once, and its log() stays quiet
-----------------------------------------------------------------------
G.reset()
G.start({ "BEAST" })
-- a file's log(): the function holding "Log" that the module's own functions lead to, and that variable's index
local function logOf(v, tSeen)
	if type(v) ~= "function" or tSeen[v] then
		return nil
	end
	tSeen[v] = true
	local i = 1
	local sName, u = debug.getupvalue(v, i)
	while sName do
		if sName == "Log" then
			return v, i
		end
		local fn, n = logOf(u, tSeen)
		if fn then
			return fn, n
		end
		i = i + 1
		sName, u = debug.getupvalue(v, i)
	end
end
local nTries = 0
package.loaded["beast.log"], package.loaded["BEAST.Log"] = nil, nil
package.preload["BEAST.Log"] = function()
	nTries = nTries + 1
	error("broken on purpose")
end
for _, sName in ipairs({ "Core", "Dispatcher", "Errors", "FailSafe", "ModPages", "Overlays", "ParkFetch", "Profile", "Settings", "Store", "Swap", "Tick", "World" }) do
	local fn, n
	for _, v in pairs(require("BEAST." .. sName)) do
		fn, n = logOf(v, {})
		if fn then
			break
		end
	end
	check(fn ~= nil, sName .. " has a log()")
	if fn then
		debug.setupvalue(fn, n, nil)
		nTries = 0
		local bOk = pcall(fn, "info", "test", "one") and pcall(fn, "info", "test", "two")
		check(bOk and nTries == 1, sName .. ": two lines with no log: no error, one try (" .. nTries .. ")")
	end
end

G.done("test_core")
