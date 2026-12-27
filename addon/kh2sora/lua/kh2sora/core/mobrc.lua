-- Heartless and Nobodies: who is offered which enemy's reaction command, and whose press counts. Pure. Plan 2026-12-26 heartless-nobodies, T8.
-- Under GMod: include("kh2sora/core/mobrc.lua"), then MobRc.use(M) with the cores its enemies run on (KH2Sora.BossShare.load()); LuaJIT: require.
-- The offers themselves are each run's own (core/bossrun.lua rc_offers with def.rc_all: everybody who touches a shape). Here: one enemy for each player, one
-- player for each enemy. Which one KH2 takes when several are near: not read yet; the nearest (GUESS, D-MOB-71).
--   mobs = { [ent] = m }, m = KH2Sora.MobFight's record: { run, mob, leaves, wake }; m.rc = who has it (kept here)
--   MobRc.offers(mobs, ids) -> { [id] = { ent, cmd, held = bool } }     cmd = his reaction command there now, 0 = none. Who has an enemy gets only that one's; an
--       enemy somebody has is nobody else's. No entry: no enemy offers him anything
--   MobRc.press(mobs, id, ent, cmd[, slot, late]) -> ok, why     runs its script's REACTION_CALLBACK with him. slot, late: BossRun.press'
--       why = "taken" (somebody else has it) | "far" (it offers that, not where he is) | "float" (he is in the air, the command's Flags forbid it) | "none"
--   MobRc.owner(m) -> id | nil, held     whose it is: from the press until his hold is over (WAIT frames if its script takes nobody)
--   MobRc.beside(mobs, id) -> ent | nil  the nearest one with commands at all, up to NEAR away
local MobRc = {}

MobRc.WAIT = 30 -- KH2 frames from a press to the hold it begins (ours, GUESS: all four scripts begin it in the act the press starts)
MobRc.GAP = 2 -- KH2 frames between two motions of one hold (ours)
MobRc.NEAR = 1500 -- KH cm (ours): twice the widest shape, 700 (DATA M_EX010)

local BossRun, BossFight, BossCmd, BossObj
function MobRc.use(M) BossRun, BossFight, BossCmd, BossObj = M.BossRun, M.BossFight, M.BossCmd, M.BossObj end
if not include then
	MobRc.use({ BossRun = require("kh2sora.core.bossrun"), BossFight = require("kh2sora.core.bossfight"), BossCmd = require("kh2sora.core.bosscmd"),
		BossObj = require("kh2sora.core.bossobj") })
end

local function open(m) return not (m.leaves or m.wake or m.mob.dying or m.mob.gone or m.run.boss.left) end

function MobRc.owner(m)
	local run, o = m.run, m.rc
	local now = BossRun.holding(run)
	if now then
		if not o or o.id ~= now then o = { id = now }; m.rc = o end
		o.held, o.at = true, run.frames
		return now, true
	end
	if not o then return nil end
	if not BossFight.is_in(run.fight, o.id) or run.frames - o.at > (o.held and MobRc.GAP or MobRc.WAIT) then m.rc = nil; return nil end
	return o.id, false
end

local function away(m, id) -- how far, squared | nil: it does not know him
	local x, y, z = BossFight.where(m.run.fight, id)
	if not x then return nil end
	local p = m.run.boss.pos
	return (x - p.x) ^ 2 + (y - p.y) ^ 2 + (z - p.z) ^ 2
end

function MobRc.offers(mobs, ids)
	local mine, free, out = {}, {}, {}
	for ent, m in pairs(mobs) do
		local id, held = MobRc.owner(m)
		if id then mine[id] = { ent, held and (BossCmd.view(m.run.fight, id)) or 0, held = held }
		elseif open(m) and #m.run.reactions > 0 then free[ent] = m end
	end
	for _, id in ipairs(ids) do
		out[id] = mine[id]
		if not out[id] then
			local best
			for ent, m in pairs(free) do
				local cmd = BossCmd.view(m.run.fight, id)
				local d = cmd ~= 0 and away(m, id)
				if d and (not best or d < best) then best, out[id] = d, { ent, cmd, held = false } end
			end
		end
	end
	return out
end

local function shows(run, cmd)
	for _, r in ipairs(run.reactions) do if r.cmd == cmd and BossObj.group_on(run.boss, r.group) then return true end end
	return false
end

function MobRc.press(mobs, id, ent, cmd, slot, late)
	local m = mobs[ent]
	if not m or not open(m) then return false, "none" end
	local own, held = MobRc.owner(m)
	if own and own ~= id then return false, "taken" end
	if own and not held then return false, "none" end -- (he has pressed, its script has not begun)
	for e, o in pairs(mobs) do if e ~= ent and MobRc.owner(o) == id then return false, "none" end end
	local run = m.run
	local was = run.fight.used
	run.fight.used = id -- ("the player" of its script is he from here on, core/bossfight.lua pick_target)
	local ok, why = BossRun.press(run, id, cmd, slot or 0, late)
	if ok then
		m.rc = { id = id, at = run.frames, held = held }
		return true
	end
	run.fight.used = was
	if why == "float" then return false, why end
	return false, why == "none" and shows(run, cmd) and "far" or "none"
end

function MobRc.beside(mobs, id)
	local best, by
	for ent, m in pairs(mobs) do
		local d = open(m) and #m.run.reactions > 0 and away(m, id)
		if d and d <= MobRc.NEAR ^ 2 and (not best or d < best) then best, by = d, ent end
	end
	return by
end

return MobRc
