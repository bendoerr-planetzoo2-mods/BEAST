-- PanelHookTest: tries BEAST's component hooks on the game's storage info panel
-- (js/mods/panelhooktest/hub.js). Not for players.

local global   = _G
local pcall    = global.pcall
local table    = global.table

local Database = module(...)

-- Only BEAST's names: the game calls any of its own hooks it finds here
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
