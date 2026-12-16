-----------------------------------------------------------------------
--  Database.ToolbarTestLuaDatabase: ToolbarTest 0.1.0, test equipment
--  for BEAST's buttons in the zoo's left toolbar (phase 4 plan 5d E8;
--  Zoo Breeding Master release 1 plan B7). Not a product.
--
--  Its park script adds two buttons above the zoo's tools column: "TT
--  Good", which turns on and off with each click, and "TT Bad", whose
--  click always throws. A session checks: both above the column, in the
--  game's look, hidden with it; Good toggles; Bad is reported and, after
--  three clicks, switched off, while Good stays.
--  No pages, no tick, no store.
--  Uninstall: delete Win64\ovldata\ToolbarTest while the game is closed.
-----------------------------------------------------------------------
local global = _G
local pcall  = global.pcall
local table  = global.table

local Database = module(...)

local Entry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "ToolbarTest",
			version = "0.1.0",
			needsBEAST = "0.1",
			overlay = "ToolbarTest/UI/ToolbarTestUI",
			park = { scripts = { "js/mods/toolbartest/park.js" } },
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
