-----------------------------------------------------------------------
--  BEAST.ModPages: mods' own pages (phase 4 plan 5d E1; Trade Center
--  Master release 1 plan step B4, decisions 3.2 and 3.3).
--
--  A mod declares its pages in AddBEASTMod, with a hub script to draw them:
--    pages = { { name = "SalesDesk", title = "TCM Sales Desk", icon = "img/icons/IconTrade.svg" } },
--    hub = { scripts = { "js/mods/tcm/hub.js" } },
--  name: letters, digits and _, from a letter, each once; title: the
--  header's text, at most TITLE_MAX characters; icon: one of the game's
--  icons, "img/icons/<name>.svg", drawn before the title as the game's card
--  header draws its icon (Container.css .Container_headerIcon), or left out;
--  width: the most the card may be wide, in rem, WIDTH_MIN to WIDTH_MAX,
--  centred; left out, it is 92% of the screen. A rem grows with the screen's
--  shorter side (the game's UIScale.js, mode 3), so on a wide screen a card
--  as wide as the screen leaves its contents room they weren't made for;
--  where: "hub" or left out (E1 builds hub pages only, plan 3.3). A pages
--  field BEAST can't read skips the mod, saying why.
--
--  A page is a panel in the hub page (plan 3.2), not a view of its own:
--  BEAST draws its frame and the mod's hub script fills its body
--  (js/beast/pages.js). A hub page belongs to Animal Trading & Storage: it
--  shows only while that is open and closes with it; Esc and its X close
--  the page only (owner, 2026-12-09).
--
--  On the mod's handle: handle.page(name) -> { Show(tData), Hide(),
--  Send(sEvent, vData), OnEvent(fn(sEvent, sText)) }, dot or colon calls;
--  nil, logged, for a page the mod didn't declare. Show, Hide and Send go
--  to the hub pages open now (event BEAST_Page); each returns true when
--  its message went, not when the page shows: the page shows only while
--  Animal Trading & Storage is open, and otherwise logs that it didn't
--  (Old Man on #76). The page's
--  send(event, text) comes back as BEAST_PageEvent
--  "mod<TAB>page<TAB>event<TAB>text" to the page's OnEvent listeners,
--  each in its own pcall, off after MAX_ERRORS; OnEvent returns the
--  function that removes it, and the same function added again is one
--  listener. None run while BEAST's mods are off, nor for a dropped mod.
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local pairs    = global.pairs
local string   = global.string
local math     = global.math

local ModPages = module(...)

local MAX_ERRORS = 3
local TITLE_MAX = 80
local NAME_MAX = 40
local NAME_PATTERN = "^%a[%w_]*$"
local ICON_PATTERN = "^img/icons/[%w_%-]+%.svg$"
local ICON_MAX = 80
local WIDTH_MIN = 40
local WIDTH_MAX = 200
local FIELD_KEYS = { name = true, title = true, icon = true, width = true, where = true }

ModPages.MAX_ERRORS = MAX_ERRORS
ModPages.TITLE_MAX = TITLE_MAX
ModPages.WIDTH_MIN = WIDTH_MIN
ModPages.WIDTH_MAX = WIDTH_MAX

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tModPages) ~= "table" then
	S.tModPages = { tListeners = {}, nShows = 0, nHides = 0, nSends = 0, nEvents = 0 }
end
local P = S.tModPages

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

-- one declared page, checked; or nil and why
local function checkPage(v, tSeen)
	if type(v) ~= "table" then
		return nil, "a page is a " .. type(v) .. ", not a table"
	end
	for k in pairs(v) do
		if not FIELD_KEYS[k] then
			return nil, "a page has a part BEAST doesn't know: " .. tostring(k)
		end
	end
	if type(v.name) ~= "string" or #v.name > NAME_MAX or not string.find(v.name, NAME_PATTERN) then
		return nil, "a page's name must be letters, digits and _, from a letter, at most " .. NAME_MAX .. " long"
	end
	if tSeen[v.name] then
		return nil, "page " .. v.name .. " is declared twice"
	end
	if type(v.title) ~= "string" or v.title == "" or #v.title > TITLE_MAX then
		return nil, "page " .. v.name .. ": its title must be text of 1 to " .. TITLE_MAX .. " characters"
	end
	if v.icon ~= nil and (type(v.icon) ~= "string" or #v.icon > ICON_MAX or not string.find(v.icon, ICON_PATTERN)) then
		return nil, "page " .. v.name .. ": its icon must be one of the game's, \"img/icons/<name>.svg\""
	end
	if v.width ~= nil and (type(v.width) ~= "number" or v.width ~= v.width or v.width < WIDTH_MIN or v.width > WIDTH_MAX) then
		return nil, "page " .. v.name .. ": its width must be a number of rem from " .. WIDTH_MIN .. " to " .. WIDTH_MAX
	end
	if v.where ~= nil and v.where ~= "hub" then
		return nil, "page " .. v.name .. ": where = " .. tostring(v.where) .. ": BEAST builds hub pages only"
	end
	tSeen[v.name] = true
	return { sName = v.name, sTitle = v.title, sIcon = v.icon, nWidth = v.width }
end

-- a mod's pages field (AddBEASTMod), checked: the pages, or nil and why.
-- bHubScripts: the mod has hub scripts, which draw the pages' bodies
ModPages.Check = function(v, bHubScripts)
	if type(v) ~= "table" then
		return nil, "pages is a " .. type(v) .. ", not a list"
	end
	local n = #v
	for k in pairs(v) do
		if type(k) ~= "number" or k ~= math.floor(k) or k < 1 or k > n then
			return nil, "pages must be a list, { { name = ... }, ... }, not keyed by name (" .. tostring(k) .. ")"
		end
	end
	if n == 0 then
		return nil, "pages is an empty list; leave it out when there are none"
	end
	if not bHubScripts then
		return nil, "pages need a hub script to draw them (hub = { scripts = { ... } })"
	end
	local tPages, tSeen = {}, {}
	for i = 1, n do
		local tPage, sWhy = checkPage(v[i], tSeen)
		if tPage == nil then
			return nil, sWhy
		end
		tPages[i] = tPage
	end
	return tPages
end

-- what a page's list carries for a mod: its pages' names, titles, icons and widths
ModPages.ListFor = function(tRec)
	local tOut = {}
	for i, t in ipairs(tRec.tModPages or {}) do
		tOut[i] = { name = t.sName, title = t.sTitle, icon = t.sIcon, width = t.nWidth }
	end
	return tOut
end

local function modsOff()
	local FailSafe = need("BEAST.FailSafe")
	return FailSafe ~= nil and FailSafe.ModsOff() == true
end

local function declared(tRec, sPage)
	for _, t in ipairs(tRec.tModPages or {}) do
		if t.sName == sPage then
			return true
		end
	end
	return false
end

-- to the hub pages open now
local function push(tRec, sPage, tMsg)
	if tRec.bDropped or modsOff() then
		return false
	end
	local Swap = need("BEAST.Swap")
	if Swap == nil or Swap.BroadcastTo == nil then
		return false
	end
	tMsg.mod, tMsg.page = tRec.sName, sPage
	local bOk = pcall(Swap.BroadcastTo, "hub", "BEAST_Page", tMsg)
	return bOk
end

-- a listener on one of tRec's pages: the function that removes it, or false
local function listen(tRec, sPage, fn)
	if tRec.bDropped then
		return false
	end
	if type(fn) ~= "function" then
		log("warn", tRec.sName, "OnEvent needs a function, not a " .. type(fn))
		return false
	end
	local tKept = {}
	local t = nil
	for _, tOld in ipairs(P.tListeners) do
		if not tOld.bRemoved then
			tKept[#tKept + 1] = tOld
			if tOld.tRec == tRec and tOld.sPage == sPage and tOld.fn == fn then
				t = tOld
			end
		end
	end
	P.tListeners = tKept
	if t == nil then
		t = { tRec = tRec, sMod = tRec.sName, sPage = sPage, fn = fn, nErrors = 0, bOff = false, bRemoved = false }
		P.tListeners[#P.tListeners + 1] = t
	end
	return function()
		t.bRemoved = true
	end
end

-- the page's object on the handle; a dot or colon call
local function pageObject(tRec, sPage)
	local o = {}
	local function args(a, b, c)
		if a == o then
			return b, c
		end
		return a, b
	end
	o.Show = function(a, b)
		local tData = args(a, b)
		P.nShows = P.nShows + 1
		return push(tRec, sPage, { op = "show", data = tData })
	end
	o.Hide = function()
		P.nHides = P.nHides + 1
		return push(tRec, sPage, { op = "hide" })
	end
	o.Send = function(a, b, c)
		local sEvent, vData = args(a, b, c)
		if type(sEvent) ~= "string" or sEvent == "" then
			log("warn", tRec.sName, "page " .. sPage .. ": Send needs an event name")
			return false
		end
		P.nSends = P.nSends + 1
		return push(tRec, sPage, { op = "send", event = sEvent, data = vData })
	end
	o.OnEvent = function(a, b)
		return listen(tRec, sPage, (args(a, b)))
	end
	return o
end

-- handle.page(name) for a mod that declared pages (BEAST.Core)
ModPages.Handle = function(tRec, tHandle)
	local tObjects = {}
	tHandle.page = function(a, b)
		local sPage = a
		if a == tHandle then
			sPage = b
		end
		if type(sPage) ~= "string" or not declared(tRec, sPage) then
			log("warn", tRec.sName, "handle.page(" .. tostring(sPage) .. "): no such page declared")
			return nil
		end
		tObjects[sPage] = tObjects[sPage] or pageObject(tRec, sPage)
		return tObjects[sPage]
	end
end

-- a page's event (BEAST_PageEvent, "mod\tpage\tevent\ttext"), from the hub page
ModPages.PageEvent = function(sWhere, vLine)
	if type(vLine) ~= "string" then
		log("warn", "BEAST", "a page event that isn't text (" .. type(vLine) .. ") from the " .. tostring(sWhere) .. " page")
		return
	end
	-- pages are hub pages only (TCM plan 3.3): an event from another page is a mod's bug (Lilith on #76)
	if sWhere ~= "hub" then
		log("warn", "BEAST", "a page event from the " .. tostring(sWhere) .. " page, not the hub page; dropped: " .. string.sub(vLine, 1, 80))
		return
	end
	local sMod, sPage, sEvent, sText = string.match(vLine, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
	if sMod == nil then
		log("warn", "BEAST", "a page event BEAST can't read: " .. string.sub(vLine, 1, 80))
		return
	end
	P.nEvents = P.nEvents + 1
	if modsOff() then
		return
	end
	for _, t in ipairs(P.tListeners) do
		if t.sMod == sMod and t.sPage == sPage and not t.bOff and not t.bRemoved and not t.tRec.bDropped then
			local bOk, sErr = pcall(t.fn, sEvent, sText)
			if not bOk then
				t.nErrors = t.nErrors + 1
				if t.nErrors == 1 then
					log("error", t.sMod, "page " .. sPage .. " event listener failed: " .. tostring(sErr))
				end
				if t.nErrors >= MAX_ERRORS then
					t.bOff = true
					log("error", t.sMod, "page " .. sPage .. " event listener switched off for this run: " .. MAX_ERRORS
						.. " errors; last: " .. tostring(sErr))
				end
			end
		end
	end
end

-- for BEAST Debug and tests
ModPages.State = function()
	local nListeners = 0
	for _, t in ipairs(P.tListeners) do
		if not t.bRemoved then
			nListeners = nListeners + 1
		end
	end
	return { nListeners = nListeners, nShows = P.nShows, nHides = P.nHides, nSends = P.nSends, nEvents = P.nEvents }
end
