-----------------------------------------------------------------------
--  Offline test of BEAST Debug's Lua (packs/BEASTDebug; phase 1 plan
--  step 9; spec 4.8): it registers through BEAST, answers the page with
--  the log since a number, the full pack list (2.13) and each mod's
--  status, and copies everything to the clipboard.
--  Run:  lua.exe tests\test_debug.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "packs/BEASTDebug/Main/"
local check = G.check

G.reset()
local hKeeper = nil
-- AlphaMod also hooks a game function (phase 2 step 1): BEAST Debug shows the hook and its calls
package.preload["Game.Thing"] = function() return { Advance = function() end } end
G.addPack("AlphaMod", { AddContentToCall = function(t)
	table.insert(t, {
		AddBEASTMod = function(fnAdd)
			fnAdd({ name = "AlphaMod", version = "0.2.0", needsBEAST = "0.1", hub = { scripts = { "js/mods/alpha/a.js" } },
				tick = { fn = function() end } })
			fnAdd({ name = "FutureMod", version = "1.0", needsBEAST = "0.9" })
		end,
		AddBEASTHooks = function(fnAdd)
			fnAdd({ module = "Game.Thing", func = "Advance", before = function() end })
		end,
	})
	-- a mod with a store slot (phase 2 step 4), in an entry of its own
	table.insert(t, {
		AddBEASTMod = function(fnAdd)
			hKeeper = fnAdd({ name = "Keeper", version = "0.1.0", needsBEAST = "0.1", store = { budget = 100 } })
		end,
	})
end })
G.start({ "AlphaMod", "BEAST", "BEASTDebug", "Content0" })
local Core = require("BEAST.Core")
local tRec = Core.Mod("BEASTDebug")
check(tRec ~= nil and tRec.sStatus == "ready" and tRec.sVersion == "0.2.2", "BEAST Debug registered through BEAST")
check(tRec.tHub ~= nil and tRec.tHub.tScripts[1] == "js/mods/beastdebug/panel.js" and tRec.tPark == nil, "its panel on the hub page only (2.74)")

package.preload["UI.Controllers.FrontEndUI"] = function() return G.subclass(require("UI2.ViewWrapper")) end
local oHub = require("UI.Controllers.FrontEndUI"):new()
oHub:Init({ sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html" })
oHub:_Ready()
check(oHub.tListeners.BEASTDebug_Get ~= nil and oHub.tListeners.BEASTDebug_Copy ~= nil, "its page events registered in onPage")

local function lastLog()
	local t = nil
	for _, e in ipairs(oHub.tSent) do
		if e[1] == "BEAST_Log" then
			t = e[2]
		end
	end
	return t
end

local Log = require("BEAST.Log")
oHub.tListeners.BEASTDebug_Get[1]("0")
local t = lastLog()
check(t ~= nil and t.beast == "0.1.0" and t.debug == "0.2.2", "an answer with both versions")
check(t.seq == Log.Count() and #t.entries == Log.Count() and t.entries[1].n == 1, "every log line since 0: " .. tostring(t and #t.entries))
check(type(t.entries[1].text) == "string" and t.entries[1].level ~= nil and t.entries[1].t ~= nil, "entries carry number, time, level, source, text")
check(#t.packs == 4 and t.packs[1] == "AlphaMod" and t.packs[4] == "Content0", "the full pack list (2.13), the game's own included")
local tMods = {}
for _, m in ipairs(t.mods) do
	tMods[m.name] = m
end
check(tMods.AlphaMod and tMods.AlphaMod.status == "ready" and tMods.BEASTDebug and tMods.BEASTDebug.status == "ready", "ready mods listed")
check(tMods.FutureMod and tMods.FutureMod.status == "skipped" and string.find(tMods.FutureMod.why, "needs BEAST 0.9.0", 1, true), "skipped mods listed with why")
check(type(t.guard) == "string" and string.find(t.guard, "park guard: ", 1, true) == 1, "the park guard's state (phase 4 plan 3.12): " .. tostring(t.guard))
check(t.fetch == "park fetch: idle; mods asking 0; 0 fetches, 0 by a change, 0 dropped", "the park fetch's state, before any ask: " .. tostring(t.fetch))

local nSeq = t.seq
oHub.tListeners.BEASTDebug_Get[1](tostring(nSeq))
check(#lastLog().entries == 0, "nothing new after the last number")
Log.Append("warn", "test", "one new line")
oHub.tListeners.BEASTDebug_Get[1](tostring(nSeq))
t = lastLog()
check(#t.entries == 1 and t.entries[1].text == "one new line" and t.entries[1].level == "warn", "only the new line")
for i = 1, 300 do
	Log.Append("info", "test", "line " .. i)
end
oHub.tListeners.BEASTDebug_Get[1]("0")
t = lastLog()
check(#t.entries == 200 and t.entries[200].text == "line 300", "at most 200 lines an answer, the newest kept")

require("Game.Thing").Advance()
require("Game.Thing").Advance()
local sClipboard = nil
api.input = { CopyToClipboard = function(s) sClipboard = s end }
oHub.tListeners.BEASTDebug_Copy[1]("copy")
local sResult = nil
for _, e in ipairs(oHub.tSent) do
	if e[1] == "BEASTDebug_CopyResult" then
		sResult = e[2]
	end
end
check(type(sClipboard) == "string" and string.find(sClipboard, "^BEAST 0.1.0, BEAST Debug 0.2.2: copied at ") ~= nil, "the copy's first line")
check(string.find(sClipboard, "\nPacks (4): AlphaMod, BEAST, BEASTDebug, Content0\n", 1, true) ~= nil, "the pack list copied")
check(string.find(sClipboard, "\nMod FutureMod : skipped (needs BEAST 0.9.0", 1, true) ~= nil, "mods and why copied")
check(string.find(sClipboard, "\nMod AlphaMod 0.2.0: ready; hooks: Game.Thing.Advance before: 2 calls; tick: any, budget 0.25 ms: ", 1, true) ~= nil,
	"each mod's hooks copied with their forms and call counts, and its tick")
local nKept = #(Log.ReadAll())
local _, nTabbed = string.gsub(sClipboard, "\n%d+\t", "")
check(string.find(sClipboard, "\tinfo\ttest\tline 300", 1, true) ~= nil and string.find(sClipboard, "\nLog: " .. nKept .. " entries", 1, true) ~= nil
	and nTabbed == nKept and nKept > 200, "the whole log copied (" .. nTabbed .. " lines), not only the last 200")
check(sResult ~= nil and string.find(sResult, "^copied %d+ lines") ~= nil, "the page hears the result: " .. tostring(sResult))

-- no game clock: the copy still works, its time shown as "?"
G.bNoClock = true
sClipboard = nil
oHub.tListeners.BEASTDebug_Copy[1]("copy")
check(type(sClipboard) == "string" and string.find(sClipboard, "^BEAST 0.1.0, BEAST Debug 0.2.2: copied at %? s") ~= nil,
	"the copy works without a clock: " .. tostring(sClipboard and string.sub(sClipboard, 1, 60)))
G.bNoClock = false

-- the store (phase 2 step 4): each slot in the Mods view and in Copy; Copy BEAST data
check(oHub.tListeners.BEASTDebug_CopyData ~= nil, "Copy BEAST data's page event registered")
sClipboard = nil
oHub.tListeners.BEASTDebug_CopyData[1]("data")
check(sClipboard == "BEAST data: the profile isn't loaded", "before the profile loads, Copy BEAST data says so: " .. tostring(sClipboard))
G.loadPlayer({ BEAST = { Gone = "an old mod's" } })
check(hKeeper.store.Set({ kept = true }) == true, "the mod's store takes a Set")
oHub.tListeners.BEASTDebug_Get[1]("0")
for _, m in ipairs(lastLog().mods) do
	tMods[m.name] = m
end
check(tMods.Keeper.store == "v1, 13 of 100 characters; at load: empty; not saved yet; 1 sets" and tMods.AlphaMod.store == "",
	"the Mods view shows each slot's size, budget and state: " .. tostring(tMods.Keeper.store))
oHub.tListeners.BEASTDebug_Copy[1]("copy")
check(string.find(sClipboard, "\nMod Keeper 0.1.0: ready; store: v1, 13 of 100 characters", 1, true) ~= nil,
	"and Copy carries it: " .. tostring(string.match(sClipboard, "Mod Keeper[^\n]*")))
oHub.tListeners.BEASTDebug_CopyData[1]("data")
local sDataResult = nil
for _, e in ipairs(oHub.tSent) do
	if e[1] == "BEASTDebug_CopyDataResult" then
		sDataResult = e[2]
	end
end
check(sClipboard == "BEAST data: 2 keys under tData.BEAST, 12 characters in all (X11 proved 1048576)\nBEAST's last save before this load: none recorded\nSlot Gone: bad record: the slot is a string, not BEAST's record\nSlot Keeper: v1, 13 characters, not saved yet\n{\"kept\"=true}",
	"Copy BEAST data: every key under tData.BEAST, a change not saved yet as it is in memory: " .. tostring(sClipboard))
check(sDataResult == "copied BEAST data (" .. #sClipboard .. " characters)", "the page hears the result: " .. tostring(sDataResult))
G.savePlayer()
oHub.tListeners.BEASTDebug_CopyData[1]("data")
check(string.find(sClipboard, "\nSlot Keeper: v1, 13 characters, checksum ok\n{\"kept\"=true}", 1, true) ~= nil, "after the save, the stored record, checked")

-- the profiler (phase 2 step 8): on, the report, off, reset; Copy carries it
local function lastProfile()
	local t = nil
	for _, e in ipairs(oHub.tSent) do
		if e[1] == "BEAST_Profile" then
			t = e[2]
		end
	end
	return t
end
check(oHub.tListeners.BEASTDebug_Profile ~= nil, "the profiler's page event registered")
oHub.tListeners.BEASTDebug_Profile[1]("get")
check(lastProfile() ~= nil and lastProfile().on == false and #lastProfile().rows == 0, "off by default: an empty report")
oHub.tListeners.BEASTDebug_Profile[1]("on")
G.advance(2)
require("Game.Thing").Advance()
oHub.tListeners.BEASTDebug_Profile[1]("get")
local tP = lastProfile()
local bHook = false
for _, r in ipairs(tP.rows) do
	if r.mod == "AlphaMod" and r.what == "Game.Thing.Advance before" and r.calls == 1 then
		bHook = true
	end
end
check(tP.on == true and tP.frames == 2 and bHook, "on: the report has the mod's hook, per game frame over 2 frames")
oHub.tListeners.BEASTDebug_Copy[1]("copy")
check(string.find(sClipboard, "\nProfile: profiler on: 2 game frames; mods ", 1, true) ~= nil
	and string.find(sClipboard, "\nProfile: AlphaMod Game.Thing.Advance before: ", 1, true) ~= nil, "Copy carries the profiler's report")
oHub.tListeners.BEASTDebug_Profile[1]("off")
check(lastProfile().on == false and #lastProfile().rows > 0, "off: the report stays")
oHub.tListeners.BEASTDebug_Profile[1]("reset")
check(#lastProfile().rows == 0, "reset: empty")

-- the park guard's line in the copy (phase 4 plan 3.12)
local sCopy = nil
local fnCopy = api.input.CopyToClipboard
api.input.CopyToClipboard = function(sText) sCopy = sText end
oHub.tListeners.BEASTDebug_Copy[1]("copy")
api.input.CopyToClipboard = fnCopy
check(type(sCopy) == "string" and string.find(sCopy, "\nPark guard: ", 1, true) ~= nil, "the copy has the park guard's line")
check(string.find(sCopy, "\nPark fetch: idle; mods asking 0; 0 fetches, 0 by a change, 0 dropped\n", 1, true) ~= nil,
	"and the park fetch's (5d E5): " .. tostring(string.match(sCopy, "\nPark fetch[^\n]*")))

G.done("test_debug")
