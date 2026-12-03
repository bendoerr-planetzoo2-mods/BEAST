-----------------------------------------------------------------------
--  Offline test of FetchTest 0.1.1 (lab/x19) with BEASTLab 0.5.2, as
--  session S11 runs them, with stand-ins for the game: the DataStore
--  lists (read-only: GetNoCreateDataStoreContext and
--  GetDataStoreContextAsTable), the park's world APIs, worlds, the
--  clipboard. The stand-in calls advance the performance timer by a
--  set cost per animal or row, so the per-animal numbers can be checked.
--
--  Run from the repo root with a Lua 5.3 interpreter, e.g. cobra-tools':
--    lua.exe lab\tests\test_x19.lua
--  Grade: offline.
-----------------------------------------------------------------------
local DIRS = { "lab/BEASTLab/Main/", "lab/x19/FetchTest/Main/" }
local nFailed, nPassed = 0, 0

local function check(bOk, sWhat)
	if bOk then
		nPassed = nPassed + 1
	else
		nFailed = nFailed + 1
		print("FAIL: " .. sWhat)
	end
end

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
-- api stand-ins
-----------------------------------------------------------------------
local FRAME = 1 / 30
local nTime, nPerf = 0, 0     -- nPerf in whole microseconds: this Lua's floats are 32-bit
local sWorld = "startscreenglobe"
local tOverlays, sClipboard = {}, nil
local tViews, nHandles = {}, 0
local function view(v) return tViews[v] end

-- the game's lists: path -> rows (made by the "game"; the pack only reads)
local tLists = {}
local function makeRows(n, sGeneKey)
	local t = {}
	for i = 1, n do
		local row = { id = 1000 + i, name = "Animal " .. i, species = "Meerkat", gender = "female", maturity = "adult" }
		row[sGeneKey] = sGeneKey == "genetics" and { size = { value = 0.5 }, longevity = { value = 0.6 } } or { list = { Size = { value = 0.5 } } }
		t["animal_" .. i] = row
	end
	return t
end
local US_ROW, US_DATA, US_GENES, US_PARENTS = 20, 25, 6, 10   -- stand-in costs, microseconds
local tReads, nCreates = {}, 0
local bNoWorldAPIs = false

local animals = {
	GetUIAnimalListDataForIDs = function(self, tIDs)
		nPerf = nPerf + #tIDs * US_DATA
		local t = {}
		for _, e in ipairs(tIDs) do
			t[e] = { sName = "A" .. e, sSpecies = "Meerkat", nGender = 1, nAge = 3.2, bAlive = true }
		end
		return t
	end,
	GetGenes = function(self, e) nPerf = nPerf + US_GENES; return { 0.5, 0.6, 0.7, 0.8 } end,
	EntityIDToAnimalGUID = function(self, e) nPerf = nPerf + US_PARENTS // 2; return "guid" .. e end,
	GetParents = function(self, guid) nPerf = nPerf + US_PARENTS // 2; return { "m", "f" } end,
}
local nAnimals = 520
local helpers = {
	AnimalListType_Habitat = 7,
	GetAllAnimalEntities = function(self, nType)
		assert(nType == 7, "the habitat list")
		local t = {}
		for i = 1, nAnimals do
			t[i] = 5000 + i
		end
		return t
	end,
}

api = {
	debug = { Trace = function() end, Assert = function(b, s) assert(b, s) end },
	time = {
		GetTotalTimeUnscaled = function() return nTime end,
		GetPerformanceTimer = function() return nPerf end,
		DiffPerformanceTimers = function(a, b) return a - b end,
		PerformanceTimeToMilliseconds = function(n) return n / 1000 end,
	},
	world = {
		GetCurrent = function() return sWorld end,
		GetWorldAPIs = function()
			if bNoWorldAPIs then
				return nil
			end
			return { animals = animals, animalsDataHelpers = helpers }
		end,
	},
	content = { GetLoadedContentPackDebugNames = function() return { "BEASTLab", "Content0", "FetchTest" } end },
	input = {
		CopyToClipboard = function(s) sClipboard = s end,
		GetFromClipboard = function() return sClipboard end,
	},
	ui2 = {
		LoadOverlay = function(sName, sPath) tOverlays[sName] = { sPath = sPath, nAsked = nTime } end,
		IsOverlayLoaded = function(sName) local t = tOverlays[sName]; return t ~= nil and nTime - t.nAsked >= 0.05 end,
		MapResources = function(sName) tOverlays[sName].bMapped = true end,
		UnmapResources = function(sName) tOverlays[sName].bMapped = false end,
		AreResourcesUnmapped = function(sName) return not tOverlays[sName].bMapped end,
		UnloadOverlay = function(sName) tOverlays[sName].bUnloaded = true end,
		CreateView = function(sName)
			nHandles = nHandles + 1
			local h = { nHandle = nHandles }
			tViews[h] = { sName = sName, tEvents = {} }
			tViews[#tViews + 1] = h
			return h
		end,
		ViewLoad = function() end,
		EnableViewRenderToScreen = function() end,
		DisableViewRenderToScreen = function() end,
		SetViewReadyForBindingsCallback = function(h, fn, arg) view(h).fnBindings = function() fn(arg) end end,
		SetViewBindingsReleasedCallback = function() end,
		RegisterForEvent = function(h, sName, n, fn, arg) view(h).tEvents[sName] = function(...) fn(arg, ...) end end,
		RequestRegisterForEvent = function(h, sName, n, fn, arg) view(h).tEvents[sName] = function(...) fn(arg, ...) end; return { sName = sName } end,
		TriggerEventAtNextAdvance = function() end,
		DestroyView = function(h) view(h).bDestroyed = true end,
		GetNoCreateDataStoreContext = function(...)
			local sKey = table.concat({ ... }, "/")
			if tLists[sKey] == nil then
				return nil
			end
			return { sKey = sKey }
		end,
		GetDataStoreContext = function() nCreates = nCreates + 1; return {} end,
		CreateDataStoreContext = function() nCreates = nCreates + 1; return {} end,
		GetDataStoreContextAsTable = function(ctx)
			local t = tLists[ctx.sKey]
			assert(t ~= nil, "a read of a list the game has dropped")
			local n = 0
			for _ in pairs(t) do
				n = n + 1
			end
			nPerf = nPerf + n * US_ROW
			tReads[#tReads + 1] = { nTime = nTime, sKey = ctx.sKey, sClip = sClipboard }
			return t
		end,
	},
}

-- UI2.ViewWrapper (for the lab's check page)
local ViewWrapper = {}
ViewWrapper.__index = ViewWrapper
function ViewWrapper:new() return setmetatable({}, self) end
function ViewWrapper:Init(t)
	self.sViewAddress = t.sViewAddress
	self.tOnReadyCallbacks, self.tActiveListeners = {}, {}
	self.view = api.ui2.CreateView(t.sViewName)
	if t.fnOnReadyCallback then table.insert(self.tOnReadyCallbacks, t.fnOnReadyCallback) end
	api.ui2.SetViewReadyForBindingsCallback(self.view, self._OnLoaded, self)
end
function ViewWrapper:_OnLoaded() api.ui2.RegisterForEvent(self.view, "OnReady", 0, self._OnReadyCallback, self) end
function ViewWrapper:_OnReadyCallback() for _, fn in ipairs(self.tOnReadyCallbacks) do fn() end end
function ViewWrapper:Shutdown() api.ui2.DestroyView(self.view); self.view = nil end
function ViewWrapper:AddEventListener(sName, n, fn, arg)
	local handle
	handle = api.ui2.RequestRegisterForEvent(self.view, sName, n, function(...) if self.tActiveListeners[handle] then fn(...) end end, arg)
	self.tActiveListeners[handle] = sName
	return handle
end
function ViewWrapper:TriggerEventAtNextAdvance() end
package.loaded["ui2.viewwrapper"] = ViewWrapper
local function viewNamed(sName)
	for _, h in ipairs(tViews) do
		if view(h).sName == sName then
			return h
		end
	end
end

package.loaded["game.gamescript"] = { OnAdvance = function() end, OnPrepareToShutdown = function() end }
package.loaded["environment.environment"] = { _LoadManagerModule = function() return {} end }
local GameScript = package.loaded["game.gamescript"]
local function frame(nMs)
	nTime = nTime + FRAME
	nPerf = nPerf + math.floor((nMs or 1000 * FRAME) * 1000)
	GameScript.OnAdvance({}, FRAME)
end

-----------------------------------------------------------------------
-- 1. boot, Setup
-----------------------------------------------------------------------
local Lab = require("Database.BEASTLabLuaDatabase")
local Results = package.loaded["beastlab.results"]
local Pack = require("Database.FetchTestLuaDatabase")
check(type(Pack.AddContentToCall) == "function", "FetchTest's database module loads")
local function line(sCheck)
	for s in string.gmatch(Results.PageText() .. "\n", "([^\n]*)\n") do
		local _, sT, sC, sStatus, _, sDetail = string.match(s, "^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
		if sT == "X19" and sC == sCheck then
			return sStatus, sDetail
		end
	end
end
local function detail(sCheck) return select(2, line(sCheck)) or "" end
local function has(sCheck, sText) return string.find(detail(sCheck), sText, 1, true) ~= nil end

local tContent = {}
local co = coroutine.create(function()
	Lab.AddContentToCall(tContent)
	Pack.AddContentToCall(tContent)
	Pack.AddContentToCall(tContent)
end)
for _ = 1, 1000 do
	if coroutine.status(co) == "dead" then
		break
	end
	assert(coroutine.resume(co))
	nTime = nTime + FRAME
	local h = viewNamed("BEASTLabCheck")
	if h and not view(h).bSent then
		view(h).bSent = true
		view(h).fnBindings()
		view(h).tEvents.OnReady()
	end
end
check(#tContent == 1, "FetchTest put one entry in the hook list, once")
tContent[1].Setup()
check(line("setup") == "ok" and has("setup", "FetchTest 0.1.1"), "Setup reported: " .. detail("setup"))
check(select(2, string.gsub(Results.PageText(), "#action\tx19%-fetch\tX19: time Lua's fetches", "")) == 1, "one panel button")

check(line("lua numbers") == "info" and has("lua numbers", "0.07 prints as"), "the Lua number types reported: " .. detail("lua numbers"))

local function runUntilDone(sWhere, nMax)
	for _ = 1, nMax or 2000 do
		frame()
		local s = line("run (" .. sWhere .. ")")
		if s == "ok" or s == "fail" then
			return s
		end
	end
end

-----------------------------------------------------------------------
-- 2. a park run: the animal API calls and the Animals list on screen
-----------------------------------------------------------------------
sWorld = "sandbox"
tLists["management/animals/animals/list"] = makeRows(520, "geneticsTooltip")
-- 0.1.1: in S11 the park's clicks came through the hub page's panel; the
-- place comes from the world, so this is a park run
Results.QueueAction("x19-fetch", "hub")
frame()
check(has("run (park)", "in world sandbox (clicked on the hub page)"), "a click from the hub page in a park world starts a park run")
check(line("run (park)") == "info" and has("run (park)", "run #1 started") and has("run (park)", "lists: park animals"), "the park run starts: " .. detail("run (park)"))
check(line("lua list storage (park)") == "info" and has("lua list storage (park)", "not on screen"), "lists not on screen are reported, not read")
Results.QueueAction("x19-fetch", "park")
frame()
check(has("run (park)", "still going"), "a second press during the run is ignored")
local sStatus = runUntilDone("park")
check(sStatus == "ok", "the park run ends ok: " .. detail("run (park)"))
check(line("animal api (park)") == "ok" and has("animal api (park)", "520 habitat animals"), "the animal API line: " .. detail("animal api (park)"))
check(has("animal api (park)", "all at once 13.00/13.00 ms = 25.0 us an animal") and has("animal api (park)", "in 50s 13.00/13.00 ms = 25.0 us"),
	"list data per animal, at once and in 50s: " .. detail("animal api (park)"))
check(has("animal api (park)", "520 records of 5 fields"), "the records counted")
check(has("animal genes and parents (park)", "GetGenes 3.12/3.12 ms = 6.0 us an animal (520 tables)") and has("animal genes and parents (park)", "= 10.0 us an animal (520 found)"),
	"genes and parents per animal: " .. detail("animal genes and parents (park)"))
check(line("lua list park animals (park)") == "ok" and has("lua list park animals (park)", "520 rows: GetDataStoreContextAsTable 10.40/10.40 ms (median/max of 5) = 20.0 us a row"),
	"the Animals list read from Lua: " .. detail("lua list park animals (park)"))
check(has("lua list park animals (park)", "genes in 520 of 520 rows") and has("lua list park animals (park)", "first row's keys: gender,geneticsTooltip,id,maturity,name,species"),
	"its rows' shape: " .. detail("lua list park animals (park)"))
check(#tReads == 5, "five reads of the list: " .. #tReads)
check(tReads[1] and tReads[1].sClip and string.find(tReads[1].sClip, "Copied X19 before the first list read (park)", 1, true), "results copied before the first read")
local bSpread = true
for i = 2, #tReads do
	if tReads[i].nTime - tReads[i - 1].nTime < 15 * FRAME - 1e-9 then
		bSpread = false
	end
end
check(bSpread, "one read every 16 frames, never two in a frame")
check(has("run (park)", "longest Lua frame 46 ms (quiet 33 ms)"), "the longest Lua frame against the quiet time: " .. detail("run (park)"))
check(sClipboard and string.find(sClipboard, "Copied X19 run (park) ended", 1, true), "results copied at the end")
check(nCreates == 0, "nothing created in the DataStore")

-----------------------------------------------------------------------
-- 3. a hub run: Storage and the Market; a list that goes away mid-run
-----------------------------------------------------------------------
sWorld = "startscreenglobe"
tLists = { ["hubAnimalsData/animalStorageData/list"] = makeRows(199, "genetics"), ["hubAnimalsData/animalMarketData/list"] = makeRows(12, "genetics") }
tReads = {}
Results.QueueAction("x19-fetch", "hub")
frame()
check(has("run (hub)", "run #2 started") and has("run (hub)", "lists: storage, market"), "the hub run: " .. detail("run (hub)"))
check(line("lua list park animals (hub)") == "info", "the park's list is not on screen in the hub")
check(line("animal api (hub)") == nil, "no animal API calls in the hub")
for _ = 1, 120 do
	frame()
end
tLists["hubAnimalsData/animalMarketData/list"] = nil   -- the game drops the Market list
sStatus = runUntilDone("hub")
check(sStatus == "ok", "the hub run ends: " .. detail("run (hub)"))
check(line("lua list storage (hub)") == "ok" and has("lua list storage (hub)", "199 rows") and has("lua list storage (hub)", "20.0 us a row"), "Storage read from Lua: " .. detail("lua list storage (hub)"))
check(line("lua list market (hub)") == "fail" and has("lua list market (hub)", "the list went away during the run"), "a list dropped mid-run is not read: " .. detail("lua list market (hub)"))
-- 0.1.1: a later run with Storage off screen keeps Storage's earlier result
for _ = 1, 20 do
	frame()
end
tLists["hubAnimalsData/animalStorageData/list"] = nil
Results.QueueAction("x19-fetch", "hub")
runUntilDone("hub")
check(line("lua list storage (hub)") == "ok" and has("lua list storage (hub)", "199 rows"), "a later 'not on screen' doesn't replace an earlier result: " .. detail("lua list storage (hub)"))
check(nCreates == 0, "still nothing created in the DataStore")

-----------------------------------------------------------------------
-- 4. refusals and stops
-----------------------------------------------------------------------
sWorld = "loadingscreen"
Results.QueueAction("x19-fetch", "hub")
frame()
check(line("run") == "fail" and has("run", "pressed in world loadingscreen"), "a press on the loading screen is refused: " .. detail("run"))
sWorld = "startscreenglobe"
sWorld = "sandbox"
bNoWorldAPIs = true
Results.QueueAction("x19-fetch", "park")
frame()
check(line("animal api (park)") == "fail" and has("animal api (park)", "no world APIs"), "no world APIs: reported")
bNoWorldAPIs = false
for _ = 1, 40 do
	frame()
end
tLists["management/animals/animals/list"] = makeRows(10, "geneticsTooltip")
sStatus = runUntilDone("park")
Results.QueueAction("x19-fetch", "park")
frame()
frames = nil
frame()
sWorld = "loadingscreen"
frame()
check(line("run (park)") == "fail" and has("run (park)", "interrupted"), "a world change stops a run: " .. detail("run (park)"))
check(line("lab", "tick x19") == nil, "FetchTest's tick never failed")

print(string.format("session: %d passed, %d failed", nPassed, nFailed))
if nFailed > 0 then
	os.exit(1)
end
