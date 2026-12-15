-----------------------------------------------------------------------
--  BEAST.ParkFetch: the park's animals for mods (phase 4 plan 5d E5;
--  Zoo Breeding Master release 1 plan step B8).
--
--  A mod's park page asks (js/beast/parkdata.js, data.js subscribe("park",
--  fields, fn, mod)): event BEAST_ParkAsk "mod<TAB>groups<TAB>watch",
--  groups a comma list of list, genes, parents, bonds, growth. Lua reads
--  the park's animals with the game's calls and sends one snapshot to the
--  park page as JSON in parts (BEAST_ParkChunk seq, part, parts, text).
--
--  The snapshot is PZ2QoL's park scan's (pz2qol.kin.lua, fork d9e56bf), so
--  Zoo Breeding Master's carried planner gets the inputs it was tuned on
--  (ZBM plan 8.2): { v, seq, scope = "park", groups, speciesFacts, mode, park,
--  tradeCentre, habitats, habs, animals, anc, bondsOk }, each animal
--  { id, key, guid, name, species, sex, juv, contra, infertile, preg,
--  alpha, age, ageQ, lt, away, moving, boxed, sick, hab, loc, qReady } and,
--  by group: genes; par (and the snapshot's anc); mates and bond (and
--  bondsOk); adultAge, adultIn, out. Groups no mod asked for are left out.
--  Exhibit animals come as PZ2QoL's ("x<uid>" ids). One field is BEAST's:
--  groups, the job's groups (the asks' union at its start) in GROUP_ORDER;
--  the page gives a snapshot only to the subscribers whose groups it holds.
--
--  Work (5d E5): from BEAST's tick runner (BEAST.Tick), before the mods'
--  ticks, under the park guard (BEAST.World.ParkSafe): a frame the guard
--  doesn't pass drops the job in hand (the start screen came up, a world
--  switch, Exit to Main Menu over a kept park). While the fetch is idle (no
--  job and no start due: Idle()) the tick runner doesn't call it and
--  doesn't ask the guard for it. Each frame's work stops at SLICE_MS of the
--  game's performance timer, and counts against the mods' shared 2 ms.
--  Listing the park's animals runs in a frame of its own; the list reads
--  go BATCH ids a call, then each animal's record is a step of its own, as
--  are a bond call, an ancestor, a species' facts, a habitat's name, an
--  animal's text and a part sent; ANC_TEXT ancestors' texts are one. Not
--  sliced: the listing, the grouping of adults for the bond pass (one walk
--  over them), the snapshot's head and the join of the texts. In a zoo of
--  471 animals (S37b) ten animals' records a step took frames to 4.95 ms,
--  so the steps are this small. Each step's longest time is kept (State's
--  tSteps) and shown by BEAST Debug (StateText()).
--  Starts: an ask, or a change seen while a mod watches: every WATCH_S the
--  habitats' members are listed (a frame of its own) and compared with the
--  last fetch's, as tables (no text built or sorted). The watch sees which animal is in which habitat and the
--  exhibits' animal ids, nothing else: a pregnancy, an age group or a new
--  bond starts no fetch until something moves; a mod that needs it sooner
--  asks (refresh). Starts are at least MERGE_S apart; asks in between wait.
--  Kept until the park closes: each animal's GUID, parents and genes
--  (tStatic; each group read the first time a job asks for it) and the
--  absent ancestors' parents. A failed read or lookup isn't kept: the next
--  fetch asks again. Species facts are kept for the run.
--  State lives in BEASTState.tParkFetch (BEAST spec 2.46).
-----------------------------------------------------------------------
local global   = _G
local api      = global.api
local pcall    = global.pcall
local type     = global.type
local tostring = global.tostring
local tonumber = global.tonumber
local ipairs   = global.ipairs
local pairs    = global.pairs
local next     = global.next
local string   = global.string
local table    = global.table
local math     = global.math
local utf8     = global.utf8
local setmetatable = global.setmetatable
local getmetatable = global.getmetatable

local ParkFetch = module(...)

local SLICE_MS       = 1.2    -- a frame's fetch work (5d E5)
local OVER_MS        = 2      -- a frame over this is counted (State's nOver): the mods' shared frame budget (beast.tick.lua)
local BATCH          = 5      -- ids a GetUIAnimalListDataForIDs call: small, so the slice's clock is looked at often
local ANC_TEXT       = 20     -- absent ancestors' texts a step
local MERGE_S        = 5      -- starts at least this far apart
local WATCH_S        = 5      -- the change check, while a mod watches
local CHUNK          = 12000  -- characters a BEAST_ParkChunk event
local ANCESTOR_DEPTH = 4      -- generations above an absent parent
local GROUP_ORDER    = { "list", "genes", "parents", "bonds", "growth" }  -- parkdata.js's GROUPS
local GROUPS         = {}
for _, g in ipairs(GROUP_ORDER) do
	GROUPS[g] = true
end
local VERSION        = 1

ParkFetch.SLICE_MS, ParkFetch.BATCH, ParkFetch.MERGE_S, ParkFetch.WATCH_S, ParkFetch.CHUNK = SLICE_MS, BATCH, MERGE_S, WATCH_S, CHUNK

local S = global.BEASTState
if type(S) ~= "table" then
	S = {}
	global.BEASTState = S
end
if type(S.tParkFetch) ~= "table" then
	S.tParkFetch = { tAsks = {}, bWanted = false, nLastStart = nil, nLastWatch = nil, tLastPlaces = nil, nSeq = 0, tJob = nil,
		tStatic = {}, tAncestors = {}, tFacts = {}, tSocial = {}, tMaturation = {}, tCollective = {},
		nFetches = 0, nDropped = 0, nFrames = 0, nMaxMs = 0, sMaxAt = nil, nOver = 0, tSteps = {}, tOver = {}, nSent = 0, nChanges = 0 }
end
local F = S.tParkFetch

local Log = nil
local function log(sLevel, sText)
	if Log == nil then
		local bOk, t = pcall(global.require, "BEAST.Log")
		Log = (bOk and type(t) == "table") and t or false
	end
	if Log then
		pcall(Log.Append, sLevel, "BEAST", sText)
	end
end

local function need(sName)
	local bOk, t = pcall(global.require, sName)
	return (bOk and type(t) == "table") and t or nil
end

local function clock()
	local bOk, n = pcall(function() return api.time.GetTotalTimeUnscaled() end)
	return (bOk and type(n) == "number") and n or nil
end

local function perfNow()
	local bOk, t = pcall(function() return api.time.GetPerformanceTimer() end)
	return bOk and t or nil
end

local function perfMs(tStart)
	if tStart == nil then
		return 0
	end
	local bOk, n = pcall(function()
		return api.time.PerformanceTimeToMilliseconds(api.time.DiffPerformanceTimers(api.time.GetPerformanceTimer(), tStart))
	end)
	return (bOk and type(n) == "number") and n or 0
end

-----------------------------------------------------------------------
-- Values as PZ2QoL's scan writes them
-----------------------------------------------------------------------
local ARRAY = {}
local function array(t)
	return setmetatable(t or {}, ARRAY)
end

local function known(g)
	return g ~= nil and g ~= "" and g ~= 0 and g ~= "0"
end

-- an integer-valued float (77.0) prints as the integer, so ids from different calls match
local function idString(n)
	if type(n) == "number" and math.type and math.type(n) == "float" and n == math.floor(n) and math.abs(n) < 2 ^ 63 then
		return string.format("%d", n)
	end
	return tostring(n)
end
ParkFetch.IdString = idString

local function guidString(g)
	return known(g) and idString(g) or ""
end

local function parentList(t)
	local out = array()
	if type(t) ~= "table" then
		return out
	end
	for _, g in pairs(t) do
		if known(g) then
			out[#out + 1] = guidString(g)
		end
	end
	table.sort(out)
	return out
end

local function alleleString(t)
	if type(t) ~= "table" then
		return nil
	end
	local tParts, bSingle = {}, true
	for i = 1, 12 do
		local a = t[i]
		if a == nil then
			return nil
		end
		a = tostring(a)
		bSingle = bSingle and #a == 1
		tParts[i] = a
	end
	return table.concat(tParts, bSingle and "" or ".")
end

local function geneStrings(t)
	if type(t) ~= "table" then
		return nil
	end
	local tOut = { F = alleleString(t.tFertility), I = alleleString(t.tImmunity), S = alleleString(t.tSize), L = alleleString(t.tLongevity) }
	if tOut.F == nil and tOut.I == nil and tOut.S == nil and tOut.L == nil then
		return nil
	end
	return tOut
end

local function roundAge(n)
	if type(n) ~= "number" or n ~= n then
		return nil
	end
	return math.floor(n * 10 + 0.5) / 10
end

-- a game call's result, or nil when it failed; a false result stays false
-- (callers test for it: IsHabitat, the collective species)
local function try(o, sName, ...)
	if o == nil or type(o[sName]) ~= "function" then
		return nil
	end
	local bOk, v = pcall(o[sName], o, ...)
	if not bOk then
		return nil
	end
	return v
end

local function enum(o, sName)
	local bOk, v = pcall(function() return o[sName] end)
	if not bOk then
		return nil
	end
	return v
end

-----------------------------------------------------------------------
-- JSON, as PZ2QoL's scan sends it
-----------------------------------------------------------------------
local tEscapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function encodeString(s)
	s = tostring(s)
	if not string.find(s, '[%c"\\\128-\255]') then
		return '"' .. s .. '"'
	end
	local tOut = {}
	local bOk = pcall(function()
		for _, c in utf8.codes(s) do
			if c < 32 then
				tOut[#tOut + 1] = string.format("\\u%04x", c)
			elseif c < 128 then
				local ch = string.char(c)
				tOut[#tOut + 1] = tEscapes[ch] or ch
			elseif c < 0x10000 then
				tOut[#tOut + 1] = string.format("\\u%04x", c)
			else
				c = c - 0x10000
				tOut[#tOut + 1] = string.format("\\u%04x\\u%04x", 0xD800 + (c >> 10), 0xDC00 + (c & 0x3FF))
			end
		end
	end)
	if not bOk then
		tOut = {}
		for i = 1, #s do
			local b = string.byte(s, i)
			local ch = string.char(b)
			tOut[#tOut + 1] = (b < 32 or b > 126) and "?" or (tEscapes[ch] or ch)
		end
	end
	return '"' .. table.concat(tOut) .. '"'
end

local encode
encode = function(v, tOut)
	local t = type(v)
	if v == nil then
		tOut[#tOut + 1] = "null"
	elseif t == "boolean" then
		tOut[#tOut + 1] = v and "true" or "false"
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then
			tOut[#tOut + 1] = "null"
		elseif math.type and math.type(v) == "integer" then
			tOut[#tOut + 1] = string.format("%d", v)
		else
			tOut[#tOut + 1] = string.format("%.6g", v)
		end
	elseif t == "string" then
		tOut[#tOut + 1] = encodeString(v)
	elseif t == "table" then
		if getmetatable(v) == ARRAY or (#v > 0 and v[1] ~= nil) then
			tOut[#tOut + 1] = "["
			for i = 1, #v do
				if i > 1 then tOut[#tOut + 1] = "," end
				encode(v[i], tOut)
			end
			tOut[#tOut + 1] = "]"
		else
			-- keys in order, so an unchanged park encodes the same
			local tKeys = {}
			for k, x in pairs(v) do
				if x ~= nil then
					tKeys[#tKeys + 1] = tostring(k)
				end
			end
			table.sort(tKeys)
			tOut[#tOut + 1] = "{"
			for i, k in ipairs(tKeys) do
				if i > 1 then tOut[#tOut + 1] = "," end
				tOut[#tOut + 1] = encodeString(k)
				tOut[#tOut + 1] = ":"
				encode(v[k], tOut)
			end
			tOut[#tOut + 1] = "}"
		end
	else
		tOut[#tOut + 1] = "null"
	end
end

ParkFetch.Encode = function(v)
	local tOut = {}
	encode(v, tOut)
	return table.concat(tOut)
end
ParkFetch.Array = array

-----------------------------------------------------------------------
-- The game's park calls (PZ2QoL's scan: what each means is said there)
-----------------------------------------------------------------------
local tLocationKinds = {
	{ "CurrentLocationType_Habitat", "habitat" }, { "CurrentLocationType_TradeCentre", "trade" },
	{ "CurrentLocationType_VetSurgery", "vet" }, { "CurrentLocationType_Quarantine", "quarantine" },
	{ "CurrentLocationType_FreeRoaming", "escaped" }, { "CurrentLocationType_BeingCarried", "transit" },
}
local function locationKind(tJob, t)
	local n = t.nLocationType
	if n == nil then
		return "other"
	end
	if tJob.tLocKinds == nil then
		tJob.tLocKinds = {}
		for _, k in ipairs(tLocationKinds) do
			local v = enum(tJob.animals, k[1])
			if v ~= nil then
				tJob.tLocKinds[#tJob.tLocKinds + 1] = { v, k[2] }
			end
		end
	end
	for _, k in ipairs(tJob.tLocKinds) do
		if k[1] == n then
			return k[2]
		end
	end
	return "other"
end

local tRejections = { { "RejectionReason_Overpopulation", "pop" }, { "RejectionReason_Maturation", "mat" }, { "RejectionReason_GenderRatio", "sex" } }
local function outsiderOf(animals, e)
	if try(animals, "HasEnemiesInHabitat", e) ~= true then
		return nil
	end
	local r = try(animals, "GetRejectionReason", e)
	if r ~= nil then
		for _, t in ipairs(tRejections) do
			local v = enum(animals, t[1])
			if v ~= nil and v == r then
				return t[2]
			end
		end
	end
	return "yes"
end

local function adultAgeOf(animals, e)
	local bOk, n = pcall(function()
		local tProps = animals:GetAgeProps(e)
		local nDeath = animals:GetAnimalDeathAge(e)
		if type(tProps) == "table" and type(tProps.nAdult) == "number" and type(nDeath) == "number" and nDeath > 0 then
			return nDeath * tProps.nAdult
		end
		return nil
	end)
	return bOk and n or nil
end

local function quarantinePassed(tJob, e)
	local facilities = tJob.tAPIs.facilities
	if facilities == nil then
		return nil
	end
	if tJob.tQuarantines == nil then
		tJob.tQuarantines = {}
		local tQ = try(facilities, "GetQuarantines")
		if type(tQ) == "table" then
			for k, v in pairs(tQ) do
				local q = type(k) == "number" and type(v) ~= "number" and k or v
				if type(q) == "number" then
					tJob.tQuarantines[#tJob.tQuarantines + 1] = q
				end
			end
		end
	end
	for _, q in ipairs(tJob.tQuarantines) do
		if try(facilities, "IsAnimalReadyToLeaveQuarantine", q, e) == true then
			return true
		end
	end
	return nil
end

local function mateIds(animals, e)
	local out, bMono, nFirst = array(), false, nil
	local t = try(animals, "GetMateData", e)
	if type(t) == "table" and not t.bIsBeta and type(t.tMateData) == "table" then
		bMono = t.bIsMonogamous == true
		for _, m in ipairs(t.tMateData) do
			if m.nID ~= nil then
				out[#out + 1] = idString(m.nID)
				nFirst = nFirst or m.nID
			end
		end
	end
	return out, bMono, nFirst
end

local function entityName(e)
	local bOk, s = pcall(function() return api.ui2.GetEntityName(e) end)
	return (bOk and type(s) == "string" and s ~= "") and s or nil
end

-- what doesn't change while an animal lives: its GUID, parents and genes
-- (cached by entity). Each group is read the first time a job asks for it
-- (bPar, bGenes), so a later job asking more finds it filled, not the
-- empty parents or missing genes an earlier, narrower job left. A group is
-- marked read only when the game's call gave a table: a failed call (an
-- error or nil) is asked again in the next fetch, so one bad read doesn't
-- leave the animal with no parents ("no known parents") or no genes until
-- the park closes. GetParents gives a table for a founder too ("" for an
-- unknown parent), so a founder is not asked again every fetch
local function static(tJob, e)
	local animals = tJob.animals
	local sKey = idString(e)
	local guid = try(animals, "EntityIDToAnimalGUID", e)
	local sGuid = guidString(guid)
	local t = F.tStatic[sKey]
	if t == nil or t.sGuid ~= sGuid then
		t = { sGuid = sGuid, tPar = array() }
		F.tStatic[sKey] = t
	end
	if tJob.tGroups.parents and not t.bPar then
		if sGuid == "" then
			t.bPar = true
		else
			local tRaw = try(animals, "GetParents", guid)
			if type(tRaw) == "table" then
				t.tPar = parentList(tRaw)
				t.bPar = true
			end
		end
	end
	if tJob.tGroups.genes and not t.bGenes then
		local tRaw = try(animals, "GetGenes", e)
		if type(tRaw) == "table" then
			t.tGenes = geneStrings(tRaw)
			t.bGenes = true
		end
	end
	return t
end

-----------------------------------------------------------------------
-- The job
-----------------------------------------------------------------------
local function groupsAsked()
	local t = { list = true }
	for _, a in pairs(F.tAsks) do
		for g in pairs(a.tGroups) do
			t[g] = true
		end
	end
	return t
end

-- the habitats and their members: { tHabOf, tAllHabs, tIDs, tExhibitIDs, tPlaces }; nil outside a park.
-- tPlaces, for the watch: { n, tOf = { [animal] = its habitat, or false with none }, tEx = { [uid] = true } }
local function listing(tAPIs)
	local habitat = tAPIs.habitat
	local tHabitats = try(habitat, "GetHabitats")
	if type(tHabitats) ~= "table" then
		return nil
	end
	local tHabOf, tIDs, tAllHabs = {}, {}, {}
	local tPlaces = { n = 0, tOf = {}, tEx = {} }
	local tOf = tPlaces.tOf
	for _, h in ipairs(tHabitats) do
		if try(habitat, "IsHabitat", h) ~= false then
			tAllHabs[#tAllHabs + 1] = h
			local tMembers = try(habitat, "GetAnimalsInHabitat", h)
			if type(tMembers) == "table" then
				for _, e in ipairs(tMembers) do
					tHabOf[e] = h
					if tOf[e] == nil then
						tIDs[#tIDs + 1] = e
					end
					tOf[e] = h
				end
			end
		end
	end
	local helpers = tAPIs.animalsDataHelpers
	for _, sList in ipairs({ "AnimalListType_Habitat", "AnimalListType_HabitatInTradeCenterWithEntities" }) do
		local nList = enum(helpers, sList)
		local tAll = nList ~= nil and try(helpers, "GetAllAnimalEntities", nList) or nil
		for _, e in ipairs(type(tAll) == "table" and tAll or {}) do
			if tOf[e] == nil then
				tIDs[#tIDs + 1] = e
				tOf[e] = false
			end
		end
	end
	local tExhibitIDs = {}
	local tAllEx = try(tAPIs.exhibits, "GetAllAnimalIDs")
	for _, uid in ipairs(type(tAllEx) == "table" and tAllEx or {}) do
		tExhibitIDs[#tExhibitIDs + 1] = uid
		tPlaces.tEx[uid] = true
	end
	tPlaces.n = #tIDs
	tPlaces.nEx = #tExhibitIDs
	return { tHabOf = tHabOf, tAllHabs = tAllHabs, tIDs = tIDs, tExhibitIDs = tExhibitIDs, tPlaces = tPlaces }
end

-- the same animals in the same places as the last fetch's
local function samePlaces(a, b)
	if a == nil or b == nil or a.n ~= b.n or a.nEx ~= b.nEx then
		return false
	end
	for e, h in pairs(a.tOf) do
		if b.tOf[e] ~= h then
			return false
		end
	end
	for uid in pairs(a.tEx) do
		if not b.tEx[uid] then
			return false
		end
	end
	return true
end

local function worldAPIs()
	local bOk, t = pcall(function() return api.world.GetWorldAPIs() end)
	if not bOk or type(t) ~= "table" or t.animals == nil or t.habitat == nil then
		return nil
	end
	return t
end

local function habitatName(tJob, h, sLocation)
	if h == nil or tJob.tHabitatNames[h] ~= nil then
		return
	end
	if type(sLocation) == "string" and sLocation ~= "" then
		tJob.tHabitatNames[h] = sLocation
		tJob.tHabitatOrder[#tJob.tHabitatOrder + 1] = h
	end
end

local function addParkAnimal(tJob, e, t)
	local animals = tJob.animals
	local G = tJob.tGroups
	local tStatic = static(tJob, e)
	local h = tJob.tHabOf[e]
	habitatName(tJob, h, t.sLocation)
	local tTransport = try(animals, "GetAnimalTransportData", e)
	local bMoving = type(tTransport) == "table" and tTransport.bHasTransportJob == true
	-- away for a while (vet, quarantine, carried): it still belongs to its habitat (PZ2QoL's scan)
	local sAway = nil
	if h == nil then
		local sKind = locationKind(tJob, t)
		if sKind == "vet" or sKind == "quarantine" or sKind == "transit" or sKind == "habitat" then
			if tJob.tHabSet == nil then
				tJob.tHabSet = {}
				for _, x in ipairs(tJob.tAllHabs) do
					tJob.tHabSet[x] = true
				end
			end
			local hA = nil
			if bMoving and (sKind == "transit" or sKind == "habitat") then
				hA = tTransport.nTransportTargetEntity
			end
			if not (type(hA) == "number" and tJob.tHabSet[hA]) then
				hA = try(animals, "GetAssignedHabitatEntityID", e)
			end
			if type(hA) == "number" and hA ~= 0 and tJob.tHabSet[hA] then
				h = hA
				sAway = sKind == "habitat" and "transit" or sKind
				if tJob.tHabitatNames[hA] == nil then
					habitatName(tJob, hA, entityName(hA))
				end
			end
		end
	end
	local bJuvenile = tJob.nJuvenile ~= nil and t.nAgeGroup == tJob.nJuvenile
	local bSick = try(animals, "IsAnimalInfected", e) == true or try(animals, "IsAnimalInjured", e) == true
	local tRec = {
		id = idString(e), key = "animal_" .. idString(e), guid = tStatic.sGuid, name = t.sName, species = t.sSpecies,
		sex = t.nGender, juv = bJuvenile, contra = t.bIsUsingContraceptive == true, infertile = t.bIsInfertile == true,
		preg = t.bPregnant == true, alpha = t.bAlpha == true, age = roundAge(t.nAge), ageQ = try(animals, "GetAgeQuarterForUI", e),
		lt = sAway or (h ~= nil and "habitat" or locationKind(tJob, t)), away = sAway, moving = bMoving,
		boxed = t.bBoxed == true or nil, sick = bSick or nil,
		hab = h ~= nil and idString(h) or "", loc = type(t.sLocation) == "string" and t.sLocation or "",
	}
	if G.parents then
		tRec.par = tStatic.tPar
	end
	if G.genes then
		tRec.genes = tStatic.tGenes
	end
	if tRec.lt == "quarantine" then
		tRec.qReady = quarantinePassed(tJob, e)
	end
	if G.growth then
		if bJuvenile then
			if tStatic.nAdultAge == nil then
				tStatic.nAdultAge = adultAgeOf(animals, e)
			end
			if tStatic.nAdultAge ~= nil then
				tRec.adultAge = tStatic.nAdultAge
				local nNow = try(animals, "GetAge", e)
				local nAge = type(nNow) == "number" and nNow or tRec.age
				if type(nAge) == "number" then
					tRec.adultIn = roundAge(math.max(0, tStatic.nAdultAge - nAge))
				end
			end
		elseif h ~= nil then
			tRec.out = outsiderOf(animals, e)
		end
	end
	if G.bonds and h ~= nil and not bJuvenile then
		local bMono, nMate
		tRec.mates, bMono, nMate = mateIds(animals, e)
		tJob.tAdults[#tJob.tAdults + 1] = { tRec = tRec, e = e }
		if bMono and nMate ~= nil then
			tJob.tBonded[#tJob.tBonded + 1] = { tRec = tRec, e = e, nMate = nMate }
		end
	end
	tJob.tAnimals[#tJob.tAnimals + 1] = tRec
	if tStatic.sGuid ~= "" then
		tJob.tPresent[tStatic.sGuid] = true
	end
end

local function addExhibitAnimal(tJob, uid, t)
	local exhibits = tJob.tAPIs.exhibits
	local G = tJob.tGroups
	local sKey = "x" .. idString(uid)
	local tStatic = F.tStatic[sKey]
	if tStatic == nil then
		tStatic = { sGuid = sKey, tPar = array() }
		for i = 0, 1 do
			local p = try(exhibits, "GetAnimalFamilyMemberUID", uid, i)
			if known(p) then
				tStatic.tPar[#tStatic.tPar + 1] = "x" .. idString(p)
			end
		end
		table.sort(tStatic.tPar)
		tStatic.tGenes = geneStrings(try(exhibits, "GetMarketAnimalGenes", uid, 4))
		F.tStatic[sKey] = tStatic
	end
	local sLocation = type(t.sLocation) == "string" and t.sLocation or ""
	local sHab = ""
	pcall(function()
		local nEntity = exhibits:ExhibitAnimalUIDToEntityID(uid)
		local nExhibit = nEntity and exhibits:GetAnimalParentExhibit(nEntity)
		if known(nExhibit) then
			sHab = "xe:" .. idString(nExhibit)
		end
	end)
	if sHab == "" and sLocation ~= "" then
		sHab = "xh:" .. sLocation
	end
	if sHab ~= "" and tJob.tExhibitNames[sHab] == nil then
		tJob.tExhibitNames[sHab] = sLocation
		tJob.tHabitatOrder[#tJob.tHabitatOrder + 1] = sHab
	end
	local tRec = {
		id = sKey, key = "exhibit_animal_" .. idString(uid), guid = sKey, name = t.sName, species = t.sSpecies, sex = t.nGender,
		juv = tJob.nJuvenile ~= nil and t.nAgeGroup == tJob.nJuvenile, contra = t.bIsUsingContraceptive == true,
		infertile = t.bIsInfertile == true, preg = t.bPregnant == true, hab = sHab, loc = sLocation, exhibit = true,
	}
	if G.parents then
		tRec.par = tStatic.tPar
	end
	if G.genes then
		tRec.genes = tStatic.tGenes
	end
	tJob.tAnimals[#tJob.tAnimals + 1] = tRec
	tJob.tPresent[sKey] = true
end

local function compatibleSexes(a, b)
	return a.sex == 2 or b.sex == 2 or a.sex ~= b.sex
end

-- one bond call (GetMatingMonogamyIcon): its icon, or nil when it failed
local function bondIcon(tJob, e, nOther)
	tJob.nBondCalls = tJob.nBondCalls + 1
	local bOk, s = pcall(tJob.animals.GetMatingMonogamyIcon, tJob.animals, e, nOther, 0)
	if not bOk then
		tJob.nBondFails = tJob.nBondFails + 1
		return nil
	end
	return s
end

-- the bond pass's set-up, one step: the adults grouped by habitat and
-- species (one walk over them) and a job per bonded animal; each job's
-- candidates are gathered at its own first step (bondStep), so no step
-- walks every bonded animal's group
local function bondJobs(tJob)
	tJob.tBondJobs, tJob.nBondJob, tJob.nBondCand = {}, 1, 0
	tJob.nBondCalls, tJob.nBondFails, tJob.bBondsOk = 0, 0, true
	if tJob.animals.GetMatingMonogamyIcon == nil then
		tJob.bBondsOk = false
		return
	end
	local tGroupsBy = {}
	for _, x in ipairs(tJob.tAdults) do
		local sKey = tostring(x.tRec.hab) .. "|" .. tostring(x.tRec.species)
		tGroupsBy[sKey] = tGroupsBy[sKey] or {}
		table.insert(tGroupsBy[sKey], x)
	end
	tJob.tBondGroups = tGroupsBy
	for _, b in ipairs(tJob.tBonded) do
		b.tRec.bond = { mate = idString(b.nMate), ring = false, lock = array() }
		tJob.tBondJobs[#tJob.tBondJobs + 1] = { b = b }
	end
end

-- a bonded animal's candidates: the other adults of its species in its
-- habitat, not its mate, of a sex it could breed with
local function bondCandidates(tJob, b)
	local tCands = {}
	local sMate = b.tRec.bond.mate
	for _, o in ipairs(tJob.tBondGroups[tostring(b.tRec.hab) .. "|" .. tostring(b.tRec.species)] or {}) do
		if o.e ~= b.e and o.tRec.id ~= sMate and compatibleSexes(b.tRec, o.tRec) then
			tCands[#tCands + 1] = o
		end
	end
	return tCands
end

-- one bond call's worth of the pass; true when the pass is done
local function bondStep(tJob)
	if tJob.nBondJob > #tJob.tBondJobs then
		return true
	end
	local job = tJob.tBondJobs[tJob.nBondJob]
	local b = job.b
	local animals = tJob.animals
	if tJob.nBondCand == 0 then
		job.tCands = bondCandidates(tJob, b)
		b.tRec.bond.ring = bondIcon(tJob, b.e, b.nMate) == "ring"
		local bHere = false
		pcall(function()
			local hSelf = animals:GetAssignedHabitatEntityID(b.e)
			local hMate = animals:GetAssignedHabitatEntityID(b.nMate)
			bHere = hSelf ~= nil and hSelf == hMate and animals:IsInDeathState(b.nMate) ~= true
		end)
		b.tRec.bond.here = bHere
		local bOk, _, nMourn = pcall(animals.GetCurrentMournTimeForUI, animals, b.e)
		if bOk and type(nMourn) == "number" and nMourn > 0 then
			b.tRec.bond.mourn = nMourn
		end
		tJob.nBondCand = 1
	elseif tJob.nBondCand <= #job.tCands then
		local o = job.tCands[tJob.nBondCand]
		if bondIcon(tJob, b.e, o.e) == "IconLock" then
			table.insert(b.tRec.bond.lock, o.tRec.id)
		end
		tJob.nBondCand = tJob.nBondCand + 1
	end
	if tJob.nBondCand > #job.tCands then
		tJob.nBondJob = tJob.nBondJob + 1
		tJob.nBondCand = 0
	end
	return tJob.nBondJob > #tJob.tBondJobs
end

local function bondsDone(tJob)
	if tJob.nBondCalls > 0 and tJob.nBondFails >= tJob.nBondCalls then
		tJob.bBondsOk = false
	end
	if not tJob.bBondsOk then
		for _, b in ipairs(tJob.tBonded) do
			b.tRec.bond = nil
		end
	end
end

local function parentsOf(tJob, g)
	if string.sub(g, 1, 1) == "x" then
		local uid = tonumber(string.sub(g, 2))
		if uid == nil or tJob.tAPIs.exhibits == nil then
			return nil
		end
		local out = array()
		for i = 0, 1 do
			local p = try(tJob.tAPIs.exhibits, "GetAnimalFamilyMemberUID", uid, i)
			if known(p) then
				out[#out + 1] = "x" .. idString(p)
			end
		end
		return out
	end
	local tPar = try(tJob.animals, "GetParents", tonumber(g) or g)
	return type(tPar) == "table" and parentList(tPar) or nil
end

-- the ancestors not in the park, a generation a call; true when done
local function ancestorStep(tJob)
	if tJob.tAnc == nil then
		tJob.tAnc, tJob.tFrontier, tJob.nDepth = {}, {}, 0
		for _, a in ipairs(tJob.tAnimals) do
			for _, p in ipairs(a.par or {}) do
				if not tJob.tPresent[p] and tJob.tAnc[p] == nil then
					tJob.tAnc[p] = false
					tJob.tFrontier[#tJob.tFrontier + 1] = p
				end
			end
		end
		tJob.nFront = 1
		tJob.tNext = {}
	end
	if tJob.nDepth >= ANCESTOR_DEPTH or #tJob.tFrontier == 0 then
		for g, v in pairs(tJob.tAnc) do
			if v == false then
				tJob.tAnc[g] = nil
			end
		end
		return true
	end
	local g = tJob.tFrontier[tJob.nFront]
	local tPar = F.tAncestors[g]
	if tPar == nil then
		tPar = parentsOf(tJob, g)
		-- a failed lookup isn't kept: the next fetch asks again
		if tPar ~= nil then
			F.tAncestors[g] = tPar
		end
	end
	-- a lookup that failed is left out of anc (unknown), not sent as "no parents"
	tJob.tAnc[g] = tPar or false
	for _, p in ipairs(tPar or {}) do
		if not tJob.tPresent[p] and tJob.tAnc[p] == nil then
			tJob.tAnc[p] = false
			tJob.tNext[#tJob.tNext + 1] = p
		end
	end
	tJob.nFront = tJob.nFront + 1
	if tJob.nFront > #tJob.tFrontier then
		tJob.tFrontier, tJob.tNext, tJob.nFront = tJob.tNext, {}, 1
		tJob.nDepth = tJob.nDepth + 1
	end
	return false
end

-- per species: maturity, infertility, life, social, maturation; collective species as { collective = true }
-- one step: the next species' facts, into tJob.tFacts; true when every
-- animal has been looked at
local function factsStep(tJob)
	local animals = tJob.animals
	local tOut = tJob.tFacts
	while tJob.nFactsAt < #tJob.tAnimals do
		tJob.nFactsAt = tJob.nFactsAt + 1
		local a = tJob.tAnimals[tJob.nFactsAt]
		local sp = a.species
		if type(sp) == "string" and sp ~= "" and tOut[sp] == nil then
			if F.tCollective[sp] == nil then
				local bBoid = try(animals, "IsSpeciesABoid", sp)
				local bColony = try(tJob.tAPIs.exhibits, "IsColonySpecies", sp)
				if bBoid == true or bColony == true then
					F.tCollective[sp] = true
				elseif bBoid == false or bColony == false then
					F.tCollective[sp] = false
				end
			end
			if F.tCollective[sp] then
				tOut[sp] = { collective = true }
			elseif string.sub(a.id, 1, 1) ~= "x" then
				local t = F.tFacts[sp]
				if t == nil then
					t = {}
					local bOk, nMat, nInf = pcall(animals.GetSpeciesFertilityBounds, animals, sp)
					if bOk and type(nMat) == "number" then
						t.maturity, t.infertility = nMat, type(nInf) == "number" and nInf or nil
					end
					local bOk2, _, nLife = pcall(animals.GetSpeciesLongevity, animals, sp)
					if bOk2 and type(nLife) == "number" then
						t.life = nLife
					end
					if t.maturity ~= nil then
						F.tFacts[sp] = t
					end
				end
				if F.tSocial[sp] == nil then
					local tSoc = try(animals, "GetSocialRequirements", sp)
					if type(tSoc) == "table" and type(tSoc.nMax) == "number" then
						F.tSocial[sp] = { min = type(tSoc.nMin) == "number" and tSoc.nMin or nil, max = tSoc.nMax }
					end
				end
				if F.tMaturation[sp] == nil and tonumber(a.id) ~= nil then
					local tSoc = try(animals, "GetSocialityData", tonumber(a.id))
					if type(tSoc) == "table" and tSoc.nMaturationType ~= nil then
						for _, m in ipairs({ { "MaturationType_RejectMales", "males" }, { "MaturationType_RejectFemales", "females" },
							{ "MaturationType_RejectAll", "all" }, { "MaturationType_RejectNone", "none" } }) do
							local v = enum(animals, m[1])
							if v ~= nil and v == tSoc.nMaturationType then
								F.tMaturation[sp] = m[2]
							end
						end
					end
				end
				t.social, t.maturation = F.tSocial[sp], F.tMaturation[sp]
				tOut[sp] = t
				return false
			end
		end
	end
	return true
end

local function snapshot(tJob)
	local tAPIs = tJob.tAPIs
	local tHabitats = array()
	for _, h in ipairs(tJob.tHabitatOrder) do
		if type(h) == "string" and (string.sub(h, 1, 3) == "xh:" or string.sub(h, 1, 3) == "xe:") then
			tHabitats[#tHabitats + 1] = { id = h, name = tJob.tExhibitNames[h], kind = "exhibit" }
		else
			tHabitats[#tHabitats + 1] = { id = idString(h), name = tJob.tHabitatNames[h], kind = "habitat" }
		end
	end
	local sMode = "unknown"
	pcall(function()
		local n = tAPIs.franchise:GetPlanetHubType()
		if n ~= nil then
			sMode = (n == tAPIs.franchise.PlanetHubType_FranchiseOnline) and "franchise" or "offline"
		end
	end)
	local sPark = try(tAPIs.park, "GetParkName")
	local tTrade = nil
	pcall(function()
		local nId = next(tAPIs.facilities:GetTradeCentres())
		if nId ~= nil then
			tTrade = { id = idString(nId), name = entityName(nId) or "Trade centre" }
		end
	end)
	-- the groups this snapshot holds: the page gives it only to subscribers it covers
	local tGroups = array()
	for _, g in ipairs(GROUP_ORDER) do
		if tJob.tGroups[g] then
			tGroups[#tGroups + 1] = g
		end
	end
	local t = {
		v = VERSION, seq = tJob.nSeq, scope = "park", groups = tGroups, speciesFacts = tJob.tFacts, mode = sMode,
		park = type(sPark) == "string" and sPark or "", tradeCentre = tTrade, habitats = tHabitats, habs = tJob.tHabs,
		animals = array(),
	}
	if tJob.tGroups.parents then
		t.anc = {}
	end
	if tJob.tGroups.bonds then
		t.bondsOk = tJob.bBondsOk == true
	end
	return t
end

-- BATCH list reads (the next ids of tIDs after nFrom); one bad id must not
-- hide the others: a failed batch is read one by one
local function readBatch(oAPI, tIDs, nFrom)
	local tSlice = {}
	for i = nFrom + 1, math.min(#tIDs, nFrom + BATCH) do
		tSlice[#tSlice + 1] = tIDs[i]
	end
	local bOk, tData = pcall(oAPI.GetUIAnimalListDataForIDs, oAPI, tSlice)
	if not bOk or type(tData) ~= "table" then
		tData = {}
		for _, e in ipairs(tSlice) do
			local bOne, tOne = pcall(oAPI.GetUIAnimalListDataForIDs, oAPI, { e })
			if bOne and type(tOne) == "table" then
				tData[e] = tOne[e]
			end
		end
	end
	return { tIDs = tSlice, tData = tData, i = 0 }
end

-- one animal's record from the batch in hand
local function recordNext(tJob, fnAdd)
	local b = tJob.tBatch
	b.i = b.i + 1
	local e = b.tIDs[b.i]
	if b.i >= #b.tIDs then
		tJob.tBatch = nil
	end
	local t = b.tData[e]
	if type(t) == "table" and t.bAlive ~= false then
		fnAdd(tJob, e, t)
	end
end

-- the snapshot's text: its head in three parts, the ancestors going between
-- the first two and the animals between the last two
local function headTexts(tJob)
	local s = ParkFetch.Encode(snapshot(tJob))
	local function cut(sFrom, sMark, nKeep)
		local i = string.find(sFrom, sMark, 1, true)
		return string.sub(sFrom, 1, i + nKeep - 1), string.sub(sFrom, i + nKeep)
	end
	-- keys in order: ..."anc":{},"animals":[],...
	if tJob.tGroups.parents then
		tJob.sHead, s = cut(s, '"anc":{}', #'"anc":{')
	end
	tJob.sBefore, tJob.sAfter = cut(s, '"animals":[]', #'"animals":[')
end

-- the next piece of the job; true when it is done (sent). tJob.sStep names
-- it, for the step times (State's tSteps)
local function step(tJob)
	if tJob.sPhase == "animals" then
		if tJob.tBatch ~= nil then
			tJob.sStep = "record"
			recordNext(tJob, addParkAnimal)
		elseif tJob.nIndex >= #tJob.tIDs then
			tJob.sPhase = "exhibits"
		else
			tJob.sStep = "list read"
			tJob.tBatch = readBatch(tJob.animals, tJob.tIDs, tJob.nIndex)
			tJob.nIndex = tJob.nIndex + #tJob.tBatch.tIDs
		end
	elseif tJob.sPhase == "exhibits" then
		local exhibits = tJob.tAPIs.exhibits
		if tJob.tBatch ~= nil then
			tJob.sStep = "exhibit record"
			recordNext(tJob, addExhibitAnimal)
		elseif tJob.nExhibitIndex >= #tJob.tExhibitIDs or exhibits == nil then
			tJob.sPhase = tJob.tGroups.bonds and "bonds" or (tJob.tGroups.parents and "ancestors" or "facts")
			if tJob.sPhase == "bonds" then
				tJob.sStep = "bond groups"
				bondJobs(tJob)
			end
		else
			tJob.sStep = "exhibit read"
			tJob.tBatch = readBatch(exhibits, tJob.tExhibitIDs, tJob.nExhibitIndex)
			tJob.nExhibitIndex = tJob.nExhibitIndex + #tJob.tBatch.tIDs
		end
	elseif tJob.sPhase == "bonds" then
		tJob.sStep = "bond"
		local bOk, bDone = pcall(bondStep, tJob)
		if not bOk then
			-- the bond pass never costs the fetch: no bond data at all
			tJob.bBondsOk = false
			bDone = true
		end
		if bDone then
			bondsDone(tJob)
			tJob.sPhase = tJob.tGroups.parents and "ancestors" or "facts"
		end
	elseif tJob.sPhase == "ancestors" then
		tJob.sStep = "ancestor"
		if ancestorStep(tJob) then
			tJob.sPhase = "facts"
		end
	elseif tJob.sPhase == "facts" then
		tJob.sStep = "species facts"
		if factsStep(tJob) then
			tJob.sPhase = "habitats"
		end
	elseif tJob.sPhase == "habitats" then
		tJob.sStep = "habitat name"
		local h = tJob.tAllHabs[#tJob.tHabs + 1]
		if h == nil then
			tJob.sPhase = "head"
		else
			local hid = try(tJob.tAPIs.habitat, "GetHabitatIDFromEntityID", h)
			tJob.tHabs[#tJob.tHabs + 1] = { id = idString(h), name = entityName(h) or "", hid = hid ~= nil and idString(hid) or nil }
		end
	elseif tJob.sPhase == "head" then
		tJob.sStep = "head"
		headTexts(tJob)
		tJob.tOut = { tJob.sHead }
		tJob.nEncoded = 0
		tJob.sPhase = tJob.tGroups.parents and "ancestor texts" or "animal texts"
		if tJob.sPhase == "animal texts" then
			tJob.tOut[1] = tJob.sBefore
		end
	elseif tJob.sPhase == "ancestor texts" then
		tJob.sStep = "ancestor text"
		-- the page reads them by key: their order doesn't matter, so they aren't sorted
		local tAnc, k = tJob.tAnc or {}, tJob.kAnc
		local tParts = {}
		for _ = 1, ANC_TEXT do
			local v
			k, v = next(tAnc, k)
			if k == nil then
				break
			end
			tParts[#tParts + 1] = (tJob.kAnc == nil and #tParts == 0) and "" or ","
			tParts[#tParts + 1] = encodeString(tostring(k))
			tParts[#tParts + 1] = ":"
			encode(v, tParts)
		end
		tJob.tOut[#tJob.tOut + 1] = table.concat(tParts)
		tJob.kAnc = k
		if k == nil then
			tJob.tOut[#tJob.tOut + 1] = tJob.sBefore
			tJob.sPhase = "animal texts"
		end
	elseif tJob.sPhase == "animal texts" then
		local n = tJob.nEncoded + 1
		if n <= #tJob.tAnimals then
			tJob.sStep = "animal text"
			local tParts = { n > 1 and "," or "" }
			encode(tJob.tAnimals[n], tParts)
			tJob.tOut[#tJob.tOut + 1] = table.concat(tParts)
			tJob.nEncoded = n
		else
			tJob.sStep = "join"
			tJob.tOut[#tJob.tOut + 1] = tJob.sAfter
			tJob.sJson = table.concat(tJob.tOut)
			tJob.nPart, tJob.nParts = 0, math.max(1, math.ceil(#tJob.sJson / CHUNK))
			tJob.sPhase = "send"
		end
	elseif tJob.sPhase == "send" then
		tJob.sStep = "send"
		local Swap = need("BEAST.Swap")
		tJob.nPart = tJob.nPart + 1
		local sPart = string.sub(tJob.sJson, (tJob.nPart - 1) * CHUNK + 1, tJob.nPart * CHUNK)
		if Swap ~= nil and Swap.BroadcastTo ~= nil then
			pcall(Swap.BroadcastTo, "park", "BEAST_ParkChunk", { seq = tJob.nSeq, part = tJob.nPart, parts = tJob.nParts, text = sPart })
		end
		F.nSent = F.nSent + 1
		if tJob.nPart >= tJob.nParts then
			F.tLastPlaces = tJob.tPlaces
			F.nFetches = F.nFetches + 1
			F.nLastAnimals = #tJob.tAnimals
			F.nLastFrames = tJob.nFrames
			return true
		end
	end
	return false
end

-- a new job from a fresh listing (its frame is the listing's own)
local function start(tAPIs, tList)
	F.nSeq = F.nSeq + 1
	F.nLastStart = clock()
	F.bWanted = false
	F.tJob = {
		nSeq = F.nSeq, tAPIs = tAPIs, animals = tAPIs.animals, tGroups = groupsAsked(), nJuvenile = enum(tAPIs.animals, "Juvenile"),
		tHabOf = tList.tHabOf, tAllHabs = tList.tAllHabs, tIDs = tList.tIDs, tExhibitIDs = tList.tExhibitIDs, tPlaces = tList.tPlaces,
		nIndex = 0, nExhibitIndex = 0, sPhase = "animals", tAnimals = array(), tHabitatNames = {}, tHabitatOrder = {},
		tExhibitNames = {}, tPresent = {}, tAdults = {}, tBonded = {}, tFacts = {}, nFactsAt = 0, tHabs = array(), nFrames = 0,
	}
end

local function asking()
	return next(F.tAsks) ~= nil
end

local function watching()
	for _, a in pairs(F.tAsks) do
		if a.bWatch then
			return true
		end
	end
	return false
end

local function drop(sWhy)
	if F.tJob ~= nil then
		F.tJob = nil
		F.nDropped = F.nDropped + 1
		F.bWanted = true
		log("info", "park fetch dropped (" .. sWhy .. "); it starts again in the park")
	end
end
ParkFetch.Drop = drop

-- with no job: whether a start is due now (a mod asks, and an ask waits or
-- the watch's check is due, and the last start is MERGE_S behind)
local function startDue(nNow)
	if not asking() then
		return false
	end
	local bDue = F.bWanted or (watching() and (F.nLastWatch == nil or nNow == nil or nNow - F.nLastWatch >= WATCH_S))
	local bMerged = F.nLastStart ~= nil and nNow ~= nil and nNow - F.nLastStart < MERGE_S
	return bDue and not bMerged
end

-- for the tick runner: true when a frame has nothing to do (no job, no
-- start due), so it neither calls Frame nor asks the park guard for it. A
-- job in hand is never idle: a frame the guard doesn't pass drops it
ParkFetch.Idle = function()
	return F.tJob == nil and not startDue(clock())
end

-- one game frame (BEAST.Tick, before the mods' ticks). bSafe: the park
-- guard passed this frame. -> the ms it spent
ParkFetch.Frame = function(bSafe)
	if not bSafe then
		drop("the park guard closed")
		return 0
	end
	local nNow = clock()
	if F.tJob == nil and not startDue(nNow) then
		return 0
	end
	local tStart = perfNow()
	-- the frame's longest step, and each step's longest time, for BEAST Debug
	local sLongest, nLongest, nDone = nil, -1, 0
	local function timed(sStep)
		local nAt = perfMs(tStart)
		local nStep = nAt - nDone
		nDone = nAt
		if nStep > nLongest then
			sLongest, nLongest = sStep, nStep
		end
		if nStep > (F.tSteps[sStep] or 0) then
			F.tSteps[sStep] = nStep
		end
		return nAt
	end
	local bOk, sErr = pcall(function()
		if F.tJob == nil then
			local tAPIs = worldAPIs()
			local tList = tAPIs and listing(tAPIs)
			F.nLastWatch = nNow
			if tList ~= nil and (F.bWanted or not samePlaces(tList.tPlaces, F.tLastPlaces)) then
				if not F.bWanted then
					F.nChanges = F.nChanges + 1
				end
				start(tAPIs, tList)
			end
			-- the listing has this frame to itself
			timed("listing")
			return
		end
		local tJob = F.tJob
		tJob.nFrames = tJob.nFrames + 1
		local nAt
		repeat
			tJob.sStep = nil
			local bDone = step(tJob)
			nAt = timed(tJob.sStep or "between steps")
			if bDone then
				F.tJob = nil
				return
			end
		until nAt >= SLICE_MS or tStart == nil
	end)
	if not bOk then
		-- the step that failed takes its own time, not the step before it
		timed(F.tJob and (F.tJob.sStep or "between steps") or "listing")
		F.tJob = nil
		log("error", "park fetch failed, dropped: " .. tostring(sErr))
	end
	local nMs = perfMs(tStart)
	local sStep = sLongest or "failed"
	F.nFrames = F.nFrames + 1
	if nMs > OVER_MS then
		F.nOver = F.nOver + 1
		F.tOver[sStep] = (F.tOver[sStep] or 0) + 1
	end
	if nMs > F.nMaxMs then
		F.nMaxMs, F.sMaxAt = nMs, sStep
	end
	return nMs
end

-- a park page's ask (BEAST_ParkAsk "mod\tgroups\twatch"); "mod\t-" stops
-- that mod's asks. From the park page only
ParkFetch.Ask = function(sWhere, vLine)
	if sWhere ~= "park" then
		log("warn", "a park fetch ask from the " .. tostring(sWhere) .. " page; dropped")
		return
	end
	if type(vLine) ~= "string" then
		return
	end
	local sMod, sGroups, sWatch = string.match(vLine, "^([^\t]+)\t([^\t]*)\t?(.*)$")
	if sMod == nil then
		log("warn", "a park fetch ask BEAST can't read: " .. string.sub(vLine, 1, 80))
		return
	end
	if sGroups == "-" then
		F.tAsks[sMod] = nil
		return
	end
	local tGroups = {}
	for g in string.gmatch(sGroups, "[^,]+") do
		if GROUPS[g] then
			tGroups[g] = true
		end
	end
	F.tAsks[sMod] = { tGroups = tGroups, bWatch = sWatch == "1" }
	F.bWanted = true
end

-- the park closed (BEAST.World park-close): its job and asks go; the next park's page asks again.
-- Its animals' records and the ancestors' parents go too: the next park reads its own
ParkFetch.ParkClosed = function()
	drop("the park closed")
	F.tAsks = {}
	F.bWanted = false
	F.tLastPlaces = nil
	F.tStatic = {}
	F.tAncestors = {}
end

-- for BEAST Debug and tests
ParkFetch.State = function()
	local nAsks = 0
	for _ in pairs(F.tAsks) do
		nAsks = nAsks + 1
	end
	return { nAsks = nAsks, bJob = F.tJob ~= nil, sPhase = F.tJob and F.tJob.sPhase or nil, nFetches = F.nFetches,
		nDropped = F.nDropped, nFrames = F.nFrames, nMaxMs = F.nMaxMs, sMaxAt = F.sMaxAt, nOver = F.nOver,
		tOver = F.tOver, tSteps = F.tSteps, nSent = F.nSent,
		nChanges = F.nChanges, nLastAnimals = F.nLastAnimals, nLastFrames = F.nLastFrames, nSeq = F.nSeq }
end

-- { name = number } as "name 2.10, name 0.90", the largest nMost first
local function largest(tBy, nMost, sFormat)
	local tNames = {}
	for s in pairs(tBy) do
		tNames[#tNames + 1] = s
	end
	table.sort(tNames, function(a, b)
		if tBy[a] ~= tBy[b] then
			return tBy[a] > tBy[b]
		end
		return a < b
	end)
	local tOut = {}
	for i = 1, math.min(nMost, #tNames) do
		tOut[i] = tNames[i] .. " " .. string.format(sFormat, tBy[tNames[i]])
	end
	return table.concat(tOut, ", ")
end

-- one line for BEAST Debug: what the fetch did, its slowest frame with that
-- frame's longest step, the frames over OVER_MS by their longest step, and
-- the longest time of the slowest steps. Since the game started, every park
ParkFetch.StateText = function()
	local t = ParkFetch.State()
	local sNow = t.bJob and ("reading (" .. tostring(t.sPhase) .. ")") or "idle"
	local s = "park fetch: " .. sNow .. "; mods asking " .. t.nAsks .. "; " .. t.nFetches .. " fetches, " .. t.nChanges
		.. " by a change, " .. t.nDropped .. " dropped"
	if t.nLastAnimals ~= nil then
		s = s .. "; last: " .. t.nLastAnimals .. " animals in " .. tostring(t.nLastFrames or "?") .. " frames"
	end
	if t.nFrames > 0 then
		s = s .. "; slowest frame " .. string.format("%.2f", t.nMaxMs) .. " ms (" .. tostring(t.sMaxAt or "?") .. "), "
			.. t.nOver .. " of " .. t.nFrames .. " frames over " .. OVER_MS .. " ms"
			.. (t.nOver > 0 and (" (" .. largest(t.tOver, 4, "%d") .. ")") or "")
			.. "; slowest steps in ms: " .. largest(t.tSteps, 6, "%.2f")
	end
	return s
end
