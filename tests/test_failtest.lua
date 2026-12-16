-- Test FailTest: its mods fail on purpose, and the other mods keep running.
--
-- Usage: lua5.3 tests/test_failtest.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/FailTest/Main/"
G.DIRS[#G.DIRS + 1] = "packs/BEASTDebug/Main/"
local check = G.check

-- The game module that FailHook and FailAround both hook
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
	"FailNeeds is skipped because it needs BEAST 0.2.0 (" .. tostring(tNeeds and tNeeds.sWhy) .. ")")
check(tStatus.FailOddUI ~= nil and tStatus.FailOddUI.sStatus == "skipped" and G.tOverlays.FailOtherUI == nil, "FailOddUI is skipped, and its overlay is never loaded")
check(tStatus.FailGonePack ~= nil and tStatus.FailGonePack.sStatus == "skipped" and G.tOverlays.FailGoneUI == nil, "FailGonePack is skipped, and its overlay is never loaded")
for _, s in ipairs({ "FailOnPage", "FailHang", "FailThrow", "FailRender", "FailAfter", "BEASTDebug",
	"FailHook", "FailAround", "FailTick", "FailBudget", "FailCorrupt", "FailMigrate" }) do
	check(tStatus[s] ~= nil and tStatus[s].sStatus == "ready", s .. " is ready")
end

package.preload["UI.Controllers.FrontEndUI"] = function() return G.subclass(require("UI2.ViewWrapper")) end
local oHub = require("UI.Controllers.FrontEndUI"):new()
oHub:Init({ sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html" })
oHub:_Ready()
check(G.logHas("onPage (hub) failed: ") and G.logHas("FailOnPage: a deliberate error in onPage"), "FailOnPage's error is logged")
check(oHub.tListeners.BEASTDebug_Get ~= nil, "the other mods' onPage still ran")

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
check(table.concat(tNames, ",") == "FailHang,FailThrow,FailRender,FailAfter", "the hub page lists the mods in order, FailHang first: " .. table.concat(tNames, ","))
local tSkippedNames = {}
for _, t in ipairs(tList and tList.skipped or {}) do
	tSkippedNames[t.name] = t.why
end
check(tSkippedNames.FailNeeds ~= nil, "the page's list has the skipped mod")

-- Broken hooks, ticks and stores don't stop the game
G.loadPlayer({})
G.advance(1)
check(G.logHas("FailBudget: store Set refused: over budget: ") or G.logHas("store Set refused: over budget: "),
	"FailBudget's value is over its budget, so it is refused and logged")

local ModeHelper = require("GameHelpers.ModeHelper")
for _ = 1, 4 do
	ModeHelper.Advance()
end
check(nAdvance == 4, "the game's function runs on every call, even when an around throws first: " .. nAdvance)
check(G.logHas("FailHook's hook on GameHelpers.ModeHelper.Advance switched off after 3 errors")
	and G.logHas("FailAround's hook on GameHelpers.ModeHelper.Advance switched off after 3 errors"),
	"FailHook and FailAround are switched off after 3 errors")
check(G.logHas("FailHook: a deliberate error in a before hook") and G.logHas("FailAround: a deliberate error before fnNext"),
	"their errors are logged")

-- Each timer read adds 0.1 ms, which puts FailTick over twice its budget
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
	"FailTick is switched off for going over twice its budget: " .. tostring(tTick and tTick.nCalls) .. " calls")

-- The world change breaks FailCorrupt's checksum and gives FailMigrate a version 1 record
G.savePlayer()
check(type(G.tDisk.BEAST.FailCorrupt) == "table" and G.tDisk.BEAST.FailMigrate == nil, "the first save has FailCorrupt's record but not FailMigrate's")
G.GameScript:TransitionToNewWorld("startscreenglobe", "franchise")
check(G.logHas("FailCorrupt: broke my record's checksum on purpose") or G.logHas("broke my record's checksum on purpose"),
	"FailCorrupt broke its own checksum")
check(G.logHas("planted a version 1 record"), "FailMigrate added an old record")
G.savePlayer()
local tDisk = G.deepCopy(G.tDisk)
check(tDisk.BEAST.FailMigrate ~= nil and tDisk.BEAST.FailMigrate.v == "1", "the second save has both records")

-- On the next start, BEAST sets both bad slots aside and the mods start empty
G.reset()
modeHelper()
G.start({ "BEAST", "FailTest", "BEASTDebug" })
G.loadPlayer(tDisk)
check(G.logHas("store: slot set aside as the first copy") and G.logHas("checksum"),
	"FailCorrupt's slot is set aside for its checksum")
check(G.logHas("FailMigrate: a deliberate error in migrate"), "FailMigrate's error is logged")
local tAside = G.tPlayer.tData.BEAST._aside or {}
check(tAside.FailCorrupt ~= nil and tAside.FailMigrate ~= nil, "both slots are set aside, so Copy BEAST data can still copy them")
check(require("BEAST.Core").Mods()[1] ~= nil and G.logHas("FailBudget") , "BEAST still starts")

G.done("test_failtest")
