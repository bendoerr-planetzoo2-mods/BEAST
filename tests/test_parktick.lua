-- Test ParkTick: its tick runs only in an open park.
--
-- Usage: lua5.3 tests/test_parktick.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/ParkTick/Main/"
local check = G.check

local function lines(sPlain)
	local n = 0
	for _, e in ipairs((require("BEAST.Log").ReadAll())) do
		if e.sSource == "ParkTick" and string.find(e.sText, sPlain, 1, true) then
			n = n + 1
		end
	end
	return n
end

G.reset()
ParkTickState = nil
G.start({ "BEAST", "ParkTick" })
local S = ParkTickState

-- On the main menu the tick doesn't run
G.sWorld = "startscreenglobe"
G.startScreen(true)
G.advance(10)
check(S.nCalls == 0, "no park tick on the main menu")
check(lines("hub-open (startscreenglobe): park tick calls so far 0") == 1, "hub-open is logged with the count")

-- In a park it runs every frame
G.GameScript.TransitionToNewWorld(G.GameScript, "startscreenglobe", "franchise")
G.startScreen(false)
G.advance(700)
check(S.nCalls == 700, "in the park it runs once a frame (" .. S.nCalls .. ")")
check(lines("park tick calls: 600 (park)") == 1, "the count is logged at 600 calls")
check(lines("park-open (franchise)") == 1, "park-open is logged")

-- In Trading & Storage it stops, though the park is still loaded
G.startScreen(true)
G.sWorld = "startscreenglobe"
G.advance(30)
check(S.nCalls == 700, "no park tick in Trading & Storage")
check(lines("hub-open (startscreenglobe, park kept): park tick calls so far 700") == 1, "the log says the park is still loaded")

-- Back in the park
G.sWorld = "franchise"
G.startScreen(false)
G.advance(5)
check(S.nCalls == 705, "back in the park it runs again")

-- After Exit to Main Menu it stops, though the park is still loaded
G.startScreen(true)
G.sWorld = "startscreenglobe"
G.advance(30)
check(S.nCalls == 705, "no park tick after Exit to Main Menu, though the park is still loaded")

-- The quit
G.quit()
check(lines("quitting") >= 1, "the world closes at the quit are logged")
check(S.nCalls == 705, "no park tick at the quit")

G.done("test_parktick")
