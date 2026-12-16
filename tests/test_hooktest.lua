-- Test HookTest: two packs that hook the same function, tick, follow world events and keep a
-- store slot across a restart.
--
-- Usage: lua5.3 tests/test_hooktest.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/HookTest/HookTestA/Main/"
G.DIRS[#G.DIRS + 1] = "lab/HookTest/HookTestB/Main/"
local check = G.check

local nOriginal = 0
local tSeen = {}

-- Starts in the intro, which has no world script
local function game()
	G.reset()
	HookTestState = nil
	nOriginal, tSeen = 0, {}
	-- Records each hook's count when the original runs
	package.preload["GameHelpers.ModeHelper"] = function()
		return { Advance = function()
			nOriginal = nOriginal + 1
			local A, B = HookTestState.HookTestA, HookTestState.HookTestB
			tSeen[#tSeen + 1] = A.nBefore .. "/" .. B.nAround .. "/" .. A.nAfter
		end }
	end
	G.sWorld, G.bNoWorldScript = "introsequence", true
	G.start({ "BEAST", "HookTestA", "HookTestB" })
end

-- A world change, through a loading screen
local function transition(sOld, sNew)
	G.GameScript:TransitionToNewWorld(sOld, sNew)
	G.sWorld, G.bNoWorldScript = "loadingscreen", true
	G.advance(3)
	G.sWorld, G.bNoWorldScript = sNew, false
	G.advance(2)
end

-- The packs differ only in CONFIG
local function lines(sFile)
	local t = {}
	for s in io.lines(sFile) do
		t[#t + 1] = s
	end
	return t
end
local tA = lines("lab/HookTest/HookTestA/Main/database.hooktestaluadatabase.lua")
local tB = lines("lab/HookTest/HookTestB/Main/database.hooktestbluadatabase.lua")
local tDiffer = {}
for i = 1, math.max(#tA, #tB) do
	if tA[i] ~= tB[i] then
		tDiffer[#tDiffer + 1] = i
	end
end
check(#tA == #tB and #tDiffer == 1 and string.find(tA[tDiffer[1]], "^local CONFIG = ") ~= nil,
	"HookTestA and HookTestB differ only in CONFIG: lines " .. table.concat(tDiffer, ", "))

-- Both packs' hooks run, and the original runs once a call
game()
local Core = require("BEAST.Core")
for _, sName in ipairs({ "HookTestA", "HookTestB" }) do
	local tRec = Core.Mod(sName)
	check(tRec ~= nil and tRec.sStatus == "ready" and tRec.tTick ~= nil and tRec.tOnWorld ~= nil and tRec.tStore ~= nil,
		sName .. " registered with a tick, onWorld and a store")
	check(G.logHas(sName .. ": registered 0.2.0: handle with a store, hook form "), sName .. " logged its handle")
end
check(G.logHas("HookTestB: yield across pcall: yes (first resume true, yielded inside pcall; second true, true, resumed with x); Lua 5.3, math.type present"),
	"B's Setup: a yield crosses pcall (offline Lua 5.3.6), logged with _VERSION")
check(not G.logHas("HookTestA: yield across pcall"), "only B runs the yield check")

local ModeHelper = require("GameHelpers.ModeHelper")
for _ = 1, 5 do
	ModeHelper.Advance({})
end
local A, B = HookTestState.HookTestA, HookTestState.HookTestB
check(nOriginal == 5 and A.nBefore == 5 and A.nAfter == 5 and B.nAround == 5, "two packs share Advance: the original once a call, each hook every call")
check(tSeen[1] == "1/1/0" and tSeen[5] == "5/5/4", "the order: A's before, B's around, the original, A's after: " .. tostring(tSeen[1]))
local Dispatcher = require("BEAST.Dispatcher")
local tForms = {}
for _, t in ipairs(Dispatcher.Status()) do
	if t.sName == "GameHelpers.ModeHelper.Advance" then
		for _, h in ipairs(t.tHooks) do
			tForms[#tForms + 1] = h.sMod .. " " .. h.sForms .. " " .. h.nCalls
		end
	end
end
table.sort(tForms)
check(table.concat(tForms, "; ") == "HookTestA before+after 10; HookTestB around 5",
	"BEAST Debug's hook list: each pack's forms and calls (before and after count as two): " .. table.concat(tForms, "; "))

-- On the first run the slots start empty, and world events log the counts
G.loadPlayer({})
check(G.logHas("HookTestA: store: empty (the first run with this slot)") and G.logHas("HookTestB: store: empty"), "the first run: empty slots, logged")
-- The write B's hub page makes
local hB = require("BEAST.Core").Mod("HookTestB").tHandle
local tPage = hB.store.Get()
tPage.pageWrites = 1
check(hB.store.Set(tPage) == true, "a page-style write to B's slot is taken")
G.advance(5)
transition("introsequence", "startscreenglobe")
-- World events come before ticks in a frame, so the hub count is still 0
check(G.logHas("HookTestA: world hub-open (startscreenglobe): Advance hook before 5, after 5; ticks 8 (intro 5, hub 0, loading 3, park 0), nDelta 0.1 s"),
	"hub-open logged with the hook, tick and place counts")
check(A.tPlaces.intro == 5 and A.tPlaces.loading == 3 and B.tPlaces.intro == 5, "ticks in the intro and on the loading screen (where any)")
transition("startscreenglobe", "franchise")
for _ = 1, 3 do
	ModeHelper.Advance({})
end
check(G.logHas("HookTestB: world park-open (franchise): Advance hook around 5;"), "B logs its around count at park-open")
G.sWorld = "startscreenglobe"
G.advance(1)
check(G.logHas("HookTestA: world hub-open (startscreenglobe, park kept)"), "Trading & Storage from the park: hub-open with the park kept")
G.sWorld = "franchise"
G.advance(1)
local nRequests = G.nSaveRequests
transition("franchise", "startscreenglobe")
check(G.nSaveRequests > nRequests, "the park's close: HookTest stores it, and BEAST asks for a save at that close")
local tA1 = Core.Mod("HookTestA").tHandle.store.Get()
check(tA1.last == "park-close franchise (run 1)" and tA1.closes == 3 and tA1.runs == 1,
	"the slot holds the last close, with its run (Kitten on #26): " .. tostring(tA1.last) .. ", close " .. tostring(tA1.closes))
G.quit()
local tA2 = Core.Mod("HookTestA").tHandle.store.Get()
check(tA2.last == "hub-close startscreenglobe (run 1)" and tA2.closes == 4, "the quit's close is stored too: " .. tostring(tA2.last))
check(A.tPlaces.park > 0 and B.tPlaces.hub > 0 and A.nTicks == B.nTicks, "both ticked in every place, the same number of times")
local tDisk = G.savePlayer()
check(type(tDisk.BEAST.HookTestA) == "table" and type(tDisk.BEAST.HookTestB) == "table", "the save carries both slots")

-- B copies a trace of the quit to the clipboard
local sClipboard = nil
api.input = { CopyToClipboard = function(s) sClipboard = s end }
G.Main.CallOnContent("Shutdown")
check(type(sClipboard) == "string" and string.find(sClipboard, "^HookTestB quit trace at %d+%.%d+ s\nstore: loaded true, loads 1, SavePlayer calls 1, save requests %d+, slots waiting 0\n") ~= nil,
	"B's Shutdown hook copies the quit trace: the store's counters first: " .. tostring(sClipboard and string.sub(sClipboard, 1, 120)))
check(string.find(sClipboard, "\nworld: last events ", 1, true) ~= nil
	and string.find(sClipboard, ", hub-close, shutdown; frames after shutdown 0; last world startscreenglobe\n", 1, true) ~= nil,
	"then the quit's world events and the frames since (Old Man on #27): " .. tostring(string.match(sClipboard, "\nworld: [^\n]*")))
check(string.find(sClipboard, "\tinfo\tBEAST\tworld event shutdown (startscreenglobe, quitting)", 1, true) ~= nil
	and string.find(sClipboard, "\tinfo\tHookTestB\tquit trace taken", 1, true) ~= nil, "then BEAST's whole log, the quit's events included")

local tB = require("BEAST.Core").Mod("HookTestB")
check(tB.sOverlay == "HookTestB/UI/HookTestBUI" and tB.tHub ~= nil and tB.tHub.tScripts[1] == "js/mods/hooktestb/hub.js"
	and require("BEAST.Core").Mod("HookTestA").tHub == nil, "B has a hub page script and its overlay; A has neither")

-- After a restart both slots read back exactly
game()
G.loadPlayer(G.deepCopy(tDisk))
check(G.logHas("HookTestA: store round trip ok: fraction 0.07 (float), id 9007199254740993 (integer); run 1; the last world close it stored: hub-close startscreenglobe (run 1) (close 4)"),
	"after a restart: 0.07 a float, the 64-bit id exact, and the quit's close with its run")
check(G.logHas("HookTestB: store round trip ok: fraction 0.07 (float), id 9007199254740993 (integer); run 1; the last world close it stored: hub-close startscreenglobe (run 1) (close 4); page writes 1"),
	"B's slot too, with the hub page's write: Lua's later writes kept the page's field")
local tRun2 = require("BEAST.Core").Mod("HookTestA").tHandle.store.Get()
check(tRun2.runs == 2 and tRun2.closes == 0, "the new run counts on from the stored one: run " .. tostring(tRun2.runs) .. ", closes " .. tostring(tRun2.closes))

-- The stored run number shows which run's quit was saved
G.advance(1)
transition("introsequence", "startscreenglobe")
G.quit()
local tDisk2 = G.savePlayer()
game()
G.loadPlayer(G.deepCopy(tDisk2))
check(G.logHas("HookTestA: store round trip ok: fraction 0.07 (float), id 9007199254740993 (integer); run 2; the last world close it stored: hub-close startscreenglobe (run 2) (close 1)"),
	"a main-menu quit in run 2: the next start names run 2's close (Kitten on #26)")

-- A wrong ID is reported
local Text = require("BEAST.StoreText")
local sBad = Text.Serialise({ runs = 1, closes = 1, last = "x", fraction = 0.07, id = 9007199254740992 })
local tBadDisk = G.deepCopy(tDisk)
tBadDisk.BEAST.HookTestA = { v = "1", sum = Text.Checksum(sBad), n = tostring(#sBad), N = "1", P1 = sBad }
game()
G.loadPlayer(tBadDisk)
check(G.logHas("HookTestA: store round trip FAILED: fraction 0.07 (float), id 9007199254740992 (integer)"), "a wrong id: FAILED, logged as an error")

-- Ticks and hooks log nothing
game()
G.loadPlayer({})
transition("introsequence", "startscreenglobe")
local nLog = require("BEAST.Log").Count()
G.advance(120)
for _ = 1, 50 do
	ModeHelper.Advance({})
end
check(require("BEAST.Log").Count() == nLog, "no log line from ticks or hooks between world events")

-- HookTestA's tick takes 0.1 ms on purpose, and the profiler must find it
game()
G.loadPlayer({})
transition("introsequence", "startscreenglobe")
local Profile = require("BEAST.Profile")
G.nPerfStep = 0.01      -- every timer read adds 0.01 ms
Profile.On()
G.advance(100)
local tA, tB
for _, r in ipairs(Profile.Report().tRows) do
	if r.sWhat == "tick" and r.sMod == "HookTestA" then tA = r end
	if r.sWhat == "tick" and r.sMod == "HookTestB" then tB = r end
end
check(tA ~= nil and tA.nCalls == 100 and tA.nMs / tA.nCalls >= 0.1 and tA.nMs / tA.nCalls < 0.15,
	"HookTestA's tick: about 0.1 ms a call: " .. (tA and string.format("%d calls, %.3f ms a call", tA.nCalls, tA.nMs / tA.nCalls) or "no row"))
check(tB ~= nil and tB.nCalls == 100 and tB.nMs / tB.nCalls < 0.05,
	"HookTestB's tick: no spin: " .. (tB and string.format("%.3f ms a call", tB.nMs / tB.nCalls) or "no row"))
check(require("BEAST.Core").Mod("HookTestA").sStatus == "ready", "the spin stays inside its 0.25 ms budget: still on")
G.nPerfStep = 0
G.bNoPerfTimer = true
G.advance(3)
check(HookTestState.HookTestA.nTicks > 0, "no timer: the spin is skipped quietly")
G.bNoPerfTimer = false

G.done("test_hooktest")
