-- core/actor.lua: who is a body KH2 pushes and never stands on (one question for the whole addon), and a boss's own KH2 body.
local check = require("lib.check")
local Actor = require("kh2sora.core.actor")
local BossObj = require("kh2sora.core.bossobj")
local Boss = require("lib.boss_stub")
local VM = {} VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
_G.Vector = V

local function ent(k) return { IsPlayer = function() return k == "player" end, IsNPC = function() return k == "npc" end, IsNextBot = function() return k == "nextbot" end } end

check.run("actors: players, NPCs, NextBots and a boss (a scripted entity); a prop is none", function()
	for _, k in ipairs({ "player", "npc", "nextbot" }) do check.eq(Actor.is(ent(k)), true, k); check.eq(Actor.boss(ent(k)), false, k) end
	check.eq(Actor.is(ent("prop")), false)
	check.eq(Actor.is({ IsPlayer = function() return false end, IsNPC = function() return false end }), false, "no IsNextBot method")
	local b = Boss.new(V, { pos = V(0, 0, 0) })
	check.eq(b:IsNPC() or b:IsNextBot() or b:IsPlayer(), false); check.eq(Actor.is(b), true); check.eq(Actor.boss(b), true); check.eq(Actor.boss(nil), false)
end)

check.run("his body is KH2's: push body, weight and lock-on part (DATA B_EX390.mdlx rows 1 / 2, 00objentry +0x50); a new boss has one too", function()
	local b = Boss.new(V, { pos = V(0, 0, 0) })
	local ph, r, h, w = Actor.push(b)
	check.eq(ph, 90); check.eq(r, 50); check.eq(h, 70); check.eq(w, 500)
	local t = Actor.target(b)
	check.eq(t.r, 35); check.eq(t.h, 60); check.eq(t.up, 72)
	b.name = "somebody"
	check.eq(select(4, Actor.push(b)) > 0, true); check.eq(Actor.target(b).r > 0, true)
end)

check.run("his state bits: no lock, no auto target, no body, immovable, the heaviest", function()
	local b = Boss.new(V, { pos = V(0, 0, 0) })
	check.eq(Actor.lockable(b), true); check.eq(Actor.auto(b), true)
	b.bits = Actor.NOLOCK; check.eq(Actor.lockable(b), false); check.eq(Actor.auto(b), false, "EXE asks both"); check.eq(Actor.push(b) ~= nil, true)
	b.bits = Actor.NOAUTO; check.eq(Actor.lockable(b), true, "the button still takes him"); check.eq(Actor.auto(b), false)
	b.bits = Actor.NOBODY; check.eq(Actor.push(b), nil); check.eq(Actor.lockable(b), true)
	b.bits = Actor.FIXED; check.eq(select(4, Actor.push(b)), 0)
	b.bits = Actor.HEAVY; check.eq(select(4, Actor.push(b)), 10000)
	b.GetBodyBits = nil; check.eq(Actor.lockable(b), true)
end)

check.run("the point to aim at: on him, moved with his drawn body, whatever way he faces; anybody else's middle", function()
	local b = Boss.new(V, { pos = V(100, 50, 10), yaw = 90 })
	local p = Actor.point_now(b)
	check.near(p.x, 100, 1e-6); check.near(p.y, 50, 1e-6); check.near(p.z, 10 + 72 / 2.54, 1e-6)
	b.mn, b.mx = V(-16 + 40, -16, 900), V(16 + 40, 16, 972) -- (sv_boss.lua moves the box, along the world's axes)
	p = Actor.point_now(b)
	check.near(p.x, 140, 1e-6, "not turned by his yaw"); check.near(p.y, 50, 1e-6); check.near(p.z, 910 + 72 / 2.54, 1e-6)
	p = Actor.point_at(b, V(0, 0, 0)); check.near(p.x, 40, 1e-6, "from another place")
	local n = ent("npc"); n.WorldSpaceCenter = function() return "middle" end
	check.eq(Actor.point_now(n), "middle"); check.eq(Actor.point_drawn(n), "middle")
end)

check.run("two places, two names: what a move is worked out from (newest networked), what is seen (drawn); one on the server", function()
	local b, up = Boss.new(V, { pos = V(10, 0, 0), net = V(50, 0, 0) }), 72 / 2.54
	local C, K = _G.CLIENT, _G.KH2Sora
	_G.CLIENT, _G.KH2Sora = false, nil
	check.eq(Actor.place_now(b).x, 10); check.eq(Actor.point_now(b).x, 10); check.eq(Actor.point_drawn(b).x, 10)
	_G.CLIENT = true
	check.eq(Actor.place_now(b).x, 50); check.eq(Actor.point_now(b).x, 50); check.eq(Actor.point_drawn(b).x, 10, "the engine's drawn place")
	_G.KH2Sora = { BossCenter = function(e) return e == b and V(33, 0, up) or nil end }
	check.eq(Actor.point_now(b).x, 50); check.eq(Actor.point_drawn(b).x, 33, "cl_boss.lua's drawn place (warps, its own clock)")
	_G.KH2Sora = { BossCenter = function() return nil end }
	check.eq(Actor.point_drawn(b).x, 10, "not drawn yet"); check.near(Actor.point_drawn(b).z, up, 1e-6)
	_G.CLIENT, _G.KH2Sora = C, K
end)

check.run("KH2's rules -> the bits: script flags 1, 2, 3, 5, 19, 28, an attach, a warp's frame, ranges 31 / 44, gone", function()
	local function bits(f)
		local o = BossObj.new({ motions = {} })
		if f then f(o) end
		return BossObj.body_bits(o)
	end
	local function has(b, n) return bit.band(b, n) ~= 0 end
	check.eq(bits(), 0)
	check.eq(bits(function(o) BossObj.set_flag(o, 1) end), Actor.NOBODY, "EXE")
	check.eq(bits(function(o) BossObj.set_flag(o, 0) end), 0)
	check.eq(bits(function(o) BossObj.set_flag(o, 0); BossObj.set_flag(o, 1) end), Actor.NOBODY + Actor.GONE, "Axel in the wall of fire")
	check.eq(bits(function(o) BossObj.set_flag(o, 2) end), Actor.FIXED, "EXE: Roxas' atk_keyblade")
	check.eq(bits(function(o) BossObj.set_flag(o, 3) end), Actor.NOAUTO, "EXE")
	check.eq(bits(function(o) BossObj.set_flag(o, 5) end), Actor.NOLOCK, "EXE")
	check.eq(bits(function(o) BossObj.set_flag(o, 19) end), Actor.NOLOCK, "EXE"); check.eq(bits(function(o) BossObj.set_flag(o, 28) end), Actor.NOLOCK)
	check.eq(bits(function(o) o.warped = true end), Actor.NOBODY, "obj+0x9B8 bit 12")
	check.eq(bits(function(o) o.motion.on[31] = true end), Actor.FIXED); check.eq(bits(function(o) o.motion.on[44] = true end), Actor.HEAVY)
	local a = bits(function(o) o.attach = { 5, 16386, 1 } end)
	check.eq(a, Actor.FIXED + Actor.ATTACHED, "on a player: EXE; the lock is the held fighter's own matter (sh_target.lua, sh_move.lua heldMove)")
	local l = bits(function(o) o.left = true end)
	check.eq(has(l, Actor.NOLOCK) and has(l, Actor.NOAUTO) and has(l, Actor.NOBODY), true)
	check.eq(bits(function(o) BossObj.set_flag(o, 2); BossObj.reset_flag(o, 2) end), 0)
end)

check.run("a fighter's push moves his object with his own move, once, and through his world", function()
	local o = BossObj.new({ motions = {} })
	o.pos = { x = 0, y = 0, z = 0 }
	BossObj.shove(o, 3, -4); BossObj.shove(o, 1, 0)
	local asked
	BossObj.move(o, 1, { move = function(_, dx, dy, dz) asked = { dx, dy, dz } return o.pos.x + dx / 2, o.pos.y + dy, o.pos.z + dz end })
	check.near(asked[1], 4, 1e-9); check.near(asked[3], -4, 1e-9); check.near(o.pos.x, 2, 1e-9, "his wall decides")
	check.near(o.wish_move[1], 4, 1e-9, "obj+0xA28 = the sum with obj+0xA48")
	BossObj.move(o, 1, nil); check.near(o.pos.x, 2, 1e-9, "one frame (EXE zeroes obj+0xA48)")
end)

check.run("Axel's body is his own (DATA B_EX110_LV99.mdlx, 00objentry 0x9C4 +0x50)", function()
	local b = Boss.new(V, { pos = V(0, 0, 0) }); b.name = "axel"
	local ph, r, h, w = Actor.push(b)
	check.eq(ph, 120); check.eq(r, 60); check.eq(h, 100); check.eq(w, 500)
	local t = Actor.target(b)
	check.eq(t.r, 50); check.eq(t.h, 80); check.eq(t.up, 121); check.eq(t.bone, "b096"); check.eq(t.x, 4)
	check.eq(Actor.hurt(b), nil, "never Roxas' balls on him")
end)
