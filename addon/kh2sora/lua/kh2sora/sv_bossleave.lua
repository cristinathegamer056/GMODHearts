-- Out of a boss fight by one's own word, server (decided, 2026-12-25: "we should have the option to quit a match in the mod setting menu"; D-BOSS-219, ours: KH2 has none in these fights). It is
-- the way out sv_boss.lua has already (outOne, finish), in the dark of the town's doors (sv_townload.lua TownFade, on every map): he stands still, nothing hurts him, a change into a Drive
-- Form is waited for; then he is out, at rest, neither winner nor beaten, and it gets light again.
--   kh2sora_boss_leave        a fighter: he alone. Friends fight on; he is put outside the ring, or home from the town's hidden arena, and cannot come back into this fight. The last one: the fight
--                             is over for everybody, the boss goes without a scene. His health keeps its share, his MP, Drive gauge and form stay: nothing to win by it
--   kh2sora_boss_leave all    the host, an admin: that for every fighter
-- Refused in plain words (core/bossspawn.lua leave); more than one of a player a second is dropped (BossSpawn.cooldown). While the fighters are still on their way to the hidden arena it waits for the
-- fight to begin. No hook of this file is there while nobody leaves.
-- Log: "BOSS quit asked by=<id>[ all]", "BOSS quit refused <why> by=<id>", sv_boss.lua's "BOSS out <id> quit" and for the last one "BOSS quit"
local BossSpawn, Load = include("kh2sora/core/bossspawn.lua"), include("kh2sora/core/townload.lua")
assert(BossSpawn and Load, "kh2sora: a core file of sv_bossleave.lua did not load")
local HOOK = "kh2sora_boss_quit"

return function(D) -- sv_boss.lua's: slot, fight() -> f | nil, isin(p) -> bool, out(p), fighters() -> { p .. }, admin(p), uid(p), say(p, line), log(fmt, ..), debug()
	local goes = {} -- player -> { f = the fight he leaves | nil: it has not begun, old = the entry of the fight before, whose fade still gets light, own = his way home from the hidden arena is sv_townarena.lua's to step }
	local all = nil -- { by }: the host has asked, the fight has not begun
	local last = BossSpawn.new()

	local function begin(p, s)
		s.f = D.fight()
		local function still(q) return D.fight() == s.f and D.isin(q) end
		local function over(q)
			local now = goes[q]
			if now == s then goes[q] = nil elseif now and now.old == s then now.old = nil end
		end
		s.own = KH2Sora.TownArenaLeave ~= nil and KH2Sora.TownArenaLeave(p, still, D.out, over)
		if s.own then return end
		KH2Sora.TownFade(p, { to = Load.HERE, any = true, stop = function(q) return not still(q) end, put = function(q) D.out(q) end, over = over })
	end
	-- his entry for the fight that is on: one of a fight before is none (he may ask again while his screen still gets light from it)
	local function ask(p)
		local s = goes[p]
		if s and (not s.f or s.f == D.fight()) then return end
		goes[p] = { old = s and not s.own and s or nil }
	end
	local function tick()
		local f = D.fight()
		if all and (f or not D.slot.busy) then
			for _, p in ipairs(f and D.fighters() or {}) do
				ask(p)
				if D.uid(p) ~= all.by then D.say(p, BossSpawn.ENDED) end
			end
			all = nil
		end
		for p, s in pairs(goes) do
			if not IsValid(p) then goes[p] = nil
			elseif s.f then if not s.own then KH2Sora.TownFadeStep(p) end
			elseif f and D.isin(p) then begin(p, s)
			elseif s.old then KH2Sora.TownFadeStep(p) -- (to its end first)
			elseif f or not D.slot.busy then goes[p] = nil end -- (it has begun without him, or not at all)
		end
		if not all and next(goes) == nil then
			hook.Remove("Tick", HOOK)
			hook.Remove("PlayerDisconnected", HOOK)
		end
	end
	local function wake()
		hook.Add("Tick", HOOK, tick)
		hook.Add("PlayerDisconnected", HOOK, function(p)
			local s = goes[p]
			goes[p] = nil
			if s and (s.old or s.f and not s.own) then KH2Sora.TownFadeStep(p, true) end
		end)
	end

	--   KH2Sora.BossLeaving(ply) -> bool     from his word until he is out: no Drive and no Limit is taken from him (sv_drive.lua), or it would keep him in the dark, safe, for the length of the change
	function KH2Sora.BossLeaving(p)
		local s = goes[p]
		return s ~= nil and (not s.f or s.f == D.fight()) and D.fight() ~= nil and D.isin(p)
	end

	concommand.Add("kh2sora_boss_leave", function(ply, _, args)
		local by, whole = D.uid(ply), string.lower(args and args[1] or "") == "all"
		if not BossSpawn.cooldown(last, by, CurTime()) then
			if D.debug() then D.log("quit refused cooldown by=%d", by) end
			return
		end
		local f = D.fight()
		local what, why = BossSpawn.leave({ all = whole, admin = D.admin(ply), busy = D.slot.busy ~= nil, fight = f ~= nil, fights = IsValid(ply) and D.isin(ply) })
		if what == "leave" and not IsValid(ply) then what, why = nil, "notin" end -- (the server's console)
		if not what then
			D.say(ply, BossSpawn.refuse_line(why))
			return D.log("quit refused %s by=%d", why, by)
		end
		D.log("quit asked by=%d%s", by, what == "all" and " all" or "")
		if what == "all" then all = { by = by } else ask(ply) end
		wake()
	end, nil, "Leave the boss fight you are in. \"all\" (host, admins): end it for everyone")
end
