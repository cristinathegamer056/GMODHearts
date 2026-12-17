-- FIXTURE: tests/fixtures/magic_ref.lua + three casting forms. Every number here is MADE UP (round ones, not KH2's).
local ref = require("fixtures.magic_ref")
local SP = { "m056", "m057", "m058", "m059", "m060", "m061", "m062", "m063", "m064", "m065", "m067", "m068", "m070", "m071", "m072", "m073" }

local function magi(first, n, step, turn)
	local t = {}
	for i = 0, n - 1 do
		local r = {}
		for k = 1, 31 do r[k] = 0 end
		r[1], r[2], r[3] = 100, 50, 20 -- Fire radius, height, time
		r[4], r[5], r[6], r[7], r[8] = i % 2 == 1 and turn or 0, 20, 10, 40, 60 -- Blizzard turn, time, speed, radius, hitback
		r[9], r[10], r[11], r[12], r[13], r[14] = 100, 80, 300, 20, 6, 10 -- Thunder
		r[15], r[16], r[17], r[18], r[19], r[20] = 200, 100, 10, 30, 8, 150 -- Cure range; Magnet
		for k, v in ipairs({ 90, 10, 5, 100, 70, 0, 130, 80, 0, 160, 90 }) do r[20 + k] = v end -- Reflect
		t[first + i] = r
	end
	return t
end
local function form(first, cast, len, extra)
	local m = {}
	for _, n in ipairs(SP) do m[n] = { len = len, cast = cast } end
	for n, v in pairs(extra or {}) do
		for k, x in pairs(v) do m[n][k] = x end
	end
	return { magi = magi(first, 6, 1, 0.1), motions = m }
end

local F = {}
for k, v in pairs(ref) do F[k] = v end
F.spells = {}
for k, v in pairs(ref.spells) do F.spells[k] = v end
F.spells.magnet = { kind = 4, cost = 30, ground = 68, air = 70, voice = 24 }
F.spells.reflect = { kind = 5, cost = 10, ground = 71, finish = 72, air = 73, voice = 7, voice_fin = 25 }
F.atkp = {}
for k, v in pairs(ref.atkp) do F.atkp[k] = v end
for _, id in ipairs({ 248, 249, 250, 251, 502, 658, 708, 976 }) do
	local l = {}
	for _, r in ipairs(ref.atkp[id] or {}) do l[#l + 1] = r end
	for g = 10, 35 do l[#l + 1] = { sub = g * 256, sw = 0, stat = 1, power = id == 976 and g == 20 and 0 or 100 + g, react = 4, interval = id == 976 and 12 or 0, ks1 = 0, ks2 = 0 } end
	F.atkp[id] = l
end
F.forms = {
	[2] = form(10, 6, 60, { m059 = { recast = { 20, 60, 59 }, tip = { [6] = { 5, 90, 100 } } }, m060 = { tip = { [6] = { 5, 90, 100 } } } }),
	[4] = form(20, 8, 50, { m059 = { tip = { [8] = { -5, 50, 110 } } }, m068 = { tip = { [8] = { 4, 200, 20 } } } }),
	[5] = form(30, 4, 70, { m059 = { tip = { [4] = { -70, 120, 90 } }, tipl = { [4] = { 70, 121, 91 } } },
		m060 = { cast = 10, casts = { 10, 20, 30, 40, 50 }, tip = { [10] = { 1, 1, 1 }, [20] = { 2, 2, 2 }, [30] = { 3, 3, 3 }, [40] = { 4, 4, 4 }, [50] = { 5, 5, 5 } },
			tipl = { [10] = { -1, 1, 1 }, [20] = { -2, 2, 2 }, [30] = { -3, 3, 3 }, [40] = { -4, 4, 4 }, [50] = { -5, 5, 5 } } } }),
}
return F
