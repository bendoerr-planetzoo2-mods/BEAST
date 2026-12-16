-- Test ErrorTest: both its listeners log a server error.
--
-- Usage: lua5.3 tests/test_errortest.lua

local G = dofile("tests/standins.lua")
G.DIRS[#G.DIRS + 1] = "lab/ErrorTest/Main/"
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
check(#require("BEAST.Errors").State().tListeners == 2, "ErrorTest adds two listeners")

G.serverError({ { nError = G.tFranchise.DatabaseError_NotEnoughCC, nRequestType = 5 } })
check(lines("first listener heard NotEnoughCC, request 5 (1 so far)") == 1, "the first listener logs the error")
check(lines("second listener heard NotEnoughCC, request 5 (1 so far)") == 1, "the second listener logs the error")

G.serverError({ { nError = 77, nRequestType = 2 } })
check(lines("first listener heard code 77, request 2 (2 so far)") == 1 and lines("second listener heard code 77, request 2 (2 so far)") == 1,
	"both log a code that has no name")

G.done("errortest")
