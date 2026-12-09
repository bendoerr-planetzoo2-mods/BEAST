-----------------------------------------------------------------------
--  Database.PageTestLuaDatabase: PageTest 0.1.0, test equipment for
--  BEAST's mod pages (phase 4 plan 5d E1; Trade Center Master release 1
--  plan B4). Not a product.
--
--  Declares two hub pages, One and Two. Its hub script puts two chips,
--  "PT-1" and "PT-2", at the end of the storage panel's actions; each
--  opens its page. A page's Ping button sends "ping" to Lua; Lua answers
--  "pong" with the same text through handle.page(name):Send, and logs
--  both. A session checks: Esc and the X close the page only, the trade
--  centre's own back closes both, one page at a time, and the round trip
--  in BEAST's log. No tick, no store.
--  State lives in the global PageTestState (BEAST spec 2.46).
--  Uninstall: delete Win64\ovldata\PageTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local table    = global.table

local Database = module(...)

local VERSION = "0.1.0"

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
			pages = {
				{ name = "One", title = "PageTest - One" },
				{ name = "Two", title = "PageTest - Two" },
			},
		})
		if type(handle) ~= "table" or type(handle.page) ~= "function" then
			return
		end
		answer(handle, "One")
		answer(handle, "Two")
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
