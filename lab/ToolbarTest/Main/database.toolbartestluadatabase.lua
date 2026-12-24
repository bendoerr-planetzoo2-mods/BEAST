-- ToolbarTest: tries BEAST's buttons in the zoo's left toolbar (js/mods/toolbartest/park.js). Not for
-- players.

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
