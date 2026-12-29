-- What an enemy's weight does (core/actor.lua, core/movemath.lua push_split): it shares out a push between two bodies, and nothing else. KH2 reads objentry +0x50 (EXE)
-- in the body push (EXE) and in the test for a body that nothing moves (weight 0, EXE); not for a knock-back, a blow, Magnet or Reflect.
-- Made-up bodies with the three weights that ordinary enemies have
local check = require("lib.check")
local Rows = require("kh2sora.core.mobrows").ROWS
local function body(w) return { ph = 90, r = 60, h = 60, w = w, target = { up = 90, r = 40, h = 40 }, hurt = { r = 30, { bone = "b001", x = 0 } } } end
Rows.t10, Rows.t100, Rows.t500 = body(10), body(100), body(500)
package.loaded["kh2sora.core.actor"] = nil
local Actor = require("kh2sora.core.actor")
local M, Params = require("kh2sora.core.movemath"), require("kh2sora.core.params")
Rows.t10, Rows.t100, Rows.t500 = nil, nil, nil
package.loaded["kh2sora.core.actor"] = nil
local SORA = Params.pushSoraWeight.value
local function w(name, bits) return (select(4, Actor.body(name, bits or 0))) end

check.run("Sora and a light one, one like him, a heavy one: the lighter gives way, both together the whole overlap", function()
	check.eq(SORA, 100)
	for name, his in pairs({ t10 = 10 / 110, t100 = 0.5, t500 = 500 / 600 }) do
		local sora, enemy = M.push_split(SORA, w(name))
		check.near(sora, his, 1e-9, name .. ": Sora's share"); check.near(sora + enemy, 1, 1e-9)
	end
end)

check.run("two enemies share it by the same rule; one that nothing moves takes none, one whose motion makes it heavy next to none", function()
	local a, b = M.push_split(w("t10"), w("t500"))
	check.near(a, 500 / 510, 1e-9); check.near(b, 10 / 510, 1e-9)
	a, b = M.push_split(SORA, w("t10", Actor.FIXED)); check.eq(a, 1); check.eq(b, 0)
	a = M.push_split(SORA, w("t10", Actor.HEAVY)); check.near(a, 10000 / 10100, 1e-9)
	check.eq(Actor.body("t500", Actor.NOBODY), nil)
end)

check.run("every enemy's row has a push body the mover can use, and a weight", function()
	for name, r in pairs(Rows) do
		check.eq(r.w > 0 and r.r > 0 and r.h > 0 and r.ph ~= nil, true, name); check.eq(r.r < 150, true, name .. ": CV.BOSS_R (sh_move.lua)")
	end
end)
