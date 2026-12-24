-- ThirdTest: labels on animal rows, beside another mod's. Not for players.
--
-- Its onPage answers the page event ThirdTest_Ping with ThirdTest_Pong, to show that a mod can talk
-- to its page through BEAST, and copies BEAST's log to the clipboard for the page's "Copy BEAST log"
-- button.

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

-- Only BEAST's names: the game calls any of its own hooks it finds here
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
