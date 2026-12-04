-----------------------------------------------------------------------
--  Database.FailTestLuaDatabase: FailTest 0.1.0, test equipment for S19
--  (phase 1 plan step 13, 9.21). Not a mod for players.
--
--  One pack registers eight mods with BEAST, each failing one way, so one
--  start shows every mod-level failure path (spec 4.1, 4.2, 4.4, 4.7):
--   FailNeeds   needs BEAST 0.2: skipped, with the reason
--   FailOddUI   overlay not named <Pack>UI: skipped, never asked for
--   FailGonePack overlay of a pack that isn't loaded: skipped, never asked for
--   FailOnPage  its onPage throws: logged; the other mods' onPage still run
--   FailHang    its script's import never settles: reported after 10 s
--   FailThrow   its script throws as it loads: reported failed
--   FailRender  its badge's render throws: off after 3 errors
--   FailAfter   loads after FailHang: one stuck mod doesn't stop the rest
--  No mod with a missing overlay: the game stops at start-up when an
--  overlay file doesn't exist (0xFDEAD, S19 start F; spec 2.79).
--  Hub page only. Writes nothing to saves. Uninstall: delete
--  Win64\ovldata\FailTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local error    = global.error
local table    = global.table

local Database = module(...)

local VERSION = "0.1.0"
local OVERLAY = "FailTest/UI/FailTestUI"

local function hub(sScript)
	return { scripts = { "js/mods/failtest/" .. sScript } }
end

-- only BEAST's names (spec 4.1): the game calls every hook it finds here
local BEASTEntry = {
	AddBEASTMod = function(fnAdd)
		-- one overlay per mod (BEAST's rule): FailHang maps the pack's overlay, and the
		-- page then reaches all its scripts; the other mods declare none
		fnAdd({ name = "FailNeeds", version = VERSION, needsBEAST = "0.2", hub = hub("after.js") })
		-- overlays BEAST must never ask the game for (a missing file stops it, spec 2.79)
		fnAdd({ name = "FailOddUI", version = VERSION, needsBEAST = "0.1", overlay = "FailTest/UI/FailOtherUI", hub = hub("after.js") })
		fnAdd({ name = "FailGonePack", version = VERSION, needsBEAST = "0.1", overlay = "FailGone/UI/FailGoneUI", hub = hub("after.js") })
		fnAdd({ name = "FailOnPage", version = VERSION, needsBEAST = "0.1",
			onPage = function() error("FailOnPage: a deliberate error in onPage") end })
		fnAdd({ name = "FailHang", version = VERSION, needsBEAST = "0.1", overlay = OVERLAY, hub = hub("hang.js") })
		fnAdd({ name = "FailThrow", version = VERSION, needsBEAST = "0.1", hub = hub("throw.js") })
		fnAdd({ name = "FailRender", version = VERSION, needsBEAST = "0.1", hub = hub("render.js") })
		fnAdd({ name = "FailAfter", version = VERSION, needsBEAST = "0.1", hub = hub("after.js") })
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, BEASTEntry)
end
