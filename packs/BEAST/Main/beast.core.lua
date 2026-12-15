-----------------------------------------------------------------------
--  BEAST.Core: boot, the version rule and registration.
--  Spec docs/2026-12-01 Initial Spec.md 4.1, 4.6; phase 1 plan 3.9, 5a.
--
--  Registration (4.1): a mod's LuaDatabase inserts a small table holding
--  AddBEASTMod into the game's content list in its AddContentToCall.
--  BEAST collects them in Setup, which the game runs only after every
--  pack has joined the list (2.35), so pack order doesn't matter.
--  BEAST walks the content list itself, each entry in its own pcall:
--  the game's CallOnContent has no pcall, so one mod whose AddBEASTMod
--  throws would stop every pack after it (phase 1 plan 9).
--
--  Version rule (3.9): versions are strings of one to three whole
--  numbers joined by dots; missing parts count as 0. A mod loads when
--  BEAST has the same major version as its needsBEAST and is at least
--  that version (owner 2026-12-03: a mod for 0.1 doesn't load on 1.0).
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local pairs    = global.pairs
local ipairs   = global.ipairs
local string   = global.string
local table    = global.table

local Core = module(...)

local VERSION  = "0.1.0"
local NAME_MAX = 40
-- the AddBEASTMod fields BEAST knows (5a); others are logged and ignored
local FIELDS   = { name = true, version = true, needsBEAST = true, overlay = true, hub = true, park = true, onPage = true, tick = true, onWorld = true, store = true, settings = true, pages = true }
local PAGE_FIELDS = { css = true, scripts = true }

Core.VERSION = VERSION

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
S.sVersion = VERSION
S.tMods = S.tMods or {}          -- registered mods, in content-list order
S.tModsByName = S.tModsByName or {}
S.tSkipped = S.tSkipped or {}    -- { sName, sWhy }
S.tEntryMods = S.tEntryMods or {} -- content entry -> names of the mods its AddBEASTMod registered (hook owners)

local Log = nil
local function log(sLevel, sSource, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or nil
	end
	if Log ~= nil then
		pcall(Log.Append, sLevel, sSource, sText)
	end
end

-- one of BEAST's modules, or nil (logged)
local function need(sName)
	local bOk, t = pcall(global.require, sName)
	if bOk and type(t) == "table" then
		return t
	end
	log("error", "BEAST", sName .. " didn't load: " .. tostring(t))
	return nil
end

-----------------------------------------------------------------------
-- Versions (3.9). Parts are kept as digit strings and compared by
-- length, then by text: exact for any size, with no number type
-- involved (the game's Lua numbers are 32-bit floats, 2.73).
-----------------------------------------------------------------------
local function parseVersion(v)
	if type(v) ~= "string" then
		return nil, "is a " .. type(v) .. ", not a string such as \"0.1\""
	end
	if #v > 40 or not (string.find(v, "^%d+$") or string.find(v, "^%d+%.%d+$") or string.find(v, "^%d+%.%d+%.%d+$")) then
		return nil, "\"" .. string.sub(v, 1, 40) .. "\" is not one to three whole numbers joined by dots"
	end
	local t = {}
	for sPart in string.gmatch(v, "%d+") do
		t[#t + 1] = (string.gsub(sPart, "^0+(%d)", "%1"))
	end
	while #t < 3 do
		t[#t + 1] = "0"
	end
	return t
end

local function comparePart(a, b)
	if #a ~= #b then
		return #a < #b and -1 or 1
	end
	if a == b then
		return 0
	end
	return a < b and -1 or 1
end

local function compareVersions(tA, tB)
	for i = 1, 3 do
		local n = comparePart(tA[i], tB[i])
		if n ~= 0 then
			return n
		end
	end
	return 0
end

local function versionText(t)
	return table.concat(t, ".")
end

-- the normal form ("0.1" -> "0.1.0"), or nil and the reason
Core.ParseVersion = function(v)
	local t, sWhy = parseVersion(v)
	if t == nil then
		return nil, sWhy
	end
	return versionText(t)
end

-- -1, 0 or 1; nil and the reason when either isn't a version
Core.CompareVersions = function(vA, vB)
	local tA, sWhyA = parseVersion(vA)
	if tA == nil then
		return nil, sWhyA
	end
	local tB, sWhyB = parseVersion(vB)
	if tB == nil then
		return nil, sWhyB
	end
	return compareVersions(tA, tB)
end

-- nil when a mod that needs vNeeds can load on BEAST sHave (default:
-- this BEAST); otherwise the reason
Core.VersionProblem = function(vNeeds, sHave)
	local tNeeds, sWhy = parseVersion(vNeeds)
	if tNeeds == nil then
		return "needsBEAST " .. sWhy
	end
	local tHave = parseVersion(sHave or VERSION)
	if tHave == nil then
		return "BEAST's own version " .. tostring(sHave) .. " isn't a version"
	end
	if comparePart(tNeeds[1], tHave[1]) < 0 then
		return "written for BEAST " .. tNeeds[1] .. ".x; this is BEAST " .. versionText(tHave)
	end
	if compareVersions(tHave, tNeeds) < 0 then
		return "needs BEAST " .. versionText(tNeeds) .. " or a newer " .. tNeeds[1] .. ".x; this is BEAST " .. versionText(tHave)
	end
	return nil
end

-----------------------------------------------------------------------
-- Registration (4.1, 5a)
-----------------------------------------------------------------------
local function stringList(v, sWhat)
	if v == nil then
		return {}
	end
	if type(v) ~= "table" then
		return nil, sWhat .. " is a " .. type(v) .. ", not a list"
	end
	local n = 0
	for _, s in pairs(v) do
		n = n + 1
		if type(s) ~= "string" then
			return nil, sWhat .. " holds a " .. type(s) .. ": only strings"
		end
	end
	local t = {}
	for i, s in ipairs(v) do
		t[i] = s
	end
	if #t ~= n then
		return nil, sWhat .. " is not a list (keys 1, 2, 3 ...)"
	end
	return t
end

local function pageSpec(v, sWhere)
	if v == nil then
		return nil
	end
	if type(v) ~= "table" then
		return nil, sWhere .. " is a " .. type(v) .. ", not a table"
	end
	local tCss, sWhyCss = stringList(v.css, sWhere .. ".css")
	if tCss == nil then
		return nil, sWhyCss
	end
	local tScripts, sWhyScripts = stringList(v.scripts, sWhere .. ".scripts")
	if tScripts == nil then
		return nil, sWhyScripts
	end
	-- paths under the page's UIGameface root, inside the mod's own folders
	for _, s in ipairs(tCss) do
		if not string.find(s, "^css/[%w_%-/%.]+%.css$") or string.find(s, "%.%.") or string.find(s, "//") then
			return nil, sWhere .. ".css \"" .. string.sub(s, 1, 80) .. "\" is not a css/....css path"
		end
	end
	for _, s in ipairs(tScripts) do
		if not string.find(s, "^js/[%w_%-/%.]+%.js$") or string.find(s, "%.%.") or string.find(s, "//") then
			return nil, sWhere .. ".scripts \"" .. string.sub(s, 1, 80) .. "\" is not a js/....js path"
		end
	end
	for k in pairs(v) do
		if not PAGE_FIELDS[k] then
			return nil, sWhere .. " has an unknown field " .. tostring(k)
		end
	end
	return { tCss = tCss, tScripts = tScripts }
end

-- the mod's record, or nil and the reason it's skipped
local function checkMod(tMod)
	if type(tMod) ~= "table" then
		return nil, "AddBEASTMod gave a " .. type(tMod) .. ", not a table"
	end
	local sName = tMod.name
	if type(sName) ~= "string" or #sName > NAME_MAX or not string.find(sName, "^%a[%w_]*$") then
		return nil, "name must be a string of letters, digits and _, starting with a letter, at most " .. NAME_MAX .. " long"
	end
	if string.upper(sName) == "BEAST" then
		return nil, "BEAST is BEAST's own name (its own hooks and log lines use it)"
	end
	if S.tModsByName[sName] ~= nil then
		return nil, "a mod named " .. sName .. " is already registered"
	end
	local sVersion, sWhy = Core.ParseVersion(tMod.version)
	if sVersion == nil then
		return nil, "version " .. sWhy
	end
	local sProblem = Core.VersionProblem(tMod.needsBEAST)
	if sProblem ~= nil then
		return nil, sProblem
	end
	if tMod.overlay ~= nil and type(tMod.overlay) ~= "string" then
		return nil, "overlay is a " .. type(tMod.overlay) .. ", not a string"
	end
	if tMod.onPage ~= nil and type(tMod.onPage) ~= "function" then
		return nil, "onPage is a " .. type(tMod.onPage) .. ", not a function"
	end
	local tHub, sWhyHub = pageSpec(tMod.hub, "hub")
	if sWhyHub ~= nil then
		return nil, sWhyHub
	end
	local tPark, sWhyPark = pageSpec(tMod.park, "park")
	if sWhyPark ~= nil then
		return nil, sWhyPark
	end
	-- the mod's own pages (phase 4 plan 5d E1; TCM plan B4): checked by BEAST.ModPages
	local tModPages = nil
	if tMod.pages ~= nil then
		local ModPages = need("BEAST.ModPages")
		if ModPages == nil then
			return nil, "it has pages, and BEAST's pages module didn't load"
		end
		local sWhyPages
		tModPages, sWhyPages = ModPages.Check(tMod.pages, { hub = tHub ~= nil and #tHub.tScripts > 0, park = tPark ~= nil and #tPark.tScripts > 0 })
		if tModPages == nil then
			return nil, sWhyPages
		end
	end
	-- a tick (4.11; phase 2 plan step 2): checked by BEAST.Tick
	local tTick = nil
	if tMod.tick ~= nil then
		local Tick = need("BEAST.Tick")
		if Tick == nil then
			return nil, "it has a tick, and BEAST's tick module didn't load"
		end
		local sWhyTick
		tTick, sWhyTick = Tick.Check(tMod.tick)
		if tTick == nil then
			return nil, sWhyTick
		end
	end
	-- world events (4.13; phase 2 plan step 3): checked by BEAST.World
	local tOnWorld = nil
	if tMod.onWorld ~= nil then
		local World = need("BEAST.World")
		if World == nil then
			return nil, "it has onWorld, and BEAST's world module didn't load"
		end
		local sWhyWorld
		tOnWorld, sWhyWorld = World.Check(tMod.onWorld)
		if tOnWorld == nil then
			return nil, sWhyWorld
		end
	end
	-- a store slot (4.12; phase 2 plan step 4): checked by BEAST.Store
	local tStore = nil
	if tMod.store ~= nil then
		local Store = need("BEAST.Store")
		if Store == nil then
			return nil, "it has a store, and BEAST's store module didn't load"
		end
		local sWhyStore
		tStore, sWhyStore = Store.Check(tMod.store)
		if tStore == nil then
			return nil, sWhyStore
		end
	end
	-- declared settings (phase 4 plan 5d E4): checked by BEAST.Settings
	local tSettings = nil
	if tMod.settings ~= nil then
		local Settings = need("BEAST.Settings")
		if Settings == nil then
			return nil, "it has settings, and BEAST's settings module didn't load"
		end
		local sWhySettings
		tSettings, sWhySettings = Settings.Check(tMod.settings)
		if tSettings == nil then
			return nil, sWhySettings
		end
	end
	local tUnknown = {}
	for k in pairs(tMod) do
		if not FIELDS[k] then
			tUnknown[#tUnknown + 1] = tostring(k)
		end
	end
	table.sort(tUnknown)
	return {
		sName = sName,
		sVersion = sVersion,
		sNeeds = Core.ParseVersion(tMod.needsBEAST),
		sOverlay = tMod.overlay,
		tHub = tHub,
		tPark = tPark,
		fnOnPage = tMod.onPage,
		tTick = tTick,
		tOnWorld = tOnWorld,
		tStore = tStore,
		tSettings = tSettings,
		tModPages = tModPages,
		sStatus = "registered",
	}, nil, tUnknown
end

local function addModRaw(tMod)
	local bOk, tRec, sWhy, tUnknown = pcall(checkMod, tMod)
	if not bOk then
		tRec, sWhy = nil, "its table couldn't be read: " .. tostring(tRec)
	end
	local bNamed, sName = pcall(function() return tMod.name end)
	sName = (bNamed and type(sName) == "string") and string.sub(sName, 1, NAME_MAX) or "?"
	if tRec == nil then
		S.tSkipped[#S.tSkipped + 1] = { sName = sName, sWhy = sWhy }
		log("warn", "BEAST", "skipped mod " .. sName .. ": " .. tostring(sWhy))
		return
	end
	S.tMods[#S.tMods + 1] = tRec
	S.tModsByName[tRec.sName] = tRec
	log("info", "BEAST", "registered " .. tRec.sName .. " " .. tRec.sVersion .. " (needs BEAST " .. tRec.sNeeds .. ")")
	if #tUnknown > 0 then
		log("info", tRec.sName, "unknown AddBEASTMod fields ignored: " .. table.concat(tUnknown, ", "))
	end
	-- the mod's handle (3.13): what is per mod, reached only through it
	local tHandle = {}
	if tRec.tStore ~= nil then
		local Store = need("BEAST.Store")
		tHandle.store = Store.Handle(tRec)
		Store.Added(tRec)
	end
	-- the franchise server's errors (phase 4 plan 5d E7): once, best at registration,
	-- local fnStop = handle:AddServerErrorListener(function(nError, sName, nRequestType) end);
	-- a dot call works too. Returns the function that removes it, or false (BEAST.Errors)
	tHandle.AddServerErrorListener = function(a, b)
		local fn = a
		if a == tHandle then
			fn = b
		end
		local Errors = need("BEAST.Errors")
		if Errors == nil then
			return false
		end
		return Errors.AddListener(tRec, fn)
	end
	-- settings (phase 4 plan 5d E4): handle.beastSettings for every mod,
	-- handle.settings for a mod that declared some
	local Settings = need("BEAST.Settings")
	if Settings ~= nil then
		Settings.Added(tRec)
		Settings.Handle(tRec, tHandle)
	end
	-- its pages (phase 4 plan 5d E1): handle.page(name), for a mod that declared some
	if tRec.tModPages ~= nil then
		local ModPages = need("BEAST.ModPages")
		if ModPages ~= nil then
			ModPages.Handle(tRec, tHandle)
		end
	end
	tRec.tHandle = tHandle
	return tHandle
end

-- the fnAdd a mod's AddBEASTMod gets: the mod's handle, or nil when the
-- mod is skipped (3.13); never raises into the mod's code
local function addMod(tMod)
	local bOk, vHandle = pcall(addModRaw, tMod)
	if not bOk then
		log("error", "BEAST", "registering a mod failed: " .. tostring(vHandle))
		return nil
	end
	return vHandle
end

local function register()
	local tContent = S.tContent
	if type(tContent) ~= "table" then
		log("error", "BEAST", "Setup ran without the game's content list")
		return
	end
	local nEntries = 0
	-- ipairs: the list is an array (the game and BEAST table.insert into it),
	-- and its order is the mods' order on the page and for onPage
	for _, entry in ipairs(tContent) do
		local bOk, fnAddMod = pcall(function() return entry.AddBEASTMod end)
		if bOk and type(fnAddMod) == "function" then
			nEntries = nEntries + 1
			local nBefore = #S.tMods
			local bCalled, sErr = pcall(fnAddMod, addMod)
			if bCalled then
				-- this entry's mods own the hooks its AddBEASTHooks adds
				local tNames = {}
				for i = nBefore + 1, #S.tMods do
					tNames[#tNames + 1] = S.tMods[i].sName
				end
				S.tEntryMods[entry] = tNames
			else
				-- a pack that threw halfway is in an unknown state: the mods it
				-- registered before the error are dropped too
				local tDropped = {}
				for i = #S.tMods, nBefore + 1, -1 do
					local tRec = table.remove(S.tMods, i)
					S.tModsByName[tRec.sName] = nil
					-- the handle its pack already holds stops working (BEAST.Store)
					tRec.bDropped = true
					S.tSkipped[#S.tSkipped + 1] = { sName = tRec.sName, sWhy = "its pack's AddBEASTMod threw after registering it: " .. tostring(sErr) }
					table.insert(tDropped, 1, tRec.sName)
				end
				S.tSkipped[#S.tSkipped + 1] = { sName = "?", sWhy = "AddBEASTMod threw: " .. tostring(sErr) }
				log("error", "BEAST", "an AddBEASTMod threw; that pack's mods are skipped"
					.. (#tDropped > 0 and (", " .. table.concat(tDropped, ", ") .. " registered before the error included") or "")
					.. ": " .. tostring(sErr))
			end
		end
	end
	local tNames = {}
	for _, tRec in ipairs(S.tMods) do
		tNames[#tNames + 1] = tRec.sName .. " " .. tRec.sVersion
	end
	log("info", "BEAST", #S.tMods .. " mods registered from " .. nEntries .. " AddBEASTMod entries"
		.. (#tNames > 0 and (": " .. table.concat(tNames, ", ")) or "")
		.. (#S.tSkipped > 0 and ("; " .. #S.tSkipped .. " skipped") or ""))
end

-----------------------------------------------------------------------
-- Hooks for mods (4.10; phase 2 plan step 1, 3.11)
-----------------------------------------------------------------------
local HOOK_FIELDS = { mod = true, module = true, func = true, before = true, after = true, around = true, order = true }

-- a hook AddBEASTHooks adds: its owner and a clean spec, or nil and why.
-- tOwn: the mods the same content entry registered; a hook names one with
-- mod = "<name>" when the entry registered more than one
local function checkHook(tOwn, tSpec)
	if type(tSpec) ~= "table" then
		return nil, "a hook is a table, not a " .. type(tSpec)
	end
	for k in pairs(tSpec) do
		if not HOOK_FIELDS[k] then
			return nil, "unknown hook field " .. tostring(k)
		end
	end
	if type(tSpec.module) ~= "string" or type(tSpec.func) ~= "string" then
		return nil, "a hook needs module and func, as strings"
	end
	if string.find(string.lower(tSpec.module), "^beast%.") then
		return nil, "BEAST's own modules can't be hooked"
	end
	-- the frame itself: a mod's code there would run outside the tick budget
	-- and the 5 ms report, and could run ahead of the fail-safe (Old Man on #27)
	if string.lower(tSpec.module) == "game.gamescript" and tSpec.func == "OnAdvance" then
		return nil, "Game.GameScript.OnAdvance can't be hooked by a mod: use a tick (4.11), which runs within the frame budget"
	end
	local bFns = true
	for _, s in ipairs({ "before", "after", "around" }) do
		bFns = bFns and (tSpec[s] == nil or type(tSpec[s]) == "function")
	end
	if not bFns or (tSpec.before == nil and tSpec.after == nil and tSpec.around == nil) then
		return nil, "a hook needs a before, after or around function"
	end
	if tSpec.order ~= nil and type(tSpec.order) ~= "number" then
		return nil, "order is a " .. type(tSpec.order) .. ", not a number"
	end
	local sOwner = tSpec.mod
	if #tOwn == 0 then
		return nil, "this pack has no mod BEAST kept (its AddBEASTMod registered none, or they were skipped)"
	end
	if sOwner == nil then
		if #tOwn ~= 1 then
			return nil, "this pack registered " .. #tOwn .. " mods; name the hook's owner with mod = \"<name>\""
		end
		sOwner = tOwn[1]
	else
		local bMine = false
		for _, s in ipairs(tOwn) do
			bMine = bMine or s == sOwner
		end
		if not bMine then
			return nil, "mod " .. tostring(sOwner) .. " isn't one this pack registered"
		end
	end
	local tRec = S.tModsByName[sOwner]
	if tRec == nil or tRec.sStatus == "skipped" then
		return nil, "mod " .. tostring(sOwner) .. " was skipped" .. (tRec and tRec.sWhy and (": " .. tRec.sWhy) or "")
	end
	return sOwner, { module = tSpec.module, func = tSpec.func, before = tSpec.before, after = tSpec.after, around = tSpec.around,
		order = tSpec.order }
end

local function forms(t)
	local tForms = {}
	for _, s in ipairs({ "before", "around", "after" }) do
		if t[s] ~= nil then
			tForms[#tForms + 1] = s
		end
	end
	return table.concat(tForms, "+")
end

-- after every pack's AddBEASTMod and the mods' overlays, so a hook belongs
-- to a mod BEAST kept. A pack's hooks go in only if its AddBEASTHooks
-- returns: one that throws halfway adds none
local function registerHooks()
	local tContent = S.tContent
	if type(tContent) ~= "table" then
		return
	end
	local Dispatcher = need("BEAST.Dispatcher")
	local nEntries, nHooks = 0, 0
	for _, entry in ipairs(tContent) do
		local bOk, fnAddHooks = pcall(function() return entry.AddBEASTHooks end)
		if bOk and type(fnAddHooks) == "function" then
			nEntries = nEntries + 1
			local tOwn = S.tEntryMods[entry] or {}
			local tPending = {}
			local fnAdd = function(tSpec)
				local bChecked, sOwner, tHook = pcall(checkHook, tOwn, tSpec)
				if bChecked and sOwner ~= nil then
					tPending[#tPending + 1] = { sOwner = sOwner, tHook = tHook }
				else
					local sWhy = bChecked and tHook or sOwner
					log("warn", "BEAST", "hook refused (" .. table.concat(tOwn, ", ") .. "): " .. tostring(sWhy))
				end
			end
			local bCalled, sErr = pcall(fnAddHooks, fnAdd)
			if not bCalled then
				log("error", "BEAST", "an AddBEASTHooks threw (" .. table.concat(tOwn, ", ") .. "); none of its "
					.. #tPending .. " hooks were added: " .. tostring(sErr))
			elseif Dispatcher == nil then
				log("error", "BEAST", "the dispatcher isn't loaded; " .. #tPending .. " hooks not added")
			else
				for _, p in ipairs(tPending) do
					local bHooked, sWhy = Dispatcher.Hook(p.sOwner, p.tHook)
					local sTarget = p.tHook.module .. "." .. p.tHook.func
					if bHooked then
						nHooks = nHooks + 1
						local tRec = S.tModsByName[p.sOwner]
						tRec.tHooks = tRec.tHooks or {}
						tRec.tHooks[#tRec.tHooks + 1] = sTarget
						log("info", p.sOwner, "hooks " .. sTarget .. " (" .. forms(p.tHook) .. ", order " .. tostring(p.tHook.order or 0) .. ")")
					else
						log("warn", p.sOwner, "hook on " .. sTarget .. " refused: " .. tostring(sWhy))
					end
				end
			end
		end
	end
	if nEntries > 0 then
		log("info", "BEAST", nHooks .. " mod hooks added from " .. nEntries .. " AddBEASTHooks entries")
	end
end

-- a store pack hook (4.11a, 4.12): BEAST.Store's, guarded
local function storeHook(sName, ...)
	local Store = need("BEAST.Store")
	if Store ~= nil then
		local bOk, sErr = pcall(Store[sName], ...)
		if not bOk then
			log("error", "BEAST", "store " .. sName .. " failed: " .. tostring(sErr))
		end
	end
end

-- BEAST's entry in the game's content list: only BEAST's names (4.1): Setup,
-- and the player profile's hooks for the store (2.28, 4.11a, 4.12). The game
-- calls them without self; they return nothing (2.41).
local function entry()
	if type(S.tEntry) ~= "table" then
		S.tEntry = {
			Setup = function()
				local bOk, sErr = pcall(Core.Setup)
				if not bOk then
					log("error", "BEAST", "Setup failed: " .. tostring(sErr))
					local FailSafe = need("BEAST.FailSafe")
					if FailSafe ~= nil then
						pcall(FailSafe.Stage, "a", "registration threw: " .. tostring(sErr))
					end
				end
			end,
			LoadPlayer = function(tPlayer, loader)
				storeHook("LoadPlayer", tPlayer, loader)
			end,
			SavePlayer = function(tPlayer, saver)
				storeHook("SavePlayer", tPlayer, saver)
			end,
			RemovePlayer = function(tPlayer)
				storeHook("RemovePlayer", tPlayer)
			end,
		}
	end
	return S.tEntry
end

-----------------------------------------------------------------------
-- Called from Database.BEASTLuaDatabase
-----------------------------------------------------------------------

-- at the database file's first run; later runs only count (2.46)
Core.Boot = function()
	if S.bBooted then
		log("info", "BEAST", "database file ran " .. tostring(S.nRuns) .. " times; boot kept from the first run")
		return
	end
	S.bBooted = true
	local bOk, sErr = pcall(function()
		api.beast = { version = VERSION }
	end)
	if not bOk then
		log("error", "BEAST", "api.beast not set: " .. tostring(sErr))
	end
	-- the require hook goes in first: the page controllers load later,
	-- through require (2.45), and copy the functions BEAST hooks (2.52)
	local Dispatcher = need("BEAST.Dispatcher")
	if Dispatcher ~= nil then
		pcall(Dispatcher.InstallRequireHook)
		-- re-checks after environment manager loads and around SetModes (4.10)
		pcall(Dispatcher.InstallRoutes)
	end
	-- BEAST's overlay is asked for now and mapped in AddContentToCall;
	-- every overlay is unmapped before shutdown (2.6)
	local Overlays = need("BEAST.Overlays")
	if Overlays ~= nil then
		pcall(Overlays.LoadOwn)
		if Dispatcher ~= nil then
			Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnPrepareToShutdown",
				before = function() Overlays.UnloadAll() end })
		end
	end
	-- the fail-safe's frame watch (4.18): stages d and e, and the notice
	local FailSafe = need("BEAST.FailSafe")
	if Dispatcher ~= nil and FailSafe ~= nil then
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnAdvance", before = function() FailSafe.Tick() end })
	end
	-- world events (4.13; phase 2 plan step 3): the world check every frame,
	-- after the frame watch; closes before a full world change and before
	-- the quit (BEAST.World says why there)
	local World = need("BEAST.World")
	if Dispatcher ~= nil and World ~= nil then
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnAdvance", order = 1,
			before = function() World.Frame() end })
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "TransitionToNewWorld",
			before = function(oGame, sOld, sNew) World.BeforeTransition(oGame, sOld, sNew) end })
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnPrepareToShutdown", order = -1,
			before = function() World.BeforeShutdown() end })
		-- the park guard (phase 4 plan 3.12): the heat map's Advance and the
		-- start screen's Activate and Deactivate
		World.InstallGuard(Dispatcher)
	end
	-- the mods' ticks (4.11; phase 2 plan step 2), after the world check:
	-- their own hook, so none of them can switch another off
	local Tick = need("BEAST.Tick")
	if Dispatcher ~= nil and Tick ~= nil then
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnAdvance", order = 2,
			before = function(_, nDelta) Tick.Run(nDelta) end })
	end
	-- the store's paced saves (4.12d; phase 2 plan step 4): its check every
	-- frame, after the ticks, and a save at every world close
	local Store = need("BEAST.Store")
	if Dispatcher ~= nil and Store ~= nil then
		Dispatcher.Hook("BEAST", { module = "Game.GameScript", func = "OnAdvance", order = 3,
			before = function() Store.Frame() end })
	end
	if World ~= nil and Store ~= nil then
		World.Listen("store", function(sEvent, tInfo) Store.OnWorld(sEvent, tInfo) end)
	end
	-- the hub page's lists are gated by hub-open and hub-close (phase 4 plan 5a a)
	local SwapW = need("BEAST.Swap")
	if World ~= nil and SwapW ~= nil then
		World.Listen("pages", function(sEvent, tInfo) SwapW.OnWorld(sEvent, tInfo) end)
	end
	-- the launcher swap (4.3) on the base page loader. A page controller
	-- created before this hook copied the game's Load (2.52), so each
	-- controller's own Load is hooked too, but only while it is still the
	-- original BEAST found on ViewWrapper: never over BEAST's dispatcher (a
	-- controller created later copies that) or a wrapper another mod put on a
	-- controller. If another mod wrapped ViewWrapper.Load itself before BEAST
	-- booted, its wrapper is the original BEAST found (phase 1 plan 9.2)
	local Swap, Pages = need("BEAST.Swap"), need("BEAST.Pages")
	if Dispatcher ~= nil and Swap ~= nil and Pages ~= nil then
		local fnBefore = function(oView) Swap.OnLoad(oView) end
		Dispatcher.Hook("BEAST", { module = "UI2.ViewWrapper", func = "Load", before = fnBefore })
		for _, tPage in ipairs(Pages.tPages) do
			-- a controller loaded before BEAST whose Load isn't the game's: another
			-- mod wrapped it first, as PZ2Guardian does (2.25): a conflict (4.5)
			local bLoaded, tLoaded = pcall(function() return global.package.loaded[string.lower(tPage.sController)] end)
			if bLoaded and type(tLoaded) == "table" then
				log("info", "BEAST", tPage.sController .. " was loaded before BEAST booted")
				if type(tLoaded.Load) == "function" and not Dispatcher.IsOriginal("UI2.ViewWrapper", "Load", tLoaded.Load) then
					pcall(Swap.Conflict, tPage.sWhere, tPage.sController .. ".Load was wrapped by another mod before BEAST booted")
				end
			end
			Dispatcher.Hook("BEAST", { module = tPage.sController, func = "Load", before = fnBefore,
				wrapOnly = function(fn) return Dispatcher.IsOriginal("UI2.ViewWrapper", "Load", fn) end,
				wrapOnlyWhy = "its Load isn't the ViewWrapper.Load BEAST first found (it was created after BEAST's hook, or another mod wrapped it)" })
		end
	end
	-- the franchise server's errors, for mods (phase 4 plan 5d E7): one receiver a run
	local Errors = need("BEAST.Errors")
	if Errors ~= nil then
		pcall(Errors.Install)
	end
	log("info", "BEAST", "BEAST " .. VERSION .. " booted")
end

-- the game passes every pack the same content list (database.main.lua
-- InitContentToCall); BEAST keeps it to walk in Setup
Core.AddContentToCall = function(tContentToCall)
	if type(tContentToCall) ~= "table" then
		log("error", "BEAST", "AddContentToCall got a " .. type(tContentToCall) .. ", not the content list")
		return
	end
	S.tContent = tContentToCall
	local bIn = false
	for _, v in pairs(tContentToCall) do
		bIn = bIn or v == entry()
	end
	if not bIn then
		table.insert(tContentToCall, entry())
	end
	-- on the start-up coroutine: wait (bounded) for BEAST's overlay and
	-- check page before any game page opens (4.18)
	if S.bBooted then
		local Overlays = need("BEAST.Overlays")
		if Overlays ~= nil then
			Overlays.WaitOwn()
		end
	end
end

Core.Setup = function()
	if S.bRegistered then
		log("warn", "BEAST", "Setup ran again; registration kept from the first")
		return
	end
	S.bRegistered = true
	register()
	local Overlays = need("BEAST.Overlays")
	if Overlays ~= nil then
		Overlays.LoadMods(S.tMods)
	end
	registerHooks()
end

-- registered mods, in content-list order (the engine lists packs alphabetically, 2.44)
Core.Mods = function()
	return S.tMods
end

Core.Skipped = function()
	return S.tSkipped
end

-- a registered mod's record by name, or nil
Core.Mod = function(sName)
	return S.tModsByName[sName]
end
