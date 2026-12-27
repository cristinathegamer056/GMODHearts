-- The spawn limiter (core/mobcap.lua)
local check = require("lib.check")
local Cap = require("kh2sora.core.mobcap")

check.run("50 has room for six of cost 8, not seven", function()
	local c = {}
	while Cap.may(c, 8, 50) do c[#c + 1] = 8 end
	check.eq(#c, 6); check.eq(Cap.used(c), 48)
	check.eq(Cap.may(c, 2, 50), true, "up to the limit itself"); check.eq(Cap.may(c, 3, 50), false)
	check.eq(Cap.used({}), 0)
end)

check.run("never more than HEADS, whatever the limit", function()
	local c = {}
	while Cap.may(c, 1, 1e9) do c[#c + 1] = 1 end
	check.eq(#c, Cap.HEADS)
end)
