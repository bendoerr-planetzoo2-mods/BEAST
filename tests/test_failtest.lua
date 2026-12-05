-----------------------------------------------------------------------
--  Offline test of FailTest (lab/p1/FailTest; S19 test equipment) with
--  BEAST: the mod needing 0.2 is skipped with its reason; FailOnPage's error is logged and the other
--  mods still get onPage; the hub list holds the four script mods in
--  order, FailHang before FailAfter.
--  Run:  lua.exe tests\test_failtest.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/p1/FailTest/Main/"
G.DIRS[#G.DIRS + 1] = "packs/BEASTDebug/Main/"
local check = G.check

-- the game module FailHook and FailAround hook (loaded before mods, as in a park)
local nAdvance = 0
local function modeHelper()
	package.loaded["gamehelpers.modehelper"] = {
		Advance = function() nAdvance = nAdvance + 1 end,
		SetModes = function() end,
	}
end

G.reset()
modeHelper()
G.start({ "BEAST", "FailTest", "BEASTDebug" })
local Core = require("BEAST.Core")

local tStatus = {}
for _, r in ipairs(Core.Mods()) do
	tStatus[r.sName] = r
end
local tSkipped = {}
for _, r in ipairs(Core.Skipped()) do
	tSkipped[r.sName] = r
end
local tNeeds = tSkipped.FailNeeds or tStatus.FailNeeds
check(tNeeds ~= nil and (tNeeds.sStatus == nil or tNeeds.sStatus == "skipped") and string.find(tNeeds.sWhy or "", "needs BEAST 0.2.0", 1, true) ~= nil,
	"FailNeeds skipped: needs BEAST 0.2.0 (" .. tostring(tNeeds and tNeeds.sWhy) .. ")")
check(tStatus.FailOddUI ~= nil and tStatus.FailOddUI.sStatus == "skipped" and G.tOverlays.FailOtherUI == nil, "FailOddUI skipped, its overlay never asked for")
check(tStatus.FailGonePack ~= nil and tStatus.FailGonePack.sStatus == "skipped" and G.tOverlays.FailGoneUI == nil, "FailGonePack skipped, its overlay never asked for")
for _, s in ipairs({ "FailOnPage", "FailHang", "FailThrow", "FailRender", "FailAfter", "BEASTDebug",
	"FailHook", "FailAround", "FailTick", "FailBudget", "FailCorrupt", "FailMigrate" }) do
	check(tStatus[s] ~= nil and tStatus[s].sStatus == "ready", s .. " ready")
end

package.preload["UI.Controllers.FrontEndUI"] = function() return G.subclass(require("UI2.ViewWrapper")) end
local oHub = require("UI.Controllers.FrontEndUI"):new()
oHub:Init({ sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html" })
oHub:_Ready()
check(G.logHas("onPage (hub) failed: ") and G.logHas("FailOnPage: a deliberate error in onPage"), "FailOnPage's error logged")
check(oHub.tListeners.BEASTDebug_Get ~= nil, "the other mods' onPage still ran (BEAST Debug's page events)")

local tList = nil
for _, e in ipairs(oHub.tSent) do
	if e[1] == "BEAST_List" then
		tList = e[2]
	end
end
local tNames = {}
for _, m in ipairs(tList and tList.mods or {}) do
	if string.find(m.name, "^Fail") then
		tNames[#tNames + 1] = m.name
	end
end
check(table.concat(tNames, ",") == "FailHang,FailThrow,FailRender,FailAfter", "hub list: the script mods in order, FailHang first: " .. table.concat(tNames, ","))
local tSkippedNames = {}
for _, t in ipairs(tList and tList.skipped or {}) do
	tSkippedNames[t.name] = t.why
end
check(tSkippedNames.FailNeeds ~= nil, "the skipped mod on the list, for the loaded-mods line")

-----------------------------------------------------------------------
-- FailTest 0.2 (phase 2 plan step 9): hooks, a tick, the store
-----------------------------------------------------------------------
-- a run: the profile loads; the hub opens
G.loadPlayer({})
G.advance(1)
check(G.logHas("FailBudget: store Set refused: over budget: ") or G.logHas("store Set refused: over budget: "),
	"FailBudget: its Set over budget refused and logged")

-- the hooked function: FailHook's before and FailAround's around throw; the game's function runs every time
local ModeHelper = require("GameHelpers.ModeHelper")
for _ = 1, 4 do
	ModeHelper.Advance()
end
check(nAdvance == 4, "the game's function ran on every call, with an around that throws before fnNext: " .. nAdvance)
check(G.logHas("FailHook's hook on GameHelpers.ModeHelper.Advance switched off after 3 errors")
	and G.logHas("FailAround's hook on GameHelpers.ModeHelper.Advance switched off after 3 errors"),
	"FailHook and FailAround switched off after 3 errors")
check(G.logHas("FailHook: a deliberate error in a before hook") and G.logHas("FailAround: a deliberate error before fnNext"),
	"their errors logged")

-- the tick: three times its budget (the stand-in timer moves 0.1 ms a read)
G.nPerfStep = 0.1
G.advance(40)
G.nPerfStep = 0
local tTick = nil
for _, t in ipairs(require("BEAST.Tick").Status()) do
	if t.sMod == "FailTick" then
		tTick = t
	end
end
check(tTick ~= nil and tTick.bOff and G.logHas("FailTick") and G.logHas("tick switched off for this run: over twice its budget of 0.15 ms"),
	"FailTick switched off for overruns: " .. tostring(tTick and tTick.nCalls) .. " calls")

-- FailCorrupt and FailMigrate: a save puts FailCorrupt's record in the profile; a world change breaks its
-- checksum and plants FailMigrate's version 1 record; the next save writes both
G.savePlayer()
check(type(G.tDisk.BEAST.FailCorrupt) == "table" and G.tDisk.BEAST.FailMigrate == nil, "the first save: FailCorrupt's record, no FailMigrate yet")
G.GameScript:TransitionToNewWorld("startscreenglobe", "franchise")
check(G.logHas("FailCorrupt: broke my record's checksum on purpose") or G.logHas("broke my record's checksum on purpose"),
	"FailCorrupt broke its checksum")
check(G.logHas("planted a version 1 record"), "FailMigrate planted its record")
G.savePlayer()
local tDisk = G.deepCopy(G.tDisk)
check(tDisk.BEAST.FailMigrate ~= nil and tDisk.BEAST.FailMigrate.v == "1", "both on disk")

-- the next start: both slots set aside and reported; the mods start empty; the game's other mods unharmed
G.reset()
modeHelper()
G.start({ "BEAST", "FailTest", "BEASTDebug" })
G.loadPlayer(tDisk)
check(G.logHas("store: slot set aside as the first copy") and G.logHas("checksum"),
	"FailCorrupt's slot set aside for its checksum")
check(G.logHas("FailMigrate: a deliberate error in migrate"), "FailMigrate's migrate error logged")
local tAside = G.tPlayer.tData.BEAST._aside or {}
check(tAside.FailCorrupt ~= nil and tAside.FailMigrate ~= nil, "both set aside, kept for Copy BEAST data")
check(require("BEAST.Core").Mods()[1] ~= nil and G.logHas("FailBudget") , "the start goes on")

G.done("test_failtest")
