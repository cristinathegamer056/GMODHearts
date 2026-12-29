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
--   MobRc.taken(mobs, m, id) -> run | true | nil     another enemy than m has him: the run that holds him; true: he has pressed one's command and its hold has not begun
--   MobRc.stills(mobs) -> { [ent] = bool }     who stands still for a Samurai's duel (m.duel = { id, at }: sv_mobrc.lua). In KH2 everything but the two does (EXE);
--       with friends about an enemy that aims at one of them, holds one or was hit by one since goes on (ours, D-MOB-256), and no player ever stands still
--   MobRc.duel(m) -> id | nil            whose duel with m goes on
--   MobRc.beside(mobs, id) -> ent | nil  the nearest one with commands at all, up to NEAR away
local MobRc = {}

MobRc.WAIT = 30 -- KH2 frames from a press to the hold it begins (ours, GUESS: all four scripts begin it in the act the press starts)
MobRc.GAP = 2 -- KH2 frames between two motions of one hold (ours)
MobRc.NEAR = 2000 -- KH cm (ours): farther than any shape reaches: Guard, 300 wide and 1436 ahead of him (DATA M_EX050; Speed Trap 1577, M_EX660)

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
	if not m then return false, "none" end
	local own, held = MobRc.owner(m)
	if not open(m) and (m.leaves or not (held and own == id)) then return false, "none" end -- (whom it holds goes on, also when it is dead: Rising Sun)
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

function MobRc.taken(mobs, m, id)
	for _, o in pairs(mobs) do
		if o ~= m then
			local run = o.run
			local p = run.fight.captured and run.proxies[BossFight.handle(run.fight, id)] -- (every enemy asks for every player: most have never held anybody)
			if p and p.capture and BossFight.is_in(run.fight, id) then return run end
			if o.rc and o.rc.id == id and MobRc.owner(o) == id then return true end
		end
	end
	return nil
end

MobRc.DUEL_LEFT = 120 -- GFR (ours) a duel lasts at most when he is not held any more and its script has not said that it is over
function MobRc.duel(m)
	local d, run = m.duel, m.run
	if not d then return nil end
	if m.mob.gone or m.mob.dying or run.boss.left or not BossFight.is_in(run.fight, d.id) or BossRun.holding(run) ~= d.id and run.frames - d.at > MobRc.DUEL_LEFT then
		m.duel = nil
		return nil
	end
	if BossRun.holding(run) == d.id then d.at = run.frames end
	return d.id
end

function MobRc.stills(mobs)
	local out, list = {}, nil
	for ent, m in pairs(mobs) do
		out[ent] = false
		if m.duel and MobRc.duel(m) then list = list or {}; list[#list + 1] = m end
	end
	if not list then return out end
	for ent, m in pairs(mobs) do
		local run = m.run
		if not m.duel and not m.wake and not BossRun.holding(run) and not (m.rc and MobRc.owner(m)) then
			for _, by in ipairs(list) do
				local d, fight = by.duel, run.fight
				local pick, last = fight.pick, fight.last_hitter
				d.hits = d.hits or {}
				if not d.hits[ent] then d.hits[ent] = { n = fight.hits_n or 0 } end
				local other = pick and pick ~= d.id and BossFight.is_in(fight, pick)
				local struck = (fight.hits_n or 0) ~= d.hits[ent].n and last and last ~= d.id
				if struck then d.hits[ent].free = true end
				if not other and not d.hits[ent].free then out[ent] = true end
			end
		end
	end
	return out
end

function MobRc.beside(mobs, id)
	local best, by
	for ent, m in pairs(mobs) do
		local d = m.run.reactions[1] and open(m) and away(m, id)
		if d and d <= MobRc.NEAR ^ 2 and (not best or d < best) then best, by = d, ent end
	end
	return by
end

return MobRc
