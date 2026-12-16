-----------------------------------------------------------------------
--  Database.FailTestLuaDatabase: FailTest 0.2.0, test equipment for S19
--  and S22 (phase 1 plan step 13, 9.21; phase 2 plan step 9). Not a mod
--  for players.
--
--  One pack registers fourteen mods with BEAST, each failing one way, so
--  one start shows every mod-level failure path.
--  Phase 1 (spec 4.1, 4.2, 4.4, 4.7):
--   FailNeeds   needs BEAST 0.2: skipped, with the reason
--   FailOddUI   overlay not named <Pack>UI: skipped, never asked for
--   FailGonePack overlay of a pack that isn't loaded: skipped, never asked for
--   FailOnPage  its onPage throws: logged; the other mods' onPage still run
--   FailHang    its script's import never settles: reported after 10 s
--   FailThrow   its script throws as it loads: reported failed
--   FailRender  its badge's render throws: off after 3 errors
--   FailAfter   loads after FailHang: one stuck mod doesn't stop the rest
--  Phase 2 (0.2.0; spec 4.10-4.12; phase 2 plan step 9):
--   FailHook    a before hook that throws on every call: off after 3
--               errors, logged; the game's function still runs
--   FailAround  an around that throws before fnNext: BEAST calls fnNext
--               itself, so the game's function runs; off after 3 errors
--   FailTick    a tick at three times its budget: off once 20 of its last
--               30 runs were over twice the budget (3.3)
--   FailBudget  a Set over its slot's budget: refused and logged
--   FailCorrupt a slot whose saved checksum it breaks itself: the next
--               start sets the slot aside, reports it, and starts the mod
--               empty (it then writes again, and breaks it again)
--   FailMigrate a version 2 slot whose migrate throws, on a version 1
--               record it plants itself: the next start sets the old
--               record aside, reports it, and starts the mod empty
--  FailCorrupt and FailMigrate reach into BEAST's slots in the player
--  profile on purpose (BEAST.Store's state): test equipment only. Their
--  records live under tData.BEAST like any mod's and go with the profile.
--  No mod with a missing overlay: the game stops at start-up when an
--  overlay file doesn't exist (0xFDEAD, S19 start F; spec 2.79).
--  Hub page only. Uninstall: delete Win64\ovldata\FailTest while the game
--  is closed; FailCorrupt's and FailMigrate's slots stay in the profile
--  until BEAST's "forget" comes (4.12j), as any removed mod's do.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local error    = global.error
local type     = global.type
local tostring = global.tostring
local string   = global.string
local table    = global.table

local Database = module(...)

local VERSION = "0.2.0"
local OVERLAY = "FailTest/UI/FailTestUI"
local HOOKED  = "GameHelpers.ModeHelper"  -- runs every frame in a park (S3, 2.51)

local function hub(sScript)
	return { scripts = { "js/mods/failtest/" .. sScript } }
end

local function log(sMod, sText)
	pcall(function() global.require("BEAST.Log").Append("info", sMod, sText) end)
end

-- BEAST's slots in the profile now (BEAST.Store's player), or nil
local function slots()
	local bOk, t = pcall(function()
		local tPlayer = global.require("BEAST.Store").State().tPlayer
		return tPlayer and tPlayer.tData and tPlayer.tData.BEAST
	end)
	return (bOk and type(t) == "table") and t or nil
end

-- a tick that keeps the CPU for nMs on the game's performance timer (capped,
-- so a timer that doesn't move can't hang the frame)
local function spin(nMs)
	local bOk = pcall(function()
		local t0 = api.time.GetPerformanceTimer()
		for _ = 1, 100000 do
			if api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), t0)) >= nMs then
				return
			end
		end
	end)
	return bOk
end

-- FailCorrupt: once a run, after BEAST has put its record in the profile,
-- break the record's checksum; the next save writes it as it is
local bCorrupted = false
local function corrupt()
	if bCorrupted then
		return
	end
	local t = slots()
	local tRecord = t and t.FailCorrupt
	if type(tRecord) ~= "table" or type(tRecord.sum) ~= "string" then
		return
	end
	tRecord.sum = tRecord.sum == "00000000" and "00000001" or "00000000"
	bCorrupted = true
	log("FailCorrupt", "broke my record's checksum on purpose; the next start should set the slot aside")
end

-- FailMigrate: plant a version 1 record under its name when it has none
local function plant()
	local t = slots()
	if t == nil or t.FailMigrate ~= nil then
		return
	end
	local bOk = pcall(function()
		local Text = global.require("BEAST.StoreText")
		local sText = Text.Serialise({ planted = true })
		t.FailMigrate = { v = "1", sum = Text.Checksum(sText), n = string.format("%d", #sText), N = "1", P1 = sText }
	end)
	if bOk then
		log("FailMigrate", "planted a version 1 record; the next start's migrate to 2 throws")
	end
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
		-- phase 2
		fnAdd({ name = "FailHook", version = VERSION, needsBEAST = "0.1" })
		fnAdd({ name = "FailAround", version = VERSION, needsBEAST = "0.1" })
		fnAdd({ name = "FailTick", version = VERSION, needsBEAST = "0.1",
			tick = { where = "any", budgetMs = 0.15, fn = function() spin(0.45) end } })
		local hBudget
		hBudget = fnAdd({ name = "FailBudget", version = VERSION, needsBEAST = "0.1",
			store = { budget = 40, onReady = function()
				if hBudget ~= nil then
					hBudget.store.Set({ text = string.rep("x", 200) })
				end
			end } })
		local hCorrupt
		hCorrupt = fnAdd({ name = "FailCorrupt", version = VERSION, needsBEAST = "0.1",
			store = { budget = 200, onReady = function(t)
				if hCorrupt ~= nil and (type(t) ~= "table" or t.n == nil) then
					hCorrupt.store.Set({ n = 1 })
				end
			end },
			onWorld = function() corrupt() end })
		fnAdd({ name = "FailMigrate", version = VERSION, needsBEAST = "0.1",
			store = { budget = 200, version = 2, migrate = function() error("FailMigrate: a deliberate error in migrate") end },
			onWorld = function() plant() end })
	end,
	-- a pack that registers several mods names each hook's owner (phase 2 plan 9.1)
	AddBEASTHooks = function(fnAdd)
		fnAdd({ mod = "FailHook", module = HOOKED, func = "Advance",
			before = function() error("FailHook: a deliberate error in a before hook") end })
		fnAdd({ mod = "FailAround", module = HOOKED, func = "Advance",
			around = function() error("FailAround: a deliberate error before fnNext") end })
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, BEASTEntry)
end
