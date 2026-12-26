-- core/spelldraw.lua (magic task 9): which recorded elements a client plays for a spell, where and when. Made-up element lists in the
-- real shape; the magi rows are tests/fixtures/magic_ref.lua's.
local check = require("lib.check")
local D = require("kh2sora.core.spelldraw")
local Spells = require("kh2sora.core.spells")
local ref = require("fixtures.magic_ref")
Spells.Magic.set_data(ref)

local IDX = { magic = {} }
for kind, n in pairs({ fire = 7, blizzard = 7, thunder = 4, cure = 4 }) do
	IDX.magic[kind] = {}
	for lv = 1, 3 do
		local e = {}
		for i = 1, n do e[i] = kind .. "_" .. lv .. "." .. i end
		IDX.magic[kind][lv] = { elements = e, glow = {} }
	end
end
IDX.magic.fire[1].glow = { [56] = "fire_1.0~22", [57] = "fire_1.0~28" }
IDX.magic.blizzard[2].glow = { [59] = "blizzard_2.0~16", [61] = "blizzard_2.0~36" }

local function row(kind, lv) return Spells.Magic.row(kind, lv, false) end
local function plan(kind, lv, air, motion)
	local t = {}
	for _, p in ipairs(D.plan(kind, lv, air, row(kind, lv), IDX, motion)) do
		t[#t + 1] = string.format("%s@%s%+d%s%s", p.elem, p.at, p.t0, p.follow and "f" or "", (p.up or 0) ~= 0 and string.format("^%.2f", p.up) or "")
	end
	return table.concat(t, " ")
end

check.run("spelldraw_plan", function()
	check.eq(plan("fire", 1, false, "m056"), "fire_1.0~22@tip-22f fire_1.1@tip+0f fire_1.2@feet+0f")
	check.eq(plan("fire", 1, true, "m057"), "fire_1.0~28@tip-28f fire_1.1@tip+0f fire_1.5@feet+0f", "air")
	check.eq(plan("fire", 1, false, nil), "fire_1.0~22@tip-22f fire_1.1@tip+0f fire_1.2@feet+0f", "no motion seen: the ground one")
	check.eq(plan("blizzard", 2, false, "m061"), "blizzard_2.0~36@tip-36f blizzard_2.1@tip+0f blizzard_2.2@shot+0")
	check.eq(plan("thunder", 3, false, "m062"), "thunder_3.1@tip+0f thunder_3.2@point+0^-8.93", "KH2 puts the element itself on the point")
	check.eq(plan("thunder", 3, true, "m062"), "thunder_3.1@tip+0f thunder_3.3@point+0", "over no floor")
	check.eq(plan("cure", 1, false, "m065"), "cure_1.1@tip+0f cure_1.2@feet+0^6.52 cure_1.3@centre+0f", "the ring 85 cm over his feet")
	check.eq(plan("cure", 2, false, "m065"), "cure_2.1@tip+0f cure_2.2@feet+0^6.03 cure_2.3@centre+0f"); check.eq(plan("cure", 3, false, "m065"), "cure_3.1@tip+0f cure_3.2@feet+0^85.00 cure_3.3@centre+0f")
	local r = row("blizzard", 1)
	local p = D.plan("blizzard", 1, false, r, IDX, "m059")
	check.eq(p[#p].fade, r[5] - 12, "the shard fades over its last 12 GFR"); check.eq(p[#p].fade_len, 12)
	check.eq(D.plan("fire", 1, false, row("fire", 1), nil), nil, "no build"); check.eq(D.plan("fire", 1, false, row("fire", 1), { magic = {} }), nil)
	check.eq(D.plan("fire", 1, false, nil, IDX), nil, "no gen/magic.lua")
end)

check.run("spelldraw_names", function()
	check.eq(table.concat(D.names("fire", 1, IDX, "m056"), " "), "fire_1.0~22 fire_1.1 fire_1.2 fire_1.5")
	check.eq(table.concat(D.names("thunder", 2, IDX, "m062"), " "), "thunder_2.1 thunder_2.2 thunder_2.3")
	check.eq(#D.names("fire", 1, nil, "m056"), 0); check.eq(D.glow_sound("cure", 3), "cure_3.0")
	check.eq(D.friend(3), "cure_3.4", "who else a Cure healed")
end)

check.run("spelldraw_shot: where the server's shard is, to the GFR", function()
	local r = row("blizzard", 2)
	local at = { pos = { x = 10, y = 70, z = -5 }, yaw = 0.7 }
	local o = Spells.spawn("blizzard", 2, false, at)
	local wire = Spells.unpack(Spells.pack((function() o.serial = 3 return o end)(), 12.5))
	for g = 0, r[5] - 1 do
		local v = Spells.step(o, 1, {})[1]
		local p = D.shot(wire, r, g)
		check.eq(math.abs(p.x - v.c.x) < 0.1 and math.abs(p.z - v.c.z) < 0.1 and math.abs(p.y - v.c.y) < 0.1, true, "GFR " .. g)
	end
	check.eq(o.done, true); check.eq(D.shot(wire, r, r[5]), nil, "over"); check.eq(D.shot(wire, r, -2).x, wire.pos.x, "the client's clock is behind")
	wire.stop = 5
	check.eq(D.shot(wire, r, 4.9) ~= nil, true); check.eq(D.shot(wire, r, 5), nil, "a wall / a Guard at GFR 5")
end)

check.run("spelldraw_late", function()
	local r = row("thunder", 1)
	local o = { kind = "thunder" }
	check.eq(D.life("thunder", r), r[13] + r[14]); check.eq(D.late(o, r, 10), false); check.eq(D.late(o, r, 600), true, "joined later")
	check.eq(D.late({ kind = "cure" }, row("cure", 1), 30), false); check.eq(D.late({ kind = "cure" }, row("cure", 1), 90), true)
end)

check.run("spelldraw_sounds", function()
	local function s(kind, air)
		local t = {}
		for _, e in ipairs(D.sounds(kind, 1, air)) do t[#t + 1] = e.elem .. (e.point and "!" or "") end
		return table.concat(t, " ")
	end
	check.eq(s("fire", false), "fire_1.1 fire_1.2"); check.eq(s("fire", true), "fire_1.1 fire_1.5")
	check.eq(s("thunder", true), "thunder_1.1 thunder_1.3!"); check.eq(s("cure", false), "cure_1.1 cure_1.2 cure_1.3")
end)

-- magic 2
local two = require("fixtures.magic2_ref")
check.run("spelldraw_magnet_reflect", function()
	Spells.Magic.set_data(two)
	local I2 = { magic = { magnet = { [1] = { elements = { "magnet_1.1", "magnet_1.2", "magnet_1.3", "magnet_1.4" }, glow = { [68] = "magnet_1.0~34" } } },
		reflect = { [1] = { elements = { "reflect_1.0", "reflect_1.1", "reflect_1.2", "reflect_1.3", "reflect_1.4", "reflect_1.5", "reflect_1.6" } } } } }
	local r = row("magnet", 1)
	local t = {}
	for _, p in ipairs(D.plan("magnet", 1, false, r, I2, "m068")) do t[#t + 1] = p.elem .. "@" .. p.at .. p.t0 .. (p.scale and "s" or "") end
	check.eq(table.concat(t, " "), "magnet_1.0~34@tip-34 magnet_1.1@tip0 magnet_1.2@point0 magnet_1.3@point16s magnet_1.4@point167")
	check.eq(D.life("magnet", r), 183)
	for air, e in pairs({ [false] = "reflect_1.0", [true] = "reflect_1.2" }) do
		local p = D.plan("reflect", 1, air, r, I2, "m071")
		check.eq(#p, 1); check.eq(p[1].elem, e); check.eq(p[1].follow, true)
	end
	check.eq(D.flash("reflect", 1, false, I2).elem, "reflect_1.1"); check.eq(D.flash("reflect", 1, true, I2).elem, "reflect_1.3")
	check.eq(D.burst("reflect", 1, 2, r, I2).elem, "reflect_1.5"); check.eq(D.burst("reflect", 1, 2, r, I2).t0, 55)
	check.eq(D.burst("reflect", 1, 2, r, nil), nil, "no build"); check.eq(D.event("reflect", 1, false, 3), "reflect_1.6", "its sound all the same")
	check.eq(#D.names("reflect", 1, I2), 7); check.eq(D.glow_sound("reflect", 1), nil); check.eq(D.life("reflect", r), 89)
	Spells.Magic.set_data(ref)
end)

-- formmagic: the forms' elements (made-up numbers: tests/lib/formmagic_fix.lua)
local F = require("lib.formmagic_fix")
D.Magic = Spells.Magic
local function formed(fn)
	Spells.Magic.set_data(F)
	local ok, err = pcall(fn)
	Spells.Magic.set_data(ref)
	if not ok then error(err, 0) end
end
local IDF = { magic = {} }
for kind, n in pairs({ fire = 12, blizzard = 7, thunder = 4, reflect = 16 }) do
	local e = {}
	for i = 0, n do e[#e + 1] = kind .. "_1." .. i end
	IDF.magic[kind] = { { elements = e, glow = {} } }
end
IDF.magic.fire[1].glow = { [56] = "fire_1.0~22", [57] = "fire_1.0~9" }
local function fplan(kind, form, fin, air, o)
	local at = { pos = { x = 0, y = 0, z = 0 }, pos2 = { x = 1, y = 0, z = 0 }, yaw = 0, form = form }
	for k, v in pairs(o or {}) do at[k] = v end
	local sim = Spells.spawn(kind, 1, fin, at)
	local t = {}
	for _, p in ipairs(D.plan(kind, 1, air, sim.row, IDF, nil, sim)) do
		t[#t + 1] = string.format("%s@%s%+d%s", p.elem:match("%.(.*)"), p.at, p.t0, p.part and "#" .. p.part or "")
	end
	return table.concat(t, " "), sim
end
check.run("spelldraw_forms", function()
	formed(function()
		check.eq(fplan("fire", 2, false), "1@tip+0 2@feet+0"); check.eq(fplan("fire", 2, true), "1@tip+0 2@feet+0 6@feet+0")
		check.eq(fplan("fire", 4, false), "0~9@tip-9 1@tip+0 2@feet+0 6@feet+0", "the tail nearest to his cast frame 8")
		check.eq(fplan("fire", 5, false, true), "1@tip+0 5@feet+0 10@feet+0 8@tip+0 9@tipl+0")
		check.eq(fplan("fire", 5, true), "1@tip+0 2@feet+0 6@feet+0 10@feet+0 11@tip+0 12@tipl+0")
		check.eq(fplan("blizzard", 5, false), "1@tip+0 7@tipl+0 2@shot+0#1 2@shot+0#2")
		check.eq(fplan("blizzard", 5, true, false, { shot = 2 }), "7@tipl+0 2@shot+0#1")
		local s, sim = fplan("blizzard", 4, false)
		check.eq(s:match("#7$"), "#7"); check.eq(#D.sounds("blizzard", 1, false, sim), 2, "one shard sound")
		local pts = { { pos = { x = 0, y = 0, z = 0 }, delay = 0 }, { pos = { x = 5, y = 0, z = 0 }, air = true, delay = 8 } }
		check.eq(fplan("thunder", 2, true, false, { points = pts }), "1@tip+0 2@point+0 3@point+8")
		check.eq(fplan("reflect", 2), "12@feet+0"); check.eq(fplan("reflect", 4), "0@feet+0"); check.eq(fplan("reflect", 5, false, true), "2@feet+0")
		check.eq(D.event("reflect", 1, false, nil, 2), "reflect_1.13"); check.eq(D.event("reflect", 1, false, nil, 4), "reflect_1.1"); check.eq(D.event("reflect", 1, true, nil, 5), "reflect_1.3")
		check.eq(D.event("reflect", 1, true, 2, 4), "reflect_1.15"); check.eq(D.event("reflect", 1, true, 2), "reflect_1.5")
		check.eq(D.glow_sound("fire", 1, 2), nil); check.eq(D.glow_sound("fire", 1, 4), "fire_1.0")
		check.eq(#D.names("fire", 1, IDF, "m056", 5), 1 + 2 + 7)
	end)
end)
