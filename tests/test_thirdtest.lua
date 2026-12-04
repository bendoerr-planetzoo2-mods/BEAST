-----------------------------------------------------------------------
--  Offline test of ThirdTest (lab/p1/ThirdTest; plan 9.4) with BEAST:
--  it registers, its overlay loads, it is on both pages' lists, and its
--  onPage registers a page event that answers.
--  Run:  lua.exe tests\test_thirdtest.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/p1/ThirdTest/Main/"
local check = G.check

G.reset()
ThirdTestState = nil
G.start({ "BEAST", "ThirdTest" })
local Core = require("BEAST.Core")
local tRec = Core.Mod("ThirdTest")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.2.0", "ThirdTest registered and ready")
check(G.tOverlays.ThirdTestUI and G.tOverlays.ThirdTestUI.bMapped, "its overlay mapped")

package.preload["UI.Controllers.FrontEndUI"] = function() return G.subclass(require("UI2.ViewWrapper")) end
local oHub = require("UI.Controllers.FrontEndUI"):new()
oHub:Init({ sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html" })
oHub:_Ready()
local tList = nil
for _, e in ipairs(oHub.tSent) do
	if e[1] == "BEAST_List" then
		tList = e[2]
	end
end
check(tList ~= nil and #tList.mods == 1 and tList.mods[1].name == "ThirdTest"
	and tList.mods[1].scripts[1] == "js/mods/thirdtest/hub.js" and tList.mods[1].css[1] == "css/mods/thirdtest.css", "on the hub list")
check(ThirdTestState.nOnPage == 1 and oHub.tListeners.ThirdTest_Ping ~= nil, "onPage ran once and registered its page event")
oHub.tListeners.ThirdTest_Ping[1]("hub")
local sPong = nil
for _, e in ipairs(oHub.tSent) do
	if e[1] == "ThirdTest_Pong" then
		sPong = e[2]
	end
end
check(sPong == "pong 1 from Lua on the hub page (onPage call 1)", "the page event answers: " .. tostring(sPong))

-- the S17 "Copy BEAST log" button: the log to the clipboard through Lua
local sClipboard = nil
api.input = { CopyToClipboard = function(s) sClipboard = s end }
oHub.tListeners.ThirdTest_CopyLog[1]("hub")
local sResult = nil
for _, e in ipairs(oHub.tSent) do
	if e[1] == "ThirdTest_CopyResult" then
		sResult = e[2]
	end
end
check(type(sClipboard) == "string" and string.find(sClipboard, "^BEAST log copied by ThirdTest at ") ~= nil
	and string.find(sClipboard, "\tinfo\tBEAST\tBEAST 0.1.0 booted", 1, true) ~= nil, "the log is on the clipboard, one tab-separated line per entry")
check(sResult ~= nil and string.find(sResult, "^copied %d+ log lines") ~= nil, "the page hears the result: " .. tostring(sResult))

G.done("test_thirdtest")
