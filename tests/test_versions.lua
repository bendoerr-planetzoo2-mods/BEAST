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
local sSample = 'a needsBEAST = "1.1", b needsBEAST="1.0"'
local sMapped, nMapped = G.labSource("lab/X/Main/x.lua", sSample)
check(sMapped == 'a needsBEAST = "' .. G.NEEDS .. '", b needsBEAST = "' .. G.NEEDS .. '"' and nMapped == 2,
	"a lab file's needsBEAST literals become G.NEEDS (" .. tostring(sMapped) .. ", " .. tostring(nMapped) .. ")")
sMapped, nMapped = G.labSource("tests/x.lua", sSample)
check(sMapped == sSample and nMapped == 0, "a file outside lab/ is loaded as it is")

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
		nFiles, nAll = nFiles + 1, nAll + n
	end
end
print("lab: " .. nFiles .. " files, " .. nAll .. " literals mapped")

G.done("test_versions")
