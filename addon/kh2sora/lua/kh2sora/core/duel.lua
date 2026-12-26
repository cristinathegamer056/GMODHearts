-- Duel state machine (duel plan task 1), pure: invites, pairs, cooldowns. Not in KH2 (see our notes).
-- Ids are any table-key-able player id (UserID / entity); never SteamID. Times are seconds, passed in by the caller.
--   Duel.new() -> st
--   Duel.request(st, a, b, now) -> ok, reason      reasons: self, busy_a, busy_b, pending, cooldown
--   Duel.accept(st, b, now) -> a | nil, reason      reasons: none, expired
--   Duel.decline(st, b, now) -> a | nil             sets the pair cooldown
--   Duel.tick(st, now) -> { {a=, b=, why="timeout"} }   expired invites (sets the pair cooldown)
--   Duel.finish(st, a, why) -> b | nil, others      ends a's duel, else cancels a's invites (sender and target);
--                                                   others = list of every counterpart whose slot must clear
--   Duel.opponent(st, a) / Duel.invite_to(st, b) -> a, expires / Duel.invite_from(st, a) -> b
--   Duel.can_hit(st, a, b, pvp) -> pvp or opponent(a) == b
--   Duel.combo_hit(cur, victim, attacker, can_hit) -> bool   the hit being applied (cur = { atk, victim, combo }) is a
--                                                   KH2 combo hit (cur.combo, set by sv_combat.lua's applyHit: Keyblade
--                                                   or a combo melee weapon, weapons task 8 fix 1) of attacker on victim,
--                                                   and can_hit (the duel table says they are opponents)
--   Duel.cool(st, a, b, now)                       sets that cooldown by itself (who takes his invite back by dying or changing: sv_duel.lua)
--   Duel.cooldown_until(st, a, b, now) -> end time | nil   the pair's re-invite cooldown (either order); nil = none
--                                                   (task 5: sv_duel.lua mirrors it to both players, spec 6.2)
local Duel = {}

Duel.TIMEOUT = 15 -- GUESS, s
Duel.COOLDOWN = 10 -- GUESS, s, same pair after decline / timeout

function Duel.new()
	return {
		pair = {}, -- id -> opponent id (both directions)
		to = {}, -- target -> { from = a, expires = t }
		from = {}, -- sender -> target
		cool = {}, -- cool[a][b] = time the cooldown ends (both directions; keyed on the ids, never tostring)
	}
end

local function drop_invite(st, a, b)
	st.to[b] = nil
	st.from[a] = nil
end

local function cooldown(st, a, b, now)
	local t = now + Duel.COOLDOWN
	st.cool[a] = st.cool[a] or {}
	st.cool[b] = st.cool[b] or {}
	st.cool[a][b] = t
	st.cool[b][a] = t
end

Duel.cool = cooldown

function Duel.opponent(st, a)
	return st.pair[a]
end

function Duel.invite_to(st, b)
	local inv = st.to[b]
	if inv then return inv.from, inv.expires end
	return nil
end

function Duel.invite_from(st, a)
	return st.from[a]
end

function Duel.request(st, a, b, now)
	if a == b then return false, "self" end
	if st.pair[a] then return false, "busy_a" end
	if st.pair[b] then return false, "busy_b" end
	-- one outgoing + one incoming max; the reverse of a pending invite counts as pending (mutual same tick)
	if st.from[a] or st.to[b] or st.from[b] == a then return false, "pending" end
	local c = st.cool[a] and st.cool[a][b]
	if c and now < c then return false, "cooldown" end
	st.to[b] = { from = a, expires = now + Duel.TIMEOUT }
	st.from[a] = b
	return true
end

function Duel.accept(st, b, now)
	local inv = st.to[b]
	if not inv then return nil, "none" end
	if now >= inv.expires then return nil, "expired" end
	local a = inv.from
	-- both become busy: every other invite involving either side is cancelled
	for _, p in ipairs({ a, b }) do
		local out = st.from[p]
		if out then drop_invite(st, p, out) end
		local inc = st.to[p]
		if inc then drop_invite(st, inc.from, p) end
	end
	st.pair[a] = b
	st.pair[b] = a
	return a
end

function Duel.decline(st, b, now)
	local inv = st.to[b]
	if not inv then return nil end
	local a = inv.from
	drop_invite(st, a, b)
	cooldown(st, a, b, now)
	return a
end

function Duel.tick(st, now)
	local out = {}
	for b, inv in pairs(st.to) do
		if now >= inv.expires then
			out[#out + 1] = { a = inv.from, b = b, why = "timeout" }
		end
	end
	for _, e in ipairs(out) do
		drop_invite(st, e.a, e.b)
		cooldown(st, e.a, e.b, now)
	end
	-- prune expired cooldowns (the entry just set above is still in the future)
	for a, row in pairs(st.cool) do
		for b, t in pairs(row) do
			if now >= t then row[b] = nil end
		end
		if next(row) == nil then st.cool[a] = nil end
	end
	return out
end

function Duel.finish(st, a, why)
	local b = st.pair[a]
	if b then
		st.pair[a] = nil
		st.pair[b] = nil
		return b, { b }
	end
	local others = {}
	local out = st.from[a]
	if out then
		drop_invite(st, a, out)
		others[#others + 1] = out
	end
	local inc = st.to[a]
	if inc then
		drop_invite(st, inc.from, a)
		others[#others + 1] = inc.from
	end
	return others[1], others
end

function Duel.cooldown_until(st, a, b, now)
	local c = st.cool[a] and st.cool[a][b]
	if c and now < c then return c end
	return nil
end

function Duel.combo_hit(cur, victim, attacker, can_hit)
	return cur ~= nil and cur.combo == true and cur.victim == victim and cur.atk == attacker and can_hit == true
end

function Duel.can_hit(st, a, b, pvp)
	if pvp and pvp ~= 0 and pvp ~= false then return true end
	return st.pair[a] ~= nil and st.pair[a] == b
end

return Duel
