-- core/presshold.lua: a press goes out in some commands and counts once, also when the server drops commands (random loss, bursts,
-- the last command run again), for any number of players.
local check = require("lib.check")
local PH = require("kh2sora.core.presshold")

-- sent[i] = { val, phase } of command i; presses = { [command] = value }
local function sent(presses, n, h)
	h = h or PH.new()
	local t = {}
	for i = 1, n do t[i] = { PH.send(h, presses[i], i) } end
	return t
end
-- the commands that arrive (lost(i) = this one does not; again = the server runs the last one in its place) -> "v v v"
local function counted(cmds, lost, again)
	local mem, out, last, v = 0, {}, { 0, 0 }, nil
	for i, c in ipairs(cmds) do
		if lost and lost(i) then c = again and last or nil else last = c end
		if c then
			v, mem = PH.press(mem, c[1], c[2])
			if v ~= 0 then out[#out + 1] = v end
		end
	end
	return table.concat(out, " ")
end

check.run("held for 12 commands, from the press's own command on", function()
	local t, n = sent({ [3] = 1 }, 40), 0
	check.eq(PH.HOLD, 12)
	for i, c in ipairs(t) do
		check.eq(c[1], (i >= 3 and i < 15) and 1 or 0, "command " .. i)
		n = n + c[1]
	end
	check.eq(n, 12)
	check.eq(counted(t), "1")
end)

check.run("any 11 of the 12 lost: still one press", function()
	local t = sent({ [3] = 1 }, 40)
	for _, again in ipairs({ false, true }) do
		for a = 1, 40 do
			for b = a, math.min(a + 10, 40) do
				check.eq(counted(t, function(i) return i >= a and i <= b end, again), "1", a .. ".." .. b)
			end
		end
		check.eq(counted(t, function(i) return i % 2 == 0 end, again), "1")
	end
	check.eq(counted(t, function(i) return i >= 3 and i <= 14 end), "", "all 12 lost: the press is lost")
end)

check.run("presses close together each count (the phase bit), at once", function()
	for gap = 1, 30 do
		check.eq(counted(sent({ [3] = 1, [3 + gap] = 1, [3 + 2 * gap] = 1 }, 100)), "1 1 1", "gap " .. gap)
	end
	check.eq(counted(sent({ [3] = 1, [5] = 2, [7] = 1 }, 40)), "1 2 1")
	-- the one in the middle lost whole: another value after it still counts
	check.eq(counted(sent({ [3] = 1, [5] = 2, [7] = 3 }, 40), function(i) return i == 5 or i == 6 end), "1 3")
	local t = sent({ [3] = 1, [8] = 1 }, 40)
	check.eq(t[8][1], 1, "no empty command before the second"); check.eq(t[7][2] ~= t[8][2], true, "another phase")
	-- magic1's rule lost the second of two equal presses when its one empty command was dropped
	for k = 3, 12 do check.eq(counted(t, function(i) return i == k end), "1 1", "command " .. k .. " lost") end
end)

check.run("a press lost whole does not take the next one with it", function()
	local t = sent({ [3] = 1, [30] = 1, [60] = 1 }, 100)
	check.eq(counted(t, function(i) return i >= 30 and i <= 41 end), "1 1")
end)

check.run("a pause ends the hold (a menu, noclip: no command goes through send)", function()
	-- the reviewer's case: the press, 5 commands, then the sender is not asked for 3 / 300 commands, then again
	for _, pause in ipairs({ 1, 3, 300 }) do
		local h, t = PH.new(), {}
		for i = 1, 5 do t[i] = { PH.send(h, i == 1 and 1 or 0, i) } end
		for i = 6, 5 + pause do t[i] = { 0, 0 } end
		for i = 6 + pause, 40 + pause do t[i] = { PH.send(h, 0, i) } end
		check.eq(counted(t), "1", "pause " .. pause)
		t[#t + 1] = { PH.send(h, 1, #t + 1) }
		check.eq(counted(t), "1 1", "the next press")
	end
end)

check.run("busy: a command that has no room (an impulse of the engine) neither ends nor doubles a press", function()
	local h, t = PH.new(), {}
	for i = 1, 40 do -- the flashlight in commands 3 and 7
		local busy = i == 3 or i == 7
		local v, p = PH.send(h, i == 3 and 4 or 0, i, busy)
		check.eq(not busy or v == 0, true)
		if busy then v = nil end -- the receiver sees somebody else's value
		t[i] = { v, p }
	end
	check.eq(t[4][1], 4, "one command later")
	local mem, n, v = 0, 0, nil
	for i = 1, 40 do
		v, mem = PH.press(mem, t[i][1], t[i][2])
		if v ~= 0 then n = n + 1 check.eq(v, 4) end
	end
	check.eq(n, 1)
end)

check.run("impulses: a spell twice, an item, the flashlight in between", function()
	local seen = {}
	for n = 231, 250 do
		for p = 0, 1 do
			local i = PH.impulse(n, p)
			check.eq(i > 203 and i <= 255 and not seen[i], true); seen[i] = true
			local v, q = PH.from_impulse(i)
			check.eq(v, n); check.eq(q, p)
		end
	end
	for _, i in ipairs({ 100, 101, 203 }) do check.eq(PH.from_impulse(i), nil) end
	check.eq((PH.from_impulse(251)), PH.TRINITY, "the menu's Limit row (sh_trinity.lua)")
	local want, light = { [3] = 241, [8] = 241, [10] = 233 }, { [3] = 100, [9] = 100, [14] = 100 }
	for lost = 0, 20 do
		local h, mem, out = PH.new(), 0, {}
		for i = 1, 40 do
			local v, p = PH.send(h, want[i], i, light[i] ~= nil)
			local imp = light[i] or (v ~= 0 and PH.impulse(v, p) or 0)
			if i ~= lost then
				v, mem = PH.press(mem, PH.from_impulse(imp))
				if v ~= 0 then out[#out + 1] = v end
			end
		end
		-- (8, then the flashlight in 9, then the item in 10: the second spell has the one command 8)
		check.eq(table.concat(out, " "), lost == 8 and "241 233" or "241 241 233", "lost " .. lost)
	end
end)

-- ---------------------------------------------------------------- buttons: the lock and the switch
local function mv(b) return { KeyDown = function(_, k) return math.floor(b / k) % 2 == 1 end } end

check.run("the lock and the switch at once, each with its own phase", function()
	local h, mem, locks, sws = PH.lock_sender(), 0, 0, {}
	local want = { lock = { [3] = true, [9] = true, [40] = true }, sw = { [3] = 1, [8] = -1, [10] = -1, [41] = 1 } }
	for i = 1, 60 do
		local b = PH.put(h, 2048 + 1, want.lock[i], want.sw[i] or 0, i)
		check.eq(b % 2, 1, "other buttons stay"); check.eq(math.floor(b / 2048) % 2, 1, "IN_ATTACK2 is not ours")
		local l, s
		l, s, mem = PH.read(mv(b), mem)
		check.eq(l, want.lock[i] or false, "lock " .. i); check.eq(s, want.sw[i] or 0, "switch " .. i)
		if l then locks = locks + 1 end
		if s ~= 0 then sws[#sws + 1] = s end
	end
	check.eq(locks, 3); check.eq(table.concat(sws, " "), "1 -1 -1 1"); check.eq(mem, 0)
end)

check.run("put strips the raw keys", function()
	local all = PH.LOCK + PH.RIGHT + PH.LEFT + PH.LOCK_ODD + PH.SW_ODD
	check.eq(PH.put(PH.lock_sender(), all + 8, false, 0, 1), 8)
	check.eq(PH.MASK, all)
end)

check.run("the memory shares the switch latch's netvar", function()
	local seen = {}
	for sw = -1, 1 do
		for mem = 0, 23 do
			local v = PH.pack(sw, mem)
			check.eq(v, math.floor(v)); check.eq(seen[v], nil); seen[v] = true
			local s, m = PH.unpack(v)
			check.eq(s, sw); check.eq(m, mem)
		end
	end
	check.eq(PH.pack(0, 0), 0, "the reset value = nothing seen")
end)

-- ---------------------------------------------------------------- random loss: 4 players, packets as the engine sends them
-- packet = `new` new commands + 2 older ones again (cl_cmdbackup 2, PUBLIC); a packet is lost with chance p, or in bursts of
-- `burst` packets. `hold` 1 = main before this fix. -> presses sent, counted, counted twice
local function play(rng, p, burst, new, hold, again, n)
	local h, mem, got, last = PH.new(), 0, {}, { 0, 0 }
	local cmds, made, left, upto = {}, {}, 0, 0
	local nextp, sign = 5 + rng(20), 1
	for i = 1, n do
		local v = 0
		if i == nextp then
			sign = rng(2)
			v, made[#made + 1] = sign, i
			nextp = i + 2 + rng(40)
		end
		local val, ph = PH.send(h, v, i)
		if hold == 1 then val = v end
		cmds[i] = { val, ph, made[#made] }
		if i % new == 0 then
			if left == 0 and rng() < p / burst then left = burst end
			if left > 0 then
				left = left - 1
			else
				for k = upto + 1, i do
					local c = cmds[k]
					if k <= i - new - 2 then c = again and last or nil end -- too old for the backup: dropped
					if c then
						last = c
						local w
						if hold == 1 then w = (k > i - new - 2) and c[1] or 0 else w, mem = PH.press(mem, c[1], c[2]) end
						if w ~= 0 then got[c[3]] = (got[c[3]] or 0) + 1 end
					end
				end
				upto = i
			end
		end
	end
	local ok, twice, sure = 0, 0, 0
	for _, i in ipairs(made) do
		if i < n - 60 then
			sure = sure + 1
			if got[i] then ok = ok + 1 end
			if (got[i] or 0) > 1 then twice = twice + 1 end
		end
	end
	return sure, ok, twice
end

check.run("random loss and bursts, 4 players: what one command loses the hold keeps, and nothing counts twice", function()
	local rep = os.getenv("KH2SORA_LOSS") ~= nil
	for _, c in ipairs({ { 0, 1, 1 }, { 0.01, 1, 1 }, { 0.05, 1, 1 }, { 0.05, 4, 1 }, { 0.01, 1, 3 }, { 0.05, 1, 3 }, { 0.05, 3, 3 }, { 0.2, 1, 3 } }) do
		for _, again in ipairs({ false, true }) do
			local sum = { [1] = { 0, 0, 0 }, [12] = { 0, 0, 0 } }
			for pl = 1, 4 do
				for _, hold in ipairs({ 1, 12 }) do
					math.randomseed(1000 * pl + 7)
					local a, b, d = play(math.random, c[1], c[2], c[3], hold, again, 40000)
					local s = sum[hold]
					s[1], s[2], s[3] = s[1] + a, s[2] + b, s[3] + d
				end
			end
			local o, h = sum[1], sum[12]
			local name = ("loss %g%% in bursts of %d, %d commands a packet, again=%s"):format(c[1] * 100, c[2], c[3], tostring(again))
			if rep then
				print(("LOSS %s: presses %d, lost with one command %.2f%%, held %.3f%%, twice %d"):format(name, h[1],
					100 * (1 - o[2] / o[1]), 100 * (1 - h[2] / h[1]), h[3]))
			end
			check.eq(h[3], 0, name .. ": twice")
			check.eq(h[2] >= o[2], true, name .. ": not worse")
			if c[1] == 0 then check.eq(h[2], h[1], name) end
		end
	end
end)
