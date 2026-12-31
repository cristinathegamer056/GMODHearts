-- core/follow.lua (D-BOSS-689): a beaten player's view follows a friend who still fights.
local check = require("lib.check")
local F = require("kh2sora.core.follow")
local DT = 1 / 60
local function free(_, e) return e end
local function round(R) -- a round room's wall, 2 u before it (Ring.eye's rule)
	return function(c, e)
		if e.x ^ 2 + e.y ^ 2 <= (R - 2) ^ 2 then return e end
		local lo, hi = 0, 1
		for _ = 1, 40 do local m = (lo + hi) / 2; local x, y = c.x + (e.x - c.x) * m, c.y + (e.y - c.y) * m; if x * x + y * y <= (R - 2) ^ 2 then lo = m else hi = m end end
		return { x = c.x + (e.x - c.x) * lo, y = c.y + (e.y - c.y) * lo, z = c.z + (e.z - c.z) * lo }
	end
end
local function angle(a, b) return math.abs((b - a + 180) % 360 - 180) end
local function off(pos, yaw, to) return angle(yaw, math.deg(math.atan2(to.y - pos.y, to.x - pos.x))) end -- how far from the middle of the picture
local FROM = { pos = { x = 0, y = 300, z = 60 }, pitch = 10, yaw = 200 }

check.run("whom: the nearest to his body, the same one as long as he fights; then the next; nobody: nil", function()
	local a, b, st = { id = 1, x = 500, y = 0, z = 0 }, { id = 2, x = 100, y = 0, z = 0 }, F.new()
	local at = { x = 0, y = 0, z = 0 }
	check.eq(F.pick(st, { a, b }, at), 2); st.id = 2; b.x = 2000; check.eq(F.pick(st, { a, b }, at), 2, "he runs away: still he"); check.eq(F.pick(st, { a }, at), 1); check.eq(F.pick(st, {}, at), nil)
end)

check.run("from his last picture softly to behind the friend, both in the picture; never a jump", function()
	local st, friend, boss = F.new(), { x = 400, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }
	local pos, pitch, yaw = F.view(st, { dt = DT, id = 1, friend = friend, boss = boss, wall = free, from = FROM })
	check.near(pos.x, 0, 3); check.near(pos.y, 300, 3); check.near(yaw, 200, 2)
	for n = 1, 90 do
		local p, q, y = F.view(st, { dt = DT, id = 1, friend = friend, boss = boss, wall = free })
		check.eq(math.sqrt((p.x - pos.x) ^ 2 + (p.y - pos.y) ^ 2 + (p.z - pos.z) ^ 2) < 16, true, "step " .. n); check.eq(angle(yaw, y) < 5, true)
		pos, pitch, yaw = p, q, y
	end
	check.eq(pos.x > friend.x + 150, true, "behind him"); check.near(pos.y, 0, 1); check.eq(off(pos, yaw, boss) < 1, true); check.eq(off(pos, yaw, friend) < 1, true)
	check.eq(pos.z > 80 and pitch > 0 and pitch < 25, true)
end)

check.run("he runs round the boss, through him, and the boss flies: the picture turns, but never faster than SPIN, and the friend stays in it", function()
	local st, yaw = F.new(), nil
	for n = 0, 900 do
		local t = n * DT
		local friend = n < 600 and { x = 300 * math.cos(t), y = 300 * math.sin(t), z = 0 } or { x = 300 * math.cos(10) * (1 - (n - 600) / 100), y = 300 * math.sin(10) * (1 - (n - 600) / 100), z = 0 }
		local boss = { x = 0, y = 0, z = n > 300 and n < 500 and 600 or 0 }
		local pos, pitch, y = F.view(st, { dt = DT, id = 1, friend = friend, boss = boss, wall = free, from = n == 0 and { pos = { x = 490, y = 0, z = 100 }, pitch = 8, yaw = 180 } or nil })
		if n > 80 then
			check.eq(angle(yaw, y) <= F.SPIN * DT + 1e-6, true, "turn at " .. n)
			if n < 600 then check.eq(off(pos, y, friend) < 25, true, "friend at " .. n); check.eq(off(pos, y, boss) < 40, true, "boss at " .. n) end
			local up = -math.deg(math.atan2(friend.z + 48 - pos.z, math.sqrt((friend.x - pos.x) ^ 2 + (friend.y - pos.y) ^ 2)))
			check.eq(math.abs(up - pitch) < 30, true, "not out of it above or below, " .. n)
		end
		yaw = y
	end
end)

check.run("the walls hold it, at once; away from them it goes back slowly", function()
	local st, R, last = F.new(), 400, nil
	for n = 0, 600 do
		local a = n * DT
		local r = n < 400 and 380 or math.max(100, 380 - (n - 400) * 6)
		local pos = F.view(st, { dt = DT, id = 1, friend = { x = r * math.cos(a), y = r * math.sin(a), z = 0 }, boss = { x = 0, y = 0, z = 0 }, wall = round(R), from = n == 0 and { pos = { x = 300, y = 0, z = 60 }, pitch = 5, yaw = 180 } or nil })
		check.eq(math.sqrt(pos.x ^ 2 + pos.y ^ 2) <= R, true, "inside at " .. n)
		if last and n > 80 then check.eq(math.sqrt((pos.x - last.x) ^ 2 + (pos.y - last.y) ^ 2 + (pos.z - last.z) ^ 2) < 14, true, "soft at " .. n) end
		last = pos
	end
end)

check.run("the friend is beaten: softly to the next; he is put somewhere else: softly after him; nobody left: it stands still; never one: nothing", function()
	local st, boss = F.new(), { x = 0, y = 0, z = 0 }
	check.eq(F.view(st, { dt = DT, wall = free, from = FROM }), nil)
	local pos
	local function go(id, f, n)
		for _ = 1, n do
			local p = F.view(st, { dt = DT, id = id, friend = f, boss = boss, wall = free, from = FROM })
			if pos then check.eq(math.sqrt((p.x - pos.x) ^ 2 + (p.y - pos.y) ^ 2 + (p.z - pos.z) ^ 2) < 45, true) end
			pos = p
		end
	end
	go(1, { x = 400, y = 0, z = 0 }, 120); check.eq(pos.x > 550, true)
	go(2, { x = -400, y = 0, z = 0 }, 1); check.eq(pos.x > 540, true); go(2, { x = -400, y = 0, z = 0 }, 90); check.eq(pos.x < -550, true)
	go(2, { x = 0, y = 500, z = 0 }, 1); check.eq(pos.x < -540, true); go(2, { x = 0, y = 500, z = 0 }, 90); check.eq(pos.y > 650, true)
	local x, y = pos.x, pos.y; go(nil, nil, 30); check.eq(pos.x, x); check.eq(pos.y, y)
	go(1, { x = 400, y = 0, z = 0 }, 1); check.near(pos.x, x, 3)
end)

check.run("when, and the line that says how to go back", function()
	check.near(F.start(0), 0.5, 1e-9); check.near(F.start(1.4), 1.9, 1e-9)
	check.eq(F.hint("ps", "SPACE"), "Watching the fight. Press any button to go back."); check.eq(F.hint("xbox"), F.hint("ps"))
	check.eq(F.hint("kb", "SPACE"), "Watching the fight. Click or press Space to go back."); check.eq(F.hint("kb"), F.hint("kb", "space")); check.eq(F.hint("kb", "f"), "Watching the fight. Click or press F to go back.")
end)
