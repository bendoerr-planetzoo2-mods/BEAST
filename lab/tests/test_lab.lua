-----------------------------------------------------------------------
--  Offline test of the BEAST lab pack's Lua, with stand-ins for the game.
--
--  Run with a Lua 5.3 interpreter from the repo root, e.g. the one bundled
--  with cobra-tools:
--    <cobra-tools>\modules\formats\utils\luadec\lua.exe lab\tests\test_lab.lua
--
--  Proves the code runs and follows the flow the game drives (boot, the
--  overlay wait on the startup coroutine, the check page, the view swap,
--  page events, the clipboard copy, shutdown). It cannot prove the game's
--  own behaviour; that is what the in-game session is for. Grade: offline.
-----------------------------------------------------------------------
local MAIN = "lab/BEASTLab/Main/"
local nFailed, nPassed = 0, 0

local function check(bOk, sWhat)
	if bOk then
		nPassed = nPassed + 1
	else
		nFailed = nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

-- the game's module(...) and its case-insensitive module loader
-- As in the game (spec 2.56): after module(...), the calling file's bare
-- global names resolve in the module table, not _G.
function module(sName)
	-- a module already loaded keeps its table (spec 2.46)
	local t = package.loaded[string.lower(sName)]
	if type(t) ~= "table" then
		t = {}
		package.loaded[string.lower(sName)] = t
	end
	local fnCaller = debug.getinfo(2, "f").func
	for i = 1, 255 do
		local sUp = debug.getupvalue(fnCaller, i)
		if sUp == nil then
			break
		end
		if sUp == "_ENV" then
			debug.setupvalue(fnCaller, i, t)
			break
		end
	end
	return t
end
table.insert(package.searchers, 2, function(sName)
	local sFile = MAIN .. string.lower(sName) .. ".lua"
	local f = io.open(sFile, "r")
	if not f then
		return "\n\tno file " .. sFile
	end
	f:close()
	return function(...)
		local fn = assert(loadfile(sFile))
		local t = fn(...)
		return t or package.loaded[string.lower(sName)]
	end
end)
local fnGameRequire = require
require = function(sName)
	local sKey = string.lower(sName)
	if package.loaded[sKey] ~= nil then
		return package.loaded[sKey]
	end
	local t = fnGameRequire(sName)
	package.loaded[sKey] = t
	return t
end
tryrequire = function(sName)
	local bOk, t = pcall(require, sName)
	return bOk and t or nil
end

-- api stand-ins
local tOverlay = { bLoaded = false, bMapped = false, bUnloaded = false }
local sClipboard = nil
local nTime = 0
api = {
	debug = { Trace = function() end },
	time = { GetTotalTimeUnscaled = function() return nTime end },
	content = { GetLoadedContentPackDebugNames = function() return { "Content0", "BEASTLab" } end },
	ui2 = {
		LoadOverlay = function(sName, sPath)
			assert(sName == "BEASTLabUI" and sPath == "BEASTLab/UI/BEASTLabUI")
		end,
		IsOverlayLoaded = function() return tOverlay.bLoaded end,
		MapResources = function() tOverlay.bMapped = true end,
		UnmapResources = function() tOverlay.bMapped = false end,
		AreResourcesUnmapped = function() return not tOverlay.bMapped end,
		UnloadOverlay = function() tOverlay.bUnloaded = true end,
	},
	input = {
		CopyToClipboard = function(s) sClipboard = string.gsub(s, "\n", "\r\n") end,
		GetFromClipboard = function() return sClipboard end,
	},
}

-- game modules loaded before mods
local tViewsMade = {}
local ViewWrapper = {
	new = function(self)
		local o = { bShut = false }
		function o:Init(t) self.t = t; tViewsMade[#tViewsMade + 1] = self end
		function o:Shutdown() self.bShut = true end
		return o
	end,
}
package.loaded["ui2.viewwrapper"] = ViewWrapper
local nManagerLoads, nSetModes, nShutdowns = 0, 0, 0
package.loaded["environment.environment"] = { _LoadManagerModule = function() nManagerLoads = nManagerLoads + 1; return {} end }
package.loaded["gamehelpers.modehelper"] = { SetModes = function() nSetModes = nSetModes + 1 end }
package.loaded["game.gamescript"] = { OnPrepareToShutdown = function() nShutdowns = nShutdowns + 1 end }

-- 1. boot: the game tryrequires the pack's database module
local Lab = require("Database.BEASTLabLuaDatabase")
local Results = package.loaded["beastlab.results"]
check(type(Lab) == "table" and type(Lab.AddContentToCall) == "function", "database module loads")
check(type(Results) == "table", "results store loads")
local function line(sCheck)
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sTest, sC, sStatus, _, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sTest == "lab" and sC == sCheck then
			return sStatus, sDetail
		end
	end
end
check(line("boot") == "ok", "boot ok")
check(select(2, line("content packs")) == "2 loaded; not the game's own, with list position: BEASTLab (2)", "pack summary reported")
check(select(2, line("pack order 1")) == "1 Content0, 2 BEASTLab", "pack order reported")
check(string.find(Results.PageText(), "\tlab\tboot\tok\t1\t", 1, true), "info step before ok not counted as a repeat")
check(line("patch game.gamescript") == "ok", "GameScript patched at boot")

-- 2. the startup coroutine: overlay loads after 3 frames, check page ready after 2
local co = coroutine.create(function() Lab.AddContentToCall({}) end)
local nFrames = 0
while coroutine.status(co) ~= "dead" and nFrames < 1000 do
	assert(coroutine.resume(co))
	nFrames = nFrames + 1
	if nFrames == 3 then tOverlay.bLoaded = true end
	if nFrames == 6 and tViewsMade[1] then tViewsMade[1].t.fnOnReadyCallback() end
end
check(tOverlay.bMapped, "overlay mapped")
check(tViewsMade[1] and tViewsMade[1].t.sViewAddress == "coui://UIGameface/BEASTLab/check.html", "check page opened")
check(tViewsMade[1] and tViewsMade[1].bShut, "check page closed from the coroutine")
check(line("overlay") == "ok", "overlay reported ok")

-- 3. the hub view controller loads later, through the hooked require
local tInitArgs = nil
package.preload["UI.Controllers.FrontEndUI"] = function()
	return { Init = function(oUI, t) tInitArgs = t end }
end
local FrontEndUI = require("UI.Controllers.FrontEndUI")
check(line("patch ui.controllers.frontendui") == "ok", "FrontEndUI patched via require")
local tListeners, tSent = {}, {}
local oUI = {
	view = {},
	AddEventListener = function(self, sName, nArgs, fn, arg)
		tListeners[sName] = function(v) fn(arg, v) end
	end,
	TriggerEventAtNextAdvance = function(self, sName, ...) tSent[#tSent + 1] = { sName, ... } end,
}
local bGameReady = false
FrontEndUI.Init(oUI, { sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html", fnOnReadyCallback = function() bGameReady = true end })
check(tInitArgs and tInitArgs.sViewAddress == "coui://UIGameface/BEASTLabFrontend.html", "hub view pointed at the lab launcher")
check(line("hub page") == "info", "hub page waiting for ready")
local fnHubReady = tInitArgs.fnOnReadyCallback
fnHubReady()
check(bGameReady, "game's own ready callback still runs")
check(line("hub page") == "ok", "hub page ready")
check(tListeners.BEASTLab_Query and tListeners.BEASTLab_Copy and tListeners.BEASTLab_Report, "page listeners registered")

-- 4. page events
tListeners.BEASTLab_Report("X7\tregistration\tfail\tBEASTTestB never registered")
nTime = 12.5
tListeners.BEASTLab_Query("-1")
local tLast = tSent[#tSent]
check(tLast and tLast[1] == "BEASTLab_Results", "query answered")
local sVersion = tLast and string.match(tLast[2], "^(%d+)\n")
check(tLast and string.find(tLast[2], "X7\tregistration\tfail\t1\tBEASTTestB never registered", 1, true), "page report stored")
local nBefore = #tSent
tListeners.BEASTLab_Query(sVersion)
check(#tSent == nBefore, "no answer when the page is up to date")
tListeners.BEASTLab_Copy("2026-12-01T20:00:00.000Z")
tLast = tSent[#tSent]
check(tLast and tLast[1] == "BEASTLab_CopyResult" and string.find(tLast[2], "^ok: %d+ characters copied and read back"), "copy ok: " .. tostring(tLast and tLast[2]))
check(sClipboard and string.find(sClipboard, "BEAST lab results (BEASTLab 0.5.2)", 1, true), "clipboard holds the results header")
check(sClipboard and string.find(sClipboard, "X7 | registration | fail | BEASTTestB never registered", 1, true), "clipboard holds the X7 line")
check(line("copy (hub)") == "ok", "copy reported")

-- 5. a view that another mod already swapped is left alone and reported
tInitArgs = nil
FrontEndUI.Init(oUI, { sViewAddress = "coui://UIGameface/OtherModFrontend.html" })
check(tInitArgs and tInitArgs.sViewAddress == "coui://UIGameface/OtherModFrontend.html", "other mod's page left alone")
check(line("hub page") == "fail", "other mod's page reported")

-- 6. a module first seen by the environment sweep
package.loaded["ui.controllers.hudui"] = { Init = function() end }
package.loaded["environment.environment"]._LoadManagerModule({}, "Managers.Something")
check(line("patch ui.controllers.hudui") == "ok", "HUDUI patched via the manager-load sweep")
check(nManagerLoads == 1, "original manager load still runs")

-- 7. services for test packs (0.4.0): panel buttons, ticks, shutdown
local GameScript = package.loaded["game.gamescript"]
local nOrigTicks = 0
GameScript.OnAdvance = function() nOrigTicks = nOrigTicks + 1 end
package.preload["Some.Module"] = function() return {} end
require("Some.Module")                    -- any require re-checks the patches: OnAdvance gets wrapped
local tRuns, nTicks, nBad = {}, 0, 0
check(Results.AddAction("t-open", "Test: open", function(sWhere) tRuns[#tRuns + 1] = sWhere end), "action added")
check(Results.AddTick("t-tick", function() nTicks = nTicks + 1 end), "tick added")
check(Results.AddTick("t-bad", function() nBad = nBad + 1; error("boom") end), "throwing tick added")
nBefore = #tSent
tListeners.BEASTLab_Query(sVersion)
tLast = tSent[#tSent]
check(#tSent == nBefore + 1 and string.find(tLast[2], "\n#action\tt-open\tTest: open\n", 1, true), "the page gets the action list")
tListeners.BEASTLab_Action("t-open")
check(#tRuns == 0, "a click doesn't run the action inside the page's event callback")
check(line("action t-open") == "info", "the click is recorded")
GameScript.OnAdvance({}, 0.016)
check(#tRuns == 1 and tRuns[1] == "hub", "the action runs on the next frame, with the page's place")
check(nTicks == 1 and nOrigTicks == 1, "ticks run, and the game's own OnAdvance still runs")
GameScript.OnAdvance({}, 0.016)
GameScript.OnAdvance({}, 0.016)
GameScript.OnAdvance({}, 0.016)
check(#tRuns == 1, "an action runs once per click")
check(nTicks == 4 and nBad == 3, "a throwing tick runs 3 times, then is switched off")
check(line("tick t-bad") == "fail", "the switched-off tick is reported")
tListeners.BEASTLab_Action("t-unknown")
check(line("action t-unknown") == "fail", "a click on an unknown action is reported")
Results.AddAction("t-open", "Test: open again", function() end)
check(select(2, string.gsub(Results.PageText(), "#action\tt%-open\t", "")) == 1, "the same id registered again replaces the action")

-- 7b. page services (0.5.0): scripts the panel imports, test packs' page
-- events (registered once per page object, also when added after the page
-- listened), and sends to a place's page
local nAsks = 0
local fnAddListener = oUI.AddEventListener
oUI.AddEventListener = function(self, sName, ...)
	if sName == "T_Ask" then
		nAsks = nAsks + 1
	end
	return fnAddListener(self, sName, ...)
end
local function lastSent(sName)
	for i = #tSent, 1, -1 do
		if tSent[i][1] == sName then
			return tSent[i], i
		end
	end
	return nil, 0
end
check(Results.AddPageScript("/js/mods/t/page.js") and Results.AddPageScript("/js/mods/t/page.js"), "page script added (twice)")
check(select(2, Results.PageScripts()) == 1, "the same script is listed once")
local sNow = tostring(Results.Version())
nBefore = #tSent
tListeners.BEASTLab_Query(sNow .. "|0")
local tScripts = lastSent("BEASTLab_Scripts")
check(#tSent == nBefore + 1 and tScripts and tScripts[2] == "/js/mods/t/page.js", "a page that has imported nothing gets the script list")
nBefore = #tSent
tListeners.BEASTLab_Query(sNow .. "|1")
check(#tSent == nBefore, "a page with every script and the current version gets nothing")
tListeners.BEASTLab_Query(sNow)
check(#tSent == nBefore, "a 0.4.0 panel (version alone) gets no script list")
local tGot = {}
check(Results.AddPageEvent("T_Ask", function(sWhere, sArg) tGot[#tGot + 1] = sWhere .. ":" .. tostring(sArg) end), "page event added")
check(tListeners.T_Ask == nil, "not listened for before the next frame")
GameScript.OnAdvance({}, 0.016)
check(tListeners.T_Ask ~= nil and nAsks == 1, "the tick registers an event added after the page began listening")
GameScript.OnAdvance({}, 0.016)
fnHubReady()
check(nAsks == 1, "registered once per page object (another tick, another OnReady)")
tListeners.T_Ask("hello")
check(tGot[1] == "hub:hello", "the handler gets the place and the event's argument")
Results.AddPageEvent("T_Ask", function(sWhere, sArg) tGot[#tGot + 1] = "new " .. tostring(sArg) end)
GameScript.OnAdvance({}, 0.016)
tListeners.T_Ask("again")
check(tGot[2] == "new again" and nAsks == 1, "a handler registered again replaces the old one, still one listener")
Results.AddPageEvent("T_Bad", function() error("bad handler") end)
GameScript.OnAdvance({}, 0.016)
tListeners.T_Bad("x")
check(line("page event T_Bad") == "fail", "a failing handler is reported")
check(Results.SendToPage("hub", "T_Answer", 7, "text"), "send to the hub page")
local tAnswer = lastSent("T_Answer")
check(tAnswer and tAnswer[2] == 7 and tAnswer[3] == "text", "every argument reaches the page")
check(Results.SendToPage("park", "T_Answer", 1) == false, "no page listening in the park: false")
-- 0.5.2: the lab holds page objects weakly (S9 and S11 crashed at the
-- quit from a park while 0.5.0 and 0.5.1 held them strongly)
check(getmetatable(BEASTLabStore.tPages) and getmetatable(BEASTLabStore.tPages).__mode == "v", "the results store holds pages weakly")
check(getmetatable(BEASTLabState.tListening) and getmetatable(BEASTLabState.tListening).__mode == "v", "the lab's listening pages are held weakly")
do
	local oGone = { view = {}, AddEventListener = function() end, TriggerEventAtNextAdvance = function() end }
	Results.SetPage("gone", oGone)
	oGone = nil
	collectgarbage("collect")
	collectgarbage("collect")
	check(Results.SendToPage("gone", "T_Answer", 1) == false, "a page nothing else holds is let go")
end
-- 0.5.1: a page the game has shut down (ViewWrapper.Shutdown sets view
-- to nil) is forgotten: no sends, no new listeners on it
oUI.view = nil
check(Results.SendToPage("hub", "T_Answer", 2) == false, "a shut-down page gets no sends")
Results.AddPageEvent("T_Late", function() end)
GameScript.OnAdvance({}, 0.016)
check(tListeners.T_Late == nil, "no listener is added to a shut-down page")
oUI.view = {}
check(Results.SendToPage("hub", "T_Answer", 3) == false, "and it stays forgotten")

-- 8. shutdown: test packs' shutdown functions first (they may yield), then
-- the lab unmaps its overlay, then the game's own
local tOrder = {}
Results.AddShutdown("t-shut", function()
	coroutine.yield()
	tOrder[#tOrder + 1] = tOverlay.bMapped and "pack before lab" or "pack after lab"
end)
local coShut = coroutine.create(function() package.loaded["game.gamescript"].OnPrepareToShutdown({}) end)
while coroutine.status(coShut) ~= "dead" do
	assert(coroutine.resume(coShut))
end
check(tOrder[1] == "pack before lab", "a test pack's shutdown runs (and may yield) before the lab unmaps its overlay")
check(tOverlay.bUnloaded and not tOverlay.bMapped, "overlay unmapped and unloaded at shutdown")
check(nShutdowns == 1, "game's own shutdown still runs")

-- reports replayed from the queue carry their time: one that is not newer
-- than the stored line is skipped; on a tie the stored line stays
Results.Report("lab", "order", "ok", "stored at 10", 10)
Results.Report("lab", "order", "fail", "queued at 5", 5)
check(string.find(select(2, line("order")) or "", "stored at 10", 1, true), "an older queued report doesn't replace a newer line")
Results.Report("lab", "order", "fail", "queued at 10", 10)
check(string.find(select(2, line("order")) or "", "stored at 10", 1, true), "a queued report of the same time doesn't replace it either")
Results.Report("lab", "order", "fail", "queued at 11", 11)
check(string.find(select(2, line("order")) or "", "queued at 11", 1, true), "a newer queued report replaces it")

-- a Lua report sent twice counts twice (a hook applied twice must show);
-- a page re-sending the identical line does not
Results.Report("lab", "twice", "ok", "same detail")
Results.Report("lab", "twice", "ok", "same detail")
check(string.find(Results.PageText(), "\tlab\ttwice\tok\t2\t", 1, true), "an identical Lua report counts again")
Results.ReportFromPage("lab", "resent", "ok", "same detail")
Results.ReportFromPage("lab", "resent", "ok", "same detail")
check(string.find(Results.PageText(), "\tlab\tresent\tok\t1\t", 1, true), "an identical page re-send doesn't")
Results.ReportFromPage("lab", "resent", "ok", "new detail")
check(string.find(Results.PageText(), "\tlab\tresent\tok\t2\t", 1, true), "a changed page line does")

print(string.format("%d passed, %d failed", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
