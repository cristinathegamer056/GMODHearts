-- One ordinary enemy (Heartless, Nobody): its run of KH2's script on the bosses' core (core/bossrun.lua), with players who come and go. Pure.
-- Under GMod: include("kh2sora/core/mobrun.lua") inside sv_boss.lua's load (one registry, one copy of each core); LuaJIT: require.
--   MobRun.new{ def (MobGen.def), level, ids (who may be aimed at), rng, dir, world (core/mobworld.lua), registry (core/bdxcall/init.lua), log, debug,
--     pos(id), face(id), star(id), air(id), hurting(id), and BossRun.new's other questions } -> mob     mob.run = the BossRun
--   MobRun.players(mob, ids)             who may be aimed at from now on. A new one gets a handle of his own, one who went is forgotten as a target
--   MobRun.frame(mob) -> events          one KH2 frame; BossObj's events, plus { "prize", row }, { "shout", act, spread } (core/bdxcall/mob.lua)
--   MobRun.hits(mob) -> BossRun.hits' list      who its attacks touch now; none once it is beaten
--   MobRun.strikes(mob) -> BossRun.boss_strikes' list
--   MobRun.hit(mob, id, dmg, row[, o]) -> killed      KH2 damage already worked out (core/difficulty.lua in it); row = the attack's atkp row, o = { arg = the
--       struck ball's, immune, atkp = the row's number }. Whoever hits it is known to it from then on. id nil = no player (a prop, a fire): HP alone
--   MobRun.star(mob) -> bool             nothing hurts it now: its script says so
--   MobRun.state(mob) -> "on" | "dying" | "gone"
--   MobRun.haunt(mob) -> bool            it is beaten or gone, and a player still flies in the hold it began (Rising Sun; FOOTAGE: it goes on when its first enemy is dead, and with none
--       left): from now on its script runs for that hold alone, its state is "gone" and nothing else is left of it. false: nobody flies (any more)
--   MobRun.hp(mob) -> hp, max
--   MobRun.listen(mob, act, delay)       another one's call reaches it in delay frames: its script is asked about that act and starts it or not (BossObj.on_call)
--   MobRun.room = { taken, others }     what an enemy asks about the server's others (sv_mobrc.lua fills it; o.taken, o.others of one enemy come first; none: it is alone):
--       taken(mob, id) -> run | true | nil     who else holds that player; true = nobody may hold him. others(mob, x, y, z, r) -> list     (both: core/bossrun.lua header)
--   MobRun.teamwork(mob, kind) -> table  its scripts' ctx.teamwork: one table for each kind on the server (EXE: one list for the game), a new one when all who asked
--       for the last one are gone. MobRun.forget(mob): it was taken away without a word
--   MobRun.still(mob, on)                it stands still: no frame, no attack, its motion stops where it is (the Samurai's duel, EXE)
-- Beaten (HP 0): KH2's engine starts its act "dead" (EXE). A boss's body goes to our own end scene; an enemy's script plays its end itself and
-- takes it away (obj.left). Ours: a script without that act is gone at once, one whose act is over without a word LINGER frames later, any after DYING_MAX
local BossRun, BossFight, BossObj, BossHits, BdxVM, BossCmd
if include then
	BossRun, BossFight = include("kh2sora/core/bossrun.lua"), include("kh2sora/core/bossfight.lua")
	BossObj, BossHits = include("kh2sora/core/bossobj.lua"), include("kh2sora/core/bosshits.lua")
	BdxVM, BossCmd = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bosscmd.lua")
else
	BossRun, BossFight = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight")
	BossObj, BossHits = require("kh2sora.core.bossobj"), require("kh2sora.core.bosshits")
	BdxVM, BossCmd = require("kh2sora.core.bdxvm"), require("kh2sora.core.bosscmd")
end
local MobRun = {}

MobRun.LINGER = 60 -- KH2 frames
MobRun.DYING_MAX = 900
MobRun.PIN = { atk_force_dance_near = true, atk_force_dance = true } -- DATA M_EX930.bdx: the acts in which the Dancer runs at one player and takes hold of him: always the same one
MobRun.HIS_ROWS = { [618] = true } -- DATA M_EX910.bdx atkp 618: the lost duel's blow is for the one who duelled, whoever else stands there (as D-BOSS-95)
MobRun.room = {}
local STILL = {} -- (never written to)

local teams = {}
local function gone(mob) return mob.gone or mob.forgot or mob.run.boss.left end
function MobRun.teamwork(mob, kind)
	local t = teams[kind]
	if t and not t.by[mob] then
		local any = false
		for m in pairs(t.by) do if gone(m) then t.by[m] = nil else any = true end end
		if not any then t = nil end
	end
	if not t then t = { by = {}, team = {} }; teams[kind] = t end
	t.by[mob] = true
	return t.team
end
function MobRun.forget(mob)
	mob.forgot = true
	for kind, t in pairs(teams) do
		t.by[mob] = nil
		if not next(t.by) then teams[kind] = nil end
	end
end

function MobRun.new(o)
	local q = {}
	for k, v in pairs(o) do q[k] = v end
	q.bytes, q.mode, q.fighters, q.open, q.ids = o.def.bdx, "story", o.ids or {}, true, nil
	local mob = { def = o.def, told = {}, run = { boss = {} } } -- (its script's first frame already asks)
	q.taken = o.taken or function(id) local f = MobRun.room.taken; return f and f(mob, id) or nil end
	q.others = o.others or function(...) local f = MobRun.room.others; return f and f(mob, ...) or {} end
	q.teamwork = function(kind) return MobRun.teamwork(mob, kind) end
	local run = BossRun.new(q)
	run.boss.patterns = 0 -- (BossObj.BOSS_PATTERNS are a boss's: any hit may take an enemy's last HP)
	run.clash_rows = run.clash_rows or MobRun.HIS_ROWS
	mob.run = run
	return mob
end

function MobRun.still(mob, on)
	local m = mob.run.boss.motion
	if on and not mob.frozen then
		mob.frozen = { speed = m.speed }
		m.speed = 0 -- (so the clients see it stand: core/bossdraw.lua)
	elseif not on and mob.frozen then
		if m.speed == 0 then m.speed = mob.frozen.speed end
		mob.frozen = nil
	end
end

function MobRun.players(mob, ids)
	local run, may = mob.run, {}
	for _, id in ipairs(ids) do
		may[id] = true
		if not BossFight.is_in(run.fight, id) then BossRun.join(run, id) end
	end
	for _, id in ipairs(run.fight.ids) do
		if not may[id] and BossFight.is_in(run.fight, id) then BossRun.out(run, id, "left") end
	end
end

function MobRun.state(mob)
	if mob.gone or mob.run.boss.left then return "gone" end
	return mob.dying and "dying" or "on"
end

function MobRun.haunt(mob)
	local run = mob.run
	local id = BossRun.holding(run)
	local p = id and run.proxies[BossFight.handle(run.fight, id)]
	if not (p and p.flew) then return false end
	mob.haunts, run.ghost = true, true
	return true
end

function MobRun.hp(mob)
	local run = mob.run
	local a = run.fight.sheet_addr
	if not a then return 0, 0 end
	return BdxVM.peek(run.vm, a), BdxVM.peek(run.vm, a + 4)
end

-- (BossRun stops a beaten boss: here its script goes on, and nothing of the fight does)
local function beaten(mob)
	local run = mob.run
	local acts = run.dead_act == true
	run.dead, run.fight.hp_zero, run.fight.karma, run.fight.karma_limit = false, false, 0, math.huge
	run.reactions = {}
	mob.dying, mob.told = 0, {}
	if not acts then mob.gone = true end
end

-- its script says that nothing hurts it now (1,91: core/bdxcall/mob.lua)
function MobRun.star(mob)
	local o = mob.run.boss
	return o.star_until ~= nil and (o.clock or 0) < o.star_until
end

function MobRun.hit(mob, id, dmg, row, o)
	if MobRun.state(mob) ~= "on" or MobRun.star(mob) then return false end
	local run = mob.run
	if BossObj.check_flag(run.boss, 8) and BossRun.holding(run) then return false end -- (in the duel nothing hurts either of the two: DATA M_EX910.bdx sets flag 8 on both)
	row, o = row or {}, o or {}
	if id == nil then
		local a, hp = run.fight.sheet_addr, MobRun.hp(mob)
		if not a or hp <= 0 or dmg <= 0 then return false end
		hp = math.max(0, hp - math.floor(dmg))
		BdxVM.poke(run.vm, a, hp)
		if hp > 0 then return false end
		run.dead_act = BossObj.act_engine(run.boss, BossRun.DEAD_ACT)
	else
		if not BossFight.is_in(run.fight, id) then BossRun.join(run, id) end
		run.fight.hits_n = (run.fight.hits_n or 0) + 1
		BossRun.hit_boss(run, id, dmg, row.revenge or 0, row.react or 0,
			{ arg = o.arg or 0, elem = row.res_el or row.element or 0, ks1 = row.ks1, ks2 = row.ks2, immune = o.immune, kills = BossHits.kills(row), atkp = o.atkp })
		if not run.dead then return false end
	end
	beaten(mob)
	return true
end

function MobRun.listen(mob, act, delay)
	if MobRun.state(mob) == "on" then mob.told[#mob.told + 1] = { act, delay or 0 } end
end
local function hear(mob)
	local o = mob.run.boss
	for i = #mob.told, 1, -1 do
		local t = mob.told[i]
		if t[2] <= 0 then
			table.remove(mob.told, i)
			BossObj.on_call(o, t[1])
		else t[2] = t[2] - 1 end
	end
end

function MobRun.frame(mob)
	if MobRun.state(mob) == "gone" and not mob.haunts then return {} end
	if mob.frozen then -- (the players go on: its command is for who is in its reach now)
		BossRun.rc_offers(mob.run)
		BossCmd.tick(mob.run.fight)
		return STILL
	end
	if #mob.told > 0 then hear(mob) end
	local evs = BossRun.frame(mob.run)
	local b, fight = mob.run.boss, mob.run.fight
	if b.act_th and MobRun.PIN[b.act] and mob.pinned ~= b.act_th then
		-- (from one of them into the next: still the same one)
		local id = mob.pin_id and BossFight.is_in(fight, mob.pin_id) and mob.pin_id or BossFight.pick_target(fight, fight.now)
		mob.pinned, mob.pin_id = b.act_th, id
		fight.face = id and { id = id, th = b.act_th } or nil
	elseif mob.pinned and not (b.act_th and MobRun.PIN[b.act]) then mob.pinned, mob.pin_id = nil, nil end
	if mob.dying then
		mob.dying = mob.dying + 1
		mob.over = mob.run.boss.act ~= BossRun.DEAD_ACT and (mob.over or 0) + 1 or nil
		if mob.dying > MobRun.DYING_MAX or (mob.over or 0) > MobRun.LINGER then mob.gone = true end
	end
	return evs
end

function MobRun.hits(mob) return MobRun.state(mob) == "on" and not mob.frozen and BossRun.hits(mob.run) or {} end
function MobRun.strikes(mob) return MobRun.state(mob) == "on" and not mob.frozen and BossRun.boss_strikes(mob.run) or {} end

return MobRun
