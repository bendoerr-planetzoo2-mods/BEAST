-- Test BEAST.Profile: how long each mod's hooks and ticks take per frame. A hook's time leaves
-- out other hooks it runs, and an around's leaves out the original.
--
-- Usage: lua5.3 tests/test_profile.lua

local G = dofile("tests/standins.lua")
local check = G.check

-- The game's Lua uses 32-bit floats, so sums drift slightly
local function near(a, b)
	return type(a) == "number" and math.abs(a - b) <= 1e-4 * math.max(1, math.abs(b))
end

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
	-- ProfMod's after calls Ping, which NestMod hooks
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

-- Counts timer reads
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

-- While off, the profiler reads no timer
local Profile, Thing = game()
check(not Profile.IsOn(), "the profiler starts off")
nReads = 0
for _ = 1, 5 do
	Thing:Advance(1)
end
check(nReads == 0, "while off, five hooked calls read no timer: " .. nReads)
nReads = 0
G.advance(1)
local nTickReads = nReads
check(nTickReads == 2, "while off, a frame reads the timer twice, for the tick's budget: " .. nTickReads)

-- Each hook and tick gets its own time, and the times add up
Profile.On()
for _ = 1, 10 do
	G.advance(1)
	Thing:Advance(1)
	Thing:Advance(1)
end
local t = Profile.Report()
check(t.bOn and t.nFrames == 10, "it counts 10 game frames: " .. tostring(t.nFrames))
local rBefore = row(t, "ProfMod", "Game.Thing.Advance before")
local rAround = row(t, "ProfMod", "Game.Thing.Advance around")
local rAfter = row(t, "ProfMod", "Game.Thing.Advance after")
local rNest = row(t, "NestMod", "Game.Other.Ping before")
local rTick = row(t, "ProfMod", "tick")
check(rBefore and rBefore.nCalls == 20 and near(rBefore.nMs, 6.0) and near(rBefore.nPerFrame, 0.6) and near(rBefore.nMaxMs, 0.3),
	"before takes 0.3 ms a call and 0.6 ms a frame")
check(rAround and near(rAround.nMs, 4.0), "around takes its own 0.2 ms a call, without the 1 ms of the game's function: "
	.. tostring(rAround and rAround.nMs))
check(rAfter and near(rAfter.nMs, 2.0), "after takes its own 0.1 ms a call, without the hook that ran inside it: " .. tostring(rAfter and rAfter.nMs))
check(rNest and rNest.nCalls == 20 and near(rNest.nMs, 1.0), "the hook inside it counts for its own mod")
check(rTick and rTick.nCalls == 10 and near(rTick.nPerFrame, 0.5), "the tick takes 0.5 ms a frame")
local rRunner = row(t, "BEAST", "Game.GameScript.OnAdvance before")
check(rRunner == nil or near(rRunner.nMs, 0), "BEAST's tick runner doesn't count the ticks it runs: "
	.. tostring(rRunner and rRunner.nMs))
check(near(t.nMods, 1.8), "the mods' times add up to 1.8 ms a frame: " .. tostring(t.nMods))
check(t.tRows[1].sMod == "ProfMod" and t.tRows[1].sWhat == "Game.Thing.Advance before", "the slowest comes first")
nReads = 0
G.advance(1)
check(nReads > nTickReads, "while on, the profiler reads the timer too (" .. nReads .. " reads)")
local tLines = Profile.Lines(3)
check(tLines[1]:find("profiler on: 11 game frames; mods ", 1, true) ~= nil and tLines[#tLines]:find("more", 1, true) ~= nil,
	"Lines gives a heading and at most 3 rows: " .. tLines[1])

-- Off again, the profiler counts nothing more
Profile.Off()
local nBefore = row(Profile.Report(), "ProfMod", "Game.Thing.Advance before").nCalls
nReads = 0
Thing:Advance(1)
check(nReads == 0 and row(Profile.Report(), "ProfMod", "Game.Thing.Advance before").nCalls == nBefore,
	"off again, it reads and counts nothing, and keeps the report")
check(G.logHas("profiler on") and G.logHas("profiler off after"), "turning it on and off is logged")
Profile.Reset()
check(#Profile.Report().tRows == 0, "Reset empties the report")

-- The list of arounds is kept, and rebuilt when a hook goes off
local tTarget = BEASTState.tDispatch.tModules["game.thing"].tTargets.Advance
Thing:Advance(1)
local tFirst = tTarget.tActive
Thing:Advance(1)
check(type(tFirst) == "table" and tTarget.tActive == tFirst and #tFirst == 1, "the list of arounds is built once and kept")
require("BEAST.Dispatcher").SwitchOffMod("ProfMod", "test")
check(tTarget.tActive == nil, "switching a hook off clears the list")
local nPerf = G.nPerf
Thing:Advance(1)
check(tTarget.tActive == false and near(G.nPerf - nPerf, 1.0), "the list is built again, and only the game's function runs")

-- Reset, Off and On don't spoil a time that is being measured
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
	"after a Reset halfway, the time is its own 3 ms, without the 100 ms before it: " .. tostring(rOuter and rOuter.nMs))
check(row(tR, "Early", "x") == nil and near(row(tR, "Inner", "y").nMs, 1.0), "the rows from before the Reset are gone, and the inner time is 1 ms")
local tO2, nO2 = Profile.Begin()
G.nPerf = G.nPerf + 2
Profile.Off()
Profile.On()
Profile.End(tO2, nO2, "Across", "on")
check(near(row(Profile.Report(), "Across", "on").nMs, 2.0), "after Off and On halfway, the time is its own 2 ms")
local tB2, nB2 = Profile.Begin()
check(tB2 ~= nil and nB2 ~= nil, "Begin returns two values, not a table")
Profile.End(tB2, nB2, "Two", "values")

-- The game's function counts towards the hook that called it
Profile.Reset()
local P = Profile.State()
check(P.nOpen == 0 and P.nInner == 0, "with nothing being timed, nOpen and nInner are 0")
local tA, nA = Profile.Begin()            -- ModA's before hook calls a function ModB wraps
G.nPerf = G.nPerf + 0.04                  -- ModA's own code
local tW, nW = Profile.Begin()            -- ModB's around
G.nPerf = G.nPerf + 0.02                  -- ModB's own code
local tN, nN = Profile.Begin()            -- its fnNext
G.nPerf = G.nPerf + 1.0                   -- the game's function
local nGame = Profile.Skip(tN, nN)
Profile.End(tW, nW, "ModB", "around", nGame)
check(P.nOpen == 1, "the outer time is still running")
Profile.End(tA, nA, "ModA", "before")
local t6 = Profile.Report()
check(near(nGame, 1.0), "Skip measures the game's function: " .. tostring(nGame))
check(near(row(t6, "ModB", "around").nMs, 0.02), "the around takes its own 0.02 ms")
check(near(row(t6, "ModA", "before").nMs, 1.04), "the hook that called the game's function pays for it: "
	.. tostring(row(t6, "ModA", "before").nMs))
check(P.nOpen == 0 and P.nInner == 0, "when the outermost time ends both are 0 again, so nInner never grows too large for a 32-bit float")
check(Profile.Report().nOpen == 0 and Profile.Lines()[1]:find("; open regions 0", 1, true) ~= nil, "the report shows how many times are still running")

-- No time is counted twice, three levels deep or after a failed timer read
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
	"three levels deep, each has its own time (a " .. tostring(row(t7, "Deep", "a").nMs) .. ")")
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
	"if a timer read fails, that time counts for the code around it, and nothing counts twice")
check(P.nOpen == 0 and P.nInner == 0, "nOpen and nInner are 0 again")

-- A large total must still grow by 1 ms. A plain sum stops growing at 2^24 in 32-bit floats
-- and 2^53 in doubles.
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
check(rK.nMs - nWarm == 10, "ten 1 ms calls add 10 ms to a total of " .. tostring(nWarm) .. " ms: " .. tostring(rK.nMs - nWarm))
Profile.Off()

G.done("test_profile")
