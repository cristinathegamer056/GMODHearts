-- core/limitdim.lua: Trinity's light (T2). The four Limits' and the Drive's stand in test_cl_limit.lua.
local check = require("lib.check")
local Dim = require("kh2sora.core.limitdim")

check.run("dim_trinity", function()
	check.eq(Dim.TRINITY, 6); check.eq(Dim.DRIVE, 5, "the Drive keeps its own")
	local d = Dim.new()
	for _ = 1, 15 do Dim.step(d, Dim.TRINITY, 1) end
	local r, g, b = Dim.colour(d); check.eq(r, 128, "red stays"); check.near(g, 112, 1e-6, "half way at 15"); check.near(b, 112, 1e-6)
	for _ = 1, 15 do Dim.step(d, Dim.TRINITY, 1) end
	r, g, b = Dim.colour(d); check.eq(r, 128); check.near(g, 96, 1e-6, "there in 30"); check.near(b, 96, 1e-6)
	for _ = 1, 29 do Dim.step(d, nil, 1) end; check.eq(Dim.colour(d) ~= nil, true)
	Dim.step(d, nil, 1); check.eq(Dim.colour(d), nil, "back in 30")
end)
