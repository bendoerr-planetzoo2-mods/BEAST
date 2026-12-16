-- BEAST.FailSafe: switch the mods off if BEAST can't start properly, and tell the player.
--
-- What can go wrong. The notice shows the letter, and the log calls each one a stage:
--   (a) registering the mods failed
--   (b) BEAST's overlay didn't load
--   (c) BEAST's check page didn't answer
--   (d) BEAST's hook on UI2.ViewWrapper.Load isn't in place
--   (e) beast.js didn't start on a page in time
-- After any of these, BEAST's mods are off until the game restarts, and pages that open
-- later are the game's own.
--
-- The notice is a game dialog, shown once. It waits for the hub page, and for a world that
-- can show a dialog. It also says when another mod swaps a page that BEAST uses. If the
-- dialog can't be shown, the log still has the reasons.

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

local E_ADVANCES        = 600   -- (e) happens after this many frames without beast.js
local E_SECONDS         = 20    -- and this many seconds. On a fast PC the frames alone pass too quickly
local FALLBACK_ADVANCES = 1800  -- frames to wait for the hub page before trying the notice without it
local SHOW_TRIES        = 300   -- tries to show the dialog, one a frame
local WAIT_ADVANCES     = 36000 -- frames to wait for a world that can show a dialog. The intro can't
local WAIT_SECONDS      = 600   -- and seconds. Both must pass
-- If the game's clock gives no time, count only frames, and three times as many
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
		tStages = {},                                -- stage -> why it failed, the first time
		tOrder = {},
		bModsOff = false,
		tNotice = {},                                -- lines waiting for the notice
		sNoticeState = "none",                       -- none, pending, shown or failed
		nShowTries = 0,
		bHubReady = false,
		nAdvances = 0,
		bViewWrapperChecked = false,
		tWatch = setmetatable({}, { __mode = "k" }), -- views that have their mod list but not beast.js yet
	}
end
local F = S.tFailSafe

local Log = global.require("BEAST.Log")
local log = Log.Logger("fail-safe")
local need = global.require("BEAST.Modules").Loader()

local function addNotice(sLine)
	if F.sNoticeState == "shown" or F.sNoticeState == "failed" then
		log("info", "the notice was already " .. F.sNoticeState .. " this run; logged only: " .. sLine)
		return
	end
	F.tNotice[#F.tNotice + 1] = sLine
	F.sNoticeState = "pending"
end

-- Something went wrong: switch the mods off, log it, and add it to the notice
FailSafe.Stage = function(sStage, sWhy)
	if F.tStages[sStage] ~= nil then
		return
	end
	F.tStages[sStage] = tostring(sWhy)
	F.tOrder[#F.tOrder + 1] = sStage
	F.bModsOff = true
	log("error", "stage (" .. sStage .. "): " .. tostring(sWhy) .. ". BEAST's mods are off for this run; the game's pages stay")
	-- The mods' hooks on game code go off too. BEAST's own stay on.
	local Dispatcher = need("BEAST.Dispatcher")
	if Dispatcher ~= nil and Dispatcher.SwitchOffMods ~= nil then
		pcall(Dispatcher.SwitchOffMods, "fail-safe stage (" .. sStage .. ")")
	end
	addNotice("(" .. sStage .. ") " .. tostring(sWhy))
end

-- Another mod swaps a page that BEAST uses: add it to the notice
FailSafe.Conflict = function(sWhere, sWhat)
	addNotice("the " .. sWhere .. " page: " .. tostring(sWhat))
end

FailSafe.ModsOff = function()
	return F.bModsOff
end

FailSafe.OnHubReady = function()
	F.bHubReady = true
end

local function now()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	return (bOk and type(n) == "number") and n or nil
end

-- Log once that the clock gives no time
local function noClock()
	if not F.bNoClockLogged then
		F.bNoClockLogged = true
		log("warn", "the game clock (api.time.GetTotalTimeUnscaled) gave no time: stage (e) counts " .. E_NOCLOCK_ADVANCES
			.. " frames only, and the notice's wait " .. WAIT_NOCLOCK_ADVANCES)
	end
end

-- The view got its mod list: expect beast.js to start there
FailSafe.Watch = function(oView, sWhere)
	F.tWatch[oView] = { sWhere = sWhere, nAdvances = 0, nStart = now() }
end

-- The frames and seconds since the view got its mod list, or nil if it isn't watched
FailSafe.SinceWatch = function(oView)
	local t = F.tWatch[oView]
	if t == nil then
		return nil, nil
	end
	local nNow = now()
	return t.nAdvances, (nNow and t.nStart) and (nNow - t.nStart) or nil
end

-- The game takes a dialog's text for a key to translate, and shows "Parse error in ..." for plain
-- text. [STRING_LITERAL:Value=|text|] shows the text as it is, but it can't contain | [ ] { }.
local function plain(s)
	local sText = string.gsub(tostring(s), "[|%[%]{}]", "/")
	return "[STRING_LITERAL:Value=|" .. sText .. "|]"
end
FailSafe.Plain = plain

-- The active world's dialog stack, or nil. The intro's world has none.
local function dialogStackNow()
	local worldScript = api.world.GetScript(api.world.GetActive())
	local tEnv = worldScript and worldScript.tEnvironment
	if tEnv == nil then
		return nil
	end
	return tEnv:RequireInterface("Interfaces.IDialogStack")
end

-- For the notice's Copy button. BEAST Debug may not be available now, because its panel is
-- on BEAST's hub page.
local function copyLog()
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
	-- (a) to (e) switch every mod off. Another mod's page only switches them off on that page.
	local sHeader, sText = NOTICE_HEADER, "BEAST switched its mods off for this run; the game works as without them. "
	if not F.bModsOff then
		sHeader, sText = CONFLICT_HEADER, "Another mod swaps a page BEAST serves, so BEAST's mods are off on that page: "
	end
	sText = sText .. table.concat(F.tNotice, "; ") .. ". Copy BEAST's log for the details."
	local tData = { header = plain(sHeader), secondaryLabel = plain(sText),
		items = { { id = "ok", label = plain("OK"), inputName = "UI_Select" },
			{ id = "copy", label = plain("Copy BEAST's log"), inputName = "UIGamepad_FaceButton_Left" } } }
	local tListener = {}
	-- The game calls this with the id of the button the player chose
	dialogStack:ShowDialog(IDialogStack.Priority_Gameplay, tData, tListener, function(_, sID)
		if sID == "copy" then
			pcall(copyLog)
		end
	end)
	return sText
end

local function tick()
	F.nAdvances = F.nAdvances + 1
	-- (d): once UI2.ViewWrapper has loaded, check BEAST's hook on it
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
	-- (e): has beast.js started on each page?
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
	-- Show the notice once the hub page is ready
	if F.sNoticeState == "pending" and (F.bHubReady or F.nAdvances > FALLBACK_ADVANCES) then
		local bHave, dialogStack = pcall(dialogStackNow)
		if not bHave or dialogStack == nil then
			-- No world can show a dialog yet. Waiting doesn't count as a try.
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

-- Called every game frame, from BEAST's hook on Game.GameScript.OnAdvance
FailSafe.Tick = function()
	F.nFrames = (F.nFrames or 0) + 1
	if F.bViewWrapperChecked and F.sNoticeState ~= "pending" and next(F.tWatch) == nil then
		return
	end
	tick()
end

-- Game frames since BEAST started
FailSafe.Frames = function()
	return F.nFrames or 0
end

FailSafe.State = function()
	return F
end
