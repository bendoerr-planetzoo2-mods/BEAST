-----------------------------------------------------------------------
--  Offline test of BEAST.Errors (phase 4 plan 5d E7; Trade Center Master
--  release 1 plan B1): one receiver a run for the franchise server's
--  errors; each error that isn't Ok to every mod's listener, in order,
--  with its name; a listener off after 3 errors, the others kept; none
--  while BEAST's mods are off; a banner line on the open pages, not kept
--  among BEAST's notices.
--  The error codes are stand-ins (G.tFranchise); in the game the names
--  come from the franchise API's own values.
--  Run from the repo root:  lua.exe tests\test_errors.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
local check = G.check

local HUB = "coui://UIGameface/Frontend.html"

local tHeard = {}
local tHandles = {}

-- a mod that listens with fn(nError, sName, nRequestType); bDot: handle.Add... instead of handle:Add...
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

-----------------------------------------------------------------------
-- 1. One receiver, every listener, in order, with the name
-----------------------------------------------------------------------
local Errors = game()
check(#G.tReceivers == 1 and G.tReceivers[1].nType == api.messaging.MsgType_DatabaseErrorMessage, "one receiver, for database error messages")
check(Errors.State().bInstalled == true, "installed")
check(#Errors.State().tListeners == 3, "three listeners: a colon call and a dot call both work")
local oHub = page("UI.Controllers.FrontEndUI", HUB)

G.serverError({ { nError = 8, nRequestType = 3 } })
check(heard() == "ModA:8:NotEnoughCC:3,ModB:8:NotEnoughCC:3,ModC:8:NotEnoughCC:3", "each listener hears it, in order, with its name")
local tFlash = sent(oHub, "BEAST_Notice")
check(#tFlash == 1 and tFlash[1].mod == "BEAST" and tFlash[1].text == "Server error: NotEnoughCC", "a banner line on the hub page")
check(#require("BEAST.Swap").ListFor("hub", "ask").notices == 0, "not kept among BEAST's notices (no cap used, no later page told)")
check(count("server error: NotEnoughCC (request 3)") == 1, "logged")

-----------------------------------------------------------------------
-- 2. Ok is not an error; an unknown code has no name; several in one message
-----------------------------------------------------------------------
G.serverError({ { nError = 0, nRequestType = 3 } })
check(heard() == "" and #sent(oHub, "BEAST_Notice") == 1, "Ok: no listener, no banner")
G.serverError({ { nError = 99, nRequestType = 1 }, { nError = 6, nRequestType = 2 } })
check(heard() == "ModA:99:nil:1,ModB:99:nil:1,ModC:99:nil:1,ModA:6:NotAllowed:2,ModB:6:NotAllowed:2,ModC:6:NotAllowed:2",
	"an unknown code: no name; both errors of one message, in order")
tFlash = sent(oHub, "BEAST_Notice")
check(tFlash[#tFlash - 1].text == "Server error: code 99" and tFlash[#tFlash].text == "Server error: NotAllowed", "the banner names the code when it has no name")
G.serverError("not a list")
G.serverError({ "not a message" })
check(heard() == "", "anything that isn't a message list is ignored")

-----------------------------------------------------------------------
-- 3. A failing listener: off after 3 errors, the others kept
-----------------------------------------------------------------------
check(nFails == 3, "ModC's listener has thrown 3 times")
local tC = Errors.State().tListeners[3]
check(tC.sMod == "ModC" and tC.bOff == true and tC.nErrors == 3, "ModC's listener is off for the run")
check(count("server-error listener switched off for this run: 3 errors") == 1, "logged once")
check(count("server-error listener failed: ") == 1, "its first failure logged")
G.serverError({ { nError = 7, nRequestType = 4 } })
check(heard() == "ModA:7:NotAuthorised:4,ModB:7:NotAuthorised:4", "ModC's listener isn't called again; the others are")
check(nFails == 3, "ModC's listener has still thrown only 3 times")

-----------------------------------------------------------------------
-- 4. BEAST's mods off: no listener runs; the banner and the log still do
-----------------------------------------------------------------------
Errors = game()
oHub = page("UI.Controllers.FrontEndUI", HUB)
require("BEAST.FailSafe").Stage("e", "a test")
G.serverError({ { nError = 8, nRequestType = 3 } })
check(heard() == "", "mods off: no listener")
check(#sent(oHub, "BEAST_Notice") >= 1 and count("server error: NotEnoughCC") == 1, "still logged and shown")
check(Errors.State().nHeard == 1 and Errors.State().nPassed == 0, "heard, not passed")

-----------------------------------------------------------------------
-- 5. Once a run; no messaging; no franchise API; a listener that isn't a function
-----------------------------------------------------------------------
Errors = game()
check(Errors.Install() == true and #G.tReceivers == 1, "installing again registers nothing more")
check(tHandles.ModA:AddServerErrorListener("not a function") == false, "a value that isn't a function is refused")
check(count("AddServerErrorListener needs a function, not a string") == 1, "and logged")

Errors = game(function() G.bNoMessaging = true end)
check(Errors.State().bInstalled == false and #G.tReceivers == 0, "no messaging: not installed")
check(count("server errors won't reach mods: ") == 1, "logged")
check(#Errors.State().tListeners == 3, "listeners can still be added")

Errors = game()
local tSaved = G.tFranchise
G.tFranchise = nil
G.serverError({ { nError = 8, nRequestType = 3 } })
G.tFranchise = tSaved
check(heard() == "ModA:8:nil:3,ModB:8:nil:3,ModC:8:nil:3", "no franchise API: the code, without a name")
G.tFranchise = nil
G.serverError({ { nError = 0, nRequestType = 3 } })
G.tFranchise = tSaved
check(heard() == "ModA:0:nil:3,ModB:0:nil:3,ModC:0:nil:3", "no franchise API: even Ok's code has no name and is passed on, as PZ2QoL did")

-----------------------------------------------------------------------
-- 6. A dropped mod hears nothing; one function is one listener; removing it
-----------------------------------------------------------------------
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
check(heard() == "ModA:8:NotEnoughCC:3", "a mod BEAST dropped hears nothing; the others do")
check(tLate.handle:AddServerErrorListener(function() end) == false, "and it can't add another")
check(count("AddServerErrorListener refused: BEAST dropped this mod") == 1, "logged")

local n = 0
local fnOnce = function() n = n + 1 end
local fnStop = tHandles.ModA:AddServerErrorListener(fnOnce)
local fnStop2 = tHandles.ModA.AddServerErrorListener(fnOnce)
check(type(fnStop) == "function" and type(fnStop2) == "function", "adding returns the function that removes it")
local nListeners = #Errors.State().tListeners
G.serverError({ { nError = 6, nRequestType = 1 } })
check(n == 1, "the same function added twice is one listener")
fnStop()
G.serverError({ { nError = 6, nRequestType = 1 } })
check(n == 1, "removed, it hears no more")
check(#Errors.State().tListeners == nListeners and Errors.State().tListeners[nListeners].bRemoved == true, "shown as removed")
check(heard() == "ModA:6:NotAllowed:1,ModA:6:NotAllowed:1", "the other listener still hears both")
tHandles.ModA:AddServerErrorListener(function() end)
check(#Errors.State().tListeners == nListeners, "the next add clears the removed one out: the list doesn't grow")

G.done("errors")
