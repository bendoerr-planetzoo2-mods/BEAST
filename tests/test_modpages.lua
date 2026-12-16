-- Test BEAST.ModPages: the pages a mod declares, and showing, hiding and messaging them.
--
-- Usage: lua5.3 tests/test_modpages.lua

local G = dofile("tests/standins.lua")
local check = G.check

local HUB = "coui://UIGameface/Frontend.html"
local PARK = "coui://UIGameface/HUD.html"
local PAGES = {
	{ name = "SalesDesk", title = "Trade Center Master - Sales Desk", icon = "img/icons/IconTrade.svg", width = 98 },
	{ name = "TradesDesk", title = "Trade Center Master - Trades Desk", where = "hub" },
}

local tHandles = {}

local function mod(sName, tPages, fnAfter, tHub)
	return G.modPack(function(fnAdd)
		local h = fnAdd({ name = sName, version = "0.1.0", needsBEAST = "0.1", pages = tPages,
			hub = tHub or { scripts = { "js/mods/x/hub.js" } }, park = { scripts = { "js/mods/x/park.js" } } })
		tHandles[sName] = h
		if fnAfter then
			fnAfter(h)
		end
	end)
end

local function controller(sName)
	package.preload[sName] = function() return G.subclass(require("UI2.ViewWrapper")) end
	return require(sName)
end

local function page(sController, sAddress)
	local o = controller(sController):new()
	o:Init({ sViewName = "Test", sViewAddress = sAddress })
	o:_Ready()
	return o
end

local function sent(o, sName)
	local t = {}
	for _, e in ipairs(o.tSent) do
		if e[1] == sName then
			t[#t + 1] = e[2]
		end
	end
	return t
end

local function fire(o, sLine)
	for _, fn in ipairs(o.tListeners.BEAST_PageEvent or {}) do
		fn(sLine)
	end
end

local function count(sPlain)
	local n = 0
	for _, e in ipairs((require("BEAST.Log").ReadAll())) do
		if string.find(e.sText, sPlain, 1, true) then
			n = n + 1
		end
	end
	return n
end

local function game(tPacks)
	G.reset()
	tHandles = {}
	local tNames = { "BEAST" }
	for _, p in ipairs(tPacks) do
		G.addPack(p[1], p[2])
		tNames[#tNames + 1] = p[1]
	end
	G.start(tNames)
	return require("BEAST.ModPages")
end

local function skipWhy(sName)
	for _, t in ipairs(require("BEAST.Core").Skipped()) do
		if t.sName == sName then
			return t.sWhy
		end
	end
	return ""
end

-- A mod's hub page is on the hub page's list only, and the mod gets a handle for it
game({ { "Tcm", mod("Tcm", PAGES) }, { "Plain", mod("Plain", nil) } })
local oHub = page("UI.Controllers.FrontEndUI", HUB)
local oPark = page("UI.Controllers.HUDUI", PARK)
local tHubList = sent(oHub, "BEAST_List")[1]
local tParkList = sent(oPark, "BEAST_List")[1]
local tTcm, tPlain
for _, m in ipairs(tHubList.mods) do
	if m.name == "Tcm" then
		tTcm = m
	elseif m.name == "Plain" then
		tPlain = m
	end
end
check(tTcm ~= nil and type(tTcm.pages) == "table" and #tTcm.pages == 2, "the hub page's list has the mod's pages")
check(tTcm.pages[1].name == "SalesDesk" and tTcm.pages[1].title == "Trade Center Master - Sales Desk"
	and tTcm.pages[2].name == "TradesDesk", "the pages have their names and titles, in order")
check(tTcm.pages[1].icon == "img/icons/IconTrade.svg" and tTcm.pages[2].icon == nil, "a page's icon is listed, or left out if it has none")
check(tTcm.pages[1].width == 98 and tTcm.pages[2].width == nil, "a page's width is listed, or left out if it has none")
check(tPlain ~= nil and tPlain.pages == nil, "a mod without pages has none listed")
local bParkPages = false
for _, m in ipairs(tParkList.mods) do
	bParkPages = bParkPages or m.pages ~= nil
end
check(not bParkPages, "hub pages aren't on the park page's list")
local h = tHandles.Tcm
check(type(h.page) == "function" and tHandles.Plain.page == nil, "only a mod that declared pages gets handle.page")
local pDesk = h.page("SalesDesk")
check(pDesk ~= nil and h:page("SalesDesk") == pDesk, "handle.page gives the same page with . and :")
check(h.page("Nope") == nil and count("handle.page(Nope): no such page declared") == 1, "a page that wasn't declared is nil, and that is logged")

-- For a hub page, Show, Hide and Send reach the hub page only
check(pDesk.Show({ species = "Cheetah" }) == true, "Show returns true")
pDesk:Hide()
pDesk:Send("prices", { n = 3 })
pDesk.Send("count", 7)
local tPush = sent(oHub, "BEAST_Page")
check(#tPush == 4, "the hub page gets four messages")
check(tPush[1].mod == "Tcm" and tPush[1].page == "SalesDesk" and tPush[1].op == "show" and tPush[1].data.species == "Cheetah", "Show sends its data")
check(tPush[2].op == "hide", "Hide is sent")
check(tPush[3].op == "send" and tPush[3].event == "prices" and tPush[3].data.n == 3, "Send works with :")
check(tPush[4].op == "send" and tPush[4].event == "count" and tPush[4].data == 7, "Send works with .")
check(#sent(oPark, "BEAST_Page") == 0, "the park page gets nothing")
check(pDesk.Send("") == false and pDesk.Send(nil) == false, "Send needs an event name")

-- A page's events reach only its own listeners
local tHeard = {}
local fnStop = pDesk.OnEvent(function(sEvent, sText) tHeard[#tHeard + 1] = sEvent .. "=" .. sText end)
local pTrades = h.page("TradesDesk")
pTrades:OnEvent(function(sEvent) tHeard[#tHeard + 1] = "trades:" .. sEvent end)
fire(oHub, "Tcm\tSalesDesk\tlist\t12\twith a tab")
fire(oHub, "Tcm\tTradesDesk\treprice\t")
fire(oHub, "Other\tSalesDesk\tlist\tx")
check(table.concat(tHeard, ",") == "list=12\twith a tab,trades:reprice", "each page's listener hears only its own events, and tabs in the text are kept")
fnStop()
fire(oHub, "Tcm\tSalesDesk\tlist\t13")
check(#tHeard == 2, "a removed listener hears nothing more")
local nTwice = 0
local fnTwice = function() nTwice = nTwice + 1 end
pDesk.OnEvent(fnTwice)
pDesk:OnEvent(fnTwice)
fire(oHub, "Tcm\tSalesDesk\tx\t")
check(nTwice == 1, "a function added twice is called once")
check(pDesk.OnEvent("no") == false, "OnEvent needs a function")
fire(oPark, "Tcm	SalesDesk	list	99")
check(nTwice == 1 and count("a page event from the park page for a hub page; dropped") == 1, "an event for a hub page is dropped and logged if it comes from the park page")
fire(oHub, "garbled")
fire(oHub, 42)
check(count("a page event BEAST can't read") == 1 and count("a page event that isn't text") == 1, "bad events are logged, not passed on")

-- Listeners stop after 3 errors, while mods are off, and when their mod is dropped
local nFails = 0
local tOk = {}
game({ { "Tcm", mod("Tcm", PAGES, function(hh)
	hh.page("SalesDesk").OnEvent(function() nFails = nFails + 1; error("bad") end)
	hh.page("SalesDesk").OnEvent(function(s) tOk[#tOk + 1] = s end)
end) } })
oHub = page("UI.Controllers.FrontEndUI", HUB)
for i = 1, 4 do
	fire(oHub, "Tcm\tSalesDesk\te" .. i .. "\t")
end
check(nFails == 3 and count("page SalesDesk event listener switched off for this run: 3 errors") == 1, "a listener that throws is switched off after 3 errors")
check(#tOk == 4, "the other listener hears all four events")
require("BEAST.FailSafe").Stage("e", "a test")
fire(oHub, "Tcm\tSalesDesk\te5\t")
check(#tOk == 4, "no listener runs while mods are off")
check(tHandles.Tcm.page("SalesDesk").Show() == false and #sent(oHub, "BEAST_Page") == 0, "Show sends nothing while mods are off")

local tLate = {}
game({ { "Late", G.modPack(function(fnAdd)
	local hh = fnAdd({ name = "Late", version = "0.1.0", needsBEAST = "0.1", pages = PAGES, hub = { scripts = { "js/mods/l/hub.js" } } })
	tLate.p = hh.page("SalesDesk")
	tLate.p.OnEvent(function(s) tOk[#tOk + 1] = s end)
	error("throws after registering")
end) } })
oHub = page("UI.Controllers.FrontEndUI", HUB)
tOk = {}
fire(oHub, "Late\tSalesDesk\tx\t")
check(#tOk == 0, "a dropped mod hears nothing")
check(tLate.p.Show() == false and #sent(oHub, "BEAST_Page") == 0, "a dropped mod can't show its page")
check(tLate.p.OnEvent(function() end) == false, "a dropped mod can't listen again")

-- A mod with a bad pages field is skipped, and the log says why
local function skipped(tPages, tHub)
	game({ { "Bad", mod("Bad", tPages, nil, tHub) } })
	return skipWhy("Bad")
end
check(skipped("x"):find("pages is a string", 1, true) ~= nil, "pages must be a list")
check(skipped({}):find("empty list", 1, true) ~= nil, "the list can't be empty")
check(skipped({ desk = { name = "A", title = "A" } }):find("not keyed by name", 1, true) ~= nil, "pages can't be keyed by name")
check(skipped({ { name = "1A", title = "A" } }):find("letters, digits and _", 1, true) ~= nil, "a page's name must be valid")
check(skipped({ { name = "A", title = "A" }, { name = "A", title = "B" } }):find("declared twice", 1, true) ~= nil, "two pages can't share a name")
check(skipped({ { name = "A" } }):find("its title must be text", 1, true) ~= nil, "a page needs a title")
check(skipped({ { name = "A", title = string.rep("t", 81) } }):find("its title must be text", 1, true) ~= nil, "a title can't be too long")
check(skipped({ { name = "A", title = "A", where = "zoo" } }):find("a page is \"hub\" or \"park\"", 1, true) ~= nil, "where must be hub or park")
check(skipped({ { name = "A", title = "A", icon = "../x.svg" } }):find("its icon must be one of the game's", 1, true) ~= nil, "an icon must be one of the game's")
check(skipped({ { name = "A", title = "A", icon = 5 } }):find("its icon must be one of the game's", 1, true) ~= nil, "an icon must be text")
for _, v in ipairs({ 39, 201, "98", 0 / 0 }) do
	check(skipped({ { name = "A", title = "A", width = v } }):find("its width must be a number of rem", 1, true) ~= nil, "a width must be a number within the limits: " .. tostring(v))
end
check(skipped({ { name = "A", title = "A", html = "x.html" } }):find("doesn't know: html", 1, true) ~= nil, "a page can't have unknown fields")
check(skipped({ { name = "A", title = "A" } }, { css = { "css/mods/x.css" } }):find("a hub page needs a hub script", 1, true) ~= nil, "a hub page needs a hub script")

-- Park pages are listed, shown and heard on the park page only
local MIXED = {
	{ name = "Main", title = "Zoo Breeding Master", where = "park", width = 98 },
	{ name = "Desk", title = "A hub page" },
}
game({ { "Zbm", mod("Zbm", MIXED) } })
oHub = page("UI.Controllers.FrontEndUI", HUB)
oPark = page("UI.Controllers.HUDUI", PARK)
local function pagesOf(o, sMod)
	for _, m in ipairs(sent(o, "BEAST_List")[1].mods) do
		if m.name == sMod then
			return m.pages
		end
	end
end
local tP, tH = pagesOf(oPark, "Zbm"), pagesOf(oHub, "Zbm")
check(tP ~= nil and #tP == 1 and tP[1].name == "Main" and tP[1].where == "park" and tP[1].width == 98, "the park page's list has only the park page")
check(tH ~= nil and #tH == 1 and tH[1].name == "Desk" and tH[1].where == "hub", "the hub page's list has only the hub page")
local pMain = tHandles.Zbm.page("Main")
oHub.tSent, oPark.tSent = {}, {}
check(pMain:Show({ species = "Cheetah" }) == true, "Show works for a park page")
pMain:Send("plan", { n = 3 })
pMain.Hide()
local tToPark, tToHub = sent(oPark, "BEAST_Page"), sent(oHub, "BEAST_Page")
check(#tToPark == 3 and #tToHub == 0, "Show, Send and Hide go to the park page only")
check(tToPark[1].op == "show" and tToPark[1].mod == "Zbm" and tToPark[1].page == "Main" and tToPark[1].data.species == "Cheetah", "Show names the mod and the page, and has its data")
check(tToPark[2].op == "send" and tToPark[2].event == "plan" and tToPark[3].op == "hide", "Send and Hide are sent")
oHub.tSent, oPark.tSent = {}, {}
tHandles.Zbm.page("Desk"):Show()
check(#sent(oHub, "BEAST_Page") == 1 and #sent(oPark, "BEAST_Page") == 0, "the hub page's Show still goes to the hub page only")
local tMainHeard = {}
pMain:OnEvent(function(sEvent, sText) tMainHeard[#tMainHeard + 1] = sEvent .. ":" .. sText end)
fire(oPark, "Zbm\tMain\trun\tCheetah")
fire(oHub, "Zbm\tMain\trun\tLion")
fire(oPark, "Zbm\tNope\trun\tx")
check(table.concat(tMainHeard, ",") == "run:Cheetah", "a park page's events are heard only from the park page")
check(count("a page event from the hub page for a park page; dropped") == 1, "the same event from the hub page is dropped and logged")
check(count("a page event from the park page for a page no mod declared; dropped") == 1, "an event for a page that wasn't declared is dropped and logged")
check(skipped({ { name = "A", title = "A", where = "park" } }, { scripts = { "js/mods/x/hub.js" } }) == "", "a park page with a park script is fine")
local function noPark(tPages)
	game({ { "NoPark", G.modPack(function(fnAdd)
		fnAdd({ name = "NoPark", version = "0.1.0", needsBEAST = "0.1", pages = tPages, hub = { scripts = { "js/mods/n/hub.js" } } })
	end) } })
	return skipWhy("NoPark")
end
check(noPark({ { name = "A", title = "A", where = "park" } }):find("a park page needs a park script", 1, true) ~= nil, "a mod with a park page but no park script is skipped")
check(noPark({ { name = "A", title = "A" } }) == "", "a hub page needs no park script")

-- Only the park page hears that the park closed
game({ { "Zbm", mod("Zbm", MIXED) } })
G.sWorld = "startscreenglobe"
G.startScreen(true)
G.advance(2)
G.GameScript.TransitionToNewWorld(G.GameScript, "startscreenglobe", "franchise")
G.startScreen(false)
G.advance(1)
oHub = page("UI.Controllers.FrontEndUI", HUB)
oPark = page("UI.Controllers.HUDUI", PARK)
oHub.tSent, oPark.tSent = {}, {}
G.GameScript.TransitionToNewWorld(G.GameScript, "franchise", "startscreenglobe")
G.advance(1)
local function worldEvents(o)
	local t = {}
	for _, w in ipairs(sent(o, "BEAST_World")) do
		t[#t + 1] = w.event
	end
	return table.concat(t, ",")
end
check(string.find(worldEvents(oPark), "park-close", 1, true) ~= nil, "the park page hears park-close (" .. worldEvents(oPark) .. ")")
check(string.find(worldEvents(oHub), "park-close", 1, true) == nil, "the hub page doesn't hear park-close (" .. worldEvents(oHub) .. ")")

G.done("modpages")
