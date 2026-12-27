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
--   MobRun.state(mob) -> "on" | "dying" | "gone"
--   MobRun.hp(mob) -> hp, max
--   MobRun.listen(mob, act, delay)       another one's call reaches it in delay frames: its script is asked about that act and starts it or not (BossObj.on_call)
-- Beaten (HP 0): KH2's engine starts its act "dead" (EXE). A boss's body goes to our own end scene; an enemy's script plays its end itself and
-- takes it away (obj.left). Ours: a script without that act is gone at once, one whose act is over without a word LINGER frames later, any after DYING_MAX
local BossRun, BossFight, BossObj, BossHits, BdxVM
if include then
	BossRun, BossFight = include("kh2sora/core/bossrun.lua"), include("kh2sora/core/bossfight.lua")
	BossObj, BossHits = include("kh2sora/core/bossobj.lua"), include("kh2sora/core/bosshits.lua")
	BdxVM = include("kh2sora/core/bdxvm.lua")
else
	BossRun, BossFight = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight")
	BossObj, BossHits = require("kh2sora.core.bossobj"), require("kh2sora.core.bosshits")
	BdxVM = require("kh2sora.core.bdxvm")
end
local MobRun = {}

MobRun.LINGER = 60 -- KH2 frames
MobRun.DYING_MAX = 900

function MobRun.new(o)
	local q = {}
	for k, v in pairs(o) do q[k] = v end
	q.bytes, q.mode, q.fighters, q.open, q.ids = o.def.bdx, "story", o.ids or {}, true, nil
	local run = BossRun.new(q)
	run.boss.patterns = 0 -- (BossObj.BOSS_PATTERNS are a boss's: any hit may take an enemy's last HP)
	return { run = run, def = o.def, told = {} }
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

function MobRun.hit(mob, id, dmg, row, o)
	if MobRun.state(mob) ~= "on" then return false end
	local run = mob.run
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
		BossRun.hit_boss(run, id, dmg, row.revenge or 0, row.react or 0,
			{ arg = o.arg or 0, ks1 = row.ks1, ks2 = row.ks2, immune = o.immune, kills = BossHits.kills(row), atkp = o.atkp })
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
	if MobRun.state(mob) == "gone" then return {} end
	if #mob.told > 0 then hear(mob) end
	local evs = BossRun.frame(mob.run)
	if mob.dying then
		mob.dying = mob.dying + 1
		mob.over = mob.run.boss.act ~= BossRun.DEAD_ACT and (mob.over or 0) + 1 or nil
		if mob.dying > MobRun.DYING_MAX or (mob.over or 0) > MobRun.LINGER then mob.gone = true end
	end
	return evs
end

function MobRun.hits(mob) return MobRun.state(mob) == "on" and BossRun.hits(mob.run) or {} end
function MobRun.strikes(mob) return MobRun.state(mob) == "on" and BossRun.boss_strikes(mob.run) or {} end

return MobRun
