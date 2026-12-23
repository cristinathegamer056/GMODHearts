-- core/arenadata.lua against tests/fixtures/arena_ref.lua: the gen/arena.lua of a made-up room (builder/tests/test_arena.py --regen), no KH2 data.
-- KH2SORA_ARENA_GEN=<a real gen/arena.lua> runs the same checks on a local, git-ignored build.
local check = require("lib.check")
local A = require("kh2sora.core.arenadata")
local function truthy(v, m) check.eq(not not v, true, m) end
local function ref() return dofile("tests/fixtures/arena_ref.lua") end

local function whole(t)
	local e, why = A.entry(t, "roxas")
	check.eq(why, nil)
	check.eq(e.glass, "kh2sora/arena/kh2_roxas_glass")
	check.eq(e.glow.strength, 0.55)
	truthy(e.glow.r > e.r)
	truthy(e.clouds[1].solid and not e.clouds[1].add, "the closed dome first")
	truthy(#e.wall > 0, "the wall below")
	for _, l in ipairs(e.wall) do
		check.eq(#l.tris, l.n * 21); truthy(l.solid and l.u == 0 and l.v == 0)
		for k = 2, #l.tris, 7 do truthy(l.tris[k] <= 0, "nothing of it above the floor") end
	end
	for i, l in ipairs(e.clouds) do
		check.eq(#l.tris, l.n * 21)
		if i > 1 then check.eq(l.solid, false) end
		for k = 1, #l.tris, 7 do truthy(l.tris[k + 5] >= 0 and l.tris[k + 5] <= 255 and l.tris[k + 6] >= 0 and l.tris[k + 6] <= 255) end
	end
	return e
end

check.run("the builder's table reads whole", function()
	local e = whole(ref())
	check.eq(#e.clouds, 3); check.eq(e.clouds[1].n, 2); check.eq(e.clouds[3].add, true); check.eq(e.source, "ps2")
end)

check.run("no build, another version, another boss: nil and one plain line", function()
	for _, c in ipairs({ { nil, "roxas" }, { { v = 2 }, "roxas" }, { ref(), "axel" }, { { v = 1, roxas = { glass = 5, r = 1 } }, "roxas" }, { { v = 1, roxas = { glass = "x", r = 0 } }, "roxas" } }) do
		local e, why = A.entry(c[1], c[2])
		check.eq(e, nil); truthy(type(why) == "string" and why:find("stays on the map", 1, true) and not why:find("\n"))
	end
end)

check.run("a broken sky or glow costs only itself", function()
	local t = ref(); t.roxas.clouds[2].tris[8] = nil; t.roxas.clouds[2].tris = { 1, 2, 3 }
	check.eq(#A.entry(t, "roxas").clouds, 0)
	t = ref(); t.roxas.glow.r = 5
	local e = A.entry(t, "roxas"); check.eq(e.glow, nil); check.eq(#e.clouds, 3); check.eq(#e.wall, 1)
	t = ref(); t.roxas.wall = nil; e = A.entry(t, "roxas"); check.eq(#e.wall, 0, "a build from before the wall"); check.eq(#e.clouds, 3)
	t = ref(); t.roxas.wall[1].tris = { 1 }; e = A.entry(t, "roxas"); check.eq(#e.wall, 0); check.eq(#e.clouds, 3)
end)

check.run("a layer with a value that is no plain number costs only itself, the floor stands", function()
	for _, bad in ipairs({ "5", 0 / 0, math.huge, -math.huge, 1e9, false }) do
		local t = ref(); t.roxas.clouds[2].tris[9] = bad
		local e = A.entry(t, "roxas"); check.eq(#e.clouds, 0, tostring(bad)); check.eq(#e.wall, 1)
		t = ref(); t.roxas.wall[1].tris[#t.roxas.wall[1].tris] = bad
		e = A.entry(t, "roxas"); check.eq(#e.wall, 0, tostring(bad)); check.eq(#e.clouds, 3)
	end
	for _, k in ipairs({ 6, 7 }) do for _, bad in ipairs({ -1, 256 }) do -- light, alpha
		local t = ref(); t.roxas.clouds[1].tris[k] = bad; check.eq(#A.entry(t, "roxas").clouds, 0)
	end end
	local t = ref(); t.roxas.r = 0 / 0; local e = A.entry(t, "roxas"); check.eq(e, nil, "the floor itself: the normal map")
end)

check.run("places: Roxas' side is down the picture, the rim lies past the ring, the picture's left is GMod's left (not mirrored)", function()
	local e = { r = 1250 }
	local u, v = A.uv(e, 0, 170); check.eq(u, 0.5); truthy(v > 0.5)
	u, v = A.uv(e, -1250, -1250); check.eq(u, 0); check.eq(v, 0)
	check.near(A.scale(e, 500) * 1250, 510, 1e-9)
	local x, y, z = A.gmod(1, 0, 0); check.eq(x, 0); check.eq(y, 1, "x = left = GMod's +y"); check.eq(z, 0)
	x, y, z = A.gmod(1, 2, 3); check.eq(x, 3); check.eq(y, 1); check.eq(z, 2)
	-- the fight's own x is RIGHT (core/ring.lua): the same place told both ways must meet
	local Ring = require("kh2sora.core.ring")
	local gx, gy, gz = Ring.to_gmod({ x = 0, y = 0, z = 0, r = 500 }, -254, -508, 762)
	x, y, z = A.gmod(254, 508, 762)
	check.near(x / 2.54, gx, 1e-6); check.near(y / 2.54, gy, 1e-6); check.near(z / 2.54, gz, 1e-6)
	-- and seen from above, looking from Sora to Roxas (+x), what is right in the picture (u > 0.5: the Keyblade) is left of the fighter
	u = A.uv(e, 500, 0); check.eq(u > 0.5 and select(2, A.gmod(500, 0, 0)) > 0, true)
end)

check.run("the clouds go round", function()
	local du, dv = A.shift({ u = 0.001, v = 0 }, 1500); check.near(du, 0.5, 1e-9); check.eq(dv, 0)
end)

local real = os.getenv("KH2SORA_ARENA_GEN")
if real and real ~= "" then
	check.run("a real build's table", function()
		local e = whole(dofile(real)); check.near(e.r, 1250, 1); check.eq(#e.clouds, 6)
	end)
end
