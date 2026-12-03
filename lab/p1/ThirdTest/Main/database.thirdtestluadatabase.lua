-----------------------------------------------------------------------
--  Database.ThirdTestLuaDatabase: ThirdTest, BEAST's dummy third mod
--  (phase 1 plan steps 8 and 12, 9.4). Test equipment, not a product.
--
--  Registers with BEAST (spec 4.1): hub and park scripts, a stylesheet,
--  and onPage, which registers a page event (ThirdTest_Ping, answered
--  with ThirdTest_Pong) to prove a mod can talk to its page through
--  BEAST. Its page scripts badge Trading and Storage rows through BEAST's
--  row helper and report to BEAST's log. State lives in the global
--  ThirdTestState (spec 2.46). Writes nothing to saves.
--  Uninstall: delete Win64\ovldata\ThirdTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local table    = global.table

local Database = module(...)

local S = global.ThirdTestState
if type(S) ~= "table" then
	S = { nOnPage = 0, nPings = 0 }
	global.ThirdTestState = S
end

local function onPage(oView, sWhere)
	S.nOnPage = S.nOnPage + 1
	oView:AddEventListener("ThirdTest_Ping", 1, function()
		S.nPings = S.nPings + 1
		pcall(oView.TriggerEventAtNextAdvance, oView, "ThirdTest_Pong",
			"pong " .. S.nPings .. " from Lua on the " .. tostring(sWhere) .. " page (onPage call " .. S.nOnPage .. ")")
	end, oView)
end

-- only BEAST's names (spec 4.1): the game calls every hook it finds here
local BEASTEntry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "ThirdTest",
			version = "0.1.0",
			needsBEAST = "0.1",
			overlay = "ThirdTest/UI/ThirdTestUI",
			hub = { css = { "css/mods/thirdtest.css" }, scripts = { "js/mods/thirdtest/hub.js" } },
			park = { css = { "css/mods/thirdtest.css" }, scripts = { "js/mods/thirdtest/park.js" } },
			onPage = onPage,
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, BEASTEntry)
end
