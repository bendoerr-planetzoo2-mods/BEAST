-- BEAST.Swap: open BEAST's pages instead of the game's, and send them their mods.
--
-- When the game loads a page that is in BEAST.Pages, BEAST opens its own page instead: the
-- game's two scripts plus js/beast/beast.js. The game's page stays if BEAST's overlay or check
-- page isn't ready, or if the fail-safe switched the mods off.
--
-- When the page is ready, once per view:
-- 1. Each mod's onPage(view, where) runs, with where "hub" or "park". The game's own ready work
--    comes later, so onPage can't use the game's page state.
-- 2. The page gets its mod list (BEAST_List). It can ask for it again (BEAST_Hello).
-- 3. The page gets its mods' saved data (BEAST.Store.AttachView).
--
-- BEAST keeps views only in weak tables, so it never keeps a closed one alive.

local global       = _G
local pcall        = global.pcall
local type         = global.type
local tostring     = global.tostring
local ipairs       = global.ipairs
local setmetatable = global.setmetatable
local string       = global.string
local tonumber     = global.tonumber
local math         = global.math

local Swap = module(...)

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tSwap) ~= "table" then
	S.tSwap = {
		tSwaps = {},                                   -- "hub" or "park" -> how often BEAST opened its own page
		tKept = {},                                    -- "hub" or "park" -> why the game's page stayed
		tHooked = setmetatable({}, { __mode = "k" }),  -- views whose ready work is registered
		tDone = setmetatable({}, { __mode = "k" }),    -- views whose ready work has run
		tStarted = setmetatable({}, { __mode = "k" }), -- views where beast.js has started
		tPushFrames = setmetatable({}, { __mode = "k" }),   -- view -> the game frame in which it got its mod list
		tTimingFrames = setmetatable({}, { __mode = "k" }), -- view -> the game frame of its last row-badge timing
		tTiming = {},                                       -- "hub" or "park" -> the last row-badge timing
		nPushes = 0,
		nAnswers = 0,
		nReports = 0,
	}
end
local W = S.tSwap
-- The timing of a page's animal data has its own frame counts. These fields are added here,
-- because W may already exist.
W.tDataFrames = W.tDataFrames or setmetatable({}, { __mode = "k" })  -- view -> the game frame of its last animal-data timing
W.tDataTiming = W.tDataTiming or {}                                   -- "hub" or "park" -> the last animal-data timing
W.tViews = W.tViews or setmetatable({}, { __mode = "k" })            -- ready view -> "hub" or "park"
W.tNotices = W.tNotices or {}                                         -- { mod, text } for every page's banner, each once
W.nWorldSends = W.nWorldSends or 0

local MAX_NOTICES = 10

local log = global.require("BEAST.Log").Append
local need = global.require("BEAST.Modules").Loader()

local function pageFor(sAddress)
	local Pages = need("BEAST.Pages")
	for _, tPage in ipairs(Pages and Pages.tPages or {}) do
		if tPage.sAddress == sAddress then
			return tPage
		end
	end
	return nil
end

local function copy(t)
	local tOut = {}
	for i, v in ipairs(t or {}) do
		tOut[i] = v
	end
	return tOut
end

-- What a page gets in BEAST_List. Its mods are only those that are ready and have files for this
-- page.
Swap.ListFor = function(sWhere, sVia)
	local Core = need("BEAST.Core")
	local tMods = {}
	for _, tRec in ipairs(Core and Core.Mods() or {}) do
		local tSpec = (sWhere == "hub" and tRec.tHub) or (sWhere == "park" and tRec.tPark) or nil
		if tRec.sStatus == "ready" and tSpec ~= nil then
			-- The mod's own pages that belong on this one
			local tModPages = nil
			if tRec.tModPages ~= nil then
				local ModPages = need("BEAST.ModPages")
				tModPages = ModPages and ModPages.ListFor(tRec, sWhere) or nil
			end
			tMods[#tMods + 1] = { name = tRec.sName, version = tRec.sVersion, css = copy(tSpec.tCss), scripts = copy(tSpec.tScripts),
				store = tRec.tStore ~= nil, settings = tRec.tSettings ~= nil, pages = tModPages }
		end
	end
	-- Skipped mods, for the line on the page that shows which mods are loaded
	local tSkipped = {}
	for _, t in ipairs(Core and Core.Skipped() or {}) do
		tSkipped[#tSkipped + 1] = { name = t.sName, why = t.sWhy }
	end
	for _, tRec in ipairs(Core and Core.Mods() or {}) do
		if tRec.sStatus == "skipped" then
			tSkipped[#tSkipped + 1] = { name = tRec.sName, why = tRec.sWhy }
		end
	end
	local World = need("BEAST.World")
	-- Whether the hub is open, for a page that loads after the last hub-open or hub-close. nil until
	-- BEAST.World has seen a world: the page then assumes that it is open.
	local bHubOpen = nil
	if sWhere == "hub" and World ~= nil and World.State ~= nil and World.State().sWhere ~= nil then
		bHubOpen = World.State().bHubOpen == true
	end
	local tNotices = {}
	for i, t in ipairs(W.tNotices) do
		tNotices[i] = { mod = t.mod, text = t.text }
	end
	local Settings = need("BEAST.Settings")
	local tSettings = {}
	if Settings ~= nil then
		local bOk, t = pcall(Settings.ListFor)
		tSettings = bOk and t or {}
	end
	return { where = sWhere, via = sVia, beast = Core and Core.VERSION or "?", mods = tMods, skipped = tSkipped, hubOpen = bHubOpen,
		notices = tNotices, settings = tSettings }
end

-- Show a problem of BEAST's own in every page's banner, also on pages that load later. Each
-- text is shown once.
Swap.Notice = function(sMod, sText)
	sMod, sText = tostring(sMod), tostring(sText)
	for _, t in ipairs(W.tNotices) do
		if t.mod == sMod and t.text == sText then
			return
		end
	end
	if #W.tNotices >= MAX_NOTICES then
		return
	end
	W.tNotices[#W.tNotices + 1] = { mod = sMod, text = sText }
	for oView in global.pairs(W.tViews) do
		pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_Notice", { mod = sMod, text = sText })
	end
end

-- Show a text in the banner of the pages that are open now. For things that can happen again,
-- such as server errors, which would use up MAX_NOTICES. A page shows the same text only once.
Swap.Flash = function(sMod, sText)
	Swap.Broadcast("BEAST_Notice", { mod = tostring(sMod), text = tostring(sText) })
end

-- Send an event to every open page
Swap.Broadcast = function(sEvent, tData)
	for oView in global.pairs(W.tViews) do
		pcall(oView.TriggerEventAtNextAdvance, oView, sEvent, tData)
	end
end

-- Send an event to the open hub or park page
Swap.BroadcastTo = function(sWhere, sEvent, tData)
	for oView, sAt in global.pairs(W.tViews) do
		if sAt == sWhere then
			pcall(oView.TriggerEventAtNextAdvance, oView, sEvent, tData)
		end
	end
end

-- Tell the pages what has opened or closed. The hub page stays loaded in a park, and its animal
-- rows stay in it, so it can't see this for itself.
Swap.OnWorld = function(sEvent, tInfo)
	-- The park page closes its mods' pages. The park fetch drops its work.
	if sEvent == "park-close" then
		local ParkFetch = need("BEAST.ParkFetch")
		if ParkFetch ~= nil then
			pcall(ParkFetch.ParkClosed)
		end
		for oView, sWhere in global.pairs(W.tViews) do
			if sWhere == "park" then
				W.nWorldSends = W.nWorldSends + 1
				pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_World", { event = sEvent })
			end
		end
		return
	end
	if sEvent ~= "hub-open" and sEvent ~= "hub-close" then
		return
	end
	for oView, sWhere in global.pairs(W.tViews) do
		if sWhere == "hub" then
			W.nWorldSends = W.nWorldSends + 1
			pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_World", { event = sEvent, hubOpen = sEvent == "hub-open" })
		end
	end
end

-- Handle BEAST_Report, "mod<TAB>status<TAB>text", from beast.js: log it, and note the mod's
-- status on this page
local LEVELS = { fail = "error", error = "error", warn = "warn" }
Swap.OnReport = function(oView, sWhere, vLine)
	W.nReports = W.nReports + 1
	if type(vLine) ~= "string" then
		log("warn", "BEAST", "a page report that isn't text (" .. type(vLine) .. ") from the " .. sWhere .. " page")
		return
	end
	local sMod, sStatus, sText = string.match(vLine, "^([^\t]*)\t([^\t]*)\t(.*)$")
	if sMod == nil then
		sMod, sStatus, sText = "?", "info", vLine
	end
	if sMod == "BEAST" and sStatus == "started" then
		W.tStarted[oView] = true
		-- Log how much of the fail-safe's time limit this took
		local FailSafe = need("BEAST.FailSafe")
		if FailSafe ~= nil and FailSafe.SinceWatch ~= nil then
			local nFrames, nSeconds = FailSafe.SinceWatch(oView)
			if nFrames ~= nil then
				log("info", "BEAST", "beast.js started on the " .. sWhere .. " page " .. nFrames .. " frames and "
					.. (nSeconds and string.format("%.2f", nSeconds) or "?") .. " s after its list (stage e needs "
					.. FailSafe.E_ADVANCES .. " frames and " .. FailSafe.E_SECONDS .. " s)")
			end
		end
	end
	if sMod == "BEAST" and sStatus == "timing" then
		Swap.OnTiming(oView, sWhere, sText)
		return
	end
	if sMod == "BEAST" and sStatus == "datatiming" then
		Swap.OnDataTiming(oView, sWhere, sText)
		return
	end
	local Core = need("BEAST.Core")
	local tRec = Core and Core.Mod and Core.Mod(sMod)
	if tRec ~= nil and (sStatus == "loaded" or sStatus == "fail") then
		tRec.tPages = tRec.tPages or {}
		tRec.tPages[sWhere] = sStatus == "loaded" and "loaded" or "failed"
	end
	log(LEVELS[sStatus] or "info", sMod, sWhere .. " page: " .. sStatus .. ": " .. sText)
end

-- The row badges' timing, which rowcore.js reports every 10 s. The page knows how long its work
-- took, and Lua knows how many game frames went by.
Swap.OnTiming = function(oView, sWhere, sText)
	local t = {}
	for k, v in string.gmatch(sText, "(%a+)=(%-?[%d%.]+)") do
		t[k] = tonumber(v)
	end
	local FailSafe = need("BEAST.FailSafe")
	local nNow = FailSafe and FailSafe.Frames() or 0
	local nFrames = nNow - (W.tTimingFrames[oView] or W.tPushFrames[oView] or nNow)
	W.tTimingFrames[oView] = nNow
	-- passMs and scanMs already include callMs, the mods' own code. reattachMs is -1
	-- unless TIME_REATTACH in rows.js is on, and already includes putBackMs.
	local nPutBack = (t.reattachMs or -1) >= 0 and 0 or (t.putBackMs or 0)
	local nWork = (t.passMs or 0) + (t.scanMs or 0) + math.max(t.reattachMs or -1, 0) + (t.repaintMs or 0) + nPutBack
	local sPer = nFrames > 0 and string.format("%.3f ms a game frame over %d game frames", nWork / nFrames, nFrames)
		or "game frames unknown"
	W.tTiming[sWhere] = { nPerFrame = nFrames > 0 and nWork / nFrames or nil, nWorst = t.passMax, nWorstScan = t.scanMax, nFrames = nFrames, sText = sText }
	log("info", "BEAST", "page work on the " .. sWhere .. " page: " .. sPer .. " (passes " .. tostring(t.passMs) .. " ms, scans "
		.. tostring(t.scanMs or 0) .. " ms, of which mod calls " .. tostring(t.callMs) .. " ms"
		.. ((t.reattachMs or -1) >= 0 and ("; re-attaches " .. tostring(t.reattachMs) .. " ms") or "; re-attaches not timed")
		.. "); worst pass " .. tostring(t.passMax) .. " ms" .. (t.scanMax and (", worst scan " .. tostring(t.scanMax) .. " ms") or "")
		-- The slowest page query, and the slowest row with its slowest mod
		.. (t.queryMax and (", worst page query " .. tostring(t.queryMax) .. " ms") or "")
		.. (t.rowMax and (", slowest row " .. tostring(t.rowMax) .. " ms (" .. (string.match(sText, "rowMod=(%S+)") or "?") .. ")") or "")
		.. "; " .. tostring(t.reattach) .. " re-attaches; " .. tostring(t.passes) .. " passes and "
		.. tostring(t.scans or 0) .. " scans" .. (t.repaintMs and (" and " .. tostring(t.repaints) .. " repaints (" .. tostring(t.repaintMs) .. " ms)") or "")
		-- Refreshes that mods asked for (refreshRowBadges). Each redoes every row.
		.. ((t.refreshes or 0) > 0 and ("; " .. tostring(t.refreshes) .. " refreshes (last " .. (string.match(sText, "refreshMod=(%S+)") or "?") .. ")") or "")
		.. " in " .. tostring(t.window) .. " ms")
	-- On its own line, because the log cuts long lines
	local nBacks = (t.scanPutBacks or 0) + (t.passPutBacks or 0)
	if (t.putBackMs or 0) > 0 or nBacks > 0 then
		log("info", "BEAST", "put-backs on the " .. sWhere .. " page: " .. tostring(t.putBackMs or 0) .. " ms, slowest "
			.. tostring(t.putBackMax or 0) .. " ms"
			-- How many badge boxes a scan or a pass had to put back
			.. (nBacks > 0 and ("; " .. tostring(t.scanPutBacks or 0) .. " scan and " .. tostring(t.passPutBacks or 0) .. " pass put-backs") or "")
			.. " in " .. tostring(t.window) .. " ms")
	end
end

-- The animal data's timing, which datacore.js reports every 10 s
Swap.OnDataTiming = function(oView, sWhere, sText)
	local t = {}
	for k, v in string.gmatch(sText, "(%a+)=(%-?[%d%.]+)") do
		t[k] = tonumber(v)
	end
	local FailSafe = need("BEAST.FailSafe")
	local nNow = FailSafe and FailSafe.Frames() or 0
	local nFrames = nNow - (W.tDataFrames[oView] or W.tPushFrames[oView] or nNow)
	W.tDataFrames[oView] = nNow
	-- Slices are BEAST's own work, subscribers the mods' code
	local nWork = (t.sliceMs or 0) + (t.subMs or 0)
	local sPer = nFrames > 0 and string.format("%.3f ms a game frame over %d game frames", nWork / nFrames, nFrames)
		or "game frames unknown"
	W.tDataTiming[sWhere] = { nPerFrame = nFrames > 0 and nWork / nFrames or nil, nWorst = t.sliceMax, nWorstSub = t.subMax, nFrames = nFrames, sText = sText }
	log("info", "BEAST", "data layer on the " .. sWhere .. " page: " .. sPer .. " (" .. tostring(t.reads or 0) .. " reads, "
		.. tostring(t.rereads or 0) .. " re-reads, " .. tostring(t.rows or 0) .. " rows; slices " .. tostring(t.sliceMs or 0)
		.. " ms, slowest " .. tostring(t.sliceMax or 0) .. " ms"
		-- How much of the slowest slice was spent reading its rows
		.. (t.sliceMaxRows and (" (" .. tostring(t.sliceMaxRows) .. " rows read in " .. tostring(t.sliceMaxReadMs) .. " ms)") or "")
		.. (t.rowReadMax and ("; slowest row read " .. tostring(t.rowReadMax) .. " ms") or "")
		.. ((t.subMs or 0) > 0 and ("; subscribers " .. tostring(t.subMs) .. " ms, slowest " .. tostring(t.subMax) .. " ms ("
			.. (string.match(sText, "subMod=(%S+)") or "?") .. ")") or "")
		.. ") in " .. tostring(t.window) .. " ms")
end

-- The view is ready: call the mods, and send it the mod list. Only once per view, because the
-- mods would otherwise register their listeners twice.
Swap.OnReady = function(oView, sWhere)
	if W.tDone[oView] then
		return
	end
	W.tDone[oView] = true
	W.tViews[oView] = sWhere
	local FailSafe = need("BEAST.FailSafe")
	if FailSafe ~= nil and sWhere == "hub" then
		FailSafe.OnHubReady()
	end
	local Core = need("BEAST.Core")
	local tCalled = {}
	for _, tRec in ipairs(Core and Core.Mods() or {}) do
		if tRec.sStatus == "ready" and tRec.fnOnPage ~= nil then
			local bOk, sErr = pcall(tRec.fnOnPage, oView, sWhere)
			if bOk then
				tCalled[#tCalled + 1] = tRec.sName
			else
				log("error", tRec.sName, "onPage (" .. sWhere .. ") failed: " .. tostring(sErr))
			end
		end
	end
	pcall(function()
		-- The game passes (callback argument, event argument). Take the event's.
		oView:AddEventListener("BEAST_Report", 1, function(a, b)
			local v = b
			if v == nil and type(a) ~= "table" then
				v = a
			end
			Swap.OnReport(oView, sWhere, v)
		end, oView)
	end)
	-- A page changes a mod's saved data
	local Store = need("BEAST.Store")
	pcall(function()
		oView:AddEventListener("BEAST_StoreSet", 1, function(a, b)
			local v = b
			if v == nil and type(a) ~= "table" then
				v = a
			end
			if Store ~= nil then
				Store.PageSet(oView, v)
			end
		end, oView)
	end)
	-- A park page asks for the park's animals
	pcall(function()
		oView:AddEventListener("BEAST_ParkAsk", 1, function(a, b)
			local v = b
			if v == nil and type(a) ~= "table" then
				v = a
			end
			local ParkFetch = need("BEAST.ParkFetch")
			if ParkFetch ~= nil then
				ParkFetch.Ask(sWhere, v)
			end
		end, oView)
	end)
	-- A mod's page sends an event to the mod's Lua
	pcall(function()
		oView:AddEventListener("BEAST_PageEvent", 1, function(a, b)
			local v = b
			if v == nil and type(a) ~= "table" then
				v = a
			end
			local ModPages = need("BEAST.ModPages")
			if ModPages ~= nil then
				ModPages.PageEvent(sWhere, v)
			end
		end, oView)
	end)
	-- The settings page changes, copies, pastes or forgets settings
	for _, sEvent in ipairs({ "BEAST_SettingsSet", "BEAST_SettingsCopy", "BEAST_SettingsPaste", "BEAST_SettingsForget" }) do
		pcall(function()
			oView:AddEventListener(sEvent, 1, function(a, b)
				local v = b
				if v == nil and type(a) ~= "table" then
					v = a
				end
				local Settings = need("BEAST.Settings")
				if Settings ~= nil and Settings.PageEvent ~= nil then
					Settings.PageEvent(sEvent, v)
				end
			end, oView)
		end)
	end
	pcall(function()
		oView:AddEventListener("BEAST_Hello", 1, function()
			W.nAnswers = W.nAnswers + 1
			pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_List", Swap.ListFor(sWhere, "ask"))
			-- A page that missed the list also missed its mods' saved data
			if Store ~= nil then
				Store.AttachView(oView, sWhere)
			end
		end, oView)
	end)
	local tList = Swap.ListFor(sWhere, "push")
	local bOk, sErr = pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_List", tList)
	W.nPushes = W.nPushes + 1
	if Store ~= nil then
		Store.AttachView(oView, sWhere)
	end
	if bOk and FailSafe ~= nil then
		FailSafe.Watch(oView, sWhere)
		W.tPushFrames[oView] = FailSafe.Frames()
	end
	log(bOk and "info" or "error", "BEAST", "list " .. (bOk and "pushed" or ("not pushed: " .. tostring(sErr))) .. " to the " .. sWhere
		.. " page: " .. #tList.mods .. " mods; onPage called for " .. (#tCalled > 0 and global.table.concat(tCalled, ", ") or "none"))
end

-- Another mod swapped a page that BEAST uses. Logged once per page and address. BEAST doesn't
-- work around it.
Swap.Conflict = function(sWhere, sWhat)
	W.tConflicts = W.tConflicts or {}
	local sKey = sWhere .. "|" .. sWhat
	if W.tConflicts[sKey] then
		return
	end
	W.tConflicts[sKey] = true
	W.nConflicts = (W.nConflicts or 0) + 1
	log("warn", "BEAST", "conflict on the " .. sWhere .. " page: " .. sWhat .. ". Another mod swaps this page itself;"
		.. " BEAST's mods are off on it, and which page shows depends on load order (4.5)")
	local FailSafe = need("BEAST.FailSafe")
	if FailSafe ~= nil then
		FailSafe.Conflict(sWhere, sWhat)
	end
end

local function viewName(oView)
	local bOk, s = pcall(function() return oView.tInitSettings.sViewName end)
	return bOk and s or nil
end

-- Before the game loads a page: open BEAST's instead
Swap.OnLoad = function(oView)
	if type(oView) ~= "table" then
		return
	end
	local sAddress = oView.sViewAddress
	local tPage = pageFor(sAddress)
	if tPage == nil then
		-- A view that BEAST knows opens another address: another mod swapped its page
		local Pages = need("BEAST.Pages")
		local sName = viewName(oView)
		for _, t in ipairs(Pages and Pages.tPages or {}) do
			if sName ~= nil and t.sViewName == sName and sAddress ~= t.sLauncher then
				Swap.Conflict(t.sWhere, "view " .. sName .. " opened " .. tostring(sAddress) .. " instead of " .. t.sAddress)
			end
		end
		return
	end
	-- The game's page stays if BEAST isn't ready, or if the mods are off
	local Overlays = need("BEAST.Overlays")
	local FailSafe = need("BEAST.FailSafe")
	local sWhy = nil
	if Overlays == nil or not Overlays.OwnReady() then
		local O = Overlays and Overlays.State() or nil
		sWhy = "BEAST's overlay " .. tostring(O and O.sOwn) .. ", check " .. tostring(O and O.sOwnResult)
	elseif FailSafe == nil or FailSafe.ModsOff() then
		sWhy = "the fail-safe switched BEAST's mods off"
	end
	if sWhy ~= nil then
		if W.tKept[tPage.sWhere] == nil then
			log("warn", "BEAST", "the game's " .. tPage.sWhere .. " page kept (" .. sWhy .. "); BEAST's mods are off there")
		end
		W.tKept[tPage.sWhere] = sWhy
		-- The fail-safe's notice waits for the hub page
		if tPage.sWhere == "hub" and FailSafe ~= nil and not W.tHooked[oView] then
			W.tHooked[oView] = true
			oView:RunWhenReady(function() FailSafe.OnHubReady() end)
		end
		return
	end
	local Core = need("BEAST.Core")
	if Core ~= nil then
		pcall(Overlays.MapPending, Core.Mods())
	end
	oView.sViewAddress = tPage.sLauncher
	W.tSwaps[tPage.sWhere] = (W.tSwaps[tPage.sWhere] or 0) + 1
	log("info", "BEAST", "swapped the " .. tPage.sWhere .. " page for BEAST's launcher (#" .. W.tSwaps[tPage.sWhere] .. ")")
	if not W.tHooked[oView] then
		W.tHooked[oView] = true
		local sWhere = tPage.sWhere
		oView:RunWhenReady(function()
			local bOk, sErr = pcall(Swap.OnReady, oView, sWhere)
			if not bOk then
				log("error", "BEAST", "ready work (" .. sWhere .. ") failed: " .. tostring(sErr))
			end
		end)
	end
end

Swap.State = function()
	return W
end
