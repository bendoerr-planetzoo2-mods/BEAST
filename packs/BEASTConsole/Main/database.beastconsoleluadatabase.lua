-- Database.BEASTConsoleLuaDatabase: BEAST Console, a JavaScript console for mod developers.
--
-- A text box on the hub page runs a line of JavaScript there and shows the result. It also
-- works in a park, because the hub page stays drawn over it.
--
-- Lua only copies the output to the clipboard: the page sends BEASTConsole_Copy (text) and
-- gets BEASTConsole_CopyResult (text) back.
--
-- Writes nothing to saves. To uninstall, close the game and delete
-- Win64\ovldata\BEASTConsole.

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

-- The game passes (callback argument, event argument). Returns the event's.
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

-- Put only AddBEASTMod and AddBEASTHooks here: the game calls every function whose name it knows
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
