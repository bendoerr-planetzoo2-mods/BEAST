-- packs/BEASTGenes: the reader against a stand-in for the DLL
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "packs/BEASTGenes/Main/"
local check = G.check

local COLOR = "ADBCABACABAB"
local GENES = ""                    -- the DLL's other 60 letters, resilience at 25 to 36 included; no two genes alike
for i = 0, 59 do
	local n = (i * 7 + i // 5) % 4
	GENES = GENES .. ("ABCD"):sub(n + 1, n + 1)
end

local function pack(s)
	local n = 0
	for i = #s, 1, -1 do
		n = n << 2 | (s:byte(i) - 65)
	end
	return n
end

local function letters(nFirst)
	local t = {}
	for i = 1, 12 do
		t[i] = GENES:sub(nFirst + i - 1, nFirst + i - 1)
	end
	return t
end

local tGame, tAnimals, nLoads, nMorph
local function fnGetGenes()
	return tGame
end
local function fnRead(fn, nEntity)
	assert(fn == tAnimals.GetGenes, "the DLL needs the game's own GetGenes")
	if nEntity == 7 then
		return pack(COLOR), pack(GENES:sub(1, 30)), pack(GENES:sub(31))
	end
end

local fnGoodLoad = function(sPath, sName)
	nLoads = nLoads + 1
	check(sPath == ".\\Win64\\ovldata\\BEASTGenes\\native\\beastgenes.dll" and sName == "ReadGenes",
		"it loads the pack's own DLL: " .. tostring(sPath))
	return function(...) return fnRead(...) end
end

local function newAnimals(fn)
	return { GetGenes = fn, GetColourMorphInt = function() return nMorph end }
end

local function start(fnLoad)
	G.reset()
	G.start({ "BEAST", "BEASTGenes", "Content0" })
	tGame = { tSize = letters(1), tLongevity = letters(13), tFertility = letters(37), tImmunity = letters(49) }
	tAnimals = newAnimals(fnGetGenes)
	nLoads, nMorph = 0, 99
	package.loadlib = fnLoad
	G.startScreen(true)
	G.advance(2)
	G.GameScript:TransitionToNewWorld("startscreenglobe", "franchise")
	G.startScreen(false)
	G.advance(1)
	api.world.GetWorldAPIs = function() return { animals = tAnimals } end
	return require("BEASTGenes.Reader")
end

local function logged(sText)
	for _, e in ipairs(require("BEAST.Log").ReadAll()) do
		if e.sSource == "BEASTGenes" and e.sText:find(sText, 1, true) then
			return true
		end
	end
	return false
end

local Reader = start(fnGoodLoad)
local tRec = require("BEAST.Core").Mod("BEASTGenes")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.1.0", "BEAST Genes registers with BEAST")
check(nLoads == 0, "the DLL isn't loaded before a mod asks for a gene")
check(Reader.ColorGene(7) == COLOR, "the 12 letters, in order: " .. tostring(Reader.ColorGene(7)))
check(nLoads == 1, "the DLL is loaded once")

local s, sWhy = Reader.ColorGene(8)
check(s == nil and sWhy == "no genes for this animal", "an animal the DLL doesn't know: " .. tostring(sWhy))
check(Reader.ColorGene(7) == COLOR, "and the reader stays on")

tAnimals = nil
s, sWhy = Reader.ColorGene(7)
check(s == nil and sWhy == "no zoo is open", "outside a zoo: " .. tostring(sWhy))

local NO_CHECK = "the game gives no genes to check this animal against"
for sWhat, fnOther in pairs({ ["GetGenes gives nothing"] = function() end, ["GetGenes throws"] = function() error("not a habitat animal") end }) do
	tAnimals = newAnimals(fnOther)
	s, sWhy = Reader.ColorGene(7)
	check(s == nil and sWhy == NO_CHECK, sWhat .. " for this animal: " .. tostring(sWhy))
	tAnimals = newAnimals(fnGetGenes)
	check(Reader.ColorGene(7) == COLOR, "and the reader stays on")
end

G.startScreen(true)
local fnBefore, nCalls = fnRead, 0
fnRead = function(...)
	nCalls = nCalls + 1
	return fnBefore(...)
end
s, sWhy = Reader.ColorGene(7)
check(s == nil and sWhy == "no zoo is running: start screen up" and nCalls == 0, "on the main menu, with the zoo still loaded: " .. tostring(sWhy))
local tZoo = tAnimals
tAnimals = newAnimals(function() error("the storage world's animals") end)
fnRead = function(fn, nEntity)
	assert(fn == tZoo.GetGenes, "the animals that the game's screen uses")
	return pack(COLOR), pack(GENES:sub(1, 30)), pack(GENES:sub(31))
end
check(Reader.ColorGene(7, tZoo) == COLOR, "but it answers with the animals of a game screen that reads the zoo itself")
check(Reader.ColorGene(7, {}) == nil and Reader.ColorGene(7, 5) == nil, "anything else for animals: no answer and no error")
tAnimals = tZoo
fnRead = fnBefore
G.startScreen(false)
G.advance(1)
check(Reader.ColorGene(7) == COLOR, "and back in the zoo it answers")

nMorph = 0
check(COLOR:sub(1, 1) == "A" and COLOR:sub(7, 7) == "A" and Reader.ColorGene(7) == COLOR, "the game shows the morph that the letters give")
nMorph = 1
s, sWhy = Reader.ColorGene(7)
check(s == nil and sWhy:find("don't match the morph", 1, true) ~= nil and logged("don't match the morph"), "the game shows another morph: no answer")
nMorph = 99
check(Reader.ColorGene(7) == nil, "and the reader stays off")

for _, sGene in ipairs({ "tSize", "tLongevity", "tFertility", "tImmunity" }) do
	Reader = start(fnGoodLoad)
	tGame[sGene][12] = tGame[sGene][12] == "A" and "B" or "A"
	s, sWhy = Reader.ColorGene(7)
	check(s == nil and sWhy:find("don't match", 1, true) ~= nil, "one letter of " .. sGene .. " differs from the game's: no answer")
	check(logged("don't match"), "and the log says so")
	tGame[sGene] = letters(({ tSize = 1, tLongevity = 13, tFertility = 37, tImmunity = 49 })[sGene])
	check(Reader.ColorGene(7) == nil, "and the reader stays off")
end

Reader = start(function() return nil, "blocked", "open" end)
s, sWhy = Reader.ColorGene(7)
check(s == nil and sWhy == "the DLL didn't load: blocked" and logged("blocked"), "a blocked DLL: " .. tostring(sWhy))

Reader = start(nil)
check(Reader.ColorGene(7) == nil, "a game without loadlib gives no answer and no error")

Reader = start(fnGoodLoad)
for i = 1, 255 do
	local sUp = debug.getupvalue(Reader.ColorGene, i)
	if sUp == nil then
		break
	elseif sUp == "package" then
		debug.setupvalue(Reader.ColorGene, i, nil)
	end
end
s, sWhy = Reader.ColorGene(7)
check(s == nil and sWhy:find("the DLL didn't load", 1, true) ~= nil and nLoads == 0, "a game without package: " .. tostring(sWhy))

G.done("test_genes")
