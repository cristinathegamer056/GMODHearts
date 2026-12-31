-- Two versions of Sora's movement held against each other bit by bit: a wild run (all moves, forms, Limits, ledge, holds, hits, push, a boss, switches moved in the
-- middle of it; the client's side with its commands run again), everything networked written down for every command. Run it for both trees and compare the files.
--   luajit tests/lib/move_same.lua <tree> <built lua folder with kh2sora/gen> <out file> <seed> <server|client> <ticks>        (from this repo's root)
local TREE, G, OUT, SEED, SIDE, N = arg[1], arg[2] .. "/", arg[3], tonumber(arg[4]), arg[5], tonumber(arg[6])
package.path = "tests/?.lua;" .. TREE .. "/addon/kh2sora/lua/?.lua;" .. package.path
local X = require("lib.move_world")
local memo = {}
local function gen(p) if memo[p] == nil then local f = loadfile(G .. p) local v = false if f then setfenv(f, {}) v = f() end memo[p] = v or false end return memo[p] or nil end
local cv = {}
for l in io.lines(TREE .. "/addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end
cv.kh2sora_drive_max, cv.kh2sora_mp_max = 9, 200
require("kh2sora.core.netvars")
local server = SIDE == "server"
local W = X.new({ server = server, root = TREE .. "/addon/kh2sora/lua/", gen = gen, cv = cv, dt = X.f32(({ [0] = 1 / 33, 0.015, 0.01 })[SEED % 3]) })
local K, IN, V = W.K, X.IN, X.V
local seed = SEED * 7919 + 13
local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n end
local function pick(t) return t[rnd(#t) + 1] end
-- the place: steps, a wall to grab (ledge heights), a ramp, a hole, a low roof
W.boxes = { { V(300, -200, 0), V(500, 200, 16) }, { V(500, -200, 0), V(700, 200, 32) }, { V(-500, -300, 0), V(-300, 300, 90) }, { V(-300, 500, 0), V(300, 700, 130) }, { V(-100, -700, 80), V(100, -500, 100) },
	{ V(900, -900, 0), V(1000, 900, 300) } }
W.ramps = { { n = V(-0.4472136, 0, 0.8944272), c = -0.4472136 * -900, x0 = -900, x1 = -700, y0 = -400, y1 = 400 } }
W.hole = { 100, 260, 260, 420 }
K.AntiReady = K.AntiReady or function() return true end -- (sv_anti.lua is not here)
local names = {}
do -- a full loadout as sv_abil.lua writes it: from the menu's own encoder
	local env = W.env
	local AM = env.include("kh2sora/core/abilmenu.lua")
	local all = env.include("kh2sora/core/abil.lua")
	local set, few = {}, {}
	for n, d in pairs(all.DEFS) do if d.cat or d.growth then set[n] = d.max or 1 end end
	names[1], names[2], names[3] = "", AM.encode(AM.new_loadout(set)), AM.encode(AM.new_loadout({ dodgeroll = 1, highjump = 0, comboplus = 1, combomaster = 1, aerialrecovery = 1 }))
end
local ps = {}
for i = 1, 4 do ps[i] = W:player({ pos = { (i - 2) * 60, i * 20, 0 }, bot = i > 2 }) ps[i].nw2.kh2sora_abil = names[(i - 1) % 3 + 1] ps[i].info.kh2sora_music_range = ({ "12", "30", "6", "" })[i] end
local npcs = {}
for i = 1, 3 do npcs[i] = W:npc({ pos = { 150 * i, 100, 0 }, health = 50, kind = i == 3 and "nextbot" or "npc" }) end
W:npc({ pos = { 5000, 0, 0 } })
W:prop({ pos = { -100, 60, 0 }, mins = { -20, -20, 0 }, maxs = { 20, 20, 40 } })
local boss = SEED % 2 == 0 and W:boss({ pos = { 0, 300, 0 }, name = SEED % 4 == 0 and "axel" or "roxas" }) or nil
if boss then ps[1].nw2.kh2sora_boss = boss end
local gun = W:weapon("weapon_pistol", "pistol") gun.scripted = false
local BITS = { IN.JUMP, IN.ATTACK, IN.SPEED, IN.WEAPON1, IN.WEAPON2, IN.ALT1, IN.ATTACK2, IN.GRENADE1, IN.GRENADE2 }
local f = assert(io.open(OUT, "wb"))
local FLAGS = { "kh2sora_feature_roll", "kh2sora_feature_guard", "kh2sora_feature_drive", "kh2sora_feature_aircombo", "kh2sora_feature_airfinish", "kh2sora_feature_abilities_a", "kh2sora_feature_abilities_b",
	"kh2sora_feature_abilities_c", "kh2sora_feature_hud", "kh2sora_pvp", "kh2sora_feature_actorpush", "kh2sora_feature_lockon", "kh2sora_feature_combat", "kh2sora_feature_magic", "kh2sora_feature_ledge",
	"kh2sora_feature_battlestance", "kh2sora_feature_support", "kh2sora_feature_mpabil", "kh2sora_feature_keyblades", "kh2sora_feature_chaintime", "kh2sora_feature_items", "kh2sora_feature_fx", "kh2sora_debug_move" }
local modes = {}
local Pack = W.env.include("kh2sora/core/loco_pack.lua")
for t = 1, N do
	-- the world: npcs walk about, switches move, sometimes
	for i, e in ipairs(npcs) do
		if e.valid and rnd(3) == 0 then e.pos = V(e.pos.x + rnd(9) - 4, e.pos.y + rnd(9) - 4, 0) end
		if rnd(400) == 0 then e.pos = V(rnd(1200) - 600, rnd(1200) - 600, 0) e.disp = rnd(4) + 1 e.nw2["kh2sora_hostile" .. 1] = true end
		if rnd(900) == 0 then e.health = rnd(2) * 50 end
	end
	if boss and rnd(5) == 0 then boss.pos = V(boss.pos.x + rnd(21) - 10, boss.pos.y + rnd(21) - 10, 0) if rnd(40) == 0 then local z = rnd(3) * 90 boss.mins, boss.maxs = V(-16 + rnd(2) * 200, -16, z), V(16 + rnd(2) * 60 + 200, 16, z + 72) end if rnd(60) == 0 then boss.bits = pick({ 0, 0, 1, 2, 4, 8, 16, 32 }) end end
	if rnd(150) == 0 then local c = pick(FLAGS) local was = W.cv[c] W.cv[c] = (tonumber(was) or 0) == 0 and 1 or 0 if rnd(3) > 0 then W.back = W.back or {} W.back[#W.back + 1] = { t + 10 + rnd(60), c, was } end end
	if rnd(500) == 0 then W.cv[pick({ "kh2sora_valor_level", "kh2sora_wisdom_level", "kh2sora_master_level", "kh2sora_final_level", "kh2sora_limit_level" })] = rnd(7) + 1 end
	if rnd(700) == 0 then local a = pick({ "comboplus", "aircomboplus", "slapshot", "aerialsweep", "combomaster", "finishingplus" }) W.cv["kh2sora_ability_" .. a] = rnd(3) end
	if rnd(900) == 0 then W.cv.kh2sora_stance_range = pick({ 12, 12, 5, 25 }) end
	for i = #(W.back or {}), 1, -1 do if W.back[i][1] <= t then W.cv[W.back[i][2]] = W.back[i][3] table.remove(W.back, i) end end
	for i, p in ipairs(ps) do
		local m = p.mood
		if not m or m.t <= 0 then
			m = { t = 15 + rnd(90), fwd = 0, side = 0, turn = 0, mash = {} }
			local k = rnd(8)
			if k >= 2 then local a = rnd(8) * math.pi / 4 local s = rnd(4) == 0 and 5000 or 10000 m.fwd, m.side = math.cos(a) * s, math.sin(a) * s m.turn = rnd(5) - 2 end
			for _ = 1, rnd(4) do m.mash[#m.mash + 1] = { pick(BITS), 4 + rnd(24), 1 + rnd(8) } end
			p.mood = m
		end
		m.t = m.t - 1
		p.yaw = ((p.yaw or 0) + m.turn + 180) % 360 - 180
		local keys = 0
		for _, b in ipairs(m.mash) do if m.t % b[2] < b[3] then keys = bit.bor(keys, b[1]) end end
		if m.t % 7 == 0 and rnd(12) == 0 then keys = bit.bor(keys, IN.WEAPON2, IN.ALT1) end
		local imp = rnd(40) == 0 and 204 + rnd(47) or 0
		-- what others do to him
		if rnd(120) == 0 then
			p:SetHitReact(rnd(9)) p:SetHitKs1(rnd(200)) p:SetHitKs2(rnd(200)) local a = rnd(360) p:SetHitDir(V(math.cos(a), math.sin(a), 0)) p:SetHitSeq(p:GetHitSeq() + 1)
		end
		if rnd(200) == 0 then local a = rnd(360) p:SetBlockDir(V(math.cos(a), math.sin(a), 0)) p:SetBlockSeq(p:GetBlockSeq() + 1) end
		if rnd(100) == 0 then p:SetKS_connected(true) end
		if rnd(300) == 0 then p.pos = pick({ V(0, 0, 200), V(600, 0, 32), V(-400, 0, 90), V(0, 450, 0), V(150, 330, 0), V(-800, 0, 60), V(0, 0, 0), V(npcs[1].pos.x, npcs[1].pos.y, 0) }) end
		if rnd(150) == 0 then p.pos = pick({ V(-280, rnd(400) - 200, 20 + rnd(90)), V(rnd(400) - 200, 480, 40 + rnd(100)), V(0, -480, 20 + rnd(60)), V(280, 0, rnd(20)) }) p.yaw = rnd(360) end
		if rnd(60) == 0 and p.pos.z < -100 then p.pos = V(0, 0, 0) end
		if p.pos.z < -400 then p.pos = V(0, 0, 100) end
		if rnd(600) == 0 then p.movetype = 8 p.free = 5 + rnd(20) end
		if rnd(800) == 0 then p.alive = false p.free = 5 + rnd(20) end
		if rnd(800) == 0 then p.nw2.kh2sora_cap = 3 p.held = true p.free = 5 + rnd(30) end
		if rnd(900) == 0 then p.nw2.kh2sora_down = X.f32(W.time) p.free = 5 + rnd(30) end
		if rnd(900) == 0 then p.nw2.kh2sora_finish = X.f32(W.time) p.free = 60 + rnd(100) end
		if p.free then p.free = p.free - 1 if p.free <= 0 then p.free, p.movetype, p.alive, p.held = nil, 2, true, nil p.nw2.kh2sora_cap, p.nw2.kh2sora_down, p.nw2.kh2sora_finish = 0, 0, 0 end end
		if rnd(500) == 0 then p.weapon = pick({ p.keyblade, p.keyblade, gun, W.NULL }) end
		if rnd(500) == 0 then p.nw2.kh2sora_abil = pick(names) end
		if rnd(500) == 0 then p.nw2.kh2sora_kb = pick({ "00", "10", "n0", "20", "m0" }) end
		if rnd(90) == 0 then
			if server then
				if rnd(2) == 0 then K.DriveFill(p, 900) K.MPSet(p, 200) end
				p.kh2sora_drive_rate = nil
				local r = p:GetKS_form() == 3 and rnd(4) > 0 and 7 or rnd(8)
				if r < 6 then K.DriveRequest(p, 1, 1 + rnd(6), "t") elseif r == 6 then K.DriveRequest(p, 2, 0, "t") else K.DriveRequest(p, 3, 1 + rnd(5), "t") end
			else
				p:SetDriveReq(rnd(4) == 0 and 0 or p:GetKS_form() == 3 and 16 + 1 + rnd(5) or 1 + rnd(6)) p:SetDriveSeq(p:GetDriveSeq() + 1) p.nw2.kh2sora_mp, p.nw2.kh2sora_mpmax = 200, 200
			end
		end
		local c = { keys = keys, fwd = m.fwd, side = m.side, yaw = p.yaw, imp = imp }
		if server then W:cmd(p, c)
		else -- a client runs a command again when a snapshot comes: from the saved state, the same commands
			p.hist = p.hist or {}
			W.first = true
			p.hist[#p.hist + 1] = { W:save(p), c }
			W:cmd(p, c)
			if #p.hist >= 6 then
				local first = p.hist[1]
				W:restore(p, first[1])
				W.first = false
				for _, h in ipairs(p.hist) do W:cmd(p, { keys = h[2].keys, fwd = h[2].fwd, side = h[2].side, yaw = h[2].yaw, imp = h[2].imp }) f:write("r ", W:state(p), "\n") end
				W.first = true
				p.hist = {}
			end
		end
		local md = Pack.mode_name(p:GetMode()) or "none"
		modes[md .. "/" .. p:GetKS_form()] = (modes[md .. "/" .. p:GetKS_form()] or 0) + 1
		f:write(t, " ", i, " ", W:state(p), "\n")
	end
	for _, l in ipairs(W.logs) do f:write("L ", l, "\n") end
	W.logs = {}
	if W.sweeps then f:write("S ", W.sweeps, "\n") W.sweeps = nil end
	W:tick()
end
f:close()
local k = {} for m, n in pairs(modes) do k[#k + 1] = m .. "=" .. n end table.sort(k)
print(#k .. " mode/form: " .. table.concat(k, " "))
local miss = {} for m in pairs(W.missing) do miss[#miss + 1] = m end table.sort(miss) print("asked for, not there: " .. table.concat(miss, " "))
