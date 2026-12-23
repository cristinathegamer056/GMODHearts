-- sv_bossally.lua (D-BOSS-55) with the real cores under small stubs: the entities, what goes to the clients, the hits.
local check = require("lib.check")
local F = require("lib.bossally_fix")
local V = {}
V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.NULL = { removed = true }
_G.CurTime = function() return 50 end
local anim
_G.KH2Sora = { IsSora = function() return true end, Anim = function() return anim end }
local ply = { pos = Vector(0, 0, 0), GetPos = function(s) return s.pos end }
_G.Player = function(id) return id == 2 and ply or nil end
local made = {}
_G.ents = { Create = function(c)
	check.eq(c, "kh2sora_bossally")
	local e = { nw = {} }
	for _, n in ipairs({ "BossName", "MHide", "RingX", "RingY", "RingZ", "RingR", "AllyOf", "Finish" }) do e["Set" .. n] = function(s, v) s.nw[n] = v end end
	function e:SetPos(v) self.pos = v end
	function e:SetModel(m) self.model = m end
	function e:Spawn() self.spawned = true end
	function e:Remove() self.removed = true end
	made[#made + 1] = e
	return e
end }
local M = { BossRun = require("kh2sora.core.bossrun"), BossObj = require("kh2sora.core.bossobj"), BossFight = require("kh2sora.core.bossfight"), Ring = require("kh2sora.core.ring"),
	BossDraw = require("kh2sora.core.bossdraw"), BossClock = require("kh2sora.core.bossclock"), BossAlly = require("kh2sora.core.bossally") }
local places, recs, fx, flushed = {}, {}, {}, 0
local G = assert(loadfile("addon/kh2sora/lua/kh2sora/sv_bossally.lua"))()(M, {
	sendPlace = function(_, _, _, _, p, was, cut) places[#places + 1] = { p, was, cut } end, setRec = function(_, r) recs[#recs + 1] = r end,
	queueFx = function(_, _, evs, _, fx0) for _, e in ipairs(evs) do fx[#fx + 1] = { e, fx0 } end end, flushFx = function() flushed = flushed + 1 end })
local RING = { x = 1000, y = 0, z = 0, r = 500 }

check.run("what Sora does as KH2's motion number: swings, Limit's, a spell, a hurt motion, the glide", function()
	local function n(seq, f) anim = { seq = seq, frame = f }; return G.motion(ply) end
	check.eq(n("a300"), 151); check.eq(n("a304_b8"), 155); check.eq(n("a330"), 181); check.eq(n("a346"), 197)
	check.eq(n("k400"), 211); check.eq(n("k437"), 248); check.eq(n("m058"), 58); check.eq(n("blow_f"), 16); check.eq(n("guard"), 173)
	local a, f, l = n("glide_l", 12.5); check.eq(a, 206); check.eq(f, 12.5); check.eq(l, true)
	check.eq(select(3, n("a300", 3)), false); check.eq(n("bidle"), 0)
	anim = nil; check.eq(G.motion(ply), 0)
end)

local f
check.run("their entities come with the boss, hidden; with their player they carry no place, a flight does", function()
	local run = F.fight()
	f = { run = run, name = "roxas", ring = RING, ent = { GetPos = function() return Vector(1000, 0, 0) end } }
	G.make(f)
	check.eq(#made, 1); check.eq(made[1].nw.BossName, "roxas_light"); check.eq(made[1].nw.MHide, 1); check.eq(made[1].nw.RingX, 1000); check.eq(made[1].nw.RingR, 500); check.eq(made[1].model, "models/kh2sora/boss/roxas_light.mdl")
	local o = run.ally.hands.light.o
	o.hidden = true
	F.on(run, 2)
	M.BossRun.frame(run); G.frame(f, 1, nil); check.eq(#places, 0, "hidden: nothing to send")
	o.hidden = false
	M.BossObj.motion_start(o, 0, 0, 0)
	M.BossRun.frame(run); G.frame(f, 1.1, nil)
	local p = places[1]
	check.eq(p[1][6], true, "with him"); check.eq(p[1][1], 0); check.eq(p[3], true, "it appears: no way in between")
	G.tick(f); check.eq(recs[1].slot, 0); check.eq(recs[1].hide, 0); check.eq(made[1].nw.AllyOf, ply); check.eq(flushed, 1)
	check.eq(#fx > 0 and fx[1][2], o.fx0, "its effect handles count from its own")
	-- thrown: away from him, the blade's front to where it flies (boss space +z = GMod +x), 45 degrees up
	F.spots[2] = { 300, 0, 500 }
	local k = math.sqrt(0.5)
	M.BossObj.set_xyzrot(o, require("kh2sora.core.bdxcall.battle").mat_angles({ { -1, 0, 0 }, { 0, k, k }, { 0, k, -k } }))
	G.frame(f, 1.2, nil)
	p = places[#places]
	check.eq(p[1][6], false); check.eq(p[3], true, "he let go of it: a cut"); check.near(p[1][1], 1000 + o.pos.z / 2.54, 1e-6); check.near(p[1][4], 0, 1e-6); check.near(p[1][5], -45, 1e-4)
end)

check.run("a hit: the winner's, on that ball, and what it shows starts there on the boss", function()
	local run = f.run
	local at = run.fight.attacks
	at[99] = { handle = 99, atkp_row = 1938, sub = 0, shape = { pos = { 0, 0, 0 }, r = 50 }, owner = 0, owner_fighter = 2, pax = run.ally.hands.light.o.handle, flags = 0x100 }
	local hs = G.frame(f, 2, { { x = 0, y = 0, z = 900, r = 25 }, { x = 0, y = 0, z = 60, r = 25 } })
	check.eq(#hs, 1); check.eq(hs[1].id, 2); check.eq(hs[1].ball, 2); check.eq(hs[1].hand, "light"); check.near(hs[1].at.x, 1000, 1e-6)
	fx = {}
	G.show(f, hs[1], { effect = 1 }, ply)
	check.eq(fx[1][1][1], "hit"); check.eq(fx[1][1][2], 1); check.eq(fx[1][1][3], run.boss.handle); check.near(fx[1][1][7], 0, 1e-6, "from him to the boss")
	fx = {}; G.show(f, hs[1], { effect = 0 }, ply); check.eq(#fx, 0)
	G.gone(f); check.eq(made[1].removed, true); check.eq(f.ally, nil)
end)

check.run("his end scene: they hang where they are, their motion on the scene's time, no script runs", function()
	local Finish = require("kh2sora.core.bossfinish")
	local run = F.fight()
	made, recs = {}, {}
	local h = { run = run, name = "roxas", ring = RING, ent = { GetPos = function() return Vector(1000, 0, 0) end } }
	G.make(h)
	check.eq(G.owner(h), nil, "for nobody yet")
	local o = run.ally.hands.light.o
	F.on(run, 2); M.BossRun.frame(run)
	o.hidden = false
	o.motions[0] = { len = 400, loop_top = 0 }
	M.BossObj.motion_start(o, 0, 0, 0)
	M.BossRun.frame(run); G.frame(h, 1, nil); G.tick(h)
	check.eq(G.owner(h), ply)
	local x, t, seen = o.pos.x, o.motion.t, #recs
	F.spots[2] = { 999, 0, 0 }
	for g = 0, 577 do check.eq(G.scene(h, g, 1 + g / 60, Finish), true); if g == 104 then check.near(o.motion.t, t, 1e-6, "stands") end end
	check.eq(o.pos.x, x, "no script"); check.near(o.motion.t - t, Finish.game(577), 1.6)
	local s = {}
	for i = seen + 1, #recs do s[#s + 1] = recs[i].speed end
	check.eq(table.concat(s, ","), "0,1,0.1", "three records")
	check.eq(made[1].nw.Finish, 1, "its effects follow it")
	G.gone(h); check.eq(made[1].removed, true)
end)
