-- Tiny offline test helper. Plain LuaJIT, no GMod globals.
--   check.eq(a, b, msg)           a == b
--   check.near(a, b, eps, msg)    |a - b| <= eps
--   check.run(name, fn)           runs fn under pcall, prints "PASS name" or "FAIL name: reason"
-- tests/lib/run_one.lua loads one test file and exits non-zero if anything failed.
local check = { passed = 0, failed = 0 }

-- the source tag of an exe number. The public tree has no exe addresses (its maker takes them out): there the bare tag counts;
-- our notes is only in the private repo
local resume = io.open("docs/RESUME.md")
check.EXE = resume and "^EXE re:0x%x+" or "^EXE"
if resume then resume:close() end

local function fail(msg, detail)
	error((msg and (msg .. ": ") or "") .. detail, 3)
end

function check.eq(a, b, msg)
	if a ~= b then
		fail(msg, "expected " .. tostring(b) .. ", got " .. tostring(a))
	end
end

function check.near(a, b, eps, msg)
	if type(a) ~= "number" or type(b) ~= "number" or not (math.abs(a - b) <= eps) then
		fail(msg, "expected " .. tostring(b) .. " +/- " .. tostring(eps) .. ", got " .. tostring(a))
	end
end

function check.run(name, fn)
	local ok, err = pcall(fn)
	if ok then
		check.passed = check.passed + 1
		print("PASS " .. name)
	else
		check.failed = check.failed + 1
		print("FAIL " .. name .. ": " .. tostring(err))
	end
end

return check
