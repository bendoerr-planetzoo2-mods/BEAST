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

local BEASTLab = module(...)

local VERSION      = "0.3.0.1"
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
-- Module patches, applied once per module: when it loads, or at once if
-- it already has. Several routes, as PZ2QoL found it needs: modules some
-- engine code loads with a copy of require taken before mods boot never
-- pass the require hook, so loaded modules are also swept after each
-- environment manager load and around each ModeHelper.SetModes.
-----------------------------------------------------------------------
local tPatches = {}
local tApplied = {}

local function loadedModule(sKey, sName)
	local tLoaded = global.package and global.package.loaded
	if type(tLoaded) ~= "table" then
		return nil
	end
	return tLoaded[sKey] or (sName and tLoaded[sName]) or nil
end

local function applyPatch(sKey, tModule, sRoute)
	local fnPatch = tPatches[sKey]
	if fnPatch == nil or tApplied[sKey] or type(tModule) ~= "table" then
		return
	end
	tApplied[sKey] = true
	local bOk, sErr = pcall(fnPatch, tModule)
	report("patch " .. sKey, bOk and "ok" or "fail", bOk and ("applied (" .. sRoute .. ")") or tostring(sErr))
end

local function addPatch(sName, fnPatch)
	local sKey = string.lower(sName)
	tPatches[sKey] = fnPatch
	applyPatch(sKey, loadedModule(sKey, sName), "already loaded")
end

local function sweep(sRoute)
	for sKey in pairs(tPatches) do
		if not tApplied[sKey] then
			applyPatch(sKey, loadedModule(sKey), sRoute)
		end
	end
end

local function installRequireHook()
	local fnRequire = global.require
	global.require = function(sName, ...)
		local tModule = fnRequire(sName, ...)
		if type(sName) == "string" then
			applyPatch(string.lower(sName), tModule, "require")
		end
		return tModule
	end
	local fnTryRequire = global.tryrequire
	if type(fnTryRequire) == "function" then
		global.tryrequire = function(sName, ...)
			local tModule = fnTryRequire(sName, ...)
			if type(sName) == "string" then
				applyPatch(string.lower(sName), tModule, "tryrequire")
			end
			return tModule
		end
	end
end

local function patchEnvironment(Environment)
	local fnLoad = Environment._LoadManagerModule
	if type(fnLoad) ~= "function" then
		error("Environment has no _LoadManagerModule")
	end
	Environment._LoadManagerModule = function(...)
		local tModule = fnLoad(...)
		pcall(sweep, "manager load")
		return tModule
	end
end

local function patchModeHelper(ModeHelper)
	local fnSetModes = ModeHelper.SetModes
	if type(fnSetModes) ~= "function" then
		error("ModeHelper has no SetModes")
	end
	ModeHelper.SetModes = function(...)
		pcall(sweep, "before SetModes")
		local tResult = table.pack(fnSetModes(...))
		pcall(sweep, "after SetModes")
		return table.unpack(tResult, 1, tResult.n)
	end
end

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

local function patchGameScript(GameScript)
	local fnPrepare = GameScript.OnPrepareToShutdown
	if type(fnPrepare) ~= "function" then
		error("GameScript has no OnPrepareToShutdown")
	end
	GameScript.OnPrepareToShutdown = function(...)
		pcall(unloadOverlay)
		return fnPrepare(...)
	end
end

-----------------------------------------------------------------------
-- Page events. Register only from the view's ready callback: earlier
-- registrations are dropped (PZ2QoL). Each event carries one argument.
--   BEASTLab_Query  (page's known version) -> BEASTLab_Results "<version>\n<lines>"
--   BEASTLab_Copy   (page's clock time)    -> BEASTLab_CopyResult "ok: ..." | "fail: ..."
--   BEASTLab_Report ("test\tcheck\tstatus\tdetail") from page scripts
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

local function listen(oUI, sWhere)
	oUI:AddEventListener("BEASTLab_Query", 1, function(a, b)
		if Results == nil then
			return
		end
		local sVersion = tostring(Results.Version())
		if tostring(eventArg(a, b)) == sVersion then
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

local function patchGameScriptTick(GameScript)
	local fnOnAdvance = GameScript.OnAdvance
	if type(fnOnAdvance) ~= "function" then
		error("GameScript has no OnAdvance")
	end
	GameScript.OnAdvance = function(oGame, ...)
		pcall(autoCopyTick)
		return fnOnAdvance(oGame, ...)
	end
end

-----------------------------------------------------------------------
-- The hub and park views: point them at the lab's launchers when the
-- overlay is proven, else leave the game's page and record why.
-----------------------------------------------------------------------
local function patchView(sKey)
	local tView = tViews[sKey]
	local sCheck = tView.sWhere .. " page"
	return function(Controller)
		local fnInit = Controller.Init
		if type(fnInit) ~= "function" then
			error("no Init")
		end
		Controller.Init = function(oUI, tInitSettings, ...)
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
	end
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
		addPatch("Environment.Environment", patchEnvironment)
		addPatch("GameHelpers.ModeHelper", patchModeHelper)
		addPatch("Game.GameScript", function(GameScript)
			patchGameScript(GameScript)
			local bTick, sTickErr = pcall(patchGameScriptTick, GameScript)
			if not bTick then
				report("auto-copy", "fail", "no tick, so no auto-copy: " .. tostring(sTickErr))
			end
		end)
		addPatch("UI.Controllers.FrontEndUI", patchView("ui.controllers.frontendui"))
		addPatch("UI.Controllers.HUDUI", patchView("ui.controllers.hudui"))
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
