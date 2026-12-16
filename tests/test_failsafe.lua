-- Test BEAST.FailSafe: when a start-up stage fails, the game's pages stay, mods are off and a
-- notice shows. The notice names the stage, (a) to (e).
--
-- Usage: lua5.3 tests/test_failsafe.lua

local G = dofile("tests/standins.lua")
local check = G.check

local HUB, PARK = "coui://UIGameface/Frontend.html", "coui://UIGameface/HUD.html"
local nOnPage = 0

local function packs()
	nOnPage = 0
	G.addPack("AlphaMod", G.modPack(function(fnAdd)
		fnAdd({ name = "AlphaMod", version = "0.1.0", needsBEAST = "0.1", overlay = "AlphaMod/UI/AlphaModUI",
			hub = { scripts = { "js/mods/alpha/hub.js" } }, park = { scripts = { "js/mods/alpha/park.js" } },
			onPage = function() nOnPage = nOnPage + 1 end })
	end))
end

local function controller(sName)
	package.preload[sName] = function() return G.subclass(require("UI2.ViewWrapper")) end
	return require(sName)
end

local function open(sController, sAddress, sName)
	local o = controller(sController):new()
	o:Init({ sViewName = sName, sViewAddress = sAddress })
	return o
end

local function sentLists(o)
	local n = 0
	for _, e in ipairs(o.tSent) do
		if e[1] == "BEAST_List" then
			n = n + 1
		end
	end
	return n
end

local function notice()
	local t = G.tDialogs[1]
	return t and t.tData.secondaryLabel or ""
end

-- When a stage fails before any page opens, the game's pages stay and one notice shows
local function checkEarlyStage(sStage, sWhy)
	local FailSafe = require("BEAST.FailSafe")
	check(FailSafe.ModsOff() and FailSafe.State().tStages[sStage] ~= nil, "stage (" .. sStage .. ") recorded; mods off")
	check(G.logHas("stage (" .. sStage .. "): ") and G.logHas(sWhy), "stage (" .. sStage .. ") logged")
	G.advance(5)
	check(#G.tDialogs == 0, "(" .. sStage .. ") no notice before the hub page is ready")
	local oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
	check(oHub.sLoaded == HUB, "(" .. sStage .. ") the game's hub page stays")
	oHub:_Ready()
	check(#G.tDialogs == 0, "(" .. sStage .. ") nothing shown inside the view callback")
	G.advance(1)
	check(#G.tDialogs == 1 and G.tDialogs[1].tData.header == "[STRING_LITERAL:Value=|" .. FailSafe.NOTICE_HEADER .. "|]" and G.tDialogs[1].nPriority == 4,
		"(" .. sStage .. ") one notice through the dialog stack, at the next frame")
	local tData = G.tDialogs[1] and G.tDialogs[1].tData or { items = { {} } }
	check(string.find(tostring(tData.secondaryLabel), "^%[STRING_LITERAL:Value=|[^|%[%]{}]+|%]$") ~= nil
		and tData.items[1].label == "[STRING_LITERAL:Value=|OK|]",
		"(" .. sStage .. ") plain text in the game's literal key, no | [ ] { } inside (S17b 9.5)")
	check(string.find(notice(), "(" .. sStage .. ") ", 1, true) ~= nil, "(" .. sStage .. ") the notice names the stage: " .. notice())
	local oPark = open("UI.Controllers.HUDUI", PARK, "HUD")
	oPark:_Ready()
	G.advance(50)
	check(oPark.sLoaded == PARK and #G.tDialogs == 1 and nOnPage == 0, "(" .. sStage .. ") the park page stays the game's; no second notice; no onPage")
end

-- (a) Registration throws
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" }, function()
	require("BEAST.Overlays").LoadMods = function() error("broken on purpose") end
end)
checkEarlyStage("a", "registration threw: ")

-- (b) BEAST's overlay doesn't map; (c) the check page doesn't answer
G.reset()
packs()
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
checkEarlyStage("b", "BEAST's overlay didn't map (loading)")

G.reset()
packs()
G.bCheckSilent = true
G.start({ "AlphaMod", "BEAST" })
checkEarlyStage("c", "BEAST's check page didn't answer in 180 frames")

-- (d) BEAST can't hook ViewWrapper.Load
G.reset()
packs()
local Broken = G.ViewWrapper
Broken.Load = nil
G.start({ "AlphaMod", "BEAST" })
require("UI2.ViewWrapper")
G.advance(1)
local FailSafe = require("BEAST.FailSafe")
check(FailSafe.State().tStages.d ~= nil and FailSafe.ModsOff(), "stage (d): the hook on UI2.ViewWrapper.Load isn't in place")
check(#G.tDialogs == 0, "(d) waits: BEAST never sees the hub page get ready")
G.advance(FailSafe.FALLBACK_ADVANCES)
check(#G.tDialogs == 1 and string.find(notice(), "(d) ", 1, true), "(d) the notice is tried after the fallback frames: " .. notice())

-- (e) beast.js doesn't report "started"
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
local oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
check(oHub.sLoaded == "coui://UIGameface/BEASTFrontend.html", "(e) the hub page was swapped")
oHub:_Ready()
check(sentLists(oHub) == 1 and nOnPage == 1, "(e) list pushed")
G.advance(FailSafe.E_ADVANCES + 2)
check(not FailSafe.ModsOff() and #G.tDialogs == 0, "(e) not after E_ADVANCES frames alone: 10 s at 60 fps is under E_SECONDS (a fast machine, review B)")
G.advance(math.ceil((FailSafe.E_SECONDS - FailSafe.E_ADVANCES / 60) * 60) + 2)
check(FailSafe.State().tStages.e ~= nil and FailSafe.ModsOff(), "(e) recorded once both E_ADVANCES frames and E_SECONDS seconds passed with no 'started'")
check(G.logHas("stage (e): beast.js on the hub page didn't start within 600 frames and 20 s of its list"), "(e) logged")
G.advance(1)
check(#G.tDialogs == 1 and string.find(notice(), "(e) ", 1, true), "(e) one notice (the hub page is ready)")
local oPark = open("UI.Controllers.HUDUI", PARK, "HUD")
check(oPark.sLoaded == PARK, "(e) later pages stay the game's")

-- If beast.js starts, no notice shows
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
G.advance(30)
oHub.tListeners.BEAST_Report[1]("BEAST\tstarted\tbeast.js 0.1.0 on the hub page: 1 mods via push")
check(G.logHas("beast.js started on the hub page 30 frames and 0.50 s after its list (stage e needs 600 frames and 20 s)"), "the push-to-started gap is logged in frames and seconds")
G.advance(FailSafe.E_ADVANCES + FailSafe.E_SECONDS * 60 + 10)
check(not FailSafe.ModsOff() and #G.tDialogs == 0 and next(FailSafe.State().tWatch) == nil, "a started beast.js: no stage, no notice, watch cleared")
oPark = open("UI.Controllers.HUDUI", PARK, "HUD")
check(oPark.sLoaded == "coui://UIGameface/BEASTHUD.html", "the park page is swapped as usual")

-- The notice also lists conflicts with other mods
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" })
local VW = require("UI2.ViewWrapper")
local Other = G.subclass(VW)
Other.Init = function(self, t)
	t.sViewAddress = "coui://UIGameface/OtherFrontend.html"
	return VW.Init(self, t)
end
local oOther = Other:new()
oOther:Init({ sViewName = "FrontEnd", sViewAddress = HUB })
G.advance(1)
check(#G.tDialogs == 0, "a conflict's notice also waits for the hub page")
oOther:_Ready()
G.advance(1)
check(#G.tDialogs == 0, "BEAST doesn't hear the other mod's hub page get ready")
G.advance(require("BEAST.FailSafe").FALLBACK_ADVANCES)
check(#G.tDialogs == 1 and string.find(notice(), "the hub page: view FrontEnd opened coui://UIGameface/OtherFrontend.html", 1, true),
	"the conflict is in the notice: " .. notice())
check(not require("BEAST.FailSafe").ModsOff(), "a conflict doesn't switch BEAST's other pages off")
check(G.tDialogs[1].tData.header == require("BEAST.FailSafe").Plain(require("BEAST.FailSafe").CONFLICT_HEADER)
	and string.find(notice(), "Another mod swaps a page BEAST serves, so BEAST's mods are off on that page: the hub page: ", 1, true),
	"a conflict alone says so, not 'mods are off for this run': " .. notice())
oPark = open("UI.Controllers.HUDUI", PARK, "HUD")
check(oPark.sLoaded == "coui://UIGameface/BEASTHUD.html", "the park page is still BEAST's")

-- The notice waits until a world can show it
G.reset()
packs()
G.bNoDialogStack = true
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
local bOk, sErr = pcall(G.advance, FailSafe.SHOW_TRIES + 5)
check(bOk, "a missing dialog stack never raises into the game: " .. tostring(sErr))
check(FailSafe.State().sNoticeState == "pending" and G.logHas("the notice waits for a world that can show a dialog"),
	"no world that can show a dialog (the intro, S19): the notice waits, past SHOW_TRIES")
G.bNoDialogStack = false
G.advance(1)
check(#G.tDialogs == 1 and FailSafe.State().sNoticeState == "shown", "shown as soon as a world can show it")

-- If the dialog throws, BEAST stops trying and logs it
G.reset()
packs()
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
local fnShow = G.DialogStack.ShowDialog
G.DialogStack.ShowDialog = function() error("ShowDialog failed") end
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
bOk, sErr = pcall(G.advance, FailSafe.SHOW_TRIES + 5)
check(bOk and FailSafe.State().sNoticeState == "failed" and G.logHas("the notice couldn't be shown (") and G.logHas("this log is the record"),
	"a dialog that throws: given up after SHOW_TRIES frames and logged")
G.DialogStack.ShowDialog = fnShow
G.advance(10)
check(#G.tDialogs == 0, "and not shown later")

-- If no world can ever show the notice, BEAST gives up and logs it
G.reset()
packs()
G.bNoDialogStack = true
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
-- At 144 fps, WAIT_ADVANCES frames pass before WAIT_SECONDS
for _ = 1, FailSafe.WAIT_ADVANCES + 5 do
	G.advance(1)
	G.nTime = G.nTime - (1 / 60 - 1 / 144)
end
check(FailSafe.State().sNoticeState == "pending", "WAIT_ADVANCES frames in under WAIT_SECONDS: still waiting")
G.advance(math.ceil(FailSafe.WAIT_SECONDS * 60))
check(FailSafe.State().sNoticeState == "failed" and G.logHas("no world could show the notice in 36000 frames and 600 s"),
	"never a world that can show it: given up once both WAIT_ADVANCES and WAIT_SECONDS passed, logged")
G.bNoDialogStack = false

-- Without a game clock BEAST counts frames instead, so its limits still work
G.reset()
packs()
G.bNoClock = true
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
check(FailSafe.E_NOCLOCK_ADVANCES == 3 * FailSafe.E_ADVANCES and FailSafe.WAIT_NOCLOCK_ADVANCES == 3 * FailSafe.WAIT_ADVANCES,
	"the frames-only limits are three times the frame limits")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
G.advance(FailSafe.E_NOCLOCK_ADVANCES - 10)
check(not FailSafe.ModsOff() and #G.tDialogs == 0, "(e) without a clock: not before E_NOCLOCK_ADVANCES frames")
check(G.logHas("the game clock (api.time.GetTotalTimeUnscaled) gave no time: stage (e) counts 1800 frames only, and the notice's wait 108000"),
	"a missing clock is logged")
G.advance(20)
check(FailSafe.State().tStages.e ~= nil and G.logHas("didn't start within 1800 frames (the game clock gave no time) of its list"),
	"(e) without a clock: recorded after E_NOCLOCK_ADVANCES frames, and says why")
G.advance(1)
check(#G.tDialogs == 1 and string.find(notice(), "(e) ", 1, true), "(e) without a clock: one notice")
local sNoClockCopy = nil
api.input = { CopyToClipboard = function(s) sNoClockCopy = s end }
G.tDialogs[1].fnCallback(G.tDialogs[1].tSelf, "copy")
check(type(sNoClockCopy) == "string" and string.find(sNoClockCopy, "^BEAST log, copied from BEAST's notice at %? s: ") ~= nil,
	"Copy works without a clock: " .. tostring(sNoClockCopy and string.sub(sNoClockCopy, 1, 60)))
local nLogged = 0
for _, e in ipairs((require("BEAST.Log").ReadAll())) do
	if string.find(e.sText, "gave no time: stage (e) counts", 1, true) then
		nLogged = nLogged + 1
	end
end
check(nLogged == 1, "the missing clock is logged once a run, not every frame: " .. nLogged)

-- Without a clock, BEAST also gives up on a notice no world can show
G.reset()
packs()
G.bNoClock = true
G.bNoDialogStack = true
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
G.advance(FailSafe.WAIT_ADVANCES + 5)
check(FailSafe.State().sNoticeState == "pending", "the wait without a clock: WAIT_ADVANCES frames alone aren't enough")
G.advance(FailSafe.WAIT_NOCLOCK_ADVANCES - FailSafe.WAIT_ADVANCES)
check(FailSafe.State().sNoticeState == "failed" and G.logHas("no world could show the notice in 108000 frames (the game clock gave no time)"),
	"the wait without a clock: given up after WAIT_NOCLOCK_ADVANCES frames, logged")
G.bNoDialogStack = false
G.bNoClock = false

-- With nothing pending, the fail-safe does no work each frame
G.reset()
packs()
G.start({ "AlphaMod", "BEAST" })
require("UI2.ViewWrapper")
G.advance(3)
local F = require("BEAST.FailSafe").State()
local nBefore = F.nAdvances
G.advance(100)
check(F.nAdvances == nBefore, "idle frames do no fail-safe work")

-- The notice can copy BEAST's log, because BEAST Debug is off too
G.reset()
packs()
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "AlphaMod", "BEAST" })
FailSafe = require("BEAST.FailSafe")
oHub = open("UI.Controllers.FrontEndUI", HUB, "FrontEnd")
oHub:_Ready()
G.advance(2)
local tDlg = G.tDialogs[1]
check(tDlg ~= nil and #tDlg.tData.items == 2 and tDlg.tData.items[2].id == "copy"
	and tDlg.tData.items[2].label == FailSafe.Plain("Copy BEAST's log") and string.find(notice(), "Copy BEAST's log for the details.", 1, true) ~= nil,
	"the notice offers Copy BEAST's log and says so: " .. notice())
local sCopied = nil
api.input = { CopyToClipboard = function(s) sCopied = s end }
tDlg.fnCallback(tDlg.tSelf, "ok")
check(sCopied == nil, "OK copies nothing")
tDlg.fnCallback(tDlg.tSelf, "copy")
check(type(sCopied) == "string" and string.find(sCopied, "^BEAST log, copied from BEAST's notice at ") ~= nil
	and string.find(sCopied, "stage (b)", 1, true) ~= nil, "Copy puts BEAST's log on the clipboard: " .. tostring(sCopied and string.sub(sCopied, 1, 80)))

check(FailSafe.Plain("a {b} [c] |d|") == "[STRING_LITERAL:Value=|a /b/ /c/ /d/|]", "Plain replaces | [ ] { } with /: " .. FailSafe.Plain("a {b} [c] |d|"))
check(FailSafe.Plain(12) == "[STRING_LITERAL:Value=|12|]", "Plain takes any value as text")

G.done("test_failsafe")
