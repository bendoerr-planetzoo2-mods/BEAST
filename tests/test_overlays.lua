-----------------------------------------------------------------------
--  Offline test of BEAST's overlays (phase 1 plan step 3; spec 4.2, 4.18):
--  BEAST's own overlay and check page waited for, bounded; mods' overlays
--  loaded in Setup, a failed one skipped and logged; all unmapped before
--  shutdown, mods' first.  Run:  lua.exe tests\test_overlays.lua
-----------------------------------------------------------------------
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

-----------------------------------------------------------------------
-- 1. A normal start
-----------------------------------------------------------------------
G.reset()
G.addPack("AlphaMod", G.modPack(function(fnAdd) fnAdd(mod("AlphaMod", "AlphaMod/UI/AlphaModUI")) end))
G.addPack("ZuluMod", G.modPack(function(fnAdd) fnAdd(mod("ZuluMod")) end))
G.start({ "AlphaMod", "BEAST", "ZuluMod" })
local Overlays = require("BEAST.Overlays")
local O = Overlays.State()
check(Overlays.OwnReady(), "BEAST's overlay mapped and its check page answered")
check(G.logHas("BEAST's overlay mapped after 2 frames; check page ready after 1"), "logged: " .. G.logText():match("BEAST's overlay[^\n]*"))
check(O.oCheck == nil and G.tViews[1].bShut, "the check view is shut down after the wait")
check(G.tViews[1].sLoaded == Overlays.CHECK_PAGE, "the check page is BEAST's own")
local tMods = modsByName()
check(tMods.AlphaMod.sStatus == "ready" and G.tOverlays.AlphaModUI.bMapped, "AlphaMod's overlay loaded and mapped in Setup")
check(tMods.ZuluMod.sStatus == "ready", "a mod without an overlay is ready")
check(G.logHas("1 of 1 mod overlays mapped"), "the mods' overlays are logged")
check(string.find(uiCalls(), "load BEASTUI", 1, true) == 1, "BEAST's overlay is asked for first, at boot")

-- the quit: every overlay unmapped and unloaded before the game's own step, mods' first
G.tUiCalls = {}
G.quit()
check(uiCalls() == "unmap AlphaModUI,unmap BEASTUI,unload AlphaModUI,unload BEASTUI,game prepares to shut down",
	"shutdown order: " .. uiCalls())
check(not G.tOverlays.AlphaModUI.bMapped and G.tOverlays.BEASTUI.bUnloaded, "nothing mapped at shutdown")
G.tUiCalls = {}
G.quit()
check(uiCalls() == "game prepares to shut down", "a second OnPrepareToShutdown unmaps nothing again")

-----------------------------------------------------------------------
-- 2. Mods' overlays that fail: skipped and logged; the others load
-----------------------------------------------------------------------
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
-- the overlays' packs are loaded (2.13), all but Absent's
G.start({ "BEAST", "MixMod" }, function()
	for _, s in ipairs({ "Throws", "Never", "MapFails", "Slow", "Shared", "Fine" }) do
		G.tPacks[#G.tPacks + 1] = s
	end
end)
Overlays = require("BEAST.Overlays")
tMods = modsByName()
check(Overlays.OwnReady(), "BEAST itself is fine")
check(tMods.Throws.sStatus == "skipped" and G.logHas("skipped mod Throws: its overlay Throws/UI/ThrowsUI failed: LoadOverlay failed"), "a missing overlay: skipped and logged")
check(tMods.MapFails.sStatus == "skipped" and G.logHas("skipped mod MapFails: its overlay MapFails/UI/MapFailsUI failed: MapResources failed"), "a failed map: skipped")
check(tMods.NoUI.sStatus == "skipped" and G.logHas("overlay \"NoUI\" is not <Pack>/UI/<Pack>UI"), "a malformed overlay path: skipped")
check(tMods.OddName.sStatus == "skipped" and G.logHas("overlay \"Fine/UI/OtherUI\" is not <Pack>/UI/<Pack>UI (Fine/UI/FineUI)"), "an overlay not named <Pack>UI: skipped, never asked for (2.79)")
check(tMods.Absent.sStatus == "skipped" and G.logHas("no content pack Absent is loaded") and G.tOverlays.AbsentUI == nil, "an overlay of a pack that isn't loaded: skipped, never asked for (2.79)")
check(tMods.Squatter.sStatus == "skipped" and G.logHas("overlay name BEASTUI is BEAST's"), "BEAST's overlay name refused")
check(tMods.First.sStatus == "ready" and tMods.Second.sStatus == "skipped" and G.logHas("overlay name SharedUI is already used by First"), "a name used twice: the second skipped")
check(tMods.Slow.sStatus == "ready" and tMods.Fine.sStatus == "ready", "slow and good overlays load")
check(tMods.Never.sStatus == "registered", "an overlay still loading after the wait leaves its mod pending")
check(G.logHas("3 of 6 mod overlays mapped after " .. Overlays.MAP_FRAMES .. " frames; still loading: NeverUI"), "the wait is bounded and logged")
-- it loads later: mapped before the next page
G.tOverlayRules.NeverUI.bNeverLoads = false
Overlays.MapPending(require("BEAST.Core").Mods())
check(tMods.Never.sStatus == "ready" and G.tOverlays.NeverUI.bMapped, "a late overlay is mapped by MapPending")
G.tUiCalls = {}
G.quit()
local sQuit = uiCalls()
check(not string.find(sQuit, "ThrowsUI", 1, true) and not string.find(sQuit, "MapFailsUI", 1, true), "failed overlays aren't unmapped: " .. sQuit)
for _, s in ipairs({ "SlowUI", "SharedUI", "FineUI", "NeverUI", "BEASTUI" }) do
	check(G.tOverlays[s].bUnloaded and not G.tOverlays[s].bMapped, s .. " unmapped and unloaded at shutdown")
end

-----------------------------------------------------------------------
-- 3. BEAST's own overlay or check page fails (stages b and c)
-----------------------------------------------------------------------
G.reset()
G.tOverlayRules.BEASTUI = { bNeverLoads = true }
G.start({ "BEAST" })
Overlays = require("BEAST.Overlays")
O = Overlays.State()
check(not Overlays.OwnReady() and O.sOwnResult == "unmapped", "stage (b): BEAST's overlay never maps")
check(G.nFrames == Overlays.MAP_FRAMES, "the map wait is bounded: " .. G.nFrames .. " frames")
check(G.logHas("BEAST's overlay not mapped after 300 frames (loading); pages stay the game's"), "stage (b) logged")
check(#G.tViews == 0, "no check page without the overlay")

G.reset()
G.tOverlayRules.BEASTUI = { bLoadThrows = true }
G.start({ "BEAST" })
Overlays = require("BEAST.Overlays")
check(not Overlays.OwnReady() and G.nFrames == 0, "stage (b): LoadOverlay threw; no waiting")
check(G.logHas("BEAST's overlay: LoadOverlay failed") and G.logHas("not mapped after 0 frames (failed"), "both logged")

G.reset()
G.bCheckSilent = true
G.start({ "BEAST" })
Overlays = require("BEAST.Overlays")
O = Overlays.State()
check(not Overlays.OwnReady() and O.sOwnResult == "nocheck", "stage (c): the check page never answers")
check(G.nFrames == 2 + Overlays.CHECK_FRAMES, "the check wait is bounded: " .. G.nFrames .. " frames")
check(G.tViews[1].bShut, "the silent check view is shut down")
G.tViews[1]:_Ready()
check(not Overlays.OwnReady() and not O.bCheckOk, "an OnReady after the wait gave up counts for nothing")
check(G.logHas("the check page sent no OnReady in 180 frames"), "stage (c) logged")

-----------------------------------------------------------------------
-- 4. AddContentToCall not on a coroutine: no wait, no swap
-----------------------------------------------------------------------
G.reset()
G.tPacks = { "BEAST" }
G.Main.InitContentToCall()
Overlays = require("BEAST.Overlays")
check(not Overlays.OwnReady() and Overlays.State().sOwnResult == "nowait", "no coroutine: BEAST can't wait, pages stay the game's")
check(G.logHas("isn't on a coroutine"), "logged")

G.done("test_overlays")
