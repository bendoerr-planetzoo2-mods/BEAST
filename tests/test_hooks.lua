-----------------------------------------------------------------------
--  Offline test of hooks for mods (phase 2 plan step 1, 3.11; spec 4.10,
--  4.10a): AddBEASTHooks collected in Setup; before, after and around in
--  a stated order; around's rules (arguments, results, skipping the
--  original, catching its error, a mod throwing before or after fnNext,
--  the original once a call, its own error unchanged and counted against
--  no mod); yielding through around; the manager-load and SetModes
--  routes; the already-loaded warning; owners, refusals and switching off.
--  Run from the repo root:  lua.exe tests\test_hooks.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
local check = G.check

local tCalls = {}
local function rec(s)
	tCalls[#tCalls + 1] = s
end
local function calls()
	local s = table.concat(tCalls, ",")
	tCalls = {}
	return s
end

-- a game module with a few kinds of function
local function buildThing(sTag)
	local t = {}
	t.Advance = function(self, n)
		rec("game" .. (sTag or "") .. "(" .. tostring(n) .. ")")
		return n, "two"
	end
	t.Fail = function(self, e)
		rec("fail")
		error(e, 0)
	end
	t.Probe = function()
		for nLevel = 2, 60 do
			local tInfo = debug.getinfo(nLevel, "f")
			if tInfo == nil then
				return false
			end
			if tInfo.func == pcall then
				return true
			end
		end
		return false
	end
	t.Yielder = function(self, n)
		local x = coroutine.yield("paused")
		return n + x
	end
	return t
end

-- a pack whose content entry has AddBEASTMod (one or more mods) and AddBEASTHooks;
-- queued, and added by freshGame after G.reset() (which clears package.loaded)
local tQueued = {}
local function hookPack(sPack, tMods, fnHooks)
	tQueued[#tQueued + 1] = { sPack, tMods, fnHooks }
end

local function addQueued()
	for _, q in ipairs(tQueued) do
		local sPack, tMods, fnHooks = q[1], q[2], q[3]
		G.addPack(sPack, {
		AddContentToCall = function(t)
			table.insert(t, {
				AddBEASTMod = function(fnAdd)
					for _, m in ipairs(tMods) do
						fnAdd(m)
					end
				end,
				AddBEASTHooks = fnHooks,
			})
		end,
	})
	end
	tQueued = {}
end

local function mod(sName, sNeeds)
	return { name = sName, version = "0.1.0", needsBEAST = sNeeds or "0.1" }
end

local function status(sMod, sTarget)
	for _, t in ipairs(require("BEAST.Dispatcher").Status()) do
		if sTarget == nil or t.sName == sTarget then
			for _, h in ipairs(t.tHooks) do
				if h.sMod == sMod then
					return h
				end
			end
		end
	end
	return nil
end

-- a fresh game: Game.Thing loads later, through require; the environment
-- and ModeHelper are loaded before mods (2.45)
local function freshGame(tPacks, fnBefore)
	G.reset()
	addQueued()
	tCalls = {}
	package.preload["Game.Thing"] = function() return buildThing() end
	local Env = {}
	Env._LoadManagerModule = function(self, sName)
		-- loads a manager without the global require (the route BEAST covers)
		local t = buildThing("M")
		package.loaded[string.lower(sName)] = t
		return t
	end
	package.loaded["environment.environment"] = Env
	local ModeHelper = {}
	ModeHelper.SetModes = function(self, sName)
		-- the game can replace a module's table here (2.57)
		package.loaded["game.other"] = buildThing("O" .. tostring(sName))
	end
	package.loaded["gamehelpers.modehelper"] = ModeHelper
	if fnBefore ~= nil then
		fnBefore()
	end
	G.start(tPacks)
	return require("BEAST.Dispatcher")
end

-----------------------------------------------------------------------
-- 1. Two mods on one function: before, around, after in the stated order
-----------------------------------------------------------------------
hookPack("AlphaMod", { mod("AlphaMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", order = 20,
		before = function(self, n) rec("A.before") end,
		around = function(fnNext, self, n) rec("A.in"); local a, b = fnNext(self, n); rec("A.out"); return a, b end,
		after = function() rec("A.after") end })
end)
hookPack("ZuluMod", { mod("ZuluMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", order = 10,
		before = function() rec("Z.before") end,
		around = function(fnNext, self, n) rec("Z.in"); local a, b = fnNext(self, n); rec("Z.out"); return a, b end,
		after = function() rec("Z.after") end })
end)
local Dispatcher = freshGame({ "AlphaMod", "BEAST", "ZuluMod" })
check(G.logHas("2 mod hooks added from 2 AddBEASTHooks entries"), "hooks collected in Setup: " .. G.logText():sub(-300))
check(G.logHas("hooks Game.Thing.Advance (before+around+after, order 20)"), "BEAST logs which mod hooks which function")
check(not G.logHas("AlphaMod's hook on Game.Thing.Advance: the module was already loaded"), "no warning: the module loads later")
local Thing = require("Game.Thing")
local a, b = Thing:Advance(7)
check(a == 7 and b == "two", "results come through the chain")
check(calls() == "Z.before,A.before,Z.in,A.in,game(7),A.out,Z.out,Z.after,A.after",
	"befores by order, arounds lower order outside, the original innermost, then afters")

-----------------------------------------------------------------------
-- 2. around's powers: arguments, results, skipping, catching the error
-----------------------------------------------------------------------
local tMode = {}
hookPack("PowerMod", { mod("PowerMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", around = function(fnNext, self, n)
		if tMode.skip then
			return "skipped"
		end
		local r = fnNext(self, (tMode.scale or 1) * n)
		return r + (tMode.add or 0), "changed"
	end })
	fnAdd({ module = "Game.Thing", func = "Fail", around = function(fnNext, self, e)
		local bOk, err = pcall(fnNext, self, e)
		if not bOk then
			return "guarded: " .. tostring(err)
		end
	end })
end)
Dispatcher = freshGame({ "BEAST", "PowerMod" })
Thing = require("Game.Thing")
tMode = { scale = 10 }
a, b = Thing:Advance(3)
check(a == 30 and b == "changed" and calls() == "game(30)", "an around changes the arguments and the results")
tMode = { add = 1 }
a = Thing:Advance(3)
check(a == 4 and calls() == "game(3)", "an around changes the result")
tMode = { skip = true }
a = Thing:Advance(3)
check(a == "skipped" and calls() == "", "an around skips the original")
check(Thing:Fail("boom") == "guarded: boom" and calls() == "fail", "an around catches the original's error")
check(status("PowerMod", "Game.Thing.Fail").nErrors == 0, "catching the original's error isn't a fault")

-----------------------------------------------------------------------
-- 3. A mod's around throwing before and after fnNext; the original once
-----------------------------------------------------------------------
local sWhen = "before"
hookPack("ThrowMod", { mod("ThrowMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", around = function(fnNext, self, n)
		if sWhen == "before" then
			error("mod error before")
		end
		local r = fnNext(self, n)
		if sWhen == "twice" then
			fnNext(self, n)
		end
		if sWhen == "after" then
			error("mod error after")
		end
		return r
	end })
end)
Dispatcher = freshGame({ "BEAST", "ThrowMod" })
Thing = require("Game.Thing")
a, b = Thing:Advance(5)
check(a == 5 and b == "two" and calls() == "game(5)", "thrown before fnNext: BEAST calls it once itself; the caller gets its results")
sWhen = "after"
a, b = Thing:Advance(6)
check(a == 6 and b == "two" and calls() == "game(6)", "thrown after fnNext: the caller gets fnNext's results, the original ran once")
check(status("ThrowMod").nErrors == 2, "both count against the mod: " .. tostring(status("ThrowMod").nErrors))
sWhen = "twice"
a = Thing:Advance(8)
check(a == 8 and calls() == "game(8)", "fnNext called twice: the original still runs once")
sWhen = "before"
Thing:Advance(9)
calls()
check(status("ThrowMod").bOff and G.logHas("ThrowMod's hook on Game.Thing.Advance switched off after 3 errors (around)"),
	"off after 3 errors")
check(Thing:Advance(10) == 10 and calls() == "game(10)", "once off, the call goes straight to the original")

-----------------------------------------------------------------------
-- 4. The original's own error: unchanged, against no mod; a mod's other error counts
-----------------------------------------------------------------------
local bReplace = false
hookPack("PassMod", { mod("PassMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Fail", around = function(fnNext, self, e)
		if bReplace then
			local bOk = pcall(fnNext, self, e)
			error("the mod's own error")
		end
		return fnNext(self, e)
	end })
	fnAdd({ module = "Game.Thing", func = "Probe", before = function() end, after = function() end })
end)
Dispatcher = freshGame({ "BEAST", "PassMod" })
Thing = require("Game.Thing")
local tErr = { "the game's own error object" }
local bOk, e = pcall(Thing.Fail, Thing, tErr)
check(not bOk and e == tErr, "the original's error object passes through an around unchanged")
bOk, e = pcall(Thing.Fail, Thing, "plain message")
check(not bOk and e == "plain message", "a string error is unchanged too (no position added): " .. tostring(e))
check(status("PassMod", "Game.Thing.Fail").nErrors == 0, "the original's error counts against no mod")
bReplace = true
bOk, e = pcall(Thing.Fail, Thing, tErr)
check(not bOk and e == tErr, "a mod that replaces the original's error: the caller still gets the original's")
check(status("PassMod", "Game.Thing.Fail").nErrors == 1, "and the replacement counts against the mod")
calls()
check(Thing:Probe() == false, "before and after only: the original runs outside any pcall (4.10a)")

-- a mod that catches the original's error and rethrows it the usual way, error(e):
-- a string gains a position prefix; it is still the original's, never the mod's (Kitten on #21)
hookPack("RethrowMod", { mod("RethrowMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Fail", around = function(fnNext, self, err)
		local bOk, e = pcall(fnNext, self, err)
		if not bOk then
			error(e)
		end
	end })
end)
Dispatcher = freshGame({ "BEAST", "RethrowMod" })
Thing = require("Game.Thing")
for _ = 1, 3 do
	bOk, e = pcall(Thing.Fail, Thing, "plain message")
end
check(not bOk and e == "plain message", "a plain error(e) rethrow: the caller gets the original's string, no prefix: " .. tostring(e))
bOk, e = pcall(Thing.Fail, Thing, tErr)
check(not bOk and e == tErr, "and a table error is the same table")
check(status("RethrowMod").nErrors == 0 and not status("RethrowMod").bOff, "the rethrows count against no mod, and it stays on")
calls()

-----------------------------------------------------------------------
-- 5. Yielding through around (the game's code runs on coroutines, 2.41)
-----------------------------------------------------------------------
hookPack("YieldMod", { mod("YieldMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Yielder", around = function(fnNext, self, n)
		rec("Y.in")
		local r = fnNext(self, n)
		rec("Y.out")
		return r * 2
	end })
end)
Dispatcher = freshGame({ "BEAST", "YieldMod" })
Thing = require("Game.Thing")
local co = coroutine.create(function() return Thing:Yielder(5) end)
local bR1, v1 = coroutine.resume(co)
check(bR1 and v1 == "paused", "the original yields through the around: " .. tostring(v1))
local bR2, v2 = coroutine.resume(co, 10)
check(bR2 and v2 == 30 and calls() == "Y.in,Y.out", "and resumes: (5 + 10) * 2 = " .. tostring(v2))

-----------------------------------------------------------------------
-- 6. The routes: a manager loaded through an environment; SetModes
-----------------------------------------------------------------------
hookPack("RouteMod", { mod("RouteMod") }, function(fnAdd)
	fnAdd({ module = "Managers.TestManager", func = "Advance", before = function() rec("R.mgr") end })
	fnAdd({ module = "Game.Other", func = "Advance", before = function() rec("R.other") end })
end)
Dispatcher = freshGame({ "BEAST", "RouteMod" })
local Env = package.loaded["environment.environment"]
local Mgr = Env:_LoadManagerModule("Managers.TestManager")
Mgr = package.loaded["managers.testmanager"]
Mgr:Advance(1)
check(calls() == "R.mgr,gameM(1)", "a manager loaded through the environment is hooked (re-checked after the load)")
local ModeHelper = package.loaded["gamehelpers.modehelper"]
ModeHelper:SetModes(1)
package.loaded["game.other"]:Advance(2)
check(calls() == "R.other,gameO1(2)", "a table the game swaps in during SetModes is hooked after it (2.57)")
ModeHelper:SetModes(2)
package.loaded["game.other"]:Advance(3)
check(calls() == "R.other,gameO2(3)", "and again on the next SetModes")
local tPages = require("BEAST.Pages").tHooks
local tWant = { ["Environment.Environment._LoadManagerModule"] = false, ["GameHelpers.ModeHelper.SetModes"] = false }
for _, t in ipairs(tPages) do
	local s = t.sModule .. "." .. t.sFunc
	if tWant[s] ~= nil then
		tWant[s] = true
	end
end
check(tWant["Environment.Environment._LoadManagerModule"] and tWant["GameHelpers.ModeHelper.SetModes"],
	"BEAST.Pages lists the routes' functions, so the update check covers them (G11)")

-----------------------------------------------------------------------
-- 7. A hook on an already-loaded module: warned, still wrapped
-----------------------------------------------------------------------
hookPack("LateMod", { mod("LateMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", before = function() rec("L") end })
end)
Dispatcher = freshGame({ "BEAST", "LateMod" }, function() require("Game.Thing") end)
check(G.logHas("LateMod's hook on Game.Thing.Advance: the module was already loaded, so callers that cached the function before now may never reach it (2.40)"),
	"a hook on an already-loaded module is warned of")
require("Game.Thing"):Advance(1)
check(calls() == "L,game(1)" and status("LateMod").nCalls == 1, "it is still wrapped, and its call count shows it ran")

-----------------------------------------------------------------------
-- 8. Owners and refusals
-----------------------------------------------------------------------
local bThrown = false
hookPack("TwoMods", { mod("TwoA"), mod("TwoB") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", before = function() rec("anon") end })
	fnAdd({ mod = "TwoB", module = "Game.Thing", func = "Advance", before = function() rec("TwoB") end })
	fnAdd({ mod = "OneMod", module = "Game.Thing", func = "Advance", before = function() rec("stolen") end })
	fnAdd({ mod = "TwoA", module = "BEAST.Core", func = "Setup", before = function() end })
	fnAdd({ mod = "TwoA", module = "Game.Thing", func = "Advance", before = function() end, priority = 1 })
	fnAdd({ mod = "TwoA", module = "Game.Thing", func = "Advance" })
	fnAdd({ mod = "TwoA", module = "Game.GameScript", func = "OnAdvance", before = function() rec("frame") end })
end)
hookPack("OneMod", { mod("OneMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", before = function() rec("One") end })
end)
hookPack("OldMod", { mod("OldMod", "0.9") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", before = function() rec("old") end })
end)
hookPack("HalfMod", { mod("HalfMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", before = function() rec("half") end })
	bThrown = true
	error("HalfMod's AddBEASTHooks breaks")
end)
hookPack("NamedBEAST", { mod("BEAST") }, nil)
Dispatcher = freshGame({ "BEAST", "HalfMod", "NamedBEAST", "OldMod", "OneMod", "TwoMods" })
require("Game.Thing"):Advance(1)
check(calls() == "One,TwoB,game(1)", "only the owned hooks of kept mods run: " .. table.concat(tCalls, ","))
check(G.logHas("this pack registered 2 mods; name the hook's owner with mod = \"<name>\""), "a pack with two mods must name the owner")
check(G.logHas("mod OneMod isn't one this pack registered"), "a hook can't claim another pack's mod")
check(G.logHas("BEAST's own modules can't be hooked"), "BEAST's modules are refused")
check(G.logHas("Game.GameScript.OnAdvance can't be hooked by a mod: use a tick (4.11)"), "the frame itself is refused: mods use a tick (Old Man on #27)")
check(G.logHas("unknown hook field priority"), "an unknown field is refused")
check(G.logHas("a hook needs a before, after or around function"), "a hook with no function is refused")
check(G.logHas("hook refused (): this pack has no mod BEAST kept"), "a skipped mod's hooks are refused")
check(bThrown and G.logHas("an AddBEASTHooks threw (HalfMod); none of its 1 hooks were added"), "a pack whose AddBEASTHooks throws adds none")
check(G.logHas("skipped mod BEAST: BEAST is BEAST's own name"), "a mod can't be named BEAST")

-----------------------------------------------------------------------
-- 9. Switching off: a skipped mod; the fail-safe switches every mod's off, never BEAST's
-----------------------------------------------------------------------
hookPack("OffA", { mod("OffA") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", before = function() rec("OffA") end })
end)
hookPack("OffB", { mod("OffB") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", around = function(fnNext, ...) rec("OffB"); return fnNext(...) end })
end)
Dispatcher = freshGame({ "BEAST", "OffA", "OffB" })
Thing = require("Game.Thing")
Thing:Advance(1)
check(calls() == "OffA,OffB,game(1)", "both mods' hooks run")
check(Dispatcher.SwitchOffMod("OffA", "test: skipped") == 1 and G.logHas("OffA's hooks switched off (1): test: skipped"), "one mod's hooks off")
Thing:Advance(2)
check(calls() == "OffB,game(2)", "the other's still run")
require("BEAST.FailSafe").Stage("e", "test stage")
Thing:Advance(3)
check(calls() == "game(3)" and G.logHas("every mod's hooks switched off (1): fail-safe stage (e)"), "a fail-safe stage switches every mod's hooks off")
local bBeastOn = false
for _, t in ipairs(Dispatcher.Status()) do
	for _, h in ipairs(t.tHooks) do
		if h.sMod == "BEAST" and not h.bOff then
			bBeastOn = true
		end
	end
end
check(bBeastOn, "BEAST's own hooks stay on")
check(status("OffB").sForms == "around", "Status names each hook's forms")

G.done("test_hooks")
