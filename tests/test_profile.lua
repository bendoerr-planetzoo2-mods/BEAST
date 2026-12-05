-----------------------------------------------------------------------
--  Offline test of BEAST's profiler (phase 2 plan step 8, 3.8; spec
--  4.8): off, the dispatcher reads no timer and a tick only its budget's;
--  on, each mod's hook and tick code is timed per game frame, as self
--  time: an around without what fnNext ran (the game's original), a hook
--  without a hook that ran inside it, BEAST's tick runner without the
--  ticks; the times add up. The cached around list is rebuilt when a
--  hook goes off. The performance timer is a stand-in: code costs what
--  it adds to G.nPerf.
--  Run from the repo root:  lua.exe tests\test_profile.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
local check = G.check

-- the game's Lua numbers are 32-bit floats (spec 2.73): sums drift in the sixth digit
local function near(a, b)
	return type(a) == "number" and math.abs(a - b) <= 1e-4 * math.max(1, math.abs(b))
end

-- a game module: Advance costs 1 ms; Other.Ping costs nothing of its own
local function buildThing()
	local t = {}
	t.Advance = function(self, n)
		G.nPerf = G.nPerf + 1.0
		return n
	end
	t.Ping = function() end
	return t
end

local function pack(sPack, tMod, fnHooks)
	G.addPack(sPack, {
		AddContentToCall = function(t)
			table.insert(t, { AddBEASTMod = function(fnAdd) fnAdd(tMod) end, AddBEASTHooks = fnHooks })
		end,
	})
end

local function game()
	G.reset()
	package.preload["Game.Thing"] = function() return buildThing() end
	package.preload["Game.Other"] = function() return buildThing() end
	-- ProfMod: before 0.3 ms, around 0.2 ms of its own, after 0.1 ms plus a call into Game.Other (hooked by
	-- NestMod, 0.05 ms), a tick of 0.5 ms
	pack("ProfMod", { name = "ProfMod", version = "0.1.0", needsBEAST = "0.1",
		tick = { where = "any", budgetMs = 1, fn = function() G.nPerf = G.nPerf + 0.5 end } }, function(fnAdd)
		fnAdd({ module = "Game.Thing", func = "Advance",
			before = function() G.nPerf = G.nPerf + 0.3 end,
			around = function(fnNext, ...) G.nPerf = G.nPerf + 0.2; return fnNext(...) end,
			after = function() G.nPerf = G.nPerf + 0.1; require("Game.Other").Ping() end })
	end)
	pack("NestMod", { name = "NestMod", version = "0.1.0", needsBEAST = "0.1" }, function(fnAdd)
		fnAdd({ module = "Game.Other", func = "Ping", before = function() G.nPerf = G.nPerf + 0.05 end })
	end)
	G.start({ "BEAST", "NestMod", "ProfMod" })
	return require("BEAST.Profile"), require("Game.Thing")
end

-- timer reads, counted
local nReads = 0
local fnTimer = api.time.GetPerformanceTimer
api.time.GetPerformanceTimer = function()
	nReads = nReads + 1
	return fnTimer()
end

local function row(t, sMod, sWhat)
	for _, r in ipairs(t.tRows) do
		if r.sMod == sMod and r.sWhat == sWhat then
			return r
		end
	end
	return nil
end

-----------------------------------------------------------------------
-- 1. Off: the hooks read no timer; a tick reads only its budget's
-----------------------------------------------------------------------
local Profile, Thing = game()
check(not Profile.IsOn(), "off by default")
nReads = 0
for _ = 1, 5 do
	Thing:Advance(1)
end
check(nReads == 0, "off: five hooked calls (before, around, after, a nested hook) read no timer: " .. nReads)
nReads = 0
G.advance(1)
local nTickReads = nReads
check(nTickReads == 2, "off: a frame reads the timer only for the tick's budget (2): " .. nTickReads)

-----------------------------------------------------------------------
-- 2. On: self times, per game frame, adding up
-----------------------------------------------------------------------
Profile.On()
for _ = 1, 10 do
	G.advance(1)
	Thing:Advance(1)
	Thing:Advance(1)
end
local t = Profile.Report()
check(t.bOn and t.nFrames == 10, "on for 10 game frames: " .. tostring(t.nFrames))
local rBefore = row(t, "ProfMod", "Game.Thing.Advance before")
local rAround = row(t, "ProfMod", "Game.Thing.Advance around")
local rAfter = row(t, "ProfMod", "Game.Thing.Advance after")
local rNest = row(t, "NestMod", "Game.Other.Ping before")
local rTick = row(t, "ProfMod", "tick")
check(rBefore and rBefore.nCalls == 20 and near(rBefore.nMs, 6.0) and near(rBefore.nPerFrame, 0.6) and near(rBefore.nMaxMs, 0.3),
	"before: 20 calls, 0.3 ms each, 0.6 ms a game frame")
check(rAround and near(rAround.nMs, 4.0), "around: its own 0.2 ms a call, not the game's 1 ms inside fnNext: "
	.. tostring(rAround and rAround.nMs))
check(rAfter and near(rAfter.nMs, 2.0), "after: its own 0.1 ms a call, without the hook it called into: " .. tostring(rAfter and rAfter.nMs))
check(rNest and rNest.nCalls == 20 and near(rNest.nMs, 1.0), "the nested hook counted for its own mod")
check(rTick and rTick.nCalls == 10 and near(rTick.nPerFrame, 0.5), "the tick: 0.5 ms a game frame")
local rRunner = row(t, "BEAST", "Game.GameScript.OnAdvance before")
check(rRunner == nil or near(rRunner.nMs, 0), "BEAST's tick runner shows its own work, not the ticks': "
	.. tostring(rRunner and rRunner.nMs))
check(near(t.nMods, 1.8), "the mods' code adds up: 0.6 + 0.4 + 0.2 + 0.1 + 0.5 = 1.8 ms a game frame: " .. tostring(t.nMods))
check(t.tRows[1].sMod == "ProfMod" and t.tRows[1].sWhat == "Game.Thing.Advance before", "slowest first")
nReads = 0
G.advance(1)
check(nReads > nTickReads, "on: the profiler reads the timer too (" .. nReads .. " reads)")
local tLines = Profile.Lines(3)
check(tLines[1]:find("profiler on: 11 game frames; mods ", 1, true) ~= nil and tLines[#tLines]:find("more", 1, true) ~= nil,
	"Lines: a head and at most 3 rows: " .. tLines[1])

-----------------------------------------------------------------------
-- 3. Off again: nothing more counted; Reset empties
-----------------------------------------------------------------------
Profile.Off()
local nBefore = row(Profile.Report(), "ProfMod", "Game.Thing.Advance before").nCalls
nReads = 0
Thing:Advance(1)
check(nReads == 0 and row(Profile.Report(), "ProfMod", "Game.Thing.Advance before").nCalls == nBefore,
	"off again: no reads, no counts; the report stays")
check(G.logHas("profiler on") and G.logHas("profiler off after"), "on and off are logged")
Profile.Reset()
check(#Profile.Report().tRows == 0, "Reset empties the report")

-----------------------------------------------------------------------
-- 4. The around list is kept, and built again when a hook goes off (Kitten on #21)
-----------------------------------------------------------------------
local tTarget = BEASTState.tDispatch.tModules["game.thing"].tTargets.Advance
Thing:Advance(1)
local tFirst = tTarget.tActive
Thing:Advance(1)
check(type(tFirst) == "table" and tTarget.tActive == tFirst and #tFirst == 1, "the active around list is built once and kept")
require("BEAST.Dispatcher").SwitchOffMod("ProfMod", "test")
check(tTarget.tActive == nil, "a hook switched off drops it")
local nPerf = G.nPerf
Thing:Advance(1)
check(tTarget.tActive == false and near(G.nPerf - nPerf, 1.0), "built again: no around left; only the game's 1 ms ran")

-----------------------------------------------------------------------
-- 5. Reset (or On) inside an open region leaves it right: the running count is never reset (Kitten on #36)
-----------------------------------------------------------------------
Profile.On()
for _ = 1, 100 do
	local tS, nA = Profile.Begin()
	G.nPerf = G.nPerf + 1
	Profile.End(tS, nA, "Early", "x")
end
local tO, nO = Profile.Begin()
G.nPerf = G.nPerf + 1.5
local tI, nI = Profile.Begin()
G.nPerf = G.nPerf + 1
Profile.Reset()
Profile.End(tI, nI, "Inner", "y")
G.nPerf = G.nPerf + 1.5
Profile.End(tO, nO, "Outer", "z")
local tR = Profile.Report()
local rOuter = row(tR, "Outer", "z")
check(rOuter and near(rOuter.nMs, 3.0) and near(rOuter.nMaxMs, 3.0),
	"Reset inside an open region: its own 3 ms, not 3 plus the earlier 100: " .. tostring(rOuter and rOuter.nMs))
check(row(tR, "Early", "x") == nil and near(row(tR, "Inner", "y").nMs, 1.0), "the rows before the Reset are gone; the inner region 1 ms")
local tO2, nO2 = Profile.Begin()
G.nPerf = G.nPerf + 2
Profile.Off()
Profile.On()
Profile.End(tO2, nO2, "Across", "on")
check(near(row(Profile.Report(), "Across", "on").nMs, 2.0), "Off and On inside an open region: its own 2 ms")
local tB2, nB2 = Profile.Begin()
check(tB2 ~= nil and nB2 ~= nil, "Begin gives two values, no table (Kitten on #36)")
Profile.End(tB2, nB2, "Two", "values")

-----------------------------------------------------------------------
-- 6. Game code under an around stays with the region that called it; the count goes back to 0 (Old Man on #37)
-----------------------------------------------------------------------
Profile.Reset()
local P = Profile.State()
check(P.nOpen == 0 and P.nInner == 0, "no region open: the count is 0")
local tA, nA = Profile.Begin()            -- ModA's before hook calls a function ModB wraps
G.nPerf = G.nPerf + 0.04                  -- ModA's own code
local tW, nW = Profile.Begin()            -- ModB's around
G.nPerf = G.nPerf + 0.02                  -- ModB's own code
local tN, nN = Profile.Begin()            -- its fnNext
G.nPerf = G.nPerf + 1.0                   -- the game's function
local nGame = Profile.Skip(tN, nN)
Profile.End(tW, nW, "ModB", "around", nGame)
check(P.nOpen == 1, "the outer region still open")
Profile.End(tA, nA, "ModA", "before")
local t6 = Profile.Report()
check(near(nGame, 1.0), "Skip measures the game code fnNext ran: " .. tostring(nGame))
check(near(row(t6, "ModB", "around").nMs, 0.02), "the around: its own 0.02 ms")
check(near(row(t6, "ModA", "before").nMs, 1.04), "the caller pays for the game code it caused, as without the around: "
	.. tostring(row(t6, "ModA", "before").nMs))
check(P.nOpen == 0 and P.nInner == 0, "the outermost region closed: the count back to 0, so it never grows large (32-bit floats, 2.73)")
check(Profile.Report().nOpen == 0 and Profile.Lines()[1]:find("; open regions 0", 1, true) ~= nil, "the report shows the open regions (Kitten on #37)")

-----------------------------------------------------------------------
-- 7. Three levels deep, and a timer that fails inside (Lilith on #37)
-----------------------------------------------------------------------
Profile.Reset()
local t1, n1 = Profile.Begin()
G.nPerf = G.nPerf + 1.0
local t2, n2 = Profile.Begin()
G.nPerf = G.nPerf + 0.5
local t3, n3 = Profile.Begin()
G.nPerf = G.nPerf + 0.25
Profile.End(t3, n3, "Deep", "c")
Profile.End(t2, n2, "Deep", "b")
Profile.End(t1, n1, "Deep", "a")
local t7 = Profile.Report()
check(near(row(t7, "Deep", "a").nMs, 1.0) and near(row(t7, "Deep", "b").nMs, 0.5) and near(row(t7, "Deep", "c").nMs, 0.25),
	"three levels: each its own time (a " .. tostring(row(t7, "Deep", "a").nMs) .. ")")
Profile.Reset()
t1, n1 = Profile.Begin()
G.nPerf = G.nPerf + 0.3
t2, n2 = Profile.Begin()
G.nPerf = G.nPerf + 0.2
t3, n3 = Profile.Begin()
G.nPerf = G.nPerf + 0.1
Profile.End(t3, n3, "Fail", "c")
G.bNoPerfTimer = true
Profile.End(t2, n2, "Fail", "b")       -- its timer read fails
G.bNoPerfTimer = false
Profile.End(t1, n1, "Fail", "a")
local t8 = Profile.Report()
check(row(t8, "Fail", "b") == nil and near(row(t8, "Fail", "c").nMs, 0.1) and near(row(t8, "Fail", "a").nMs, 0.5),
	"a failed timer read: that region is dropped, its own time falls to the region around it, nothing is counted twice")
check(P.nOpen == 0 and P.nInner == 0, "and the count is back to 0")

-----------------------------------------------------------------------
-- 8. The row total is a compensated sum: a guard that runs on CI's 64-bit Lua and on this 32-bit-float build alike
-- (Old Man on #37). At a total where the float's step is 2 ms (2^53 in doubles, 2^24 in floats) a plain total doesn't
-- move for a 1 ms add; the compensated one gains each
-----------------------------------------------------------------------
local nWarm = (2 ^ 24 + 1 == 2 ^ 24) and 2 ^ 24 or 2 ^ 53
Profile.Reset()
local tK, nK = Profile.Begin()
Profile.End(tK, nK, "Kahan", "x")
local rK = P.tRows["Kahan\tx"]
rK.nMs, rK.nComp = nWarm, 0
for _ = 1, 10 do
	tK, nK = Profile.Begin()
	G.nPerf = G.nPerf + 1.0
	Profile.End(tK, nK, "Kahan", "x")
end
check(rK.nMs - nWarm == 10, "ten 1 ms calls on a " .. tostring(nWarm) .. " ms total add 10 ms (a plain sum adds 0): " .. tostring(rK.nMs - nWarm))
Profile.Off()

G.done("test_profile")
