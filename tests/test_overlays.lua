-- Test BEAST.Overlays: loading overlays at start-up and unloading them at the quit.
--
-- Usage: lua5.3 tests/test_overlays.lua

local G = dofile("tests/standins.lua")
local check = G.check

local function mod(sName, sOverlay)
	return { name = sName, version = "0.1.0", needsBEAST = "0.1", overlay = sOverlay }
end

local function modsByName()
	local t = {}
	for _, r in ipairs(require("BEAST.Core").Mods()) do
		t[r.sName] = r
	end
	return t
end

local function uiCalls()
	return table.concat(G.tUiCalls, ",")
end

-- BEAST waits for its own overlay and check page, then loads the mods' overlays
G.reset()
G.addPack("AlphaMod", G.modPack(function(fnAdd) fnAdd(mod("AlphaMod", "AlphaMod/UI/AlphaModUI")) end))
G.addPack("ZuluMod", G.modPack(function(fnAdd) fnAdd(mod("ZuluMod")) end))
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
local Overlays = require("BEAST.Overlays")
local O = Overlays.State()
check(Overlays.OwnReady(), "BEAST's overlay is mapped and its check page answers")
check(G.logHas("BEAST's overlay mapped after 2 frames; check page ready after 1"), "the log says how long that took: " .. G.logText():match("BEAST's overlay[^\n]*"))
check(O.oCheck == nil and G.tViews[1].bShut, "the check page is closed after the wait")
check(G.tViews[1].sLoaded == Overlays.CHECK_PAGE, "the check page is BEAST's own")
local tMods = modsByName()
check(tMods.AlphaMod.sStatus == "ready" and G.tOverlays.AlphaModUI.bMapped, "AlphaMod's overlay is loaded and mapped in Setup")
check(tMods.ZuluMod.sStatus == "ready", "a mod without an overlay is ready")
check(G.logHas("1 of 1 mod overlays mapped"), "the log counts the mapped overlays")
check(string.find(uiCalls(), "load BEASTUI", 1, true) == 1, "BEAST's overlay is loaded first")

-- The quit unloads every overlay before the game shuts down
G.tUiCalls = {}
G.quit()
check(uiCalls() == "unmap AlphaModUI,unmap BEASTUI,unload AlphaModUI,unload BEASTUI,game prepares to shut down",
	"mods' overlays go first, then BEAST's, then the game shuts down: " .. uiCalls())
check(not G.tOverlays.AlphaModUI.bMapped and G.tOverlays.BEASTUI.bUnloaded, "nothing is still mapped at the shutdown")
G.tUiCalls = {}
G.quit()
check(uiCalls() == "game prepares to shut down", "a second OnPrepareToShutdown doesn't unmap the overlays again")

-- One mod's broken overlay doesn't stop the others
G.reset()
G.tOverlayRules.ThrowsUI = { bLoadThrows = true }
G.tOverlayRules.NeverUI = { bNeverLoads = true }
G.tOverlayRules.MapFailsUI = { bMapThrows = true }
G.tOverlayRules.SlowUI = { nLoadFrames = 40 }
G.addPack("MixMod", G.modPack(function(fnAdd)
	fnAdd(mod("Throws", "Throws/UI/ThrowsUI"))
	fnAdd(mod("Never", "Never/UI/NeverUI"))
	fnAdd(mod("MapFails", "MapFails/UI/MapFailsUI"))
	fnAdd(mod("Slow", "Slow/UI/SlowUI"))
	fnAdd(mod("NoUI", "NoUI"))
	fnAdd(mod("Squatter", "BEAST/UI/BEASTUI"))
	fnAdd(mod("First", "Shared/UI/SharedUI"))
	fnAdd(mod("Second", "Shared/UI/SharedUI"))
	fnAdd(mod("Fine", "Fine/UI/FineUI"))
	fnAdd(mod("OddName", "Fine/UI/OtherUI"))
	fnAdd(mod("Absent", "Absent/UI/AbsentUI"))
end))
-- Every overlay's pack is loaded except Absent's
G.start({ "BEAST", "MixMod" }, function()
	for _, s in ipairs({ "Throws", "Never", "MapFails", "Slow", "Shared", "Fine" }) do
		G.tPacks[#G.tPacks + 1] = s
	end
end)
Overlays = require("BEAST.Overlays")
tMods = modsByName()
check(Overlays.OwnReady(), "BEAST itself is ready")
check(tMods.Throws.sStatus == "skipped" and G.logHas("skipped mod Throws: its overlay Throws/UI/ThrowsUI failed: LoadOverlay failed"), "a mod is skipped, and that is logged, if LoadOverlay throws for its overlay")
check(tMods.MapFails.sStatus == "skipped" and G.logHas("skipped mod MapFails: its overlay MapFails/UI/MapFailsUI failed: MapResources failed"), "a mod whose overlay can't be mapped is skipped")
check(tMods.NoUI.sStatus == "skipped" and G.logHas("overlay \"NoUI\" is not <Pack>/UI/<Pack>UI"), "a mod with a malformed overlay path is skipped")
check(tMods.OddName.sStatus == "skipped" and G.logHas("overlay \"Fine/UI/OtherUI\" is not <Pack>/UI/<Pack>UI (Fine/UI/FineUI)"), "an overlay not named <Pack>UI is never loaded, and its mod is skipped")
check(tMods.Absent.sStatus == "skipped" and G.logHas("no content pack Absent is loaded") and G.tOverlays.AbsentUI == nil, "an overlay from a pack that isn't loaded is never asked for, and its mod is skipped")
check(tMods.Squatter.sStatus == "skipped" and G.logHas("overlay name BEASTUI is BEAST's"), "a mod can't use BEAST's overlay name")
check(tMods.First.sStatus == "ready" and tMods.Second.sStatus == "skipped" and G.logHas("overlay name SharedUI is already used by First"), "two mods can't share an overlay name, so the second is skipped")
check(tMods.Slow.sStatus == "ready" and tMods.Fine.sStatus == "ready", "slow and good overlays load")
check(tMods.Never.sStatus == "registered", "a mod stays pending while its overlay is still loading")
check(G.logHas("3 of 6 mod overlays mapped after " .. Overlays.MAP_FRAMES .. " frames; still loading: NeverUI"), "BEAST stops waiting after a limit, and logs it")
-- An overlay that loads late
G.tOverlayRules.NeverUI.bNeverLoads = false
Overlays.MapPending(require("BEAST.Core").Mods())
check(tMods.Never.sStatus == "ready" and G.tOverlays.NeverUI.bMapped, "MapPending maps an overlay that loads late")
G.tUiCalls = {}
G.quit()
local sQuit = uiCalls()
check(not string.find(sQuit, "ThrowsUI", 1, true) and not string.find(sQuit, "MapFailsUI", 1, true), "overlays that failed aren't unmapped: " .. sQuit)
for _, s in ipairs({ "SlowUI", "SharedUI", "FineUI", "NeverUI", "BEASTUI" }) do
	check(G.tOverlays[s].bUnloaded and not G.tOverlays[s].bMapped, s .. " is unmapped and unloaded at the quit")
end

-- If BEAST's own overlay or check page fails, the game's pages stay
G.reset()
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "BEAST" })
Overlays = require("BEAST.Overlays")
O = Overlays.State()
check(not Overlays.OwnReady() and O.sOwnResult == "unmapped", "BEAST isn't ready if its overlay never maps")
check(G.nFrames == Overlays.MAP_FRAMES, "BEAST stops waiting for its overlay: " .. G.nFrames .. " frames")
check(G.logHas("BEAST's overlay not mapped after 300 frames (loading); pages stay the game's"), "the log says its overlay didn't map")
check(#G.tViews == 0, "no check page opens without the overlay")

G.reset()
G.tOverlayRules.BEASTUI = { bLoadThrows = true }
G.start({ "BEAST" })
Overlays = require("BEAST.Overlays")
check(not Overlays.OwnReady() and G.nFrames == 0, "BEAST isn't ready, and doesn't wait, if LoadOverlay throws")
check(G.logHas("BEAST's overlay: LoadOverlay failed") and G.logHas("not mapped after 0 frames (failed"), "both errors are logged")

G.reset()
G.bCheckSilent = true
G.start({ "BEAST" })
Overlays = require("BEAST.Overlays")
O = Overlays.State()
check(not Overlays.OwnReady() and O.sOwnResult == "nocheck", "BEAST isn't ready if the check page never answers")
check(G.nFrames == 2 + Overlays.CHECK_FRAMES, "BEAST stops waiting for the check page: " .. G.nFrames .. " frames")
check(G.tViews[1].bShut, "the silent check page is closed")
G.tViews[1]:_Ready()
check(not Overlays.OwnReady() and not O.bCheckOk, "an answer after BEAST gave up doesn't count")
check(G.logHas("the check page sent no OnReady in 180 frames"), "the log says the check page didn't answer")

-- Outside a coroutine BEAST can't wait for its overlay, so the game's pages stay
G.reset()
G.tPacks = { "BEAST" }
G.Main.InitContentToCall()
Overlays = require("BEAST.Overlays")
check(not Overlays.OwnReady() and Overlays.State().sOwnResult == "nowait", "outside a coroutine BEAST can't wait, so the game's pages stay")
check(G.logHas("isn't on a coroutine"), "that is logged")

G.done("test_overlays")
