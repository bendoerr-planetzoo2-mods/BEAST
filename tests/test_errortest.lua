-----------------------------------------------------------------------
--  Offline test of ErrorTest (lab/p4/ErrorTest; Trade Center Master
--  release 1 plan B1) with BEAST's server errors: a captured error
--  message replayed reaches both of its listeners, each logging the
--  error's name and request type.
--  Run from the repo root:  lua.exe tests\test_errortest.lua
-----------------------------------------------------------------------
local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/p4/ErrorTest/Main/"
local check = G.check

local function lines(sPlain)
	local n = 0
	for _, e in ipairs((require("BEAST.Log").ReadAll())) do
		if e.sSource == "ErrorTest" and string.find(e.sText, sPlain, 1, true) then
			n = n + 1
		end
	end
	return n
end

G.reset()
ErrorTestState = nil
G.start({ "BEAST", "ErrorTest" })
check(#require("BEAST.Errors").State().tListeners == 2, "ErrorTest's two listeners are added")

-- a refusal as the game sends it: one message list, one error
G.serverError({ { nError = G.tFranchise.DatabaseError_NotEnoughCC, nRequestType = 5 } })
check(lines("first listener heard NotEnoughCC, request 5 (1 so far)") == 1, "the first listener logs it")
check(lines("second listener heard NotEnoughCC, request 5 (1 so far)") == 1, "the second listener logs it")

G.serverError({ { nError = 77, nRequestType = 2 } })
check(lines("first listener heard code 77, request 2 (2 so far)") == 1 and lines("second listener heard code 77, request 2 (2 so far)") == 1,
	"an unknown code: both log the code")

G.done("errortest")
