-----------------------------------------------------------------------
--  Database.PanelHookTestLuaDatabase: PanelHookTest 0.1.0, test
--  equipment for BEAST's component hooks (phase 4 plan 5d E8; Trade
--  Center Master release 1 plan B3). Not a product.
--
--  Registers a hub page script that puts three hooks on the game's
--  storage info panel through BEAST: two add a chip each, "PH-A" and
--  "PH-B", at the end of the panel's action buttons; the third throws
--  on every call, so BEAST switches it off after three errors and says
--  so in its log, while the chips stay. A session sees the chips beside
--  the game's buttons and reads BEAST's log. No Lua work, no store.
--  Uninstall: delete Win64\ovldata\PanelHookTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local table    = global.table

local Database = module(...)

-- only BEAST's names (spec 4.1): the game calls every hook it finds here
local Entry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "PanelHookTest",
			version = "0.1.0",
			needsBEAST = "0.1",
			overlay = "PanelHookTest/UI/PanelHookTestUI",
			hub = { scripts = { "js/mods/panelhooktest/hub.js" } },
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
