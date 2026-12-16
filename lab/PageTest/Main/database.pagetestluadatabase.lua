-----------------------------------------------------------------------
--  Database.PageTestLuaDatabase: PageTest 0.2.0, test equipment for
--  BEAST's mod pages (phase 4 plan 5d E1; Trade Center Master release 1
--  plan B4; Zoo Breeding Master release 1 plan B6). Not a product.
--
--  Declares two hub pages, One and Two, and a park page, Zoo. Its hub
--  script puts two chips, "PT-1" and "PT-2", at the end of the storage
--  panel's actions; each opens its page. Its park script puts a chip,
--  "PT-Z", at the zoo's lower left; it opens page Zoo. A page's Ping button sends "ping" to Lua; Lua answers
--  "pong" with the same text through handle.page(name):Send, and logs
--  both. A session checks: Esc and the X close the page only, the trade
--  centre's own back closes both, one page at a time, and the round trip
--  in BEAST's log. Three settings, one of each type, for BEAST's settings
--  page (TCM plan B5), opened from a page's gear; each change is logged.
--  No tick, no store.
--  State lives in the global PageTestState (BEAST spec 2.46).
--  Uninstall: delete Win64\ovldata\PageTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local table    = global.table

local Database = module(...)

local VERSION = "0.2.0"

local S = global.PageTestState
if type(S) ~= "table" then
	S = { nPings = 0 }
	global.PageTestState = S
end

local Log = nil
local function log(sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or false
	end
	if Log then
		pcall(Log.Append, "info", "PageTest", sText)
	end
end

-- each page answers its own pings
local function answer(handle, sPage)
	local oPage = handle.page(sPage)
	if oPage == nil then
		return
	end
	oPage:OnEvent(function(sEvent, sText)
		if sEvent ~= "ping" then
			return
		end
		S.nPings = S.nPings + 1
		log("page " .. sPage .. " ping " .. tostring(sText) .. " (" .. S.nPings .. " so far); pong sent")
		oPage:Send("pong", sText)
	end)
end

local Entry = {
	AddBEASTMod = function(fnAdd)
		local handle = fnAdd({
			name = "PageTest",
			version = VERSION,
			needsBEAST = "0.1",
			overlay = "PageTest/UI/PageTestUI",
			hub = { scripts = { "js/mods/pagetest/hub.js" } },
			park = { scripts = { "js/mods/pagetest/park.js" } },
			pages = {
				{ name = "One", title = "PageTest - One" },
				{ name = "Two", title = "PageTest - Two" },
				{ name = "Zoo", title = "PageTest - Zoo", where = "park", width = 60 },
			},
			-- for BEAST's settings page (TCM plan B5): one of each type
			settings = {
				{ key = "colour", type = "choice", options = { "red", "blue", "green" }, default = "red", help = "Colour" },
				{ key = "count", type = "number", default = 3, min = 1, max = 9, help = "Count" },
				{ key = "flag", type = "boolean", default = false, help = "Flag" },
			},
		})
		if type(handle) ~= "table" or type(handle.page) ~= "function" then
			return
		end
		answer(handle, "One")
		answer(handle, "Two")
		answer(handle, "Zoo")
		-- each change of its settings, logged: the session reads them in BEAST's log
		if type(handle.settings) == "table" then
			handle.settings.OnChange(function(sKey, v)
				log("setting " .. tostring(sKey) .. " is now " .. tostring(v))
			end)
		end
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
