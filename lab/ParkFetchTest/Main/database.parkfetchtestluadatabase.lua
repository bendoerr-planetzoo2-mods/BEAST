-- ParkFetchTest: tries BEAST's reading of a park's animals (js/mods/parkfetchtest/park.js). Not for
-- players.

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
