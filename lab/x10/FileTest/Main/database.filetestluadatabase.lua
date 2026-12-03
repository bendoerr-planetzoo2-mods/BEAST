-----------------------------------------------------------------------
--  Database.FileTestLuaDatabase  (session S16, experiment X10)
--
--  X10: can a mod keep a file? (docs/2026-12-01 Initial Spec.md X10,
--  2.21, 2.34.) In October (game 1.0.4) api.debug.WriteStringToFile
--  returned false for /run/, /tmp/ and OS paths. Untried: the writable
--  mounts the exe names (build 27037565): /usr/save/ (Saved Games\
--  Frontier Developments\Planet Zoo 2), /usr/data/ (AppData\Local\
--  Frontier Developments\Planet Zoo 2), /usr/docs/ (Documents\Frontier
--  Developments\Planet Zoo 2), /tmp/log/ and /dbg/data/LuaLogs/.
--
--  Two panel buttons (BEASTLab 0.4.0 or newer):
--    "X10: read files back": GetFilesOfType listings of the mounts;
--      reads of three files known to exist (this pack's Manifest.xml,
--      the game's Config_Local\Game_local.config.xml, and
--      <id>\Config\Save_remote.config.xml when the Steam id is known),
--      which tell a stubbed call from a wrong path; then a read of every
--      test file. A test file from an earlier start that reads back is
--      the pass: it survived a restart.
--    "X10: write test files": one small text file to each target, then
--      a read-back.
--  Each button copies the results to the clipboard before its first
--  file call and when it ends.
--
--  0.1.1 (after S16, from the review of PR #13): a test file counts as
--  "written this start" only when a write this start worked and the
--  file holds that text. Before, a failed write hid a file from an
--  earlier start, which is the pass. S16 ran 0.1.0; retail refused
--  every write, so its results stand.
--
--  Writes only its own files, BEAST_X10_<tag>.txt, and never into
--  Saves\. Reports show a Steam id (17 digits) as <id>.
--  Uninstall: delete Win64\ovldata\FileTest while the game is closed,
--  and any BEAST_X10_*.txt the session found on disk.
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table

-- After module(...), bare global names resolve in the module table, not
-- _G (spec 2.56): every global this file uses is a local above. A Lua
-- error at this file's top level crashes the game at start-up (2.55).
local Pack = module(...)

local VERSION = "0.1.1"
local TEST    = "X10"
local MARK    = "BEAST X10"
local ID17    = "%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d"   -- a Steam id: 17 digits

-- The test files: one per mount. "<id>" is the Steam id; a path that
-- needs it is skipped while the id is unknown.
local TARGETS = {
	{ sTag = "run",          sPath = "/run/Win64/ovldata/FileTest/BEAST_X10_run.txt" },
	{ sTag = "tmp",          sPath = "/tmp/BEAST_X10_tmp.txt" },
	{ sTag = "tmp log",      sPath = "/tmp/log/BEAST_X10_tmplog.txt" },
	{ sTag = "dbg lualogs",  sPath = "/dbg/data/LuaLogs/BEAST_X10_dbglog.txt" },
	{ sTag = "save",         sPath = "/usr/save/BEAST_X10_save.txt" },
	{ sTag = "save config",  sPath = "/usr/save/<id>/Config/BEAST_X10_saveconfig.txt" },
	{ sTag = "data",         sPath = "/usr/data/BEAST_X10_data.txt" },
	{ sTag = "config local", sPath = "/usr/data/Config_Local/BEAST_X10_configlocal.txt" },
	{ sTag = "data config",  sPath = "/usr/data/Config/BEAST_X10_dataconfig.txt" },
	{ sTag = "docs",         sPath = "/usr/docs/BEAST_X10_docs.txt" },
	{ sTag = "docs media",   sPath = "/usr/docs/UserMedia/BEAST_X10_media.txt" },
}

-- Files that exist on the owner's PC (read only)
local KNOWN = {
	{ sTag = "pack manifest",      sPath = "/run/Win64/ovldata/FileTest/Manifest.xml" },
	{ sTag = "game config local",  sPath = "/usr/data/Config_Local/Game_local.config.xml" },
	{ sTag = "game config remote", sPath = "/usr/save/<id>/Config/Save_remote.config.xml" },
}

-- Listings: extension, folder. The one with no extension comes after
-- the plain ones and may name the <id> folder, for the last listing.
local LISTS = {
	{ "xml", "/run/Win64/ovldata/FileTest/" },
	{ "xml", "/usr/data/Config_Local/" },
	{ "txt", "/usr/save/" },
	{ "txt", "/usr/docs/" },
	{ "",    "/usr/save/" },
	{ "xml", "/usr/save/<id>/Config/" },
}

-- Kept in a global table: a module file can run more than once during
-- start-up (spec 2.46), and a second run must not start over.
local S = global.FileTestState
if type(S) ~= "table" then
	S = { bEntryAdded = false, bSetup = false, nFileRuns = 0, nReads = 0, nWrites = 0, tWritten = {}, sId = nil, sIdFrom = nil }
	global.FileTestState = S
end
S.nFileRuns = S.nFileRuns + 1

-----------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------
local function results()
	local R = global.package.loaded["beastlab.results"]
	if type(R) ~= "table" then
		local bOk, t = pcall(global.tryrequire, "BEASTLab.Results")
		R = (bOk and type(t) == "table") and t or nil
	end
	return R
end

local function mask(v)
	return (string.gsub(tostring(v), ID17 .. "%d*", "<id>"))
end

local function report(sCheck, sStatus, vDetail)
	local R = results()
	if R ~= nil then
		R.Report(TEST, sCheck, sStatus, mask(vDetail))
	end
end

local function now()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	return (bOk and type(n) == "number") and n or 0
end

local function timeText(n)
	return string.format("%.1f s", n or now())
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

local function copyAll(sStamp)
	local R = results()
	if R == nil or type(R.CopyText) ~= "function" then
		return
	end
	pcall(function() api.input.CopyToClipboard(R.CopyText(sStamp)) end)
end

-- the Steam id from any text (a listing entry, GetGameOwner); kept once found
local function noteId(v, sFrom)
	if S.sId ~= nil or v == nil then
		return
	end
	local s = string.match(tostring(v), "(" .. ID17 .. ")")
	if s ~= nil then
		S.sId, S.sIdFrom = s, sFrom
	end
end

-- a path with "<id>" filled in, or nil while the id is unknown
local function fill(sPath)
	if string.find(sPath, "<id>", 1, true) == nil then
		return sPath
	end
	if S.sId == nil then
		return nil
	end
	return (string.gsub(sPath, "<id>", S.sId))
end

-- read a file: ok, text, a line for the report
local function readOne(sPath)
	local bOk, b, s = pcall(function() return api.debug.ReadStringFromFile(sPath) end)
	if not bOk then
		return false, nil, "error: " .. clean(b, 80)
	end
	if type(b) == "string" and s == nil then
		b, s = true, b    -- the text alone
	end
	if b ~= true or type(s) ~= "string" then
		return false, nil, "read " .. clean(b, 12) .. (s ~= nil and (", " .. clean(s, 60)) or "")
	end
	return true, s, string.format("read true, %d chars, starts \"%s\"", #s, clean(string.sub(s, 1, 40), 40))
end

-- write a file: ok, a line for the report
local function writeOne(sText, sPath)
	local bOk, b, sErr = pcall(function() return api.debug.WriteStringToFile(sText, sPath) end)
	if not bOk then
		return false, "error: " .. clean(b, 80)
	end
	return b == true, "write " .. clean(b, 12) .. (sErr ~= nil and (" (" .. clean(sErr, 60) .. ")") or "")
end

local function listName(l)
	return "list " .. (l[1] == "" and "(any)" or ("*." .. l[1])) .. " in " .. l[2]
end

-----------------------------------------------------------------------
-- The buttons
-----------------------------------------------------------------------
local function idText()
	if S.sId == nil then
		local bOk, v = pcall(function() return api.player.GetGameOwner() end)
		S.sOwner = bOk and (type(v) .. " " .. clean(v, 30)) or ("error: " .. clean(v, 60))
		if bOk then
			noteId(v, "GetGameOwner")
		end
	end
	return S.sId ~= nil and ("found (from " .. tostring(S.sIdFrom) .. ")") or ("not found (GetGameOwner gave " .. tostring(S.sOwner) .. ")")
end

local function readAll(sPage)
	S.nReads = S.nReads + 1
	local n = S.nReads
	copyAll("X10 before read #" .. n)
	idText()
	for _, l in ipairs(LISTS) do
		local sDir = fill(l[2])
		if sDir == nil then
			report(listName(l), "info", "read #" .. n .. ": skipped: no Steam id")
		else
			local bOk, t = pcall(function() return api.debug.GetFilesOfType(l[1], sDir) end)
			if not bOk then
				report(listName(l), "fail", "read #" .. n .. ": error: " .. clean(t, 80))
			elseif type(t) ~= "table" then
				report(listName(l), "fail", "read #" .. n .. ": returned " .. clean(tostring(t), 20))
			else
				local tNames = {}
				for i = 1, #t do
					noteId(t[i], "a listing")
					if i <= 4 then
						tNames[#tNames + 1] = clean(t[i], 40)
					end
				end
				report(listName(l), #t > 0 and "ok" or "info", string.format("read #%d: %d entries%s", n, #t,
					#t > 0 and (": " .. table.concat(tNames, ", ") .. (#t > 4 and ", ..." or "")) or ""))
			end
		end
	end
	local nKnown, nKnownOk = 0, 0
	for _, t in ipairs(KNOWN) do
		local sPath = fill(t.sPath)
		if sPath == nil then
			report("known " .. t.sTag, "info", "read #" .. n .. ": skipped: no Steam id (" .. t.sPath .. ")")
		else
			nKnown = nKnown + 1
			local bOk, _, sLine = readOne(sPath)
			if bOk then
				nKnownOk = nKnownOk + 1
			end
			report("known " .. t.sTag, bOk and "ok" or "fail", "read #" .. n .. ": " .. t.sPath .. ": " .. sLine)
		end
	end
	local nFound, nEarlier = 0, 0
	for _, t in ipairs(TARGETS) do
		local sPath = fill(t.sPath)
		if sPath == nil then
			report("file " .. t.sTag, "info", "read #" .. n .. ": skipped: no Steam id (" .. t.sPath .. ")")
		else
			local bOk, s, sLine = readOne(sPath)
			if bOk and string.sub(s, 1, #MARK) == MARK then
				nFound = nFound + 1
				if S.tWritten[t.sTag] == s then
					report("file " .. t.sTag, "info", "read #" .. n .. ": found, written this start: \"" .. clean(s, 90) .. "\"")
				else
					nEarlier = nEarlier + 1
					report("file " .. t.sTag, "ok", "read #" .. n .. ": FOUND from an earlier start: \"" .. clean(s, 90) .. "\"")
				end
			else
				report("file " .. t.sTag, "info", "read #" .. n .. ": not there (" .. t.sPath .. "): " .. sLine)
			end
		end
	end
	report("reads", nEarlier > 0 and "ok" or "info", string.format(
		"read #%d at %s in world %s (%s page): known files read %d of %d; test files found %d, from an earlier start %d; Steam id %s",
		n, timeText(), worldName(), clean(sPage, 20), nKnownOk, nKnown, nFound, nEarlier, idText()))
	copyAll("X10 read #" .. n .. " done")
end

local function writeAll(sPage)
	S.nWrites = S.nWrites + 1
	local n = S.nWrites
	copyAll("X10 before write #" .. n)
	idText()
	local nTried, nWrote, nBack = 0, 0, 0
	for _, t in ipairs(TARGETS) do
		local sPath = fill(t.sPath)
		if sPath == nil then
			report("write " .. t.sTag, "info", "write #" .. n .. ": skipped: no Steam id (" .. t.sPath .. ")")
		elseif string.find(sPath, "/Saves", 1, true) ~= nil then
			report("write " .. t.sTag, "fail", "write #" .. n .. ": refused: never write into Saves (" .. t.sPath .. ")")
		else
			nTried = nTried + 1
			local sText = MARK .. " " .. t.sTag .. ": write #" .. n .. " at " .. timeText() .. " in world " .. worldName()
			local bWrote, sW = writeOne(sText, sPath)
			if bWrote then
				nWrote = nWrote + 1
				S.tWritten[t.sTag] = sText    -- only a write that worked; readAll compares the text
			end
			local bRead, s, sR = readOne(sPath)
			local bSame = bRead and s == sText
			if bSame then
				nBack = nBack + 1
			end
			report("write " .. t.sTag, bSame and "ok" or (bWrote and "info" or "fail"), string.format("write #%d: %s: %s; read back: %s%s",
				n, t.sPath, sW, sR, bRead and (bSame and ", same text" or ", DIFFERENT text") or ""))
		end
	end
	report("writes", nBack > 0 and "ok" or (nWrote > 0 and "info" or "fail"), string.format(
		"write #%d at %s in world %s (%s page): %d of %d written, %d read back the same; Steam id %s",
		n, timeText(), worldName(), clean(sPage, 20), nWrote, nTried, nBack, idText()))
	copyAll("X10 write #" .. n .. " done")
end

-----------------------------------------------------------------------
-- Registration: a small entry in the game's hook list (spec 4.1) with
-- Setup (after every pack has joined, 2.35)
-----------------------------------------------------------------------
local function setup()
	if S.bSetup then
		return
	end
	S.bSetup = true
	local R = results()
	if R == nil or type(R.AddAction) ~= "function" then
		if R ~= nil then
			R.Report(TEST, "setup", "fail", "BEASTLab " .. tostring(R.VERSION) .. " has no panel buttons: needs 0.4.0 or newer")
		end
		return
	end
	local tCalls = {}
	for _, s in ipairs({ "ReadStringFromFile", "WriteStringToFile", "GetFilesOfType" }) do
		local bOk, v = pcall(function() return api.debug[s] end)
		tCalls[#tCalls + 1] = s .. (bOk and type(v) == "function" and " yes" or " NO")
	end
	report("setup", "ok", "FileTest " .. VERSION .. ": Setup at " .. timeText() .. " (world " .. worldName() .. "); file ran "
		.. S.nFileRuns .. " time(s); api.debug: " .. table.concat(tCalls, ", "))
	R.AddAction("x10-read", "X10: read files back", function(sPage) readAll(sPage) end)
	R.AddAction("x10-write", "X10: write test files", function(sPage) writeAll(sPage) end)
end

local Entry = {
	Setup = function()
		local bOk, sErr = pcall(setup)
		if not bOk then
			report("setup", "fail", tostring(sErr))
		end
	end,
}

Pack.AddContentToCall = function(tContentToCall)
	if S.bEntryAdded then
		return
	end
	S.bEntryAdded = true
	pcall(table.insert, tContentToCall, Entry)
end
