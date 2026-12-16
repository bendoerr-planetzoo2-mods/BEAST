-- BEAST.StoreText: write a mod's table as text for BEAST.Store, and read it back.
--
-- The same table always gives the same text, so that its checksum stays the same.
-- Example: {1=10,2=2.5,"name"="Fola","sub"={"on"=true}}
--
-- keys      numbers first, in order, then strings in byte order (table.sort can't compare a
--           number with a string)
-- integers  written in full, so the game's 64-bit ids stay exact
-- floats    9 digits, enough for the game's 32-bit floats. 3.0 is written as 3.0, because 3
--           would come back as an integer
-- strings   in double quotes. \ and " become \\ and \", and a byte outside printable ASCII becomes
--           \ and its code in three digits
--
-- Not possible: keys that aren't numbers or strings, values that aren't numbers, strings, booleans
-- or tables, NaN, infinity, a table inside itself, and tables nested deeper than MAX_DEPTH. A
-- table that appears twice is written twice.

local global   = _G
local pcall    = global.pcall
local error    = global.error
local type     = global.type
local tostring = global.tostring
local tonumber = global.tonumber
local pairs    = global.pairs
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table
local math     = global.math

local StoreText = module(...)

local MAX_DEPTH = 32       -- levels of nested tables
local CHUNK     = 4000     -- bytes the checksum reads at a time

StoreText.MAX_DEPTH = MAX_DEPTH

-- math.type is in Lua 5.3, which the game seems to use. This is for a game without it.
local mathType = math.type or function(x)
	if x == math.floor(x) and x >= -2 ^ 53 and x <= 2 ^ 53 then
		return "integer"
	end
	return "float"
end

-- Throw the reason why a table or text is refused. why() can tell it from a bug in this file.
local function fail(sWhy)
	error({ sBEASTWhy = sWhy }, 0)
end

local function why(e)
	if type(e) == "table" and type(e.sBEASTWhy) == "string" then
		return e.sBEASTWhy
	end
	return "BEAST's store text failed: " .. tostring(e)
end

local function escapeByte(c)
	if c == "\\" then
		return "\\\\"
	elseif c == "\"" then
		return "\\\""
	end
	return string.format("\\%03d", string.byte(c))
end

local function quote(s)
	return "\"" .. (string.gsub(s, "[%c\\\"\127-\255]", escapeByte)) .. "\""
end

-- A number as text, or nil and the reason
local function numberText(n)
	if n ~= n then
		return nil, "NaN can't be stored"
	end
	if n == math.huge or n == -math.huge then
		return nil, "an infinite number can't be stored"
	end
	if mathType(n) == "integer" then
		return string.format("%d", n)
	end
	local s = string.format("%.9g", n)
	if string.find(s, "^%-?%d+$") then
		s = s .. ".0"
	end
	return s
end

local function at(tPath)
	return #tPath > 0 and (" (at " .. table.concat(tPath, ".") .. ")") or ""
end

local writeValue

local function writeTable(t, tOut, tOnPath, tPath, nDepth)
	if tOnPath[t] then
		fail("a table inside itself" .. at(tPath))
	end
	if nDepth >= MAX_DEPTH then
		fail("tables nested deeper than " .. MAX_DEPTH .. at(tPath))
	end
	tOnPath[t] = true
	local tNum, tStr = {}, {}
	for k in pairs(t) do
		local sType = type(k)
		if sType == "number" then
			tNum[#tNum + 1] = k
		elseif sType == "string" then
			tStr[#tStr + 1] = k
		else
			fail("a key that is a " .. sType .. at(tPath) .. "; keys must be strings or numbers")
		end
	end
	table.sort(tNum)
	table.sort(tStr)
	tOut[#tOut + 1] = "{"
	local nEntries = 0
	local function entry(k, sKey)
		if nEntries > 0 then
			tOut[#tOut + 1] = ","
		end
		nEntries = nEntries + 1
		tOut[#tOut + 1] = sKey
		tOut[#tOut + 1] = "="
		tPath[#tPath + 1] = tostring(k)
		writeValue(t[k], tOut, tOnPath, tPath, nDepth + 1)
		tPath[#tPath] = nil
	end
	for _, k in ipairs(tNum) do
		local sKey, sWhy = numberText(k)
		if sKey == nil then
			fail(sWhy .. " as a key" .. at(tPath))
		end
		entry(k, sKey)
	end
	for _, k in ipairs(tStr) do
		entry(k, quote(k))
	end
	tOut[#tOut + 1] = "}"
	tOnPath[t] = nil
end

writeValue = function(v, tOut, tOnPath, tPath, nDepth)
	local sType = type(v)
	if sType == "string" then
		tOut[#tOut + 1] = quote(v)
	elseif sType == "number" then
		local s, sWhy = numberText(v)
		if s == nil then
			fail(sWhy .. at(tPath))
		end
		tOut[#tOut + 1] = s
	elseif sType == "boolean" then
		tOut[#tOut + 1] = v and "true" or "false"
	elseif sType == "table" then
		writeTable(v, tOut, tOnPath, tPath, nDepth)
	else
		fail("a " .. sType .. " can't be stored" .. at(tPath))
	end
end

-- A table as text, or nil and the reason
StoreText.Serialise = function(t)
	if type(t) ~= "table" then
		return nil, "a store slot holds a table, not a " .. type(t)
	end
	local tOut = {}
	local bOk, e = pcall(writeTable, t, tOut, {}, {}, 0)
	if not bOk then
		return nil, why(e)
	end
	return table.concat(tOut)
end

-- Reading accepts the keys in any order, because js/beast/storecore.js writes them unsorted

local readValue

local function readString(s, i)
	-- s:byte(i) is the opening quote
	local tParts = {}
	local j = i + 1
	while true do
		local k = string.find(s, "[\\\"]", j)
		if k == nil then
			fail("a string that never ends, from character " .. i)
		end
		tParts[#tParts + 1] = string.sub(s, j, k - 1)
		if string.byte(s, k) == 34 then -- "
			return table.concat(tParts), k + 1
		end
		local c = string.sub(s, k + 1, k + 1)
		if c == "\\" or c == "\"" then
			tParts[#tParts + 1] = c
			j = k + 2
		else
			local sDigits = string.match(s, "^%d%d%d", k + 1)
			local n = sDigits and tonumber(sDigits) or nil
			if n == nil or n > 255 then
				fail("a bad escape at character " .. k)
			end
			tParts[#tParts + 1] = string.char(n)
			j = k + 4
		end
	end
end

local function readNumber(s, i)
	local sNum = string.match(s, "^%-?[%d%.]+[eE]?[%+%-]?%d*", i)
	if sNum == nil then
		fail("a bad value at character " .. i)
	end
	local n = tonumber(sNum)
	if n == nil then
		fail("a bad number \"" .. sNum .. "\" at character " .. i)
	end
	-- Without a ., e or E it was an integer. If it didn't come back as one, it was too big.
	if string.find(sNum, "^%-?%d+$") and mathType(n) ~= "integer" then
		fail("an integer too big to read back exactly at character " .. i)
	end
	return n, i + #sNum
end

local function readTable(s, i, nDepth)
	-- s:byte(i) is {
	if nDepth >= MAX_DEPTH then
		fail("tables nested deeper than " .. MAX_DEPTH .. " at character " .. i)
	end
	local t = {}
	local j = i + 1
	if string.byte(s, j) == 125 then -- }
		return t, j + 1
	end
	while true do
		local k
		local c = string.byte(s, j)
		if c == 34 then
			k, j = readString(s, j)
		else
			k, j = readNumber(s, j)
		end
		if string.byte(s, j) ~= 61 then -- =
			fail("= expected at character " .. j)
		end
		if t[k] ~= nil then
			fail("a key twice at character " .. j)
		end
		t[k], j = readValue(s, j + 1, nDepth + 1)
		c = string.byte(s, j)
		if c == 125 then
			return t, j + 1
		elseif c ~= 44 then -- ,
			fail(", or } expected at character " .. j)
		end
		j = j + 1
	end
end

readValue = function(s, i, nDepth)
	local c = string.byte(s, i)
	if c == nil then
		fail("the text ends where a value should be")
	elseif c == 123 then -- {
		return readTable(s, i, nDepth)
	elseif c == 34 then
		return readString(s, i)
	elseif string.sub(s, i, i + 3) == "true" then
		return true, i + 4
	elseif string.sub(s, i, i + 4) == "false" then
		return false, i + 5
	end
	return readNumber(s, i)
end

-- The table in the text, or nil and the reason
StoreText.Parse = function(s)
	if type(s) ~= "string" then
		return nil, "the slot's text is a " .. type(s)
	end
	if string.byte(s, 1) ~= 123 then
		return nil, "the text doesn't start with {"
	end
	local bOk, t, j = pcall(readTable, s, 1, 0)
	if not bOk then
		return nil, why(t)
	end
	if j <= #s then
		return nil, "more text after the table, at character " .. j
	end
	return t
end

-- 32-bit FNV-1a, as 8 hex digits. It uses only integers, because the game's floats are 32-bit.
StoreText.Checksum = function(s)
	local h = 2166136261
	local nLen = #s
	for i = 1, nLen, CHUNK do
		local tBytes = { string.byte(s, i, math.min(i + CHUNK - 1, nLen)) }
		for k = 1, #tBytes do
			h = ((h ~ tBytes[k]) * 16777619) & 0xFFFFFFFF
		end
	end
	return string.format("%08x", h)
end
