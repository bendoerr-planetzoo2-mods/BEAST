-- BEASTGenes.Reader: the color morph gene, which the game hides from Lua.
--
-- For a mod:
--   local Reader = global.tryrequire("BEASTGenes.Reader")     -- nil if BEAST Genes isn't installed
--   local letters, why = Reader.ColorGene(entity, animals)
--
-- animals   optional, only for a hook on a game function that is reading the zoo's animals itself: the animals API
--           that function uses, such as Compare Mates' self.animalsAPI. Behind Trading & Storage the zoo isn't the
--           active world, and only this reaches it. Without it the animals are the running zoo's, and there is no
--           answer while no zoo is running: the main menu keeps it loaded, and a call into it there can crash the game
-- letters   12 letters from A to D: the mother's strand of 6, then the father's. A morph shows if both
--           strands have an A at the same place and the species has a morph there. With one A the
--           animal carries it. Checked in saves: the strands on 4,940 animals with both parents known,
--           the morphs on 189 with the game's name for their color
-- why       the reason, if letters is nil
--
-- Works for habitat animals in the open zoo. On every call the DLL's letters for the four known genes are
-- checked against the game's own, and the color letters against the morph the game shows, if any. If they
-- ever differ, the reader stays off until the game restarts.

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
local MORPHS = { [0] = true, true, true, true, true, true }     -- the game's index of a morph is its place; 99 is none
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

Reader.ColorGene = function(nEntity, oAnimals)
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

	if oAnimals == nil then
		local bOk, bSafe, sUnsafe = pcall(function()
			local World = global.require("BEAST.World")
			return World.ParkSafe(World.Where())
		end)
		if not bOk or bSafe ~= true then
			return nil, "no zoo is running: " .. tostring(bOk and sUnsafe or "BEAST can't tell")
		end
		pcall(function() oAnimals = api.world.GetWorldAPIs().animals end)
		if oAnimals == nil then
			return nil, "no zoo is open"
		end
	end
	local bRead, nColor, nLow, nHigh = pcall(function() return fnRead(oAnimals.GetGenes, nEntity) end)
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
	local bMorph, nMorph = pcall(function() return oAnimals:GetColourMorphInt(nEntity) end)
	if bMorph and MORPHS[nMorph] and (tLetters[nMorph + 1] ~= "A" or tLetters[nMorph + 7] ~= "A") then
		return off("the color letters don't match the morph shown: this version of the game isn't supported")
	end
	return table.concat(tLetters)
end
