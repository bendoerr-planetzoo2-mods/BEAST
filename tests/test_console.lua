-----------------------------------------------------------------------
--  Offline test of BEAST Console's Lua (packs/BEASTConsole; phase 1
--  plan 9.18): it registers through BEAST on the hub page only, and its
--  one page event copies the page's text to the clipboard and answers.
--  Run:  lua.exe tests\test_console.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "packs/BEASTConsole/Main/"
local check = G.check

G.reset()
G.start({ "BEAST", "BEASTConsole", "Content0" })
local Core = require("BEAST.Core")
local tRec = Core.Mod("BEASTConsole")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.1.0", "BEAST Console registered through BEAST")
check(tRec.tHub ~= nil and tRec.tHub.tScripts[1] == "js/mods/beastconsole/console.js" and #tRec.tHub.tScripts == 1
	and tRec.tPark == nil, "its console on the hub page only (2.74)")

package.preload["UI.Controllers.FrontEndUI"] = function() return G.subclass(require("UI2.ViewWrapper")) end
local oHub = require("UI.Controllers.FrontEndUI"):new()
oHub:Init({ sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html" })
oHub:_Ready()
check(oHub.tListeners.BEASTConsole_Copy ~= nil, "its page event registered in onPage")

local function lastResult()
	local s = nil
	for _, e in ipairs(oHub.tSent) do
		if e[1] == "BEASTConsole_CopyResult" then
			s = e[2]
		end
	end
	return s
end

local sClipboard = nil
api.input = { CopyToClipboard = function(s) sClipboard = s end }
local sText = "BEAST Console 0.1.0: 2 lines\n1.00\t> 1+1\n\t2"
oHub.tListeners.BEASTConsole_Copy[1](sText)
check(sClipboard == sText, "the page's text copied as it is")
check(lastResult() == "copied " .. #sText .. " characters", "the page hears the result: " .. tostring(lastResult()))

sClipboard = nil
oHub.tListeners.BEASTConsole_Copy[1](12)
check(sClipboard == nil and lastResult() == "copy failed: the page sent a number, not text", "not text: nothing copied, and why")

api.input = { CopyToClipboard = function() error("no clipboard") end }
oHub.tListeners.BEASTConsole_Copy[1]("x")
check(string.find(lastResult() or "", "^copy failed: .*no clipboard") ~= nil, "a clipboard error is caught and reported: " .. tostring(lastResult()))

G.done("test_console")
