-- Who may spawn a boss, and when (plan 2 Task 7). Pure: no GMod globals (glue: sv_boss.lua; tests/test_bossspawn.lua).
-- Under GMod: include("kh2sora/core/bossspawn.lua"); LuaJIT: require("kh2sora.core.bossspawn").
-- Spec our notes section 2 (project decision):
--   9  anyone spawns from the spawn menu; on a dedicated server only admins, and the host can choose (kh2sora_boss_admins); ONE fight per server
--   2  Story = the host's level (kh2sora_boss_level, default 49), Data stays 99
--   4 / 12  fighters = the Sora / Roxas players inside the ring when it forms (at most kh2sora_boss_max: the one who called the boss always has a
--      place, then the nearest to the middle: ours, D-BOSS-99); the others inside are pushed out and watch
-- One fight per server (Review Focus 5): BossSpawn.try checks AND claims the one slot in the same call, before the
-- ring search or the entity exist, so a second request in the same tick (two players at the same moment) finds it
-- taken. The glue releases it when the ring is refused or the fight ends.
--   BossSpawn.new([tell]) -> slot                 slot.busy = { by, name, mode } | nil; tell(true | false): the slot was taken / is free again
--   BossSpawn.try(slot, req, by) -> true | false, why
--       req = { feature, admins, admin, name, mode, known, story, modes, off }; modes = the fights this boss has (core/bossgen.lua MODES) | nil = both; off = this boss's own
--       switch is off; why = "off" | "admins" | "mode" | "story" | "bossoff" | "unknown" | "fight"
--       story: the Story fight may be called (kh2sora_debug_tools 1; user, 2026-12-22: only Data comes out now; a boss KH2 has only once: always, core/bossgen.lua ONLY)
--   BossSpawn.admins(value, dedicated) -> bool   only admins? value = kh2sora_boss_admins: -1 = on a dedicated server, 0 = no, 1 = yes
--   BossSpawn.release(slot)
--   BossSpawn.cooldown(slot, by, now) -> bool   one spawn request per player per COOLDOWN seconds (plan 3 Task 0: a
--       client spamming kh2sora_boss_spawn); false = drop this one. A clock that went back (a new map) never holds.
--   BossSpawn.refuse_line(why) -> the chat line (also "nofighters": nobody to fight inside the ring; "duel": and he
--       is in a duel himself)
--       Leaving (sv_bossleave.lua): "nofight", "notin", "noend"
--   BossSpawn.leave(e) -> "leave" | "all" | nil, why      kh2sora_boss_leave: e = { all (the word "all"), admin, busy (a fight is on or on its way), fight (it has begun), fights (he is in it) }.
--       Nobody is in a fight that is still on its way to the hidden arena: whoever asks then waits for it
--   BossSpawn.ENDED = what the others read when a host or an admin has ended it
--   BossSpawn.outside_line(was) -> what somebody put out of the ring is told; was = he was a fighter of this fight
--   BossSpawn.level(mode, host_level[, own]) -> the boss's level; own = KH2's for this fight (core/bossgen.lua LEVEL): it counts, whatever the host has set
--   BossSpawn.fighters(cands, inside, max[, caller]) -> fighter ids, push ids   cands = { { id, x, y, sora, alive, duel } }
--       (GMod units; inside(p) -> bool, the ring's test). Fighters: sora and alive, not in a duel (D-BOSS-92) and inside, nearest to the ring's
--       centre first (the cands' x, y are relative to it), at most max; caller (an id) has a place among them
--       whenever he is one of those, the farthest of the others gives way (D-BOSS-99). Push: everybody else inside.
local BossSpawn = {}

BossSpawn.MODES = { story = true, data = true }
BossSpawn.DATA_LEVEL = 99 -- spec decision 2 (Data Roxas' rematch level)

BossSpawn.COOLDOWN = 1 -- s. GUESS (ours)

function BossSpawn.new(tell) return { busy = nil, last = {}, tell = tell } end

function BossSpawn.cooldown(slot, by, now)
	slot.last = slot.last or {}
	local t = slot.last[by]
	if t and now >= t and now - t < BossSpawn.COOLDOWN then return false end
	slot.last[by] = now
	return true
end

function BossSpawn.admins(value, dedicated)
	if value < 0 then return dedicated == true end
	return value > 0
end

function BossSpawn.try(slot, req, by)
	if not req.feature then return false, "off" end
	if req.admins and not req.admin then return false, "admins" end
	if not (BossSpawn.MODES[req.mode or ""] and (not req.modes or req.modes[req.mode])) then return false, "mode" end
	if req.mode == "story" and not req.story then return false, "story" end
	if req.off then return false, "bossoff" end
	if not req.known then return false, "unknown" end
	if slot.busy then return false, "fight" end
	slot.busy = { by = by, name = req.name, mode = req.mode }
	if slot.tell then slot.tell(true) end
	return true
end

function BossSpawn.release(slot)
	slot.busy = nil
	if slot.tell then slot.tell(false) end
end

local WHY = {
	off = "Bosses are switched off on this server.",
	admins = "Only admins can call a boss on this server.",
	mode = "There is no such fight against this boss. Spawn him from the spawn menu.",
	story = "The story fight comes in a later update.",
	bossoff = "This boss is switched off on this server.",
	unknown = "This boss is not in the server's build.",
	fight = "A boss fight is already on. One fight per server: wait until it ends.",
	nofighters = "Nobody can fight the boss here: stand close, as Sora or Roxas, when you spawn him.",
	duel = "You are in a duel: finish it before you call a boss.",
	nofight = "There is no boss fight now.",
	notin = "You are not in this boss fight.",
	noend = "Only the host or an admin can end the fight for everyone.",
}
function BossSpawn.refuse_line(why) return WHY[why] or ("The boss cannot be spawned (" .. tostring(why) .. ").") end

BossSpawn.ENDED = "The host or an admin has ended the boss fight."
function BossSpawn.leave(e)
	if e.all and not e.admin then return nil, "noend" end
	if not e.busy then return nil, "nofight" end
	if e.all then return "all" end
	if e.fight and not e.fights then return nil, "notin" end
	return "leave"
end

function BossSpawn.outside_line(was)
	return (was and "You are out of this fight." or "A boss fight is going on.") .. " You can join the next one."
end

function BossSpawn.level(mode, host_level, own)
	if own then return own end
	if mode == "data" then return BossSpawn.DATA_LEVEL end
	local n = math.floor(tonumber(host_level) or 49)
	if n < 1 then n = 1 end
	if n > 99 then n = 99 end
	return n
end

function BossSpawn.fighters(cands, inside, max, caller)
	max = max or 8
	local f, push = {}, {}
	for _, c in ipairs(cands) do
		if inside(c) then
			if c.sora and c.alive and not c.duel then f[#f + 1] = c else push[#push + 1] = c.id end
		end
	end
	table.sort(f, function(a, b)
		local da, db = a.x * a.x + a.y * a.y, b.x * b.x + b.y * b.y
		if da ~= db then return da < db end
		return a.id < b.id
	end)
	for i = max + 1, #f do
		if f[i].id == caller then table.insert(f, max, table.remove(f, i)) break end
	end
	local ids = {}
	for i, c in ipairs(f) do
		if i <= max then ids[#ids + 1] = c.id else push[#push + 1] = c.id end
	end
	return ids, push
end

return BossSpawn
