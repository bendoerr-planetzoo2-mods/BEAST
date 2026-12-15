-----------------------------------------------------------------------
--  BEAST.Swap: the launcher swap and the mod list (spec 4.3, 4.4, 4.18;
--  phase 1 plan step 4). From the S4 prototype (X3, X4).
--
--  - Before the game's page loader runs (ViewWrapper.Load, or a page
--    controller's own copy of it), BEAST points a page it serves
--    (BEAST.Pages) at BEAST's launcher: the game's two scripts plus
--    js/beast/beast.js. Only when BEAST's own overlay and check page are
--    ready (4.18); otherwise the game's page stays.
--  - From the page's ready callback, once per view (ready runs on every
--    ready event, 2.58): each mod's onPage(view, where), then the page's
--    mod list pushed as a Lua table (2.67) in event BEAST_List; the page
--    can ask again with BEAST_Hello. BEAST's ready work runs before the
--    game's own (4.4), so onPage can't use the game's page state.
--  - The page store (phase 2 plan step 4): each view gets its mods' store
--    slots after the list (BEAST.Store.AttachView), again when it asks
--    for the list, and sends writes as BEAST_StoreSet.
--  - Page objects are held only in weak tables (4.18).
-----------------------------------------------------------------------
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
		tSwaps = {},                                   -- where -> count
		tKept = {},                                    -- where -> reason the game's page was kept
		tHooked = setmetatable({}, { __mode = "k" }),  -- views whose ready work is registered
		tDone = setmetatable({}, { __mode = "k" }),    -- views whose ready work has run
		tStarted = setmetatable({}, { __mode = "k" }), -- views whose beast.js reported "started" (stage e)
		tPushFrames = setmetatable({}, { __mode = "k" }),   -- view -> game frame of its list push
		tTimingFrames = setmetatable({}, { __mode = "k" }), -- view -> game frame of its last timing report
		tTiming = {},                                       -- where -> last page timing (C14)
		nPushes = 0,
		nAnswers = 0,
		nReports = 0,
	}
end
local W = S.tSwap
-- the data layer's timing (phase 2, S21 build 2.3): its own game-frame counters,
-- so it doesn't split the row helper's (Lilith on #37); added after the table
-- may already exist (2.46)
W.tDataFrames = W.tDataFrames or setmetatable({}, { __mode = "k" })  -- view -> game frame of its last data timing
W.tDataTiming = W.tDataTiming or {}                                   -- where -> the data layer's last timing
-- phase 4 A0: the ready views by place (the hub page's world event, 5a a), and
-- the notices every page's banner shows (the park guard, 3.12)
W.tViews = W.tViews or setmetatable({}, { __mode = "k" })            -- view -> "hub" | "park"
W.tNotices = W.tNotices or {}                                         -- { { mod, text } }, each once
W.nWorldSends = W.nWorldSends or 0

local MAX_NOTICES = 10

local Log = nil
local function log(sLevel, sSource, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or nil
	end
	if Log ~= nil then
		pcall(Log.Append, sLevel, sSource, sText)
	end
end

local function need(sName)
	local bOk, t = pcall(global.require, sName)
	return (bOk and type(t) == "table") and t or nil
end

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

-- the list a page gets: mods ready (overlay mapped) with files for this page
Swap.ListFor = function(sWhere, sVia)
	local Core = need("BEAST.Core")
	local tMods = {}
	for _, tRec in ipairs(Core and Core.Mods() or {}) do
		local tSpec = (sWhere == "hub" and tRec.tHub) or (sWhere == "park" and tRec.tPark) or nil
		if tRec.sStatus == "ready" and tSpec ~= nil then
			-- its own pages (E1) on the page they live on: hub pages on the hub page (TCM plan 3.3), park pages
			-- on the park page (ZBM plan 3.4)
			local tModPages = nil
			if tRec.tModPages ~= nil then
				local ModPages = need("BEAST.ModPages")
				tModPages = ModPages and ModPages.ListFor(tRec, sWhere) or nil
			end
			tMods[#tMods + 1] = { name = tRec.sName, version = tRec.sVersion, css = copy(tSpec.tCss), scripts = copy(tSpec.tScripts),
				store = tRec.tStore ~= nil, settings = tRec.tSettings ~= nil, pages = tModPages }
		end
	end
	-- skipped mods too, for the loaded-mods line (4.6): registration skips and overlay skips
	local tSkipped = {}
	for _, t in ipairs(Core and Core.Skipped() or {}) do
		tSkipped[#tSkipped + 1] = { name = t.sName, why = t.sWhy }
	end
	for _, tRec in ipairs(Core and Core.Mods() or {}) do
		if tRec.sStatus == "skipped" then
			tSkipped[#tSkipped + 1] = { name = tRec.sName, why = tRec.sWhy }
		end
	end
	-- the hub page's gate (5a a): whether the hub is open now, so a page whose
	-- list comes after Lua's last hub-open or hub-close starts right
	local World = need("BEAST.World")
	-- nil (no word yet) until BEAST.World has seen a world: the page counts the
	-- hub as open until Lua says, as beast.js does (Kitten on #54)
	local bHubOpen = nil
	if sWhere == "hub" and World ~= nil and World.State ~= nil and World.State().sWhere ~= nil then
		bHubOpen = World.State().bHubOpen == true
	end
	local tNotices = {}
	for i, t in ipairs(W.tNotices) do
		tNotices[i] = { mod = t.mod, text = t.text }
	end
	-- every owner's settings and their values (BEAST.Settings, phase 4 plan 5d E4)
	local Settings = need("BEAST.Settings")
	local tSettings = {}
	if Settings ~= nil then
		local bOk, t = pcall(Settings.ListFor)
		tSettings = bOk and t or {}
	end
	return { where = sWhere, via = sVia, beast = Core and Core.VERSION or "?", mods = tMods, skipped = tSkipped, hubOpen = bHubOpen,
		notices = tNotices, settings = tSettings }
end

-- a line for every page's banner (BEAST's own problems, e.g. the park guard
-- failing closed, 3.12): each text once, sent to every ready page and in the
-- lists of pages that load later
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

-- a banner line on the pages open now, not kept for later pages and not
-- counted against MAX_NOTICES: an event the player may meet again, such as
-- a server error (BEAST.Errors), mustn't use up the notices. The page shows
-- each line once for its life (beast.js notice), so a repeat is silent there;
-- the mod that acted hears every one. Each line counts in the page's notices
-- readout
Swap.Flash = function(sMod, sText)
	Swap.Broadcast("BEAST_Notice", { mod = tostring(sMod), text = tostring(sText) })
end

-- an event to every page open now (BEAST's own: BEAST.Settings' changes)
Swap.Broadcast = function(sEvent, tData)
	for oView in global.pairs(W.tViews) do
		pcall(oView.TriggerEventAtNextAdvance, oView, sEvent, tData)
	end
end

-- an event to the pages of one place open now (BEAST.ModPages: the hub's)
Swap.BroadcastTo = function(sWhere, sEvent, tData)
	for oView, sAt in global.pairs(W.tViews) do
		if sAt == sWhere then
			pcall(oView.TriggerEventAtNextAdvance, oView, sEvent, tData)
		end
	end
end

-- BEAST's world listener (BEAST.World.Listen "pages"): the hub page's lists are
-- gated by hub-open and hub-close (phase 4 plan 5a a). The hidden hub page keeps
-- its rows in a park (S23 4a, spec 2.88), so row presence alone can't idle them
Swap.OnWorld = function(sEvent, tInfo)
	-- the park page hears its park's end: its mod pages close (ZBM plan B6); the park fetch's job and asks go (B8)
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

-- a page report, "mod\tstatus\ttext" (beast.js; 5a BEAST_Report): into the
-- log, and the mod's status on this page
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
		-- stage (e)'s margin, measured (review B): frames and seconds since the push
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

-- the row helper's timing (rowcore.js, every 10 s), per game frame (C14, 2.76):
-- the page knows its own work, Lua knows how many game frames went by
Swap.OnTiming = function(oView, sWhere, sText)
	local t = {}
	for k, v in string.gmatch(sText, "(%a+)=(%-?[%d%.]+)") do
		t[k] = tonumber(v)
	end
	local FailSafe = need("BEAST.FailSafe")
	local nNow = FailSafe and FailSafe.Frames() or 0
	local nFrames = nNow - (W.tTimingFrames[oView] or W.tPushFrames[oView] or nNow)
	W.tTimingFrames[oView] = nNow
	-- the mods' calls run inside the passes and scans, so callMs is part of them;
	-- the late repaints (spec 2.78) are their own figure (review C)
	-- put-backs are timed in every build (plan 12.3 c); a TIME_REATTACH build's reattachMs holds them already
	local nPutBack = (t.reattachMs or -1) >= 0 and 0 or (t.putBackMs or 0)
	local nWork = (t.passMs or 0) + (t.scanMs or 0) + math.max(t.reattachMs or -1, 0) + (t.repaintMs or 0) + nPutBack
	local sPer = nFrames > 0 and string.format("%.3f ms a game frame over %d game frames", nWork / nFrames, nFrames)
		or "game frames unknown"
	W.tTiming[sWhere] = { nPerFrame = nFrames > 0 and nWork / nFrames or nil, nWorst = t.passMax, nWorstScan = t.scanMax, nFrames = nFrames, sText = sText }
	log("info", "BEAST", "page work on the " .. sWhere .. " page: " .. sPer .. " (passes " .. tostring(t.passMs) .. " ms, scans "
		.. tostring(t.scanMs or 0) .. " ms, of which mod calls " .. tostring(t.callMs) .. " ms"
		.. ((t.reattachMs or -1) >= 0 and ("; re-attaches " .. tostring(t.reattachMs) .. " ms") or "; re-attaches not timed")
		.. "); worst pass " .. tostring(t.passMax) .. " ms" .. (t.scanMax and (", worst scan " .. tostring(t.scanMax) .. " ms") or "")
		-- the scan's page query apart from its rows, and the slowest row with its slowest mod (phase 2 step 7; S18 9.10 b)
		.. (t.queryMax and (", worst page query " .. tostring(t.queryMax) .. " ms") or "")
		.. (t.rowMax and (", slowest row " .. tostring(t.rowMax) .. " ms (" .. (string.match(sText, "rowMod=(%S+)") or "?") .. ")") or "")
		.. "; " .. tostring(t.reattach) .. " re-attaches; " .. tostring(t.passes) .. " passes and "
		.. tostring(t.scans or 0) .. " scans" .. (t.repaintMs and (" and " .. tostring(t.repaints) .. " repaints (" .. tostring(t.repaintMs) .. " ms)") or "")
		-- refreshes a mod asked for (refreshRowBadges): each reworks every row at the next scan (Kitten on #42)
		.. ((t.refreshes or 0) > 0 and ("; " .. tostring(t.refreshes) .. " refreshes (last " .. (string.match(sText, "refreshMod=(%S+)") or "?") .. ")") or "")
		.. " in " .. tostring(t.window) .. " ms")
	-- put-backs on a line of their own: on the line above, the log's cut (TEXT_MAX) dropped their counts (S24 10.8 d)
	local nBacks = (t.scanPutBacks or 0) + (t.passPutBacks or 0)
	if (t.putBackMs or 0) > 0 or nBacks > 0 then
		log("info", "BEAST", "put-backs on the " .. sWhere .. " page: " .. tostring(t.putBackMs or 0) .. " ms, slowest "
			.. tostring(t.putBackMax or 0) .. " ms"
			-- boxes the scans and passes put back, each with a repaint pair (phase 4 plan 5a g; Kitten on #48)
			.. (nBacks > 0 and ("; " .. tostring(t.scanPutBacks or 0) .. " scan and " .. tostring(t.passPutBacks or 0) .. " pass put-backs") or "")
			.. " in " .. tostring(t.window) .. " ms")
	end
end

-- the data layer's timing (datacore.js, every 10 s), per game frame (C14): its
-- reads run in their own frame callback, so the row helper's line doesn't hold
-- them (S21 runbook 2.3). Its own frame counter per view
Swap.OnDataTiming = function(oView, sWhere, sText)
	local t = {}
	for k, v in string.gmatch(sText, "(%a+)=(%-?[%d%.]+)") do
		t[k] = tonumber(v)
	end
	local FailSafe = need("BEAST.FailSafe")
	local nNow = FailSafe and FailSafe.Frames() or 0
	local nFrames = nNow - (W.tDataFrames[oView] or W.tPushFrames[oView] or nNow)
	W.tDataFrames[oView] = nNow
	-- the slices are the data layer's own work; its subscribers (mods' code) are timed apart (Kitten on #39),
	-- and both are page work
	local nWork = (t.sliceMs or 0) + (t.subMs or 0)
	local sPer = nFrames > 0 and string.format("%.3f ms a game frame over %d game frames", nWork / nFrames, nFrames)
		or "game frames unknown"
	W.tDataTiming[sWhere] = { nPerFrame = nFrames > 0 and nWork / nFrames or nil, nWorst = t.sliceMax, nWorstSub = t.subMax, nFrames = nFrames, sText = sText }
	log("info", "BEAST", "data layer on the " .. sWhere .. " page: " .. sPer .. " (" .. tostring(t.reads or 0) .. " reads, "
		.. tostring(t.rereads or 0) .. " re-reads, " .. tostring(t.rows or 0) .. " rows; slices " .. tostring(t.sliceMs or 0)
		.. " ms, slowest " .. tostring(t.sliceMax or 0) .. " ms"
		-- the slowest slice split: its rows' reads; the rest is the slice's own work (S24 10.8 b)
		.. (t.sliceMaxRows and (" (" .. tostring(t.sliceMaxRows) .. " rows read in " .. tostring(t.sliceMaxReadMs) .. " ms)") or "")
		.. (t.rowReadMax and ("; slowest row read " .. tostring(t.rowReadMax) .. " ms") or "")
		.. ((t.subMs or 0) > 0 and ("; subscribers " .. tostring(t.subMs) .. " ms, slowest " .. tostring(t.subMax) .. " ms ("
			.. (string.match(sText, "subMod=(%S+)") or "?") .. ")") or "")
		.. ") in " .. tostring(t.window) .. " ms")
end

-- the view's ready callback: once per view. The hub and park views load once,
-- from ViewWrapper.Init; FrontEndUI and HUDUI never call Load or Unload again
-- (build 27037565). A second onPage on the same view would register the mods'
-- Lua listeners twice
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
		-- callbacks get (callback argument, event argument): take the event's (as the lab does)
		oView:AddEventListener("BEAST_Report", 1, function(a, b)
			local v = b
			if v == nil and type(a) ~= "table" then
				v = a
			end
			Swap.OnReport(oView, sWhere, v)
		end, oView)
	end)
	-- the page store (phase 2 plan step 4): a page's write, "mod\tid\ttext"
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
	-- a park page's ask for the park's animals (phase 4 plan 5d E5): "mod	groups	watch"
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
	-- a mod page's event to its Lua (phase 4 plan 5d E1): "mod	page	event	text"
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
	-- the settings page's writes (TCM plan B5): BEAST.Settings.PageEvent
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
			-- a page that missed the list missed its store slots too
			if Store ~= nil then
				Store.AttachView(oView, sWhere)
			end
		end, oView)
	end)
	local tList = Swap.ListFor(sWhere, "push")
	local bOk, sErr = pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_List", tList)
	W.nPushes = W.nPushes + 1
	-- the slots of the page's mods, after the list (Lua owns the data, step 4)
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

-- another mod swapped a page BEAST serves (4.5): logged once per page and
-- address, never worked around (no shim, decision j)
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

-- before the game's page loader: swap a page BEAST serves
Swap.OnLoad = function(oView)
	if type(oView) ~= "table" then
		return
	end
	local sAddress = oView.sViewAddress
	local tPage = pageFor(sAddress)
	if tPage == nil then
		-- a page BEAST serves, known by its view's identity, at an address that
		-- is neither the game's nor BEAST's: another mod swapped it (4.5)
		local Pages = need("BEAST.Pages")
		local sName = viewName(oView)
		for _, t in ipairs(Pages and Pages.tPages or {}) do
			if sName ~= nil and t.sViewName == sName and sAddress ~= t.sLauncher then
				Swap.Conflict(t.sWhere, "view " .. sName .. " opened " .. tostring(sAddress) .. " instead of " .. t.sAddress)
			end
		end
		return
	end
	-- the fail-safe (4.18): the game's page stays when BEAST's overlay or
	-- check page isn't ready, or a stage switched the mods off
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
		-- the notice waits for the hub page to be ready (3.13)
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
