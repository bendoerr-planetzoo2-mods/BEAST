-----------------------------------------------------------------------
--  Database.FrameWatchLuaDatabase  (session S10, experiment X16)
--
--  X16: what does a page refresh cost with mods on it? (docs/2026-12-01
--  Initial Spec.md 5.4c, X16.) FrameWatch times every game frame and
--  names the screen it belongs to, so the same list of actions can be
--  timed with no mods and with PZ2QoL.
--
--  It is Lua only: no page, no overlay, no lab. It runs beside PZ2QoL
--  and PZ2Guardian, which take the hub and park pages (the lab can't).
--  A Lua frame's interval is the whole game frame, page work included:
--  in S9 a 147 ms page read went with a 170 ms longest Lua frame. If page
--  work ran off the main thread, these numbers would understate it.
--    - the frame: a wrapper on Game.GameScript's OnAdvance (empty; the
--      game calls it every frame in every place, spec 2.37, 2.49);
--      PZ2QoL doesn't wrap it
--    - the screen: a wrapper on the ModeHelper class's Advance, which
--      every world's mode helper calls each frame (objects look their
--      methods up on the class at call time, 2.52); it reads the
--      helper's current mode name (HubAnimalStorage, ...). PZ2QoL wraps
--      ModeHelper's SetModes, not Advance
--  Both wrappers record in a pcall and call the game's original outside
--  any pcall, unchanged.
--
--  Results go to the clipboard as text (api.input.CopyToClipboard) when
--  the world changes and at the quit (the pack's Shutdown hook), never
--  in between, so screenshots taken during play are not overwritten.
--  The frame after a copy is left out of the numbers (counted apart).
--
--  Writes nothing to saves or the profile. Uninstall: delete
--  Win64\ovldata\FrameWatch while the game is closed.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local pairs    = global.pairs
local string   = global.string
local table    = global.table
local math     = global.math

-- After module(...), bare global names resolve in the module table, not
-- _G (spec 2.56): every global this file uses is a local above. A Lua
-- error at this file's top level crashes the game at start-up (2.55).
local Pack = module(...)

local VERSION     = "0.1.0"
local SPIKE_MS    = 50       -- frames this long are listed one by one
local SPIKES_MAX  = 400      -- the newest are kept
local TIMELINE_MAX = 300
local CHECK_EVERY = 2        -- seconds between checks for a replaced module table
local SCRIPT_KEY  = "game.gamescript"
local MODE_KEY    = "gamehelpers.modehelper"

-- Kept in a global table: a module file can run more than once during
-- start-up (spec 2.46), and a second run must not start over.
local S = global.FrameWatchState
if type(S) ~= "table" then
	S = { nFileRuns = 0, bEntryAdded = false, bSetup = false, tWrapped = {}, tHooks = {},
		tScreens = {}, tOrder = {}, tTimeline = {}, nTimelineDropped = 0, tSpikes = {}, nSpikesDropped = 0,
		tModesNow = {}, sModes = "", sWorld = nil, sLabel = nil, nLabelSince = 0,
		tLastTick = nil, nFrames = 0, bSkipNext = false, nSkipped = 0, nCopies = 0, nCopyMax = 0,
		sLastCopy = "none", nChecked = 0 }
	global.FrameWatchState = S
end
S.nFileRuns = S.nFileRuns + 1

-----------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------
local function now()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	return (bOk and type(n) == "number") and n or 0
end

local function perfNow()
	local bOk, t = pcall(function() return api.time.GetPerformanceTimer() end)
	return bOk and t or nil
end

-- milliseconds from tFrom to tTo (performance timer values)
local function perfDiffMs(tTo, tFrom)
	if tTo == nil or tFrom == nil then
		return 0
	end
	local bOk, n = pcall(function()
		return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(tTo, tFrom))
	end)
	return (bOk and type(n) == "number") and n or 0
end

local function worldName()
	local bOk, s = pcall(function() return api.world.GetCurrent() end)
	return bOk and tostring(s) or "?"
end

local function clean(v, nMax)
	local s = (string.gsub(tostring(v == nil and "" or v), "[^\32-\126]", "?"))
	if #s > nMax then
		s = string.sub(s, 1, nMax) .. "~"
	end
	return s
end

-----------------------------------------------------------------------
-- The numbers: one row per screen, the screen changes, the long frames
-----------------------------------------------------------------------
local function screen(sLabel)
	local t = S.tScreens[sLabel]
	if t == nil then
		t = { nVisits = 0, nFrames = 0, nSum = 0, nMax = 0, n33 = 0, n50 = 0, n100 = 0 }
		S.tScreens[sLabel] = t
		S.tOrder[#S.tOrder + 1] = sLabel
	end
	return t
end

local function push(tList, tItem, nMax, sDropped)
	tList[#tList + 1] = tItem
	if #tList > nMax then
		table.remove(tList, 1)
		S[sDropped] = S[sDropped] + 1
	end
end

-- the mode names the helpers advanced since the last frame; kept per
-- world until another set comes, so a frame without them keeps the label
local function modesNow(sWorld)
	local tNames = {}
	for sName in pairs(S.tModesNow) do
		tNames[#tNames + 1] = sName
	end
	S.tModesNow = {}
	if sWorld ~= S.sWorld then
		S.sModes = ""
	end
	if #tNames > 0 then
		table.sort(tNames)
		S.sModes = clean(table.concat(tNames, "+"), 120)
	end
	return S.sModes
end

local copyReport

local function onFrame()
	local tNow = perfNow()
	local nMs = S.tLastTick ~= nil and perfDiffMs(tNow, S.tLastTick) or nil
	S.tLastTick = tNow
	S.nFrames = S.nFrames + 1
	local nNow = now()
	local sWorld = worldName()
	local sModes = modesNow(sWorld)
	local sLabel = sWorld .. (sModes ~= "" and (" / " .. sModes) or "")
	local sOldWorld = S.sWorld
	S.sWorld = sWorld
	if sLabel ~= S.sLabel then
		S.sLabel = sLabel
		S.nLabelSince = nNow
		screen(sLabel).nVisits = screen(sLabel).nVisits + 1
		push(S.tTimeline, { nNow, sLabel }, TIMELINE_MAX, "nTimelineDropped")
	end
	if nMs ~= nil then
		if S.bSkipNext then
			S.bSkipNext = false
			S.nSkipped = S.nSkipped + 1
		else
			local t = screen(sLabel)
			t.nFrames = t.nFrames + 1
			t.nSum = t.nSum + nMs
			if nMs > t.nMax then
				t.nMax = nMs
			end
			if nMs > 33 then
				t.n33 = t.n33 + 1
			end
			if nMs > 50 then
				t.n50 = t.n50 + 1
			end
			if nMs > 100 then
				t.n100 = t.n100 + 1
			end
			if nMs >= SPIKE_MS then
				push(S.tSpikes, { nNow, nMs, sLabel, nNow - S.nLabelSince }, SPIKES_MAX, "nSpikesDropped")
			end
		end
	end
	if sOldWorld ~= nil and sOldWorld ~= sWorld then
		copyReport("world " .. sOldWorld .. " -> " .. sWorld)
	end
end

-----------------------------------------------------------------------
-- The report, as text for the clipboard
-----------------------------------------------------------------------
local function packList()
	local bOk, tNames = pcall(api.content.GetLoadedContentPackDebugNames)
	if not bOk or type(tNames) ~= "table" then
		return "unknown"
	end
	local tMods = {}
	for _, vName in ipairs(tNames) do
		local sName = tostring(vName)
		if not string.find(sName, "^Content") and sName ~= "GameMain" then
			tMods[#tMods + 1] = sName
		end
	end
	return #tMods > 0 and table.concat(tMods, ", ") or "none"
end

local function reportText(sReason)
	local tLines = {
		string.format("FrameWatch %s (X16) | copy #%d at %.1f s: %s | %d frames timed, %d skipped (copy frames)",
			VERSION, S.nCopies + 1, now(), sReason, S.nFrames, S.nSkipped),
		"mods: " .. packList(),
		"hooks: " .. (#S.tHooks > 0 and table.concat(S.tHooks, "; ") or "none"),
		"",
		"screens (first seen first) | visits | frames | mean ms | longest ms | >33 | >50 | >100",
	}
	for _, sLabel in ipairs(S.tOrder) do
		local t = S.tScreens[sLabel]
		tLines[#tLines + 1] = string.format("%s | %d | %d | %.1f | %.0f | %d | %d | %d", sLabel, t.nVisits, t.nFrames,
			t.nFrames > 0 and t.nSum / t.nFrames or 0, t.nMax, t.n33, t.n50, t.n100)
	end
	tLines[#tLines + 1] = ""
	tLines[#tLines + 1] = "screen changes (game time s | screen)" .. (S.nTimelineDropped > 0 and (" | " .. S.nTimelineDropped .. " older dropped") or "")
	for _, e in ipairs(S.tTimeline) do
		tLines[#tLines + 1] = string.format("%.1f | %s", e[1], e[2])
	end
	tLines[#tLines + 1] = ""
	tLines[#tLines + 1] = "frames of " .. SPIKE_MS .. " ms or more (game time s | ms | screen | s since the screen began)"
		.. (S.nSpikesDropped > 0 and (" | " .. S.nSpikesDropped .. " older dropped") or "")
	for _, e in ipairs(S.tSpikes) do
		tLines[#tLines + 1] = string.format("%.1f | %.0f | %s | +%.1f", e[1], e[2], e[3], e[4])
	end
	tLines[#tLines + 1] = ""
	tLines[#tLines + 1] = string.format("copies: %d before this one (last: %s); longest copy %.1f ms; file ran %d time(s)",
		S.nCopies, S.sLastCopy, S.nCopyMax, S.nFileRuns)
	return table.concat(tLines, "\n") .. "\n"
end

copyReport = function(sReason)
	local tStart = perfNow()
	local bOk = pcall(function() api.input.CopyToClipboard(reportText(sReason)) end)
	local nMs = perfDiffMs(perfNow(), tStart)
	S.nCopies = S.nCopies + 1
	S.sLastCopy = string.format("%.1f s, %s%s", now(), sReason, bOk and "" or " (failed)")
	if nMs > S.nCopyMax then
		S.nCopyMax = nMs
	end
	-- the frame this copy ran in is measured at the next tick: leave it out
	S.bSkipNext = true
end

-----------------------------------------------------------------------
-- The wrappers: each new module table once (a table can be replaced
-- during start-up, 2.57); record in a pcall, call the original outside
-----------------------------------------------------------------------
local function noteMode(oHelper)
	local s = oHelper:GetCurrentModeName()
	if type(s) == "string" and s ~= "" then
		S.tModesNow[s] = true
	end
end

local function wrapScript(t, sWhen)
	local fn = t.OnAdvance
	if type(fn) ~= "function" then
		return false
	end
	t.OnAdvance = function(...)
		pcall(onFrame)
		return fn(...)
	end
	S.tHooks[#S.tHooks + 1] = string.format("OnAdvance wrapped (%s, %.1f s)", sWhen, now())
	return true
end

local function wrapModes(t, sWhen)
	local fn = t.Advance
	if type(fn) ~= "function" or type(t.GetCurrentModeName) ~= "function" then
		return false
	end
	t.Advance = function(self, ...)
		pcall(noteMode, self)
		return fn(self, ...)
	end
	S.tHooks[#S.tHooks + 1] = string.format("ModeHelper.Advance wrapped (%s, %.1f s)", sWhen, now())
	return true
end

local function hook(sWhen)
	local tScript = global.package.loaded[SCRIPT_KEY]
	if type(tScript) == "table" and not S.tWrapped[tScript] then
		S.tWrapped[tScript] = wrapScript(tScript, sWhen)
	end
	local tModes = global.package.loaded[MODE_KEY]
	if type(tModes) == "table" and not S.tWrapped[tModes] then
		S.tWrapped[tModes] = wrapModes(tModes, sWhen)
	end
end

-- From the frame wrapper: look for replaced tables every few seconds
local fnFrame = onFrame
onFrame = function()
	fnFrame()
	local nNow = now()
	if nNow - S.nChecked >= CHECK_EVERY then
		S.nChecked = nNow
		hook("checked again")
	end
end

-----------------------------------------------------------------------
-- Registration: a small entry in the game's hook list (spec 4.1) with
-- Setup (after every pack has joined, 2.35) and Shutdown (the quit)
-----------------------------------------------------------------------
pcall(hook, "at load")

local Entry = {
	Setup = function()
		if S.bSetup then
			return
		end
		S.bSetup = true
		pcall(hook, "at Setup")
		pcall(copyReport, "Setup (FrameWatch is running)")
	end,
	Shutdown = function()
		pcall(copyReport, "quit: Shutdown hook")
	end,
}

Pack.AddContentToCall = function(tContentToCall)
	if S.bEntryAdded then
		return
	end
	S.bEntryAdded = true
	pcall(table.insert, tContentToCall, Entry)
end
