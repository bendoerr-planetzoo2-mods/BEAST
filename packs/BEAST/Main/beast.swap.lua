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
--  - Page objects are held only in weak tables (4.18).
-----------------------------------------------------------------------
local global       = _G
local pcall        = global.pcall
local type         = global.type
local tostring     = global.tostring
local ipairs       = global.ipairs
local setmetatable = global.setmetatable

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
		nPushes = 0,
		nAnswers = 0,
	}
end
local W = S.tSwap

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
			tMods[#tMods + 1] = { name = tRec.sName, version = tRec.sVersion, css = copy(tSpec.tCss), scripts = copy(tSpec.tScripts) }
		end
	end
	return { where = sWhere, via = sVia, beast = Core and Core.VERSION or "?", mods = tMods }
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
		oView:AddEventListener("BEAST_Hello", 1, function()
			W.nAnswers = W.nAnswers + 1
			pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_List", Swap.ListFor(sWhere, "ask"))
		end, oView)
	end)
	local tList = Swap.ListFor(sWhere, "push")
	local bOk, sErr = pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_List", tList)
	W.nPushes = W.nPushes + 1
	log(bOk and "info" or "error", "BEAST", "list " .. (bOk and "pushed" or ("not pushed: " .. tostring(sErr))) .. " to the " .. sWhere
		.. " page: " .. #tList.mods .. " mods; onPage called for " .. (#tCalled > 0 and global.table.concat(tCalled, ", ") or "none"))
end

-- before the game's page loader: swap a page BEAST serves
Swap.OnLoad = function(oView)
	if type(oView) ~= "table" then
		return
	end
	local tPage = pageFor(oView.sViewAddress)
	if tPage == nil then
		return
	end
	local Overlays = need("BEAST.Overlays")
	if Overlays == nil or not Overlays.OwnReady() then
		local O = Overlays and Overlays.State() or nil
		local sWhy = "BEAST's overlay " .. tostring(O and O.sOwn) .. ", check " .. tostring(O and O.sOwnResult)
		if W.tKept[tPage.sWhere] == nil then
			log("warn", "BEAST", "the game's " .. tPage.sWhere .. " page kept (" .. sWhy .. "); BEAST's mods are off there")
		end
		W.tKept[tPage.sWhere] = sWhy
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
