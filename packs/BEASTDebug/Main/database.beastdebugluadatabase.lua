-- Database.BEASTDebugLuaDatabase: BEAST Debug, a panel for mod developers.
--
-- The panel shows BEAST's log, the loaded content packs, each mod's status and the profiler,
-- and copies all of it to the clipboard through Lua.
--
-- What the page sends, and what it gets back:
--   BEASTDebug_Get (number of the last log entry it has)
--       BEAST_Log { seq, dropped, entries, packs, mods, beast, debug, guard, fetch }
--   BEASTDebug_Copy
--       BEASTDebug_CopyResult (text)
--   BEASTDebug_CopyData: copy everything BEAST has saved for mods
--       BEASTDebug_CopyDataResult (text)
--   BEASTDebug_Profile ("on", "off", "reset" or "get")
--       BEAST_Profile { on, frames, mods, beast, hub, park, rows, more, open }
--
-- Writes nothing to saves. To uninstall, close the game and delete
-- Win64\ovldata\BEASTDebug.

local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local tonumber = global.tonumber
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table
local math     = global.math

local Database = module(...)

local VERSION  = "0.2.2"
local MAX_SEND = 200   -- log entries sent at once; older ones are left out
local MAX_ROWS = 40    -- profiler rows sent to the page. Copy has them all

local function beast(sName)
	local bOk, t = pcall(global.require, sName)
	return (bOk and type(t) == "table") and t or nil
end

local function packs()
	local bOk, t = pcall(function() return api.content.GetLoadedContentPackDebugNames() end)
	local tOut = {}
	if bOk and type(t) == "table" then
		for i, s in ipairs(t) do
			tOut[i] = tostring(s)
		end
	end
	return tOut
end

local function pageText(tPages)
	if type(tPages) ~= "table" then
		return ""
	end
	local t = {}
	for _, sWhere in ipairs({ "hub", "park" }) do
		if tPages[sWhere] ~= nil then
			t[#t + 1] = sWhere .. " " .. tostring(tPages[sWhere])
		end
	end
	return table.concat(t, ", ")
end

-- Each mod's hooks, with their call counts. A hook with 0 calls never ran.
local function hookTexts()
	local Dispatcher = beast("BEAST.Dispatcher")
	local tBy = {}
	if Dispatcher == nil or Dispatcher.Status == nil then
		return tBy
	end
	local bOk, tStatus = pcall(Dispatcher.Status)
	for _, target in ipairs(bOk and tStatus or {}) do
		for _, h in ipairs(target.tHooks) do
			tBy[h.sMod] = tBy[h.sMod] or {}
			table.insert(tBy[h.sMod], target.sName .. " " .. tostring(h.sForms) .. ": " .. tostring(h.nCalls) .. " calls"
				.. ((h.nErrors or 0) > 0 and (", " .. h.nErrors .. " errors") or "") .. (h.bOff and " (off)" or ""))
		end
	end
	return tBy
end

-- Every mod BEAST knows, with its status, pages, hooks, tick and saved data
local function mods()
	local Core = beast("BEAST.Core")
	local tOut = {}
	if Core == nil then
		return tOut
	end
	local tHooks = hookTexts()
	local Store = beast("BEAST.Store")
	for _, r in ipairs(Core.Mods()) do
		local t = r.tTick
		local sTick = t and (t.sWhere .. ", budget " .. t.nBudget .. " ms: " .. t.nCalls .. " calls, slowest "
			.. string.format("%.2f", t.nMaxMs) .. " ms, " .. t.nDeferred .. " waits" .. (t.nErrors > 0 and (", " .. t.nErrors .. " errors") or "")
			.. (t.bOff and " (off)" or "")) or ""
		-- The size and state of its saved data
		local sStore = ""
		if r.tStore ~= nil and Store ~= nil then
			local bOk, s = pcall(Store.Describe, r)
			sStore = bOk and s or ("?: " .. tostring(s))
		end
		tOut[#tOut + 1] = { name = r.sName, version = r.sVersion, status = r.sStatus, why = r.sWhy or "", pages = pageText(r.tPages),
			hooks = table.concat(tHooks[r.sName] or {}, "; "), tick = sTick, store = sStore }
	end
	for _, r in ipairs(Core.Skipped()) do
		tOut[#tOut + 1] = { name = r.sName, version = "", status = "skipped", why = r.sWhy or "", pages = "", hooks = "", store = "" }
	end
	return tOut
end

-- Whether BEAST.World lets park ticks run now, and why
local function guardText()
	local World = beast("BEAST.World")
	if World == nil or World.GuardText == nil then
		return ""
	end
	local bOk, s = pcall(World.GuardText)
	return bOk and tostring(s) or ""
end

-- What BEAST.ParkFetch has done, and its slowest frame
local function fetchText()
	local ParkFetch = beast("BEAST.ParkFetch")
	if ParkFetch == nil or ParkFetch.StateText == nil then
		return ""
	end
	local bOk, s = pcall(ParkFetch.StateText)
	return bOk and tostring(s) or ""
end

-- Everything the panel shows except the profiler, with the log entries after nAfter
local function answer(nAfter)
	local Log = beast("BEAST.Log")
	local Core = beast("BEAST.Core")
	local tAll, nDropped = {}, 0
	if Log ~= nil then
		tAll, nDropped = Log.ReadAll()
	end
	local tEntries = {}
	for _, e in ipairs(tAll) do
		if e.nSeq > nAfter then
			tEntries[#tEntries + 1] = { n = e.nSeq, t = e.nTime and string.format("%.2f", e.nTime) or "?",
				level = e.sLevel, source = e.sSource, text = e.sText }
		end
	end
	while #tEntries > MAX_SEND do
		table.remove(tEntries, 1)
	end
	return {
		beast = Core and Core.VERSION or "?",
		debug = VERSION,
		seq = Log and Log.Count() or 0,
		dropped = nDropped,
		entries = tEntries,
		packs = packs(),
		mods = mods(),
		guard = guardText(),
		fetch = fetchText(),
	}
end

-- Copy everything as text
local function copyText()
	local t = answer(0)
	-- The clock may give no time. Copy anyway.
	local bClock, nNow = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	local tLines = { "BEAST " .. t.beast .. ", BEAST Debug " .. VERSION .. ": copied at "
		.. ((bClock and type(nNow) == "number") and string.format("%.1f", nNow) or "?") .. " s" }
	tLines[#tLines + 1] = "Packs (" .. #t.packs .. "): " .. table.concat(t.packs, ", ")
	if t.guard ~= "" then
		tLines[#tLines + 1] = "Park guard: " .. string.gsub(t.guard, "^park guard: ", "")
	end
	if t.fetch ~= "" then
		tLines[#tLines + 1] = "Park fetch: " .. string.gsub(t.fetch, "^park fetch: ", "")
	end
	for _, m in ipairs(t.mods) do
		tLines[#tLines + 1] = "Mod " .. m.name .. " " .. m.version .. ": " .. m.status
			.. (m.why ~= "" and (" (" .. m.why .. ")") or "") .. (m.pages ~= "" and ("; pages: " .. m.pages) or "")
			.. ((m.hooks or "") ~= "" and ("; hooks: " .. m.hooks) or "")
			.. ((m.tick or "") ~= "" and ("; tick: " .. m.tick) or "")
			.. ((m.store or "") ~= "" and ("; store: " .. m.store) or "")
	end
	-- The whole log, not only the newest MAX_SEND
	local Log = beast("BEAST.Log")
	local tAll = Log and (Log.ReadAll()) or {}
	tLines[#tLines + 1] = "Log: " .. #tAll .. " entries" .. (t.dropped > 0 and (", " .. t.dropped .. " older ones dropped") or "")
	for _, e in ipairs(tAll) do
		tLines[#tLines + 1] = e.nSeq .. "\t" .. (e.nTime and string.format("%.2f", e.nTime) or "?") .. "\t" .. e.sLevel
			.. "\t" .. e.sSource .. "\t" .. e.sText
	end
	-- The profiler's report, if it has one
	local Profile = beast("BEAST.Profile")
	if Profile ~= nil and (Profile.IsOn() or #Profile.Report().tRows > 0) then
		for _, s in ipairs(Profile.Lines()) do
			tLines[#tLines + 1] = "Profile: " .. s
		end
	end
	local sText = table.concat(tLines, "\n")
	api.input.CopyToClipboard(sText)
	return "copied " .. (#tLines - 1) .. " lines (" .. #sText .. " characters)"
end

-- The profiler's report for the page: the slowest MAX_ROWS rows
local function profileAnswer()
	local Profile = beast("BEAST.Profile")
	if Profile == nil then
		return { on = false, missing = true, frames = 0, mods = 0, beast = 0, rows = {}, more = 0 }
	end
	local t = Profile.Report()
	local tRows = {}
	for i, r in ipairs(t.tRows) do
		if i > MAX_ROWS then
			break
		end
		tRows[i] = { mod = r.sMod, what = r.sWhat, calls = r.nCalls, perFrame = r.nPerFrame, ms = r.nMs, max = r.nMaxMs }
	end
	return { on = t.bOn, frames = t.nFrames, mods = t.nMods, beast = t.nBEAST, hub = t.tPages.hub, park = t.tPages.park,
		rows = tRows, more = math.max(0, #t.tRows - MAX_ROWS), open = t.nOpen or 0 }
end

-- Copy everything BEAST has saved for mods
local function copyData()
	local Store = beast("BEAST.Store")
	if Store == nil then
		return "no BEAST store to copy"
	end
	local sText = Store.DataText()
	api.input.CopyToClipboard(sText)
	return "copied BEAST data (" .. #sText .. " characters)"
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
	oView:AddEventListener("BEASTDebug_Get", 1, function(a, b)
		local nAfter = tonumber(eventArg(a, b)) or 0
		local bOk, t = pcall(answer, nAfter)
		if bOk then
			pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_Log", t)
		end
	end, oView)
	oView:AddEventListener("BEASTDebug_Copy", 1, function()
		local bOk, sResult = pcall(copyText)
		pcall(oView.TriggerEventAtNextAdvance, oView, "BEASTDebug_CopyResult", bOk and sResult or ("copy failed: " .. tostring(sResult)))
	end, oView)
	oView:AddEventListener("BEASTDebug_CopyData", 1, function()
		local bOk, sResult = pcall(copyData)
		pcall(oView.TriggerEventAtNextAdvance, oView, "BEASTDebug_CopyDataResult", bOk and sResult or ("copy failed: " .. tostring(sResult)))
	end, oView)
	oView:AddEventListener("BEASTDebug_Profile", 1, function(a, b)
		local sCmd = tostring(eventArg(a, b) or "get")
		local Profile = beast("BEAST.Profile")
		if Profile ~= nil then
			if sCmd == "on" then
				pcall(Profile.On)
			elseif sCmd == "off" then
				pcall(Profile.Off)
			elseif sCmd == "reset" then
				pcall(Profile.Reset)
			end
		end
		local bOk, t = pcall(profileAnswer)
		if bOk then
			pcall(oView.TriggerEventAtNextAdvance, oView, "BEAST_Profile", t)
		end
	end, oView)
end

-- Put only AddBEASTMod and AddBEASTHooks here: the game calls every function whose name it knows
local BEASTEntry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "BEASTDebug",
			version = VERSION,
			needsBEAST = "0.1",
			overlay = "BEASTDebug/UI/BEASTDebugUI",
			-- The hub page stays drawn over a park, so the panel works there too
			hub = { scripts = { "js/mods/beastdebug/panel.js" } },
			onPage = onPage,
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, BEASTEntry)
end
