-----------------------------------------------------------------------
--  Offline test of mods' ticks (phase 2 plan step 2, 3.3; spec 4.11):
--  every frame, told where (intro, hub, loading, park); where = "hub" /
--  "park" / "any"; the 2 ms frame budget shared in round robin; a
--  deferred tick's nDelta covering the frames it missed; off after 3
--  errors or 20 overruns in 30 runs; slow frames reported; BEAST's own
--  error kept from the game; mods off and bad ticks; no timer.
--  The performance timer is a stand-in: a tick's cost is added to G.nPerf.
--  Run from the repo root:  lua.exe tests\test_ticks.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
local check = G.check

local tCalls = {}
local function calls()
	local s = table.concat(tCalls, ",")
	tCalls = {}
	return s
end

-- the calls as a sorted set (the start rotates each frame, so order varies)
local function callSet()
	table.sort(tCalls)
	return calls()
end

-- a tick that records its name (and place, if asked) and costs nCost ms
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

-----------------------------------------------------------------------
-- 1. Every frame, told where; where = hub / park / any
-----------------------------------------------------------------------
local Tick = game({
	mod("AnyMod", tick("any", "any", nil, 0, true)),
	mod("HubMod", tick("hub", "hub", nil, 0, true)),
	mod("ParkMod", tick("park", "park", nil, 0, true)),
})
G.sWorld, G.bNoWorldScript = "introsequence", true
G.advance(2)
check(callSet() == "any@intro,any@intro", "the intro: only where = any runs, told \"intro\"")
G.sWorld, G.bNoWorldScript = "startscreenglobe", false
G.advance(1)
check(callSet() == "any@hub,hub@hub", "the main menu and hub screens: hub and any, told \"hub\" (2.50)")
G.sWorld, G.bNoWorldScript = "loadingscreen", true
G.advance(1)
check(callSet() == "any@loading", "a world with no script: only any, told \"loading\"")
G.sWorld, G.bNoWorldScript = "franchise", false
G.advance(1)
check(callSet() == "any@park,park@park", "a park: park and any, told \"park\"")
G.sWorld = "startscreenglobe"
G.advance(1)
check(callSet() == "any@hub,hub@hub", "Trading & Storage from a park is the hub world (2.50)")
check(G.logHas("world franchise (ticks see \"park\")") and G.logHas("world introsequence (ticks see \"intro\")"),
	"each world change is logged with its name (S20 checks the names)")
G.advance(3)
check(callSet() == "any@hub,any@hub,any@hub,hub@hub,hub@hub,hub@hub", "every frame")
check(countLog("world startscreenglobe") == 2, "a world is logged when it changes, not every frame")

-- the runner calls no require on a frame: BEAST's require wrapper re-checks every
-- hooked module after each call, a cost outside the tick budget (Kitten on #22)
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

-- one world a frame: the name and the script check ask the same world (Kitten on #22)
local tAsked = {}
local fnGetScript = api.world.GetScript
api.world.GetScript = function(w)
	tAsked[#tAsked + 1] = tostring(w)
	return fnGetScript(w)
end
G.sWorld = "franchise"
G.advance(1)
api.world.GetScript = fnGetScript
check(tAsked[1] == "franchise" and callSet() == "any@park,park@park", "the script check asks about the world the name came from")
G.sWorld = "startscreenglobe"
G.advance(1)
calls()

-- nDelta is OnAdvance's argument
local tDeltas = {}
game({ mod("DeltaMod", tick("d", "any", nil, 0, false, tDeltas)) })
G.advance(2)
check(#tDeltas == 2 and math.abs(tDeltas[1] - 1 / 60) < 1e-9, "a tick gets OnAdvance's delta: " .. tostring(tDeltas[1]))

-----------------------------------------------------------------------
-- 2. The frame budget, round robin, and deferred deltas (3.3)
-----------------------------------------------------------------------
local tDeltaC = {}
Tick = game({
	mod("A", tick("A", "any", 1, 1)),
	mod("B", tick("B", "any", 1, 1)),
	mod("C", tick("C", "any", 1, 1, false, tDeltaC)),
})
G.advance(1)
check(calls() == "A,B", "2 ms a frame: two 1 ms ticks run, the third waits")
G.advance(1)
check(calls() == "C,A", "the one that waited goes first next frame")
G.advance(1)
check(calls() == "B,C", "and so on, round robin")
check(math.abs(tDeltaC[1] - 2 / 60) < 1e-9, "a deferred tick's nDelta covers the frame it missed: " .. tostring(tDeltaC[1]))
check(math.abs(tDeltaC[2] - 1 / 60) < 1e-9, "and the next one is a single frame's")
local nWaits = 0
for _, s in ipairs(Tick.Status()) do
	nWaits = nWaits + s.nDeferred
end
check(nWaits == 3, "Status counts the waits: " .. nWaits)

-- light ticks all fit, and the start still rotates
game({
	mod("A", tick("A", "any", nil, 0.1)),
	mod("B", tick("B", "any", nil, 0.1)),
	mod("C", tick("C", "any", nil, 0.1)),
})
G.advance(2)
check(calls() == "A,B,C,B,C,A", "light ticks all run each frame; the first one rotates")

-- one heavy tick still runs (the first in a frame always does)
game({ mod("Heavy", tick("H", "any", 2, 3)), mod("Light", tick("L", "any", nil, 0.1)) })
G.advance(2)
check(calls() == "H,L,H", "the first tick runs even over the frame's budget; the next waits")

-----------------------------------------------------------------------
-- 3. Switching off: errors, overruns; slow frames reported
-----------------------------------------------------------------------
local nThrows = 0
game({
	mod("Thrower", { fn = function() nThrows = nThrows + 1; error("tick boom") end }),
	mod("Steady", tick("S", "any")),
})
G.advance(5)
check(nThrows == 3 and G.logHas("tick failed: ") and G.logHas("tick boom"), "a throwing tick is reported and stops after 3 errors: " .. nThrows)
check(G.logHas("tick switched off for this run: 3 errors; last: "), "switching off is logged")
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
check(not tSlow.bOff, "19 overruns: still on")
G.advance(1)
for _, s in ipairs(Tick.Status()) do
	if s.sMod == "Slow" then
		tSlow = s
	end
end
check(tSlow.bOff and G.logHas("over twice its budget of 0.25 ms on 20 of its last 30 runs"), "the 20th overrun in 30 runs switches it off")
G.advance(60)
local tHalf = nil
for _, s in ipairs(Tick.Status()) do
	if s.sMod == "Half" then
		tHalf = s
	end
end
check(not tHalf.bOff and tHalf.nCalls == 80, "overrunning every other run (15 in 30) stays on: " .. tostring(tHalf.nCalls))

game({ mod("Hog", tick("hog", "any", 2, 6)) })
G.advance(5)
check(countLog("mods' ticks took 6.00 ms in one game frame, over 5.4b's 5 ms (1 such frames so far)") == 1,
	"a frame over 5 ms is reported")
check(countLog("over 5.4b's 5 ms") == 1, "at most once every REPORT_EVERY frames, not every frame")

-----------------------------------------------------------------------
-- 4. BEAST's own error, mods off, bad ticks, no timer
-----------------------------------------------------------------------
Tick = game({ mod("Fine", tick("F", "any")) })
G.advance(1)
calls()
local T = Tick.State()
T.tList = { "not a mod record" }
local bOk, sErr = pcall(G.advance, 3)
check(bOk, "an error in BEAST's tick code never reaches the game's frame: " .. tostring(sErr))
check(countLog("the tick runner failed (logged once)") == 1, "it is logged once")

game({ mod("Off", tick("O", "any")) })
G.advance(1)
check(calls() == "O", "runs")
require("BEAST.FailSafe").Stage("e", "test")
G.advance(2)
check(calls() == "", "a fail-safe stage (mods off, 4.18): no mod's tick runs")

game({
	mod("Old", tick("old", "any"), "0.9"),
	mod("Nowhere", { fn = function() end, where = "space" }),
	mod("Greedy", { fn = function() end, budgetMs = 3 }),
	mod("NoFn", { where = "hub" }),
	mod("Good", tick("good", "hub")),
})
G.advance(1)
check(calls() == "good", "only the good tick runs")
check(G.logHas("skipped mod Nowhere: tick's where is \"space\"; it must be \"hub\", \"park\" or \"any\""), "a bad where skips the mod")
check(G.logHas("skipped mod Greedy: tick's budgetMs must be a number over 0 and at most 2"), "a budget over the frame's skips the mod")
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
check(calls() == "A,B,C,B,C,A", "no performance timer: every tick still runs, nothing measured")
check(countLog("performance timer gave nothing") == 1, "and that is logged once")

G.done("test_ticks")
