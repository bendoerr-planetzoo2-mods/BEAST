-----------------------------------------------------------------------
--  Offline test of FailTest (lab/p1/FailTest; S19 test equipment) with
--  BEAST: the mod needing 0.2 and the mod with a missing overlay are
--  skipped with their reasons; FailOnPage's error is logged and the other
--  mods still get onPage; the hub list holds the four script mods in
--  order, FailHang before FailAfter.
--  Run:  lua.exe tests\test_failtest.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/p1/FailTest/Main/"
G.DIRS[#G.DIRS + 1] = "packs/BEASTDebug/Main/"
local check = G.check

G.reset()
G.tOverlayRules.FailMissingUI = { bLoadThrows = true }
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
check(tStatus.FailOverlay ~= nil and tStatus.FailOverlay.sStatus == "skipped"
	and G.logHas("skipped mod FailOverlay: its overlay FailTest/UI/FailMissingUI failed"), "FailOverlay skipped: its overlay failed")
for _, s in ipairs({ "FailOnPage", "FailHang", "FailThrow", "FailRender", "FailAfter", "BEASTDebug" }) do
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
check(tSkippedNames.FailNeeds ~= nil and tSkippedNames.FailOverlay ~= nil, "both skipped mods on the list, for the loaded-mods line")

G.done("test_failtest")
