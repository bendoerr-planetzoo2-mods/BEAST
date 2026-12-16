-- Test PageTest: each page's ping comes back as a pong.
--
-- Usage: lua5.3 tests/test_pagetest.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/PageTest/Main/"
local check = G.check

G.reset()
PageTestState = nil
G.start({ "BEAST", "PageTest" })
local Core = require("BEAST.Core")
local tRec = Core.Mod("PageTest")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.2.0", "PageTest is registered and ready")
check(G.tOverlays.PageTestUI and G.tOverlays.PageTestUI.bMapped, "its overlay is mapped")
local tList = require("BEAST.Swap").ListFor("hub", "push")
check(#tList.mods == 1 and tList.mods[1].scripts[1] == "js/mods/pagetest/hub.js", "the hub page's list has its hub script")
check(#tList.mods[1].pages == 2 and tList.mods[1].pages[1].title == "PageTest - One" and tList.mods[1].pages[2].name == "Two",
	"the hub page's list has its two hub pages")
local tParkList = require("BEAST.Swap").ListFor("park", "push")
check(#tParkList.mods == 1 and tParkList.mods[1].scripts[1] == "js/mods/pagetest/park.js", "the park page's list has its park script")
check(#tParkList.mods[1].pages == 1 and tParkList.mods[1].pages[1].name == "Zoo" and tParkList.mods[1].pages[1].where == "park",
	"the park page's list has its park page")

-- The hub page
package.preload["UI.Controllers.FrontEndUI"] = function() return G.subclass(require("UI2.ViewWrapper")) end
local o = require("UI.Controllers.FrontEndUI"):new()
o:Init({ sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html" })
o:_Ready()
for _, fn in ipairs(o.tListeners.BEAST_PageEvent or {}) do
	fn("PageTest\tTwo\tping\tTwo-1")
end
local tPong = nil
for _, e in ipairs(o.tSent) do
	if e[1] == "BEAST_Page" then
		tPong = e[2]
	end
end
check(tPong ~= nil and tPong.page == "Two" and tPong.op == "send" and tPong.event == "pong" and tPong.data == "Two-1", "page Two gets the pong")
check(PageTestState.nPings == 1, "one ping is counted")

-- The park page
package.preload["UI.Controllers.HUDUI"] = function() return G.subclass(require("UI2.ViewWrapper")) end
local oPark = require("UI.Controllers.HUDUI"):new()
oPark:Init({ sViewName = "HUD", sViewAddress = "coui://UIGameface/HUD.html" })
oPark:_Ready()
for _, fn in ipairs(oPark.tListeners.BEAST_PageEvent or {}) do
	fn("PageTest\tZoo\tping\tZoo-1")
end
local tParkPong = nil
for _, e in ipairs(oPark.tSent) do
	if e[1] == "BEAST_Page" then
		tParkPong = e[2]
	end
end
check(tParkPong ~= nil and tParkPong.page == "Zoo" and tParkPong.event == "pong" and tParkPong.data == "Zoo-1", "page Zoo gets the pong, on the park page")
check(PageTestState.nPings == 2, "two pings are counted")
check(tList.mods[1].settings == true and require("BEAST.Settings").Get("PageTest", "count") == 3, "its settings start at their defaults")
require("BEAST.Settings").Set("PageTest", "count", 5)
check(G.logHas("PageTest: setting count is now 5"), "a changed setting is logged")

G.done("pagetest")
