-----------------------------------------------------------------------
--  Offline test of the launcher swap and the mod list (phase 1 plan
--  step 4; spec 4.3, 4.4, 4.18): the hub and park pages swapped, others
--  not; FrontEndUI loaded twice (2.57) still swaps; a controller created
--  before BEAST's hook (2.52) swaps through its own Load; no swap when
--  the check fails; the list pushed once per view and answered on ask;
--  page objects held only weakly.  Run:  lua.exe tests\test_swap.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
local check = G.check

local HUB, PARK, WIDGETS = "coui://UIGameface/Frontend.html", "coui://UIGameface/HUD.html", "coui://UIGameface/Widgets.html"
local tPageCalls = {}

local function packs()
	G.addPack("AlphaMod", G.modPack(function(fnAdd)
		fnAdd({ name = "AlphaMod", version = "0.1.0", needsBEAST = "0.1", overlay = "AlphaMod/UI/AlphaModUI",
			hub = { css = { "css/mods/alpha.css" }, scripts = { "js/mods/alpha/hub.js" } },
			park = { scripts = { "js/mods/alpha/park.js" } },
			onPage = function(oView, sWhere) tPageCalls[#tPageCalls + 1] = "Alpha:" .. sWhere end })
	end))
	G.addPack("ZuluMod", G.modPack(function(fnAdd)
		fnAdd({ name = "ZuluMod", version = "0.2", needsBEAST = "0.1", park = { scripts = { "js/mods/zulu/park.js" } },
			onPage = function() error("zulu onPage broken") end })
		fnAdd({ name = "GoneMod", version = "0.1", needsBEAST = "0.1", overlay = "ZuluMod/UI/ZuluModUI", hub = { scripts = { "js/mods/gone/a.js" } } })
	end))
	G.tOverlayRules.ZuluModUI = { bLoadThrows = true }
end

-- a page controller module, as the game's: a subclass of ViewWrapper (2.52)
local function controller(sName)
	package.preload[sName] = function() return G.subclass(require("UI2.ViewWrapper")) end
	return require(sName)
end

local function open(Class, sAddress, tOrder)
	local o = Class:new()
	o:Init({ sViewName = "Test", sViewAddress = sAddress, fnOnReadyCallback = function()
		if tOrder then
			tOrder[#tOrder + 1] = "game"
		end
	end })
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

local function names(tList)
	local t = {}
	for _, m in ipairs(tList.mods) do
		t[#t + 1] = m.name
	end
	return table.concat(t, ",")
end

local function count(t)
	local n = 0
	for _ in pairs(t) do
		n = n + 1
	end
	return n
end

-----------------------------------------------------------------------
-- 1. The hub and park pages are swapped; the list is pushed once per view
-----------------------------------------------------------------------
G.reset()
packs()
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
local FrontEndUI = controller("UI.Controllers.FrontEndUI")
local HUDUI = controller("UI.Controllers.HUDUI")
local tOrder = {}
local oHub = open(FrontEndUI, HUB, tOrder)
check(oHub.sLoaded == "coui://UIGameface/BEASTFrontend.html", "the hub page loads BEAST's launcher: " .. tostring(oHub.sLoaded))
check(G.logHas("UI.Controllers.FrontEndUI.Load: not wrapped (require)"), "a controller created after the hook isn't hooked itself (it copied the dispatcher)")
local Swap = require("BEAST.Swap")
oHub.tOnReadyCallbacks[1] = (function(fn) return function() tOrder[#tOrder + 1] = "BEAST"; fn() end end)(oHub.tOnReadyCallbacks[1])
oHub:_Ready()
check(table.concat(tOrder, ",") == "BEAST,game", "BEAST's ready work runs before the game's (4.4): " .. table.concat(tOrder, ","))
local tLists = sent(oHub, "BEAST_List")
check(#tLists == 1 and tLists[1].where == "hub" and tLists[1].via == "push" and tLists[1].beast == "0.1.0", "one list pushed at ready")
check(names(tLists[1]) == "AlphaMod", "the hub list: mods ready with hub files (" .. names(tLists[1]) .. ")")
local m = tLists[1].mods[1]
check(m.version == "0.1.0" and m.css[1] == "css/mods/alpha.css" and m.scripts[1] == "js/mods/alpha/hub.js", "a mod's entry: version, css, scripts")
check(table.concat(tPageCalls, ",") == "Alpha:hub", "onPage called for ready mods: " .. table.concat(tPageCalls, ","))
check(G.logHas("ZuluMod: onPage (hub) failed: ") and G.logHas("zulu onPage broken"), "a failing onPage is logged; the list still goes")
check(not G.logHas("GoneMod") or G.logHas("skipped mod GoneMod"), "a mod whose overlay failed is skipped")

-- ready fires again (2.58): nothing runs twice
oHub:_Ready()
oHub:_Ready()
check(#sent(oHub, "BEAST_List") == 1 and #tPageCalls == 1, "ready firing again pushes nothing and calls no onPage again")
check(#oHub.tListeners.BEAST_Hello == 1, "one BEAST_Hello listener per view")

-- the page asks
oHub.tListeners.BEAST_Hello[1]("hello")
tLists = sent(oHub, "BEAST_List")
check(#tLists == 2 and tLists[2].via == "ask" and names(tLists[2]) == "AlphaMod", "an ask is answered with the list")

-- the park page
local oPark = open(HUDUI, PARK)
check(oPark.sLoaded == "coui://UIGameface/BEASTHUD.html", "the park page loads BEAST's launcher")
oPark:_Ready()
tLists = sent(oPark, "BEAST_List")
check(#tLists == 1 and tLists[1].where == "park" and names(tLists[1]) == "AlphaMod,ZuluMod", "the park list: " .. names(tLists[1]))

-- a page BEAST doesn't serve
local ViewWrapper = require("UI2.ViewWrapper")
local oWidgets = open(ViewWrapper, WIDGETS)
check(oWidgets.sLoaded == WIDGETS and oWidgets.tOnReadyCallbacks[2] == nil, "other pages are left alone")
check(Swap.State().tSwaps.hub == 1 and Swap.State().tSwaps.park == 1, "one swap each")

-- every hooked function is in BEAST.Pages (the update check's list can't drift)
local tListed = {}
for _, h in ipairs(require("BEAST.Pages").tHooks) do
	tListed[h.sModule .. "." .. h.sFunc] = true
end
local bAllListed, sMissing = true, ""
for _, t in ipairs(require("BEAST.Dispatcher").Status()) do
	if not tListed[t.sName] then
		bAllListed, sMissing = false, sMissing .. " " .. t.sName
	end
end
check(bAllListed, "every hook is listed in BEAST.Pages.tHooks:" .. sMissing)

-----------------------------------------------------------------------
-- 2. FrontEndUI loaded again into a new table (2.57)
-----------------------------------------------------------------------
package.loaded["ui.controllers.frontendui"] = nil
package.loaded["UI.Controllers.FrontEndUI"] = nil
local FrontEndUI2 = controller("UI.Controllers.FrontEndUI")
check(FrontEndUI2 ~= FrontEndUI, "a new controller table")
local nBefore = Swap.State().tSwaps.hub
local oHub2 = open(FrontEndUI2, HUB)
check(oHub2.sLoaded == "coui://UIGameface/BEASTFrontend.html" and Swap.State().tSwaps.hub == nBefore + 1, "the new table swaps, once")

-----------------------------------------------------------------------
-- 3. Controllers created before BEAST boots (2.52, stage d)
-----------------------------------------------------------------------
G.reset()
tPageCalls = {}
packs()
local VW = require("UI2.ViewWrapper")
package.loaded["ui.controllers.frontendui"] = G.subclass(VW)                 -- copied the game's Load
local HUDEarly = G.subclass(VW)
local fnCopied = HUDEarly.Load
HUDEarly.Load = function(self, ...)                                         -- another mod's wrapper (as PZ2Guardian)
	self.sViewAddress = "coui://UIGameface/OtherHUD.html"
	return fnCopied(self, ...)
end
package.loaded["ui.controllers.hudui"] = HUDEarly
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
check(G.logHas("UI.Controllers.FrontEndUI was loaded before BEAST booted"), "an early controller is logged")
check(G.logHas("UI.Controllers.FrontEndUI.Load: dispatcher in place (already loaded)"), "its own Load (the game's original) is hooked")
check(G.logHas("UI.Controllers.HUDUI.Load: not wrapped (already loaded)"), "a controller Load another mod wrapped is not hooked")
oHub = open(require("UI.Controllers.FrontEndUI"), HUB)
check(oHub.sLoaded == "coui://UIGameface/BEASTFrontend.html", "an early controller's page is still swapped")
check(require("BEAST.Swap").State().tSwaps.hub == 1, "swapped once, not once per hook layer")
oPark = open(HUDEarly, PARK)
check(oPark.sLoaded == "coui://UIGameface/OtherHUD.html", "the other mod's page wins on its controller (step 6 reports it)")

-----------------------------------------------------------------------
-- 4. No swap when the check page didn't answer (4.18)
-----------------------------------------------------------------------
G.reset()
tPageCalls = {}
packs()
G.bCheckSilent = true
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
oHub = open(controller("UI.Controllers.FrontEndUI"), HUB)
oHub:_Ready()
check(oHub.sLoaded == HUB and #sent(oHub, "BEAST_List") == 0 and #tPageCalls == 0, "the game's page stays; no list, no onPage")
check(G.logHas("the game's hub page kept (BEAST's overlay mapped, check nocheck); BEAST's mods are off there"), "the kept page is logged")
oHub = open(require("UI.Controllers.FrontEndUI"), HUB)
local _, nKept = string.gsub(G.logText(), "page kept", "")
check(nKept == 1, "logged once per page, not per load")

-----------------------------------------------------------------------
-- 5. Page objects are held only weakly (4.18)
-----------------------------------------------------------------------
G.reset()
packs()
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
FrontEndUI = controller("UI.Controllers.FrontEndUI")
local tProbe = setmetatable({}, { __mode = "v" })
do
	local o = open(FrontEndUI, HUB)
	o:_Ready()
	tProbe[1] = o
end
local W = require("BEAST.Swap").State()
check(count(W.tHooked) == 1 and count(W.tDone) == 1, "the view is tracked while it lives")
G.tViews = {}
collectgarbage("collect")
collectgarbage("collect")
check(tProbe[1] == nil, "nothing in BEAST keeps a page object alive")
check(count(W.tHooked) == 0 and count(W.tDone) == 0, "BEAST's view tables let it go")

-----------------------------------------------------------------------
-- 6. Page reports (BEAST_Report, plan 5a): into the log and the mod's page status
-----------------------------------------------------------------------
G.reset()
packs()
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
oHub = open(controller("UI.Controllers.FrontEndUI"), HUB)
oHub:_Ready()
check(#oHub.tListeners.BEAST_Report == 1, "a BEAST_Report listener per view")
local fnReport = oHub.tListeners.BEAST_Report[1]
W = require("BEAST.Swap").State()
check(not W.tStarted[oHub], "no 'started' yet")
fnReport("BEAST\tstarted\tbeast.js 0.1.0 on the hub page: 1 mods via push")
fnReport("AlphaMod\tloaded\t0.1.0: 2 files in 3.0 ms")
fnReport("ZuluMod\tfail\tjs/mods/zulu/park.js: SyntaxError")
fnReport("no tabs at all")
fnReport(nil)
check(W.tStarted[oHub] == true, "'BEAST started' is recorded for the view (stage e)")
local Core = require("BEAST.Core")
check(Core.Mod("AlphaMod").tPages.hub == "loaded" and Core.Mod("ZuluMod").tPages.hub == "failed", "each mod's page status kept")
check(G.logHas("info AlphaMod: hub page: loaded: 0.1.0: 2 files in 3.0 ms"), "a loaded report is logged as info under the mod")
check(G.logHas("error ZuluMod: hub page: fail: js/mods/zulu/park.js: SyntaxError"), "a fail report is logged as an error")
check(G.logHas("info ?: hub page: info: no tabs at all"), "a line without fields is kept whole")
check(G.logHas("a page report that isn't text (nil)"), "a report that isn't text is logged")
check(W.nReports == 5, "reports counted")
tLists = sent(oHub, "BEAST_List")
check(#tLists[1].skipped == 1 and tLists[1].skipped[1].name == "GoneMod" and string.find(tLists[1].skipped[1].why, "LoadOverlay failed", 1, true),
	"the list carries the skipped mods and why (4.6)")

-----------------------------------------------------------------------
-- 7. Conflicts (4.5): another mod swapped a page BEAST serves
-----------------------------------------------------------------------
-- PZ2QoL's way (2.3): the controller's Init rewrites sViewAddress, before Load
G.reset()
packs()
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
local VW2 = require("UI2.ViewWrapper")
local QoLFrontEnd = G.subclass(VW2)
QoLFrontEnd.Init = function(self, t)
	if t.sViewAddress == HUB then
		t.sViewAddress = "coui://UIGameface/PZ2QoLFrontend.html"
	end
	return VW2.Init(self, t)
end
local function openNamed(Class, sAddress, sName)
	local o = Class:new()
	o:Init({ sViewName = sName, sViewAddress = sAddress })
	return o
end
oHub = openNamed(QoLFrontEnd, HUB, "FrontEnd")
check(oHub.sLoaded == "coui://UIGameface/PZ2QoLFrontend.html", "the other mod's page shows; BEAST doesn't work around it")
check(G.logHas("conflict on the hub page: view FrontEnd opened coui://UIGameface/PZ2QoLFrontend.html instead of coui://UIGameface/Frontend.html"),
	"a known view at an unknown address is a conflict")
openNamed(QoLFrontEnd, HUB, "FrontEnd")
local _, nConflicts = string.gsub(G.logText(), "conflict on the hub page", "")
check(nConflicts == 1, "logged once")
openNamed(VW2, "coui://UIGameface/SomeModPanel.html", "SomeModPanel")
check(require("BEAST.Swap").State().nConflicts == 1, "another mod's own view is not a conflict")

-- PZ2Guardian's way (2.25): the controller's Load wrapped before BEAST booted
G.reset()
packs()
VW = require("UI2.ViewWrapper")
HUDEarly = G.subclass(VW)
fnCopied = HUDEarly.Load
HUDEarly.Load = function(self, ...)
	self.sViewAddress = "coui://UIGameface/GuardianHUD.html"
	return fnCopied(self, ...)
end
package.loaded["ui.controllers.hudui"] = HUDEarly
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
check(G.logHas("conflict on the park page: UI.Controllers.HUDUI.Load was wrapped by another mod before BEAST booted"), "a wrapped controller found at boot")
-- and a wrapper added after BEAST's hook: BEAST's dispatcher still sees the view open at the other address
G.reset()
packs()
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
HUDUI = controller("UI.Controllers.HUDUI")
local fnDispatcherCopy = HUDUI.Load
HUDUI.Load = function(self, ...)
	self.sViewAddress = "coui://UIGameface/GuardianHUD.html"
	return fnDispatcherCopy(self, ...)
end
oPark = openNamed(HUDUI, PARK, "HUD")
check(oPark.sLoaded == "coui://UIGameface/GuardianHUD.html" and G.logHas("conflict on the park page: view HUD opened coui://UIGameface/GuardianHUD.html"),
	"a wrapper added later is seen when the page opens")

-----------------------------------------------------------------------
-- 8. The row helper's timing, per game frame (C14, 2.76)
-----------------------------------------------------------------------
G.reset()
packs()
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
oHub = open(controller("UI.Controllers.FrontEndUI"), HUB)
oHub:_Ready()
fnReport = oHub.tListeners.BEAST_Report[1]
fnReport("BEAST\tstarted\tbeast.js 0.1.0")
G.advance(600)
fnReport("BEAST\ttiming\twindow=10000 passes=600 passMs=2.400 passMax=0.200 scans=20 scanMs=0.600 scanMax=0.300 calls=10 callMs=0.600 reattach=5000 reattachMs=-1")
check(G.logHas("page work on the hub page: 0.005 ms a game frame over 600 game frames (passes 2.4 ms, scans 0.6 ms, of which mod calls 0.6 ms; re-attaches not timed); worst pass 0.2 ms, worst scan 0.3 ms; 5000 re-attaches; 600 passes and 20 scans"),
	"timing logged per game frame: " .. (G.logText():match("page work[^\n]*") or "none"))
G.advance(300)
fnReport("BEAST\ttiming\twindow=5000 passes=300 passMs=1.500 passMax=0.100 calls=0 callMs=0.000 reattach=2500 reattachMs=3.000")
local T = require("BEAST.Swap").State().tTiming.hub
check(T.nFrames == 300 and math.abs(T.nPerFrame - 0.015) < 1e-6, "the next window counts from the last report; timed re-attaches included")
-- phase 2 step 7: the scan's page query apart, and the slowest row with its slowest mod (S18 runbook 9.10 b)
G.advance(100)
fnReport("BEAST\ttiming\twindow=2000 passes=10 passMs=0.500 passMax=0.100 scans=4 scanMs=0.300 scanMax=0.100 queryMs=0.120 queryMax=0.060 rowMax=0.090 rowMod=GeneLensMaster calls=3 callMs=0.100 reattach=0 reattachMs=-1")
check(G.logHas("worst scan 0.1 ms, worst page query 0.06 ms, slowest row 0.09 ms (GeneLensMaster)"),
	"the page query and the slowest row are logged: " .. (G.logText():match("page work[^\n]*query[^\n]*") or "none"))
G.advance(100)
fnReport("BEAST\ttiming\twindow=2000 passes=10 passMs=0.500 passMax=0.100 scans=4 scanMs=0.300 scanMax=0.100 calls=0 callMs=0.000 reattach=0 reattachMs=-1 repaints=2 repaintMs=0.200")
T = require("BEAST.Swap").State().tTiming.hub
check(T.nFrames == 100 and math.abs(T.nPerFrame - 0.01) < 1e-6 and G.logHas("10 passes and 4 scans and 2 repaints (0.2 ms) in 2000 ms"),
	"the late repaints are their own figure, and part of the frame's work (review C)")

-----------------------------------------------------------------------
-- 9. The data layer's timing, per game frame, on its own frame counter
--    (S21 runbook 2.3; Lilith on #37)
-----------------------------------------------------------------------
G.advance(200)
fnReport("BEAST\tdatatiming\twindow=10000 reads=1 rereads=2 rows=300 sliceMs=13.000 sliceMax=2.500")
check(G.logHas("data layer on the hub page: 0.010 ms a game frame over 1300 game frames (1 reads, 2 re-reads, 300 rows; slices 13.0 ms, slowest 2.5 ms) in 10000 ms"),
	"the data layer's line counts the game frames since the page opened: " .. (G.logText():match("data layer on[^\n]*") or "none"))
local D = require("BEAST.Swap").State().tDataTiming.hub
check(D and D.nFrames == 1300 and math.abs(D.nPerFrame - 0.01) < 1e-6 and D.nWorst == 2.5, "the data layer's timing is kept apart")
-- S24 10.8 b: the slowest slice split, its rows and their reads' time
G.advance(10)
fnReport("BEAST\tdatatiming\twindow=10000 reads=1 rereads=0 rows=300 sliceMs=40.000 sliceMax=18.778 subMs=0.000 subMax=0.000 subMod=- rowReadMax=0.768 sliceMaxRows=3 sliceMaxReadMs=1.200")
check(G.logHas("slowest 18.778 ms (3 rows read in 1.2 ms); slowest row read 0.768 ms"),
	"the slowest slice's split: " .. (G.logText():match("data layer on[^\n]*sliceMax[^\n]*") or G.logText():match("[^\n]*18%.778[^\n]*") or "none"))
T = require("BEAST.Swap").State().tTiming.hub
check(T.nFrames == 100, "the row helper's figure is untouched")
G.advance(100)
fnReport("BEAST\ttiming\twindow=2000 passes=10 passMs=0.500 passMax=0.100 calls=0 callMs=0.000 reattach=0 reattachMs=-1")
T = require("BEAST.Swap").State().tTiming.hub
check(T.nFrames == 300, "the row helper's frame counter isn't moved by the data layer's report: " .. tostring(T.nFrames))
G.advance(400)
fnReport("BEAST\tdatatiming\twindow=10000 reads=0 rereads=1 rows=300 sliceMs=1.000 sliceMax=1.000 subMs=1.000 subMax=0.600 subMod=GeneLensMaster")
D = require("BEAST.Swap").State().tDataTiming.hub
check(D.nFrames == 500 and math.abs(D.nPerFrame - 0.004) < 1e-6,
	"the data layer's next window counts from its own last report; its subscribers count as page work")
check(G.logHas("slices 1.0 ms, slowest 1.0 ms; subscribers 1.0 ms, slowest 0.6 ms (GeneLensMaster)) in 10000 ms"),
	"the subscribers are logged apart, with the slowest's mod (Kitten on #39): " .. (G.logText():match("data layer on[^\n]*subscribers[^\n]*") or "none"))
-- the profiler's page figure is the row helper's plus the data layer's
local Profile = require("BEAST.Profile")
local tP = Profile.Report().tPages
check(tP.hub and math.abs(tP.hub - (T.nPerFrame + D.nPerFrame)) < 1e-6, "the profiler's page work holds both: " .. tostring(tP.hub))

-----------------------------------------------------------------------
-- 10. Refreshes a mod asked for (refreshRowBadges), with the last mod
--     (Kitten on #42); none: nothing said
-----------------------------------------------------------------------
check(not G.logHas("refreshes (last"), "no refreshes: not logged")
G.advance(100)
fnReport("BEAST\ttiming\twindow=2000 passes=10 passMs=0.500 passMax=0.100 scans=4 scanMs=0.300 scanMax=0.100 calls=0 callMs=0.000 reattach=0 reattachMs=-1 repaints=0 repaintMs=0.000 refreshes=3 refreshMod=GeneLensMaster")
check(G.logHas("10 passes and 4 scans and 0 repaints (0.0 ms); 3 refreshes (last GeneLensMaster) in 2000 ms"),
	"refreshes logged with the last mod: " .. (G.logText():match("page work[^\n]*refreshes[^\n]*") or "none"))

-----------------------------------------------------------------------
-- 11. Put-backs timed in every build (plan 12.3 c): logged, and page work;
--     a TIME_REATTACH build's reattachMs already holds them
-----------------------------------------------------------------------
G.advance(100)
fnReport("BEAST\ttiming\twindow=2000 passes=10 passMs=0.500 passMax=0.100 scans=4 scanMs=0.300 scanMax=0.100 calls=0 callMs=0.000 reattach=1100 reattachMs=-1 repaints=0 repaintMs=0.000 refreshes=0 refreshMod=- putBackMs=0.200 putBackMax=0.010")
T = require("BEAST.Swap").State().tTiming.hub
check(G.logHas("put-backs on the hub page: 0.2 ms, slowest 0.01 ms in 2000 ms") and math.abs(T.nPerFrame - 0.010) < 1e-6,
	"put-backs logged and counted as page work: " .. tostring(T.nPerFrame))
G.advance(100)
fnReport("BEAST\ttiming\twindow=2000 passes=10 passMs=0.500 passMax=0.100 scans=4 scanMs=0.300 scanMax=0.100 calls=0 callMs=0.000 reattach=1100 reattachMs=0.400 repaints=0 repaintMs=0.000 refreshes=0 refreshMod=- putBackMs=0.200 putBackMax=0.010")
T = require("BEAST.Swap").State().tTiming.hub
check(math.abs(T.nPerFrame - 0.012) < 1e-6, "with reattachMs timed, put-backs aren't counted twice: " .. tostring(T.nPerFrame))
-- the scans' and passes' put-backs, counted apart (phase 4 plan 5a g)
check(not G.logHas(" pass put-backs"), "none counted: no words for them")
G.advance(100)
fnReport("BEAST\ttiming\twindow=2000 passes=10 passMs=0.500 passMax=0.100 scans=4 scanMs=0.300 scanMax=0.100 calls=0 callMs=0.000 reattach=0 reattachMs=-1 repaints=2 repaintMs=0.100 refreshes=0 refreshMod=- putBackMs=0.000 putBackMax=0.000 scanPutBacks=4 passPutBacks=1")
check(G.logHas("put-backs on the hub page: 0.0 ms, slowest 0.0 ms; 4 scan and 1 pass put-backs in 2000 ms"), "scan and pass put-backs logged")
-- S24 10.8 d: a full line, as S24's, keeps every figure: the put-backs have their own line under the log's cut
G.advance(100)
fnReport("BEAST\ttiming\twindow=10002 passes=540 passMs=23.456 passMax=5.350 scans=14 scanMs=12.345 scanMax=3.456 queryMs=1.234 queryMax=0.567 rowMax=4.860 rowMod=GeneLensMaster calls=1234 callMs=12.345 reattach=6600 reattachMs=-1 repaints=12 repaintMs=1.234 refreshes=3 refreshMod=GeneLensMaster putBackMs=21.600 putBackMax=4.093 scanPutBacks=123 passPutBacks=456")
check(G.logHas("3 refreshes (last GeneLensMaster) in 10002 ms"), "the page work line is whole: " .. (G.logText():match("page work[^\n]*") or "none"))
check(G.logHas("put-backs on the hub page: 21.6 ms, slowest 4.093 ms; 123 scan and 456 pass put-backs in 10002 ms"),
	"the put-back line is whole: " .. (G.logText():match("put%-backs on[^\n]*") or "none"))

G.done("test_swap")
