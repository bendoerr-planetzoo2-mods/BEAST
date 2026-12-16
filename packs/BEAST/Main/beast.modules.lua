-----------------------------------------------------------------------
--  BEAST.Modules: how BEAST's files look up each other's modules.
--
--  BEAST hooks the game's require and re-checks every hooked module after
--  each call, so a require every frame would cost time. Loader returns a
--  lookup that requires each module once and then remembers it.
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring

local Modules = module(...)

local log = global.require("BEAST.Log").Logger("BEAST")

local tLogged = {}   -- modules whose failure is already in the log

-- Returns need(sName): the module, or nil if it didn't load. A failure is
-- remembered too, and logged once however many files ask.
-- Each file has its own lookup: a file can run more than once during
-- start-up, and then starts with nothing remembered.
Modules.Loader = function()
	local tModules = {}
	return function(sName)
		local t = tModules[sName]
		if t == nil then
			local bOk, tLoaded = pcall(global.require, sName)
			t = bOk and type(tLoaded) == "table" and tLoaded
			tModules[sName] = t
			if not t and not tLogged[sName] then
				tLogged[sName] = true
				log("error", sName .. " didn't load: " .. tostring(tLoaded))
			end
		end
		return t or nil
	end
end
