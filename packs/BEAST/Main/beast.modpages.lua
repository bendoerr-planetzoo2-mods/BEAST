-- BEAST.ModPages: pages of their own for mods, in the hub or in a park.
--
-- A mod declares its pages in AddBEASTMod, with a script that draws them:
--   pages = { { name = "SalesDesk", title = "TCM Sales Desk", icon = "img/icons/IconTrade.svg" } },
--   hub = { scripts = { "js/mods/tcm/hub.js" } },
-- or, for a page in a park:
--   pages = { { name = "Main", title = "Zoo Breeding Master", where = "park" } },
--   park = { scripts = { "js/mods/zbm/park.js" } },
--
-- name   letters, digits and _, starting with a letter, at most 40 characters
-- title  the text in the header, at most 80 characters
-- icon   one of the game's icons, img/icons/<name>.svg. Optional
-- width  the widest the page may be, 40 to 200 rem. Default: 92% of the screen
-- where  "hub" (default) or "park"
-- A mod with a page that BEAST can't use is skipped, and the log says why.
--
-- BEAST draws the page's frame, and the mod's script fills it (js/beast/pages.js). A hub page
-- shows only while Animal Trading & Storage is open, and closes with it. A park page shows over
-- the park's HUD, and closes with the park. Esc and the X close only the page.
--
-- handle.page(name), on the handle that add() returned, gives the page, or nil if the mod didn't
-- declare it:
--   page.Show(data), page.Hide(), page.Send(event, data)
--       Return false if BEAST's mods are off or the mod was dropped. true doesn't mean that the
--       page got the message or shows.
--   page.OnEvent(function(event, text) end)
--       Hears what the page sends with send(event, text). Returns a function that stops it,
--       or false if the listener was refused. The same function added twice is one listener.
-- These work with a dot or a colon. A listener that throws MAX_ERRORS times is switched off
-- until the game restarts. None run while BEAST's mods are off.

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

local log = global.require("BEAST.Log").Append
local need = global.require("BEAST.Modules").Loader()

-- Check one page. Returns BEAST's record of it, or nil and the reason.
local function checkPage(v, tSeen, tScripts)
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
	if v.where ~= nil and v.where ~= "hub" and v.where ~= "park" then
		return nil, "page " .. v.name .. ": where = " .. tostring(v.where) .. ": a page is \"hub\" or \"park\""
	end
	local sWhere = v.where or "hub"
	if not tScripts[sWhere] then
		return nil, "page " .. v.name .. ": a " .. sWhere .. " page needs a " .. sWhere .. " script to draw it ("
			.. sWhere .. " = { scripts = { ... } })"
	end
	tSeen[v.name] = true
	return { sName = v.name, sTitle = v.title, sIcon = v.icon, nWidth = v.width, sWhere = sWhere }
end

-- Check a mod's pages field. Returns the pages, or nil and the reason.
-- vScripts: { hub = true, park = true } for where the mod has scripts. true means only the hub.
ModPages.Check = function(v, vScripts)
	local tScripts = type(vScripts) == "table" and vScripts or { hub = vScripts == true }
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
	local tPages, tSeen = {}, {}
	for i = 1, n do
		local tPage, sWhy = checkPage(v[i], tSeen, tScripts)
		if tPage == nil then
			return nil, sWhy
		end
		tPages[i] = tPage
	end
	return tPages
end

-- The mod's pages on sWhere ("hub" or "park"), for that page's mod list, or nil if none
ModPages.ListFor = function(tRec, sWhere)
	local tOut = {}
	for _, t in ipairs(tRec.tModPages or {}) do
		if t.sWhere == (sWhere or "hub") then
			tOut[#tOut + 1] = { name = t.sName, title = t.sTitle, icon = t.sIcon, width = t.nWidth, where = t.sWhere }
		end
	end
	return #tOut > 0 and tOut or nil
end

local function modsOff()
	local FailSafe = need("BEAST.FailSafe")
	return FailSafe ~= nil and FailSafe.ModsOff() == true
end

-- The mod's page with this name, or nil
local function declared(tRec, sPage)
	for _, t in ipairs(tRec.tModPages or {}) do
		if t.sName == sPage then
			return t
		end
	end
	return nil
end

-- Send a message to the open hub or park page, whichever this page belongs to
local function push(tRec, sPage, tMsg)
	if tRec.bDropped or modsOff() then
		return false
	end
	local Swap = need("BEAST.Swap")
	if Swap == nil or Swap.BroadcastTo == nil then
		return false
	end
	local tPage = declared(tRec, sPage)
	tMsg.mod, tMsg.page = tRec.sName, sPage
	local bOk = pcall(Swap.BroadcastTo, (tPage and tPage.sWhere) or "hub", "BEAST_Page", tMsg)
	return bOk
end

-- Add a listener for one of the mod's pages. Returns the function that removes it, or false.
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

-- What handle.page(name) returns. args() drops the object that a colon call adds.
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

-- Add handle.page(name), and note where each page lives for PageEvent
ModPages.Handle = function(tRec, tHandle)
	P.tWhere = P.tWhere or {}
	for _, t in ipairs(tRec.tModPages or {}) do
		P.tWhere[tRec.sName .. "\t" .. t.sName] = t.sWhere
	end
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

-- Handle BEAST_PageEvent, "mod<TAB>page<TAB>event<TAB>text", from the hub or park page
ModPages.PageEvent = function(sWhere, vLine)
	if type(vLine) ~= "string" then
		log("warn", "BEAST", "a page event that isn't text (" .. type(vLine) .. ") from the " .. tostring(sWhere) .. " page")
		return
	end
	local sMod, sPage, sEvent, sText = string.match(vLine, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
	if sMod == nil then
		log("warn", "BEAST", "a page event BEAST can't read: " .. string.sub(vLine, 1, 80))
		return
	end
	-- An event for a page that lives elsewhere is a mistake in the mod
	local sHome = P.tWhere and P.tWhere[sMod .. "\t" .. sPage]
	if sHome ~= sWhere then
		log("warn", "BEAST", "a page event from the " .. tostring(sWhere) .. " page for " .. (sHome and ("a " .. sHome .. " page")
			or "a page no mod declared") .. "; dropped: " .. string.sub(vLine, 1, 80))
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

-- For the tests
ModPages.State = function()
	local nListeners = 0
	for _, t in ipairs(P.tListeners) do
		if not t.bRemoved then
			nListeners = nListeners + 1
		end
	end
	return { nListeners = nListeners, nShows = P.nShows, nHides = P.nHides, nSends = P.nSends, nEvents = P.nEvents }
end
