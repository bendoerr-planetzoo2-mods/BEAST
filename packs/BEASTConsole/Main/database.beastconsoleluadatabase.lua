-----------------------------------------------------------------------
--  Database.BEASTConsoleLuaDatabase: BEAST Console 0.1.0, a developer
--  pack (phase 1 plan 9.18). Installed only while developing.
--
--  It registers with BEAST like any mod. Its page code (hub page only:
--  the hub page stays drawn over a park and panel clicks in a park arrive
--  through it, spec 2.74) is a JS console: a text box that runs a line of
--  JS in the page and shows the result, with helpers for the row badges.
--  Lua's only job is the clipboard: the page sends its output as text and
--  Lua copies it (api.input.CopyToClipboard, as BEAST Debug does).
--  Page events, registered once per view in onPage:
--   BEASTConsole_Copy (text) -> BEASTConsole_CopyResult (text)
--  Writes nothing to saves. Uninstall: delete Win64\ovldata\BEASTConsole
--  while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local table    = global.table

local Database = module(...)

local VERSION = "0.1.0"

local function copy(vText)
	if type(vText) ~= "string" then
		return "copy failed: the page sent a " .. type(vText) .. ", not text"
	end
	api.input.CopyToClipboard(vText)
	return "copied " .. #vText .. " characters"
end

-- callbacks get (callback argument, event argument): take the event's
local function eventArg(a, b)
	if b ~= nil then
		return b
	end
	if type(a) ~= "table" then
		return a
	end
	return nil
end

local function onPage(oView, sWhere)
	oView:AddEventListener("BEASTConsole_Copy", 1, function(a, b)
		local bOk, sResult = pcall(copy, eventArg(a, b))
		pcall(oView.TriggerEventAtNextAdvance, oView, "BEASTConsole_CopyResult", bOk and sResult or ("copy failed: " .. tostring(sResult)))
	end, oView)
end

-- only BEAST's names (spec 4.1): the game calls every hook it finds here
local BEASTEntry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "BEASTConsole",
			version = VERSION,
			needsBEAST = "0.1",
			overlay = "BEASTConsole/UI/BEASTConsoleUI",
			hub = { scripts = { "js/mods/beastconsole/console.js" } },
			onPage = onPage,
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, BEASTEntry)
end
