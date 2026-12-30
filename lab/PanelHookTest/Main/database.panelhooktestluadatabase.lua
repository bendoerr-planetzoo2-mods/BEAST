local global   = _G
local pcall    = global.pcall
local table    = global.table

local Database = module(...)

-- Only BEAST's names: the game calls any of its own hooks it finds here
local Entry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "PanelHookTest",
			version = "0.2.0",
			needsBEAST = "1.1",
			overlay = "PanelHookTest/UI/PanelHookTestUI",
			hub = { scripts = { "js/mods/panelhooktest/hub.js" } },
			park = { scripts = { "js/mods/panelhooktest/hub.js" } },
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
