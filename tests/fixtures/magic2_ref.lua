-- FIXTURE for the magic 2 tests: tests/fixtures/magic_ref.lua + Magnet and Reflect. The numbers are the ones of the plan's tables
-- (our notes, "KH2 data used"); what no test reads is left out. Private, as magic_ref.lua.
local ref = require("fixtures.magic_ref")

local function copy(t)
	local o = {}
	for k, v in pairs(t) do o[k] = v end
	return o
end
local out = copy(ref)
for _, k in ipairs({ "spells", "atkp", "motions", "combat", "magi" }) do out[k] = copy(ref[k]) end

out.spells.magnet = { kind = 4, cost = 30, ground = 68, air = 70, voice = 24 }
out.spells.reflect = { kind = 5, cost = 10, ground = 71, finish = 72, air = 73, voice = 7, voice_fin = 25 }

-- m[16] .. m[31], by level
local LV = {
	{ 180, 16, 135, 16, 250, 110, 28, 6, 240, 150, 0, 300, 180, 0, 380, 220 },
	{ 270, 24, 150, 16, 500, 160, 28, 6, 320, 150, 0, 360, 180, 0, 400, 220 },
	{ 360, 32, 165, 16, 800, 210, 28, 6, 380, 150, 0, 410, 180, 0, 440, 220 },
}
for i = 0, 5 do
	local m = copy(ref.magi[i])
	for k, v in ipairs(LV[math.floor(i / 2) + 1]) do m[15 + k] = v end
	out.magi[i] = m
end

local function row(sub, power, interval, react, ks1, ks2)
	return { sub = sub, sw = 0, stat = 1, element = 5, power = power, react = react or 4, interval = interval or 0, ks1 = ks1 or 0, ks2 = ks2 or 0 }
end
out.atkp[658] = { row(0, 100, 0, 5, 40, 120), row(512, 100, 0, 5, 70, 170), row(1024, 100, 0, 5, 100, 220) }
for k, id in ipairs({ 574, 576, 578 }) do
	out.atkp[id] = {}
	for lv = 0, 2 do
		for n = 0, 1 do table.insert(out.atkp[id], row(lv * 512 + n, 50, 10 - 2 * lv, k == 1 and 3 or 4)) end
	end
end
for k, id in ipairs({ 667, 668, 669 }) do
	out.atkp[id] = { row(0, 550, 0, k == 3 and 7 or 6), row(512, 550, 0, k == 3 and 7 or 6), row(1024, 550, 0, k == 3 and 7 or 6) }
end

out.motions.m068 = { len = 94, cast = 34 }
out.motions.m070 = { len = 72, cast = 30 }
out.motions.m071 = { len = 80, cast = 0, recast = { 34, 46, 71 } }
out.motions.m072 = { len = 100, cast = 0 }
out.motions.m073 = { len = 84, cast = 0 }
out.combat.m068 = { frames = 94, fin = { 42, 78 }, turn = { { 0, 12, 15 } } }
out.combat.m070 = { frames = 72, nograv = { 16, 58 }, turn = { { 0, 12, 15 } }, cmdlock = 26 }
out.combat.m071 = { frames = 80, cmdlock = 8 }
out.combat.m072 = { frames = 100, fin = { 54, 84 } }
out.combat.m073 = { frames = 84, nograv = { 16, 74 }, cmdlock = 20 }
return out
