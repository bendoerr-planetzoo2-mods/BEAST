local global = _G
local pcall  = global.pcall
local table  = global.table

local Database = module(...)

-- Put only AddBEASTMod and AddBEASTHooks here: the game calls every function whose name it knows
local BEASTEntry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "BEASTGenes",
			version = "0.1.0",
			needsBEAST = "0.1",
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, BEASTEntry)
end
