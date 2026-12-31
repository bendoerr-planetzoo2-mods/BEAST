-- The running version, as the tests see it. Every test mod signs up with G.NEEDS, so a VERSION
-- bump needs no test edits (#143).
local G = dofile("tests/standins.lua")
local check = G.check

G.reset()
G.start({ "BEAST", "Content0" })
local Core = require("BEAST.Core")

check(G.BEAST == Core.VERSION, "standins reads BEAST's VERSION (" .. tostring(G.BEAST) .. ")")
check(G.NEEDS == G.MAJOR .. ".0" and Core.VersionProblem(G.NEEDS) == nil,
	"G.NEEDS " .. G.NEEDS .. " loads on this BEAST")
local sTooNew = Core.VersionProblem(G.TOO_NEW) or ""
check(string.find(sTooNew, "needs BEAST " .. G.TOO_NEW .. ".0 or a newer " .. G.MAJOR .. ".x", 1, true) ~= nil,
	"G.TOO_NEW " .. G.TOO_NEW .. " is refused as too new (" .. sTooNew .. ")")

-- Lab mods are real packs and keep their literal on disk; the tests load them signed up with G.NEEDS
local sSample = 'a needsBEAST = "9.1", b needsBEAST="9.0"'
local sMapped, nMapped = G.labSource("lab/X/Main/x.lua", sSample)
check(sMapped == 'a needsBEAST = "' .. G.NEEDS .. '", b needsBEAST = "' .. G.NEEDS .. '"' and nMapped == 2,
	"a lab file's needsBEAST literals become G.NEEDS (" .. tostring(sMapped) .. ", " .. tostring(nMapped) .. ")")
sMapped, nMapped = G.labSource("tests/x.lua", sSample)
check(sMapped == sSample and nMapped == 0, "a file outside lab/ is loaded as it is")

-- The mapping hides an on-disk need this BEAST refuses, which the game would skip. Allowed: a need
-- from an older major, which is every lab mod right after a major bump.
local function labProblem(sNeeds)
	local sWhy = Core.VersionProblem(sNeeds)
	if sWhy == nil or string.find(sWhy, "^written for BEAST ") ~= nil then return nil end
	return sWhy
end
check(labProblem(G.TOO_NEW) ~= nil, "a lab need above this BEAST is caught")
check(labProblem("x") ~= nil, "a lab need that isn't a version is caught")
check(labProblem((G.MAJOR - 1) .. ".9") == nil, "a lab need from an older major is allowed")

-- FailNeeds computes its own need, one minor above the running BEAST, so it isn't mapped
local tLab = {
	{ "lab/ErrorTest/Main/database.errortestluadatabase.lua", 0 },
	{ "lab/FailTest/Main/database.failtestluadatabase.lua", 1 },
	{ "lab/HookTest/HookTestA/Main/database.hooktestaluadatabase.lua", 0 },
	{ "lab/HookTest/HookTestB/Main/database.hooktestbluadatabase.lua", 0 },
	{ "lab/PageTest/Main/database.pagetestluadatabase.lua", 0 },
	{ "lab/PanelHookTest/Main/database.panelhooktestluadatabase.lua", 0 },
	{ "lab/ParkFetchTest/Main/database.parkfetchtestluadatabase.lua", 0 },
	{ "lab/ParkTick/Main/database.parktickluadatabase.lua", 0 },
	{ "lab/SettingsTest/Main/database.settingstestluadatabase.lua", 0 },
	{ "lab/ThirdTest/Main/database.thirdtestluadatabase.lua", 0 },
	{ "lab/ToolbarTest/Main/database.toolbartestluadatabase.lua", 0 },
}
local nFiles, nAll = 0, 0
for _, t in ipairs(tLab) do
	local sFile, nComputed = t[1], t[2]
	local f = io.open(sFile, "rb")
	check(f ~= nil, sFile .. " opens")
	if f ~= nil then
		local sText = f:read("a")
		f:close()
		local _, nFound = string.gsub(sText, "needsBEAST%s*=", "")
		local _, n = G.labSource(sFile, sText)
		check(n == nFound - nComputed, sFile .. ": " .. n .. " of " .. nFound .. " needsBEAST mapped")
		for sNeeds in string.gmatch(sText, 'needsBEAST%s*=%s*"([^"]*)"') do
			local sWhy = labProblem(sNeeds)
			check(sWhy == nil, sFile .. ': needsBEAST "' .. sNeeds .. '" (' .. tostring(sWhy) .. ")")
		end
		nFiles, nAll = nFiles + 1, nAll + n
	end
end
print("lab: " .. nFiles .. " files, " .. nAll .. " literals mapped")

-- BEAST must accept every pack in its own release. A new major has to edit the companions'
-- needsBEAST, and this is the check that goes red when it doesn't.
local function refused(tNames)
	local tWant, t = {}, {}
	for _, s in ipairs(tNames) do
		tWant[s] = true
	end
	for _, e in ipairs(Core.Skipped()) do
		if tWant[e.sName] then
			t[#t + 1] = e.sName .. ": " .. tostring(e.sWhy)
		end
	end
	return t
end

local tDirs = {}
local fRelease = io.open(".github/workflows/release.yml", "rb")
check(fRelease ~= nil, "release.yml opens")
if fRelease ~= nil then
	for sLine in fRelease:lines() do
		local sList = string.match(sLine, "^%s*packs:%s*(.+)$")
		if sList ~= nil then
			for sDir in string.gmatch(sList, "%S+") do
				tDirs[#tDirs + 1] = sDir
			end
			break
		end
	end
	fRelease:close()
end
print("release packs: " .. #tDirs .. ": " .. table.concat(tDirs, " "))
check(#tDirs >= 1, "release.yml lists the packs it ships")
local tCompanions = {}
for _, sDir in ipairs(tDirs) do
	local f = io.open(sDir .. "/Manifest.xml", "rb")
	check(f ~= nil, sDir .. "/Manifest.xml opens")
	if f ~= nil then
		f:close()
	end
	if sDir ~= "packs/BEAST" then
		tCompanions[#tCompanions + 1] = string.match(sDir, "([^/]+)$")
		G.DIRS[#G.DIRS + 1] = sDir .. "/Main/"
	end
end
print("companion packs: " .. #tCompanions .. ": " .. table.concat(tCompanions, " "))
check(#tCompanions >= 1, "the release has companion packs")

G.reset()
local tStart = { "BEAST" }
for _, s in ipairs(tCompanions) do
	tStart[#tStart + 1] = s
end
tStart[#tStart + 1] = "Content0"
G.start(tStart)
Core = require("BEAST.Core")
local tRefused = refused(tCompanions)
check(#tRefused == 0, "BEAST " .. Core.VERSION .. " accepts its companion packs; a new BEAST major must also edit this pack's needsBEAST: "
	.. table.concat(tRefused, "; "))
for _, s in ipairs(tCompanions) do
	local tRec = Core.Mod(s)
	check(tRec ~= nil and tRec.sStatus == "ready", s .. " is ready (" .. tostring(tRec and tRec.sStatus) .. ")")
end

-- the check can go red: a pack written for 0.x is refused, by name
G.reset()
G.addPack("Planted", G.modPack(function(fnAdd)
	fnAdd({ name = "Planted", version = "0.1.0", needsBEAST = "0.9" })
end))
G.start({ "BEAST", "Planted", "Content0" })
Core = require("BEAST.Core")
tRefused = refused({ "Planted" })
check(tRefused[1] ~= nil and string.find(tRefused[1], "Planted: written for BEAST 0.x", 1, true) ~= nil,
	"a planted 0.x pack is refused by name (" .. tostring(tRefused[1]) .. ")")

-- The mods dofile the stand-ins from their own root, so VERSION is read from the stand-ins' path,
-- never the cwd. Loaded as if from a root that doesn't exist, the read must fail there.
local fStandins = io.open("tests/standins.lua", "rb")
local sStandins = fStandins:read("a")
fStandins:close()
local bLoaded, sLoadErr = pcall(assert(load(sStandins, "@nowhere/tests/standins.lua")))
check(not bLoaded and string.find(tostring(sLoadErr), "nowhere/packs/BEAST/Main/beast.core.lua", 1, true) ~= nil,
	"the stand-ins read VERSION from their own root (" .. tostring(sLoadErr) .. ")")

G.done("test_versions")
