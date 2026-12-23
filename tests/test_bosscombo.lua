-- The same presses on an NPC and on a boss give the same swings (live 2026-12-21: "always two swings, a300 then a304"). That was KH2's rule, not
-- the boss: the tester held Fenrir (its Negative Combo: one hit less) and his saved ability list had no Combo Plus: 3 - 1 = 2.
-- The real pick (core/combo.lua, target.lua, abil.lua) on the pick table of tests/fixtures/combat_ref.lua, from three sides (three fighters).
local check = require("lib.check")
local Combo, Target, Abil = require("kh2sora.core.combo"), require("kh2sora.core.target"), require("kh2sora.core.abil")
local ref = require("fixtures.combat_ref")
local K = require("kh2sora.core.units").KHCM_PER_UNIT
Combo.set_data(ref)

local function chain(set, kind, a)
	local t = kind == "boss" and { r = 35, h = 60, y = 72 } or { r = 16 * K, h = 36 * K, y = 36 * K } -- his lock-on part; a player-size box
	local sora = { x = math.sin(a) * 100, y = 0, z = math.cos(a) * 100 }
	local row = { id = 7, x = 0, y = t.y, z = 0, r = t.r, h = t.h, alive = true, kind = kind }
	local lim, cs, m, out = Abil.limits(set), Combo.new(), nil, {}
	for _ = 1, 12 do
		local r = m and Combo.motion_row(m)
		local ctx = Target.combo_ctx({ row }, sora, a + math.pi, 7)
		ctx.motion, ctx.gfr, ctx.connected, ctx.limits, ctx.stats = m, r and (r.combo_from or r.fin and r.fin[1]) or 0, m ~= nil, lim, lim.stats
		local n = cs.d74
		local e = Combo.press(cs, ctx)
		if not e or m and cs.d74 <= n then break end -- refused, or a new combo
		m = e.name
		out[#out + 1] = m:lower()
	end
	return table.concat(out, " ")
end

check.run("a full mash: an NPC and a boss get the same swings, as many as the abilities say", function()
	for _, c in ipairs({
		{ { negativecombo = 1 }, "a300 a304" },
		{ {}, "a300 a302 a304" },
		{ { comboplus = 1, negativecombo = 1 }, "a300 a302 a304" },
		{ { comboplus = 1 }, "a300 a302 a300 a304" },
	}) do
		for i = 0, 2 do
			local a = i * 2 * math.pi / 3
			check.eq(chain(c[1], "npc", a), c[2]); check.eq(chain(c[1], "boss", a), c[2])
		end
	end
end)
