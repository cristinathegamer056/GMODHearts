local check = require("lib.check")
local Units = require("kh2sora.core.units")

check.run("khcm_to_u(254) == 100", function()
	check.eq(Units.khcm_to_u(254), 100)
end)

check.run("u_to_khcm(100) == 254", function()
	check.eq(Units.u_to_khcm(100), 254)
end)

check.run("round trip", function()
	for _, x in ipairs({ 0, 1, -37.5, 180, 1234.567 }) do
		check.near(Units.u_to_khcm(Units.khcm_to_u(x)), x, 1e-9)
	end
end)

check.run("zero and sign", function()
	check.eq(Units.khcm_to_u(0), 0)
	check.eq(Units.khcm_to_u(-254), -100)
end)

check.run("scale constant is exposed", function()
	check.near(Units.KHCM_PER_UNIT, 2.54, 1e-12)
end)
