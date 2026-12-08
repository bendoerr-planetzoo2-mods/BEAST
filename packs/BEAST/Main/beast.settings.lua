-----------------------------------------------------------------------
--  BEAST.Settings: declared settings, BEAST's own and each mod's (phase 4
--  plan 5d E4, 3.10; Trade Center Master release 1 plan step B2).
--
--  A mod declares its settings in AddBEASTMod:
--    settings = { { key = "duration", type = "choice", options = { "longest", "default" },
--                   default = "longest", help = "..." },
--                 { key = "bargainPct", type = "number", default = 30, min = 5, max = 90 },
--                 { key = "quiet", type = "boolean", default = false } }
--  type: "number" (min and max, both optional), "choice" (options, a list
--  of strings) or "boolean". key: letters, digits and _, from a letter;
--  each once. A settings field BEAST can't read skips the mod, saying why.
--
--  BEAST's own settings, read by every mod: actionPause, the seconds
--  between actions that reach the game's servers (3.10): default 1.5,
--  never under 1 (the lister engine's floor), at most 10.
--
--  Reading, on the mod's handle (Lua):
--    handle.settings.Get(key), handle.settings.OnChange(fn(key, value))
--    handle.beastSettings.Get(key), handle.beastSettings.OnChange(fn(key, value))
--  OnChange returns the function that removes the listener; the same
--  function added again is one listener. Listeners run
--  in their own pcall, off after MAX_ERRORS errors; none while BEAST's
--  mods are off. The page reads the same (js/beast/settings.js): each
--  page's list carries every owner's fields and values, and a change is
--  pushed as BEAST_Settings { owner, key, value }.
--
--  Changing: Settings.Set(sOwner, key, value), BEAST's own: the settings
--  page (step B5) is the only writer. A number is held to its min and max;
--  a choice must be one of its options; a value of the wrong type is
--  refused. Values live in memory in this step; step B5 keeps them in the
--  player profile with the page.
-----------------------------------------------------------------------
local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local pairs    = global.pairs
local string   = global.string
local table    = global.table
local math     = global.math

local Settings = module(...)

local MAX_ERRORS = 3
local KEY_PATTERN = "^%a[%w_]*$"
local TYPES = { number = true, choice = true, boolean = true }
local FIELD_KEYS = { key = true, type = true, default = true, min = true, max = true, options = true, help = true }

Settings.MAX_ERRORS = MAX_ERRORS
Settings.OWNER = "BEAST"

-- BEAST's own settings (3.10)
local BEAST_FIELDS = {
	{ key = "actionPause", type = "number", default = 1.5, min = 1, max = 10,
		help = "Seconds between actions that reach the game's servers, for every mod" },
}

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tSettings) ~= "table" then
	S.tSettings = { tOwners = {}, tOrder = {}, tListeners = {} }
end
local St = S.tSettings

local Log = nil
local function log(sLevel, sSource, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or nil
	end
	if Log ~= nil then
		pcall(Log.Append, sLevel, sSource, sText)
	end
end

local tModules = {}
local function need(sName)
	local t = tModules[sName]
	if t ~= nil then
		return t or nil
	end
	local bOk, tLoaded = pcall(global.require, sName)
	tModules[sName] = (bOk and type(tLoaded) == "table") and tLoaded or false
	return tModules[sName] or nil
end

local function isNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- a value for this field: the value, held to min and max for a number; or
-- nil and why
local function fit(tField, v)
	if tField.type == "number" then
		if not isNumber(v) then
			return nil, tField.key .. " takes a number, not a " .. type(v)
		end
		if tField.min ~= nil and v < tField.min then
			v = tField.min
		end
		if tField.max ~= nil and v > tField.max then
			v = tField.max
		end
		return v
	elseif tField.type == "boolean" then
		if type(v) ~= "boolean" then
			return nil, tField.key .. " takes true or false, not a " .. type(v)
		end
		return v
	end
	for _, s in ipairs(tField.options) do
		if v == s then
			return v
		end
	end
	return nil, tField.key .. " takes one of " .. table.concat(tField.options, ", ") .. ", not " .. tostring(v)
end

-- one declared field, checked; or nil and why
local function checkField(v, tSeen)
	if type(v) ~= "table" then
		return nil, "a settings field is a " .. type(v) .. ", not a table"
	end
	for k in pairs(v) do
		if not FIELD_KEYS[k] then
			return nil, "a settings field has a part BEAST doesn't know: " .. tostring(k)
		end
	end
	if type(v.key) ~= "string" or not string.find(v.key, KEY_PATTERN) then
		return nil, "a settings key must be letters, digits and _, from a letter"
	end
	if tSeen[v.key] then
		return nil, "settings key " .. v.key .. " is declared twice"
	end
	if not TYPES[v.type] then
		return nil, "setting " .. v.key .. ": type must be number, choice or boolean"
	end
	local tField = { key = v.key, type = v.type, help = type(v.help) == "string" and v.help or nil }
	if v.type == "number" then
		if (v.min ~= nil and not isNumber(v.min)) or (v.max ~= nil and not isNumber(v.max)) then
			return nil, "setting " .. v.key .. ": min and max must be numbers"
		end
		if v.min ~= nil and v.max ~= nil and v.min > v.max then
			return nil, "setting " .. v.key .. ": min is over max"
		end
		tField.min, tField.max = v.min, v.max
	elseif v.type == "choice" then
		if type(v.options) ~= "table" or #v.options == 0 then
			return nil, "setting " .. v.key .. ": a choice needs a list of options"
		end
		tField.options = {}
		for i, s in ipairs(v.options) do
			if type(s) ~= "string" then
				return nil, "setting " .. v.key .. ": its options must be strings"
			end
			tField.options[i] = s
		end
	end
	local vDefault, sWhy = fit(tField, v.default)
	if vDefault == nil or vDefault ~= v.default then
		return nil, "setting " .. v.key .. ": its default " .. (sWhy and ("is wrong: " .. sWhy) or "is outside its min and max")
	end
	tField.default = vDefault
	tSeen[v.key] = true
	return tField
end

-- a mod's settings field (AddBEASTMod), checked: the fields, or nil and why.
-- A list only, of at least one field: a key that isn't 1 to #v (settings
-- keyed by name, or a gap) is refused, not skipped over (Lilith on #67)
Settings.Check = function(v)
	if type(v) ~= "table" then
		return nil, "settings is a " .. type(v) .. ", not a list"
	end
	local n = #v
	for k in pairs(v) do
		if type(k) ~= "number" or k ~= math.floor(k) or k < 1 or k > n then
			return nil, "settings must be a list of fields, { { key = ... }, ... }, not keyed by name (" .. tostring(k) .. ")"
		end
	end
	if n == 0 then
		return nil, "settings is an empty list; leave it out when there are none"
	end
	local tFields, tSeen = {}, {}
	for i = 1, n do
		local f = v[i]
		local tField, sWhy = checkField(f, tSeen)
		if tField == nil then
			return nil, sWhy
		end
		tFields[i] = tField
	end
	return tFields
end

local function addOwner(sOwner, tFields, tRec)
	local tValues = {}
	for _, f in ipairs(tFields) do
		tValues[f.key] = f.default
	end
	if St.tOwners[sOwner] == nil then
		St.tOrder[#St.tOrder + 1] = sOwner
	end
	St.tOwners[sOwner] = { tFields = tFields, tValues = tValues, tRec = tRec }
end

-- an owner whose mod BEAST dropped or skipped: it shows nothing and takes no writes
local function gone(tOwner)
	local tRec = tOwner.tRec
	return tRec ~= nil and (tRec.bDropped == true or tRec.sStatus == "skipped")
end

-- BEAST's own, once a run
if St.tOwners[Settings.OWNER] == nil then
	local tFields = {}
	for i, f in ipairs(BEAST_FIELDS) do
		tFields[i] = checkField(f, {})
	end
	addOwner(Settings.OWNER, tFields)
end

-- a registered mod's settings (BEAST.Core), the defaults to start
Settings.Added = function(tRec)
	if tRec.tSettings ~= nil then
		addOwner(tRec.sName, tRec.tSettings, tRec)
	end
end

local function fieldOf(sOwner, sKey)
	local tOwner = St.tOwners[sOwner]
	if tOwner == nil then
		return nil, nil
	end
	for _, f in ipairs(tOwner.tFields) do
		if f.key == sKey then
			return f, tOwner
		end
	end
	return nil, tOwner
end

Settings.Get = function(sOwner, sKey)
	local f, tOwner = fieldOf(sOwner, sKey)
	if f == nil then
		return nil
	end
	return tOwner.tValues[sKey]
end

local function modsOff()
	local FailSafe = need("BEAST.FailSafe")
	return FailSafe ~= nil and FailSafe.ModsOff() == true
end

local function tell(sOwner, sKey, v)
	if not modsOff() then
		for _, t in ipairs(St.tListeners) do
			if t.sOwner == sOwner and not t.bOff and not t.bRemoved and not (t.tRec ~= nil and t.tRec.bDropped) then
				local bOk, sErr = pcall(t.fn, sKey, v)
				if not bOk then
					t.nErrors = t.nErrors + 1
					if t.nErrors == 1 then
						log("error", t.sMod, "settings listener failed: " .. tostring(sErr))
					end
					if t.nErrors >= MAX_ERRORS then
						t.bOff = true
						log("error", t.sMod, "settings listener switched off for this run: " .. MAX_ERRORS .. " errors; last: " .. tostring(sErr))
					end
				end
			end
		end
	end
	local Swap = need("BEAST.Swap")
	if Swap ~= nil and Swap.Broadcast ~= nil then
		pcall(Swap.Broadcast, "BEAST_Settings", { owner = sOwner, key = sKey, value = v })
	end
end

-- BEAST's own writer (the settings page, step B5): true, or nil and why
Settings.Set = function(sOwner, sKey, v)
	local f, tOwner = fieldOf(sOwner, sKey)
	if f == nil then
		return nil, tOwner == nil and ("no settings for " .. tostring(sOwner)) or ("no setting " .. tostring(sKey))
	end
	if gone(tOwner) then
		return nil, tostring(sOwner) .. " was dropped or skipped"
	end
	local vFit, sWhy = fit(f, v)
	if vFit == nil then
		return nil, sWhy
	end
	if tOwner.tValues[sKey] == vFit then
		return true
	end
	tOwner.tValues[sKey] = vFit
	log("info", sOwner, "setting " .. sKey .. " = " .. tostring(vFit))
	tell(sOwner, sKey, vFit)
	return true
end

-- a listener on sOwner's settings, for tRec's mod: the function that removes it, or false
local function listen(tRec, sOwner, fn)
	if tRec.bDropped then
		return false
	end
	if type(fn) ~= "function" then
		log("warn", tRec.sName, "OnChange needs a function, not a " .. type(fn))
		return false
	end
	-- removed listeners leave the list here; the same function on the same
	-- owner is one listener (as BEAST.Errors, Lilith on #67)
	local tKept = {}
	local t = nil
	for _, tOld in ipairs(St.tListeners) do
		if not tOld.bRemoved then
			tKept[#tKept + 1] = tOld
			if tOld.tRec == tRec and tOld.sOwner == sOwner and tOld.fn == fn then
				t = tOld
			end
		end
	end
	St.tListeners = tKept
	if t == nil then
		t = { tRec = tRec, sMod = tRec.sName, sOwner = sOwner, fn = fn, nErrors = 0, bOff = false, bRemoved = false }
		St.tListeners[#St.tListeners + 1] = t
	end
	return function()
		t.bRemoved = true
	end
end

-- the reader on a mod's handle for sOwner's settings ({ Get, OnChange }); a dot or colon call
local function reader(tRec, sOwner)
	local tReader = {}
	tReader.Get = function(a, b)
		if a == tReader then
			a = b
		end
		return Settings.Get(sOwner, a)
	end
	tReader.OnChange = function(a, b)
		if a == tReader then
			a = b
		end
		return listen(tRec, sOwner, a)
	end
	return tReader
end

-- the handle's two readers (BEAST.Core)
Settings.Handle = function(tRec, tHandle)
	tHandle.beastSettings = reader(tRec, Settings.OWNER)
	if tRec.tSettings ~= nil then
		tHandle.settings = reader(tRec, tRec.sName)
	end
end

-- what a page's list carries: every owner's fields and values, BEAST first;
-- not a mod BEAST dropped or skipped (Kitten on #67), the mods line's own
-- population. A mod whose overlay is still mapping is listed, so the
-- settings page (step B5) shows every mod that can start
Settings.ListFor = function()
	local tOut = {}
	for _, sOwner in ipairs(St.tOrder) do
		local tOwner = St.tOwners[sOwner]
		if not gone(tOwner) then
			local tFields, tValues = {}, {}
			for i, f in ipairs(tOwner.tFields) do
				local tCopy = {}
				for k, v in pairs(f) do
					tCopy[k] = v
				end
				tFields[i] = tCopy
				tValues[f.key] = tOwner.tValues[f.key]
			end
			tOut[#tOut + 1] = { owner = sOwner, fields = tFields, values = tValues }
		end
	end
	return tOut
end

-- for BEAST Debug and tests
Settings.State = function()
	local nListeners = 0
	for _, t in ipairs(St.tListeners) do
		if not t.bRemoved then
			nListeners = nListeners + 1
		end
	end
	return { tOrder = St.tOrder, nListeners = nListeners }
end
