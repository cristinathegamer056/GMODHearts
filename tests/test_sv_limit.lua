-- Limit Form in the glue (limit task 9): the real sh_move / sh_limit / sv_drive / sv_mp / sv_limit / sv_combat under tests/lib/move_harness.lua:
-- MP, the queue, refunds, projectile hits, 3+ players, and the same moves predicted on a late client. Data: tests/fixtures.
local check = require("lib.check")
local H = require("lib.move_harness")
local Limit = require("kh2sora.core.limit")
local MM = require("kh2sora.core.movemath")
local V, IN = H.Vector, H.IN
local lim, root = require("fixtures.limit_ref"), require("fixtures.root_ref")
local function atk(power, drain) return { power = power, drain = drain, react = 3, ks1 = 100, ks2 = 0, stat = 0, drive = 1, type = 1, effect = 1, sound = 1 } end
local combat = { ptya = lim.combat.ptya, motion = lim.combat.motion,
	atkp = { [162] = { power = 0, react = 0, ks1 = 0, ks2 = 0, type = 2 }, [1862] = atk(65), [1866] = atk(200, 8), [1867] = atk(500, 8), [1878] = atk(100) } }
local seg = {}
for g = 0, 54 do seg[g] = { 0, 80, 20, 0, 80, 120 } end
local seq = {}
for k in pairs(combat.motion) do seq[k] = k end
local GEN = { ["kh2sora/gen/combat.lua"] = combat, ["kh2sora/gen/rootmotion.lua"] = root, ["kh2sora/gen/blade.lua"] = {},
	["kh2sora/gen/forms.lua"] = { limit = { seq = seq } }, ["kh2sora/gen/limit_combat.lua"] = combat, ["kh2sora/gen/limit_rootmotion.lua"] = lim.root,
	["kh2sora/gen/limit_blade.lua"] = { r = { k401 = { win = { { 4, 27, 162, 1, 0 }, { 4, 27, 1878, 1, 100 } }, seg = seg } } } }

local function world(o)
	o = o or {}
	local cv = { kh2sora_feature_drive = 1, kh2sora_feature_limit = 1, kh2sora_limit_level = 1, kh2sora_feature_combat = 1, kh2sora_feature_lockon = 1,
		kh2sora_feature_roll = 1, kh2sora_feature_guard = 1, kh2sora_mp_max = 100, kh2sora_hp_scale = 1, kh2sora_pvp = 0, kh2sora_debug_move = 1,
		kh2sora_drive_max = 9, kh2sora_debug_combat = 1 }
	for k, v in pairs(o.cv or {}) do cv[k] = v end
	local r = H.realm({ server = not o.client, cvars = cv, gen = o.gen or GEN, tick = o.tick })
	local K = r.env.KH2Sora
	r.env.include("kh2sora/sh_limit.lua")
	r.K, r.all, r.near, r.players = K, {}, {}, {}
	if not o.client then
		K.ReactStart = function() return "push" end
		K.DuelCanHit = function(a, b) return r.duel ~= nil and r.duel(a, b) or false end
		K.DuelHitBegin, K.DuelHitEnd = function() end, function() end
		K.TargetRow = function(p, e)
			if e == p or (e.IsNPC and not e:IsNPC() and not (e.sora ~= nil and (tonumber(r.cv.kh2sora_pvp) or 0) ~= 0)) then return nil end
			local c = MM.from_gmod(e.pos.x, e.pos.y, e.pos.z + 36)
			return { id = e:EntIndex(), x = c.x, y = c.y, z = c.z, alive = e.alive ~= false, ent = e }
		end
		K.IsFriendly = function(_, e) return e.friend == true end
		K.AnimPick = r.loco.AnimPick
		for _, f in ipairs({ "sv_mp", "sv_drive", "sv_limit", "sv_combat" }) do r.env.include("kh2sora/" .. f .. ".lua") end
	end
	for i = 1, o.players or 1 do
		local p = H.player(r.env, "p" .. i)
		p.index, p.pos = i, V(0, (i - 1) * 4000, 0)
		r.players[i], r.all[i], r.near[i] = p, p, p
	end
	return r
end
local function tick(r, n, c)
	for _ = 1, n or 1 do
		local at = r.n + 1
		for i, p in ipairs(r.all) do
			r.ply = p
			r:cmd({ n = at, keys = c and (c.who == nil or c.who == i) and c.keys or 0 })
			if r.hooks["FinishMove/kh2sora_combat"] then r.hooks["FinishMove/kh2sora_combat"](p) end
		end
		r:frame()
	end
end
local function logs(r, pat)
	local out = {}
	for _, l in ipairs(r.logs) do if l:find(pat) then out[#out + 1] = l end end
	return out
end
local function enter(r, p)
	r.K.DriveFill(p, 900)
	check.eq(r.K.DriveRequest(p, 1, 3, "t"), true, "drive")
	for _ = 1, 200 do
		if p:GetKS_form() == 3 and p:GetMode() == r.loco.AnimPick.mode_id("idle") then break end
		tick(r)
	end
	check.eq(p:GetKS_form(), 3)
end
local function ask(r, p, key) return r.K.DriveRequest(p, 3, Limit.id_of(key), "t") end
local function atkOf(p) return r and nil or require("kh2sora.core.attack").motion_name(p:GetKS_atk()) end
local function to(r, p, name, gfr, n)
	for _ = 1, n or 400 do
		if atkOf(p) == name and p:GetModeGFR() >= gfr then return true end
		tick(r)
	end
	return false
end
local function enemy(r, o)
	local e = H.ent(o)
	r.near[#r.near + 1] = e
	return e
end

check.run("pay at the request, the pool is full at the form's entry", function()
	local r = world()
	local p = r.players[1]
	tick(r, 5); r.K.MPSet(p, 10); enter(r, p)
	check.eq(p.nw2.kh2sora_mp, 100, "filled")
	check.eq(ask(r, p, "sonic_rave"), true); check.eq(p.nw2.kh2sora_mp, 40)
	tick(r, 4)
	check.eq(atkOf(p), "k400"); check.eq(#logs(r, "LIMIT start ply=1 cmd=sonic_rave"), 1)
	local ok, why = ask(r, p, "ragnarok"); check.eq(ok, false); check.eq(why, "limit")
	check.eq(p.nw2.kh2sora_mp, 40, "nothing more")
	for i = 1, 5 do
		check.eq(to(r, p, "k401", 20), true)
		p:SetKS_rc_latch(true); tick(r, 3)
		check.eq(#logs(r, "LIMIT press ply=1 cmd=699"), i)
	end
	to(r, p, "k401", 20); tick(r, 1, { keys = IN.GRENADE1 }); tick(r, 2)
	check.eq(atkOf(p), "k402", "the command's key"); check.eq(#logs(r, "cmd=700 name=Finish"), 1)
	tick(r, 200)
	check.eq(#logs(r, "LIMIT end ply=1 why=done"), 1); check.eq(p:GetKS_rc_latch(), false)
end)

check.run("below the cost: usable, MP 0, the charge stands still in the Limit, then refuses the next", function()
	local r = world()
	local p = r.players[1]
	tick(r, 5); enter(r, p); r.K.MPSet(p, 30)
	check.eq(ask(r, p, "strike_raid"), true); check.eq(p.nw2.kh2sora_mp, 0)
	local ch = r.K.MPOf(p).charge
	check.eq(ch > 0, true)
	to(r, p, "k421", 10); check.eq(r.K.MPOf(p).charge, ch, "paused")
	tick(r, 300)
	check.eq(r.K.MPOf(p).charge < ch, true)
	local ok, why = ask(r, p, "strike_raid"); check.eq(ok, false); check.eq(why, "charge")
end)

check.run("refunds: refused by the step, the queue dropped by a death", function()
	local r = world()
	local p = r.players[1]
	tick(r, 5); enter(r, p)
	ask(r, p, "ars_arcanum"); check.eq(p.nw2.kh2sora_mp, 25)
	p:SetMode(r.loco.AnimPick.mode_id("fall")); p:SetKS_w_on_ground(false); p:SetKS_w_got(-5); p:SetKS_w_req(-5)
	tick(r, 4)
	check.eq(#logs(r, "LIMIT refused ply=1 why=air"), 1); check.eq(p.nw2.kh2sora_mp, 100)
	tick(r, 60)
	r.env.RealTime = function() return r.time + 50 end
	check.eq(ask(r, p, "ars_arcanum"), true); check.eq(p.nw2.kh2sora_mp, 25)
	p:SetKS_drive_done(p:GetDriveSeq())
	tick(r, 1); check.eq(p.nw2.kh2sora_mp, 100); check.eq(#logs(r, "LIMIT start"), 0)
end)

check.run("requests refused: form, feature, Keyblade, data, not Sora", function()
	local r = world()
	local p = r.players[1]
	tick(r, 5)
	local function why(key) r.time = r.time + 5 r.env.RealTime = function() return r.time end return select(2, ask(r, p, key)) end
	check.eq(why("sonic_rave"), "noform")
	enter(r, p)
	p.keyblade = false; check.eq(why("sonic_rave"), "weapon"); p.keyblade = true
	r.K.FormData[3] = false; check.eq(why("sonic_rave"), "nodata"); r.K.FormData[3] = true
	r.cv.kh2sora_feature_limit = 0; check.eq(why("sonic_rave"), "off")
	check.eq(p.nw2.kh2sora_mp, 100)
	tick(r, 3); check.eq(p:GetKS_form(), 0, "the form ends with its feature")
	p.sora = false; check.eq(why("sonic_rave"), "notsora")
end)

check.run("Strike Raid: each target once a throw; friend, dead, bystander players never", function()
	local r = world({ players = 4 })
	local p = r.players[1]
	local a, b = enemy(r, { pos = V(200, 20, 0), index = 50 }), enemy(r, { pos = V(350, -30, 0), index = 51 })
	local friend, dead = enemy(r, { pos = V(250, 0, 0), friend = true, index = 52 }), enemy(r, { pos = V(260, 0, 0), alive = false, index = 53 })
	tick(r, 5); enter(r, p)
	r.players[2].pos = V(300, 0, 0)
	local y = p:GetYaw()
	check.eq(ask(r, p, "strike_raid"), true)
	to(r, p, "k423", 4)
	check.eq(#logs(r, "LSHOT spawn ply=1 kind=raid n=1"), 1); check.eq(#logs(r, "LSHOT end ply=1 kind=raid why=caught gfr=4%d hits=2"), 1)
	check.eq(#a.hits, 1, "yaw " .. y); check.eq(#b.hits, 1); check.eq(#friend.hits + #dead.hits, 0)
	check.eq(r.players[2].hits, nil, "no pvp"); check.eq(a.hits[1].DamageType, 128)
	p:SetKS_rc_latch(true); to(r, p, "k421", 30); to(r, p, "k423", 4)
	check.eq(#a.hits, 2, "the next throw again")
	r.cv.kh2sora_pvp = 1
	r.players[2]:SetStepPos(V(300, 0, 0)); r.players[2]:SetStepPrev(V(300, 0, 0)); r.players[2]:SetDrawPos(V(300, 0, 0)); r.players[2].pos = V(300, 0, 0)
	p:SetKS_rc_latch(true); to(r, p, "k421", 30); to(r, p, "k423", 4)
	check.eq(#(r.players[2].hits or {}), 1, "pvp")
	local seen -- attack Type 1 (DATA atkp 1866): told to sv_hurt.lua as a spell's, with the Keyblade's own volume
	r.players[2].guard = function() seen = r.K.GuardCombo end
	p:SetKS_rc_latch(true); to(r, p, "k421", 30); to(r, p, "k423", 4)
	check.eq(seen and seen.spell, true, "no Guard stops it"); check.eq(seen.vol.r, seen.vol.h); check.eq(seen.vol.r > 0, true)
end)

check.run("two Soras' Ragnaroks on one NPC: 25 shots each, at most one hit a shot, nothing lost", function()
	local r = world({ players = 3 })
	local e = enemy(r, { pos = V(270, 50, 20), index = 60 })
	tick(r, 5)
	for i = 1, 2 do
		enter(r, r.players[i])
		local p = r.players[i]
		p:SetStepPos(V(0, i * 100, 0)); p:SetStepPrev(V(0, i * 100, 0)); p:SetDrawPos(V(0, i * 100, 0)); p.pos = V(0, i * 100, 0)
		check.eq(ask(r, p, "ragnarok"), true)
		p.GetAutoTarget = function() return e end
	end
	for i = 1, 2 do
		check.eq(to(r, r.players[i], "k435", 83), true)
		for j = 1, 2 do r.players[j]:SetKS_rc_latch(true) end
		tick(r, 3)
		if #logs(r, "LIMIT press") == 2 then break end
	end
	check.eq(#logs(r, "LIMIT press ply=%d cmd=686 name=Giga Impact"), 2)
	tick(r, 400)
	check.eq(#logs(r, "LSHOT spawn ply=%d kind=shot n=25"), 2); check.eq(#logs(r, "LSHOT end ply=%d kind=shot"), 2)
	local n = 0 -- (some shots circle a near target until their life ends: KH2's own turn rate)
	for _, l in ipairs(logs(r, "LSHOT end")) do n = n + tonumber(l:match("hits=(%d+)")) end
	check.eq(#e.hits, n)
	check.eq(n >= 35 and n <= 50, true, "hits " .. #e.hits .. " " .. table.concat(logs(r, "LSHOT end"), "; "))
end)

check.run("cut: feature off, death, become, the thrower leaves in the middle of a throw", function()
	for _, c in ipairs({ "off", "death", "become", "leave", "noclip" }) do
		local r = world({ players = 3 })
		local p = r.players[2]
		tick(r, 5); enter(r, p)
		ask(r, p, "strike_raid"); to(r, p, "k421", 20)
		check.eq(#logs(r, "LSHOT spawn ply=2"), 1)
		r.time = r.time + 5; r.env.RealTime = function() return r.time end
		check.eq(select(2, r.K.DriveRequest(p, 2, 0, "t")), "busy", "no Revert from the menu in a Limit")
		if c == "off" then r.cv.kh2sora_feature_limit = 0
		elseif c == "death" then p.alive = false
		elseif c == "become" then p.sora = false
		elseif c == "noclip" then p.movetype = 8
		else p.valid = false; table.remove(r.all, 2) end
		tick(r, 6)
		if c ~= "leave" then
			check.eq(#logs(r, "LSHOT end ply=2 kind=raid why=cut"), 1, c)
			check.eq(#logs(r, "LIMIT end ply=2 why=" .. ({ off = "off", death = "death", become = "become", noclip = "reset" })[c]), 1, c)
		end
		tick(r, 100)
	end
end)

check.run("Sonic Rave's blade hits although the Power-0 deflect window comes first", function()
	local r = world()
	local p = r.players[1]
	local e = enemy(r, { pos = V(120, 0, 0) })
	tick(r, 5); enter(r, p)
	ask(r, p, "sonic_rave"); to(r, p, "k401", 40)
	r = world({ players = 2 }); p = r.players[1]; local q = r.players[2]
	tick(r, 5); enter(r, p)
	r.cv.kh2sora_pvp = 1
	q:SetStepPos(V(120, 0, 0)); q:SetStepPrev(V(120, 0, 0)); q:SetDrawPos(V(120, 0, 0)); q.pos = V(120, 0, 0)
	local combo; q.guard = function() combo = r.K.GuardCombo end
	ask(r, p, "sonic_rave"); to(r, p, "k401", 40)
	check.eq(combo.magic, true, "atkp 1878 is Type 1"); check.eq(combo.spell, nil, "but a Keyblade's: the bubble repels him")
	check.eq(#e.hits, 1); check.eq(#logs(r, "HIT .*atkp=1878"), 1)
end)

check.run("a late client predicts the same chain", function()
	local s, c = world(), world({ client = true })
	local p = s.players[1]
	tick(s, 5); enter(s, p)
	ask(s, p, "ragnarok")
	c.all = { c.players[1] }; c.ply = c.players[1]
	s.ply = p; c:wire(s) -- the snapshot the client predicts 160 commands from
	local keys = {}
	for i = 1, 160 do keys[i] = i % 40 == 37 and IN.GRENADE1 or 0 end
	for i = 1, 160 do
		s.ply = p; local a = s:cmd({ keys = keys[i] })
		local b = c:cmd({ keys = keys[i] })
		check.eq(#a, #b)
		for j = 1, #a do
			check.eq(a[j].mode, b[j].mode, "cmd " .. i); check.eq(a[j].atk, b[j].atk, "cmd " .. i); check.eq(a[j].gfr, b[j].gfr)
			check.near(a[j].yaw, b[j].yaw, 1e-9)
		end
		check.near((p.pos - c.ply.pos):Length(), 0, 1e-6)
		if i % 25 == 0 then s.ply = p; c:wire(s) end
	end
	check.eq(#logs(c, "LIMIT pred start cmd=ragnarok"), 1)
end)

check.run("feature off: nothing, and the press is not kept", function()
	local r = world({ cv = { kh2sora_feature_limit = 0 } })
	local p = r.players[1]
	tick(r, 5)
	r.K.DriveFill(p, 900)
	check.eq(select(2, r.K.DriveRequest(p, 1, 3, "t")), "off"); check.eq(r.K.MPOf(p), nil); check.eq(p.nw2.kh2sora_mp, nil)
	tick(r, 5, { keys = IN.GRENADE1 }); check.eq(p:GetKS_rc_latch(), false)
end)

local function ragnarok(r, p, cmd, e)
	ask(r, p, "ragnarok")
	if e then p.GetAutoTarget = function() return e end end
	check.eq(to(r, p, "k435", cmd == 686 and 83 or 45), true)
	for _ = 1, 20 do
		p:SetKS_rc_latch(true); tick(r, 1)
		if #logs(r, "LIMIT press ply=%d+ cmd=" .. cmd) > 0 then break end
	end
	check.eq(#logs(r, "LIMIT press ply=%d+ cmd=" .. cmd) > 0, true)
	tick(r, 6)
end

check.run("a Limit lives until its last shot is gone: no new one, MP Charge waits; a hit does not stop them", function()
	local r = world({ players = 3 })
	local p = r.players[1]
	tick(r, 5); enter(r, p); r.K.MPSet(p, 30)
	ragnarok(r, p, 684)
	local ch = r.K.MPOf(p).charge
	check.eq(ch > 0, true)
	for _ = 1, 400 do if not Limit.MODES[r.loco.AnimPick.mode_name(p:GetMode()) or ""] then break end tick(r) end
	check.eq(#logs(r, "LSHOT end"), 0, "still in the air"); check.eq(#logs(r, "LIMIT end"), 0); check.eq(r.K.MPOf(p).charge, ch, "paused")
	p:SetMode(r.loco.AnimPick.mode_id("flinch")); p:SetKS_atk(0)
	r.time = r.time + 5; r.env.RealTime = function() return r.time end
	r.K.MPSet(p, 100); r.K.MPOf(p).charge = 0
	check.eq(select(2, ask(r, p, "sonic_rave")), "limit")
	tick(r, 2); check.eq(#logs(r, "LSHOT end"), 0, "a hit is no end")
	tick(r, 260)
	check.eq(#logs(r, "LSHOT end ply=1 kind=shot why=life"), 1); check.eq(#logs(r, "LIMIT end ply=1 why="), 1)
end)

check.run("shots end on Revert, death, become, feature off, leaving", function()
	for _, c in ipairs({ "revert", "death", "become", "off", "leave" }) do
		local r = world({ players = 3 })
		local p = r.players[2]
		tick(r, 5); enter(r, p); ragnarok(r, p, 684); tick(r, 80)
		check.eq(#logs(r, "LSHOT end"), 0, c)
		if c == "revert" then p:SetKS_form(0) elseif c == "death" then p.alive = false elseif c == "become" then p.sora = false
		elseif c == "off" then r.cv.kh2sora_feature_limit = 0 else p.valid = false; table.remove(r.all, 2) end
		tick(r, 6)
		if c ~= "leave" then check.eq(#logs(r, "LSHOT end ply=2 kind=shot why=cut"), 1, c); check.eq(#logs(r, "LIMIT end ply=2"), 1, c) end
		tick(r, 20)
	end
end)

check.run("25 shots spread over enemies in a ring, through a wall too, with one entity query a GFR", function()
	local r = world({ players = 3 })
	local p = r.players[1]
	tick(r, 5); enter(r, p)
	local es = {}
	for i = 1, 6 do local a = i * math.pi / 3; es[i] = enemy(r, { pos = V(180 * math.cos(a), 180 * math.sin(a), 0), index = 60 + i }) end
	ragnarok(r, p, 686, es[2])
	r.env.util.TraceLine = function(t) return { Hit = true, StartSolid = false, HitPos = t.start, HitNormal = V(0, 0, 1), Fraction = 0 } end
	local n, find = 0, r.env.ents.FindInSphere
	r.env.ents.FindInSphere = function(...) n = n + 1 return find(...) end
	for _ = 1, 10 do r.time = r.time + r.tick; r.hooks["Tick/kh2sora_limit"]() end
	check.eq(n > 0 and n <= 10, true, "queries " .. n)
	for _ = 1, 230 do r.time = r.time + r.tick; r.hooks["Tick/kh2sora_limit"]() end
	local hit, total = 0, 0
	for i = 1, 6 do hit = hit + (#es[i].hits > 0 and 1 or 0); total = total + #es[i].hits end
	check.eq(hit >= 5, true, "enemies hit: " .. hit); check.eq(total >= 18, true, "total " .. total); check.eq(#es[2].hits < total / 2, true)
end)

check.run("HpDrain: Limit's hits heal him, as Cure does (KH2 HP x kh2sora_hp_scale), never over the maximum, not from props", function()
	local r = world({ cv = { kh2sora_hp_scale = 2 } })
	local p = r.players[1]
	enemy(r, { pos = V(200, 20, 0), index = 50 }); enemy(r, { pos = V(350, -30, 0), index = 51 }); enemy(r, { pos = V(260, 0, 0), kind = "prop", index = 52 })
	tick(r, 5); enter(r, p)
	p.maxhealth, p.health = 100, 10
	check.eq(ask(r, p, "strike_raid"), true); to(r, p, "k423", 4)
	check.eq(p.health, 10 + 2 * 8 * 2); check.eq(#logs(r, "DRAIN ply=1 atkp=1866 add=16"), 2)
	p.health = 95; p:SetKS_rc_latch(true); to(r, p, "k421", 30); to(r, p, "k423", 4); check.eq(p.health, 100)
	p.health = 150; p:SetKS_rc_latch(true); to(r, p, "k421", 30); to(r, p, "k423", 4); check.eq(p.health, 150, "never down")
end)

check.run("HpDrain: nothing for a hit that a Guard blocked or his i-frames refused", function()
	local r = world({ players = 2, cv = { kh2sora_pvp = 1 } })
	local p, q = r.players[1], r.players[2]
	tick(r, 5); enter(r, p)
	p.maxhealth, p.health = 100, 10
	local mark
	q.TakeDamageInfo = function() if mark then r.K.GuardCombo[mark] = mark == "blocked" and "window" or true end end
	local function hit()
		return r.K.LimitShotHit(p, { ent = q, kind = "player", atkp = 1866, swing = 1, pos = V(0, 0, 40), at = V(0, 0, 40), dir = V(1, 0, 0), yaw = 0 })
	end
	mark = "blocked"; check.eq(hit(), "blocked"); check.eq(p.health, 10)
	mark = "refused"; hit(); check.eq(p.health, 10, "refused"); check.eq(#logs(r, "DRAIN"), 0)
	mark = nil; hit(); check.eq(p.health, 18)
end)

check.run("a body ellipsoid keeps its half height in GMod units: wide, not high", function() -- Zantetsuken's shape (r 750, h 300, 250 up)
	local gen = {}
	for k, v in pairs(GEN) do gen[k] = v end
	gen["kh2sora/gen/limit_blade.lua"] = { r = { k401 = { win = { { 4, 27, 1878, 20, 100, r = 750, h = 300, up = 250 } }, seg = seg } } }
	local r = world({ gen = gen })
	local p = r.players[1]
	tick(r, 5); enter(r, p)
	ask(r, p, "sonic_rave"); to(r, p, "k401", 1)
	local side = enemy(r, { pos = V(p.pos.x, p.pos.y + 240, 60), index = 70 })
	local high = enemy(r, { pos = V(p.pos.x, p.pos.y, 270), index = 71 })
	to(r, p, "k401", 8)
	check.eq(#side.hits, 1, "610 cm to the side"); check.eq(#high.hits, 0, "686 cm up: inside r, outside h")
end)

check.run("a stalled client: the throw ends at its motion's length, the NO_HIT frames with it", function()
	local r = world({ players = 3 })
	local p = r.players[2]
	tick(r, 5); enter(r, p)
	ask(r, p, "strike_raid"); to(r, p, "k421", 20)
	check.eq(p:GetKS_iframes() > 0, true); check.eq(r.K.LimitStale(p), false)
	local gfr = p:GetModeGFR()
	local due = (52 - gfr) / 60 -- s until the motion is over on the server's clock; then 0.1 s of grace for jitter
	local at
	for i = 1, 90 do
		r.n = r.n + 1; r.time = r.time + r.tick; r:frame()
		if not at and r.K.LimitStale(p) then at = i * r.tick end
	end
	check.eq(at ~= nil and at > due + 0.07 and at < due + 0.16, true, "due " .. due .. " at " .. tostring(at))
	check.eq(#logs(r, "LSHOT end"), 1)
	check.eq(#logs(r, "LSHOT end ply=2 kind=raid why=caught gfr=44"), 1); check.eq(r.K.LimitStale(p), true)
	check.eq(r.K.LimitStale(r.players[1]), false)
	tick(r, 3); to(r, p, "k423", 2); check.eq(p:GetKS_iframes(), 0)
end)

check.run("Strike Raid hits a boss on his balls, not on his box; the ball's number goes to the hit's message", function()
	-- (bossodd work round 3) a boss: the balls on his bones (sv_boss.lua BossTarget), found by name when his box is out of the search
	local function boss(r, at)
		local b = require("lib.boss_stub").new(V, { pos = V(100, 0, 0) })
		r.took, r.at = {}, at
		r.K.BossCanHit = function() return true end
		r.K.BossTakeHit = function(e, p, _, _, _, _, ball) r.took[#r.took + 1] = p; check.eq(ball, 1, "the ball he was hit on") end
		r.K.BossNear = function(_, l) l[#l + 1] = b return l end
		r.K.BossTarget = function(t, kh)
			t.at = { { x = r.at.x, y = r.at.y, z = r.at.z, r = 10 }, place = V(100, 0, 0) }
			t.balls = { { pos = kh(r.at), r = 25.4 } }
			return t
		end
		return b
	end
	for _, c in ipairs({ { V(200, 0, 50), 1 }, { V(200, 400, 50), 0 } }) do
		local r = world({ players = 3 })
		boss(r, c[1])
		local rel
		r.K.SoundSrv = { hit = function(_, _, _, _, _, _, _, _, v, ball) rel = { v, ball } end }
		local p = r.players[1]
		tick(r, 5); enter(r, p); r.took = {}
		check.eq(ask(r, p, "strike_raid"), true); to(r, p, "k423", 4)
		check.eq(#r.took, c[2]); check.eq(rel and rel[2], c[2] == 1 and 1 or nil)
	end
end)

check.run("a Shadow Flare orb (a health of 0): the thrown Keyblade and Ragnarok's shots send it away through the Limit's own way, once", function()
	for _, c in ipairs({ { "strike_raid", V(200, 20, 36) }, { "ragnarok", V(270, 50, 56) } }) do
		local r = world()
		local o = require("lib.orb_real")(r)(c[2])
		local p = r.players[1]
		tick(r, 5); enter(r, p)
		if c[1] == "ragnarok" then ragnarok(r, p, 686, o) else check.eq(ask(r, p, c[1]), true) end
		tick(r, 400)
		check.eq(o.n, 1, c[1]); check.eq(#o.hits, 0); check.eq(#logs(r, "ERROR"), 0)
	end
end)

check.run("Ragnarok's shots seek an orb in their reach too, whether or not the engine's sphere has it (it is not solid); no farther than that", function()
	local r = world()
	local put = require("lib.orb_real")(r)
	local o, far = put(V(100, 0, 36), 70), put(V(9000, 0, 36), 71)
	r.near = {}
	for _, e in ipairs({ o, far }) do r.K.Orbs[e] = true end
	r.K.TargetRow = function(_, e) return { id = e:EntIndex(), x = 0, y = 0, z = 0, alive = true } end
	local shot = { { kind = "shot", pos = { x = 0, y = 90, z = 0 } } }
	local c = r.K.LimitCtx(r.players[1], "limit", 3, nil, 1, shot)
	check.eq(#c.cands, 1); check.eq(c.cands[1].key, 70)
	r.near = { o }; check.eq(#r.K.LimitCtx(r.players[1], "limit", 3, nil, 1, shot).cands, 1, "once")
end)
