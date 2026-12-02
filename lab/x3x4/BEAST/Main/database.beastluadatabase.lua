-----------------------------------------------------------------------
--  Database.BEASTLuaDatabase  (S4 TEST BUILD: not BEAST)
--
--  BEAST phase 0 test pack for session S4: experiments X3 (the launcher
--  swap; one page loading several mods' scripts) and X4 (the mod list
--  reaching the page). docs/2026-12-01 Initial Spec.md 4.1-4.4, 4.18, 5.
--   - registration as in X7: Setup collects AddBEASTMod from every pack.
--     A mod may name scripts for the hub and park pages
--     (hub = { scripts = { "js/mods/<mod>/<file>.js" } }, park = ...)
--     and an onPage(oView, sWhere) function that BEAST calls from the
--     page's ready callback (where a mod registers its page events);
--   - the launcher swap (4.3): one hook on the base page loader,
--     UI2.ViewWrapper.Load, through the hook dispatcher from S3. Pages
--     are data: game launcher -> BEAST launcher (v0: Frontend.html,
--     HUD.html). The BEAST launcher is the game's two script tags plus
--     js/beast/beast.js. Subclasses copy ViewWrapper's functions when
--     they are created (common.object), so the hook must be in place
--     before the page controllers load (they load after mods, 2.45);
--   - fail-safe (4.18): no swap unless BEAST's own overlay is mapped and
--     its check page answered;
--   - the mod list (4.4, X4): pushed to the page from its ready callback
--     and answered whenever the page asks (BEAST_Hello).
--  State lives in one global table, BEASTTestState (spec 2.46). Writes
--  nothing to saves. Uninstall: delete Win64\ovldata\BEAST while the
--  game is closed.
-----------------------------------------------------------------------
local global       = _G
local api          = global.api
local pcall        = global.pcall
local type         = global.type
local tostring     = global.tostring
local tonumber     = global.tonumber
local ipairs       = global.ipairs
local pairs        = global.pairs
local select       = global.select
local string       = global.string
local table        = global.table
local coroutine    = global.coroutine

local Pack = module(...)

local PACK         = "BEAST"
local MAX_ERRORS   = 3
local OVERLAY_NAME = "BEASTUI"
local OVERLAY_PATH = "BEAST/UI/BEASTUI"
local CHECK_PAGE   = "coui://UIGameface/BEAST/check.html"

-- the pages BEAST serves: game launcher -> BEAST launcher (4.3)
local PAGES = {
	["coui://UIGameface/Frontend.html"] = { sWhere = "hub", sLauncher = "coui://UIGameface/BEASTFrontend.html" },
	["coui://UIGameface/HUD.html"]      = { sWhere = "park", sLauncher = "coui://UIGameface/BEASTHUD.html" },
}

local S = global.BEASTTestState
if type(S) ~= "table" then
	S = {
		nRuns = 0, bBooted = false, tMods = {}, tTargets = {},
		sOverlay = "none", bCheckOk = false, bWaited = false, oCheck = nil,
		tAddresses = {}, tAddressOrder = {}, tSwaps = {},
	}
	global.BEASTTestState = S
end
S.nRuns = S.nRuns + 1
-- tells the lab that BEAST serves the hub and park pages (it then leaves them to BEAST)
global.BEASTPageLayer = { tPages = PAGES }

-- reports to the lab's store, or a timed queue the lab empties (as in S2)
local function report(sTest, sCheck, sStatus, vDetail)
	local Results = global.package.loaded["beastlab.results"]
	if type(Results) ~= "table" then
		local bOk, t = pcall(global.tryrequire, "BEASTLab.Results")
		Results = (bOk and type(t) == "table") and t or nil
	end
	if Results ~= nil then
		Results.Report(sTest, sCheck, sStatus, vDetail)
	else
		local bOk, nTime = pcall(function() return api.time.GetTotalTimeUnscaled() end)
		global.BEASTLabQueue = global.BEASTLabQueue or {}
		table.insert(global.BEASTLabQueue, { sTest, sCheck, sStatus, vDetail, bOk and nTime or nil })
	end
end

local function canYield()
	local co, bMain = coroutine.running()
	return co ~= nil and not bMain
end

-----------------------------------------------------------------------
-- Hooks (4.10, 4.10a; as in S3)
-----------------------------------------------------------------------
local function fault(target, h, sErr)
	h.nErrors = h.nErrors + 1
	h.sLastError = tostring(sErr)
	if h.nErrors >= MAX_ERRORS and not h.bOff then
		h.bOff = true
		report("hooks", "off: " .. h.sMod .. " " .. target.sName, "fail", "switched off after " .. h.nErrors .. " errors; last: " .. h.sLastError)
	end
end

local function runHooks(target, sWhen, ...)
	for _, h in ipairs(target.tList) do
		local fn = h[sWhen]
		if fn ~= nil and not h.bOff then
			local bOk, sErr = pcall(fn, ...)
			if not bOk then
				fault(target, h, sErr)
			end
		end
	end
end

local function makeDispatcher(target)
	return function(...)
		pcall(runHooks, target, "before", ...)
		local tResult = table.pack(target.fnOriginal(...))
		pcall(runHooks, target, "after", ...)
		return table.unpack(tResult, 1, tResult.n)
	end
end

local function installTarget(target, tModule, sRoute)
	if target.bInstalled or type(tModule) ~= "table" then
		return
	end
	local fn = tModule[target.sFunc]
	target.bInstalled = true
	if type(fn) ~= "function" then
		report("hooks", "install " .. target.sName, "fail", target.sFunc .. " is a " .. type(fn))
		return
	end
	target.fnOriginal = fn
	tModule[target.sFunc] = makeDispatcher(target)
	report("hooks", "install " .. target.sName, "ok", "dispatcher in place (" .. sRoute .. ")")
end

local function loadedModule(sKey)
	local tLoaded = global.package and global.package.loaded
	return type(tLoaded) == "table" and tLoaded[sKey] or nil
end

local function installFor(sKey, tModule, sRoute)
	for _, target in pairs(S.tTargets) do
		if target.sKey == sKey and not target.bInstalled then
			installTarget(target, tModule, sRoute)
		end
	end
end

local function addHook(sMod, tSpec)
	local sKey = string.lower(tSpec.module)
	local sId = sKey .. "|" .. tSpec.func
	local target = S.tTargets[sId]
	if target == nil then
		target = { sKey = sKey, sFunc = tSpec.func, sName = tSpec.module .. "." .. tSpec.func, tList = {}, bInstalled = false }
		S.tTargets[sId] = target
	end
	target.tList[#target.tList + 1] = { sMod = sMod, before = tSpec.before, after = tSpec.after, nErrors = 0, bOff = false }
	installTarget(target, loadedModule(sKey), "already loaded")
end

-----------------------------------------------------------------------
-- BEAST's overlay and check page (as the lab's)
-----------------------------------------------------------------------
local function tryMap()
	if S.sOverlay ~= "loading" then
		return S.sOverlay == "mapped"
	end
	local bOk, bLoaded = pcall(api.ui2.IsOverlayLoaded, OVERLAY_NAME)
	if not bOk or not bLoaded then
		return false
	end
	local bMapped, sErr = pcall(api.ui2.MapResources, OVERLAY_NAME)
	if not bMapped then
		S.sOverlay = "failed"
		report("BEAST", "overlay", "fail", "MapResources failed: " .. tostring(sErr))
		return false
	end
	S.sOverlay = "mapped"
	return true
end

local function startCheck()
	local bOk, sErr = pcall(function()
		local ViewWrapper = global.require("UI2.ViewWrapper")
		local oView = ViewWrapper:new()
		oView:Init({
			sViewName = "BEASTCheck", sViewAddress = CHECK_PAGE,
			bRenderToScreen = false, bRenderToFullScreen = false, nViewWidth = 16, nViewHeight = 16,
			fnOnReadyCallback = function() S.bCheckOk = true end,
		})
		S.oCheck = oView
	end)
	if not bOk then
		report("BEAST", "overlay", "fail", "check page failed to start: " .. tostring(sErr))
	end
end

local function stopCheck()
	if S.oCheck ~= nil then
		pcall(function() S.oCheck:Shutdown() end)
		S.oCheck = nil
	end
end

local function unloadOverlay()
	if S.sOverlay ~= "mapped" and S.sOverlay ~= "loading" then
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
	S.sOverlay = "unloaded"
end

-----------------------------------------------------------------------
-- The mod list (4.4, X4)
-----------------------------------------------------------------------
local function jsonString(v)
	return '"' .. (string.gsub(tostring(v), '[%c"\\]', function(c)
		return string.format("\\u%04x", string.byte(c))
	end)) .. '"'
end

local function validScript(s)
	return type(s) == "string" and string.find(s, "^js/[%w_/%-%.]+%.js$") ~= nil and not string.find(s, "%.%.")
end

-- {"where":"hub","via":"push","mods":[{"name":"AlphaTest","scripts":["js/mods/alphatest/mark.js"]}, ...]}
local function modListJson(sWhere, sVia)
	local tModsJson = {}
	for _, tMod in ipairs(S.tMods) do
		local tPage = tMod[sWhere]
		if type(tPage) == "table" and type(tPage.scripts) == "table" then
			local tScripts = {}
			for _, s in ipairs(tPage.scripts) do
				if validScript(s) then
					tScripts[#tScripts + 1] = jsonString(s)
				else
					report("X4", "script refused (" .. tMod.name .. ")", "fail", "not a js/...js path: " .. tostring(s))
				end
			end
			tModsJson[#tModsJson + 1] = '{"name":' .. jsonString(tMod.name) .. ',"scripts":[' .. table.concat(tScripts, ",") .. ']}'
		end
	end
	return '{"where":' .. jsonString(sWhere) .. ',"via":' .. jsonString(sVia) .. ',"mods":[' .. table.concat(tModsJson, ",") .. ']}'
end

local function eventArg(a, b)
	if b ~= nil then
		return b
	end
	if type(a) ~= "table" then
		return a
	end
	return nil
end

-- runs in the page's ready callback: the mods' page hooks, BEAST's page
-- events, then the list pushed to the page
local function onReady(oView, sWhere)
	local tCalled = {}
	for _, tMod in ipairs(S.tMods) do
		if type(tMod.onPage) == "function" then
			local bOk, sErr = pcall(tMod.onPage, oView, sWhere)
			tCalled[#tCalled + 1] = tMod.name .. (bOk and "" or (" (error: " .. tostring(sErr) .. ")"))
		end
	end
	local sJson = modListJson(sWhere, "push")
	local sAnswer = modListJson(sWhere, "ask")
	local nAsked = 0
	oView:AddEventListener("BEAST_Hello", 1, function(a, b)
		nAsked = nAsked + 1
		pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_Mods", sAnswer)
		if nAsked == 1 then
			report("X4", "page asked for the list (" .. sWhere .. ")", "info", "answered with " .. #sAnswer .. " characters")
		end
	end, oView)
	pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_Mods", sJson)
	report("X4", "list pushed (" .. sWhere .. ")", "ok", #sJson .. " characters at the page's ready callback; mods' onPage called: "
		.. (#tCalled > 0 and table.concat(tCalled, ", ") or "none"))
end

-----------------------------------------------------------------------
-- X3: the launcher swap on UI2.ViewWrapper.Load
-----------------------------------------------------------------------
local function onLoad(oView)
	if type(oView) ~= "table" then
		return
	end
	local sAddress = oView.sViewAddress
	if type(sAddress) == "string" and S.tAddresses[sAddress] == nil then
		S.tAddresses[sAddress] = true
		S.tAddressOrder[#S.tAddressOrder + 1] = string.gsub(sAddress, "^coui://UIGameface/", "")
		report("X3", "pages opened through ViewWrapper.Load", "info", table.concat(S.tAddressOrder, ", "))
	end
	local tPage = PAGES[sAddress]
	if tPage == nil then
		return
	end
	if not (S.sOverlay == "mapped" and S.bCheckOk) then
		report("X3", "swap " .. tPage.sWhere, "fail", "game page kept: BEAST's overlay " .. S.sOverlay
			.. ", check page " .. (S.bCheckOk and "ready" or "not ready") .. " (fail-safe 4.18)")
		return
	end
	oView.sViewAddress = tPage.sLauncher
	S.tSwaps[tPage.sWhere] = (S.tSwaps[tPage.sWhere] or 0) + 1
	report("X3", "swap " .. tPage.sWhere, "ok", "ViewWrapper.Load hook swapped " .. sAddress .. " for " .. tPage.sLauncher)
	oView:RunWhenReady(function()
		local bOk, sErr = pcall(onReady, oView, tPage.sWhere)
		if not bOk then
			report("X4", "ready (" .. tPage.sWhere .. ")", "fail", tostring(sErr))
		end
	end)
end

-----------------------------------------------------------------------
-- Registration (X7)
-----------------------------------------------------------------------
local BEASTEntry = {
	Setup = function(...)
		local bOk, sErr = pcall(function()
			local Main = global.require("Database.Main")
			Main.CallOnContent("AddBEASTMod", function(tMod)
				if type(tMod) == "table" and type(tMod.name) == "string" then
					S.tMods[#S.tMods + 1] = tMod
				end
			end)
		end)
		local tNames = {}
		for _, tMod in ipairs(S.tMods) do
			tNames[#tNames + 1] = tMod.name
		end
		report("X7", "registration", bOk and "ok" or "fail", bOk and (#S.tMods .. " mods: " .. table.concat(tNames, ", ")) or tostring(sErr))
	end,
}

-----------------------------------------------------------------------
-- Boot (once)
-----------------------------------------------------------------------
if S.bBooted then
	report("BEAST", "file runs", "info", "database file ran " .. S.nRuns .. " times; boot kept from the first run")
else
	S.bBooted = true
	local bBootOk, sBootErr = pcall(function()
		local fnRequire = global.require
		global.require = function(sName, ...)
			local tModule = fnRequire(sName, ...)
			if type(sName) == "string" then
				installFor(string.lower(sName), tModule, "require")
			end
			return tModule
		end
		local fnTryRequire = global.tryrequire
		if type(fnTryRequire) == "function" then
			global.tryrequire = function(sName, ...)
				local tModule = fnTryRequire(sName, ...)
				if type(sName) == "string" then
					installFor(string.lower(sName), tModule, "tryrequire")
				end
				return tModule
			end
		end
		addHook(PACK, { module = "UI2.ViewWrapper", func = "Load", before = onLoad })
		-- whether the page controllers already exist (they copy Load when created)
		local tEarly = {}
		for _, sKey in ipairs({ "ui.controllers.frontendui", "ui.controllers.hudui" }) do
			if loadedModule(sKey) ~= nil then
				tEarly[#tEarly + 1] = sKey
			end
		end
		report("X3", "page controllers at boot", #tEarly == 0 and "ok" or "fail",
			#tEarly == 0 and "not loaded yet: they will copy the hooked Load" or ("already loaded (copied the unhooked Load): " .. table.concat(tEarly, ", ")))
		local bOk, sErr = pcall(api.ui2.LoadOverlay, OVERLAY_NAME, OVERLAY_PATH)
		if bOk then
			S.sOverlay = "loading"
		else
			S.sOverlay = "failed"
			report("BEAST", "overlay", "fail", "LoadOverlay failed: " .. tostring(sErr))
		end
		local GameScript = loadedModule("game.gamescript")
		if type(GameScript) == "table" and type(GameScript.OnPrepareToShutdown) == "function" then
			local fnPrepare = GameScript.OnPrepareToShutdown
			GameScript.OnPrepareToShutdown = function(...)
				pcall(unloadOverlay)
				return fnPrepare(...)
			end
		end
	end)
	report("BEAST", "boot", bBootOk and "ok" or "fail", bBootOk and "S4 test build loaded" or tostring(sBootErr))
end

-- On the game's startup coroutine, in pack order (spec 2.35): join the
-- hook list, then wait (bounded) for BEAST's overlay and check page.
Pack.AddContentToCall = function(tContentToCall)
	table.insert(tContentToCall, BEASTEntry)
	if S.bWaited or not canYield() then
		return
	end
	S.bWaited = true
	local nFrames = 0
	while S.sOverlay == "loading" and nFrames < 300 do
		if tryMap() then
			break
		end
		nFrames = nFrames + 1
		coroutine.yield()
	end
	if S.sOverlay ~= "mapped" then
		report("BEAST", "overlay", "fail", "not mapped after " .. nFrames .. " frames: " .. S.sOverlay)
		return
	end
	startCheck()
	local nCheck = 0
	while not S.bCheckOk and nCheck < 180 do
		nCheck = nCheck + 1
		coroutine.yield()
	end
	if S.bCheckOk then
		stopCheck()
		report("BEAST", "overlay", "ok", "mapped after " .. nFrames .. " frames; check page ready after " .. nCheck)
	else
		report("BEAST", "overlay", "fail", "mapped, but the check page sent no OnReady in " .. nCheck .. " frames")
	end
end
