-- Test BEAST Console's Lua: copying the page's text to the clipboard.
--
-- Usage: lua5.3 tests/test_console.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "packs/BEASTConsole/Main/"
local check = G.check

G.reset()
G.start({ "BEAST", "BEASTConsole", "Content0" })
local Core = require("BEAST.Core")
local tRec = Core.Mod("BEASTConsole")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.1.0", "BEAST Console registers with BEAST")
check(tRec.tHub ~= nil and tRec.tHub.tScripts[1] == "js/mods/beastconsole/console.js" and #tRec.tHub.tScripts == 1
	and tRec.tPark == nil, "its console shows on the hub page only")

package.preload["UI.Controllers.FrontEndUI"] = function() return G.subclass(require("UI2.ViewWrapper")) end
local oHub = require("UI.Controllers.FrontEndUI"):new()
oHub:Init({ sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html" })
oHub:_Ready()
check(oHub.tListeners.BEASTConsole_Copy ~= nil, "it listens for its page event")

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
check(sClipboard == sText, "the page's text is copied unchanged")
check(lastResult() == "copied " .. #sText .. " characters", "the page is told the copy worked: " .. tostring(lastResult()))

sClipboard = nil
oHub.tListeners.BEASTConsole_Copy[1](12)
check(sClipboard == nil and lastResult() == "copy failed: the page sent a number, not text", "anything but text isn't copied, and the page is told why")

api.input = { CopyToClipboard = function() error("no clipboard") end }
oHub.tListeners.BEASTConsole_Copy[1]("x")
check(string.find(lastResult() or "", "^copy failed: .*no clipboard") ~= nil, "a clipboard error is caught and reported: " .. tostring(lastResult()))

G.done("test_console")
