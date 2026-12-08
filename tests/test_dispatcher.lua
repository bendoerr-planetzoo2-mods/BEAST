-----------------------------------------------------------------------
--  Offline test of BEAST's dispatcher (phase 1 plan step 2; spec 4.10,
--  4.10a): X9's cases plus a new table, the original restored, the file
--  run again into the same table, a foreign wrapper not wrapped over,
--  the game's own error unchanged, a mod's error caught and off after 3.
--  Run from the repo root:  lua.exe tests\test_dispatcher.lua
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

-- a game module, built fresh each time its file "runs"
local nBuilds = 0
local function buildThing(t)
	nBuilds = nBuilds + 1
	local nBuild = nBuilds
	t = t or {}
	t.Advance = function(self, n)
		rec("game" .. nBuild)
		return n, nil, "three"
	end
	t.Fail = function(self, e)
		rec("fail")
		error(e, 0)
	end
	t.Probe = function()
		-- true when a pcall is on the call stack
		for nLevel = 2, 50 do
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
	t.Other = function() return nBuild end
	t.Other2 = function() return nBuild end
	return t
end

local function freshGame()
	G.reset()
	nBuilds = 0
	tCalls = {}
	package.preload["Game.Thing"] = function() return buildThing() end
	G.start({ "BEAST" })
	return require("BEAST.Dispatcher")
end

-----------------------------------------------------------------------
-- 1. Boot hooks require and tryrequire; hooks before the module loads;
--    stated order (order, then mod name), not registration order
-----------------------------------------------------------------------
local Dispatcher = freshGame()
check(require ~= G.fnRequire and tryrequire ~= G.fnTryRequire, "boot wrapped require and tryrequire")
check(G.logHas("require and tryrequire hooked"), "the require hook is logged")
check(Dispatcher.Hook("Zeta", { module = "Game.Thing", func = "Advance", before = function() rec("Zeta") end, after = function() rec("Zeta.after") end }),
	"a hook before the module loads is accepted")
Dispatcher.Hook("Alpha", { module = "Game.Thing", func = "Advance", before = function() rec("Alpha") end })
Dispatcher.Hook("Mid", { module = "Game.Thing", func = "Advance", order = -5, before = function() rec("Mid") end })
local Thing = require("Game.Thing")
check(G.logHas("Game.Thing.Advance: dispatcher in place (require); 3 hooks"), "installed when the module loads")
local a, b, c = Thing:Advance(7)
check(calls() == "Mid,Alpha,Zeta,game1,Zeta.after", "order: Mid (-5), then Alpha, Zeta by name; game in between")
local tRet = table.pack(Thing:Advance(7))
calls()
check(tRet.n == 3 and tRet[1] == 7 and tRet[2] == nil and tRet[3] == "three", "every return value passes, nil included")

-- hooks get the original's arguments
local tArgs = nil
Dispatcher.Hook("Args", { module = "Game.Thing", func = "Advance", order = 10, before = function(self, n) tArgs = { self, n } end })
Thing:Advance(42)
calls()
check(tArgs ~= nil and tArgs[1] == Thing and tArgs[2] == 42, "a late hook joins the dispatcher and gets the same arguments (X9)")

-----------------------------------------------------------------------
-- 2. Errors (4.10a)
-----------------------------------------------------------------------
Dispatcher = freshGame()
Thing = require("Game.Thing")
local nBad = 0
Dispatcher.Hook("Bad", { module = "Game.Thing", func = "Advance", before = function() nBad = nBad + 1; error("bad hook") end })
Dispatcher.Hook("Good", { module = "Game.Thing", func = "Advance", before = function() rec("Good") end })
Dispatcher.Hook("Watch", { module = "Game.Thing", func = "Fail", before = function() rec("Watch") end, after = function() rec("Watch.after") end })
local n1 = Thing:Advance(1)
check(n1 == 1 and calls() == "Good,game1", "a throwing hook is skipped; the others and the game run")
Thing:Advance(2)
Thing:Advance(3)
Thing:Advance(4)
calls()
check(nBad == 3, "off after 3 errors: called " .. nBad .. " times")
check(G.logHas("Bad's hook on Game.Thing.Advance switched off after 3 errors (before); last:"), "switching off is logged")
local tStatus = Dispatcher.Status()
local tHookBad = nil
for _, t in ipairs(tStatus) do
	if t.sName == "Game.Thing.Advance" then
		for _, h in ipairs(t.tHooks) do
			if h.sMod == "Bad" then
				tHookBad = h
			end
		end
	end
end
check(tHookBad ~= nil and tHookBad.bOff and tHookBad.nErrors == 3, "Status shows the hook off")

-- the game's own error reaches the caller unchanged, and isn't a hook fault
local tErr = { "the game's own error object" }
local bOk, e = pcall(Thing.Fail, Thing, tErr)
check(not bOk and e == tErr, "the original's error object reaches the caller unchanged")
check(calls() == "Watch,fail", "before ran, the original threw, after didn't run")
bOk, e = pcall(Thing.Fail, Thing, "plain message")
check(not bOk and e == "plain message", "a string error is unchanged too: " .. tostring(e))
calls()
local nWatchErrors = nil
for _, t in ipairs(Dispatcher.Status()) do
	for _, h in ipairs(t.tHooks) do
		if h.sMod == "Watch" then
			nWatchErrors = h.nErrors
		end
	end
end
check(nWatchErrors == 0 and not G.logHas("Watch's hook on Game.Thing.Fail switched off"), "the game's error is not counted against a hook")

-- the original runs outside any pcall: no pcall on its call stack
Dispatcher = freshGame()
Thing = require("Game.Thing")
Dispatcher.Hook("Any", { module = "Game.Thing", func = "Probe", before = function() end, after = function() end })
check(Thing:Probe() == false, "no pcall between the caller and the game's original")

-----------------------------------------------------------------------
-- 3. A hook added after the module loaded; tryrequire; a missing function
-----------------------------------------------------------------------
Dispatcher = freshGame()
Thing = tryrequire("Game.Thing")
check(type(Thing) == "table", "tryrequire through BEAST's wrapper returns the module")
Dispatcher.Hook("Late", { module = "Game.Thing", func = "Advance", before = function() rec("Late") end })
Thing:Advance(1)
check(calls() == "Late,game1" and G.logHas("Game.Thing.Advance: dispatcher in place (already loaded)"), "a hook on a loaded module goes in at once")
Dispatcher.Hook("Late", { module = "Game.Thing", func = "Missing", before = function() rec("Missing") end })
check(G.logHas("info dispatcher: Game.Thing.Missing is a nil, not a function (already loaded); hooks wait for it"), "a missing function is logged")
-- S24 10.8 j: only an info line while it may still appear; an error once it is still missing 60 frames on
check(not G.logHas("error dispatcher: Game.Thing.Missing"), "no error at once")
Thing.Missing = function() rec("missing-orig") end
require("Game.Thing")
Thing:Missing()
check(calls() == "Missing,missing-orig" and G.logHas("Game.Thing.Missing: dispatcher in place; the function appeared"), "a function that appears later is hooked")
G.advance(70)
check(not G.logHas("Game.Thing.Missing is still not a function"), "it appeared: no error later either")
Dispatcher.Hook("Late", { module = "Game.Thing", func = "NeverThere", before = function() end })
G.advance(59)
check(not G.logHas("Game.Thing.NeverThere is still not a function"), "no error before 60 frames")
G.advance(2)
check(G.logHas("error dispatcher: Game.Thing.NeverThere is still not a function 60 frames on (already loaded); hooks wait for it"),
	"still missing 60 frames on: an error")
-- absent, then it appears and wrapOnly declines it: the dispatcher replaces the record, and the wait asks the
-- module's table, so no false error (Kitten, Old Man, Lilith on #58)
Dispatcher.Hook("Late", { module = "Game.Thing", func = "Declined", before = function() end,
	wrapOnly = function() return false end, wrapOnlyWhy = "test: never wrapped" })
Thing.Declined = function() end
require("Game.Thing")
check(G.logHas("Game.Thing.Declined: not wrapped (require): test: never wrapped"), "it appeared and was declined")
G.advance(70)
check(not G.logHas("Game.Thing.Declined is still not a function"), "declined, not missing: no error 60 frames on")
bOk, e = pcall(require, "Game.NotThere")
check(not bOk and string.find(tostring(e), "Game.NotThere", 1, true), "require of a missing module still raises its own error")
check(tryrequire("Game.NotThere") == nil, "tryrequire of a missing module still returns nil")

-----------------------------------------------------------------------
-- 4. Keeping the dispatcher in place (2.57, 4.10)
-----------------------------------------------------------------------
-- a) the module is loaded again into a new table
Dispatcher = freshGame()
local Thing1 = require("Game.Thing")
Dispatcher.Hook("Keep", { module = "Game.Thing", func = "Advance", before = function() rec("Keep") end })
package.loaded["game.thing"] = nil
package.loaded["Game.Thing"] = nil
local Thing2 = require("Game.Thing")
check(Thing2 ~= Thing1, "the module came back as a new table")
Thing2:Advance(1)
check(calls() == "Keep,game2", "the new table has a dispatcher")
check(G.logHas("Game.Thing.Advance: dispatcher on the module's new table (table #2, require)"), "the new table is logged")
Thing1:Advance(1)
check(calls() == "Keep,game1", "the old table keeps its own dispatcher and original")

-- a new table that appears in package.loaded without a require of it: the next require of anything sweeps
local Thing3 = buildThing()
package.loaded["game.thing"] = Thing3
require("BEAST.Log")
Thing3:Advance(1)
check(calls() == "Keep,game3", "the sweep after any require finds a replaced table")

-- b) the original put back on the same table
Dispatcher = freshGame()
Thing = require("Game.Thing")
local fnOriginal = Thing.Advance
Dispatcher.Hook("Keep", { module = "Game.Thing", func = "Advance", before = function() rec("Keep") end })
local fnDispatcher = Thing.Advance
check(fnDispatcher ~= fnOriginal, "dispatcher in place")
Thing.Advance = fnOriginal
require("Game.Thing")
check(Thing.Advance ~= fnOriginal, "the dispatcher is put back when the original is back")
Thing:Advance(1)
check(calls() == "Keep,game1" and G.logHas("dispatcher put back; the original was back"), "and it runs the hooks")

-- c) the module's file runs again into the same table
Dispatcher = freshGame()
Thing = require("Game.Thing")
Dispatcher.Hook("Keep", { module = "Game.Thing", func = "Advance", before = function() rec("Keep") end })
buildThing(Thing)
require("Game.Thing")
Thing:Advance(1)
check(calls() == "Keep,game2", "re-wrapped over the file's new function")
check(G.logHas("dispatcher put back; the module's file ran again into the same table"), "the re-run is logged")

-- d) another mod wraps over BEAST's dispatcher: left alone, never wrapped again
Dispatcher = freshGame()
Thing = require("Game.Thing")
Dispatcher.Hook("Keep", { module = "Game.Thing", func = "Advance", before = function() rec("Keep") end })
local fnBeast = Thing.Advance
Thing.Advance = function(...)
	rec("Foreign")
	return fnBeast(...)
end
local fnForeign = Thing.Advance
require("Game.Thing")
require("Game.Thing")
tryrequire("Game.Thing")
check(Thing.Advance == fnForeign, "the foreign wrapper is not wrapped over")
Thing:Advance(1)
check(calls() == "Foreign,Keep,game1", "the chain still runs BEAST's hooks under the foreign wrapper")
local _, nLeft = string.gsub(G.logText(), "was wrapped over by another mod", "")
check(nLeft == 1, "logged once, not on every require: " .. nLeft)

-----------------------------------------------------------------------
-- 5. Refused hooks; files run again
-----------------------------------------------------------------------
Dispatcher = freshGame()
check(Dispatcher.Hook("X", { module = "Game.Thing", func = "Advance" }) == false, "a hook with no before or after is refused")
check(Dispatcher.Hook("X", { module = "Game.Thing", before = function() end }) == false, "a hook with no func is refused")
check(Dispatcher.Hook("X", { module = "Game.Thing", func = "Advance", before = "no" }) == false, "a non-function before is refused")
check(Dispatcher.Hook(nil, { module = "Game.Thing", func = "Advance", before = function() end }) == false, "a hook with no mod name is refused")
check(G.logHas("hook refused from X"), "refusals are logged")

Dispatcher.Hook("Keep", { module = "Game.Thing", func = "Advance", before = function() rec("Keep") end })
Thing = require("Game.Thing")
local fnRequireNow = require
G.rerun("BEAST.Dispatcher")
G.rerun("Database.BEASTLuaDatabase")
Dispatcher = require("BEAST.Dispatcher")
check(require == fnRequireNow, "require is not wrapped twice when the files run again")
require("Game.Thing")
Thing:Advance(1)
check(calls() == "Keep,game1", "hooks kept, one dispatcher, after the files ran again")

G.done("test_dispatcher")
