-- Test BEAST.Tick: mods' per-frame functions, which share 2 ms a frame.
--
-- Usage: lua5.3 tests/test_ticks.lua

local G = dofile("tests/standins.lua")
local check = G.check

local tCalls = {}
local function calls()
	local s = table.concat(tCalls, ",")
	tCalls = {}
	return s
end

-- Sorted, because a different tick goes first each frame
local function callSet()
	table.sort(tCalls)
	return calls()
end

-- nCost: ms the tick takes
local function tick(sName, sWhere, nBudget, nCost, bPlace, tDeltas)
	return { where = sWhere, budgetMs = nBudget, fn = function(nDelta, sPlace)
		tCalls[#tCalls + 1] = bPlace and (sName .. "@" .. tostring(sPlace)) or sName
		if tDeltas ~= nil then
			tDeltas[#tDeltas + 1] = nDelta
		end
		G.nPerf = G.nPerf + (nCost or 0)
	end }
end

local function game(tMods)
	G.reset()
	tCalls = {}
	G.addPack("TickMods", G.modPack(function(fnAdd)
		for _, m in ipairs(tMods) do
			fnAdd(m)
		end
	end))
	G.start({ "BEAST", "TickMods" })
	return require("BEAST.Tick")
end

local function mod(sName, tTick, sNeeds)
	return { name = sName, version = "0.1.0", needsBEAST = sNeeds or "0.1", tick = tTick }
end

local function countLog(sPlain)
	local n = 0
	for _, e in ipairs((require("BEAST.Log").ReadAll())) do
		if string.find(e.sText, sPlain, 1, true) then
			n = n + 1
		end
	end
	return n
end

-- A tick runs only where it asked to: the hub, the park or anywhere
local Tick = game({
	mod("AnyMod", tick("any", "any", nil, 0, true)),
	mod("HubMod", tick("hub", "hub", nil, 0, true)),
	mod("ParkMod", tick("park", "park", nil, 0, true)),
})
G.sWorld, G.bNoWorldScript = "introsequence", true
G.advance(2)
check(callSet() == "any@intro,any@intro", "in the intro only \"any\" ticks run, and are told \"intro\"")
G.sWorld, G.bNoWorldScript = "startscreenglobe", false
G.advance(1)
check(callSet() == "any@hub,hub@hub", "on the main menu \"hub\" and \"any\" ticks run, and are told \"hub\"")
G.sWorld, G.bNoWorldScript = "loadingscreen", true
G.advance(1)
check(callSet() == "any@loading", "in a world without a script only \"any\" ticks run, and are told \"loading\"")
G.sWorld, G.bNoWorldScript = "franchise", false
G.advance(1)
check(callSet() == "any@park,park@park", "in a park \"park\" and \"any\" ticks run, and are told \"park\"")
G.sWorld = "startscreenglobe"
G.advance(1)
check(callSet() == "any@hub,hub@hub", "Trading & Storage counts as the hub")
check(G.logHas("world franchise (ticks see \"park\")") and G.logHas("world introsequence (ticks see \"intro\")"),
	"each world change is logged with the world's name")
G.advance(3)
check(callSet() == "any@hub,any@hub,any@hub,hub@hub,hub@hub,hub@hub", "the ticks run every frame")
check(countLog("world startscreenglobe") == 2, "a world is logged when it changes, not every frame")

-- BEAST's require re-checks every hook, which is too slow to do each frame
local fnRequire = require
local nRequires = 0
require = function(...)
	nRequires = nRequires + 1
	return fnRequire(...)
end
G.advance(10)
require = fnRequire
check(nRequires == 0, "ten frames of ticks call require " .. nRequires .. " times")
calls()

-- The world's name and script must come from the same world
local tAsked = {}
local fnGetScript = api.world.GetScript
api.world.GetScript = function(w)
	tAsked[#tAsked + 1] = tostring(w)
	return fnGetScript(w)
end
G.sWorld = "franchise"
G.advance(1)
api.world.GetScript = fnGetScript
check(tAsked[1] == "franchise" and callSet() == "any@park,park@park", "the script is looked up in the world the name came from")
G.sWorld = "startscreenglobe"
G.advance(1)
calls()

local tDeltas = {}
game({ mod("DeltaMod", tick("d", "any", nil, 0, false, tDeltas)) })
G.advance(2)
check(#tDeltas == 2 and math.abs(tDeltas[1] - 1 / 60) < 1e-9, "a tick gets the time from OnAdvance: " .. tostring(tDeltas[1]))

-- Ticks share 2 ms a frame, and one that had to wait goes first in the next
local tDeltaC = {}
Tick = game({
	mod("A", tick("A", "any", 1, 1)),
	mod("B", tick("B", "any", 1, 1)),
	mod("C", tick("C", "any", 1, 1, false, tDeltaC)),
})
G.advance(1)
check(calls() == "A,B", "two 1 ms ticks fit in a frame, and the third waits")
G.advance(1)
check(calls() == "C,A", "the one that waited goes first in the next frame")
G.advance(1)
check(calls() == "B,C", "the ticks keep taking turns")
check(math.abs(tDeltaC[1] - 2 / 60) < 1e-9, "a tick that waited is told the time of both frames: " .. tostring(tDeltaC[1]))
check(math.abs(tDeltaC[2] - 1 / 60) < 1e-9, "after that it is told one frame's time again")
local nWaits = 0
for _, s in ipairs(Tick.Status()) do
	nWaits = nWaits + s.nDeferred
end
check(nWaits == 3, "Status counts how often ticks waited: " .. nWaits)

-- Light ticks all run every frame
game({
	mod("A", tick("A", "any", nil, 0.1)),
	mod("B", tick("B", "any", nil, 0.1)),
	mod("C", tick("C", "any", nil, 0.1)),
})
G.advance(2)
check(calls() == "A,B,C,B,C,A", "light ticks all run every frame, and a different one goes first")

-- The first tick in a frame always runs, even a heavy one
game({ mod("Heavy", tick("H", "any", 2, 3)), mod("Light", tick("L", "any", nil, 0.1)) })
G.advance(2)
check(calls() == "H,L,H", "a heavy tick that goes first still runs, and the next one waits")

-- A tick that keeps failing or going over twice its budget is switched off
local nThrows = 0
game({
	mod("Thrower", { fn = function() nThrows = nThrows + 1; error("tick boom") end }),
	mod("Steady", tick("S", "any")),
})
G.advance(5)
check(nThrows == 3 and G.logHas("tick failed: ") and G.logHas("tick boom"), "a tick that throws is logged, and stops after 3 errors: " .. nThrows)
check(G.logHas("tick switched off for this run: 3 errors; last: "), "switching it off is logged")
check(calls() == "S,S,S,S,S", "the other tick runs every frame")

Tick = game({
	mod("Slow", tick("slow", "any", 0.25, 1)),
	mod("Half", { budgetMs = 0.25, fn = function()
		tCalls[#tCalls + 1] = "half"
		local n = 0
		for _, s in ipairs(require("BEAST.Tick").Status()) do
			if s.sMod == "Half" then
				n = s.nCalls
			end
		end
		G.nPerf = G.nPerf + (n % 2 == 0 and 1 or 0)
	end }),
})
G.advance(19)
local tSlow = nil
for _, s in ipairs(Tick.Status()) do
	if s.sMod == "Slow" then
		tSlow = s
	end
end
check(not tSlow.bOff, "after 19 runs over twice its budget the tick is still on")
G.advance(1)
for _, s in ipairs(Tick.Status()) do
	if s.sMod == "Slow" then
		tSlow = s
	end
end
check(tSlow.bOff and G.logHas("over twice its budget of 0.25 ms on 20 of its last 30 runs"), "after 20 of its last 30 runs over twice its budget it is switched off")
G.advance(60)
local tHalf = nil
for _, s in ipairs(Tick.Status()) do
	if s.sMod == "Half" then
		tHalf = s
	end
end
check(not tHalf.bOff and tHalf.nCalls == 80, "a tick over twice its budget every other run stays on: " .. tostring(tHalf.nCalls))

game({ mod("Hog", tick("hog", "any", 2, 6)) })
G.advance(5)
check(countLog("mods' ticks took 6.00 ms in one game frame, over the 5 ms limit (1 such frames so far)") == 1,
	"a frame over 5 ms is logged")
check(countLog("over the 5 ms limit") == 1, "it is logged at most once every REPORT_EVERY frames")

-- BEAST's own errors, mods off, bad ticks and no timer never stop the game
Tick = game({ mod("Fine", tick("F", "any")) })
G.advance(1)
calls()
local T = Tick.State()
T.tList = { "not a mod record" }
local bOk, sErr = pcall(G.advance, 3)
check(bOk, "an error in BEAST's tick code never reaches the game: " .. tostring(sErr))
check(countLog("the tick runner failed (logged once)") == 1, "that is logged once")

game({ mod("Off", tick("O", "any")) })
G.advance(1)
check(calls() == "O", "the tick runs")
require("BEAST.FailSafe").Stage("e", "test")
G.advance(2)
check(calls() == "", "no mod's tick runs while mods are off")

game({
	mod("Old", tick("old", "any"), "0.9"),
	mod("Nowhere", { fn = function() end, where = "space" }),
	mod("Greedy", { fn = function() end, budgetMs = 3 }),
	mod("NoFn", { where = "hub" }),
	mod("Good", tick("good", "hub")),
})
G.advance(1)
check(calls() == "good", "only the good tick runs")
check(G.logHas("skipped mod Nowhere: tick's where is \"space\"; it must be \"hub\", \"park\" or \"any\""), "a bad \"where\" skips the mod")
check(G.logHas("skipped mod Greedy: tick's budgetMs must be a number over 0 and at most 2"), "a budget over 2 ms skips the mod")
check(G.logHas("skipped mod NoFn: tick needs fn, a function"), "a tick without fn skips the mod")

G.reset()
tCalls = {}
G.bNoPerfTimer = true
G.addPack("TickMods", G.modPack(function(fnAdd)
	fnAdd(mod("A", tick("A", "any", 1, 1)))
	fnAdd(mod("B", tick("B", "any", 1, 1)))
	fnAdd(mod("C", tick("C", "any", 1, 1)))
end))
G.start({ "BEAST", "TickMods" })
G.advance(2)
check(calls() == "A,B,C,B,C,A", "without a timer every tick still runs")
check(countLog("performance timer gave nothing") == 1, "the missing timer is logged once")

G.done("test_ticks")
