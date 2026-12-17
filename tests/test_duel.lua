-- Tests for core/duel.lua (duel plan task 1).
local check = require("lib.check")
local Duel = require("kh2sora.core.duel")

check.run("test_duel_accept_makes_pair", function()
	local st = Duel.new()
	check.eq(select(1, Duel.request(st, 1, 2, 0)), true)
	local a, e = Duel.invite_to(st, 2)
	check.eq(a, 1); check.eq(e, 15)
	check.eq(Duel.invite_from(st, 1), 2)
	check.eq(Duel.accept(st, 2, 1), 1)
	check.eq(Duel.opponent(st, 1), 2); check.eq(Duel.opponent(st, 2), 1)
	check.eq(Duel.invite_to(st, 2), nil)
	local ok, r = Duel.request(st, 1, 3, 2); check.eq(ok, false); check.eq(r, "busy_a")
	ok, r = Duel.request(st, 3, 2, 2); check.eq(ok, false); check.eq(r, "busy_b")
	ok, r = Duel.request(st, 1, 1, 2); check.eq(r, "self")
	local n, r2 = Duel.accept(st, 3, 2); check.eq(n, nil); check.eq(r2, "none")
end)

check.run("test_duel_decline_cooldown", function()
	local st = Duel.new()
	Duel.request(st, 1, 2, 0)
	check.eq(Duel.decline(st, 2, 1), 1)
	check.eq(Duel.opponent(st, 1), nil)
	local ok, r = Duel.request(st, 1, 2, 5); check.eq(ok, false); check.eq(r, "cooldown")
	ok, r = Duel.request(st, 2, 1, 5); check.eq(r, "cooldown")
	ok = Duel.request(st, 1, 3, 5); check.eq(ok, true); Duel.finish(st, 1, "switch")
	ok = Duel.request(st, 1, 2, 11); check.eq(ok, true) -- cooldown over (1 + 10)
	check.eq(Duel.decline(st, 9, 0), nil)
end)

check.run("test_duel_timeout", function()
	local st = Duel.new()
	Duel.request(st, 1, 2, 0)
	check.eq(#Duel.tick(st, 14.9), 0)
	local ex = Duel.tick(st, 15)
	check.eq(#ex, 1); check.eq(ex[1].a, 1); check.eq(ex[1].b, 2); check.eq(ex[1].why, "timeout")
	check.eq(Duel.invite_to(st, 2), nil); check.eq(Duel.invite_from(st, 1), nil)
	local ok, r = Duel.request(st, 1, 2, 20); check.eq(r, "cooldown")
	check.eq(Duel.request(st, 1, 2, 25), true)
	-- expired but not yet ticked: accept refuses
	local n, r2 = Duel.accept(st, 2, 40); check.eq(n, nil); check.eq(r2, "expired")
end)

check.run("test_duel_one_out_one_in", function()
	local st = Duel.new()
	check.eq(Duel.request(st, 1, 2, 0), true)
	local ok, r = Duel.request(st, 1, 3, 0); check.eq(ok, false); check.eq(r, "pending") -- 1 already sends
	ok, r = Duel.request(st, 3, 2, 0); check.eq(ok, false); check.eq(r, "pending") -- 2 already has one incoming
	check.eq(Duel.request(st, 2, 3, 0), true) -- 2 may send one while receiving one
	check.eq(Duel.invite_from(st, 2), 3)
end)

check.run("test_duel_mutual_same_tick", function()
	local st = Duel.new()
	check.eq(Duel.request(st, 1, 2, 0), true)
	local ok, r = Duel.request(st, 2, 1, 0); check.eq(ok, false); check.eq(r, "pending")
	check.eq(Duel.accept(st, 2, 0), 1)
	check.eq(Duel.opponent(st, 2), 1)
	check.eq(Duel.invite_from(st, 2), nil); check.eq(Duel.invite_to(st, 1), nil)
end)

check.run("test_duel_accept_cancels_other_invites", function()
	local st = Duel.new()
	Duel.request(st, 1, 2, 0)   -- 1 -> 2
	Duel.request(st, 2, 3, 0)   -- 2 -> 3
	check.eq(Duel.accept(st, 2, 1), 1)
	check.eq(Duel.invite_to(st, 3), nil); check.eq(Duel.invite_from(st, 2), nil)
end)

check.run("test_duel_finish_pair", function()
	local st = Duel.new()
	Duel.request(st, 1, 2, 0); Duel.accept(st, 2, 1)
	check.eq(Duel.finish(st, 2, "surrender"), 1)
	check.eq(Duel.opponent(st, 1), nil); check.eq(Duel.opponent(st, 2), nil)
	Duel.request(st, 1, 2, 2); Duel.accept(st, 2, 2)
	check.eq(Duel.finish(st, 1, "death"), 2)
	check.eq(Duel.opponent(st, 2), nil)
	check.eq(Duel.finish(st, 1, "death"), nil)
end)

check.run("test_duel_finish_cancels_invites", function()
	local st = Duel.new()
	Duel.request(st, 1, 2, 0)
	local b, others = Duel.finish(st, 1, "disconnect") -- as sender
	check.eq(b, 2); check.eq(#others, 1)
	check.eq(Duel.invite_to(st, 2), nil)
	Duel.request(st, 1, 2, 0)
	b = Duel.finish(st, 2, "disconnect") -- as target
	check.eq(b, 1); check.eq(Duel.invite_from(st, 1), nil)
	Duel.request(st, 1, 2, 0); Duel.request(st, 2, 3, 0) -- 2 is both target and sender
	b, others = Duel.finish(st, 2, "unsora")
	check.eq(#others, 2)
	check.eq(Duel.invite_from(st, 1), nil); check.eq(Duel.invite_to(st, 3), nil)
	check.eq(Duel.request(st, 1, 3, 0), true) -- no stuck state
end)

check.run("test_duel_can_hit", function()
	local st = Duel.new()
	Duel.request(st, 1, 2, 0); Duel.accept(st, 2, 1)
	check.eq(Duel.can_hit(st, 1, 2, 0), true); check.eq(Duel.can_hit(st, 2, 1, 0), true)
	check.eq(Duel.can_hit(st, 1, 3, 0), false); check.eq(Duel.can_hit(st, 3, 1, 0), false)
	check.eq(Duel.can_hit(st, 3, 4, 1), true)
	check.eq(Duel.can_hit(st, 3, 4, nil), false)
	check.eq(Duel.can_hit(st, 3, 4, false), false)
end)

check.run("test_duel_cooldown_until", function()
	-- task 5 (spec 6.2): the server mirrors the pair cooldown to both players so the client hides the prompt
	local st = Duel.new()
	check.eq(Duel.cooldown_until(st, 1, 2, 0), nil)
	Duel.request(st, 1, 2, 0)
	Duel.decline(st, 2, 3)
	check.eq(Duel.cooldown_until(st, 1, 2, 4), 13)
	check.eq(Duel.cooldown_until(st, 2, 1, 4), 13) -- either order
	check.eq(Duel.cooldown_until(st, 1, 2, 13), nil) -- over
	check.eq(Duel.cooldown_until(st, 1, 3, 4), nil)
	Duel.request(st, 3, 4, 20)
	Duel.tick(st, 35) -- timeout sets it too
	check.eq(Duel.cooldown_until(st, 4, 3, 36), 45)
end)

check.run("test_duel_cooldown_rename_proof_and_pruned", function()
	-- ids are tables whose tostring changes (a rename); the cooldown must key on the ids themselves
	local A = setmetatable({}, { __tostring = function() return "Player [1][Old]" end })
	local B = setmetatable({}, { __tostring = function() return "Player [2][Bob]" end })
	local st = Duel.new()
	Duel.request(st, A, B, 0)
	Duel.decline(st, B, 1)
	getmetatable(A).__tostring = function() return "Player [1][Renamed]" end
	local ok, r = Duel.request(st, A, B, 5); check.eq(ok, false); check.eq(r, "cooldown")
	ok, r = Duel.request(st, B, A, 5); check.eq(r, "cooldown")
	check.eq(Duel.cooldown_until(st, A, B, 5), 11)
	Duel.tick(st, 12) -- expired entries are removed
	check.eq(next(st.cool), nil)
	check.eq(Duel.request(st, A, B, 12), true)
end)


check.run("test_duel_combo_hit", function()
	-- weapons task 8 fix 1: any KH2 combo hit (Keyblade or melee weapon) counts, flagged by applyHit; no class list
	local A, B, C = {}, {}, {}
	local cur = { atk = A, victim = B, combo = true }
	check.eq(Duel.combo_hit(cur, B, A, true), true, "combo hit of my opponent")
	check.eq(Duel.combo_hit(cur, B, A, false), false, "not opponents")
	check.eq(Duel.combo_hit(nil, B, A, true), false, "no hit in progress")
	check.eq(Duel.combo_hit({ atk = A, victim = B }, B, A, true), false, "not flagged (another damage source)")
	check.eq(Duel.combo_hit(cur, C, A, true), false, "another victim")
	check.eq(Duel.combo_hit(cur, B, C, true), false, "another attacker")
end)
