-----------------------------------------------------------------------
--  Database.ParkFetchTestLuaDatabase: ParkFetchTest 0.1.0, test
--  equipment for BEAST's park animal fetching (phase 4 plan 5d E5; Zoo
--  Breeding Master release 1 plan B8). Not a product.
--
--  Its park script subscribes to the park's animals with every group and
--  watches for changes. A chip at the zoo's lower left shows the last
--  snapshot: animals, species, the trade centre's, and its seq; each
--  snapshot is also a line in BEAST's log. A session counts them against
--  the game's own Animals list, and reads BEAST Debug's park fetch line
--  (no frame's fetch work over 1.2 ms).
--  No pages, no tick, no store.
--  Uninstall: delete Win64\ovldata\ParkFetchTest while the game is closed.
-----------------------------------------------------------------------
local global = _G
local pcall  = global.pcall
local table  = global.table

local Database = module(...)

local Entry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "ParkFetchTest",
			version = "0.1.0",
			needsBEAST = "0.1",
			overlay = "ParkFetchTest/UI/ParkFetchTestUI",
			park = { scripts = { "js/mods/parkfetchtest/park.js" } },
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
