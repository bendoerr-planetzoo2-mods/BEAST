-- Test mods' hooks from AddBEASTHooks: before, after and around.
--
-- Usage: lua5.3 tests/test_hooks.lua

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

-- The game module under test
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

-- Queues a pack. G.reset() clears package.loaded, so freshGame adds the queued packs after it.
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

local function freshGame(tPacks, fnBefore)
	G.reset()
	addQueued()
	tCalls = {}
	package.preload["Game.Thing"] = function() return buildThing() end
	local Env = {}
	Env._LoadManagerModule = function(self, sName)
		-- Loads a manager without require
		local t = buildThing("M")
		package.loaded[string.lower(sName)] = t
		return t
	end
	package.loaded["environment.environment"] = Env
	local ModeHelper = {}
	ModeHelper.SetModes = function(self, sName)
		-- The game can replace a module here
		package.loaded["game.other"] = buildThing("O" .. tostring(sName))
	end
	package.loaded["gamehelpers.modehelper"] = ModeHelper
	if fnBefore ~= nil then
		fnBefore()
	end
	G.start(tPacks)
	return require("BEAST.Dispatcher")
end

-- Two mods' hooks on one function run in the stated order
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
check(G.logHas("2 mod hooks added from 2 AddBEASTHooks entries"), "Setup collects the mods' hooks: " .. G.logText():sub(-300))
check(G.logHas("hooks Game.Thing.Advance (before+around+after, order 20)"), "the log says which mod hooks which function")
check(not G.logHas("AlphaMod's hook on Game.Thing.Advance: the module was already loaded"), "no warning, because the module hasn't loaded yet")
local Thing = require("Game.Thing")
local a, b = Thing:Advance(7)
check(a == 7 and b == "two", "the results come back through every hook")
check(calls() == "Z.before,A.before,Z.in,A.in,game(7),A.out,Z.out,Z.after,A.after",
	"hooks run in order: befores, arounds with the lowest order outermost, the original, afters")

-- An around can change arguments and results, skip the original and catch its error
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
check(a == 30 and b == "changed" and calls() == "game(30)", "an around can change the arguments and results")
tMode = { add = 1 }
a = Thing:Advance(3)
check(a == 4 and calls() == "game(3)", "an around can change the result")
tMode = { skip = true }
a = Thing:Advance(3)
check(a == "skipped" and calls() == "", "an around can skip the original")
check(Thing:Fail("boom") == "guarded: boom" and calls() == "fail", "an around can catch the original's error")
check(status("PowerMod", "Game.Thing.Fail").nErrors == 0, "catching that error doesn't count against the mod")

-- If an around throws, the original still runs, and only once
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
check(a == 5 and b == "two" and calls() == "game(5)", "if an around throws before fnNext, BEAST calls the original itself and returns its results")
sWhen = "after"
a, b = Thing:Advance(6)
check(a == 6 and b == "two" and calls() == "game(6)", "if an around throws after fnNext, the caller gets fnNext's results and the original ran once")
check(status("ThrowMod").nErrors == 2, "both errors count against the mod: " .. tostring(status("ThrowMod").nErrors))
sWhen = "twice"
a = Thing:Advance(8)
check(a == 8 and calls() == "game(8)", "calling fnNext twice still runs the original once")
sWhen = "before"
Thing:Advance(9)
calls()
check(status("ThrowMod").bOff and G.logHas("ThrowMod's hook on Game.Thing.Advance switched off after 3 errors (around)"),
	"the around is switched off after 3 errors")
check(Thing:Advance(10) == 10 and calls() == "game(10)", "once it is off, calls go straight to the original")

-- The original's own errors reach the caller unchanged and count against no mod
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
check(not bOk and e == "plain message", "a string error is unchanged too, with no position added: " .. tostring(e))
check(status("PassMod", "Game.Thing.Fail").nErrors == 0, "the original's error counts against no mod")
bReplace = true
bOk, e = pcall(Thing.Fail, Thing, tErr)
check(not bOk and e == tErr, "if a mod replaces the original's error, the caller still gets the original's")
check(status("PassMod", "Game.Thing.Fail").nErrors == 1, "replacing the error counts against the mod")
calls()
check(Thing:Probe() == false, "with only before and after, the original doesn't run inside a pcall")

-- error(e) adds a position to a string, but it is still the original's error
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
check(not bOk and e == "plain message", "after error(e), the caller gets the original's string without a position: " .. tostring(e))
bOk, e = pcall(Thing.Fail, Thing, tErr)
check(not bOk and e == tErr, "a table error is still the same table")
check(status("RethrowMod").nErrors == 0 and not status("RethrowMod").bOff, "passing the error on counts against no mod")
calls()

-- The game's code runs on coroutines, so it must be able to yield through an around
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
check(bR1 and v1 == "paused", "the original can yield through an around: " .. tostring(v1))
local bR2, v2 = coroutine.resume(co, 10)
check(bR2 and v2 == 30 and calls() == "Y.in,Y.out", "it then resumes: (5 + 10) * 2 = " .. tostring(v2))

-- Hooks reach modules the game loads or replaces without require
hookPack("RouteMod", { mod("RouteMod") }, function(fnAdd)
	fnAdd({ module = "Managers.TestManager", func = "Advance", before = function() rec("R.mgr") end })
	fnAdd({ module = "Game.Other", func = "Advance", before = function() rec("R.other") end })
end)
Dispatcher = freshGame({ "BEAST", "RouteMod" })
local Env = package.loaded["environment.environment"]
local Mgr = Env:_LoadManagerModule("Managers.TestManager")
Mgr = package.loaded["managers.testmanager"]
Mgr:Advance(1)
check(calls() == "R.mgr,gameM(1)", "a manager the game loads through its environment is hooked")
local ModeHelper = package.loaded["gamehelpers.modehelper"]
ModeHelper:SetModes(1)
package.loaded["game.other"]:Advance(2)
check(calls() == "R.other,gameO1(2)", "a table the game swaps in during SetModes is hooked")
ModeHelper:SetModes(2)
package.loaded["game.other"]:Advance(3)
check(calls() == "R.other,gameO2(3)", "so is the one from the next SetModes")
local tPages = require("BEAST.Pages").tHooks
local tWant = { ["Environment.Environment._LoadManagerModule"] = false, ["GameHelpers.ModeHelper.SetModes"] = false }
for _, t in ipairs(tPages) do
	local s = t.sModule .. "." .. t.sFunc
	if tWant[s] ~= nil then
		tWant[s] = true
	end
end
check(tWant["Environment.Environment._LoadManagerModule"] and tWant["GameHelpers.ModeHelper.SetModes"],
	"BEAST.Pages lists these functions, so the update check covers them")

-- A module that is already loaded can be hooked, with a warning that some callers may miss it
hookPack("LateMod", { mod("LateMod") }, function(fnAdd)
	fnAdd({ module = "Game.Thing", func = "Advance", before = function() rec("L") end })
end)
Dispatcher = freshGame({ "BEAST", "LateMod" }, function() require("Game.Thing") end)
check(G.logHas("LateMod's hook on Game.Thing.Advance: the module was already loaded, so callers that cached the function before now may never reach it (2.40)"),
	"hooking a module that is already loaded gives a warning")
require("Game.Thing"):Advance(1)
check(calls() == "L,game(1)" and status("LateMod").nCalls == 1, "the hook still works, and its call count shows it")

-- A mod can add hooks only in its own name, and bad hooks are refused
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
check(calls() == "One,TwoB,game(1)", "only the hooks of registered mods run: " .. table.concat(tCalls, ","))
check(G.logHas("this pack registered 2 mods; name the hook's owner with mod = \"<name>\""), "a pack with two mods must say which one owns a hook")
check(G.logHas("mod OneMod isn't one this pack registered"), "a hook can't name another pack's mod")
check(G.logHas("BEAST's own modules can't be hooked"), "BEAST's own modules can't be hooked")
check(G.logHas("Game.GameScript.OnAdvance can't be hooked by a mod: use a tick (4.11)"), "OnAdvance can't be hooked, because mods should use a tick")
check(G.logHas("unknown hook field priority"), "a hook with an unknown field is refused")
check(G.logHas("a hook needs a before, after or around function"), "a hook without a function is refused")
check(G.logHas("hook refused (): this pack has no mod BEAST kept"), "a skipped mod's hooks are refused")
check(bThrown and G.logHas("an AddBEASTHooks threw (HalfMod); none of its 1 hooks were added"), "if AddBEASTHooks throws, none of that pack's hooks are added")
check(G.logHas("skipped mod BEAST: BEAST is BEAST's own name"), "a mod can't be named BEAST")

-- The fail-safe switches off every mod's hooks, but not BEAST's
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
check(Dispatcher.SwitchOffMod("OffA", "test: skipped") == 1 and G.logHas("OffA's hooks switched off (1): test: skipped"), "one mod's hooks can be switched off")
Thing:Advance(2)
check(calls() == "OffB,game(2)", "the other mod's hooks still run")
require("BEAST.FailSafe").Stage("e", "test stage")
Thing:Advance(3)
check(calls() == "game(3)" and G.logHas("every mod's hooks switched off (1): fail-safe stage (e)"), "the fail-safe switches off every mod's hooks")
local bBeastOn = false
for _, t in ipairs(Dispatcher.Status()) do
	for _, h in ipairs(t.tHooks) do
		if h.sMod == "BEAST" and not h.bOff then
			bBeastOn = true
		end
	end
end
check(bBeastOn, "BEAST's own hooks stay on")
check(status("OffB").sForms == "around", "Status says which kinds of hook a mod has")

G.done("test_hooks")
