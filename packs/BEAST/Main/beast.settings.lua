-- BEAST.Settings: settings for mods and for BEAST, on one settings page.
--
-- A mod declares its settings in AddBEASTMod:
--   settings = { { key = "duration", type = "choice", options = { "longest", "default" },
--                  default = "longest", help = "..." },
--                { key = "bargainPct", type = "number", default = 30, min = 5, max = 90 },
--                { key = "quiet", type = "boolean", default = false } }
--
-- key      letters, digits and _, starting with a letter. Each only once
-- type     "number" (min and max are optional), "choice" (options is a list of strings) or
--          "boolean"
-- default  required: within min and max, or one of the options
-- help     the label on the settings page. Without it, the page shows the key
-- A mod with settings that BEAST can't use is skipped, and the log says why.
--
-- The mod reads them through its handle, with a dot or a colon:
--   handle.settings.Get(key)
--   handle.settings.OnChange(function(key, value) end)
--       Returns a function that removes the listener, or false if it was refused. The same
--       function added twice is one listener.
-- Every mod also has handle.beastSettings, the same for BEAST's own settings. actionPause is how
-- many seconds a mod should wait between actions that reach the game's servers: 1 to 10, default
-- 1.5. BEAST doesn't enforce it.
-- On a page, js/beast/settings.js does the same.
--
-- Get returns the defaults until the player profile loads, just after the store's onReady. Each
-- load first puts every value back to its default, so a listener can hear the default and then
-- the saved value.
--
-- A listener that throws MAX_ERRORS times is switched off until the game restarts. None run
-- while BEAST's mods are off.
--
-- Only BEAST's settings page (js/beast/settingspage.js) changes values. They are saved in the
-- player profile, in tData.BEAST._settings, as "key=value; key=value" per mod, and only for mods
-- with a value that isn't the default.

local global   = _G
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local pairs    = global.pairs
local string   = global.string
local table    = global.table
local math     = global.math
local next     = global.next

local Settings = module(...)

local MAX_ERRORS = 3
local KEY_PATTERN = "^%a[%w_]*$"
local TYPES = { number = true, choice = true, boolean = true }
local FIELD_KEYS = { key = true, type = true, default = true, min = true, max = true, options = true, help = true }
local SAVED_KEY = "_settings"          -- the key in tData.BEAST
local COPY_HEADER = "BEAST settings "  -- what Copy writes before "<owner>: "

Settings.MAX_ERRORS = MAX_ERRORS
Settings.OWNER = "BEAST"

-- BEAST's own settings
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
St.tSaved = St.tSaved or {}            -- owner ("BEAST" or a mod's name) -> its saved text

local log = global.require("BEAST.Log").Append
local need = global.require("BEAST.Modules").Loader()

local function isNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Check a value for this setting. Returns it, limited to min and max, or nil and the reason.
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

-- Check one declared setting. Returns BEAST's copy of it, or nil and the reason.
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

-- Check a mod's settings field. Returns the settings, or nil and the reason.
-- A table that isn't a plain list is refused, because some of it would be ignored silently.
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

-- Whether BEAST dropped or skipped this owner's mod. Its settings aren't shown or changed then.
local function gone(tOwner)
	local tRec = tOwner.tRec
	return tRec ~= nil and (tRec.bDropped == true or tRec.sStatus == "skipped")
end

-- Add BEAST's own settings, once
if St.tOwners[Settings.OWNER] == nil then
	local tFields = {}
	for i, f in ipairs(BEAST_FIELDS) do
		tFields[i] = checkField(f, {})
	end
	addOwner(Settings.OWNER, tFields)
end

-- Add a mod's settings, with their defaults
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

-- Change a value, for the settings page. Returns true, or nil and the reason.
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

-- Add a listener of tRec's mod for sOwner's settings. Returns the function that removes it, or
-- false.
local function listen(tRec, sOwner, fn)
	if tRec.bDropped then
		return false
	end
	if type(fn) ~= "function" then
		log("warn", tRec.sName, "OnChange needs a function, not a " .. type(fn))
		return false
	end
	-- Drop the removed listeners, and find out if this one is already there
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

-- { Get, OnChange } for sOwner's settings, for a mod's handle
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

-- Add handle.beastSettings and handle.settings
Settings.Handle = function(tRec, tHandle)
	tHandle.beastSettings = reader(tRec, Settings.OWNER)
	if tRec.tSettings ~= nil then
		tHandle.settings = reader(tRec, tRec.sName)
	end
end

-- Every owner's settings and values, for the pages. BEAST's come first. Includes mods whose
-- overlay is still loading, but not those that were dropped or skipped.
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

-- Saving, and the settings page

-- A value as text. In a choice, %, ;, CR and LF are escaped.
local function valueText(tField, v)
	if tField.type == "number" then
		if v == math.floor(v) and v > -1e15 and v < 1e15 then
			return string.format("%d", v)
		end
		return string.format("%.6g", v)
	elseif tField.type == "boolean" then
		return v and "true" or "false"
	end
	return (string.gsub(v, "[%%;\r\n]", function(c) return string.format("%%%02X", string.byte(c)) end))
end

local function textValue(tField, s)
	if tField.type == "number" then
		return global.tonumber(s)
	elseif tField.type == "boolean" then
		if s == "true" then
			return true
		elseif s == "false" then
			return false
		end
		return nil
	end
	return (string.gsub(s, "%%(%x%x)", function(h) return string.char(global.tonumber(h, 16)) end))
end

-- An owner's values as "key=value; key=value": one line, so it can be pasted into a text box
local function linesOf(tOwner)
	local t = {}
	for _, f in ipairs(tOwner.tFields) do
		t[#t + 1] = f.key .. "=" .. valueText(f, tOwner.tValues[f.key])
	end
	return table.concat(t, "; ")
end

local function allDefault(tOwner)
	for _, f in ipairs(tOwner.tFields) do
		if tOwner.tValues[f.key] ~= f.default then
			return false
		end
	end
	return true
end

-- Set an owner's values from such text. Parts can also be split by line ends. Returns how many
-- were taken, and the keys that weren't.
local function applyLines(sOwner, tOwner, sText, bQuiet)
	local nTaken, tLeft = 0, {}
	for sLine in string.gmatch(sText .. ";", "([^;\r\n]*)[;\r\n]") do
		sLine = string.match(sLine, "^%s*(.-)%s*$")
		local sKey, sValue = string.match(sLine, "^([^=]+)=(.*)$")
		if sKey ~= nil then
			local f = fieldOf(sOwner, sKey)
			local v = f and textValue(f, sValue)
			local vFit = nil
			if v ~= nil then
				vFit = fit(f, v)
			end
			if vFit == nil then
				tLeft[#tLeft + 1] = sKey
			else
				nTaken = nTaken + 1
				if tOwner.tValues[sKey] ~= vFit then
					tOwner.tValues[sKey] = vFit
					if not bQuiet then
						log("info", sOwner, "setting " .. sKey .. " = " .. tostring(vFit))
					end
					tell(sOwner, sKey, vFit)
				end
			end
		end
	end
	return nTaken, tLeft
end

local function dirty()
	St.bDirty = true
	local Store = need("BEAST.Store")
	if Store ~= nil and Store.Changed ~= nil then
		Store.Changed()
	end
end

-- Whether values have changed since the last save
Settings.Dirty = function()
	return St.bDirty == true
end

-- Read the saved values. A value that BEAST can't use stays at its default.
Settings.Load = function(tArea)
	St.tSaved = {}
	-- Back to the defaults first, or values of the previous profile would stay
	for _, sOwner in ipairs(St.tOrder) do
		local tOwner = St.tOwners[sOwner]
		if not gone(tOwner) then
			for _, f in ipairs(tOwner.tFields) do
				if tOwner.tValues[f.key] ~= f.default then
					tOwner.tValues[f.key] = f.default
					tell(sOwner, f.key, f.default)
				end
			end
		end
	end
	St.bDirty = false
	local tSaved = type(tArea) == "table" and tArea[SAVED_KEY] or nil
	if tSaved == nil then
		return
	end
	if type(tSaved) ~= "table" then
		log("error", "BEAST", "settings: the profile's " .. SAVED_KEY .. " is a " .. type(tSaved) .. "; left alone, defaults kept")
		return
	end
	local nOwners = 0
	for sOwner, sText in pairs(tSaved) do
		if type(sOwner) == "string" and type(sText) == "string" then
			St.tSaved[sOwner] = sText
			local tOwner = St.tOwners[sOwner]
			if tOwner ~= nil and not gone(tOwner) then
				nOwners = nOwners + 1
				local _, tLeft = applyLines(sOwner, tOwner, sText, true)
				if #tLeft > 0 then
					log("warn", sOwner, "saved settings BEAST can't take, defaults kept: " .. table.concat(tLeft, ", "))
				end
			end
		end
	end
	log("info", "BEAST", "settings: saved values read for " .. nOwners .. " owners")
end

-- Write the values for the save
Settings.SaveInto = function(tArea)
	local tOut = {}
	-- Keep the text of mods that aren't running now, for when they come back
	for sOwner, sText in pairs(St.tSaved or {}) do
		local tOwner = St.tOwners[sOwner]
		if tOwner == nil or gone(tOwner) then
			tOut[sOwner] = sText
		end
	end
	for _, sOwner in ipairs(St.tOrder) do
		local tOwner = St.tOwners[sOwner]
		if not gone(tOwner) and not allDefault(tOwner) then
			tOut[sOwner] = linesOf(tOwner)
		end
	end
	St.tSaved = {}
	for k, v in pairs(tOut) do
		St.tSaved[k] = v
	end
	tArea[SAVED_KEY] = next(tOut) ~= nil and tOut or nil
	St.bDirty = false
end

-- What Copy puts on the clipboard: "BEAST settings <owner>: key=value; ..."
Settings.Text = function(sOwner)
	local tOwner = St.tOwners[sOwner]
	if tOwner == nil or gone(tOwner) then
		return nil, "no settings for " .. tostring(sOwner)
	end
	return COPY_HEADER .. sOwner .. ": " .. linesOf(tOwner)
end

-- Paste: take values from Copy's text, with or without its header. Returns how many, and the keys
-- that weren't taken, or nil and the reason.
Settings.Apply = function(sOwner, sText)
	local tOwner = St.tOwners[sOwner]
	if tOwner == nil or gone(tOwner) then
		return nil, "no settings for " .. tostring(sOwner)
	end
	if type(sText) ~= "string" then
		return nil, "nothing to paste"
	end
	local sHead, sRest = string.match(sText, "^%s*" .. COPY_HEADER .. "([%w_]+):(.*)$")
	if sHead ~= nil then
		if sHead ~= sOwner then
			return nil, "these are " .. sHead .. "'s settings, not " .. sOwner .. "'s"
		end
		sText = sRest
	end
	local nTaken, tLeft = applyLines(sOwner, tOwner, sText, false)
	if nTaken == 0 then
		return nil, "no setting of " .. sOwner .. "'s in the text"
	end
	dirty()
	return nTaken, tLeft
end

-- Put every value back to its default
Settings.Forget = function(sOwner)
	local tOwner = St.tOwners[sOwner]
	if tOwner == nil or gone(tOwner) then
		return nil, "no settings for " .. tostring(sOwner)
	end
	for _, f in ipairs(tOwner.tFields) do
		if tOwner.tValues[f.key] ~= f.default then
			tOwner.tValues[f.key] = f.default
			tell(sOwner, f.key, f.default)
		end
	end
	log("info", sOwner, "settings forgotten: back to their defaults")
	dirty()
	return true
end

local function copyToClipboard(sText)
	local bOk, sErr = pcall(function() global.api.input.CopyToClipboard(sText) end)
	return bOk, sErr
end

-- Handle the settings page's events:
--   BEAST_SettingsSet     owner<TAB>key<TAB>value
--   BEAST_SettingsCopy    owner
--   BEAST_SettingsPaste   owner<TAB>text
--   BEAST_SettingsForget  owner
-- The hub page gets BEAST_SettingsDone { owner, op, ok, why } back.
Settings.PageEvent = function(sEvent, v)
	if type(v) ~= "string" then
		return
	end
	local sOwner, sRest = string.match(v, "^([^\t]*)\t?(.*)$")
	local bOk, sWhy = nil, nil
	if sEvent == "BEAST_SettingsSet" then
		local sKey, sValue = string.match(sRest, "^([^\t]*)\t(.*)$")
		local f = sKey and fieldOf(sOwner, sKey)
		local vValue = f and textValue(f, sValue)
		if vValue == nil then
			bOk, sWhy = nil, "setting " .. tostring(sKey) .. " can't take " .. tostring(sValue)
		else
			local vBefore = Settings.Get(sOwner, sKey)
			bOk, sWhy = Settings.Set(sOwner, sKey, vValue)
			-- Only save if the value changed
			if bOk and Settings.Get(sOwner, sKey) ~= vBefore then
				dirty()
			end
		end
	elseif sEvent == "BEAST_SettingsCopy" then
		local sText
		sText, sWhy = Settings.Text(sOwner)
		if sText ~= nil then
			bOk, sWhy = copyToClipboard(sText)
			sWhy = not bOk and ("the clipboard: " .. tostring(sWhy)) or nil
		end
	elseif sEvent == "BEAST_SettingsPaste" then
		local nTaken, vLeft = Settings.Apply(sOwner, sRest)
		bOk = nTaken ~= nil
		if not bOk then
			sWhy = vLeft
		elseif #vLeft > 0 then
			sWhy = "left out: " .. table.concat(vLeft, ", ")
		end
	elseif sEvent == "BEAST_SettingsForget" then
		bOk, sWhy = Settings.Forget(sOwner)
	else
		return
	end
	if not bOk and sWhy then
		log("warn", sOwner, "settings page: " .. sEvent .. ": " .. tostring(sWhy))
	end
	local Swap = need("BEAST.Swap")
	if Swap ~= nil and Swap.BroadcastTo ~= nil then
		pcall(Swap.BroadcastTo, "hub", "BEAST_SettingsDone", { owner = sOwner, op = string.gsub(sEvent, "^BEAST_Settings", ""), ok = bOk and true or false, why = sWhy })
	end
end

-- For the tests
Settings.State = function()
	local nListeners = 0
	for _, t in ipairs(St.tListeners) do
		if not t.bRemoved then
			nListeners = nListeners + 1
		end
	end
	return { tOrder = St.tOrder, nListeners = nListeners }
end
