-- The two distances of the player feedback (s10): how near an enemy must be for the battle stance (the host's, predicted) and for the
-- battle music (each player's own). At KH2's 1200 cm nothing may differ from before, tick for tick; everything else that reads KS_bmode
-- (the Drive rules, Anti Form, the put away Keyblade) keeps KH2's 1200 cm whatever the two say.
local check = require("lib.check")
local BS = require("kh2sora.core.bstance")
local Units = require("kh2sora.core.units")
local H = require("lib.move_harness")
local NW = "kh2sora_music_fight"

check.run("metres -> KH cm: 12 = KH2's own; limits, nonsense and nothing = KH2's own", function()
	check.eq(BS.range_cm(12), 1200); check.eq(BS.range_cm("12"), 1200); check.eq(BS.range_cm(30.4), 3000); check.eq(BS.range_cm(12.3), 1200)
	check.eq(BS.range_cm(1), 300); check.eq(BS.range_cm(99999), 5000)
	for _, v in ipairs({ "", "x", 0, -5, 0 / 0, false }) do check.eq(BS.range_cm(v), 1200, tostring(v)) end
	check.eq(BS.range_cm(nil), 1200)
	check.eq(BS.want(true, 1500), false); check.eq(BS.want(true, 1500, 2000), true); check.eq(BS.want(true, 2000, 2000), false); check.eq(BS.want(true, 800, 500), false)
end)

check.run("the stance rides in KS_btimer: the same as KH2's = the very same number as before; every state comes back", function()
	for m = 0, 1 do
		for t = 0, 120, 5 do
			check.eq(BS.pack({ mode = m, timer = t }, nil), t)
			check.eq(BS.pack({ mode = m, timer = t }, { mode = m, timer = t }), t)
			check.eq(BS.look(m, t), m)
			for lm = 0, 1 do
				for lt = 0, 120, 8 do
					local p = BS.pack({ mode = m, timer = t }, { mode = lm, timer = lt })
					local timer, st = BS.unpack(p)
					check.eq(timer, t); check.eq(BS.look(m, p), lm); check.eq(p < 2 ^ 31 and p == math.floor(p), true)
					if lm == m and lt == t then check.eq(st, nil) else check.eq(st.mode, lm); check.eq(st.timer, lt) end
				end
			end
		end
	end
end)

-- one player on the real Move hook, one enemy at `dist` KH cm (a candidate inside sh_target's 1800 cm sphere, else only in the world)
local function realm(server, stance, music)
	local r = H.realm({ server = server, cvars = { kh2sora_feature_battlestance = 1, kh2sora_stance_range = stance } })
	r.enemy = H.ent({ index = 9 })
	local row = { id = 9, x = 0, y = 0, z = 0, alive = true, kind = "npc", ent = r.enemy }
	r.env.KH2Sora.TargetRow = function(_, e) return e == r.enemy and row or nil end
	r.looks = 0
	local find = r.env.ents.FindInSphere
	r.env.ents = { FindInSphere = function(...) r.looks = r.looks + 1; return find(...) end }
	r.ply.nv.KS_bgrace = 30
	if music then r.ply.info.kh2sora_music_range = tostring(music) end
	function r:at(cm)
		self.enemy.pos = self.ply.pos + H.Vector(0, Units.khcm_to_u(cm), 0)
		self.near, self.cands = { self.enemy }, cm < 1800 and { row } or {}
	end
	return r
end
local function state(r)
	local p = r.ply
	local t, st = BS.unpack(p:GetKS_btimer())
	return p:GetKS_bmode(), t, p:GetKS_bgrace(), BS.look(p:GetKS_bmode(), p:GetKS_btimer()), st
end
-- enemy distances over time: in, out for a moment, out for good, at the very edge, gone far away
local PATH = { { 20, 5000 }, { 70, 900 }, { 40, 1300 }, { 60, 1199 }, { 200, 1250 }, { 90, 1100 }, { 30, 1700 }, { 250, 2500 }, { 100, 100 }, { 260, 4000 } }

check.run("at KH2's distances: bmode / timer / grace as KH2's rule alone gives them, tick for tick, both realms, no look around", function()
	for _, server in ipairs({ true, false }) do
		local r = realm(server, 12, server and 12 or nil)
		local ref, carry = { mode = 0, timer = 0, grace = 30 }, 0
		for _, leg in ipairs(PATH) do
			for _ = 1, leg[1] do
				r:at(leg[2])
				local f0 = r.ply:GetClockFrac()
				r:cmd()
				-- the GFR of this tick, from the clock itself: the reference steps as often as the mover did
				local n = require("kh2sora.core.clock").advance({ frac = f0 % 1 }, r.tick)
				carry = carry + n
				BS.advance(ref, BS.want(true, leg[2]), n)
				check.eq(r.ply:GetKS_bmode(), ref.mode); check.eq(r.ply:GetKS_btimer(), ref.timer); check.eq(r.ply:GetKS_bgrace(), ref.grace)
				check.eq(r.ply.nw2[NW] or -1, -1)
			end
		end
		check.eq(carry > 900, true); check.eq(r.looks, 0, "no extra search of the world")
	end
end)

check.run("stance at 30 m, enemy at 20 m: the stance is on, KH2's own battle mode is not (what the Drive rules read)", function()
	local r = realm(true, 30)
	r:at(2000); for _ = 1, 100 do r:cmd() end
	local m, _, _, look = state(r)
	check.eq(m, 0); check.eq(look, 1); check.eq(r.env.KH2Sora.StanceMode(r.ply), 1)
	r:at(1000); for _ = 1, 100 do r:cmd() end
	m, _, _, look = state(r); check.eq(m, 1); check.eq(look, 1)
	r:at(2000); for _ = 1, 200 do r:cmd() end
	m, _, _, look = state(r); check.eq(m, 0, "KH2's mode ends at 1200"); check.eq(look, 1, "the stance stays")
	r:at(3100); for _ = 1, 200 do r:cmd() end
	m, _, _, look = state(r); check.eq(m, 0); check.eq(look, 0)
end)

check.run("stance at 5 m, enemy at 8 m: KH2's battle mode is on, the stance is not", function()
	local r = realm(true, 5)
	r:at(800); for _ = 1, 100 do r:cmd() end
	local m, _, _, look = state(r); check.eq(m, 1); check.eq(look, 0); check.eq(r.looks, 0)
	r:at(400); for _ = 1, 100 do r:cmd() end
	m, _, _, look = state(r); check.eq(m, 1); check.eq(look, 1)
end)

check.run("KH2's timers at another distance: 45 GFR in, 120 GFR out", function()
	local st, now = nil, { mode = 0, timer = 45, grace = 0 }
	local n = 0
	repeat n = n + 1; st = BS.own(st, 0, 45, 0, now, true, 1, false) until st and st.mode == 1 or n > 500
	check.eq(n, 45)
	n = 0
	repeat n = n + 1; st = BS.own(st, 0, 45, 0, now, false, 1, false) until not st or st.mode == 0 or n > 500
	check.eq(n, 120)
end)

check.run("the slider moved back to 12: the stance runs on by KH2's timers and is then one with KH2's mode again", function()
	local r = realm(true, 30)
	r:at(2000); for _ = 1, 100 do r:cmd() end
	r:set("kh2sora_stance_range", 12)
	r:cmd(); check.eq(select(4, state(r)), 1, "no jump out of the pose")
	for _ = 1, 200 do r:cmd() end
	check.eq(select(4, state(r)), 0); check.eq(select(5, state(r)), nil); check.eq(r.ply:GetKS_btimer(), 45, "the number as before")
	local looks = r.looks; for _ = 1, 20 do r:cmd() end; check.eq(r.looks, looks)
end)

check.run("client and server agree on the stance, every tick, also when the client runs ticks again", function()
	local s, c = realm(true, 30), realm(false, 30)
	for _, leg in ipairs(PATH) do
		for i = 1, leg[1] do
			s:at(leg[2]); c:at(leg[2])
			s:cmd()
			local old = c:save()
			c:cmd()
			if i % 7 == 0 then c:restore(old); c:cmd() end
			for _, v in ipairs({ "KS_bmode", "KS_btimer", "KS_bgrace" }) do check.eq(c.ply["Get" .. v](c.ply), s.ply["Get" .. v](s.ply), v) end
		end
	end
end)

check.run("feature battlestance 0: no battle mode, no stance, no music of its own", function()
	local r = realm(true, 30, 30); r.cv.kh2sora_feature_battlestance = 0
	r:at(500); for _ = 1, 100 do r:cmd() end
	local m, t, _, look = state(r); check.eq(m, 0); check.eq(t, 0); check.eq(look, 0); check.eq(r.ply.nw2[NW] or -1, -1)
end)

check.run("music at 30 m: the fight begins for the music only; KH2's mode and the stance stay", function()
	local r = realm(true, 12, 30)
	r:at(2000); for _ = 1, 100 do r:cmd() end
	local m, _, _, look = state(r); check.eq(m, 0); check.eq(look, 0); check.eq(r.ply.nw2[NW], 1)
	r:at(3100); for _ = 1, 60 do r:cmd() end; check.eq(r.ply.nw2[NW], 1, "KH2's 120 GFR")
	for _ = 1, 100 do r:cmd() end; check.eq(r.ply.nw2[NW], 0)
	r = realm(true, 12, 5)
	r:at(800); for _ = 1, 100 do r:cmd() end; check.eq(r.ply:GetKS_bmode(), 1); check.eq(r.ply.nw2[NW], 0, "nearer than KH2's")
end)

check.run("music back to 12 m: the battle mode's own flag counts again; a client's nonsense = KH2's; the client side writes nothing", function()
	local r = realm(true, 12, 30)
	r:at(2000); for _ = 1, 100 do r:cmd() end
	r.ply.info.kh2sora_music_range = "12"
	for _ = 1, 300 do r:cmd() end; check.eq(r.ply.nw2[NW], -1)
	r.ply.info.kh2sora_music_range = "nan"; for _ = 1, 100 do r:cmd() end; check.eq(r.ply.nw2[NW], -1)
	local c = realm(false, 12, 30); c:at(2000); for _ = 1, 100 do c:cmd() end; check.eq(c.ply.nw2[NW], nil)
end)

check.run("after a respawn (field, grace 30) the music's old fight is over at once, as KH2's mode", function()
	local r = realm(true, 12, 30)
	r:at(2000); for _ = 1, 100 do r:cmd() end; check.eq(r.ply.nw2[NW], 1)
	r.ply.nv.KS_bmode, r.ply.nv.KS_btimer, r.ply.nv.KS_bgrace = 0, 0, 30
	r:at(4500); for _ = 1, 3 do r:cmd() end; check.eq(r.ply.nw2[NW], 0)
end)

check.run("3 players: each one's music follows his own setting", function()
	local r = realm(true, 12, 30)
	local a, b = r.ply, H.player(r.env, "b"); b.index = 2; b.nv.KS_bgrace = 30
	r:at(2000)
	for _ = 1, 100 do r.ply = a; r:cmd(); r.ply = b; r:cmd() end
	check.eq(a.nw2[NW], 1); check.eq(b.nw2[NW] or -1, -1)
end)

local function src(p) local f = assert(io.open("addon/kh2sora/lua/kh2sora/" .. p, "rb")); local s = f:read("*a"):gsub("%-%-[^\n]*", ""); f:close(); return s end
check.run("who reads which: Drive, Anti, the menu and the put away Keyblade KH2's mode; the pose and the music their own", function()
	for _, p in ipairs({ "sv_drive.lua", "sv_anti.lua", "cl_drive.lua", "sh_sheath.lua" }) do
		local s = src(p); check.eq(s:find("GetKS_bmode() == 1", 1, true) ~= nil, true, p); check.eq(s:find("StanceMode") or s:find(NW), nil, p)
	end
	check.eq(src("sh_anim.lua"):find("KH2Sora.StanceMode(ply) == 1", 1, true) ~= nil, true); check.eq(src("cl_music.lua"):find(NW, 1, true) ~= nil, true)
end)

-- the user, s10: the lock-on reaches as much farther as the stance does; a shorter stance leaves KH2's lock alone
check.run("the lock-on's distances", function()
	local Target = require("kh2sora.core.target")
	local function two(m, a, b) local r, l = BS.lock_cm(m); check.eq(r, a, "range " .. tostring(m)); check.eq(l, b, "release " .. tostring(m)) end
	two(12, 1200, 1500); two(nil, 1200, 1500); two(3, 1200, 1500); two(30, 3000, 3300); two(50, 5000, 5300)
	local S = { x = 0, y = 0, z = 0 }
	local function at(id, d, x) return { id = id, x = x or 0, y = 0, z = d, r = 0, alive = true, kind = "npc" } end
	local st, c = {}, { at(1, 2500), at(2, 2600, 400) }
	check.eq(Target.lock_toggle(st, c, nil, S), nil, "KH2's range"); check.eq(Target.lock_toggle(st, c, nil, S, 3000), 1)
	check.eq(Target.keep(st, c, S), false); check.eq(Target.keep(st, c, S, 3300), true); check.eq(Target.keep({ id = 1 }, { at(1, 3400) }, S, 3300), false)
	check.eq(Target.switch(c, 1, 1, S), nil); check.eq(Target.switch(c, 1, 1, S, 3000), 2)
end)
