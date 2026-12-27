-- Magic on the server (magic task 8): a cast's voice, the MP payment at the cast frame, the spell objects (Fire / Blizzard / Thunder), their
-- hits, Cure's heal, and the NW2 ring the clients draw from. The cast itself is core/loco.lua's mode `cast`; the objects' rules:
-- core/spells.lua. Off (nothing is called, written or logged) while kh2sora_feature_magic is 0.
--   KH2Sora.MagicStep(ply, s, pos, level, target)   sh_move.lua, after each Loco step with the feature on; pos = his feet after the step,
--       target = the lock target, else the auto target (nil / NULL = none)
--     ev.cast_start: the target is kept from the press (EXE); only its place is read later. The voice goes out.
--     ev.cast_shot: first every reason to send nothing (MP Charge, no object), only then the MP (EXE ->
--       EXE: paid at the cast frame, so a cast cut before it costs nothing), then the object.
--   Objects: live[ply] = list. Stepped in the Tick hook by whole GFR of game time (60 a second). Targets = sv_combat.lua's rule
--     (KH2Sora.HitKind: NPCs, NextBots, props, players by pvp / duel; never the caster, a party member or a dead one).
--     Every object has its own hit timers (Spells.take), so two casters, or two spells of one, do not take each other's hits away.
--     No Guard blocks a spell or throws it back (EXE, core/guard.lua); the 80 invulnerable frames refuse the hit and the shard
--     flies on; the Aerial Recovery bubble (a Type 3 attack) ends it (EXE, DATA BLIZZARD_n.mag).
--   Clean-up: all of a player's objects and the kept target go when he leaves, dies, is not Sora, or the engine moves him
--     (Mode 0: noclip, vehicle, ladder, deep water; ours), and for everyone at feature 0. The Keyblade put away in the middle of a cast
--     changes nothing: the motion plays on, is paid and fires, as a swing does (D-MAG-6).
--   Ring: ply NW2String kh2sora_spell1..4 = Spells.pack (serial = a new one each time, so two in one tick are two slots).
--   Magic 2 (kh2sora_feature_magic2): Magnet's targets are held and moved by sv_magnet.lua while o.pull; the ones it only hits (players,
--     NextBots, big ones) take a plain hit with KH2's usual push (GUESS: its own reaction 5 is the pull). Reflect: KH2Sora.ReflectTake (asked
--     first by sv_hurt.lua, before any Guard) takes every hit away while the barrier is up; the count and the burst go out in the ring string.
--   KH2Sora.ReflectTake(ply, d) -> "block" | "void" | nil     d = { type, has_source, src_id }
--   Places (core/spells.lua, DATA / EXE): Blizzard leaves at the Keyblade's tip, Fire burns around his middle. Thunder aims at the target's
--     own point (EXE: its collision row type 3): a player's 70 cm over his feet as Sora's, another's middle of the box (GUESS).
--   Drive Forms (kh2sora_feature_formmagic; core/spells.lua has the rules): a spell keeps the form it was cast in. One payment per cast, at the
--     first shot (the stored cost is cleared, EXE); Final's Blizzard finisher sends four more for it, MP Charge or not. Magic = his
--     Keyblades' of that form (KH2Sora.HeldMagic). A shard or bolt that ends early goes into the ring string again (o.dirty). Magnet's second
--     attack (976) only hurts: a held target is not pushed. A Revert ends what hangs on the old Sora (Spells.bound), the rest goes on.
--   Cure (decided, 2026-12-26; D-MAG-8): at the shot, once: he and, with kh2sora_feature_curefriends 1, every friend in KH2's reach (core/spells.lua),
--     the same amount for each. Friends = a Mega item's (sh_items.lua ItemFriends: pvp, duels, boss fights, NPCs), without Anti Form,
--     spectators and who is beaten by a boss; a fighter in a boss fight only from another one of it. Curaga fills up everyone's health; kh2sora_curaga_full 0 = KH2's own amounts, where friends get half.
--     In a boss fight the Magic is his level's (KH2Sora.BossMagic).
--   net kh2sora_curefx (server -> who can see one of them): Float the server's time, UInt(2) level, UInt(6) n, n Entities: KH2's effect on
--     the healed friends (cl_magic.lua). SHOWN of them at most, all are healed
-- Logs, with the feature on: kh2sora: MAGIC cast ply=%d spell=%s lv=%d | MAGIC pay ply=%d cost=%d mp=%d charge=%d |
--   MAGIC lost ply=%d spell=%s why=charge|nodata|nopool | MAGIC heal ply=%d add=%d hp=%d (a friend: + " by=%d") | MAGIC ignite ent=%s |
--   SPELL spawn ply=%d slot=%d kind=%s serial=%d at=%.0f,%.0f,%.0f | SPELL end ply=%d kind=%s serial=%d why=done|wall|reflect|owner|cut
--   REFLECT block ply=%d count=%d type=%d src=%d | REFLECT void ply=%d type=%d (once per barrier and type) | REFLECT burst ply=%d tier=%d count=%d
--   in a form the "MAGIC cast" line ends with " form=%d shot=%d"
--   kh2sora_debug_move 1: CAST start ply=%d spell=%s motion=%s fin=%d air=%d lv=%d tgt=%s | CAST refused ply=%d why=%s |
--   CAST shot ply=%d spell=%s gfr=%d | CAST end ply=%d why=%s
if not SERVER then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Spells = need("kh2sora/core/spells.lua")
local Magic = Spells.Magic -- include() gives this file its own instance: the data is set on it here
local Damage = need("kh2sora/core/damage.lua")
local MP = need("kh2sora/core/mp.lua")
local Units = need("kh2sora/core/units.lua")
local M = need("kh2sora/core/movemath.lua")
local Params = need("kh2sora/core/params.lua")
local GFR_S = need("kh2sora/core/clock.lua").GFR_PER_SECOND
local NetEnd = need("kh2sora/core/netend.lua")

util.AddNetworkString("kh2sora_curefx")

KH2Sora.GenLoad:when("kh2sora/gen/magic.lua", { shared = true }, function(t) Magic.set_data(t) end)

local cvMagic = GetConVar("kh2sora_feature_magic")
local cvScale = GetConVar("kh2sora_hp_scale")
local cvFull, cvFriends = GetConVar("kh2sora_curaga_full"), GetConVar("kh2sora_feature_curefriends")
local cvDebug = GetConVar("kh2sora_debug_move")
local SHOWN = 32 -- healed friends whose effect is drawn, one Cure (ours: a map full of citizens)
local FLOOR_DOWN = 20000 -- u: how far below its point Thunder looks for the floor (any map)
local MARGIN = 16 -- u added to the entity query (as sv_combat.lua's)
local live = {} -- ply -> list of objects

local function on() return cvMagic ~= nil and cvMagic:GetBool() end
local function dbg(fmt, ...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(fmt, ...) end
end
local function kh(v) return M.from_gmod(v.x, v.y, v.z) end
local function gm(p) return Vector(M.to_gmod(p)) end

-- the map only: props are targets, not walls
local function line(a, b, ply)
	return KH2Sora.MapLine({ start = a, endpos = b, filter = KH2Sora.MapBrush }, ply)
end
local function wall(a, b, ply) return line(gm(a), gm(b), ply).Hit end
local function ground(p, up, ply)
	local a = gm({ x = p.x, y = p.y + up, z = p.z })
	local tr = line(a, a - Vector(0, 0, FLOOR_DOWN), ply)
	if not tr.Hit or tr.StartSolid then return nil end
	return kh(tr.HitPos).y
end

-- the two for ply's spells (on Twilight Town's plain floor its ground does not count for him)
local function mapFor(ply)
	if not KH2Sora.TownPlain(ply) then return wall, ground end
	return function(a, b) return wall(a, b, ply) end, function(p, up) return ground(p, up, ply) end
end

local function write(ply, slot, o)
	ply:SetNW2String("kh2sora_spell" .. slot, Spells.pack(o, o.t0))
end

local function ended(ply, o)
	if o.kind == "magnet" then KH2Sora.MagnetEnd(o, o.why == "done" and "done" or "owner") end
	local ring = ply.kh2sora_spells
	if o.why ~= "done" and ring and ring[o.slot] == o then write(ply, o.slot, o) end
	KH2Sora.Log("SPELL end ply=%d kind=%s serial=%d why=%s", ply:EntIndex(), o.kind, o.serial, tostring(o.why))
end

local function dropAll(ply)
	local list = live[ply]
	live[ply] = nil
	if not IsValid(ply) then
		for _, o in ipairs(list or {}) do
			if o.kind == "magnet" then KH2Sora.MagnetEnd(o, "owner") end
		end
		return
	end
	ply.kh2sora_cast = nil
	for _, o in ipairs(list or {}) do
		o.done, o.why = true, "cut"
		ended(ply, o)
	end
end

-- ---------------------------------------------------------------- the cast (from the mover)
-- the held Keyblade's Magic stat (keyblades off: the Kingdom Key's), read when the spell goes out
local function keyMag(ply, form)
	if form and KH2Sora.HeldMagic then return KH2Sora.HeldMagic(ply, form) end
	return KH2Sora.HeldRow and KH2Sora.HeldRow(ply).mag or nil
end
local function heal(ent, add, by)
	local hp = ent:Health()
	local to = Spells.cured(hp, ent:GetMaxHealth(), add)
	ent:SetHealth(to)
	KH2Sora.Log("MAGIC heal ply=%d add=%d hp=%d%s", ent:EntIndex(), to - hp, to, by and " by=" .. by:EntIndex() or "")
end

local function healable(by, e)
	if not e:IsPlayer() then return true end
	if e:GetObserverMode() ~= OBS_MODE_NONE then return false end
	if KH2Sora.InAnti and KH2Sora.InAnti(e) or KH2Sora.DownT0 and KH2Sora.DownT0(e) > 0 then return false end
	return not (KH2Sora.InBossFight and KH2Sora.InBossFight(e)) or KH2Sora.BossFriends(by, e) -- (no help from outside the ring)
end

local function showCured(list, lv)
	local to, n = RecipientFilter(), math.min(#list, SHOWN)
	net.Start("kh2sora_curefx")
	net.WriteFloat(CurTime())
	net.WriteUInt(lv, 2)
	net.WriteUInt(n, 6)
	for i = 1, n do
		net.WriteEntity(list[i])
		to:AddPVS(list[i]:WorldSpaceCenter())
	end
	NetEnd.to(to)
end

local function cure(ply, o, pos)
	local ours = cvFull ~= nil and cvFull:GetBool()
	local mag = Damage.sora_mag(keyMag(ply, o.form), KH2Sora.BossMagic and KH2Sora.BossMagic(ply))
	local function amount(friend) -- nil = full
		if ours and o.lv == 3 then return nil end
		return Damage.to_gmod(Spells.heal(o.lv, mag, o.form, friend and not ours), cvScale and cvScale:GetFloat() or 1)
	end
	local near = {}
	if cvFriends and cvFriends:GetBool() and KH2Sora.ItemFriends then
		for _, e in ipairs(KH2Sora.ItemFriends(ply)) do
			if Spells.cure_reaches(o.row, pos, kh(e:GetPos())) and healable(ply, e) then near[#near + 1] = e end
		end
	end
	heal(ply, amount(false))
	if #near == 0 then return end
	for _, e in ipairs(near) do heal(e, amount(true), ply) end
	showCured(near, o.lv)
end

local Actor = include("kh2sora/core/actor.lua")
local function aimPoint(ent)
	if Actor.boss(ent) then return kh(Actor.point_now(ent)) end
	if ent:IsPlayer() then
		local p = kh(ent:GetPos())
		p.y = p.y + Params.soraPartUp.value
		return p
	end
	local mn, mx = ent:WorldSpaceAABB()
	return kh((mn + mx) * 0.5)
end

local function shot(ply, s, pos, e)
	local cast = ply.kh2sora_cast
	ply.kh2sora_cast = nil
	if e.form and cast and cast.swing == s.swing then -- a cast with more shots to come, paid or lost with the first
		local all = Magic.cast_frames(e.motion, e.form)
		if all and e.shot < #all then ply.kh2sora_cast = cast end
	end
	if e.shot and e.shot > 1 and not (cast and cast.swing == s.swing and cast.paid) then return end
	local function lost(why) KH2Sora.Log("MAGIC lost ply=%d spell=%s why=%s", ply:EntIndex(), e.spell, why) end
	local pool = KH2Sora.MPOf(ply)
	local cost = Magic.cost(e.spell)
	if not pool then return lost("nopool") end
	local again = e.form ~= nil and e.shot > 1
	if MP.charging(pool) and not again then return lost("charge") end -- (the client's value is late; a Limit can start one during the cast)
	local wall, ground = mapFor(ply)
	local p = kh(pos)
	local at = { pos = p, yaw = s.yaw, air = e.air, form = e.form, shot = e.shot }
	local tgt = cast and cast.swing == s.swing and cast.target or nil
	if not IsValid(tgt) then tgt = nil end
	if e.form and e.spell == "blizzard" then
		at.pos, at.pos2 = Spells.blizzard_tips(p, s.yaw, e.motion, e.f, e.form, wall)
		at.target = e.form == 2 and e.fin and tgt and tgt:EntIndex() or nil -- (Wisdom's homing shards: the clients follow them)
	elseif e.form and e.spell == "thunder" then
		at.points = Spells.thunder_points(p, s.yaw, tgt and aimPoint(tgt) or nil, e.lv, e.fin, e.form, ground, math.random)
		at.pos, at.air = at.points[1].pos, at.points[1].air
	elseif e.spell == "blizzard" then
		at.pos = Spells.blizzard_point(p, s.yaw, e.motion, wall)
	elseif e.spell == "thunder" then
		at.pos, at.air = Spells.thunder_point(p, s.yaw, tgt and aimPoint(tgt) or nil, e.lv, ground)
	elseif e.spell == "magnet" then
		local tips = e.form and Magic.tips(e.motion, e.form)
		at.pos = Spells.magnet_point(p, s.yaw, e.air, tgt and aimPoint(tgt) or nil, e.lv, ground, tips and tips[e.f] or nil)
	end
	local o = Spells.spawn(e.spell, e.lv, e.fin, at)
	if not o or not cost then return lost("nodata") end
	if not again then
		local paid, no = KH2Sora.MPSpend(ply, cost, "cast")
		if paid == nil then return lost(no) end
		if cast then cast.paid = true end
		KH2Sora.Log("MAGIC pay ply=%d cost=%d mp=%d charge=%d", ply:EntIndex(), cost, pool.mp, MP.charging(pool) and 1 or 0)
	end
	KH2Sora.Log("MAGIC cast ply=%d spell=%s lv=%d%s", ply:EntIndex(), e.spell, e.lv, e.form and string.format(" form=%d shot=%d", e.form, e.shot) or "")
	if o.kind == "reflect" then
		for _, old in ipairs(live[ply] or {}) do Spells.reflect_recast(old, o) end -- (the next tick clears the old one away)
	end
	ply.kh2sora_spells = ply.kh2sora_spells or {}
	o.slot = Spells.ring_put(ply.kh2sora_spells, o)
	o.swing, o.t0, o.acc, o.group = s.swing, CurTime(), 0, ply:UserID() .. ":" .. o.serial
	o.mag, o.tgt = keyMag(ply, e.form), at.target and tgt or nil
	write(ply, o.slot, o)
	KH2Sora.Log("SPELL spawn ply=%d slot=%d kind=%s serial=%d at=%.0f,%.0f,%.0f", ply:EntIndex(), o.slot, o.kind, o.serial, o.pos.x,
		o.pos.y, o.pos.z)
	if e.spell == "cure" then
		cure(ply, o, p)
		if KH2Sora.LeafStart then KH2Sora.LeafStart(ply) end -- magic 2 task 6: Leaf Bracer
		return
	end
	live[ply] = live[ply] or {}
	table.insert(live[ply], o)
end

function KH2Sora.MagicStep(ply, s, pos, level, target)
	local ev = s.ev
	if ev.revert then
		for _, o in ipairs(live[ply] or {}) do
			if o.form and Spells.bound(o) and not o.done then o.done, o.why, o.barrier = true, "owner", false end -- (the next tick clears it away)
		end
	end
	local first = ev.cast_shot and ev.cast_shot.first -- Reflect: this step's own new cast, after its start below
	if ev.cast_refused then dbg("CAST refused ply=%d why=%s", ply:EntIndex(), tostring(ev.cast_refused)) end
	local function fire()
		dbg("CAST shot ply=%d spell=%s gfr=%d", ply:EntIndex(), ev.cast_shot.spell, s.gfr)
		shot(ply, s, pos, ev.cast_shot)
	end
	if ev.cast_shot and not first then fire() end
	if ev.cast_end then
		dbg("CAST end ply=%d why=%s", ply:EntIndex(), tostring(ev.cast_end))
		ply.kh2sora_cast = nil
	end
	local c = ev.cast_start
	if c then
		ply.kh2sora_cast = { swing = s.swing, target = IsValid(target) and target or nil }
		dbg("CAST start ply=%d spell=%s motion=%s fin=%d air=%d lv=%d tgt=%s", ply:EntIndex(), c.spell, c.motion, c.fin and 1 or 0,
			c.air and 1 or 0, level or 1, tostring(ply.kh2sora_cast.target))
		if KH2Sora.SoundSrv and KH2Sora.SoundSrv.voice then KH2Sora.SoundSrv.voice(ply, c.voice) end
	end
	if first then fire() end
end

-- ---------------------------------------------------------------- the objects
-- a target's body for Spells.hits: its box as an upright cylinder, the narrower side (as sh_target.lua's rows)
local function body(ply, ent)
	local kind = IsValid(ent) and KH2Sora.HitKind(ply, ent)
	if not kind then return nil end
	local mn, mx = ent:WorldSpaceAABB()
	local t = { ent = ent, kind = kind, pos = kh((mn + mx) * 0.5), r = Units.u_to_khcm(math.min(mx.x - mn.x, mx.y - mn.y) * 0.5),
		h = Units.u_to_khcm((mx.z - mn.z) * 0.5), mn = mn, mx = mx }
	if ent.kh2sora_boss and KH2Sora.BossTarget then return KH2Sora.BossTarget(t, kh) end -- the balls on his bones
	return t
end

-- KH2 pushes away from the attack: the shard along its flight, the others out from their centre (GUESS)
local function pushDir(o, t, v)
	local p = o.parts and o.parts[v.part] or o -- a form's shard / bolt: its own way and place
	local x, z, yaw = t.pos.x - p.pos.x, t.pos.z - p.pos.z, p.yaw or o.yaw
	if o.kind == "blizzard" or x * x + z * z < 1 then x, z = math.sin(yaw), math.cos(yaw) end
	local d = gm({ x = x, y = 0, z = z })
	d:Normalize()
	return d
end

local function ignite(o, ent)
	if o.kind ~= "fire" or not IsValid(ent) or (o.lit and o.lit[ent]) or ent:IsOnFire() then return end
	local phys = ent:GetPhysicsObject()
	if not IsValid(phys) or not Spells.flammable(phys:GetMaterial()) then return end
	o.lit = o.lit or {}
	o.lit[ent] = true
	ent:Ignite(Params.fireIgniteS.value)
	KH2Sora.Log("MAGIC ignite ent=%s", tostring(ent))
end

-- a target Magnet cannot hold: the plain hit, KH2's usual push (GUESS; its ks1 / ks2 are hold radii, no strengths)
local function plainRow(row)
	local ks = Params.ksDefault.value
	return setmetatable({ react = 3, ks1 = ks, ks2 = ks }, { __index = row })
end
-- a prop Magnet draws: the hit alone. Its row's reaction 5 is React.plan's "catch", which would throw the prop at the caster, not the centre
local function drawnRow(row) return setmetatable({ react = 0 }, { __index = row }) end

local function strike(ply, o, vols)
	local lo, hi
	for _, v in ipairs(vols) do
		local a = gm({ x = v.c.x - v.r, y = v.c.y - v.h, z = v.c.z - v.r })
		local b = gm({ x = v.c.x + v.r, y = v.c.y + v.h, z = v.c.z + v.r })
		for _, p in ipairs({ a, b }) do
			lo = lo and Vector(math.min(lo.x, p.x), math.min(lo.y, p.y), math.min(lo.z, p.z)) or p
			hi = hi and Vector(math.max(hi.x, p.x), math.max(hi.y, p.y), math.max(hi.z, p.z)) or p
		end
	end
	if not lo then return end
	local targets = {}
	local found = ents.FindInSphere((lo + hi) * 0.5, (hi - lo):Length() * 0.5 + MARGIN)
	if KH2Sora.BossNear then found = KH2Sora.BossNear(ply, found) end -- (his balls may reach out of his box)
	for _, ent in ipairs(found) do
		targets[#targets + 1] = body(ply, ent)
	end
	local now = CurTime() * GFR_S
	for _, h in ipairs(Spells.hits(vols, targets)) do
		local t, v = h.target, h.vol
		local ent = t.ent
		local over = Spells.part_over(o, v)
		if over and not o.parts then return end -- over: its later volumes of this step are none
		if not over and IsValid(ent) and not (t.kind ~= "prop" and KH2Sora.IsDead(ent)) then
			ent.kh2sora_spellst = ent.kh2sora_spellst or {}
			local row, n = Spells.take(o, ent, ent.kh2sora_spellst, v, now, t.kind == "player" or t.kind == "sora")
			local second = v.part ~= nil and o.kind == "magnet" -- (formmagic: attack 976)
			local caught = row and not second and o.kind == "magnet" and KH2Sora.MagnetCatch(ply, o, ent, t.kind, row)
			if second and row then -- a held target is not pushed; KH2's reactions 15 / 16 are not ours (GUESS: the plain push)
				if (row.power or 0) <= 0 then row = nil -- (Master's every other one)
				elseif not ent.kh2sora_mob then row = KH2Sora.MagnetHeld(ent) and drawnRow(row) or row.react > 7 and plainRow(row) or row end
			end
			if row and caught ~= "skip" then
				local near = KH2Sora.HitNear(t, gm(v.c), h.ball)
				if o.kind == "magnet" and not second and caught ~= "pull" and caught ~= "own" then row = caught and drawnRow(row) or plainRow(row) end
				local res = KH2Sora.SpellHit(ply, { ent = ent, ball = h.ball, kind = t.kind, row = row, atkp = v.atkp, spell = o.kind, mag = o.mag, swing = o.swing,
					sub = row.sub, n = n, g = v.g, pos = near, at = near, dir = pushDir(o, t, v), yaw = o.yaw, vol = v })
				if caught == "pull" and (res ~= "hit" or not IsValid(ent) or KH2Sora.IsDead(ent)) then KH2Sora.MagnetDrop(o, ent) end
				if caught == "own" and res == "hit" then -- (the row's own reaction 5; ks1, ks2 its hold radii)
					KH2Sora.MobCatch(ent, row, Params.magnetSwirl.value[o.lv], function() return o.pull and not o.done and not o.over and gm(o.pos) or nil end)
				end
				if res == "blocked" then
					Spells.reflected(o, v)
				elseif res == "hit" then
					Spells.hit_taken(o, v)
					if t.kind == "prop" then ignite(o, ent) end
				end
			end
		end
	end
end

hook.Add("Tick", "kh2sora_magic", function()
	if next(live) == nil then return end
	local due = engine.TickInterval() * GFR_S
	for ply, list in pairs(live) do
		if not IsValid(ply) or not on() or not KH2Sora.IsSora(ply) or not ply:Alive() or ply:GetMode() == 0 then
			dropAll(ply)
		else
			local ctx = { owner_pos = kh(ply:GetPos()), wall = (mapFor(ply)) }
			local keep = {}
			for _, o in ipairs(list) do
				o.acc = o.acc + due
				local n = math.floor(o.acc + 1e-6)
				o.acc = o.acc - n
				if n > 0 then
					ctx.target = o.tgt and IsValid(o.tgt) and not KH2Sora.IsDead(o.tgt) and aimPoint(o.tgt) or nil
					local vols = Spells.step(o, n, ctx)
					strike(ply, o, vols)
					if o.dirty then
						o.dirty = nil
						if ply.kh2sora_spells[o.slot] == o then write(ply, o.slot, o) end
					end
					if o.kind == "magnet" then
						local pull = 0 -- (one volume of attack 658 is one GFR of pull)
						for _, v in ipairs(vols) do if not v.part then pull = pull + 1 end end
						KH2Sora.MagnetPull(ply, o, pull)
						if not o.pull then KH2Sora.MagnetEnd(o, "done") end
					elseif o.burst and not o.told then
						o.told = true
						if ply.kh2sora_spells[o.slot] == o then write(ply, o.slot, o) end
						if o.burst > 0 then KH2Sora.Log("REFLECT burst ply=%d tier=%d count=%d", ply:EntIndex(), o.burst, o.count) end
					end
				end
				if o.done then ended(ply, o) else keep[#keep + 1] = o end
			end
			live[ply] = #keep > 0 and keep or nil
		end
	end
end)

function KH2Sora.ReflectUp(ply)
	for _, o in ipairs(live[ply] or {}) do if o.kind == "reflect" and Spells.reflect_up(o) then return true end end
	return false
end
function KH2Sora.ReflectTake(ply, d)
	for _, o in ipairs(live[ply] or {}) do
		if o.kind == "reflect" then
			local n = o.count
			local r = Spells.reflect_take(o, d, engine.TickCount())
			if r == "block" then
				if o.count ~= n then
					if ply.kh2sora_spells[o.slot] == o then write(ply, o.slot, o) end
					KH2Sora.Log("REFLECT block ply=%d count=%d type=%d src=%d", ply:EntIndex(), o.count, d.type, d.src_id or 0)
				end
				return r
			elseif r == "void" then
				o.voids = o.voids or {}
				if not o.voids[d.type] then
					o.voids[d.type] = true
					KH2Sora.Log("REFLECT void ply=%d type=%d", ply:EntIndex(), d.type)
				end
				return r
			end
		end
	end
	return nil
end

hook.Add("PlayerDisconnected", "kh2sora_magic", function(ply)
	for _, o in ipairs(live[ply] or {}) do
		if o.kind == "magnet" then KH2Sora.MagnetEnd(o, "owner") end
	end
	live[ply] = nil
end)
-- magic 2 off alone: Magnets and barriers in flight go, the other spells stay
cvars.AddChangeCallback("kh2sora_feature_magic2", function(_, _, new)
	if tonumber(new) == 1 then return end
	for ply, list in pairs(live) do
		for _, o in ipairs(list) do
			if (o.kind == "magnet" or o.kind == "reflect") and not o.done then
				o.done, o.why, o.barrier = true, "cut", false
				if o.kind == "magnet" then KH2Sora.MagnetEnd(o, "off") end
			end
		end
	end
end, "kh2sora_magic2")
cvars.AddChangeCallback("kh2sora_feature_magic", function(_, _, new)
	if tonumber(new) == 1 then return end
	for _, ply in ipairs(player.GetAll()) do
		if live[ply] or ply.kh2sora_cast then dropAll(ply) end
	end
end, "kh2sora_magic")

function KH2Sora.SpellList() -- kh2sora_dbg_spell_list
	local out = {}
	for ply, list in pairs(live) do
		for _, o in ipairs(list) do
			out[#out + 1] = { ply = IsValid(ply) and ply:EntIndex() or 0, serial = o.serial, kind = o.kind, lv = o.lv, fin = o.fin, gfr = o.gfr }
		end
	end
	return out
end
