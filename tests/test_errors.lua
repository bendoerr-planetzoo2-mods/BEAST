-- Test BEAST.Errors: server errors reach mods' listeners and the pages' banner.
--
-- Usage: lua5.3 tests/test_errors.lua

local G = dofile("tests/standins.lua")
local check = G.check

local HUB = "coui://UIGameface/Frontend.html"

local tHeard = {}
local tHandles = {}

-- bDot: call handle.AddServerErrorListener with . instead of :
local function listener(sName, bDot, fnBody)
	return G.modPack(function(fnAdd)
		local h = fnAdd({ name = sName, version = "0.1.0", needsBEAST = "0.1" })
		tHandles[sName] = h
		local fn = function(nError, sError, nRequest)
			tHeard[#tHeard + 1] = sName .. ":" .. tostring(nError) .. ":" .. tostring(sError) .. ":" .. tostring(nRequest)
			if fnBody then
				fnBody()
			end
		end
		if bDot then
			h.AddServerErrorListener(fn)
		else
			h:AddServerErrorListener(fn)
		end
	end)
end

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

local function sent(o, sName)
	local t = {}
	for _, e in ipairs(o.tSent) do
		if e[1] == sName then
			t[#t + 1] = e[2]
		end
	end
	return t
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

local function heard()
	local s = table.concat(tHeard, ",")
	tHeard = {}
	return s
end

local nFails = 0
local function game(fnBefore)
	G.reset()
	tHeard, tHandles, nFails = {}, {}, 0
	if fnBefore then
		fnBefore()
	end
	G.addPack("ModA", listener("ModA", false))
	G.addPack("ModB", listener("ModB", true))
	G.addPack("ModC", listener("ModC", false, function()
		nFails = nFails + 1
		error("bad listener " .. nFails)
	end))
	G.start({ "BEAST", "ModA", "ModB", "ModC" })
	return require("BEAST.Errors")
end

-- Every mod's listener hears a server error, with its name
local Errors = game()
check(#G.tReceivers == 1 and G.tReceivers[1].nType == api.messaging.MsgType_DatabaseErrorMessage, "BEAST registers one receiver for database errors")
check(Errors.State().bInstalled == true, "BEAST.Errors is installed")
check(#Errors.State().tListeners == 3, "three listeners are added, with : or .")
local oHub = page("UI.Controllers.FrontEndUI", HUB)

G.serverError({ { nError = 8, nRequestType = 3 } })
check(heard() == "ModA:8:NotEnoughCC:3,ModB:8:NotEnoughCC:3,ModC:8:NotEnoughCC:3", "each listener hears the error, in order, with its name")
local tFlash = sent(oHub, "BEAST_Notice")
check(#tFlash == 1 and tFlash[1].mod == "BEAST" and tFlash[1].text == "Server error: NotEnoughCC", "the hub page shows a banner")
check(#require("BEAST.Swap").ListFor("hub", "ask").notices == 0, "the error isn't kept as a notice, so pages opened later don't show it")
check(count("server error: NotEnoughCC (request 3)") == 1, "the error is logged")

-- Ok isn't an error, and one message can hold several errors
G.serverError({ { nError = 0, nRequestType = 3 } })
check(heard() == "" and #sent(oHub, "BEAST_Notice") == 1, "Ok reaches no listener and shows no banner")
G.serverError({ { nError = 99, nRequestType = 1 }, { nError = 6, nRequestType = 2 } })
check(heard() == "ModA:99:nil:1,ModB:99:nil:1,ModC:99:nil:1,ModA:6:NotAllowed:2,ModB:6:NotAllowed:2,ModC:6:NotAllowed:2",
	"an unknown code has no name, and both errors arrive in order")
tFlash = sent(oHub, "BEAST_Notice")
check(tFlash[#tFlash - 1].text == "Server error: code 99" and tFlash[#tFlash].text == "Server error: NotAllowed", "the banner shows the code when there is no name")
G.serverError("not a list")
G.serverError({ "not a message" })
check(heard() == "", "anything that isn't a list of errors is ignored")

-- A listener that throws is switched off after 3 errors, and the others still run
check(nFails == 3, "ModC's listener has thrown 3 times")
local tC = Errors.State().tListeners[3]
check(tC.sMod == "ModC" and tC.bOff == true and tC.nErrors == 3, "ModC's listener is switched off")
check(count("server-error listener switched off for this run: 3 errors") == 1, "that is logged once")
check(count("server-error listener failed: ") == 1, "its first error is logged")
G.serverError({ { nError = 7, nRequestType = 4 } })
check(heard() == "ModA:7:NotAuthorised:4,ModB:7:NotAuthorised:4", "only the other listeners are called")
check(nFails == 3, "ModC's listener isn't called again")

-- With mods off, no listener runs, but the player still sees the banner
Errors = game()
oHub = page("UI.Controllers.FrontEndUI", HUB)
require("BEAST.FailSafe").Stage("e", "a test")
G.serverError({ { nError = 8, nRequestType = 3 } })
check(heard() == "", "no listener runs while mods are off")
check(#sent(oHub, "BEAST_Notice") >= 1 and count("server error: NotEnoughCC") == 1, "the error is still logged and shown")
check(Errors.State().nHeard == 1 and Errors.State().nPassed == 0, "BEAST counts the error as heard but not passed on")

-- BEAST copes with missing game functions and bad listeners
Errors = game()
check(Errors.Install() == true and #G.tReceivers == 1, "installing again adds no second receiver")
check(tHandles.ModA:AddServerErrorListener("not a function") == false, "a listener that isn't a function is refused")
check(count("AddServerErrorListener needs a function, not a string") == 1, "the refusal is logged")

Errors = game(function() G.bNoMessaging = true end)
check(Errors.State().bInstalled == false and #G.tReceivers == 0, "without the game's messaging, nothing is installed")
check(count("server errors won't reach mods: ") == 1, "that is logged")
check(#Errors.State().tListeners == 3, "mods can still add listeners")

Errors = game()
local tSaved = G.tFranchise
G.tFranchise = nil
G.serverError({ { nError = 8, nRequestType = 3 } })
G.tFranchise = tSaved
check(heard() == "ModA:8:nil:3,ModB:8:nil:3,ModC:8:nil:3", "without the franchise API, the code comes without a name")
G.tFranchise = nil
G.serverError({ { nError = 0, nRequestType = 3 } })
G.tFranchise = tSaved
check(heard() == "ModA:0:nil:3,ModB:0:nil:3,ModC:0:nil:3", "without the franchise API, even Ok's code is passed on, without a name")

-- A dropped mod hears nothing, and a removed listener stops
local tLate = {}
G.reset()
tHeard, tHandles, nFails = {}, {}, 0
G.addPack("ModA", listener("ModA", false))
G.addPack("Late", G.modPack(function(fnAdd)
	local h = fnAdd({ name = "Late", version = "0.1.0", needsBEAST = "0.1" })
	tLate.handle = h
	h:AddServerErrorListener(function() tHeard[#tHeard + 1] = "Late" end)
	error("this pack's AddBEASTMod throws after registering")
end))
G.start({ "BEAST", "ModA", "Late" })
Errors = require("BEAST.Errors")
G.serverError({ { nError = 8, nRequestType = 3 } })
check(heard() == "ModA:8:NotEnoughCC:3", "a dropped mod hears nothing, and the others still do")
check(tLate.handle:AddServerErrorListener(function() end) == false, "a dropped mod can't add a listener")
check(count("AddServerErrorListener refused: BEAST dropped this mod") == 1, "that is logged")

local n = 0
local fnOnce = function() n = n + 1 end
local fnStop = tHandles.ModA:AddServerErrorListener(fnOnce)
local fnStop2 = tHandles.ModA.AddServerErrorListener(fnOnce)
check(type(fnStop) == "function" and type(fnStop2) == "function", "adding a listener returns a function that removes it")
local nListeners = #Errors.State().tListeners
G.serverError({ { nError = 6, nRequestType = 1 } })
check(n == 1, "a function added twice is called once")
fnStop()
G.serverError({ { nError = 6, nRequestType = 1 } })
check(n == 1, "a removed listener hears nothing more")
check(#Errors.State().tListeners == nListeners and Errors.State().tListeners[nListeners].bRemoved == true, "the listener shows as removed")
check(heard() == "ModA:6:NotAllowed:1,ModA:6:NotAllowed:1", "the other listener still hears both errors")
tHandles.ModA:AddServerErrorListener(function() end)
check(#Errors.State().tListeners == nListeners, "adding another clears the removed one, so the list doesn't grow")

G.done("errors")
