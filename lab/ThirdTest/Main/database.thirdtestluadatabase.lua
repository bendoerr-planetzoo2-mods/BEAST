-----------------------------------------------------------------------
--  Database.ThirdTestLuaDatabase: ThirdTest, BEAST's dummy third mod
--  (phase 1 plan steps 8 and 12, 9.4). Test equipment, not a product.
--  0.2.0 (step 12): its chip sits beside Gene Lens's badge; one deliberate
--  error, switched by FAIL in hub.js (a build copy only).
--  0.3.0 (S21 build 2.2): its chip reads appeal through the data layer;
--  a second chip, "T3b", before the name column's sub-label on Trading.
--
--  Registers with BEAST (spec 4.1): hub and park scripts, a stylesheet,
--  and onPage, which registers a page event (ThirdTest_Ping, answered
--  with ThirdTest_Pong) to prove a mod can talk to its page through
--  BEAST. Its page scripts badge Trading and Storage rows through BEAST's
--  row helper and report to BEAST's log. For S17, before BEAST Debug
--  exists (step 9), its pages carry a "Copy BEAST log" button: the log
--  goes to the clipboard through Lua (api.input.CopyToClipboard, as the
--  lab's Copy results). State lives in the global
--  ThirdTestState (spec 2.46). Writes nothing to saves.
--  Uninstall: delete Win64\ovldata\ThirdTest while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local ipairs   = global.ipairs
local string   = global.string
local type     = global.type
local tostring = global.tostring
local table    = global.table

local Database = module(...)

local S = global.ThirdTestState
if type(S) ~= "table" then
	S = { nOnPage = 0, nPings = 0 }
	global.ThirdTestState = S
end

-- BEAST's log as text (test equipment reads BEAST's internal log module)
local function copyLog()
	local Log = global.require("BEAST.Log")
	local tAll, nDropped = Log.ReadAll()
	local tLines = { "BEAST log copied by ThirdTest at " .. string.format("%.1f", api.time.GetTotalTimeUnscaled()) .. " s: "
		.. #tAll .. " entries" .. (nDropped > 0 and (", " .. nDropped .. " older ones dropped") or "") }
	for _, e in ipairs(tAll) do
		tLines[#tLines + 1] = e.nSeq .. "\t" .. (e.nTime and string.format("%.2f", e.nTime) or "?") .. "\t" .. e.sLevel .. "\t" .. e.sSource .. "\t" .. e.sText
	end
	local sText = table.concat(tLines, "\n")
	api.input.CopyToClipboard(sText)
	return "copied " .. #tAll .. " log lines (" .. #sText .. " characters)"
end

local function onPage(oView, sWhere)
	S.nOnPage = S.nOnPage + 1
	oView:AddEventListener("ThirdTest_Ping", 1, function()
		S.nPings = S.nPings + 1
		pcall(oView.TriggerEventAtNextAdvance, oView, "ThirdTest_Pong",
			"pong " .. S.nPings .. " from Lua on the " .. tostring(sWhere) .. " page (onPage call " .. S.nOnPage .. ")")
	end, oView)
	oView:AddEventListener("ThirdTest_CopyLog", 1, function()
		local bOk, sResult = pcall(copyLog)
		pcall(oView.TriggerEventAtNextAdvance, oView, "ThirdTest_CopyResult", bOk and sResult or ("copy failed: " .. tostring(sResult)))
	end, oView)
end

-- only BEAST's names (spec 4.1): the game calls every hook it finds here
local BEASTEntry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "ThirdTest",
			version = "0.3.0",
			needsBEAST = "0.1",
			overlay = "ThirdTest/UI/ThirdTestUI",
			hub = { css = { "css/mods/thirdtest.css" }, scripts = { "js/mods/thirdtest/hub.js" } },
			park = { css = { "css/mods/thirdtest.css" }, scripts = { "js/mods/thirdtest/park.js" } },
			onPage = onPage,
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, BEASTEntry)
end
