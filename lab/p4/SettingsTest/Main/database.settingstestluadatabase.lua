-----------------------------------------------------------------------
--  Database.SettingsTestLuaDatabase: SettingsTest 0.1.0, test equipment
--  for BEAST's settings (phase 4 plan 5d E4; Trade Center Master release
--  1 plan B2). Not a product.
--
--  Declares one setting of each type and logs to BEAST's log what its
--  handle reads at registration (its own values and BEAST's action
--  pause), then each change it hears, its own and BEAST's. A session reads
--  the lines in BEAST Console; the settings page (step B5) makes the
--  changes. No tick, no store, no page.
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local table    = global.table

local Database = module(...)

local VERSION = "0.1.0"

local Log = nil
local function log(sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or false
	end
	if Log then
		pcall(Log.Append, "info", "SettingsTest", sText)
	end
end

local Entry = {
	AddBEASTMod = function(fnAdd)
		local handle = fnAdd({
			name = "SettingsTest",
			version = VERSION,
			needsBEAST = "0.1",
			settings = {
				{ key = "mode", type = "choice", options = { "calm", "busy" }, default = "calm", help = "A choice" },
				{ key = "level", type = "number", default = 3, min = 1, max = 9, help = "A number from 1 to 9" },
				{ key = "loud", type = "boolean", default = false, help = "A switch" },
			},
		})
		if type(handle) ~= "table" or type(handle.settings) ~= "table" or type(handle.beastSettings) ~= "table" then
			return
		end
		log("reads mode " .. tostring(handle.settings:Get("mode")) .. ", level " .. tostring(handle.settings:Get("level"))
			.. ", loud " .. tostring(handle.settings:Get("loud")) .. "; BEAST's action pause " .. tostring(handle.beastSettings:Get("actionPause")) .. " s")
		handle.settings:OnChange(function(sKey, v)
			log("own setting changed: " .. tostring(sKey) .. " = " .. tostring(v))
		end)
		handle.beastSettings:OnChange(function(sKey, v)
			log("BEAST's setting changed: " .. tostring(sKey) .. " = " .. tostring(v))
		end)
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, Entry)
end
