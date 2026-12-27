-- BEASTGenes.Reader: the color morph gene, which the game hides from Lua.
--
-- For a mod:
--   local Reader = global.tryrequire("BEASTGenes.Reader")     -- nil if BEAST Genes isn't installed
--   local letters, why = Reader.ColorGene(entity)
--
-- letters   12 letters from A to D: the mother's strand of 6, then the father's. A morph shows if both
--           strands have an A at the same place and the species has a morph there. With one A the
--           animal carries it
-- why       the reason, if letters is nil
--
-- Works for habitat animals in the open zoo. The DLL's letters for the four known genes are checked
-- against the game's own on every call. If they ever differ, the reader stays off until the game restarts.

local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local package  = global.package
local table    = global.table
local ipairs   = global.ipairs

local Reader = module(...)

-- The game runs in its install folder
local DLL    = ".\\Win64\\ovldata\\BEASTGenes\\native\\beastgenes.dll"
local LETTER = { [0] = "A", "B", "C", "D" }
local KNOWN  = {    -- a gene of GetGenes, and where its 12 letters start among the DLL's 60
	{ "tSize", 0 }, { "tLongevity", 12 }, { "tFertility", 36 }, { "tImmunity", 48 },
}

local fnRead = nil
local sOff   = nil    -- why the reader is off

local function off(sWhy)
	sOff = sWhy
	pcall(function() global.require("BEAST.Log").Append("error", "BEASTGenes", sWhy) end)
	return nil, sWhy
end

local function letter(nPacked, nPlace)
	return LETTER[(nPacked >> (2 * nPlace)) & 3]
end

local function sameAsGame(tGenes, nLow, nHigh)
	for _, tGene in ipairs(KNOWN) do
		for i = 1, 12 do
			local nPlace = tGene[2] + i - 1
			local sOurs = nPlace < 30 and letter(nLow, nPlace) or letter(nHigh, nPlace - 30)
			if tGenes[tGene[1]][i] ~= sOurs then
				return false
			end
		end
	end
	return true
end

Reader.ColorGene = function(nEntity)
	if sOff ~= nil then
		return nil, sOff
	end
	if fnRead == nil then
		local bOk, fn, sWhy = pcall(function() return package.loadlib(DLL, "ReadGenes") end)
		if not bOk or type(fn) ~= "function" then
			return off("the DLL didn't load: " .. tostring(bOk and sWhy or fn))
		end
		fnRead = fn
	end

	local bOk, oAnimals = pcall(function() return api.world.GetWorldAPIs().animals end)
	if not bOk or oAnimals == nil then
		return nil, "no zoo is open"
	end
	local bRead, nColor, nLow, nHigh = pcall(fnRead, oAnimals.GetGenes, nEntity)
	if not bRead or nColor == nil then
		return nil, "no genes for this animal"
	end
	local bGame, tGenes = pcall(function() return oAnimals:GetGenes(nEntity) end)
	if not bGame or type(tGenes) ~= "table" then
		return nil, "the game gives no genes to check this animal against"
	end
	local bCheck, bSame = pcall(sameAsGame, tGenes, nLow, nHigh)
	if not bCheck or not bSame then
		return off("the genes read don't match the game's: this version of the game isn't supported")
	end

	local tLetters = {}
	for i = 1, 12 do
		tLetters[i] = letter(nColor, i - 1)
	end
	return table.concat(tLetters)
end
