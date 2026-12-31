-- A boss's chain of reaction commands with several fighters (Data Axel plan Task 12; core/bossgen.lua CHAIN; D-BOSS-136 to 139). KH2 has one player: whoever uses Axel's
-- Burst Frontier (444) gets Overtaker (490) and Clear Light (443) as well, and his script shuts Overtaker at every hit that is not the blade's. Here a chain is one
-- fighter's from the used 444 on: its commands are for him alone, the boss's target is he, and what the others hit meanwhile takes HP and does nothing else.
-- Server only, pure. Under GMod: include("kh2sora/core/bosschain.lua"); LuaJIT: require.
--   def.chain = { first = the command that begins it, group = the collision group of the next one, blows = { [slot] = true }, acts = { [name] = true } } | nil: none
--   BossChain.begin(run, id)          fighter id has used `first`
--   BossChain.owner(run) -> id | nil  whose commands, target, holds they are; nil also in the rest of a chain whose owner is out
--   BossChain.shields(run) -> bool    he does not break out now: a chain runs and friends are still in, whose hits before it may have filled the shared meter. Alone never
--   BossChain.spares(run, id) -> bool id's hits take HP and do nothing else now: a chain runs and it is not his; or the boss's view is another one's (fight.fixed, Xigbar's scope)
--   BossChain.tick(run)               once a KH2 frame (core/bossrun.lua): over when its owner is not held and the boss is in none of blows (thrown by the
--       blade) and acts (on the way up, Clear Light). Its owner is out: over at once, but one of acts is played to its end first, without an owner: no commands, rule 7
--       picks as ever, nobody's hits break it (so a used Clear Light puts the fire out for those who are left)
-- The chain itself: run.fight.chain = { id = its owner, nil in such a rest, by = who began it, spared = how many hits of others did nothing but damage }; core/bossfight.lua pick_target reads it
local BossFight
if include then BossFight = include("kh2sora/core/bossfight.lua") else BossFight = require("kh2sora.core.bossfight") end

local BossChain = {}

function BossChain.begin(run, id)
	if not run.chain_def then return end
	run.fight.chain = { id = id, by = id, spared = 0 }
	run.log(("kh2sora: BOSS chain %s"):format(tostring(id)))
end

function BossChain.owner(run)
	local c = run.fight.chain
	return c and c.id or nil
end

function BossChain.shields(run)
	local c = run.fight.chain
	if not c then return false end
	for _, id in ipairs(run.fight.ids) do if id ~= c.id and BossFight.is_in(run.fight, id) then return true end end
	return false
end

function BossChain.spares(run, id)
	local c, f = run.fight.chain, run.fight.fixed
	return c ~= nil and c.id ~= id or f ~= nil and f ~= id
end

function BossChain.tick(run)
	local c, d, o = run.fight.chain, run.chain_def, run.boss
	if not c then return end
	if c.id and not BossFight.is_in(run.fight, c.id) then c.id = nil end
	if d.acts[o.act] or c.id and (run.ctx.holding() == c.id or d.blows[o.motion.slot]) then return end
	run.fight.chain = nil
	run.log(("kh2sora: BOSS chain %s over%s spared=%d"):format(tostring(c.by), c.id and "" or " (out)", c.spared))
end

return BossChain
