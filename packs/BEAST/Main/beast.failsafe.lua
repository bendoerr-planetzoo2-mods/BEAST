-----------------------------------------------------------------------
--  BEAST.FailSafe: BEAST-wide fail-safe and its notice (spec 4.18, 4.5;
--  phase 1 plan step 7, 3.13).
--
--  Named start-up stages:
--   (a) registration threw (Setup failed);
--   (b) BEAST's own overlay didn't map;
--   (c) the check page didn't answer within 180 yields;
--   (d) ViewWrapper missing or changed: BEAST's hook on its Load isn't
--       in place once the module has loaded;
--   (e) beast.js threw or never started: no "BEAST started" report within
--       E_ADVANCES game frames and E_SECONDS of the list push (page timers
--       barely run while a page loads, 2.53, so game frames and the game
--       clock are counted, not page time; frames only, E_NOCLOCK_ADVANCES,
--       if the clock gives no time).
--  Stages a-d leave the game's own launchers; after (e) the game's page
--  survives (beast.js is a separate module script) and later pages stay
--  the game's. Either way BEAST's mods are off for the rest of the run.
--
--  The notice (3.13): one game dialog per run, from Lua, through the
--  world's dialog stack (Interfaces.IDialogStack, as the start screen's
--  quit prompt does). Stages a-c come before any page exists, so it waits
--  until the hub page is ready (or FALLBACK_ADVANCES frames, for stage d,
--  when BEAST never sees the hub page). Conflicts (4.5) join it. Shown
--  from BEAST's frame watch, never from a view callback. If it can't be
--  shown, the log is the record.
--  The frame watch is a before-hook on Game.GameScript.OnAdvance, which
--  the game calls every frame (2.37, 2.49); it returns at once when
--  nothing is pending.
-----------------------------------------------------------------------
local global       = _G
local api          = global.api
local pcall        = global.pcall
local type         = global.type
local tostring     = global.tostring
local pairs        = global.pairs
local ipairs       = global.ipairs
local next         = global.next
local setmetatable = global.setmetatable
local string       = global.string
local table        = global.table

local FailSafe = module(...)

local E_ADVANCES        = 600   -- frames from the list push to "BEAST started" (10 s at 60 fps)
local E_SECONDS         = 20    -- and seconds: (e) needs both, frames against a stalled clock, seconds against a fast machine (review B)
local FALLBACK_ADVANCES = 1800  -- frames after boot to try the notice without a hub page
local SHOW_TRIES        = 300   -- frames to keep trying the dialog before logging that it failed
local WAIT_ADVANCES     = 36000 -- frames to wait for a world that can show a dialog (none in the intro, S19)
local WAIT_SECONDS      = 600   -- and seconds: given up only once both pass, whatever the frame rate (review C)
-- with no game clock, stage (e) and the wait count frames only, three times as many: without this a nil
-- clock would mean (e) never fires and the wait never gives up (Kitten's note on #17, #18)
local E_NOCLOCK_ADVANCES    = 3 * E_ADVANCES
local WAIT_NOCLOCK_ADVANCES = 3 * WAIT_ADVANCES
local NOTICE_HEADER     = "BEAST: mods are off"
local CONFLICT_HEADER   = "BEAST: another mod swaps a page"

FailSafe.E_ADVANCES = E_ADVANCES
FailSafe.E_SECONDS = E_SECONDS
FailSafe.FALLBACK_ADVANCES = FALLBACK_ADVANCES
FailSafe.SHOW_TRIES = SHOW_TRIES
FailSafe.WAIT_ADVANCES = WAIT_ADVANCES
FailSafe.WAIT_SECONDS = WAIT_SECONDS
FailSafe.E_NOCLOCK_ADVANCES = E_NOCLOCK_ADVANCES
FailSafe.WAIT_NOCLOCK_ADVANCES = WAIT_NOCLOCK_ADVANCES
FailSafe.NOTICE_HEADER = NOTICE_HEADER
FailSafe.CONFLICT_HEADER = CONFLICT_HEADER

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tFailSafe) ~= "table" then
	S.tFailSafe = {
		tStages = {},                                -- stage -> reason (first)
		tOrder = {},
		bModsOff = false,
		tNotice = {},                                -- lines waiting for the notice
		sNoticeState = "none",                       -- none | pending | shown | failed
		nShowTries = 0,
		bHubReady = false,
		nAdvances = 0,
		bViewWrapperChecked = false,
		tWatch = setmetatable({}, { __mode = "k" }), -- view -> { sWhere, nAdvances } after a push
	}
end
local F = S.tFailSafe

local Log = nil
local function log(sLevel, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or nil
	end
	if Log ~= nil then
		pcall(Log.Append, sLevel, "fail-safe", sText)
	end
end

-- BEAST's modules, looked up once: require is BEAST's own wrapper, which
-- re-checks every hooked module after each call, and the frame watch runs
-- every frame while it has work (Kitten on #22)
local tModules = {}
local function need(sName)
	local t = tModules[sName]
	if t ~= nil then
		return t or nil
	end
	local bOk, tLoaded = pcall(global.require, sName)
	if bOk and type(tLoaded) == "table" then
		tModules[sName] = tLoaded
		return tLoaded
	end
	-- a failed lookup is kept too (false): a broken install doesn't bring the
	-- per-frame require back (Kitten on #23)
	tModules[sName] = false
	return nil
end

local function addNotice(sLine)
	if F.sNoticeState == "shown" or F.sNoticeState == "failed" then
		log("info", "the notice was already " .. F.sNoticeState .. " this run; logged only: " .. sLine)
		return
	end
	F.tNotice[#F.tNotice + 1] = sLine
	F.sNoticeState = "pending"
end

-- a start-up stage failed: mods off for the run, logged, one notice
FailSafe.Stage = function(sStage, sWhy)
	if F.tStages[sStage] ~= nil then
		return
	end
	F.tStages[sStage] = tostring(sWhy)
	F.tOrder[#F.tOrder + 1] = sStage
	F.bModsOff = true
	log("error", "stage (" .. sStage .. "): " .. tostring(sWhy) .. ". BEAST's mods are off for this run; the game's pages stay")
	-- mods off means their hooks on game code too (4.18); BEAST's own stay
	local Dispatcher = need("BEAST.Dispatcher")
	if Dispatcher ~= nil and Dispatcher.SwitchOffMods ~= nil then
		pcall(Dispatcher.SwitchOffMods, "fail-safe stage (" .. sStage .. ")")
	end
	addNotice("(" .. sStage .. ") " .. tostring(sWhy))
end

-- another mod swaps a page BEAST serves (4.5): into the notice
FailSafe.Conflict = function(sWhere, sWhat)
	addNotice("the " .. sWhere .. " page: " .. tostring(sWhat))
end

FailSafe.ModsOff = function()
	return F.bModsOff
end

FailSafe.OnHubReady = function()
	F.bHubReady = true
end

-- after the list push: expect "BEAST started" from that view's beast.js (stage e)
local function now()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	return (bOk and type(n) == "number") and n or nil
end

-- the clock gave no time: said once a run (stage e and the notice's wait then count frames only)
local function noClock()
	if not F.bNoClockLogged then
		F.bNoClockLogged = true
		log("warn", "the game clock (api.time.GetTotalTimeUnscaled) gave no time: stage (e) counts " .. E_NOCLOCK_ADVANCES
			.. " frames only, and the notice's wait " .. WAIT_NOCLOCK_ADVANCES)
	end
end

FailSafe.Watch = function(oView, sWhere)
	F.tWatch[oView] = { sWhere = sWhere, nAdvances = 0, nStart = now() }
end

-- frames and seconds since the view's list push, while it is watched (logged
-- when "started" arrives, so sessions measure stage (e)'s margin)
FailSafe.SinceWatch = function(oView)
	local t = F.tWatch[oView]
	if t == nil then
		return nil, nil
	end
	local nNow = now()
	return t.nAdvances, (nNow and t.nStart) and (nNow - t.nStart) or nil
end

-- the game reads UI strings as text keys ("[Key]"). Plain text goes in its
-- literal key, "[STRING_LITERAL:Value=|text|]", as the game's own code does
-- (45 places). Bare text, and bare "|text|", came out as "Parse error in ..."
-- in S17 and S17b (runbook 8.5, 9.5). | [ ] { } can't be in the text (the
-- key's own marks, and the game's format braces; PZ2QoL's literal() strips
-- the same)
local function plain(s)
	local sText = string.gsub(tostring(s), "[|%[%]{}]", "/")
	return "[STRING_LITERAL:Value=|" .. sText .. "|]"
end
FailSafe.Plain = plain

-- the active world's dialog stack, or nil. The intro's world has no script
-- (S19: the hub page is ready during the intro, so the notice must wait)
local function dialogStackNow()
	local worldScript = api.world.GetScript(api.world.GetActive())
	local tEnv = worldScript and worldScript.tEnvironment
	if tEnv == nil then
		return nil
	end
	return tEnv:RequireInterface("Interfaces.IDialogStack")
end

-- BEAST's log to the clipboard (the notice's Copy button): BEAST Debug's panel
-- is on BEAST's hub page, which a stage or another mod's page replaced
local function copyLog()
	local bOk, Log = pcall(global.require, "BEAST.Log")
	if not bOk or type(Log) ~= "table" then
		return
	end
	local tAll, nDropped = Log.ReadAll()
	local nNow = now()
	local tLines = { "BEAST log, copied from BEAST's notice at " .. (nNow and string.format("%.1f", nNow) or "?") .. " s: "
		.. #tAll .. " entries" .. ((nDropped or 0) > 0 and (", " .. nDropped .. " older ones dropped") or "") }
	for _, e in ipairs(tAll) do
		tLines[#tLines + 1] = e.nSeq .. "\t" .. (e.nTime and string.format("%.2f", e.nTime) or "?") .. "\t" .. e.sLevel .. "\t" .. e.sSource .. "\t" .. e.sText
	end
	api.input.CopyToClipboard(table.concat(tLines, "\n"))
	log("info", "the log was copied from the notice (" .. #tAll .. " entries)")
end

local function showNotice(dialogStack)
	local IDialogStack = global.require("Interfaces.IDialogStack")
	-- a stage switches every mod off; a conflict alone only the page another mod swaps (4.5)
	local sHeader, sText = NOTICE_HEADER, "BEAST switched its mods off for this run; the game works as without them. "
	if not F.bModsOff then
		sHeader, sText = CONFLICT_HEADER, "Another mod swaps a page BEAST serves, so BEAST's mods are off on that page: "
	end
	sText = sText .. table.concat(F.tNotice, "; ") .. ". Copy BEAST's log for the details."
	local tData = { header = plain(sHeader), secondaryLabel = plain(sText),
		items = { { id = "ok", label = plain("OK"), inputName = "UI_Select" },
			{ id = "copy", label = plain("Copy BEAST's log"), inputName = "UIGamepad_FaceButton_Left" } } }
	local tListener = {}
	-- the game calls back with the chosen item's id (helpers.servererrorhelper)
	dialogStack:ShowDialog(IDialogStack.Priority_Gameplay, tData, tListener, function(_, sID)
		if sID == "copy" then
			pcall(copyLog)
		end
	end)
	return sText
end

local function tick()
	F.nAdvances = F.nAdvances + 1
	-- stage (d): once UI2.ViewWrapper has loaded, BEAST's hook on its Load must be in place
	if not F.bViewWrapperChecked then
		local bOk, tVW = pcall(function() return global.package.loaded["ui2.viewwrapper"] end)
		if bOk and tVW ~= nil then
			F.bViewWrapperChecked = true
			local Dispatcher = need("BEAST.Dispatcher")
			if Dispatcher == nil or not Dispatcher.InPlace("UI2.ViewWrapper", "Load") then
				FailSafe.Stage("d", "BEAST's hook on UI2.ViewWrapper.Load isn't in place (the module is missing its Load, or changed)")
			end
		end
	end
	-- stage (e): beast.js started on each pushed page?
	if next(F.tWatch) ~= nil then
		local Swap = need("BEAST.Swap")
		local W = Swap and Swap.State() or nil
		for oView, t in pairs(F.tWatch) do
			if W ~= nil and W.tStarted[oView] then
				F.tWatch[oView] = nil
			else
				t.nAdvances = t.nAdvances + 1
				local nNow = now()
				local bClock = nNow ~= nil and t.nStart ~= nil
				if not bClock then
					noClock()
				end
				if (bClock and t.nAdvances > E_ADVANCES and nNow - t.nStart > E_SECONDS)
					or (not bClock and t.nAdvances > E_NOCLOCK_ADVANCES) then
					F.tWatch[oView] = nil
					FailSafe.Stage("e", "beast.js on the " .. t.sWhere .. " page didn't start within "
						.. (bClock and (E_ADVANCES .. " frames and " .. E_SECONDS .. " s")
							or (E_NOCLOCK_ADVANCES .. " frames (the game clock gave no time)")) .. " of its list")
				end
			end
		end
	end
	-- the notice, once per run, when the hub page is ready
	if F.sNoticeState == "pending" and (F.bHubReady or F.nAdvances > FALLBACK_ADVANCES) then
		local bHave, dialogStack = pcall(dialogStackNow)
		if not bHave or dialogStack == nil then
			-- no world that can show a dialog yet (the intro): wait, don't count a try
			F.nWaits = (F.nWaits or 0) + 1
			local nNow = now()
			if F.nWaits == 1 then
				F.nWaitStart = nNow
				log("info", "the notice waits for a world that can show a dialog (" .. tostring(bHave and "none yet" or dialogStack) .. ")")
			else
				local bClock = nNow ~= nil and F.nWaitStart ~= nil
				if not bClock then
					noClock()
				end
				if (bClock and F.nWaits >= WAIT_ADVANCES and nNow - F.nWaitStart >= WAIT_SECONDS)
					or (not bClock and F.nWaits >= WAIT_NOCLOCK_ADVANCES) then
					F.sNoticeState = "failed"
					log("error", "no world could show the notice in "
						.. (bClock and (WAIT_ADVANCES .. " frames and " .. WAIT_SECONDS .. " s")
							or (WAIT_NOCLOCK_ADVANCES .. " frames (the game clock gave no time)")) .. "; this log is the record (3.13)")
				end
			end
			return
		end
		local bOk, sResult = pcall(showNotice, dialogStack)
		if bOk then
			F.sNoticeState = "shown"
			log("info", "notice shown: " .. tostring(sResult))
		else
			F.nShowTries = F.nShowTries + 1
			if F.nShowTries >= SHOW_TRIES then
				F.sNoticeState = "failed"
				log("error", "the notice couldn't be shown (" .. tostring(sResult) .. "); this log is the record (3.13)")
			end
		end
	end
end

-- every game frame (a before-hook on Game.GameScript.OnAdvance)
FailSafe.Tick = function()
	F.nFrames = (F.nFrames or 0) + 1
	if F.bViewWrapperChecked and F.sNoticeState ~= "pending" and next(F.tWatch) == nil then
		return
	end
	tick()
end

-- game frames since boot (the page's timing reports are turned into per game frame with it, 2.76)
FailSafe.Frames = function()
	return F.nFrames or 0
end

FailSafe.State = function()
	return F
end
