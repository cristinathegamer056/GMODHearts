-- Who may spawn a boss and when (core/bossspawn.lua): spec decision 9 (anyone; host setting admins only; ONE fight per
-- server), decisions 4 / 12 (fighters = Sora / Roxas players inside the ring when it forms, at most the host's max).
-- Plan 2 Review Focus 5: two players spawning a boss at the same moment, the second is refused.
local check = require("lib.check")
local BossSpawn = require("kh2sora.core.bossspawn")

local function req(t)
	local r = { feature = true, admins = false, admin = false, name = "roxas", mode = "story", known = true, story = true }
	for k, v in pairs(t or {}) do r[k] = v end
	return r
end

check.run("refusals in order: feature off, admins only, a bad mode, a boss without a build, a fight already on", function()
	local slot = BossSpawn.new()
	check.eq(select(2, BossSpawn.try(slot, req({ feature = false }), 1)), "off")
	check.eq(select(2, BossSpawn.try(slot, req({ admins = true }), 1)), "admins")
	check.eq((BossSpawn.try(slot, req({ admins = true, admin = true }), 1)), true, "an admin may")
	BossSpawn.release(slot)
	check.eq(select(2, BossSpawn.try(slot, req({ mode = "hard" }), 1)), "mode")
	check.eq(select(2, BossSpawn.try(slot, req({ known = false }), 1)), "unknown")
	check.eq(select(2, BossSpawn.try(slot, req({ story = false }), 1)), "story", "only for developers yet")
	check.eq(BossSpawn.refuse_line("story"), "The story fight comes in a later update.")
	check.eq((BossSpawn.try(slot, req({ story = false, mode = "data" }), 1)), true); BossSpawn.release(slot)
	check.eq(slot.busy, nil, "a refusal claims nothing")
	for _, why in ipairs({ "off", "admins", "mode", "unknown", "story", "fight", "nofighters" }) do
		local line = BossSpawn.refuse_line(why)
		check.eq(type(line) == "string" and #line > 0 and line:find("kh2sora_") == nil, true, why)
	end
end)

check.run("second spawn refused while a fight is on; free again when it ends", function()
	local slot = BossSpawn.new()
	check.eq((BossSpawn.try(slot, req(), 1)), true)
	local ok, why = BossSpawn.try(slot, req({ name = "roxas", mode = "data" }), 2)
	check.eq(ok, false); check.eq(why, "fight")
	BossSpawn.release(slot)
	check.eq((BossSpawn.try(slot, req(), 2)), true, "after the fight")
end)

check.run("two players at the same moment: the first claims before its ring search, the second is refused (Focus 5)", function()
	local slot = BossSpawn.new()
	local a = { BossSpawn.try(slot, req(), 1) } -- player 1's request: claimed, ring search / entity not made yet
	local b = { BossSpawn.try(slot, req(), 2) } -- player 2's, the same tick
	check.eq(a[1], true); check.eq(b[1], false); check.eq(b[2], "fight"); check.eq(slot.busy.by, 1)
	BossSpawn.release(slot) -- player 1's ring was refused: the slot is free at once
	check.eq((BossSpawn.try(slot, req(), 2)), true)
end)

check.run("level: Story = the host's level (1..99), Data stays 99 (spec decision 2)", function()
	check.eq(BossSpawn.level("story", 49), 49); check.eq(BossSpawn.level("story", 0), 1); check.eq(BossSpawn.level("story", 120), 99)
	check.eq(BossSpawn.level("data", 49), 99)
end)

check.run("fighters: Sora / Roxas players inside, alive, the nearest first up to the max; the others are pushed out", function()
	local inside = function(p) return p.x * p.x + p.y * p.y <= 100 * 100 end
	local c = {
		{ id = 1, x = 50, y = 0, sora = true, alive = true },
		{ id = 2, x = 10, y = 0, sora = true, alive = true },
		{ id = 3, x = 20, y = 0, sora = false, alive = true }, -- a normal GMod player: watches from outside
		{ id = 4, x = 500, y = 0, sora = true, alive = true }, -- outside: not in, not pushed
		{ id = 5, x = 30, y = 0, sora = true, alive = false }, -- dead: not a fighter
		{ id = 6, x = 40, y = 0, sora = true, alive = true },
	}
	local f, o = BossSpawn.fighters(c, inside, 2)
	check.eq(table.concat(f, ","), "2,6")
	table.sort(o)
	check.eq(table.concat(o, ","), "1,3,5", "over the max and non-Sora inside are pushed out")
	f = BossSpawn.fighters(c, inside, 8)
	check.eq(table.concat(f, ","), "2,6,1")
end)

-- Task 0 item 3 (plan 3): one spawn request per player per COOLDOWN seconds (a spamming client)
check.run("per-player cooldown on spawn requests", function()
	local slot = BossSpawn.new()
	check.eq(BossSpawn.COOLDOWN, 1)
	check.eq(BossSpawn.cooldown(slot, 7, 10.0), true, "the first")
	check.eq(BossSpawn.cooldown(slot, 7, 10.5), false, "half a second later")
	check.eq(BossSpawn.cooldown(slot, 8, 10.5), true, "another player is not held")
	check.eq(BossSpawn.cooldown(slot, 7, 11.0), true, "a second after the first")
	check.eq(BossSpawn.cooldown(slot, 7, 11.2), false)
	check.eq(BossSpawn.cooldown(slot, 7, 5.0), true, "the clock went back (a new map): not held")
end)

check.run("who may call one: -1 = everyone, on a dedicated server admins; 0 = everyone, 1 = admins, wherever", function()
	for _, c in ipairs({ { -1, false, false }, { -1, true, true }, { 0, true, false }, { 0, false, false }, { 1, true, true }, { 1, false, true } }) do
		check.eq(BossSpawn.admins(c[1], c[2]), c[3], c[1] .. " " .. tostring(c[2]))
	end
	check.eq(BossSpawn.refuse_line("admins"), "Only admins can call a boss on this server.")
end)

check.run("a boss with one fight only (Axel: Data): the other is refused as no such fight, before anything about a later update", function()
	local slot = BossSpawn.new()
	for _, dev in ipairs({ true, false }) do
		check.eq(select(2, BossSpawn.try(slot, req({ name = "axel", mode = "story", modes = { data = true }, story = dev }), 1)), "mode")
	end
	check.eq(select(2, BossSpawn.try(slot, req({ name = "axel", mode = "data", modes = { data = true }, known = false, off = true }), 1)), "bossoff")
	check.eq(BossSpawn.refuse_line("bossoff"), "This boss is switched off on this server.")
	check.eq(slot.busy, nil)
	check.eq((BossSpawn.try(slot, req({ name = "axel", mode = "data", modes = { data = true } }), 1)), true)
end)

check.run("the one who called him always fights, when he may at all: in place of the farthest; else the list is as it was", function()
	local inside = function(p) return p.x < 1000 end
	local function list(n, o) local c = {}; for i = 1, n do c[i] = { id = i, x = 10 * i, y = 0, sora = true, alive = true } end for k, v in pairs(o or {}) do c[n][k] = v end return c end
	local function ids(c, max, caller) local f, push = BossSpawn.fighters(c, inside, max, caller); return table.concat(f, " ") .. " | " .. table.concat(push, " ") end
	check.eq(ids(list(10), 8, 10), "1 2 3 4 5 6 7 10 | 8 9"); check.eq(ids(list(10), 8, 3), "1 2 3 4 5 6 7 8 | 9 10")
	check.eq(ids(list(10), 8, nil), "1 2 3 4 5 6 7 8 | 9 10", "the console"); check.eq(ids(list(4), 8, 4), "1 2 3 4 | "); check.eq(ids(list(3), 1, 3), "3 | 1 2"); check.eq(ids(list(1), 8, 1), "1 | ")
	for _, o in ipairs({ { sora = false }, { alive = false }, { duel = true } }) do check.eq(ids(list(10, o), 8, 10), "1 2 3 4 5 6 7 8 | 10 9") end
	check.eq(ids(list(10, { x = 5000 }), 8, 10), "1 2 3 4 5 6 7 8 | 9", "he stands outside")
end)

check.run("whoever asked for it is told when the one fight begins and ends (sv_boss.lua: the clients' menus)", function()
	local told = {}
	local slot = BossSpawn.new(function(on) told[#told + 1] = tostring(on) end)
	BossSpawn.try(slot, req({ admins = true }), 1); check.eq(#told, 0, "a refusal says nothing")
	BossSpawn.try(slot, req(), 1); BossSpawn.try(slot, req(), 2); check.eq(table.concat(told, " "), "true"); BossSpawn.release(slot); check.eq(table.concat(told, " "), "true false")
end)

check.run("a fight with KH2's own level: the host's setting does not count", function()
	check.eq(BossSpawn.level("story", 49, 80), 80); check.eq(BossSpawn.level("story", 1, 80), 80); check.eq(BossSpawn.level("story", 60), 60); check.eq(BossSpawn.level("data", 60), 99)
end)
