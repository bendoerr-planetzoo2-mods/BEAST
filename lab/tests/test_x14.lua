-----------------------------------------------------------------------
--  Offline test of the X14/X15 packs as session S9 runs them (BEASTLab
--  0.5.1, SpeedTest 0.1.1 from lab/x14) with stand-ins for the game.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x14.lua
--
--  This tests SpeedTest's Lua side: Setup, its overlay and page script,
--  the panel button, and the answers to each page event as its page
--  script sends them (the test plays the page): the DataStore list for
--  the screen cases, the three payload formats (decoded here and
--  compared), the per-case reports with both sides' numbers, the copies
--  before the biggest cases, the end of a run, a world change, and the
--  overlay at quit. The page script itself is tested in a browser
--  (lab/harness/speedtest.html). The DataStore stand-in keeps contexts
--  as a tree; whether the game's behaves so is what the session is for.
--  Grade: offline.
-----------------------------------------------------------------------
local DIRS = { "lab/BEASTLab/Main/", "lab/x14/SpeedTest/Main/" }
local nFailed, nPassed = 0, 0

local function check(bOk, sWhat)
	if bOk then
		nPassed = nPassed + 1
	else
		nFailed = nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

-- As in the game (spec 2.56): after module(...), the calling file's bare
-- global names resolve in the module table, not _G.
function module(sName)
	local t = package.loaded[string.lower(sName)]
	if type(t) ~= "table" then
		t = {}
		package.loaded[string.lower(sName)] = t
	end
	local fnCaller = debug.getinfo(2, "f").func
	for i = 1, 255 do
		local sUp = debug.getupvalue(fnCaller, i)
		if sUp == nil then
			break
		end
		if sUp == "_ENV" then
			debug.setupvalue(fnCaller, i, t)
			break
		end
	end
	return t
end
table.insert(package.searchers, 2, function(sName)
	for _, sDir in ipairs(DIRS) do
		local sFile = sDir .. string.lower(sName) .. ".lua"
		local f = io.open(sFile, "r")
		if f then
			f:close()
			return function(...)
				local t = assert(loadfile(sFile))(...)
				return t or package.loaded[string.lower(sName)]
			end
		end
	end
	return "\n\tnot in any test pack"
end)
local fnLuaRequire = require
require = function(sName)
	local sKey = string.lower(sName)
	if package.loaded[sKey] ~= nil then
		return package.loaded[sKey]
	end
	local t = fnLuaRequire(sName)
	package.loaded[sKey] = t
	return t
end
tryrequire = function(sName)
	local bOk, t = pcall(require, sName)
	return bOk and t or nil
end

-----------------------------------------------------------------------
-- A small JSON reader, to check what SpeedTest's encoder writes
-----------------------------------------------------------------------
local function decodeJson(s)
	local i = 1
	local value
	local function ws()
		i = string.find(s, "[^ \t\r\n]", i) or #s + 1
	end
	local function str()
		local tOut = {}
		i = i + 1
		while true do
			local c = string.sub(s, i, i)
			if c == '"' then
				i = i + 1
				return table.concat(tOut)
			elseif c == "\\" then
				local e = string.sub(s, i + 1, i + 1)
				if e == "u" then
					tOut[#tOut + 1] = string.char(tonumber(string.sub(s, i + 2, i + 5), 16))
					i = i + 6
				else
					tOut[#tOut + 1] = ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[e] or e
					i = i + 2
				end
			elseif c == "" then
				error("unterminated string")
			else
				tOut[#tOut + 1] = c
				i = i + 1
			end
		end
	end
	value = function()
		ws()
		local c = string.sub(s, i, i)
		if c == "{" then
			local t = {}
			i = i + 1
			ws()
			if string.sub(s, i, i) == "}" then
				i = i + 1
				return t
			end
			while true do
				ws()
				local k = str()
				ws()
				assert(string.sub(s, i, i) == ":", "colon at " .. i)
				i = i + 1
				t[k] = value()
				ws()
				local d = string.sub(s, i, i)
				i = i + 1
				if d == "}" then
					return t
				end
				assert(d == ",", "comma at " .. i)
			end
		elseif c == "[" then
			local t = {}
			i = i + 1
			ws()
			if string.sub(s, i, i) == "]" then
				i = i + 1
				return t
			end
			while true do
				t[#t + 1] = value()
				ws()
				local d = string.sub(s, i, i)
				i = i + 1
				if d == "]" then
					return t
				end
				assert(d == ",", "comma at " .. i)
			end
		elseif c == '"' then
			return str()
		elseif string.sub(s, i, i + 3) == "true" then
			i = i + 4
			return true
		elseif string.sub(s, i, i + 4) == "false" then
			i = i + 5
			return false
		elseif string.sub(s, i, i + 3) == "null" then
			i = i + 4
			return nil
		end
		local sNum = string.match(s, "^-?%d+%.?%d*[eE]?[-+]?%d*", i)
		assert(sNum and #sNum > 0, "value at " .. i)
		i = i + #sNum
		return tonumber(sNum)
	end
	local v = value()
	ws()
	assert(i > #s, "trailing text at " .. i)
	return v
end

-----------------------------------------------------------------------
-- api stand-ins
-----------------------------------------------------------------------
local FRAME = 1 / 60
local nTime = 0
local nPerf = 0              -- the performance timer, in ms
local sWorld = "startscreenglobe"
local tOverlays = {}
local sClipboard = nil

local function engineCall(fn, ...)
	local tResult = table.pack(pcall(fn, ...))
	assert(tResult[1], tResult[2])
	return table.unpack(tResult, 2, tResult.n)
end

local tViews = {}
local nHandles = 0
local function view(v)
	return tViews[v]
end

-- The DataStore as a tree of contexts: each has its properties and named
-- children; a deleted one leaves its parent
local tRoots = {}
local nDSCalls = 0
local function newCtx(parent, sName)
	return { sName = sName, parent = parent, tProps = {}, tChildren = {}, tOrder = {} }
end
local function child(ctx, sName, bCreate)
	local c = ctx.tChildren[sName]
	if c == nil and bCreate then
		c = newCtx(ctx, sName)
		ctx.tChildren[sName] = c
		ctx.tOrder[#ctx.tOrder + 1] = sName
	end
	return c
end
local function ctxPath(a, ...)
	local ctx
	if type(a) == "table" then
		assert(not a.bDeleted, "a deleted context used")
		ctx = a
	else
		ctx = tRoots[a]
		if ctx == nil then
			ctx = newCtx(nil, a)
			tRoots[a] = ctx
		end
	end
	for _, sName in ipairs({ ... }) do
		ctx = child(ctx, sName, true)
	end
	return ctx
end
local function liveChildren(ctx)
	local t = {}
	for _, sName in ipairs(ctx.tOrder) do
		if ctx.tChildren[sName] then
			t[#t + 1] = ctx.tChildren[sName]
		end
	end
	return t
end

api = {
	debug = { Trace = function() end, Assert = function(b, s) assert(b, s) end },
	time = {
		GetTotalTimeUnscaled = function() return nTime end,
		GetPerformanceTimer = function() return nPerf end,
		DiffPerformanceTimers = function(a, b) return a - b end,
		PerformanceTimeToMilliseconds = function(n) return n end,
	},
	world = { GetCurrent = function() return sWorld end },
	content = { GetLoadedContentPackDebugNames = function() return { "BEASTLab", "Content0", "SpeedTest" } end },
	input = {
		CopyToClipboard = function(s) sClipboard = s end,
		GetFromClipboard = function() return sClipboard end,
	},
	ui2 = {
		LoadOverlay = function(sName, sPath) tOverlays[sName] = { sPath = sPath, nAsked = nTime } end,
		IsOverlayLoaded = function(sName)
			local t = tOverlays[sName]
			return t ~= nil and nTime - t.nAsked >= 0.05
		end,
		MapResources = function(sName) tOverlays[sName].bMapped = true end,
		UnmapResources = function(sName) tOverlays[sName].bMapped = false end,
		AreResourcesUnmapped = function(sName) return not tOverlays[sName].bMapped end,
		UnloadOverlay = function(sName) tOverlays[sName].bUnloaded = true end,
		CreateView = function(sName, nW, nH)
			nHandles = nHandles + 1
			local h = { nHandle = nHandles }
			tViews[h] = { sName = sName, nW = nW, nH = nH, tEvents = {}, tToPage = {} }
			tViews[#tViews + 1] = h
			return h
		end,
		ViewLoad = function(h, sAddress) view(h).sAddress = sAddress end,
		EnableViewRenderToScreen = function(h) view(h).bRender = true end,
		DisableViewRenderToScreen = function(h) view(h).bRender = false end,
		SetViewReadyForBindingsCallback = function(h, fn, arg) view(h).fnBindings = function() fn(arg) end end,
		SetViewBindingsReleasedCallback = function(h, fn, arg) view(h).fnReleased = function() fn(arg) end end,
		RegisterForEvent = function(h, sName, n, fn, arg) view(h).tEvents[sName] = function(...) fn(arg, ...) end end,
		RequestRegisterForEvent = function(h, sName, n, fn, arg)
			view(h).tEvents[sName] = function(...) fn(arg, ...) end
			return { sName = sName }
		end,
		TriggerEventAtNextAdvance = function(h, sName, v) table.insert(view(h).tToPage, { sName, v }) end,
		DestroyView = function(h) view(h).bDestroyed = true end,
		GetDataStoreContext = function(a, ...)
			nDSCalls = nDSCalls + 1
			return ctxPath(a, ...)
		end,
		CreateDataStoreContext = function(tData, parent, sName)
			nDSCalls = nDSCalls + 1
			assert(type(tData) == "table" and type(parent) == "table" and type(sName) == "string", "CreateDataStoreContext(data, parent, name)")
			local c = child(ctxPath(parent), sName, true)
			for k, v in pairs(tData) do
				assert(type(v) ~= "table", "a row property is a table: " .. tostring(k))
				c.tProps[k] = v
			end
			return c
		end,
		DeleteDataStoreContext = function(ctx)
			nDSCalls = nDSCalls + 1
			ctx.bDeleted = true
			if ctx.parent then
				ctx.parent.tChildren[ctx.sName] = nil
			else
				tRoots[ctx.sName] = nil
			end
		end,
	},
}

-- UI2.ViewWrapper as ui2.viewwrapper.lua has it (for the lab's check page)
local ViewWrapper = {}
ViewWrapper.__index = ViewWrapper
ViewWrapper.c_nLoading, ViewWrapper.c_nReady, ViewWrapper.c_nUnloaded = 0, 1, 2
function ViewWrapper:new() return setmetatable({}, self) end
function ViewWrapper:Init(t)
	self.tInitSettings = t
	self.sViewAddress = t.sViewAddress
	self.nState = ViewWrapper.c_nLoading
	self.tOnReadyCallbacks, self.tOnUnloadedCallbacks, self.tActiveListeners = {}, {}, {}
	self.view = api.ui2.CreateView(t.sViewName, t.nViewWidth or 1920, t.nViewHeight or 1080, false)
	if t.bLoad ~= false then self:Load() end
	if t.bRenderToScreen ~= false then self:EnableRenderToScreen() end
	if t.fnOnReadyCallback then table.insert(self.tOnReadyCallbacks, t.fnOnReadyCallback) end
	api.ui2.SetViewReadyForBindingsCallback(self.view, self._OnLoaded, self)
	api.ui2.SetViewBindingsReleasedCallback(self.view, self._OnUnloaded, self)
end
function ViewWrapper:_OnLoaded() api.ui2.RegisterForEvent(self.view, "OnReady", 0, self._OnReadyCallback, self) end
function ViewWrapper:_OnReadyCallback()
	self.nState = ViewWrapper.c_nReady
	for _, fn in ipairs(self.tOnReadyCallbacks) do fn() end
end
function ViewWrapper:_OnUnloaded() self.nState = ViewWrapper.c_nUnloaded end
function ViewWrapper:Shutdown() api.ui2.DestroyView(self.view); self.view = nil end
function ViewWrapper:Load() api.ui2.ViewLoad(self.view, self.sViewAddress) end
function ViewWrapper:IsReady() return self.nState == ViewWrapper.c_nReady end
function ViewWrapper:EnableRenderToScreen() api.ui2.EnableViewRenderToScreen(self.view) end
function ViewWrapper:DisableRenderToScreen() api.ui2.DisableViewRenderToScreen(self.view) end
function ViewWrapper:AddEventListener(sName, n, fn, arg)
	local handle
	handle = api.ui2.RequestRegisterForEvent(self.view, sName, n, function(...)
		if self.tActiveListeners[handle] ~= nil then fn(...) end
	end, arg)
	self.tActiveListeners[handle] = sName
	return handle
end
function ViewWrapper:TriggerEventAtNextAdvance(sName, ...)
	api.ui2.TriggerEventAtNextAdvance(self.view, sName, ...)
end
package.loaded["ui2.viewwrapper"] = ViewWrapper

local function viewNamed(sName)
	for _, h in ipairs(tViews) do
		if view(h).sName == sName then
			return h
		end
	end
end

-- game modules loaded before mods start (spec 2.45)
package.loaded["game.gamescript"] = {
	OnAdvance = function() end,
	OnPrepareToShutdown = function() end,
}
package.loaded["environment.environment"] = { _LoadManagerModule = function() return {} end }
local GameScript = package.loaded["game.gamescript"]
local function frame(nSeconds, nExtraMs)
	local dt = nSeconds or FRAME
	nTime = nTime + dt
	nPerf = nPerf + dt * 1000 + (nExtraMs or 0)
	GameScript.OnAdvance({}, dt)
end
local function frames(nSeconds)
	local nEnd = nTime + nSeconds
	while nTime < nEnd do
		frame()
	end
end

-----------------------------------------------------------------------
-- 1. boot: both packs' database modules, in pack order (spec 2.44)
-----------------------------------------------------------------------
local Lab = require("Database.BEASTLabLuaDatabase")
local Results = package.loaded["beastlab.results"]
local Pack = require("Database.SpeedTestLuaDatabase")
check(type(Pack.AddContentToCall) == "function", "SpeedTest's database module loads")

local function line(sTest, sCheck)
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sT, sC, sStatus, sN, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sT == sTest and sC == sCheck then
			return sStatus, sDetail, tonumber(sN)
		end
	end
end
local function detail(sTest, sCheck)
	return select(2, line(sTest, sCheck)) or ""
end
local function has(sTest, sCheck, sText)
	return string.find(detail(sTest, sCheck), sText, 1, true) ~= nil
end

-- 2. the startup coroutine: each pack's AddContentToCall, in pack order
local tContentToCall = {}
local co = coroutine.create(function()
	Lab.AddContentToCall(tContentToCall)
	Pack.AddContentToCall(tContentToCall)
	Pack.AddContentToCall(tContentToCall)
end)
local nFrames = 0
while coroutine.status(co) ~= "dead" and nFrames < 1000 do
	assert(coroutine.resume(co))
	nTime = nTime + FRAME
	nFrames = nFrames + 1
	local hCheck = viewNamed("BEASTLabCheck")
	if hCheck and not view(hCheck).bReadySent then
		view(hCheck).bReadySent = true
		engineCall(view(hCheck).fnBindings)
		engineCall(view(hCheck).tEvents.OnReady)
	end
end
check(line("lab", "overlay") == "ok", "the lab's overlay mapped and checked")
check(#tContentToCall == 1 and type(tContentToCall[1].Setup) == "function", "SpeedTest put one entry (Setup) in the hook list, once")

local function callOnContent(sHook)
	local c = coroutine.create(function()
		for _, t in ipairs(tContentToCall) do
			if type(t[sHook]) == "function" then
				check(t[sHook]() == nil, sHook .. " returns nothing (true would count as expensive, spec 2.41)")
			end
		end
	end)
	while coroutine.status(c) ~= "dead" do
		assert(coroutine.resume(c))
	end
end

-- 3. Setup: the page events, the button, the overlay load
callOnContent("Setup")
check(line("X14", "setup") == "ok" and has("X14", "setup", "SpeedTest 0.1.1"), "Setup reported: " .. detail("X14", "setup"))
local tEvents = Results.PageEvents()
check(#tEvents == 6 and table.concat(tEvents, ",") == "SpeedTest_Ask,SpeedTest_Case,SpeedTest_Copy,SpeedTest_Done,SpeedTest_Win,SpeedTest_Write",
	"six page events registered: " .. table.concat(tEvents, ","))
check(tOverlays.SpeedTestUI and tOverlays.SpeedTestUI.sPath == "SpeedTest/UI/SpeedTestUI", "the overlay load asked at Setup")
check(select(2, Results.PageScripts()) == 0, "no page script before the overlay maps")

-- the hub page, as the game opens it (the lab swaps it and listens)
local tInitArgs = nil
local tListeners, tToPage = {}, {}
local nListens = {}
package.preload["UI.Controllers.FrontEndUI"] = function()
	local c = { Init = function(oUI, t) tInitArgs = t end, Shutdown = function() end }
	c.__index = c
	return c
end
local FrontEndUI = require("UI.Controllers.FrontEndUI")
local oHub = setmetatable({
	view = {},
	AddEventListener = function(self, sName, n, fn, arg)
		nListens[sName] = (nListens[sName] or 0) + 1
		tListeners[sName] = function(v) fn(arg, v) end
	end,
	TriggerEventAtNextAdvance = function(self, sName, ...) tToPage[#tToPage + 1] = table.pack(sName, ...) end,
}, FrontEndUI)

-- 4. a press before the page script is ready
Results.QueueAction("x14-run", "hub")
frame()
check(line("X14", "run (hub)") == "fail" and has("X14", "run (hub)", "isn't ready"), "a press before the page script is ready: " .. detail("X14", "run (hub)"))

FrontEndUI.Init(oHub, { sViewName = "FrontEnd", sViewAddress = "coui://UIGameface/Frontend.html", fnOnReadyCallback = function() end })
engineCall(tInitArgs.fnOnReadyCallback)
frames(0.2)
check(line("X14", "overlay") == "ok", "SpeedTest's overlay mapped from the tick: " .. detail("X14", "overlay"))
local sScripts, nScripts = Results.PageScripts()
check(nScripts == 1 and sScripts == "/js/mods/speedtest/page.js", "the page script on the lab's list")
check(line("X14", "page script") == "info", "the page script reported")
for _, sEvent in ipairs(tEvents) do
	check(nListens[sEvent] == 1, sEvent .. " listened for once on the hub page")
end
local function sentTo(sName)
	for i = #tToPage, 1, -1 do
		if tToPage[i][1] == sName then
			return tToPage[i]
		end
	end
end
tListeners.BEASTLab_Query(tostring(Results.Version()) .. "|0")
check(sentTo("BEASTLab_Scripts") and sentTo("BEASTLab_Scripts")[2] == "/js/mods/speedtest/page.js", "the page gets the script to import")

-- 5. the button starts run #1 on the hub page
Results.QueueAction("x14-run", "hub")
frame()
local tStart = sentTo("SpeedTest_Start")
check(tStart and tStart[2] == "1", "SpeedTest_Start sent to the hub page with the run number")
check(line("X14", "run (hub)") == "info" and has("X14", "run (hub)", "run #1 started"), "the run's start reported")
Results.QueueAction("x14-run", "hub")
frame()
check(has("X14", "run (hub)", "still going"), "a second press during the run is ignored")

-- 6. the screen cases: Lua writes the list as the game writes rows
local ROW_FIELDS = { "id", "name", "species", "gender", "maturity", "isShoal", "isExhibit", "isPregnant", "isAlpha", "storageTag",
	"auctionPrice", "auctionIsConservationCredits", "auctionTimerSeconds", "isMoving", "ratings", "colormorphLabel", "source" }
local GENES = { "size", "longevity", "fertility", "immunity" }
local function listRows()
	local root = tRoots.beastSpeedTest
	local list = root and root.tChildren.list
	return list and liveChildren(list) or {}
end
nDSCalls = 0
tListeners.SpeedTest_Write("1|50|screen-each 50")
local tWritten = sentTo("SpeedTest_Written")
check(tWritten and tWritten[2] == "1" and tWritten[3] == 50 and type(tWritten[4]) == "number" and tWritten[4] >= 0, "SpeedTest_Written answers the write")
local tRows = listRows()
check(#tRows == 50, "50 rows in beastSpeedTest/list: " .. #tRows)
local bFields, bGenes = true, true
for i, r in ipairs(tRows) do
	for _, f in ipairs(ROW_FIELDS) do
		if r.tProps[f] == nil then
			bFields = false
		end
	end
	if r.tProps.genetics ~= nil or r.sName ~= "a" .. i then
		bFields = false
	end
	local g = r.tChildren.genetics
	for _, sGene in ipairs(GENES) do
		local c = g and g.tChildren[sGene]
		if not (c and type(c.tProps.value) == "number") then
			bGenes = false
		end
	end
end
check(bFields, "every row named a<i>, with the 17 Storage fields as properties")
check(bGenes, "every row with genetics/<gene> children holding a value")
check(tRows[1].tProps.id == 100001 and tRows[50].tProps.id == 100050 and tRows[2].tProps.gender == "female", "the made-up values as expected")
check(nDSCalls == 3 + 50 * 6, "6 DataStore calls a row, plus 3 for the delete and the list: " .. nDSCalls)
tListeners.SpeedTest_Write("1|250|screen-each 250")
check(#listRows() == 250, "the next size replaces the list: " .. #listRows())

-- a case's window: the quiet time, then the case; the longest Lua frame of each
tListeners.SpeedTest_Win("1|screen-each 250|quiet")
frame(nil, 30)
tListeners.SpeedTest_Win("1|screen-each 250|case")
frame(nil, 50)
frame()
tListeners.SpeedTest_Case("1|screen-each 250|ok|250 rows: read 3.1/4.0 ms")
check(line("X14", "screen-each 250 (hub)") == "ok", "the screen case reported under X14")
local sScreen = detail("X14", "screen-each 250 (hub)")
check(string.find(sScreen, "^250 rows: read 3.1/4.0 ms; Lua write [%d.]+ ms %(delete [%d.]+ ms%); longest Lua frame 67 ms %(quiet 47 ms%)$") ~= nil,
	"page text, then the write and the frames: " .. sScreen)

-- 7. the Lua ways: one JSON string, chunks, the table
local function checkAnimals(t, n)
	if type(t) ~= "table" or #t ~= n then
		return false, "count " .. tostring(type(t) == "table" and #t)
	end
	for i, a in ipairs(t) do
		if a.id ~= 100000 + i or a.name ~= "Animal " .. i or type(a.genetics) ~= "table" then
			return false, "animal " .. i
		end
		for _, f in ipairs(ROW_FIELDS) do
			if a[f] == nil then
				return false, "field " .. f .. " of " .. i
			end
		end
		for _, sGene in ipairs(GENES) do
			if type(a.genetics[sGene]) ~= "number" then
				return false, "gene " .. sGene .. " of " .. i
			end
		end
	end
	return true
end
tListeners.SpeedTest_Win("1|json 50|quiet")
frame()
tListeners.SpeedTest_Win("1|json 50|case")
tListeners.SpeedTest_Ask("1|1.json.50.0|50|json|json 50")
local tJson = sentTo("SpeedTest_Json")
check(tJson and tJson[2] == "1.json.50.0" and tJson[3] == 100000 * 50 + 1275 and type(tJson[4]) == "string", "SpeedTest_Json: trial, id sum, text")
local bParsed, tDecoded = pcall(decodeJson, tJson and tJson[4] or "")
check(bParsed, "the JSON parses: " .. tostring(tDecoded))
local bOk, sWhy = checkAnimals(bParsed and tDecoded or nil, 50)
check(bOk, "the JSON holds the 50 animals: " .. tostring(sWhy))
check(bParsed and tDecoded[1].species == "Thomson's Gazelle" and tDecoded[18].colormorphLabel == "[ColourMorph_Leucistic]" and tDecoded[17].isExhibit == true,
	"strings and booleans survive")
tListeners.SpeedTest_Ask("1|1.json.50.1|50|json|json 50")
frame()
tListeners.SpeedTest_Case("1|json 50|ok|50 animals: to data 0.9/1.1 ms")
local sJsonCase = detail("X15", "json 50 (hub)")
check(line("X15", "json 50 (hub)") == "ok" and string.find(sJsonCase, "Lua encode [%d.]+/[%d.]+ ms, send call [%d.]+/[%d.]+ ms; JSON %d+ KB; longest Lua frame") ~= nil,
	"the json case reported under X15 with the Lua numbers: " .. sJsonCase)

tListeners.SpeedTest_Ask("1|1.chunks.1000.0|1000|chunks|chunks 1000")
local tParts, nParts = {}, nil
for _, t in ipairs(tToPage) do
	if t[1] == "SpeedTest_Chunk" and t[2] == "1.chunks.1000.0" then
		check(t[3] == 100000 * 1000 + 500500, "every chunk carries the id sum")
		tParts[t[4]] = t[6]
		nParts = t[5]
	end
end
local bSized = true
for i = 1, nParts or 0 do
	if type(tParts[i]) ~= "string" or #tParts[i] > 12000 or (i < nParts and #tParts[i] ~= 12000) then
		bSized = false
	end
end
check(nParts and nParts > 10 and #tParts == nParts and bSized, "1000 animals in full 12,000-character chunks: " .. tostring(nParts))
local bJoined, tJoined = pcall(decodeJson, table.concat(tParts))
check(bJoined and checkAnimals(tJoined, 1000), "the chunks join into the 1000 animals")
tListeners.SpeedTest_Case("1|chunks 1000|ok|1000 animals")
check(has("X15", "chunks 1000 (hub)", "(" .. tostring(nParts) .. " chunks)"), "the chunk count reported: " .. detail("X15", "chunks 1000 (hub)"))

-- 0.1.1: the table case encodes nothing (its size was counted at the
-- size's write, outside the case windows; review of PR #9)
local nFormats = 0
local fnFormat = string.format
string.format = function(...) nFormats = nFormats + 1; return fnFormat(...) end
tListeners.SpeedTest_Ask("1|1.table.250.0|250|table|table 250")
string.format = fnFormat
check(nFormats < 20, "the table case encodes no JSON in its window: " .. nFormats .. " string.format calls")
local tTable = sentTo("SpeedTest_Table")
check(tTable and tTable[2] == "1.table.250.0" and tTable[3] == 100000 * 250 + 31375 and checkAnimals(tTable[4], 250), "SpeedTest_Table: the Lua table of 250 animals")
tListeners.SpeedTest_Case("1|table 250|ok|250 animals")
check(has("X15", "table 250 (hub)", "Lua encode 0.0/0.0 ms"), "the table case: nothing to encode: " .. detail("X15", "table 250 (hub)"))
check(has("X15", "table 250 (hub)", "JSON 1"), "its JSON size still reported, from the write: " .. detail("X15", "table 250 (hub)"))

local nSent = #tToPage
nFormats = 0
string.format = function(...) nFormats = nFormats + 1; return fnFormat(...) end
tListeners.SpeedTest_Ask("1|x|99999|table|table big")
string.format = fnFormat
check(#tToPage == nSent + 1 and #tToPage[#tToPage][4] == 2500, "a size over 2500 is held at 2500")
check(nFormats < 20, "a table case for a size never written encodes nothing either: " .. nFormats)
nSent = #tToPage
tListeners.SpeedTest_Ask("7|x|50|json|json 50")
tListeners.SpeedTest_Write("7|50|screen-each 50")
check(#tToPage == nSent, "events from another run are ignored")

-- 8. copies before the biggest cases, then the end of the run
tListeners.SpeedTest_Copy("before size 2500")
check(sClipboard and string.find(sClipboard, "Copied X14 before size 2500 (hub)", 1, true), "results copied before the biggest size")
tListeners.SpeedTest_Done("1|ok|20 cases, 0 failed, 61 s on the page clock")
check(line("X14", "run (hub)") == "ok" and has("X14", "run (hub)", "run #1: 20 cases, 0 failed, 61 s on the page clock; done at"), "the run's end reported: " .. detail("X14", "run (hub)"))
check(#listRows() == 0, "the list deleted at the end of the run")
check(sClipboard and string.find(sClipboard, "Copied X14 run (hub) ended", 1, true), "results copied at the end of the run")

-- 9. a world change stops a run; a press off the hub and park is refused
Results.QueueAction("x14-run", "hub")
frame()
check(sentTo("SpeedTest_Start")[2] == "2", "run #2 started")
tListeners.SpeedTest_Write("2|50|screen-each 50")
check(#listRows() == 50, "run #2 wrote its list")
sWorld = "loadingscreen"
frame()
check(#listRows() == 0, "a run stopped by a world change deletes its list (0.1.1)")
check(line("X14", "run (hub)") == "fail" and has("X14", "run (hub)", "run #2 interrupted"), "a world change stops the run: " .. detail("X14", "run (hub)"))
check(sentTo("SpeedTest_Stop") and sentTo("SpeedTest_Stop")[2] == "2", "the page is told to stop")
Results.QueueAction("x14-run", "page")
frame()
check(line("X14", "run") == "fail", "a press off the main menu and parks is refused")
sWorld = "startscreenglobe"
frames(0.2)
check(line("lab", "tick x14") == nil, "SpeedTest's tick never failed")
check(line("lab", "page event SpeedTest_Case") == nil and line("lab", "page event SpeedTest_Ask") == nil, "no page event handler failed")

-- a run still going at the quit: its list goes with the quit steps
Results.QueueAction("x14-run", "hub")
frame()
tListeners.SpeedTest_Write("3|50|screen-each 50")
check(#listRows() == 50, "run #3 wrote its list")

-- 10. quit: the overlay is unmapped in OnPrepareToShutdown
local coShut = coroutine.create(function() GameScript.OnPrepareToShutdown({}) end)
while coroutine.status(coShut) ~= "dead" do
	assert(coroutine.resume(coShut))
end
check(tOverlays.SpeedTestUI.bUnloaded and not tOverlays.SpeedTestUI.bMapped, "SpeedTest's overlay unmapped and unloaded at quit")
check(#listRows() == 0, "a list left at the quit is deleted (0.1.1)")

print(string.format("session: %d passed, %d failed", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
