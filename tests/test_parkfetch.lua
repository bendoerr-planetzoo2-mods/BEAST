-----------------------------------------------------------------------
--  Offline test of BEAST.ParkFetch (phase 4 plan 5d E5; Zoo Breeding
--  Master release 1 plan B8) on a fake park: a park page's ask; the
--  listing in a frame of its own; reads sliced at about 1.2 ms a frame;
--  the snapshot in parts to the park page, in PZ2QoL's shape, trimmed to
--  the groups asked; asks merged to a start every 5 s; a change seen while
--  watching; a job dropped by the start screen (Exit to Main Menu over a
--  kept park), a world switch, and the park's close; an ask from the hub
--  page dropped; a group asked after a fetch without it (narrow, then
--  wide); an ancestor's failed lookup asked again, and an animal's own
--  failed parents or genes read; an idle fetch doesn't ask the park guard; a false game answer kept (IsHabitat, collective
--  species); a failed exhibit batch read one by one.
--  Run from the repo root:  lua.exe tests\test_parkfetch.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
local check = G.check

local HUB, PARK = "coui://UIGameface/Frontend.html", "coui://UIGameface/HUD.html"
local COST = 0.03   -- ms a GetUIAnimalListDataForIDs id costs on the fake timer (2.72: 25-30 us)

local function controller(sName)
	package.preload[sName] = function() return G.subclass(require("UI2.ViewWrapper")) end
	return require(sName)
end

local function page(sController, sAddress)
	local o = controller(sController):new()
	o:Init({ sViewName = "Test", sViewAddress = sAddress })
	o:_Ready()
	return o
end

local function count(sPlain)
	local n = 0
	for _, e in ipairs((require("BEAST.Log").ReadAll())) do
		if string.find(e.sText, sPlain, 1, true) then
			n = n + 1
		end
	end
	return n
end

-- the fake park: habitats 101 and 102; N animals in them (wolves, a monogamous
-- pair 1 and 2 in 101), one more at the trade centre (entity 900); each
-- animal's parents are two absent ancestors, whose parents are known too.
-- Entity 103 is no habitat (IsHabitat false), though it lists an animal
-- (950). Three exhibit koi (7001-7003): a read with 7002 in it fails.
-- P.tFailParents[guid]: that GetParents throws; P.tFailGenes[entity]: that
-- GetGenes throws; P.nListingMs: what listing the habitats costs;
-- P.nRecordMs, P.nHabMs: what an animal's and a habitat's own calls cost;
-- P.tExhibit: the exhibit animals, when not those three
local P = {}
local function genes(c)
	local t = {}
	for i = 1, 12 do
		t[i] = c
	end
	return { tFertility = t, tImmunity = t, tSize = t, tLongevity = t }
end
local function fakePark(n)
	P = { tHabOf = {}, nListCalls = 0, nIds = 0, nBoidCalls = 0, tFailParents = {}, tFailGenes = {} }
	for e = 1, n do
		P.tHabOf[e] = (e % 2 == 1 or e == 2) and 101 or 102
	end
	local animals = {
		Juvenile = 0,
		CurrentLocationType_Habitat = 1, CurrentLocationType_TradeCentre = 2,
		GetUIAnimalListDataForIDs = function(_, ids)
			P.nListCalls = P.nListCalls + 1
			P.nIds = P.nIds + #ids
			G.nPerf = G.nPerf + COST * #ids
			local t = {}
			for _, e in ipairs(ids) do
				t[e] = { bAlive = true, sName = "A" .. e, sSpecies = "Wolf", nGender = e % 2, nAgeGroup = (e == 3) and 0 or 1,
					nAge = 5.04, sLocation = P.tHabOf[e] and ("Habitat " .. P.tHabOf[e]) or "Trade Centre",
					nLocationType = P.tHabOf[e] and 1 or 2 }
			end
			return t
		end,
		EntityIDToAnimalGUID = function(_, e) return 10000 + e end,
		GetParents = function(_, g)
			if P.tFailParents[g] then
				error("no record for " .. tostring(g))
			end
			if g < 20000 then
				return { 20000 + g, 30000 + g }
			end
			return { 40000 + g % 100 }
		end,
		GetGenes = function(_, e)
			if P.tFailGenes[e] then
				error("no genes for " .. tostring(e))
			end
			return genes(e == 1 and "A" or "C")
		end,
		GetAnimalTransportData = function()
			G.nPerf = G.nPerf + (P.nRecordMs or 0)
			return { bHasTransportJob = false }
		end,
		GetAgeQuarterForUI = function() return 2 end,
		GetMateData = function(_, e)
			if e == 1 or e == 2 then
				return { bIsMonogamous = true, tMateData = { { nID = e == 1 and 2 or 1 } } }
			end
			return { bIsMonogamous = false, tMateData = {} }
		end,
		GetMatingMonogamyIcon = function(_, e, o) return ((e == 1 and o == 2) or (e == 2 and o == 1)) and "ring" or "IconLock" end,
		GetAssignedHabitatEntityID = function(_, e) return P.tHabOf[e] end,
		IsInDeathState = function() return false end,
		GetCurrentMournTimeForUI = function() return true, 0 end,
		GetSpeciesFertilityBounds = function() return 2, 10 end,
		GetSpeciesLongevity = function() return 0, 14 end,
		GetSocialRequirements = function() return { nMin = 2, nMax = 8 } end,
		IsSpeciesABoid = function()
			P.nBoidCalls = P.nBoidCalls + 1
			return false
		end,
		HasEnemiesInHabitat = function() return false end,
		GetAgeProps = function() return { nAdult = 0.2 } end,
		GetAnimalDeathAge = function() return 14 end,
		GetAge = function() return 1.5 end,
	}
	local habitat = {
		GetHabitats = function()
			G.nPerf = G.nPerf + (P.nListingMs or 0)
			return { 101, 102, 103 }
		end,
		IsHabitat = function(_, h) return h ~= 103 end,
		GetAnimalsInHabitat = function(_, h)
			if h == 103 then
				return { 950 }
			end
			local t = {}
			for e = 1, n do
				if P.tHabOf[e] == h then
					t[#t + 1] = e
				end
			end
			return t
		end,
		GetHabitatIDFromEntityID = function(_, h)
			G.nPerf = G.nPerf + (P.nHabMs or 0)
			return h + 5000
		end,
	}
	local helpers = {
		AnimalListType_Habitat = 1, AnimalListType_HabitatInTradeCenterWithEntities = 2,
		GetAllAnimalEntities = function(_, nList) return nList == 2 and { 900 } or {} end,
	}
	P.tAPIs = {
		animals = animals, habitat = habitat, animalsDataHelpers = helpers,
		exhibits = {
			GetAllAnimalIDs = function() return P.tExhibit or { 7001, 7002, 7003 } end,
			IsColonySpecies = function() return false end,
			GetUIAnimalListDataForIDs = function(_, ids)
				local t = {}
				for _, uid in ipairs(ids) do
					if uid == 7002 then
						error("bad exhibit animal " .. uid)
					end
					t[uid] = { bAlive = true, sName = "X" .. uid, sSpecies = "Koi", nGender = 0, nAgeGroup = 1, sLocation = "Koi Pond" }
				end
				return t
			end,
			GetAnimalFamilyMemberUID = function() return 0 end,
			GetMarketAnimalGenes = function() return genes("B") end,
		},
		facilities = { GetTradeCentres = function() return { [77] = true } end },
		franchise = { GetPlanetHubType = function() return 1 end, PlanetHubType_FranchiseOnline = 1 },
		park = { GetParkName = function() return "Test Park" end },
	}
	api.world.GetWorldAPIs = function() return P.tAPIs end
	api.ui2 = api.ui2 or {}
	api.ui2.GetEntityName = function(e) return e == 77 and "Trade Centre" or ("Habitat " .. e) end
end

local function game(n)
	G.reset()
	G.start({ "BEAST" })
	fakePark(n)
	G.sWorld = "startscreenglobe"
	G.startScreen(true)
	G.advance(2)
	G.GameScript.TransitionToNewWorld(G.GameScript, "startscreenglobe", "franchise")
	G.startScreen(false)
	G.advance(1)
	return require("BEAST.ParkFetch")
end

local function ask(o, sLine)
	for _, fn in ipairs(o.tListeners.BEAST_ParkAsk or {}) do
		fn(sLine)
	end
end

local function chunks(o)
	local t = {}
	for _, e in ipairs(o.tSent) do
		if e[1] == "BEAST_ParkChunk" then
			t[#t + 1] = e[2]
		end
	end
	return t
end

-- the snapshot sent last, joined: its seq and text
local function lastSnapshot(o)
	local tParts, nSeq = {}, nil
	for _, c in ipairs(chunks(o)) do
		if nSeq ~= c.seq then
			tParts, nSeq = {}, c.seq
		end
		tParts[c.part] = c.text
	end
	return nSeq, table.concat(tParts)
end

local function has(s, sPlain)
	return string.find(s, sPlain, 1, true) ~= nil
end

-----------------------------------------------------------------------
-- 1. An ask: the listing's own frame, sliced reads, the snapshot in parts
-----------------------------------------------------------------------
local ParkFetch = game(200)
local oPark = page("UI.Controllers.HUDUI", PARK)
local oHub = page("UI.Controllers.FrontEndUI", HUB)
-- each page's beast.js says it started, so the fail-safe's stage e keeps the mods on over a long test
for _, o in ipairs({ oPark, oHub }) do
	o.tListeners.BEAST_Report[1]("BEAST\tstarted\tbeast.js on the page")
end
-- the park guard's asks, counted (the tick runner looks ParkSafe up each frame)
local World = require("BEAST.World")
local fnParkSafe, nSafe = World.ParkSafe, 0
World.ParkSafe = function(...)
	nSafe = nSafe + 1
	return fnParkSafe(...)
end
check(ParkFetch.State().nAsks == 0, "no ask, no work")
G.advance(3)
check(P.nListCalls == 0, "no ask: the park is not read")
check(nSafe == 0, "idle (no ask, no job): the park guard isn't asked for the fetch (" .. nSafe .. ")")
ask(oPark, "Zbm\tgenes,parents,bonds,growth,bogus\t0")
check(ParkFetch.State().nAsks == 1, "the park page's ask is kept")
G.advance(1)
check(ParkFetch.State().bJob and P.nListCalls == 0, "the first frame lists the park: no reads in it")
local nFrames = 0
while ParkFetch.State().bJob and nFrames < 200 do
	G.advance(1)
	nFrames = nFrames + 1
end
local tState = ParkFetch.State()
check(not tState.bJob and tState.nFetches == 1, "the fetch finished (" .. nFrames .. " frames)")
check(P.nIds == 201, "every animal read once, the trade centre's too (" .. P.nIds .. ")")
check(tState.nLastFrames ~= nil and tState.nLastFrames >= 5 and tState.nLastFrames <= nFrames, "its frames kept (" .. tostring(tState.nLastFrames) .. ")")
check(nFrames >= 5, "the reads spread over frames at about 1.2 ms each (" .. nFrames .. " frames)")
check(tState.nMaxMs <= ParkFetch.SLICE_MS + ParkFetch.BATCH * COST + 0.01, "no frame's fetch work over 1.2 ms and one batch ("
	.. string.format("%.2f", tState.nMaxMs) .. " ms)")
local nSeq, sJson = lastSnapshot(oPark)
check(nSeq == 1 and #chunks(oPark) >= 1, "the snapshot went to the park page, in " .. #chunks(oPark) .. " part(s)")
check(#chunks(oHub) == 0, "not to the hub page")
check(has(sJson, '"scope":"park"') and has(sJson, '"park":"Test Park"') and has(sJson, '"mode":"franchise"'), "the park's facts")
check(has(sJson, '"tradeCentre":{"id":"77","name":"Trade Centre"}'), "the trade centre")
check(has(sJson, '"name":"A1"') and has(sJson, '"guid":"10001"') and has(sJson, '"hab":"101"') and has(sJson, '"loc":"Habitat 101"'), "an animal's list data and place")
check(has(sJson, '"genes":{"F":"AAAAAAAAAAAA","I":"AAAAAAAAAAAA","L":"AAAAAAAAAAAA","S":"AAAAAAAAAAAA"}'), "its genes as PZ2QoL's strings")
check(has(sJson, '"par":["30001","40001"]'), "its parents")
check(has(sJson, '"anc":{') and has(sJson, '"30001":["40001"]'), "absent ancestors' parents")
check(has(sJson, '"lt":"trade"') and has(sJson, '"name":"A900"'), "the animal at the trade centre")
check(has(sJson, '"bondsOk":true') and has(sJson, '"bond":{"here":true,"lock":[],"mate":"2","ring":true}'), "the bond pass: pair 1 and 2 ringed")
check(has(sJson, '"juv":true') and has(sJson, '"adultIn":1.3'), "a juvenile's growing up (growth)")
check(has(sJson, '"speciesFacts":{"Wolf":{"infertility":10,"life":14,"maturity":2,"social":{"max":8,"min":2}}}'), "the species' facts")
check(has(sJson, '"age":5'), "ages to 0.1 year")
check(has(sJson, '"groups":["list","genes","parents","bonds","growth"]'), "the snapshot names its groups (bogus left out)")
check(has(sJson, '"hid":"5101"') and not has(sJson, '"hid":"5103"') and not has(sJson, '"name":"A950"'),
	"an entity whose IsHabitat is false: not a habitat, its animal not read")
check(BEASTState.tParkFetch.tCollective.Wolf == false and BEASTState.tParkFetch.tCollective.Koi == false,
	"a species the game says isn't collective: kept as false")
check(has(sJson, '"name":"X7001"') and has(sJson, '"name":"X7003"') and not has(sJson, '"name":"X7002"'),
	"an exhibit batch that failed: read one by one, only the bad one missing")
check(has(sJson, '"id":"x7001"') and has(sJson, '"genes":{"F":"BBBBBBBBBBBB"'), "an exhibit animal, with its genes")

-----------------------------------------------------------------------
-- 2. Merged: an ask within 5 s waits; the list group only
-----------------------------------------------------------------------
ask(oPark, "Zbm\t\t0")
G.advance(60)
check(ParkFetch.State().nFetches == 1 and not ParkFetch.State().bJob, "an ask a second after a start waits")
local nTo = 0
while ParkFetch.State().nFetches < 2 and nTo < 600 do
	G.advance(1)
	nTo = nTo + 1
end
check(ParkFetch.State().nFetches == 2, "and starts once 5 s have passed")
nSeq, sJson = lastSnapshot(oPark)
check(nSeq == 2 and not has(sJson, '"genes"') and not has(sJson, '"par"') and not has(sJson, '"bond"') and not has(sJson, '"anc"'),
	"list only: no genes, parents, bonds or ancestors")
check(has(sJson, '"name":"A1"'), "the list data still")
check(has(sJson, '"groups":["list"]'), "and the snapshot says it holds the list only")
check(P.nBoidCalls == 2, "the collective check asked once a species, not again in a later fetch (" .. P.nBoidCalls .. ")")

-----------------------------------------------------------------------
-- 3. Watching: a change starts a fetch; no change, none
-----------------------------------------------------------------------
ask(oPark, "Zbm\tgenes\t1")
for _ = 1, 400 do
	G.advance(1)
end
local nAfterAsk = ParkFetch.State().nFetches
check(nAfterAsk == 3, "the watch's ask fetched once (" .. nAfterAsk .. ")")
local nSafeBefore = nSafe
for _ = 1, 700 do
	G.advance(1)
end
check(ParkFetch.State().nFetches == nAfterAsk and ParkFetch.State().nChanges == 0, "no change: no fetch")
check(nSafe - nSafeBefore <= 3, "watching, between checks: the guard is asked only when a check is due (" .. (nSafe - nSafeBefore)
	.. " in 700 frames)")
P.tHabOf[5] = 102
for _ = 1, 700 do
	G.advance(1)
end
local tW = ParkFetch.State()
check(tW.nChanges == 1 and tW.nFetches == nAfterAsk + 1, "an animal moved between habitats: one fetch (" .. tW.nChanges .. " changes, " .. tW.nFetches .. " fetches)")
ask(oPark, "Zbm\t-")
check(ParkFetch.State().nAsks == 0, "\"mod\\t-\" ends the mod's asks")

-----------------------------------------------------------------------
-- 4. Dropped mid-read: Exit to Main Menu over a kept park, a world switch
-----------------------------------------------------------------------
local function midRead()
	ask(oPark, "Zbm\tgenes,parents\t0")
	local n = 0
	while (not ParkFetch.State().bJob or ParkFetch.State().sPhase ~= "animals") and n < 600 do
		G.advance(1)
		n = n + 1
	end
	G.advance(1)
	return ParkFetch.State().bJob and ParkFetch.State().sPhase == "animals"
end
local bMid = midRead()
check(bMid, "a fetch in its reads (" .. tostring(ParkFetch.State().sPhase) .. ", job " .. tostring(ParkFetch.State().bJob) .. ", fetches " .. ParkFetch.State().nFetches .. ")")
local nDropped = ParkFetch.State().nDropped
G.startScreen(true)
local nBefore = P.nListCalls
G.advance(5)
check(ParkFetch.State().nDropped == nDropped + 1 and not ParkFetch.State().bJob, "the start screen up (Exit to Main Menu, the park kept): the job dropped")
check(P.nListCalls == nBefore, "no read after it")
check(count("park fetch dropped (the park guard closed)") >= 1, "logged")
G.startScreen(false)
for _ = 1, 700 do
	G.advance(1)
end
check(ParkFetch.State().nFetches >= nAfterAsk + 2, "back in the park, the dropped fetch runs again")
check(midRead(), "another fetch in its reads")
nDropped = ParkFetch.State().nDropped
G.bInWorldSwitch = true
G.advance(2)
check(ParkFetch.State().nDropped == nDropped + 1, "a world switch mid-read: dropped")
G.bInWorldSwitch = false

-----------------------------------------------------------------------
-- 5. The park's close: its asks go; an ask from the hub page is dropped
-----------------------------------------------------------------------
ask(oPark, "Zbm\tgenes\t1")
G.GameScript.TransitionToNewWorld(G.GameScript, "franchise", "startscreenglobe")
G.advance(2)
check(ParkFetch.State().nAsks == 0 and not ParkFetch.State().bJob, "park-close: no asks, no job")
ask(oHub, "Zbm\tgenes\t1")
check(ParkFetch.State().nAsks == 0 and count("a park fetch ask from the hub page; dropped") == 1, "an ask from the hub page: dropped, logged")
ask(oPark, "garbled")
check(count("a park fetch ask BEAST can't read") == 1, "a garbled ask: logged")

-----------------------------------------------------------------------
-- 6. The encoder: PZ2QoL's JSON, keys in order
-----------------------------------------------------------------------
check(ParkFetch.Encode({ b = 1, a = { 1, 2 }, c = ParkFetch.Array(), d = "x\"y", e = 1.5, f = false }) ==
	'{"a":[1,2],"b":1,"c":[],"d":"x\\"y","e":1.5,"f":false}', "the encoder")

-----------------------------------------------------------------------
-- 7. Narrow, then wide: a group asked after a fetch without it is read
--    then, not left empty from the first fetch's cached record
-----------------------------------------------------------------------
-- a fresh game in a park, both pages started; -> BEAST.ParkFetch, the park page
local function fresh(n)
	local PF = game(n)
	local oP = page("UI.Controllers.HUDUI", PARK)
	local oH = page("UI.Controllers.FrontEndUI", HUB)
	for _, o in ipairs({ oP, oH }) do
		o.tListeners.BEAST_Report[1]("BEAST\tstarted\tbeast.js on the page")
	end
	return PF, oP
end

-- an ask, then frames until its fetch is sent; -> the snapshot's text
local function fetch(PF, oP, sLine)
	local nBefore = PF.State().nFetches
	ask(oP, sLine)
	local n = 0
	while PF.State().nFetches == nBefore and n < 1200 do
		G.advance(1)
		n = n + 1
	end
	check(PF.State().nFetches == nBefore + 1, "the ask \"" .. (string.gsub(sLine, "\t", " ")) .. "\" fetched")
	local _, s = lastSnapshot(oP)
	return s
end

local A1_PARENTS = '"par":["30001","40001"]'
local A1_GENES = '"genes":{"F":"AAAAAAAAAAAA"'
local PF, oP = fresh(20)
local s = fetch(PF, oP, "Zbm\tgenes\t0")
check(has(s, A1_GENES) and not has(s, '"par"'), "genes first: A1's genes, no parents")
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(has(s, '"groups":["list","genes","parents"]'), "then genes and parents: the snapshot holds both")
check(has(s, A1_PARENTS) and has(s, A1_GENES), "A1 carries both: its parents read now, not left empty")
check(has(s, '"30001":["40001"]'), "and the absent ancestors")

PF, oP = fresh(20)
s = fetch(PF, oP, "Zbm\tparents\t0")
check(has(s, A1_PARENTS) and not has(s, '"genes"'), "parents first: A1's parents, no genes")
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(has(s, A1_PARENTS) and has(s, A1_GENES), "then genes and parents: A1 carries both, its genes read now")

-----------------------------------------------------------------------
-- 8. An absent ancestor's failed lookup isn't kept; park-close clears
--    the animals' records and the ancestors
-----------------------------------------------------------------------
PF, oP = fresh(20)
P.tFailParents[30001] = true
s = fetch(PF, oP, "Zbm\tparents\t0")
check(has(s, A1_PARENTS) and not has(s, '"30001":') and has(s, '"40001":'), "ancestor 30001's lookup failed: left out of anc")
P.tFailParents[30001] = nil
s = fetch(PF, oP, "Zbm\tparents\t0")
check(has(s, '"30001":["40001"]'), "the next fetch asks again and has it")
local F = BEASTState.tParkFetch
check(next(F.tAncestors) ~= nil and next(F.tStatic) ~= nil, "ancestors and records kept while the park is open")
G.GameScript.TransitionToNewWorld(G.GameScript, "franchise", "startscreenglobe")
G.advance(2)
check(next(F.tAncestors) == nil and next(F.tStatic) == nil, "park-close: both cleared")

-----------------------------------------------------------------------
-- 9. An animal's own failed parents or genes read isn't kept: the next
--    fetch asks again
-----------------------------------------------------------------------
PF, oP = fresh(20)
P.tFailParents[10001] = true
P.tFailGenes[1] = true
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(not has(s, A1_PARENTS) and not has(s, A1_GENES), "A1's GetParents and GetGenes threw: no parents or genes for it in this fetch")
check(has(s, '"par":["30002","40002"]'), "the others' reads are kept (A2's parents)")
P.tFailParents[10001] = nil
P.tFailGenes[1] = nil
s = fetch(PF, oP, "Zbm\tgenes,parents\t0")
check(has(s, A1_PARENTS), "the next fetch asks A1's parents again and has them")
check(has(s, A1_GENES), "and its genes")

-----------------------------------------------------------------------
-- 10. The slowest frame and its step, for BEAST Debug: a listing made to
--     take 3 ms is named, and counted over 2 ms
-----------------------------------------------------------------------
PF, oP = fresh(20)
check(PF.StateText() == "park fetch: idle; mods asking 0; 0 fetches, 0 by a change, 0 dropped", "before any ask: " .. PF.StateText())
P.nListingMs = 3
fetch(PF, oP, "Zbm\tgenes\t0")
local tS = PF.State()
check(tS.sMaxAt == "listing" and tS.nMaxMs >= 3 and tS.nOver == 1 and tS.tOver.listing == 1, "the slow listing named ("
	.. tostring(tS.sMaxAt) .. ", " .. tostring(tS.nMaxMs) .. " ms, " .. tostring(tS.nOver) .. " over)")
local sText = PF.StateText()
check(string.find(sText, "; last: 23 animals in " .. tS.nLastFrames .. " frames; slowest frame 3.0", 1, true) ~= nil
	and string.find(sText, " ms (listing), 1 of " .. tS.nFrames .. " frames over 2 ms (listing 1); slowest steps in ms: listing 3.0", 1, true) ~= nil,
	"the line: " .. sText)
-- a slow step late in the job is the one named, not the step its frame began with
P.nListingMs = 0
P.nHabMs = 4
fetch(PF, oP, "Zbm\tgenes\t0")
tS = PF.State()
check(tS.sMaxAt == "habitat name" and tS.nMaxMs >= 4 and tS.tOver["habitat name"] == 2, "a slow habitat's name named, each in a frame of its own ("
	.. tostring(tS.sMaxAt) .. ", " .. tostring(tS.tOver["habitat name"]) .. " frames)")

-- a step that takes 5 ms and then fails is the one named, not the step before it
PF, oP = fresh(20)
PF.Encode = function()
	G.nPerf = G.nPerf + 5
	error("no head")
end
ask(oP, "Zbm\tgenes\t0")
G.advance(60)
tS = PF.State()
check(tS.sMaxAt == "head" and tS.tSteps.head >= 5 and tS.nFetches == 0, "a step that fails keeps its name (" .. tostring(tS.sMaxAt) .. ")")
check(count("park fetch failed, dropped") >= 1, "and the failure is logged")

-----------------------------------------------------------------------
-- 11. Small steps (S37b: ten animals' records in one step took 4.95 ms in
--     a zoo of 471): an animal's own calls cost time too, and no frame
--     runs over the slice by more than one list read
-----------------------------------------------------------------------
PF, oP = fresh(200)
P.nRecordMs = 0.4
s = fetch(PF, oP, "Zbm\tgenes,parents,bonds,growth\t0")
tS = PF.State()
check(tS.nMaxMs <= PF.SLICE_MS + math.max(P.nRecordMs, PF.BATCH * COST) + 0.01, "200 animals at 0.4 ms a record: the slowest frame "
	.. string.format("%.2f", tS.nMaxMs) .. " ms (" .. tostring(tS.sMaxAt) .. ")")
check(tS.nOver == 0, "none over 2 ms")
local nA, nNames = 0, 0
for _ in string.gmatch(s, '"key":"') do
	nA = nA + 1
end
check(nA == 203 and tS.nLastAnimals == 203, "every animal once in the text (" .. nA .. ")")
local nAnc = 0
for _ in string.gmatch(string.match(s, '"anc":(%b{})') or "", '"%d+":%[') do
	nAnc = nAnc + 1
end
local nExpect = 0
for _ in pairs(BEASTState.tParkFetch.tAncestors) do
	nExpect = nExpect + 1
end
check(nAnc == nExpect and nAnc > 3 * 20, "every ancestor once, over several steps (" .. nAnc .. " of " .. nExpect .. ")")
check(not has(s, ",,") and not has(s, "{,") and not has(s, "[,") and not has(s, ",}") and not has(s, ",]")
	and not has(s, "}{") and not has(s, ']"'), "the commas are right where the parts join: none extra, none missing")

-----------------------------------------------------------------------
-- 12. The watch compares places: a move out and one in (the same count),
--     and an exhibit animal replaced, each start a fetch; no change, none
-----------------------------------------------------------------------
PF, oP = fresh(20)
fetch(PF, oP, "Zbm\tlist\t1")
local function changes(nSeconds)
	local n = PF.State().nChanges
	G.advance(nSeconds * 60)
	return PF.State().nChanges - n
end
check(changes(12) == 0, "nothing moved: no fetch")
P.tHabOf[4], P.tHabOf[5] = P.tHabOf[5], P.tHabOf[4]
check(changes(12) == 1, "two animals swapped habitats: one fetch")
P.tExhibit = { 7001, 7002, 7004 }
check(changes(12) == 1, "an exhibit animal gone and another come: one fetch")

G.done("parkfetch")
