-- The lock and the switch from the key to the Move hook: the real cl_input.lua makes the commands, the real sh_move.lua runs them as
-- the server (commands lost) and as the client (tests/lib/move_harness.lua). One press = one toggle, whatever the line drops.
local check = require("lib.check")
local H = require("lib.move_harness")
local ref = require("fixtures.combat_ref")
local PH = require("kh2sora.core.presshold")
local bit = require("bit")
local band = bit.band

-- ---------------------------------------------------------------- a client's input file, one instance per player
for k, v in pairs({ IN_ATTACK = 1, IN_JUMP = 2, IN_DUCK = 4, IN_FORWARD = 8, IN_BACK = 16, IN_USE = 32, IN_MOVELEFT = 512,
	IN_MOVERIGHT = 1024, IN_ATTACK2 = 2048, IN_RELOAD = 8192, IN_ALT1 = 16384, IN_SPEED = 131072, IN_WALK = 262144,
	IN_WEAPON1 = 1048576, IN_WEAPON2 = 2097152, IN_BULLRUSH = 4194304, MOUSE_MIDDLE = 109 }) do _G[k] = v end
local function client()
	local c = { kb = true, engine = false, lockable = true, pad = nil, m3 = false, n = 0, mx = 0, locked = false }
	local env = setmetatable({ CLIENT = true, SERVER = false }, { __index = _G })
	local function cv(n)
		local v = ({ kh2sora_layout = "jp", kh2sora_feature_lockon = 1, kh2sora_feature_weapons = 1 })[n]
		return { GetBool = function() return (tonumber(v) or 0) ~= 0 end, GetFloat = function() return tonumber(v) or 0 end,
			GetInt = function() return tonumber(v) or 0 end, GetString = function() return tostring(v or "") end }
	end
	env.GetConVar, env.CreateClientConVar = cv, cv
	env.hook = { Add = function(ev, _, fn) c[ev] = fn end }
	env.IsValid = function(e) return e ~= nil and e ~= false end
	env.RealTime = function() return 0 end
	env.input = { IsMouseDown = function() return c.m3 end }
	env.vgui = { CursorVisible = function() return false end }
	env.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	local me = { GetLockTarget = function() return c.locked end }
	env.LocalPlayer = function() return me end
	env.KH2Sora = { Log = function() end, IsSora = function() return true end, HasKeyblade = function() return c.kb end,
		EngineMoves = function() return c.engine end, LockWeapon = function() return c.lockable end,
		WeaponKind = function() return not c.kb and "gun" or nil end,
		TakeLivePress = function() local p = c.live or 0 c.live = 0 return p end,
		Pad = { Read = function() return c.pad end } }
	local fn = assert(loadfile("addon/kh2sora/lua/kh2sora/cl_input.lua"))
	setfenv(fn, env)()
	local function command(b, n)
		local o = { b = b }
		function o:CommandNumber() return n end
		function o:GetImpulse() return 0 end
		function o:KeyDown(k) return band(self.b, k) ~= 0 end
		function o:RemoveKey(k) self.b = band(self.b, bit.bnot(k)) end
		function o:GetButtons() return self.b end
		function o:SetButtons(x) self.b = x end
		function o:GetMouseX() return c.mx end
		for _, f in ipairs({ "SetForwardMove", "SetSideMove", "SetUpMove" }) do o[f] = function() end end
		c.CreateMove(o)
		return o.b
	end
	-- one tick: a scratch command, then the real one -> its buttons
	function c:tick(raw)
		command(raw or 0, 0)
		self.n = self.n + 1
		return command(raw or 0, self.n)
	end
	return c
end
local function pad(buttons, r2, rx) return { buttons = buttons or 0, lx = 0, ly = 0, rx = rx or 0, ry = 0, l2 = 0, r2 = r2 or 0 } end
local R1 = require("kh2sora.core.buttons").R1

-- ---------------------------------------------------------------- the Move hook
local function realm(server)
	local r = H.realm({ server = server, gen = { ["kh2sora/gen/combat.lua"] = { ptya = ref.ptya, motion = ref.motion, atkp = ref.atkp or {} } },
		cvars = { kh2sora_feature_combat = 1, kh2sora_feature_lockon = 1, kh2sora_debug_move = 1 } })
	r.cands, r.byId = {}, {}
	for i, x in ipairs({ -200, 0, 200 }) do
		r.byId[i] = H.ent({ index = i })
		r.cands[i] = { id = i, x = x, y = 70, z = 300, r = 50, h = 80, alive = true, kind = "enemy" }
	end
	r.env.KH2Sora.LockWeapon = function(p) return p.keyblade or p.gunlock end
	return r
end
local function counts(r)
	local lock, sw = 0, 0
	for _, l in ipairs(r.logs) do
		if l:find("^LOCK press") then
			lock = lock + tonumber(l:match("lock=(%d)"))
			sw = sw + math.abs(tonumber(l:match("sw=(%-?%d)")))
		end
	end
	return lock, sw
end
local function locked(r)
	local e = r.ply:GetLockTarget()
	return type(e) == "table" and e.valid ~= false and e.index or nil
end

for _, server in ipairs({ true, false }) do
	local side = server and " (server)" or " (client)"
	check.run("R1 once: one toggle, whatever 11 commands in a row are lost" .. side, function()
		for from = 1, 20 do
			for _, len in ipairs({ 0, 1, 5, 11 }) do
				local c, r = client(), realm(server)
				for i = 1, 40 do
					c.pad = pad((i >= 5 and i <= 7) and R1 or 0)
					local b = c:tick()
					if i < from or i >= from + len then r:cmd({ keys = b, n = i }) end
				end
				check.eq(locked(r) ~= nil, true, ("%d from %d"):format(len, from))
				if server then check.eq(counts(r), 1) end
				check.eq(r.ply:GetKS_sw_latch(), 0, "nothing kept"); check.eq(r.ply:GetKS_lock_latch(), false)
			end
		end
	end)

	check.run("switch by R2 + flick: one step per flick, the first commands lost" .. side, function()
		local c, r = client(), realm(server)
		local function run(n, p, lost)
			for i = 1, n do
				c.pad = p
				local b = c:tick()
				if i > (lost or 0) then r:cmd({ keys = b, n = c.n }) end
			end
		end
		run(5, pad()); run(3, pad(R1)); run(20, pad())
		check.eq(locked(r), 2, "the nearest")
		run(3, pad(0, 1, 1), 3); run(20, pad(0, 1, 0), 5)
		check.eq(locked(r), 3, "right")
		run(3, pad(0, 1, -1), 1); run(4, pad(0, 1, 0)); run(3, pad(0, 1, -1), 1); run(20, pad(0, 1, 0))
		check.eq(locked(r), 1, "left twice, 7 commands apart")
	end)

	check.run("a press made with nothing to lock does not count later" .. side, function()
		local c, r = client(), realm(server)
		r.cv.kh2sora_feature_lockon = 0
		c.pad = pad(); c:tick(); c.pad = pad(R1)
		for _ = 1, 3 do r:cmd({ keys = c:tick(), n = c.n }) end
		r.cv.kh2sora_feature_lockon = 1 -- on while the press is still held out
		c.pad = pad()
		for _ = 1, 20 do r:cmd({ keys = c:tick(), n = c.n }) end
		check.eq(locked(r), nil)
	end)

	check.run("noclip in the middle of a press" .. side, function()
		local c, r = client(), realm(server)
		local function run(n, p) for _ = 1, n do c.pad = p r:cmd({ keys = c:tick(), n = c.n }) end end
		run(5, pad()); run(3, pad(R1)); check.eq(locked(r) ~= nil, true)
		c.engine, r.ply.movetype = true, 8
		run(2, pad()); check.eq(locked(r), nil); check.eq(r.ply:GetKS_sw_latch(), 0, "the memory is gone with it")
		c.engine, r.ply.movetype = false, nil
		run(20, pad()); check.eq(locked(r), nil, "the old press does not come back")
		run(3, pad(R1)); run(5, pad()); check.eq(locked(r) ~= nil, true, "a new one does")
	end)
end

check.run("mouse 2: press locks, release unlocks, each once; IN_ATTACK2 never leaves with the Keyblade", function()
	local c, r = client(), realm(true)
	c.pad = nil
	for i = 1, 60 do
		c.locked = locked(r) ~= nil
		local down = (i >= 5 and i <= 8) or (i >= 30 and i <= 33)
		local b = c:tick(down and IN_ATTACK2 or 0)
		check.eq(band(b, IN_ATTACK2), 0, "command " .. i)
		if i ~= 5 and i ~= 34 then r:cmd({ keys = b, n = i }) end -- both presses' own commands are lost
		if i == 20 then check.eq(locked(r) ~= nil, true, "locked") end
	end
	check.eq(locked(r), nil, "unlocked"); check.eq(counts(r), 2)
end)

check.run("another weapon: mouse 2 stays its own, R1 / mouse 3 lock once", function()
	local c, r = client(), realm(true)
	c.kb, r.ply.keyblade, r.ply.gunlock = false, false, true
	for i = 1, 60 do
		c.m3 = i >= 5 and i <= 8
		c.pad = pad((i >= 30 and i <= 32) and R1 or 0)
		local b = c:tick(i == 12 and IN_ATTACK2 or 0)
		check.eq(band(b, IN_ATTACK2) ~= 0, i == 12)
		if i ~= 5 and i ~= 30 then r:cmd({ keys = b, n = i }) end
		if i == 20 then check.eq(locked(r) ~= nil, true) end
	end
	check.eq(locked(r), nil); check.eq(counts(r), 2)
end)

check.run("the test press (kh2sora_dbg_mash r1 / flick / both): as R1 and the flick, none kept from a vehicle", function()
	for _, kb in ipairs({ true, false }) do
		local c, r = client(), realm(true)
		c.kb, r.ply.keyblade, r.ply.gunlock = kb, kb, true
		local function run(n, live)
			for i = 1, n do
				if i == 1 then c.live = live end
				r:cmd({ keys = c:tick(), n = c.n })
			end
		end
		run(20, 0); run(20, R1); check.eq(locked(r), 2)
		run(20, 0x40000); check.eq(locked(r), 3, "right"); run(5, 0x80000); run(20, 0x80000); check.eq(locked(r), 1, "left twice")
		c.engine, r.ply.movetype = true, 8; run(5, R1 + 0x40000); c.engine, r.ply.movetype = false, nil
		run(20, 0); check.eq(locked(r), nil); check.eq(counts(r), 1)
	end
end)

check.run("the Keyblade is put away in the middle of a press", function()
	for _, lockable in ipairs({ true, false }) do
		local c, r = client(), realm(true)
		r.ply.gunlock = lockable
		for i = 1, 60 do
			c.pad = pad((i >= 5 and i <= 7) and R1 or 0)
			-- the server takes it at command 8, the client hears of it 6 commands later
			if i == 8 then r.ply.keyblade = false end
			if i == 14 then c.kb, c.lockable = false, lockable end
			local b = c:tick()
			check.eq(band(b, IN_ATTACK2), 0, "no secondary of the gun")
			if i >= 14 and not lockable then check.eq(band(b, PH.MASK), 0, "no press left, command " .. i) end
			r:cmd({ keys = b, n = i })
		end
		check.eq(counts(r), 1, "once")
		check.eq(locked(r) ~= nil, lockable)
	end
end)

check.run("a client's prediction, run again from the server's state, never shows a second toggle", function()
	local ping, c, sv, cl = 8, client(), realm(true), realm(false)
	local cmds, snaps, toggles, was = {}, {}, 0, nil
	for i = 1, 120 do
		c.pad = pad(((i >= 10 and i <= 12) or (i >= 60 and i <= 62)) and R1 or 0)
		c.locked = locked(cl) ~= nil
		cmds[i] = c:tick()
		local k = i - ping -- the server runs command k now; the first 5 of the first press and 1 of the second are lost
		if k >= 1 then
			if not ((k >= 10 and k <= 14) or k == 60) then sv:cmd({ keys = cmds[k], n = k }) end
			snaps[k] = sv:save()
		end
		-- the client gets the state of 2 * ping commands ago and runs the rest again
		local a = i - 2 * ping
		if a >= 1 then
			cl:restore(snaps[a])
			cl.n = a
			for j = a + 1, i do cl:cmd({ keys = cmds[j], n = j }) end
		else
			cl:cmd({ keys = cmds[i], n = i })
		end
		local now = locked(cl) ~= nil
		if now ~= (was or false) then toggles = toggles + 1 end
		was = now
	end
	check.eq(toggles, 2, "on and off, nothing between"); check.eq(locked(sv), nil); check.eq(counts(sv), 2)
end)

check.run("3 players on one server, random loss: each his own presses", function()
	for _, seed in ipairs({ 1, 2, 3, 4, 5 }) do
		math.randomseed(seed)
		local r, pl = realm(true), {}
		for i = 1, 3 do
			pl[i] = { c = client(), ply = i == 1 and r.ply or H.player(r.env, "p" .. i), made = 0, got = 0, left = 0, seen = {}, next = 5 + math.random(30) }
			pl[i].ply.index = i
		end
		for i = 1, 3000 do
			for _, p in ipairs(pl) do
				local on = i >= p.next and i < p.next + 3 and i < 2900
				if i == p.next and i < 2900 then p.made = p.made + 1 end
				if on and i == p.next then p.from = i end
				if i >= p.next + 3 then p.next = i + 15 + math.random(60) end
				p.c.pad = pad(on and R1 or 0)
				local b = p.c:tick()
				if p.left == 0 and math.random() < 0.03 then p.left = math.random(8) end
				if p.left > 0 then
					p.left = p.left - 1
				else
					r.ply, r.logs = p.ply, {}
					r:cmd({ keys = b, n = i })
					p.got = p.got + counts(r)
					if p.from and i < p.from + PH.HOLD then p.seen[p.from] = true end
				end
			end
		end
		for k, p in ipairs(pl) do -- every press of which one command came; a press with all 12 lost (two bursts in a row) is gone
			local want = 0
			for _ in pairs(p.seen) do want = want + 1 end
			check.eq(p.got, want, "seed " .. seed .. " player " .. k)
			check.eq(want >= p.made - 2 and p.made > 30, true, "made " .. p.made .. ", came " .. want)
		end
	end
end)
