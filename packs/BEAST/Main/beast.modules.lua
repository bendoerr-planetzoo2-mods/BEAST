-- BEAST.Modules: look up BEAST's other modules.
--
-- BEAST re-checks every hooked module after each require, which is too slow to do every
-- frame. Loader returns a lookup that requires each module only once.

local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring

local Modules = module(...)

local log = global.require("BEAST.Log").Logger("BEAST")

local tLogged = {}   -- modules whose failed load is already logged

-- Returns need(sName), which gives the module, or nil if it didn't load. Each lookup tries
-- a module once. A failed load is logged once for all files.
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
