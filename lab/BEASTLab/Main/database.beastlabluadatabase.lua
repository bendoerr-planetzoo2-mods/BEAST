-----------------------------------------------------------------------
--  Database.BEASTLabLuaDatabase
--
--  BEAST lab pack: the results panel for BEAST's experiments
--  (docs/2026-12-01 Phase 0 prep.md 2.1). Test packs report checks to
--  BEASTLab.Results; the panel shows them in the hub and in parks, and
--  "Copy results" puts them on the Windows clipboard through the game's
--  Lua (api.input.CopyToClipboard, proven by Helix's probe 2026-10-17),
--  ready to paste into chat. Retail game Lua has no other way out: no
--  output, no files, no network.
--
--  The lab is test equipment, so it reaches its page the way PZ2QoL and
--  HelixStorage already do in game, not the way BEAST will (that is what
--  the experiments test):
--   1. loads its UI overlay at boot and maps it on the startup coroutine;
--   2. proves the overlay serves files with a hidden 16x16 check page;
--   3. points the hub (FrontEnd) and park (HUD) views at its launchers:
--      the game's own launcher plus js/mods/beastlab/panel.js;
--   4. unmaps the overlay before the game shuts its UI down.
--  If a step fails, the game's own page is used and the failure is
--  recorded. The lab adds nothing to the game's list of hook modules and
--  writes nothing to saves.
--  Since 0.4.0 it also runs test packs' panel buttons, per-frame ticks and
--  shutdown functions (services in BEASTLab.Results), so a test pack needs
--  no patches of its own. Since 0.5.0 it also loads test packs' page
--  scripts and carries their page events both ways.
--  Uninstall: delete Win64\ovldata\BEASTLab while the game is closed.
-----------------------------------------------------------------------
local global    = _G
local api       = global.api
local pcall     = global.pcall
local pairs     = global.pairs
local ipairs    = global.ipairs
local type      = global.type
local tostring  = global.tostring
local string    = global.string
local table     = global.table
local coroutine = global.coroutine
local setmetatable = global.setmetatable

-- After module(...), bare global names resolve in the module table, not
-- _G (spec 2.56): every global this file uses is a local above. A Lua
-- error at this file's top level crashes the game at start-up (2.55).
local BEASTLab = module(...)

local VERSION      = "0.5.2"
local OVERLAY_NAME = "BEASTLabUI"
local OVERLAY_PATH = "BEASTLab/UI/BEASTLabUI"
local CHECK_PAGE   = "coui://UIGameface/BEASTLab/check.html"

-- the two game views the lab puts its panel on, by controller module
local tViews = {
	["ui.controllers.frontendui"] = {
		sWhere = "hub",
		sVanilla = "coui://UIGameface/Frontend.html",
		sLab = "coui://UIGameface/BEASTLabFrontend.html",
	},
	["ui.controllers.hudui"] = {
		sWhere = "park",
		sVanilla = "coui://UIGameface/HUD.html",
		sLab = "coui://UIGameface/BEASTLabHUD.html",
	},
}

-- sOverlay: none | loading | mapped | failed | unloaded
-- Kept in a global table: a module file can run more than once during
-- start-up (BEASTLab.Results did in session S2), and a second run must
-- not start over (load the overlay again, hook the game twice).
local tState = global.BEASTLabState
if type(tState) ~= "table" then
	tState = { sOverlay = "none", bCheckOk = false, bCheckClosed = false, bWaited = false, oCheck = nil, bBooted = false, nRuns = 0 }
	global.BEASTLabState = tState
end
-- 0.5.0: the pages listening now, by place, and the test packs' events
-- each page object already listens for. Both hold page objects weakly
-- (0.5.2): the game must be free to drop a page. A page the game has shut
-- down (ViewWrapper.Shutdown sets its view to nil) is also forgotten at
-- the next look (0.5.1).
tState.tListening = tState.tListening or setmetatable({}, { __mode = "v" })   -- weak (0.5.2)
tState.tEventsOn = tState.tEventsOn or setmetatable({}, { __mode = "k" })
tState.nEventsSeen = tState.nEventsSeen or 0
tState.nRuns = tState.nRuns + 1

local bResultsOk, Results = pcall(global.require, "BEASTLab.Results")
if not bResultsOk or type(Results) ~= "table" then
	Results = nil
	pcall(function() api.debug.Trace("[BEASTLab] results store failed to load: " .. tostring(Results)) end)
end

local function report(sCheck, sStatus, vDetail)
	if Results ~= nil then
		Results.Report("lab", sCheck, sStatus, vDetail)
	end
end

-- Test packs that start before the lab and can't reach BEASTLab.Results
-- through require leave their reports in a global queue; empty it now.
local function drainQueue()
	local tQueue = global.BEASTLabQueue
	global.BEASTLabQueue = nil
	if Results == nil or type(tQueue) ~= "table" then
		return 0
	end
	for _, t in ipairs(tQueue) do
		Results.Report(t[1], t[2], t[3], t[4], t[5])
	end
	return #tQueue
end

-- Lua 5.3: coroutine.running() returns (thread, isMain).
local function canYield()
	local co, bMain = coroutine.running()
	return co ~= nil and not bMain
end

-----------------------------------------------------------------------
-- Module patches: wrappers on named functions of game modules. A wrapper
-- must stay in place even when the game replaces the module's table after
-- the lab wrapped it: on build 27037565 the lab's main-menu wrapper was
-- lost that way (spec 2.54, 2.57). So the lab checks every patched module
-- after each require and tryrequire (whichever module it was), after each
-- environment manager load and around each ModeHelper.SetModes.
-- Per table and function it remembers the original it wrapped and its
-- wrapper, and wraps again only when (spec 4.10):
--   - the table is new (the game replaced the module's table);
--   - the original is back (the lab's wrapper was dropped);
--   - the module's file ran again into the same table: the function and
--     the table's other functions are all new.
-- A function wrapped over by another mod (only it changed) is reported
-- once and left alone: two mods that re-wrap whatever is on top would
-- wrap each other without end. A wrap that fails is reported once per
-- table and not retried.
-----------------------------------------------------------------------
local tPatches = {}                                 -- key -> patch

local function loadedModule(sKey, sName)
	local tLoaded = global.package and global.package.loaded
	if type(tLoaded) ~= "table" then
		return nil
	end
	return tLoaded[sKey] or (sName and tLoaded[sName]) or nil
end

local function nowText()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	return (bOk and type(n) == "number") and string.format("%.1f s", n) or "?"
end

-- up to 8 of the table's other functions, to tell a module file that ran
-- again (they are new too) from another mod wrapping the lab's (they aren't)
local function snapshot(tModule, tPatch)
	local tSnap, n = {}, 0
	for k, v in pairs(tModule) do
		if type(v) == "function" and not tPatch.tFuncs[k] then
			tSnap[k] = v
			n = n + 1
			if n >= 8 then
				break
			end
		end
	end
	return tSnap
end

local function othersChanged(tModule, tSnap)
	for k, v in pairs(tSnap or {}) do
		if tModule[k] ~= v then
			return true
		end
	end
	return false
end

local function ensure(sKey, tModule, sRoute)
	local tPatch = tPatches[sKey]
	if tPatch == nil or type(tModule) ~= "table" then
		return
	end
	local tRec = tPatch.tTables[tModule]
	local bNewTable = tRec == nil
	if bNewTable then
		tRec = { tFn = {} }
		tPatch.tTables[tModule] = tRec
		tPatch.nTables = tPatch.nTables + 1
	end
	local tDone, tFailed, tLeft, tWhy = {}, {}, {}, {}
	local bRerun = nil
	for _, w in ipairs(tPatch.tWraps) do
		local r = tRec.tFn[w.sFunc]
		local fnNow = tModule[w.sFunc]
		local bWrap, sWhy = false, nil
		if r == nil or r.sState == "absent" then
			if type(fnNow) == "function" then
				bWrap = true
				sWhy = r ~= nil and (w.sFunc .. " appeared") or nil
			elseif r == nil then
				tRec.tFn[w.sFunc] = { sState = "absent" }
				if not w.bOptional then
					tFailed[#tFailed + 1] = w.sFunc .. " is a " .. type(fnNow)
				end
			end
		elseif r.sState == "ours" and fnNow ~= r.fnOurs then
			if fnNow == r.fnOriginal then
				bWrap, sWhy = true, w.sFunc .. " put back: the original was back"
			else
				if bRerun == nil then
					bRerun = othersChanged(tModule, tRec.tSnap)
				end
				if bRerun and type(fnNow) == "function" then
					bWrap, sWhy = true, w.sFunc .. " wrapped again: the module's file ran again into the same table"
				else
					r.sState = "left"
					tLeft[#tLeft + 1] = w.sFunc
				end
			end
		end
		if bWrap then
			local bOk, fnNew = pcall(w.fnMake, fnNow)
			if bOk and type(fnNew) == "function" then
				tModule[w.sFunc] = fnNew
				tRec.tFn[w.sFunc] = { sState = "ours", fnOriginal = fnNow, fnOurs = fnNew }
				tDone[#tDone + 1] = w.sFunc
				if sWhy ~= nil then
					tWhy[#tWhy + 1] = sWhy
				end
			else
				tRec.tFn[w.sFunc] = { sState = "failed" }
				tFailed[#tFailed + 1] = w.sFunc .. ": " .. tostring(fnNew)
			end
		end
	end
	if #tDone > 0 then
		tRec.tSnap = snapshot(tModule, tPatch)
		tPatch.nApplied = tPatch.nApplied + 1
	end
	if #tLeft > 0 then
		report("left " .. sKey, "info", table.concat(tLeft, ", ") .. " wrapped over by another mod at " .. nowText()
			.. " (" .. sRoute .. "): left alone, never wrapped again")
	end
	if #tDone == 0 and #tFailed == 0 then
		return
	end
	local sFailed = #tFailed > 0 and ("; failed: " .. table.concat(tFailed, "; ")) or ""
	if bNewTable and tPatch.nTables == 1 then
		report("patch " .. sKey, #tFailed == 0 and "ok" or "fail", "applied (" .. sRoute .. ")" .. sFailed)
	else
		local sWhy = bNewTable and ("the module's table was replaced (table #" .. tPatch.nTables .. ")") or table.concat(tWhy, "; ")
		report("repatch " .. sKey, #tFailed == 0 and "info" or "fail", "re-applied " .. (tPatch.nApplied > 1 and tPatch.nApplied - 1 or 0)
			.. " time(s); last at " .. nowText() .. " (" .. sRoute .. "): " .. sWhy .. sFailed)
	end
end

local function ensureAll(sRoute)
	for sKey, tPatch in pairs(tPatches) do
		ensure(sKey, loadedModule(sKey, tPatch.sName), sRoute)
	end
end

-- tWraps: { { sFunc = "Init", fnMake = function(fnOld) return wrapper end, bOptional = false }, ... }
local function addPatch(sName, tWraps)
	local sKey = string.lower(sName)
	local tFuncs = {}
	for _, w in ipairs(tWraps) do
		tFuncs[w.sFunc] = true
	end
	tPatches[sKey] = { sName = sName, tWraps = tWraps, tFuncs = tFuncs, tTables = setmetatable({}, { __mode = "k" }), nTables = 0, nApplied = 0 }
	ensure(sKey, loadedModule(sKey, sName), "already loaded")
end

local function installRequireHook()
	local fnRequire = global.require
	global.require = function(sName, ...)
		local tModule = fnRequire(sName, ...)
		if type(sName) == "string" then
			pcall(ensure, string.lower(sName), tModule, "require")
			pcall(ensureAll, "after a require")
		end
		return tModule
	end
	local fnTryRequire = global.tryrequire
	if type(fnTryRequire) == "function" then
		global.tryrequire = function(sName, ...)
			local tModule = fnTryRequire(sName, ...)
			if type(sName) == "string" then
				pcall(ensure, string.lower(sName), tModule, "tryrequire")
				pcall(ensureAll, "after a require")
			end
			return tModule
		end
	end
end

local WRAP_MANAGER_LOAD = { sFunc = "_LoadManagerModule", fnMake = function(fnLoad)
	return function(...)
		local tModule = fnLoad(...)
		pcall(ensureAll, "manager load")
		return tModule
	end
end }

local WRAP_SET_MODES = { sFunc = "SetModes", fnMake = function(fnSetModes)
	return function(...)
		pcall(ensureAll, "before SetModes")
		local tResult = table.pack(fnSetModes(...))
		pcall(ensureAll, "after SetModes")
		return table.unpack(tResult, 1, tResult.n)
	end
end }

-----------------------------------------------------------------------
-- Overlay and check page
-----------------------------------------------------------------------
local function tryMap()
	if tState.sOverlay ~= "loading" then
		return tState.sOverlay == "mapped"
	end
	local bOk, bLoaded = pcall(api.ui2.IsOverlayLoaded, OVERLAY_NAME)
	if not bOk or not bLoaded then
		return false
	end
	local bMapped, sErr = pcall(api.ui2.MapResources, OVERLAY_NAME)
	if not bMapped then
		tState.sOverlay = "failed"
		report("overlay", "fail", "MapResources failed: " .. tostring(sErr))
		return false
	end
	tState.sOverlay = "mapped"
	return true
end

-- A hidden 16x16 view on check.html. Its script fires OnReady, which proves
-- the overlay serves pages before any game view is pointed at the lab's.
local function startCheck()
	local bOk, sErr = pcall(function()
		local ViewWrapper = global.require("UI2.ViewWrapper")
		local oView = ViewWrapper:new()
		oView:Init({
			sViewName = "BEASTLabCheck",
			sViewAddress = CHECK_PAGE,
			bRenderToScreen = false,
			bRenderToFullScreen = false,
			nViewWidth = 16,
			nViewHeight = 16,
			fnOnReadyCallback = function()
				-- an OnReady after the wait gave up counts for nothing
				if not tState.bCheckClosed then
					tState.bCheckOk = true
				end
			end,
		})
		tState.oCheck = oView
	end)
	if not bOk then
		report("overlay", "fail", "check page failed to start: " .. tostring(sErr))
	end
end

-- Only from a coroutine or a shutdown hook: destroying a view inside a
-- view callback deadlocks the UI (PZ2QoL, 2026-10).
local function stopCheck()
	tState.bCheckClosed = true
	if tState.oCheck ~= nil then
		pcall(function() tState.oCheck:Shutdown() end)
		tState.oCheck = nil
	end
end

local function loadOverlay()
	local bOk, sErr = pcall(api.ui2.LoadOverlay, OVERLAY_NAME, OVERLAY_PATH)
	if bOk then
		tState.sOverlay = "loading"
		report("overlay", "info", "load requested")
	else
		tState.sOverlay = "failed"
		report("overlay", "fail", "LoadOverlay failed: " .. tostring(sErr))
	end
end

-- The game unloads its own overlays before shutdown; a mod overlay still
-- mapped then crashes the game (Modding Kit GUIDE.md 4 step 5).
local function unloadOverlay()
	if tState.sOverlay ~= "mapped" and tState.sOverlay ~= "loading" then
		return
	end
	stopCheck()
	pcall(api.ui2.UnmapResources, OVERLAY_NAME)
	if canYield() then
		local nFrames = 0
		while nFrames < 300 do
			local bOk, bDone = pcall(api.ui2.AreResourcesUnmapped, OVERLAY_NAME)
			if not bOk or bDone then
				break
			end
			nFrames = nFrames + 1
			coroutine.yield()
		end
	end
	pcall(api.ui2.UnloadOverlay, OVERLAY_NAME)
	tState.sOverlay = "unloaded"
end

-- test packs' shutdown functions first (they unmap their overlays; never
-- destroy a view here, spec 2.62: close views right after the game's hub
-- page shuts down, 2.64), then the lab's own overlay
local WRAP_SHUTDOWN = { sFunc = "OnPrepareToShutdown", fnMake = function(fnPrepare)
	return function(...)
		if Results ~= nil and type(Results.RunShutdowns) == "function" then
			pcall(Results.RunShutdowns)
		end
		pcall(unloadOverlay)
		return fnPrepare(...)
	end
end }

-----------------------------------------------------------------------
-- Page events. Register only from the view's ready callback: earlier
-- registrations are dropped (PZ2QoL). Each event carries one argument.
--   BEASTLab_Query  ("<known version>|<scripts imported>") -> BEASTLab_Results
--                   "<version>\n<lines>" when the version differs, and
--                   BEASTLab_Scripts "<path>\n<path>..." when the count does
--                   (0.5.0; a 0.4.0 panel sends the version alone)
--   BEASTLab_Copy   (page's clock time)    -> BEASTLab_CopyResult "ok: ..." | "fail: ..."
--   BEASTLab_Report ("test\tcheck\tstatus\tdetail") from page scripts
--   BEASTLab_Action (action id) from a panel button: queued for the next
--                   frame (Results.QueueAction), never run in the callback
--   test packs' events (Results.AddPageEvent): passed to their handlers
-----------------------------------------------------------------------
-- callbacks get (callback argument, event argument); take the event's
local function eventArg(a, b)
	if b ~= nil then
		return b
	end
	if type(a) ~= "table" then
		return a
	end
	return nil
end

local function copyResults(sStamp)
	if Results == nil then
		return "fail: results store not loaded"
	end
	local sText = Results.CopyText(sStamp)
	local bOk, sErr = pcall(function() api.input.CopyToClipboard(sText) end)
	if not bOk then
		return "fail: CopyToClipboard: " .. tostring(sErr)
	end
	local bRead, sBack = pcall(function() return api.input.GetFromClipboard() end)
	if bRead and type(sBack) == "string" then
		sBack = (string.gsub(sBack, "\r\n", "\n"))
		if sBack == sText then
			return "ok: " .. #sText .. " characters copied and read back"
		end
		return "fail: read back " .. #sBack .. " of " .. #sText .. " characters"
	end
	return "ok: " .. #sText .. " characters copied (could not read back)"
end

-- test packs' page events, once per page object (ready callbacks run on
-- every OnReady, spec 2.58, and listeners added there pile up)
local function listenTestEvents(oUI, sWhere)
	if Results == nil or type(Results.PageEvents) ~= "function" then
		return
	end
	local tOn = tState.tEventsOn[oUI]
	if tOn == nil then
		tOn = {}
		tState.tEventsOn[oUI] = tOn
	end
	for _, sEvent in ipairs((Results.PageEvents())) do
		if not tOn[sEvent] then
			tOn[sEvent] = true
			oUI:AddEventListener(sEvent, 1, function(a, b)
				Results.HandlePageEvent(sEvent, sWhere, eventArg(a, b))
			end, oUI)
		end
	end
end

local function listen(oUI, sWhere)
	oUI:AddEventListener("BEASTLab_Query", 1, function(a, b)
		if Results == nil then
			return
		end
		local sArg = tostring(eventArg(a, b))
		local sKnown, sCount = string.match(sArg, "^(.-)|(%d+)$")
		if sKnown == nil then
			sKnown = sArg
		end
		if sCount ~= nil and type(Results.PageScripts) == "function" then
			local sScripts, nScripts = Results.PageScripts()
			if nScripts > 0 and global.tonumber(sCount) ~= nScripts then
				pcall(oUI.TriggerEventAtNextAdvance, oUI, "BEASTLab_Scripts", sScripts)
			end
		end
		local sVersion = tostring(Results.Version())
		if sKnown == sVersion then
			return
		end
		pcall(oUI.TriggerEventAtNextAdvance, oUI, "BEASTLab_Results", sVersion .. "\n" .. Results.PageText())
	end, oUI)
	oUI:AddEventListener("BEASTLab_Copy", 1, function(a, b)
		local bOk, sResult = pcall(copyResults, tostring(eventArg(a, b)))
		if not bOk then
			sResult = "fail: " .. tostring(sResult)
		end
		report("copy (" .. sWhere .. ")", string.sub(sResult, 1, 2) == "ok" and "ok" or "fail", sResult)
		pcall(oUI.TriggerEventAtNextAdvance, oUI, "BEASTLab_CopyResult", sResult)
	end, oUI)
	oUI:AddEventListener("BEASTLab_Report", 1, function(a, b)
		local sLine = eventArg(a, b)
		if Results == nil or type(sLine) ~= "string" then
			return
		end
		local tParts = {}
		for sPart in string.gmatch(sLine .. "\t", "([^\t]*)\t") do
			tParts[#tParts + 1] = sPart
		end
		if type(Results.ReportFromPage) == "function" then
			Results.ReportFromPage(tParts[1], tParts[2], tParts[3], tParts[4])
		else
			Results.Report(tParts[1], tParts[2], tParts[3], tParts[4])
		end
		if tParts[1] == "lab" and string.find(tParts[2] or "", "^panel") then
			tState.bPanelSeen = true
		end
	end, oUI)
	oUI:AddEventListener("BEASTLab_Action", 1, function(a, b)
		local sId = eventArg(a, b)
		if Results ~= nil and type(Results.QueueAction) == "function" and type(sId) == "string" then
			Results.QueueAction(sId, sWhere)
		end
	end, oUI)
	tState.tListening[sWhere] = oUI
	if Results ~= nil and type(Results.SetPage) == "function" then
		Results.SetPage(sWhere, oUI)
	end
	listenTestEvents(oUI, sWhere)
end

-- From the tick: events a test pack added after its page began listening
local function listenNewEvents()
	if Results == nil or type(Results.PageEvents) ~= "function" then
		return
	end
	local _, nEvents = Results.PageEvents()
	if nEvents == tState.nEventsSeen then
		return
	end
	tState.nEventsSeen = nEvents
	for sWhere, oUI in pairs(tState.tListening) do
		if oUI.view == nil then
			tState.tListening[sWhere] = nil
		else
			pcall(listenTestEvents, oUI, sWhere)
		end
	end
end

-----------------------------------------------------------------------
-- When BEAST serves the hub and park pages (its test builds set
-- BEASTPageLayer), the lab doesn't swap them: it registers its panel with
-- BEAST as one more mod, and registers its page events from BEAST's
-- onPage call. If no panel has shown 45 s into the game, the lab copies
-- the results to the clipboard every 15 s instead, so a session can still
-- be read (paste them into chat).
-----------------------------------------------------------------------
local function beastServesPages()
	return type(global.BEASTPageLayer) == "table"
end

local LabEntry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "BEASTLab",
			version = VERSION,
			hub = { scripts = { "js/mods/beastlab/panel.js" } },
			park = { scripts = { "js/mods/beastlab/panel.js" } },
			onPage = function(oView, sWhere)
				local bOk, sErr = pcall(listen, oView, sWhere)
				report(sWhere .. " page", bOk and "ok" or "fail",
					bOk and "BEAST's page ready; lab listening for the panel" or ("listen failed: " .. tostring(sErr)))
			end,
		})
	end,
}

local AUTO_COPY_AFTER = 45
local AUTO_COPY_EVERY = 15
local function autoCopyTick()
	if tState.bPanelSeen or Results == nil then
		return
	end
	local bOk, nNow = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	if not bOk or type(nNow) ~= "number" or nNow < AUTO_COPY_AFTER then
		return
	end
	if tState.nLastAutoCopy ~= nil and nNow - tState.nLastAutoCopy < AUTO_COPY_EVERY then
		return
	end
	tState.nLastAutoCopy = nNow
	report("auto-copy", "info", string.format("no panel yet: results copied to the clipboard at %.0f s; paste them into chat", nNow))
	pcall(copyResults, string.format("auto-copy at %.0f s", nNow))
end

-- also runs the test packs' queued panel actions and ticks (Results.RunFrame)
local WRAP_TICK = { sFunc = "OnAdvance", bOptional = true, fnMake = function(fnOnAdvance)
	return function(oGame, ...)
		pcall(autoCopyTick)
		pcall(listenNewEvents)
		if Results ~= nil and type(Results.RunFrame) == "function" then
			pcall(Results.RunFrame)
		end
		return fnOnAdvance(oGame, ...)
	end
end }

-----------------------------------------------------------------------
-- The hub and park views: point them at the lab's launchers when the
-- overlay is proven, else leave the game's page and record why.
-----------------------------------------------------------------------
local function wrapView(sKey)
	local tView = tViews[sKey]
	local sCheck = tView.sWhere .. " page"
	return { sFunc = "Init", fnMake = function(fnInit)
		return function(oUI, tInitSettings, ...)
			local sAddress = type(tInitSettings) == "table" and tInitSettings.sViewAddress or nil
			if sAddress == tView.sVanilla and beastServesPages() then
				report(sCheck, "info", "left to BEAST (it swaps this page in ViewWrapper.Load)")
				return fnInit(oUI, tInitSettings, ...)
			end
			if sAddress ~= tView.sVanilla then
				if sAddress ~= tView.sLab then
					report(sCheck, "fail", "not swapped: the view opens " .. tostring(sAddress) .. " (another page-swapping mod installed?)")
				end
				return fnInit(oUI, tInitSettings, ...)
			end
			tryMap()
			if tState.sOverlay ~= "mapped" or not tState.bCheckOk then
				report(sCheck, "fail", "game page kept: overlay " .. tState.sOverlay .. ", check page " .. (tState.bCheckOk and "ready" or "not ready"))
				return fnInit(oUI, tInitSettings, ...)
			end
			local tCopy = {}
			for k, v in pairs(tInitSettings) do
				tCopy[k] = v
			end
			tCopy.sViewAddress = tView.sLab
			local fnReady = tInitSettings.fnOnReadyCallback
			tCopy.fnOnReadyCallback = function(...)
				local bOk, sErr = pcall(listen, oUI, tView.sWhere)
				report(sCheck, bOk and "ok" or "fail", bOk and "lab page ready; listening for the panel" or ("listen failed: " .. tostring(sErr)))
				if type(fnReady) == "function" then
					return fnReady(...)
				end
			end
			report(sCheck, "info", "swapped to the lab page; waiting for it to be ready")
			return fnInit(oUI, tCopy, ...)
		end
	end }
end

-----------------------------------------------------------------------
-- Boot. Module load runs inside require and cannot yield, so only the
-- overlay load request happens here; AddContentToCall does the waiting.
-----------------------------------------------------------------------
-- The loaded packs in the order the game lists them: one summary line
-- naming the packs that aren't the game's own, then the full list in
-- lines short enough for the panel.
local function reportPacks()
	local bOk, tNames = pcall(api.content.GetLoadedContentPackDebugNames)
	if not bOk or type(tNames) ~= "table" then
		report("content packs", "info", "unknown: " .. tostring(tNames))
		return
	end
	local tMods, tLines, tLine, nLen = {}, {}, {}, 0
	for i, vName in ipairs(tNames) do
		local sName = tostring(vName)
		if not string.find(sName, "^Content") and sName ~= "GameMain" then
			tMods[#tMods + 1] = sName .. " (" .. i .. ")"
		end
		local sItem = i .. " " .. sName
		if nLen + #sItem > 300 and #tLine > 0 then
			tLines[#tLines + 1] = table.concat(tLine, ", ")
			tLine, nLen = {}, 0
		end
		tLine[#tLine + 1] = sItem
		nLen = nLen + #sItem + 2
	end
	if #tLine > 0 then
		tLines[#tLines + 1] = table.concat(tLine, ", ")
	end
	report("content packs", "info", #tNames .. " loaded; not the game's own, with list position: "
		.. (#tMods > 0 and table.concat(tMods, ", ") or "none"))
	for i, sLine in ipairs(tLines) do
		report("pack order " .. i, "info", sLine)
	end
end

if tState.bBooted then
	report("database file", "info", "ran " .. tState.nRuns .. " times; boot kept from the first run")
else
	tState.bBooted = true
	report("boot", "info", "BEASTLab " .. VERSION .. " starting")
	local bBootOk, sBootErr = pcall(function()
		local nQueued = drainQueue()
		if nQueued > 0 then
			report("queue", "info", nQueued .. " reports from packs that started before the lab")
		end
		reportPacks()
		installRequireHook()
		addPatch("Environment.Environment", { WRAP_MANAGER_LOAD })
		addPatch("GameHelpers.ModeHelper", { WRAP_SET_MODES })
		addPatch("Game.GameScript", { WRAP_SHUTDOWN, WRAP_TICK })
		addPatch("UI.Controllers.FrontEndUI", { wrapView("ui.controllers.frontendui") })
		addPatch("UI.Controllers.HUDUI", { wrapView("ui.controllers.hudui") })
		loadOverlay()
	end)
	report("boot", bBootOk and "ok" or "fail", bBootOk and ("BEASTLab " .. VERSION .. " loaded") or tostring(sBootErr))
end

-- Runs on the game's startup coroutine. Bounded: a broken overlay costs a
-- few seconds once, and the game's own pages stay in place.
BEASTLab.AddContentToCall = function(_tContentToCall)
	-- the lab's registration with BEAST, only when BEAST serves the pages
	-- (BEAST's name sorts before the lab's, so it has started by now)
	if not tState.bEntryAdded and beastServesPages() then
		tState.bEntryAdded = true
		table.insert(_tContentToCall, LabEntry)
	end
	if tState.bWaited or not canYield() then
		return
	end
	tState.bWaited = true
	local nFrames = 0
	while tState.sOverlay == "loading" and nFrames < 300 do
		if tryMap() then
			break
		end
		nFrames = nFrames + 1
		coroutine.yield()
	end
	if tState.sOverlay ~= "mapped" then
		report("overlay", "fail", "not mapped after " .. nFrames .. " frames: " .. tState.sOverlay)
		return
	end
	startCheck()
	local nCheck = 0
	while not tState.bCheckOk and nCheck < 180 do
		nCheck = nCheck + 1
		coroutine.yield()
	end
	-- stopped either way (on the startup coroutine, never in a view callback),
	-- so a late OnReady can't turn the swap on after "overlay fail" was reported
	stopCheck()
	if tState.bCheckOk then
		report("overlay", "ok", "mapped after " .. nFrames .. " frames; check page ready after " .. nCheck)
	else
		report("overlay", "fail", "mapped, but the check page sent no OnReady in " .. nCheck .. " frames")
	end
end
