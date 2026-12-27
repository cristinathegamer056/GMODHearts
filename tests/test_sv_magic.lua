-- sv_magic.lua with the real sh_move.lua, sv_mp.lua and sv_combat.lua under tests/lib/move_harness.lua (magic task 8): pay at the cast
-- frame, the objects and their hits, Cure, the ring, every way to lose them. 3+ players. Data: tests/fixtures.
local check = require("lib.check")
local H = require("lib.move_harness")
local Spells = require("kh2sora.core.spells")
local V = H.Vector
local ref, magic, root = require("fixtures.combat_ref"), require("fixtures.magic_ref"), require("fixtures.root_ref")

local motion = {}
for k, v in pairs(ref.motion) do motion[k] = v end
for k, v in pairs(magic.combat) do motion[k] = v end
local CM = 1 / require("kh2sora.core.units").u_to_khcm(1) -- KH cm -> u
local FIRE, BLIZZARD, THUNDER, CURE = 1, 2, 3, 4

local function world(o)
	o = o or {}
	local cv = { kh2sora_feature_magic = 1, kh2sora_magic_level = 1, kh2sora_feature_combat = 1, kh2sora_feature_lockon = 1, kh2sora_mp_max = 100,
		kh2sora_hp_scale = 1, kh2sora_pvp = 0, kh2sora_debug_move = 1, kh2sora_magic_shortcuts = "fire,blizzard,thunder,cure" }
	for k, v in pairs(o.cv or {}) do cv[k] = v end
	local r = H.realm({ server = true, cvars = cv, gen = { ["kh2sora/gen/combat.lua"] = { ptya = ref.ptya, motion = motion, atkp = {} },
		["kh2sora/gen/magic.lua"] = o.gen or magic, ["kh2sora/gen/rootmotion.lua"] = root } })
	local K = r.env.KH2Sora
	r.reacts, r.voices = {}, {}
	K.ReactStart = function(_, ent, kind, _, row, dir) r.reacts[#r.reacts + 1] = { ent = ent, kind = kind, row = row, dir = dir } return "push" end
	K.DuelCanHit = function(a, b) return r.duel ~= nil and r.duel(a, b) or false end
	K.DuelHitBegin, K.DuelHitEnd = function() end, function() end
	K.IsFriendly = function(_, e) return e.friend == true end
	K.SoundSrv = { hit = function() error("no Keyblade sound for a spell") end, voice = function(p, n) r.voices[#r.voices + 1] = p.index .. ":" .. n end }
	r.net = {}
	local msg
	local function word(_) return function(v) msg[#msg + 1] = v end end
	r.env.net = { Start = function(n) msg = { name = n } end, WriteUInt = word(), WriteFloat = word(), WriteEntity = word(),
		Send = function(f) msg[#msg], msg.to = nil, f.at r.net[#r.net + 1] = msg end } -- (without the spare bits)
	r.env.RecipientFilter = function() return { at = {}, AddPVS = function(s, v) s.at[#s.at + 1] = v end } end
	r.env.include("kh2sora/sv_mp.lua")
	r.env.include("kh2sora/sv_magic.lua")
	r.env.include("kh2sora/sv_combat.lua")
	r.all, r.near = {}, {}
	r.players = {}
	for i = 1, o.players or 1 do
		local p = H.player(r.env, "p" .. i)
		p.index, p.pos, p.info.kh2sora_magic_shortcuts = i, V(0, (i - 1) * 4000, 0), "fire,blizzard,thunder,cure"
		r.players[i], r.all[i], r.near[i] = p, p, p
	end
	r.K = K
	return r
end
-- one server tick: everyone's command, then the Tick hooks
local function tick(r, n, c)
	for _ = 1, n or 1 do
		local at = r.n + 1
		for _, p in ipairs(r.all) do
			r.ply = p
			r:cmd({ n = at, keys = c and c.keys, fwd = c and c.fwd })
		end
		r:frame()
	end
end
local function logs(r, pat)
	local out = {}
	for _, l in ipairs(r.logs) do if l:find(pat) then out[#out + 1] = l end end
	return out
end
local function cast(r, p, slot, n)
	p:SetKS_cast_latch(slot)
	tick(r, n or 40)
end
local function enemy(r, o)
	local e = H.ent(o)
	r.near[#r.near + 1] = e
	return e
end

check.run("pay at the cast frame, once", function()
	local r = world()
	local p = r.players[1]
	tick(r, 5)
	check.eq(p.nw2.kh2sora_mp, 100)
	p:SetKS_cast_latch(BLIZZARD)
	local at
	for i = 1, 100 do
		tick(r)
		if p.nw2.kh2sora_mp ~= 100 and not at then at = i end
	end
	check.eq(p.nw2.kh2sora_mp, 85); check.eq(#logs(r, "MAGIC pay"), 1)
	check.eq(at >= 17 and at <= 20, true, "GFR 16 = tick 18, at " .. tostring(at))
	check.eq(table.concat(r.voices, " "), "1:7")
	local s = Spells.unpack(p.nw2.kh2sora_spell1)
	check.eq(s.kind, "blizzard"); check.eq(s.serial, 1); check.eq(s.stop, nil); check.eq(p.nw2.kh2sora_spell2, nil)
	check.eq(#logs(r, "SPELL end .*why=done"), 1); check.eq(#r.K.SpellList(), 0)
end)

check.run("where each spell starts", function()
	local r = world()
	local p = r.players[1]
	p.pos = V(0, 0, 10)
	tick(r, 5)
	local function shot(spell, motion, air)
		r.K.MagicStep(p, { swing = 3, yaw = 0, gfr = 16, ev = { cast_shot = { spell = spell, motion = motion, air = air, fin = false, lv = 1 } } }, p.pos, 1, nil)
		r.K.MPOf(p).mp = 100
		return Spells.unpack(p.nw2["kh2sora_spell" .. p.kh2sora_spells.serial])
	end
	local y = p.pos.z / CM
	local b = shot("blizzard", "m059", false)
	check.near(b.pos.y, y + 102.9, 0.1, "the Keyblade's tip"); check.near(b.pos.z, 116.3, 0.1)
	check.near(shot("blizzard", "m061", true).pos.y, y + 144.4, 0.1)
	local f = shot("fire", "m058", true)
	check.near(f.pos.y, y, 0.1, "Fire: he himself"); check.eq(f.air, true, "its air ring")
	check.eq(shot("fire", "m056", false).air, false)
end)

check.run("a cast cut before its frame costs nothing", function()
	local r = world()
	local p = r.players[1]
	tick(r, 5)
	cast(r, p, FIRE, 10)
	p.movetype = 8
	tick(r, 60)
	check.eq(p.nw2.kh2sora_mp, 100); check.eq(p.kh2sora_cast == nil or #r.K.SpellList() == 0, true); check.eq(#logs(r, "SPELL spawn"), 0)
end)

check.run("no object, no pay", function()
	local gen = {}
	for k, v in pairs(magic) do gen[k] = v end
	gen.magi = {}
	local r = world({ gen = gen })
	tick(r, 5)
	cast(r, r.players[1], FIRE)
	check.eq(r.players[1].nw2.kh2sora_mp, 100); check.eq(#logs(r, "MAGIC lost .*why=nodata"), 1)
end)

check.run("MP Charge that starts during the cast: no pay, no spell", function()
	local r = world()
	local p = r.players[1]
	tick(r, 5)
	cast(r, p, FIRE, 5)
	r.K.MPSpend(p, 255, "limit")
	tick(r, 40)
	check.eq(#logs(r, "MAGIC lost .*why=charge"), 1); check.eq(#logs(r, "SPELL spawn"), 0)
	local ch = r.K.MPOf(p).charge
	check.eq(ch < 3000 and ch > 2900, true, "the charge was not started again")
	cast(r, p, FIRE, 60)
	check.eq(#logs(r, "CAST refused .*why=charge"), 1)
end)

check.run("Fire: three waves on an NPC, pushed away; a friend and the dead are left alone", function()
	local r = world()
	local e = enemy(r, { pos = V(60, 0, 0) })
	local friend, dead, far = enemy(r, { pos = V(0, 60, 0), friend = true }), enemy(r, { pos = V(0, -60, 0), alive = false }), enemy(r, { pos = V(900, 0, 0) })
	tick(r, 5)
	cast(r, r.players[1], FIRE, 100)
	check.eq(#e.hits, 3); check.eq(#friend.hits + #dead.hits + #far.hits, 0)
	check.eq(e.hits[1].Damage, 4, "50 x 7 / 100 rounded up"); check.eq(e.hits[3].Damage, 11, "150")
	check.eq(e.hits[1].DamageType, 0, "not DMG_BURN: a Guard must be able to block it")
	check.eq(r.reacts[1].dir.x > 0.99, true); check.eq(r.reacts[1].row.react, 4)
end)

check.run("KS_connected: only for the cast's own swing id", function()
	local r = world()
	local p = r.players[1]
	enemy(r, { pos = V(60, 0, 0) })
	tick(r, 5)
	cast(r, p, FIRE, 26)
	check.eq(p:GetKS_swing(), 1)
	local set = 0
	local real = p.SetKS_connected
	p.SetKS_connected = function(s, v) if v then set = set + 1 end real(s, v) end
	tick(r, 4)
	check.eq(set > 0 or p:GetKS_connected(), true)
	set = 0
	p:SetKS_swing(7) -- the next command has begun
	r.ply = p
	for _ = 1, 40 do r.n = r.n + 1 r.time = r.n * r.tick r:frame() end -- only the objects go on
	check.eq(set, 0)
end)

check.run("Blizzard goes through everyone on the line", function()
	local r = world()
	local a, b = enemy(r, { pos = V(200 * CM, 0, 0) }), enemy(r, { pos = V(800 * CM, 0, 0), index = 51 })
	local side = enemy(r, { pos = V(500 * CM, 400 * CM, 0), index = 52 })
	tick(r, 5)
	cast(r, r.players[1], BLIZZARD, 80)
	check.eq(#a.hits, 1); check.eq(#b.hits, 1); check.eq(#side.hits, 0); check.eq(a.hits[1].Damage, 18)
end)

-- EXE: only a Type 3 attack (here the Aerial Recovery bubble) stops a spell, and the script then ends the shard
check.run("Blizzard ends on the Aerial Recovery bubble, not on the 80 frames", function()
	for _, how in ipairs({ "aerial", "invuln" }) do
		local r = world({ players = 3, cv = { kh2sora_pvp = 1 } })
		local p, q, z = r.players[1], r.players[2], r.players[3]
		q.pos, z.pos = V(300 * CM, 0, 0), V(900 * CM, 0, 0)
		q.guard = function()
			local c = r.K.GuardCombo
			check.eq(c.spell, true); check.eq(c.vol.r, 80); check.eq(c.vol.h, 80); check.eq(type(c.vol.c.y), "number", "the attack's own volume")
			if how == "invuln" then c.refused = true else c.blocked = how end -- (sv_hurt.lua refuseCombo: the 80 frames are no block)
		end
		tick(r, 5)
		cast(r, p, BLIZZARD, 80)
		check.eq(#q.hits, 1); check.eq(#(z.hits or {}), how == "invuln" and 1 or 0, how)
		check.eq(#logs(r, "SPELL end .*why=" .. (how == "invuln" and "done" or "reflect")), 1)
		check.eq(Spells.unpack(p.nw2.kh2sora_spell1).stop ~= nil, how ~= "invuln", "the clients see it end")
		check.eq(#r.reacts, how == "invuln" and 1 or 0, "no reaction on the one who blocked")
	end
end)

check.run("Thunder: the target of the press, where it is at the cast frame", function()
	local r = world()
	local p = r.players[1]
	local e = enemy(r, { pos = V(200, 0, 0) })
	r.cands = {}
	tick(r, 5)
	r.K.MagicStep(p, { swing = 9, yaw = 0, gfr = 0, ev = { cast_start = { spell = "thunder", motion = "m062", voice = 7 } } }, p.pos, 1, e)
	e.pos = V(0, 300, 60)
	local aim = (60 + 36) / CM -- the middle of its body: KH2 asks the target's own point (DATA collision row type 3)
	r.K.MagicStep(p, { swing = 9, yaw = 0, gfr = 18, ev = { cast_shot = { spell = "thunder", fin = false, lv = 1 } } }, p.pos, 1, nil)
	tick(r, 40)
	check.eq(#e.hits, 1); check.eq(e.hits[1].DamageType, 256, "DMG_SHOCK")
	check.near(Spells.unpack(p.nw2.kh2sora_spell1).pos.y, aim, 0.1, "over 150 cm up: in the air, at that point")
	-- gone before the cast frame: 300 cm ahead
	r.K.MagicStep(p, { swing = 10, yaw = 0, gfr = 0, ev = { cast_start = { spell = "thunder", motion = "m062", voice = 7 } } }, p.pos, 1, e)
	e.valid = false
	r.K.MagicStep(p, { swing = 10, yaw = 0, gfr = 18, ev = { cast_shot = { spell = "thunder", fin = false, lv = 1 } } }, p.pos, 1, nil)
	check.near(Spells.unpack(p.nw2.kh2sora_spell2).pos.z, 300, 0.1); check.eq(Spells.unpack(p.nw2.kh2sora_spell2).pos.y, 0)
end)

check.run("a spell aims at a boss's lock-on part, not at the middle of his GMod box", function()
	local r = world()
	local p = r.players[1]
	local b = require("lib.boss_stub").new(V, { pos = V(0, 300, 60) })
	r.env.NULL.EntIndex = r.env.NULL.EntIndex or function() return 0 end
	tick(r, 5)
	r.K.MagicStep(p, { swing = 9, yaw = 0, gfr = 0, ev = { cast_start = { spell = "thunder", motion = "m062", voice = 7 } } }, p.pos, 1, b)
	r.K.MagicStep(p, { swing = 9, yaw = 0, gfr = 18, ev = { cast_shot = { spell = "thunder", fin = false, lv = 1 } } }, p.pos, 1, nil)
	check.near(Spells.unpack(p.nw2.kh2sora_spell1).pos.y, 60 / CM + 72, 0.1)
end)

check.run("Cure: all the MP, never over the maximum", function()
	local r = world({ players = 3 })
	local p, q = r.players[1], r.players[2]
	q.pos = V(20, 0, 0)
	p.health, p.maxhealth, q.health = 5, 60, 5
	tick(r, 5)
	cast(r, p, CURE, 100)
	check.eq(p.health, 33, "+28"); check.eq(q.health, 5, "the switch is off"); check.eq(p.nw2.kh2sora_mp, 0); check.eq(p.nw2.kh2sora_mpcharge > 0, true)
	check.eq(table.concat(r.voices, " "), "1:23", "the self voice")
	r.K.MPFill(p, "dbg")
	p.health = 50
	cast(r, p, CURE, 100)
	check.eq(p.health, 60)
	r.K.MPFill(p, "dbg")
	p.health = 75 -- over it already (a health kit, another addon)
	cast(r, p, CURE, 100)
	check.eq(p.health, 75)
end)

-- ---------------------------------------------------------------- Cure and friends (DATA CURE_n.mag, atkp 709)
-- the real sh_items.lua says who is a friend; r.net = the messages sent { name, words .., to = where (AddPVS) }
local function party(o)
	o = o or {}
	local cv = { kh2sora_magic_level = 3, kh2sora_curaga_full = 1, kh2sora_feature_curefriends = 1 }
	for k, v in pairs(o.cv or {}) do cv[k] = v end
	local r = world({ players = o.players or 4, cv = cv })
	r.env.include("kh2sora/sh_items.lua")
	r.env.ents.GetAll = function() return r.near end
	for i, p in ipairs(r.players) do
		p.pos, p.health, p.maxhealth = V((i - 1) * 40, 0, 0), 5, 100 * i
	end
	tick(r, 5)
	r.net = {}
	return r
end
local function cures(r, p, n)
	r.K.MPFill(p, "dbg")
	r.net = {}
	cast(r, p, CURE, n or 100)
end
local function hps(r)
	local t = {}
	for i, p in ipairs(r.players) do t[i] = p.health end
	return table.concat(t, " ")
end
local function shown(r) -- who got the picture
	local t = {}
	for _, m in ipairs(r.net) do
		check.eq(m.name, "kh2sora_curefx")
		for i = 4, 3 + m[3] do t[#t + 1] = m[i].index end
		check.eq(#m.to, m[3], "to everyone who can see one of them")
	end
	return table.concat(t, " ")
end

check.run("Curaga: full for him and for every friend in reach, once, each by his own maximum", function()
	local r = party({ players = 6 }) -- (more than KH2's 3)
	local p = r.players[1]
	r.players[2].sora = false -- a Garry's Mod player
	r.players[6].pos = V(1201 * CM, 0, 0)
	cures(r, p, 15)
	check.eq(hps(r), "5 5 5 5 5 5", "not before the cast frame")
	for _, q in ipairs(r.players) do
		q.sets = 0
		local real = q.SetHealth
		q.SetHealth = function(s, h) s.sets = s.sets + 1 real(s, h) end
	end
	tick(r, 60)
	check.eq(hps(r), "100 200 300 400 500 5"); check.eq(p.sets + r.players[2].sets, 2)
	check.eq(shown(r), "2 3 4 5"); check.eq(#r.net, 1, "one message"); check.eq(r.net[1][2], 3, "the level")
	check.eq(p.nw2.kh2sora_mp, 0); check.eq(#logs(r, "MAGIC pay"), 1, "the same price")
	check.eq(#logs(r, "MAGIC heal ply=1 add=95 hp=100"), 1); check.eq(#logs(r, "MAGIC heal ply=2 add=195 hp=200 by=1"), 1)
end)

check.run("Cure and Cura: KH2's amount, for the friends the same, KH2's reach", function()
	for lv, want in ipairs({ { 28, 280 }, { 35, 600 } }) do
		local r = party({ cv = { kh2sora_magic_level = lv } })
		for _, q in ipairs(r.players) do q.maxhealth = 500 end
		r.players[3].pos, r.players[4].pos = V(0, (want[2] - 1) * CM, 0), V(0, (want[2] + 1) * CM, 0)
		cures(r, r.players[1])
		check.eq(hps(r), ("%d %d %d 5"):format(5 + want[1], 5 + want[1], 5 + want[1])); check.eq(shown(r), "2 3"); check.eq(r.net[1][2], lv)
	end
end)

check.run("kh2sora_curaga_full 0: KH2's own amounts, friends half", function()
	local r = party({ cv = { kh2sora_curaga_full = 0 } })
	for _, q in ipairs(r.players) do q.maxhealth = 500 end
	cures(r, r.players[1])
	check.eq(hps(r), "47 26 26 26")
end)

check.run("kh2sora_feature_curefriends 0: only himself, nothing is sent", function()
	local r = party({ cv = { kh2sora_feature_curefriends = 0 } })
	cures(r, r.players[1])
	check.eq(hps(r), "100 5 5 5"); check.eq(#r.net, 0)
	r = party({ players = 1 }); cures(r, r.players[1]); check.eq(#r.net, 0, "alone")
end)

check.run("friends: not the dead, not Anti Form, not who is beaten by a boss", function()
	local r = party({ players = 5 })
	r.players[2].alive, r.players[2].health = false, 0
	r.K.InAnti = function(q) return q == r.players[3] end
	r.K.DownT0 = function(q) return q == r.players[4] and 12 or 0 end
	cures(r, r.players[1])
	check.eq(hps(r), "100 0 5 5 500"); check.eq(shown(r), "5")
end)

check.run("friends: NPCs that like him, no enemies and no props", function()
	local r = party({ players = 1 })
	local function npc(o)
		o.health, o.max = 5, 40
		local e = enemy(r, o)
		e.Health, e.GetMaxHealth, e.SetHealth = function(s) return s.health end, function(s) return s.max end, function(s, h) s.health = h end
		return e
	end
	local a, b, c = npc({ pos = V(60, 0, 0), friend = true, index = 60 }), npc({ pos = V(-60, 0, 0), index = 61 }), npc({ pos = V(0, 60, 0), kind = "prop", index = 62 })
	cures(r, r.players[1])
	check.eq(a.health, 40); check.eq(b.health, 5); check.eq(c.health, 5); check.eq(shown(r), "60")
end)

check.run("friends: a duel stays separate, both ways; PvP on: nobody, but the fighters of one boss are friends", function()
	local r = party()
	local a, b, c = r.players[1], r.players[2], r.players[3]
	r.K.DuelOpp = function(q) return q == a and b or q == b and a or nil end
	r.duel = function(x, y) return x == a and y == b or x == b and y == a end
	cures(r, a); check.eq(hps(r), "100 5 5 5", "a fighter: himself")
	a.health = 5
	cures(r, c); check.eq(hps(r), "5 5 300 400", "an onlooker: not the two")
	r = party({ cv = { kh2sora_pvp = 1 } })
	cures(r, r.players[1]); check.eq(hps(r), "100 5 5 5")
	r.players[1].health = 5
	r.K.BossFriends = function(x, y) return x.index <= 2 and y.index <= 2 end
	cures(r, r.players[1]); check.eq(hps(r), "100 200 5 5")
end)

check.run("a boss fight: a fighter takes it only from a fighter of the same fight; he still heals who looks on", function()
	local r = party()
	local a, b, c = r.players[1], r.players[2], r.players[3]
	r.K.InBossFight = function(q) return q == a or q == b end
	r.K.BossFriends = function(x, y) return x ~= y and r.K.InBossFight(x) and r.K.InBossFight(y) end
	cures(r, c); check.eq(hps(r), "5 5 300 400"); check.eq(shown(r), "4", "no light on the fighters")
	cures(r, a); check.eq(hps(r), "100 200 300 400")
	c.health = 5; b.health = 5; a.health = 5
	cures(r, b); check.eq(hps(r), "100 200 300 400")
end)

check.run("a spectator: no heal, no light", function()
	local r = party()
	r.players[2].GetObserverMode = function() return 6 end
	cures(r, r.players[1])
	check.eq(hps(r), "100 5 300 400"); check.eq(shown(r), "3 4")
end)

check.run("a boss fight: his level's Magic counts for KH2's amounts", function()
	local r = party({ cv = { kh2sora_magic_level = 1 } })
	for _, q in ipairs(r.players) do q.maxhealth = 600 end
	r.K.BossMagic = function(q) return q == r.players[1] and 54 or nil end
	cures(r, r.players[1])
	check.eq(hps(r), "225 225 225 5", "400 x (54 + 1) / 100 = 220")
end)

check.run("a crowd: everyone is healed, 32 are shown", function()
	local r = party({ players = 1 })
	local l = {}
	for i = 1, 40 do
		local e = enemy(r, { pos = V(20, i, 0), friend = true, index = 100 + i })
		e.health = 5
		e.Health, e.GetMaxHealth, e.SetHealth = function(s) return s.health end, function() return 40 end, function(s, h) s.health = h end
		l[i] = e
	end
	cures(r, r.players[1])
	for _, e in ipairs(l) do check.eq(e.health, 40) end
	check.eq(r.net[1][3], 32)
end)

check.run("players: pvp, duel, 30 GFR between two casters; each pays his own", function()
	local r = world({ players = 4 })
	local a, b, t, w = r.players[1], r.players[2], r.players[3], r.players[4]
	b.pos, t.pos, w.pos = V(0, 10, 0), V(40, 0, 0), V(40, 30, 0)
	tick(r, 5)
	a:SetKS_cast_latch(FIRE) b:SetKS_cast_latch(FIRE)
	tick(r, 100)
	check.eq(#(t.hits or {}) + #(a.hits or {}) + #(b.hits or {}), 0, "no pvp: nobody")
	check.eq(a.nw2.kh2sora_mp, 88); check.eq(b.nw2.kh2sora_mp, 88); check.eq(t.nw2.kh2sora_mp, 100)
	r.duel = function(x, y) return x == a and y == t end
	a:SetKS_cast_latch(FIRE) b:SetKS_cast_latch(FIRE)
	tick(r, 100)
	check.eq(#t.hits, 3, "my duel opponent"); check.eq(#(w.hits or {}), 0)
	r.duel, t.hits = nil, nil
	r.cv.kh2sora_pvp = 1
	a:SetKS_cast_latch(FIRE) b:SetKS_cast_latch(FIRE)
	tick(r, 100)
	check.eq(#t.hits, 3, "two rings on one player: one caster's waves, the other's fall in the 30 GFR"); check.eq(#w.hits, 3)
	local n = {}
	for _, h in ipairs(t.hits) do n[h.Attacker] = true end
	check.eq(n[a] ~= n[b], true)
end)

check.run("pvp 1 in a boss fight: a friend of the same fight takes nothing, an outsider does; after it PvP is back (D-BOSS-93)", function()
	local r = world({ players = 3 })
	local a, t, w = r.players[1], r.players[2], r.players[3]
	t.pos, w.pos = V(40, 0, 0), V(40, 30, 0)
	r.cv.kh2sora_pvp = 1
	local K, on = r.env.KH2Sora, true
	K.BossFriends = function(x, y) return on and (x == a and y == t or x == t and y == a) end
	check.eq(K.CanHitPlayer(a, t), false); check.eq(K.CanHitPlayer(t, a), false); check.eq(K.CanHitPlayer(a, w), true)
	check.eq(K.HitKind(a, t), nil, "his swings, spells, shots and Limits look for nobody there")
	tick(r, 5); a:SetKS_cast_latch(FIRE); tick(r, 100)
	check.eq(#(t.hits or {}), 0); check.eq(#w.hits, 3)
	on = false
	check.eq(K.CanHitPlayer(a, t), true); check.eq(K.HitKind(a, t) ~= nil, true)
end)

check.run("two casters on one NPC: both hit fully", function()
	local r = world({ players = 3 })
	local a, b = r.players[1], r.players[2]
	b.pos = V(0, 10, 0)
	local e = enemy(r, { pos = V(40, 0, 0) })
	tick(r, 5)
	a:SetKS_cast_latch(FIRE) b:SetKS_cast_latch(FIRE)
	tick(r, 100)
	local n = { [a] = 0, [b] = 0 }
	for _, h in ipairs(e.hits) do n[h.Attacker] = n[h.Attacker] + 1 end
	check.eq(n[a], 3); check.eq(n[b], 3)
end)

check.run("props: pushed; Fire burns wood once, never metal", function()
	local r = world()
	local wood, metal = enemy(r, { kind = "prop", mat = "Wood_Crate", pos = V(60, 0, 0), h = 30 }), enemy(r, { kind = "prop", pos = V(-60, 0, 0), h = 30, index = 51 })
	tick(r, 5)
	cast(r, r.players[1], FIRE, 100)
	check.eq(wood.fire, 1); check.eq(metal.fire, 0); check.eq(#metal.hits, 3); check.eq(r.reacts[1].kind, "prop")
end)

-- every way to lose a spell in flight; the other players' spells go on
for _, c in ipairs({
	{ "dies", function(p) p.alive = false end }, { "is not Sora", function(p) p.sora = false end },
	{ "Mode 0", function(p) p.movetype = 8 end }, { "leaves", function(p) p.valid = false end } }) do
	check.run("the caster " .. c[1] .. " mid-flight", function()
		local r = world({ players = 3 })
		local p, q = r.players[1], r.players[2]
		local e = enemy(r, { pos = V(60, 0, 0) })
		tick(r, 5)
		p:SetKS_cast_latch(FIRE) q:SetKS_cast_latch(FIRE)
		tick(r, 30)
		check.eq(#r.K.SpellList(), 2); check.eq(#e.hits, 1)
		c[2](p)
		if not p.valid then table.remove(r.all, 1) table.remove(r.near, 1) r.hooks["PlayerDisconnected/kh2sora_magic"](p) end
		tick(r, 2)
		check.eq(#r.K.SpellList(), 1)
		if p.valid then
			check.eq(#logs(r, "SPELL end ply=1 .*why=cut"), 1); check.eq(Spells.unpack(p.nw2.kh2sora_spell1).stop ~= nil, true)
			p.alive, p.sora, p.movetype = true, true, nil
		end
		tick(r, 60)
		check.eq(#e.hits, 1, "nothing more comes"); check.eq(#logs(r, "SPELL end ply=2 .*why=done"), 1)
	end)
end

check.run("feature 0 in flight: all gone; then nothing runs, is written or logged", function()
	local r = world({ players = 3 })
	tick(r, 5)
	for _, p in ipairs(r.players) do p:SetKS_cast_latch(FIRE) end
	tick(r, 30)
	check.eq(#r.K.SpellList(), 3)
	r:set("kh2sora_feature_magic", 0)
	check.eq(#r.K.SpellList(), 0)
	tick(r, 3)
	local n = #logs(r, "MAGIC") + #logs(r, "SPELL") + #logs(r, "CAST")
	r.players[1]:SetKS_cast_latch(FIRE)
	r.K.MagicStep = function() error("called with the feature off") end
	tick(r, 60)
	check.eq(#logs(r, "MAGIC") + #logs(r, "SPELL") + #logs(r, "CAST"), n); check.eq(r.players[1].nw2.kh2sora_mpmax, 0)
end)

check.run("the Keyblade put away mid-cast: paid, fired (D-MAG-6); after it no new cast", function()
	local r = world()
	local p = r.players[1]
	local e = enemy(r, { pos = V(60, 0, 0) })
	tick(r, 5)
	cast(r, p, FIRE, 10)
	p.keyblade = false
	tick(r, 100)
	check.eq(p.nw2.kh2sora_mp, 88); check.eq(#e.hits, 3)
	cast(r, p, FIRE, 60)
	check.eq(p.nw2.kh2sora_mp, 88)
end)

-- merge with the Keyblades: the held Keyblade's Magic, as it was when the spell went out; its Attack does not count
check.run("the held Keyblade's Magic", function()
	local function dmg(mag)
		local r = world({ players = 3 })
		local p, row = r.players[1], { mag = mag, str = 99 }
		if mag then r.K.HeldRow = function(q) return q == p and row or { mag = 1 } end end
		local e = enemy(r, { pos = V(200 * CM, 0, 0) })
		tick(r, 5)
		p:SetKS_cast_latch(BLIZZARD)
		for _ = 1, 120 do
			tick(r)
			if #logs(r, "SPELL spawn") > 0 then row.mag = 50 end -- a pick while it flies
		end
		check.eq(#e.hits, 1)
		p.health, p.maxhealth = 5, 500
		row.mag = mag
		p.nw2.kh2sora_mp = 100
		r.K.MPFill(p, "test")
		cast(r, p, CURE)
		return e.hits[1].Damage, p.health - 5
	end
	local d1, h1 = dmg(nil)
	check.eq(h1, 28)
	local d2, h2 = dmg(1)
	check.eq(d2, d1); check.eq(h2, h1)
	local d3, h3 = dmg(6)
	check.eq(d3 > d1, true, d1 .. " -> " .. d3); check.eq(h3 > h1, true)
end)

check.run("a Shadow Flare orb (no NPC, a health of 0): Fire, Blizzard and Thunder send it away through the spells' own way, once; no damage of GMod's", function()
	for _, c in ipairs({ { FIRE, V(60, 0, 36) }, { BLIZZARD, V(200 * CM, 0, 100 * CM) }, { THUNDER, V(60, 0, 36) } }) do
		local r = world()
		r.K.SoundSrv.hit = nil
		local o = require("lib.orb_real")(r)(c[2])
		tick(r, 5)
		cast(r, r.players[1], c[1], 110)
		check.eq(o.n, 1, "spell " .. c[1]); check.eq(#o.hits, 0); check.eq(#logs(r, "ERROR"), 0)
	end
end)
