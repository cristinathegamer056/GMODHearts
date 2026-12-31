-- KH2's two short scenes round an Organization boss's battle (D-BOSS-604): he comes out of the cubes before it ("arrive", about 8 s, then KH2's start scene) and goes into them
-- after it ("leave", about 7 s). Pure: no GMod globals. Under GMod: include("kh2sora/core/bossending.lua"). Server: sv_bossending.lua; the fighter's screen: cl_boss.lua; Sora's
-- pose: sh_anim.lua. The scene s = gen/boss_<name>.lua `arrive` / `leave` (DATA the events of ard/us/<room>.ard; builder/boss/scenes.py):
--   { len = GFR, shots (core/evcam.lua, in the ROOM's own numbers), fades, mark = { x, z, deg } where Sora stands in it (the camera's axes), apart = cm from him to the boss, who is straight ahead,
--     him = { { GFR, slot, offset, loop from, loop to (-1: none), blend } .. }, sora = the same with a motion's file name, seen = { { GFR, how } .. } 1 = nothing of the boss is seen,
--     else the parts that are not (NetworkVar MHide), fx = { GFR, x, z, scale, turn } the cubes: from him (+x his right, +z ahead), smear = { from, to } | nil }
--   Ending.KIND = { "arrive", "leave" }     the number in what a fighter is told (core/bossintro.lua text / read)
--   Ending.ready(s) -> bool                 this build has it, whole
--   Ending.frame(s, at, yaw) -> pos, yaw    (u, GMod degrees) the room's origin for a Sora at `at` { x, y, z } who looks along yaw: what EvCam.view wants
--   Ending.fov(deg) -> deg                 across the picture, as KH2 shows these two scenes: larger by ZOOM (D-BOSS-655)
--   Ending.him(s, g) -> { slot, f0, start (GFR), blend, key }    his motion then; another key = say it again (a new motion, or a loop begins anew)
--   Ending.seen(s, g) -> bool, hide         is he there at all, and which parts are not
--   Ending.sora(s, g) -> { base, frame, len, blend } | nil       Sora's motion: a sequence of his model (builder/gesture/roster.py SCENE)
--   Ending.cubes(s, x, z, dir) -> { x, z, scale, turn }          ring space, for a boss at x, z who looks along dir
--   Ending.new() -> st, Ending.step(st, i) -> on, black, tell    this fighter's screen, once a drawn frame. on: the scene has the picture; black 0..1; tell: say to the server that he is through
--     i = { now, t0 (0: none), kind, s = the scene | nil: not in this build, early = his boss is not known here yet, want, ok, press (held), tap, loads }
--     arrive: a press is a vote; the picture goes on until the server begins the fight for all. leave: a press ends it for him: dark, told, and out of it once he is free
local Units, Blade, M
if include then
	Units, Blade, M = include("kh2sora/core/units.lua"), include("kh2sora/core/blade.lua"), include("kh2sora/core/movemath.lua")
else
	Units, Blade, M = require("kh2sora.core.units"), require("kh2sora.core.blade"), require("kh2sora.core.movemath")
end
local Ending = {}

Ending.KIND = { "arrive", "leave" }
Ending.ARRIVE, Ending.LEAVE = 1, 2
Ending.FX = 250 -- the cubes' number in his effect table (builder/boss/scenes.py; none of his own goes so far)
-- the two motions Sora has in all eight events: his model's sequence, its length in GFR (DATA P_EX100 EEX00001C.anb, EEX00016A.anb)
Ending.POSE = { EEX00001C = { "gs_scene_stand", 180 }, EEX00016A = { "gs_scene_guard", 160 } }
Ending.OPEN = 30 -- GFR out of black at its start, as the start scene (core/bossintro.lua OPEN)
Ending.LOAD = 2 -- s: no longer black than that while the room is made (as BossIntro.LOAD)
Ending.DARK, Ending.OUT = 12, 30 -- GFR, ours: into black after a press, and out of it when he is free again
Ending.WAIT = 8 -- s, ours: the arrival waits no longer than that for a fighter whose room is not there yet (KH2 loads it under black, as long as it takes)
Ending.HOLD = 3 -- s, ours: a server that says nothing leaves nobody in the dark longer
Ending.GATE = { 0.5, 1 } -- s, ours: a button still in use from before does not end it

-- KH2 shows every event of a room larger than its camera says: the finished picture is stretched by this, both ways, so that the 346 of 416 lines between an event's bars fill the screen
-- (EXE with EXE, set at EXE). Not the events whose name begins with re_ (EXE: the start scene, his defeat, a beaten Sora)
Ending.ZOOM = 416 / 346

local G = 60

function Ending.fov(deg) return 2 * math.deg(math.atan(math.tan(math.rad(deg) / 2) / Ending.ZOOM)) end

function Ending.ready(s)
	if type(s) ~= "table" or type(s.len) ~= "number" or type(s.apart) ~= "number" then return false end
	for _, k in ipairs({ "shots", "fades", "mark", "him", "sora", "seen", "fx" }) do if type(s[k]) ~= "table" then return false end end
	return s.shots[1] ~= nil and s.him[1] ~= nil and s.sora[1] ~= nil and #s.mark == 3 and #s.fx == 5
end

function Ending.frame(s, at, yaw)
	local turn = yaw - s.mark[3] -- (the file's turn goes from ahead to the left, as GMod's)
	local x, y, z = M.to_gmod(Blade.world_point({ x = -s.mark[1], y = 0, z = -s.mark[2] }, M.from_gmod(at.x, at.y, at.z), M.cam_yaw(turn)))
	return { x = x, y = y, z = z }, turn
end

-- the row of moment g, its motion's own time then, and when this round of it began
local function at(rows, g)
	local n = 1
	for i, r in ipairs(rows) do if r[1] <= g then n = i end end
	local r = rows[n]
	local since = math.max(0, g - r[1])
	local t, a, b = r[3] + since, r[4], r[5]
	local round = 0
	if b > a and a >= 0 and t >= b then
		round = 1 + math.floor((t - b) / (b - a))
		t = t - round * (b - a)
	end
	return r, n, t, round
end

function Ending.him(s, g)
	local r, n, _, round = at(s.him, g)
	if round == 0 then return { slot = r[2], f0 = r[3], start = r[1], blend = r[6], key = n .. ":0" } end
	return { slot = r[2], f0 = r[4], start = r[1] + r[5] - r[3] + (round - 1) * (r[5] - r[4]), blend = 0, key = n .. ":" .. round }
end

function Ending.seen(s, g)
	local v = 0
	for _, r in ipairs(s.seen) do if r[1] <= g then v = r[2] end end
	if v == 1 then return false, 0 end
	return true, v
end

function Ending.sora(s, g)
	local r, _, t = at(s.sora, g)
	local p = Ending.POSE[r[2]]
	if not p then return nil end
	if r[4] < 0 then t = r[2] == "EEX00001C" and t % p[2] or math.min(t, p[2]) end -- (the stand is a loop as a whole, the other one stops)
	return { base = p[1], frame = t, len = p[2], blend = r[6] }
end

function Ending.cubes(s, x, z, dir)
	local f, sn, c = s.fx, math.sin(dir), math.cos(dir)
	return { x = x + f[2] * c + f[3] * sn, z = z - f[2] * sn + f[3] * c, scale = f[4], turn = dir + f[5] } -- (ring space is the files': y down, +x the right of who looks along +z)
end

-- the event's own fade: to black over so many GFR, and it stays
local function dark(s, g)
	local a = 0
	for _, r in ipairs(s.fades) do if r[3] == 1 and g >= r[1] then a = math.max(a, math.min(1, (g - r[1]) / math.max(1, r[2]))) end end
	return a
end
Ending.dark = dark

function Ending.new() return { state = "idle", t0 = 0, black = 0, held = true } end

local function free(st, now) -- the server has let him go, or begun the next: what is still dark goes
	st.state, st.out, st.from = "idle", st.black > 0 and now or nil, st.black
end

function Ending.step(st, i)
	local fresh = i.press and not st.held or i.tap
	st.held = i.press
	local kind = i.t0 > 0 and i.kind or nil
	if not kind then
		if st.state ~= "idle" then free(st, i.now) end
		st.t0 = 0
		if st.out then
			st.black = st.from * math.max(0, 1 - (i.now - st.out) * G / Ending.OUT)
			if st.black <= 0 then st.out = nil end
		end
		return false, st.black, false
	end
	if st.t0 ~= i.t0 or st.kind ~= kind then
		st.t0, st.kind, st.state, st.told, st.skip, st.out, st.black = i.t0, kind, "wait", false, nil, nil, 0
		st.light = kind == Ending.ARRIVE and i.t0 or nil
		fresh = false
	end
	local function through() -- (once)
		local new = not st.told
		st.told = true
		return new
	end
	if st.state == "wait" then
		if i.early and i.now < i.t0 + Ending.HOLD then
			st.black = kind == Ending.ARRIVE and 1 or 0
			return false, st.black, false
		end
		if not (i.want and i.ok and i.s) or i.early then
			st.state, st.black = "done", 0
			return false, 0, through()
		end
		if i.now < i.t0 then
			st.black = kind == Ending.ARRIVE and 1 or 0
			return kind == Ending.ARRIVE, st.black, false -- (the arrival waits for the room, D-BOSS-653: the screen is its own already)
		end
		st.state = "run"
		if st.light then st.light = i.now end
	end
	if st.state == "done" then return false, st.black, false end
	if not (i.want and i.ok) then
		st.state, st.black = "done", 0
		return false, 0, through()
	end
	local since = i.now - i.t0
	if since > i.s.len / G + Ending.HOLD then
		free(st, i.now)
		st.state = "done"
		st.out, st.black = nil, 0
		return false, 0, through()
	end
	local tell = false
	if st.light and i.loads and since < Ending.LOAD then st.light = i.now end
	if fresh and not st.skip and since >= Ending.GATE[kind] then
		st.skip = i.now
		if kind == Ending.ARRIVE then tell = through() end
	end
	local b = math.max(dark(i.s, since * G), st.light and math.max(0, 1 - (i.now - st.light) * G / Ending.OPEN) or 0)
	if since * G >= i.s.len then b = 1 end
	if kind == Ending.LEAVE and st.skip then
		b = math.max(b, math.min(1, (i.now - st.skip) * G / Ending.DARK))
		if b >= 1 then tell = through() end
	end
	st.black = b
	return true, b, tell
end

return Ending
