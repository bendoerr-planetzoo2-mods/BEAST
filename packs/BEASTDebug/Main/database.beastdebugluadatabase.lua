-----------------------------------------------------------------------
--  Database.BEASTDebugLuaDatabase: BEAST Debug 0.2.2, BEAST's developer
--  pack (spec 4.8; phase 1 plan step 9; phase 2 step 8, the profiler).
--  Installed only while developing.
--
--  It registers with BEAST like any mod. Its page code (a small panel on
--  BEAST's hub and park pages, not a view: plan 3.5) shows BEAST's log,
--  every loaded content pack (GetLoadedContentPackDebugNames, 2.13) and
--  each mod's status, and copies all of it to the clipboard through Lua
--  (api.input.CopyToClipboard, as the lab's Copy results). Phase 1 has no
--  trace.log (Lua can't write files, plan 3.4) and no profiler (3.12).
--  Page events, registered once per view in onPage:
--   BEASTDebug_Get  (the last log number the page has) -> BEAST_Log
--                   { seq, dropped, entries, packs, mods, beast,
--                   guard, fetch }
--   BEASTDebug_Copy -> BEASTDebug_CopyResult (text)
--   BEASTDebug_CopyData -> BEASTDebug_CopyDataResult (text): Copy BEAST
--                   data, everything under tData.BEAST, set-aside copies
--                   included (phase 2 plan 3.5): the backup that matters most
--   BEASTDebug_Profile ("on" | "off" | "reset" | "get") -> BEAST_Profile
--                   { on, frames, mods, beast, hub, park, rows, more }:
--                   BEAST's profiler (BEAST.Profile, phase 2 step 8), each
--                   mod's hook and tick code per game frame, slowest first
--  Writes nothing to saves. Uninstall: delete Win64\ovldata\BEASTDebug
--  while the game is closed.
-----------------------------------------------------------------------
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
local MAX_SEND = 200   -- log entries in one answer; the page asks again for the rest
local MAX_ROWS = 40    -- profiler rows sent to the page (Copy has them all)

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

-- each mod's hooks on game functions, with their forms and call counts
-- (phase 2 plan step 1: a hook that never runs shows 0 calls, 2.40)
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

-- every mod BEAST knows: registered, ready, skipped (why), how each page went, and its hooks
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
		-- the store slot: its size, state and set-aside copies (plan 3.12)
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

-- BEAST's park guard (phase 4 plan 3.12): its last answer and what it stands on
local function guardText()
	local World = beast("BEAST.World")
	if World == nil or World.GuardText == nil then
		return ""
	end
	local bOk, s = pcall(World.GuardText)
	return bOk and tostring(s) or ""
end

-- BEAST's park animal fetch (phase 4 plan 5d E5): what it did and its
-- slowest frame
local function fetchText()
	local ParkFetch = beast("BEAST.ParkFetch")
	if ParkFetch == nil or ParkFetch.StateText == nil then
		return ""
	end
	local bOk, s = pcall(ParkFetch.StateText)
	return bOk and tostring(s) or ""
end

-- the log entries after nAfter (at most MAX_SEND, the newest kept)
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

-- everything as text, for the clipboard
local function copyText()
	local t = answer(0)
	-- the clock may give no time; the copy still works (as BEAST's own notice copy)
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
	-- the whole log, not only the last MAX_SEND
	local Log = beast("BEAST.Log")
	local tAll = Log and (Log.ReadAll()) or {}
	tLines[#tLines + 1] = "Log: " .. #tAll .. " entries" .. (t.dropped > 0 and (", " .. t.dropped .. " older ones dropped") or "")
	for _, e in ipairs(tAll) do
		tLines[#tLines + 1] = e.nSeq .. "\t" .. (e.nTime and string.format("%.2f", e.nTime) or "?") .. "\t" .. e.sLevel
			.. "\t" .. e.sSource .. "\t" .. e.sText
	end
	-- the profiler's report, when it has anything (phase 2 step 8)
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

-- the profiler's report for the page: the slowest MAX_ROWS rows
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

-- Copy BEAST data: everything under tData.BEAST as text (BEAST.Store)
local function copyData()
	local Store = beast("BEAST.Store")
	if Store == nil then
		return "no BEAST store to copy"
	end
	local sText = Store.DataText()
	api.input.CopyToClipboard(sText)
	return "copied BEAST data (" .. #sText .. " characters)"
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
	-- the profiler: on, off, reset, or just the report (phase 2 step 8)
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

-- only BEAST's names (spec 4.1): the game calls every hook it finds here
local BEASTEntry = {
	AddBEASTMod = function(fnAdd)
		fnAdd({
			name = "BEASTDebug",
			version = VERSION,
			needsBEAST = "0.1",
			overlay = "BEASTDebug/UI/BEASTDebugUI",
			-- hub page only: it stays drawn over a park, and panel clicks in a
			-- park arrive through it (spec 2.74)
			hub = { scripts = { "js/mods/beastdebug/panel.js" } },
			onPage = onPage,
		})
	end,
}

Database.AddContentToCall = function(tContentToCall)
	pcall(table.insert, tContentToCall, BEASTEntry)
end
