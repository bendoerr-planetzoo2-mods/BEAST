-- Test BEAST.World: the world events mods get. The park stays loaded behind Trading & Storage.
--
-- Usage: lua5.3 tests/test_world.lua

local G = dofile("tests/standins.lua")
local check = G.check

local tGot = {}
local tSeenAt = {}
local function events()
	local s = table.concat(tGot, ",")
	tGot = {}
	return s
end

local function watcher(sName)
	return function(sEvent, tInfo)
		tGot[#tGot + 1] = sEvent .. (tInfo.parkKept and "(kept)" or "")
		tSeenAt[#tSeenAt + 1] = sEvent .. "@" .. tostring(api.world.GetActive())
	end
end

local function game(tMods)
	G.reset()
	tGot, tSeenAt = {}, {}
	G.addPack("WorldMods", G.modPack(function(fnAdd)
		for _, m in ipairs(tMods) do
			fnAdd(m)
		end
	end))
	G.sWorld, G.bNoWorldScript = "introsequence", true
	G.start({ "BEAST", "WorldMods" })
	return require("BEAST.World")
end

local function mod(sName, fnOnWorld, sNeeds)
	return { name = sName, version = "0.1.0", needsBEAST = sNeeds or "0.1", onWorld = fnOnWorld }
end

-- A full world change
local function transition(sOld, sNew, nLoading)
	G.GameScript:TransitionToNewWorld(sOld, sNew)
	if (nLoading or 0) > 0 then
		G.sWorld, G.bNoWorldScript = "loadingscreen", true
		G.advance(nLoading)
	end
	G.sWorld, G.bNoWorldScript = sNew, false
	G.advance(1)
end

-- From the intro to the quit, each event comes once and in order
local World = game({ mod("Watcher", watcher("Watcher")) })
G.advance(5)
check(events() == "", "the intro sends no events")
transition("introsequence", "startscreenglobe")
check(events() == "hub-open", "the main menu opens the hub")
G.advance(10)
check(events() == "", "an event isn't repeated while the world stays")
transition("startscreenglobe", "franchise", 3)
check(events() == "hub-close,park-open", "going to a park closes the hub, then opens the park")
G.sWorld = "startscreenglobe"
G.advance(2)
check(events() == "hub-open(kept)", "Trading & Storage opens the hub, and the park stays open")
G.sWorld = "franchise"
G.advance(2)
check(events() == "hub-close", "going back closes the hub, and doesn't open the park again")
transition("franchise", "startscreenglobe", 2)
check(events() == "park-close,hub-open", "going to the menu closes the park, then opens the hub")
G.quit()
check(events() == "hub-close,shutdown", "the quit closes the open world, then sends shutdown")
G.advance(2)
check(events() == "", "nothing comes after shutdown")

check(table.concat(tSeenAt, ",") == "hub-open@startscreenglobe,hub-close@startscreenglobe,park-open@franchise,"
	.. "hub-open@startscreenglobe,hub-close@franchise,park-close@franchise,hub-open@startscreenglobe,hub-close@startscreenglobe,shutdown@startscreenglobe",
	"a close handler runs while its world is active, except when going back to the park: " .. table.concat(tSeenAt, ","))
check(G.logHas("world event park-open (franchise)") and G.logHas("world change startscreenglobe -> franchise"),
	"events and world changes are logged by name")
check(G.logHas("world loadingscreen (ticks see \"loading\")"), "the loading screen is logged by name")

-- Going to the menu closes the park behind Trading & Storage
game({ mod("Watcher", watcher("Watcher")) })
transition("introsequence", "startscreenglobe")
transition("startscreenglobe", "franchise", 1)
G.sWorld = "startscreenglobe"
G.advance(1)
events()
transition("startscreenglobe", "startscreenglobe", 1)
check(events() == "park-close", "going to the menu from Trading & Storage closes the park, and the hub stays open")

game({ mod("Watcher", watcher("Watcher")) })
transition("introsequence", "startscreenglobe")
transition("startscreenglobe", "franchise", 1)
events()
G.quit()
check(events() == "park-close,shutdown", "a quit from a park closes the park, then sends shutdown")

-- A quit from Trading & Storage closes the hub, then the park
game({ mod("Watcher", watcher("Watcher")) })
transition("introsequence", "startscreenglobe")
transition("startscreenglobe", "franchise", 1)
G.sWorld = "startscreenglobe"
G.advance(1)
events()
G.quit()
check(events() == "hub-close,park-close,shutdown", "a quit from Trading & Storage closes the hub, then the park, then sends shutdown")

-- A park reloaded under the same name closes, then opens again
game({ mod("Watcher", watcher("Watcher")) })
transition("introsequence", "startscreenglobe")
transition("startscreenglobe", "franchise", 1)
events()
transition("franchise", "franchise", 2)
check(events() == "park-close,park-open", "a park reloaded under the same name closes, then opens again")

-- The old park is still active during the change
G.GameScript:TransitionToNewWorld("franchise", "startscreenglobe")
G.sWorld, G.bNoWorldScript, G.bInWorldSwitch = "franchise", false, true
G.advance(3)
check(events() == "park-close", "the closing park isn't opened again during the change")
G.sWorld, G.bInWorldSwitch = "startscreenglobe", false
G.advance(1)
check(events() == "hub-open", "after the change the new world opens")

transition("startscreenglobe", "franchise", 1)
events()
G.sWorld = "StartScreenGlobe"
G.advance(1)
check(G.logHas("world StartScreenGlobe (ticks see \"hub\")") and events() == "hub-open(kept)",
	"the log keeps the game's spelling, and the world is still the hub")

require("BEAST.World").State().tSent = nil
G.GameScript:TransitionToNewWorld("startscreenglobe", "franchise")
check(G.logHas("world closes failed before a world change (logged once)"), "a close that fails is logged")

-- A BEAST module that won't load isn't tried again every frame
G.reset()
tGot, tSeenAt = {}, {}
G.addPack("WorldMods", G.modPack(function(fnAdd) fnAdd(mod("Watcher", watcher("Watcher"))) end))
package.preload["BEAST.FailSafe"] = function() error("a broken install") end
G.start({ "BEAST", "WorldMods" })
G.advance(1)
local fnRequire0 = require
local nRequires0 = 0
require = function(...)
	nRequires0 = nRequires0 + 1
	return fnRequire0(...)
end
G.advance(10)
require = fnRequire0
check(nRequires0 == 0, "a module that failed to load isn't asked for every frame: " .. nRequires0)
check(events() == "hub-open", "world events still work")

-- One mod's failing handler doesn't stop the others
local nThrows = 0
game({
	mod("Thrower", function() nThrows = nThrows + 1; error("world boom") end),
	mod("Watcher", watcher("Watcher")),
})
transition("introsequence", "startscreenglobe")
transition("startscreenglobe", "franchise", 1)
transition("franchise", "startscreenglobe", 1)
check(nThrows == 3 and G.logHas("onWorld switched off for this run after 3 errors"), "a handler that throws is switched off after 3 errors: " .. nThrows)
check(events() == "hub-open,hub-close,park-open,park-close,hub-open", "the other mod gets every event")

game({ mod("Watcher", watcher("Watcher")) })
transition("introsequence", "startscreenglobe")
events()
require("BEAST.FailSafe").Stage("e", "test")
transition("startscreenglobe", "franchise", 1)
check(events() == "", "no mod gets events while mods are off")
check(G.logHas("world event park-open (franchise)"), "BEAST still follows the worlds")

game({ mod("Bad", "not a function"), mod("Watcher", watcher("Watcher")) })
check(G.logHas("skipped mod Bad: onWorld is a string, not a function"), "a mod with a bad onWorld is skipped")

local tWhere = {}
game({ { name = "Ticker", version = "0.1.0", needsBEAST = "0.1", tick = { fn = function(_, s) tWhere[#tWhere + 1] = s end } } })
G.advance(1)
transition("introsequence", "startscreenglobe")
transition("startscreenglobe", "franchise", 1)
check(table.concat(tWhere, ",") == "intro,hub,loading,park", "ticks are told the right place: " .. table.concat(tWhere, ","))
local nRequires = 0
local fnRequire = require
require = function(...)
	nRequires = nRequires + 1
	return fnRequire(...)
end
G.advance(10)
require = fnRequire
check(nRequires == 0, "world events and ticks call require " .. nRequires .. " times in ten frames")

-- A place's ticks stop when it closes
local tOrder = {}
game({
	{ name = "ParkTicker", version = "0.1.0", needsBEAST = "0.1",
		tick = { fn = function(_, s) tOrder[#tOrder + 1] = "tick:" .. s end, where = "park" },
		onWorld = function(sEvent) tOrder[#tOrder + 1] = "ev:" .. sEvent end },
	{ name = "AnyTicker", version = "0.1.0", needsBEAST = "0.1",
		tick = { fn = function(_, s) tOrder[#tOrder + 1] = "any:" .. s end, where = "any" } },
})
transition("introsequence", "startscreenglobe")
transition("startscreenglobe", "franchise", 1)
tOrder = {}
G.advance(1)
table.sort(tOrder)
check(table.concat(tOrder, ",") == "any:park,tick:park", "in an open park both ticks run: " .. table.concat(tOrder, ","))
-- The closing park is still the active world
tOrder = {}
G.GameScript:TransitionToNewWorld("franchise", "startscreenglobe")
G.sWorld, G.bNoWorldScript, G.bInWorldSwitch = "franchise", false, true
G.advance(3)
check(table.concat(tOrder, ",") == "ev:park-close,any:park,any:park,any:park",
	"after the park closes its tick stops, and an \"any\" tick goes on: " .. table.concat(tOrder, ","))
G.sWorld, G.bInWorldSwitch = "startscreenglobe", false
G.advance(1)
check(G.logHas("world switch over: 3 frames ran during it"), "the frames during the change are counted and logged")
tOrder = {}
G.quit()
G.advance(3)
check(table.concat(tOrder, ",") == "ev:hub-close,ev:shutdown", "after the quit's events no tick runs: " .. table.concat(tOrder, ","))
check(require("BEAST.World").State().nAfterShutdown == 3, "the frames after the shutdown are counted")

-- At a quit, the open worlds close as soon as the world goes to none
local tQuit = {}
local function quitWatcher(sEvent, tInfo)
	tQuit[#tQuit + 1] = sEvent .. (tInfo.parkKept and "(kept)" or "") .. (tInfo.quitting and "(quitting)" or "")
end
local function quitEvents()
	local s = table.concat(tQuit, ",")
	tQuit = {}
	return s
end

-- From the main menu, with a park still loaded
game({ mod("Quitter", quitWatcher) })
transition("introsequence", "startscreenglobe")
transition("startscreenglobe", "franchise", 1)
G.sWorld = "startscreenglobe"
G.advance(1)
check(quitEvents() == "hub-open,hub-close,park-open,hub-open(kept)", "Exit to Main Menu opens the hub, and the park stays loaded")
G.sWorld, G.bNoWorldScript = "", true
G.advance(1)
check(quitEvents() == "hub-close(quitting),park-close(quitting)", "when the world goes to none, the hub closes, then the park")
check(G.logHas("the world went to none: the quit's first sign (2.83); the open worlds close now")
	and G.logHas("world event park-close (franchise, quitting)"), "the log says the game is quitting")
G.advance(5)
check(quitEvents() == "", "the next frames send nothing more")
G.quit()
check(quitEvents() == "shutdown(quitting)" and G.logHas("world event shutdown (none, quitting)"), "OnPrepareToShutdown then sends only shutdown")

-- The same from a park. A nil world counts as none.
game({ mod("Quitter", quitWatcher) })
transition("introsequence", "startscreenglobe")
transition("startscreenglobe", "franchise", 1)
quitEvents()
G.sWorld, G.bNoWorldScript = nil, true
G.advance(1)
check(quitEvents() == "park-close(quitting)", "in a quit from a park, the park closes when the world goes to nil")

-- None during a world change isn't a quit
game({ mod("Quitter", quitWatcher) })
transition("introsequence", "startscreenglobe")
quitEvents()
G.sWorld, G.bNoWorldScript, G.bInWorldSwitch = "", true, true
G.advance(3)
check(quitEvents() == "", "a world of none during a change closes nothing")
G.sWorld, G.bNoWorldScript, G.bInWorldSwitch = "startscreenglobe", false, false
G.advance(1)
quitEvents()

-- Before any world opens, none closes nothing
game({ mod("Quitter", quitWatcher) })
G.sWorld, G.bNoWorldScript = "", true
G.advance(3)
check(quitEvents() == "" and not G.logHas("the world went to none"), "a world of none sends nothing if no world is open")

-- If a world comes back after none, events go on. The game has never done this.
game({ mod("Quitter", quitWatcher) })
transition("introsequence", "startscreenglobe")
quitEvents()
G.sWorld, G.bNoWorldScript = "", true
G.advance(1)
G.sWorld, G.bNoWorldScript = "startscreenglobe", false
G.advance(1)
check(quitEvents() == "hub-close(quitting),hub-open" and G.logHas("a world came back after the world went to none: not a quit after all"),
	"if a world comes back after none, the hub opens again, and that is logged")

-- If the world never goes to none, the worlds close at the shutdown
game({ mod("Quitter", quitWatcher) })
transition("introsequence", "startscreenglobe")
quitEvents()
G.quit()
check(quitEvents() == "hub-close(quitting),shutdown(quitting)", "if the world never goes to none, the hub closes at OnPrepareToShutdown")

G.done("test_world")
