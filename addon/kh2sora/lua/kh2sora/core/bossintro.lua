-- The fight's start on a fighter's screen (D-BOSS-32) while his script's battle_start waits. Pure: no GMod
-- globals. Glue: cl_boss.lua (KH2Sora.BossIntroView), mixed into the KH2 camera's own view by cl_camera.lua.
-- KH2's own start scene (Data Axel plan Task 20; second block below) when the build has it and the server has put this fighter on KH2's place; else
-- one shot of OURS: only its length is KH2's (DATA B_EX390 L35088: 230 frames), all its other numbers are ours.
--   BossIntro.new() -> st
--   BossIntro.step(st, i) -> w   0 = the normal camera .. 1 = the shot; once per drawn frame
--     i = { now, t0 (server time; 0 = this player is no fighter), want (his setting), ok (alive, Sora, on foot, KH2 camera),
--           len (s; nil = LEN), cut (KH2's scene: it begins and ends without our easing), boss (his fight still has a boss), busy (a menu, a Drive, a capture), loads (his room is still being built: KH2's scene is black until it is there), press (attack / jump down), tap (another action since the last step), frame (the drawn frame's number), hp, bosshp }
--     st.state: "wait" -> "run" -> "done" (one run per t0). At once: ok / boss / want off, busy. Over SKIP s: a new press,
--     a tap, this fighter's or the boss's HP going down (a hit can end the wait early; not in the first SETTLE s: the spawn
--     itself sets HP). busy before the start only delays it. Not stepped for more than AWAY frames (another view had the
--     screen: a vehicle, a gun's shoulder view, a capture) = done. Frames, not seconds: a loading hitch is one long frame.
--   BossIntro.tap(st, keys, pad, live, mask) -> bool   a fresh action button (once per real command): keys = the command's
--     buttons (only mask's count), pad = held pad buttons (only PAD's: no L1, stick clicks, Options), live = short presses
--   BossIntro.shot(f, boss) -> eye, look   f = 0..1 of the wait; boss = feet { x, y, z, yaw } (GMod u, degrees)
--   BossIntro.room(dist, frac) -> dist | nil   the eye's distance with a wall at frac of the line; nil = no room for a shot
-- KH2's scene. start = the gen's `start` (builder/boss/evcam.py scene; core/evcam.lua plays its camera), g = GFR since the fight's start:
--   BossIntro.len(start) -> s             how long the scene is; without one the script's wait
--   BossIntro.clock(start, g) -> GFR      which moment of its camera is shown: a tick late (its times are cut to whole 1/512 s, a hair before the
--                                         60 Hz picture they are for), and no later than start.home
--   BossIntro.part(start, clock) -> key   the shot of that moment: another key = there was a cut
--   BossIntro.home(start, g) -> 0..1      how far the picture has gone over to the player's own camera
--   BossIntro.fade(start, g) -> a, dark   the screen's fade: 0..1, black or white
--   BossIntro.black(st, now) -> 0..1      the black before the first picture (st of BossIntro.step): while a menu keeps KH2's scene waiting (st.dark), then out of it
--   BossIntro.trail(start, g) -> 0..1     how strong the last pictures stay in this one
--   BossIntro.spots(at, dir) -> { { x, z, yaw } .. }   (boss space, cm) where the fighters stand, the first the caller's, then beside him in turns. at = core/bossgen.lua
--                                         START { his, Sora's distance from the middle }, dir = from the middle to the caller; the boss is behind the middle and faces him
--   BossIntro.text(t0, len[, at, yaw[, kind]]) -> string, BossIntro.read(string, t0) -> { len, at, yaw, kind }  (kind: core/bossending.lua, nil = this scene)   what the server tells a fighter, one value: at = { x, y, z } (u) and
--                                         yaw (GMod) where it has put him = the frame of KH2's shots; nil = he stands where he was: our own shot
local BossIntro = {}

BossIntro.LEN = 230 / 60 -- s, DATA B_EX390 L35088
BossIntro.IN = 0.5 -- s: into the shot
BossIntro.OUT = 0.6 -- s: back, done exactly when the wait ends
BossIntro.SKIP = 0.2 -- s: back after a press or a hit
BossIntro.MIN = 1.5 -- s: with less of the wait left it does not start
BossIntro.SETTLE = 0.3 -- s after t0: HP going down is the spawn's own (sv_boss.lua hpApply)
BossIntro.AWAY = 3 -- frames
BossIntro.LOAD = 2 -- s: no longer black than that while the room is made (ours; KH2 loads it under a black screen. With 1 the map was seen before Sephiroth's room on a busy PC)
BossIntro.PAD = 0xF02F -- the face buttons, R1, the D-pad (cl_pad.lua Pad.BTN)
BossIntro.FOV = 60 -- degrees
BossIntro.FAR, BossIntro.NEAR = 210, 120 -- u from him: start, end
BossIntro.SIDE_FAR, BossIntro.SIDE_NEAR = 42, 26 -- degrees off his facing
BossIntro.EYE_LOW, BossIntro.EYE_HIGH = 34, 54 -- u above his feet
BossIntro.LOOK = 58 -- u above his feet
BossIntro.WALL = 8 -- u kept to a wall
BossIntro.MIN_DIST = 60 -- u: nearer than this he fills the screen

local function ease(x)
	x = math.max(0, math.min(1, x))
	return x * x * (3 - 2 * x)
end

function BossIntro.new() return { state = "wait", t0 = 0, held = true } end

function BossIntro.step(st, i)
	if i.t0 ~= st.t0 then
		st.t0, st.state, st.from, st.skip, st.held, st.dark, st.light = i.t0, "wait", nil, nil, true, nil, nil
	end
	if st.state == "run" and i.frame - st.frame > BossIntro.AWAY then st.state = "done" end
	st.frame = i.frame
	local fresh = i.press and not st.held
	st.held = i.press
	if i.t0 <= 0 or st.state == "done" then return 0 end
	local left = i.t0 + (i.len or BossIntro.LEN) - i.now
	if st.state == "wait" then
		local there = i.want and i.ok and i.boss
		if left < BossIntro.MIN then
			st.state, st.light, st.dark = "done", there and st.dark and i.now or nil, nil
			return 0
		end
		st.dark = there and i.busy and i.cut or nil
		if not there or i.busy then return 0 end
		st.state, st.from, st.hp, st.bosshp = "run", i.now, i.hp, i.bosshp
		st.light = i.cut and math.max(i.now, i.t0) or nil
	elseif not (i.want and i.ok and i.boss) or i.busy or left <= 0 then
		if left > 0 then st.light = nil end
		st.state = "done"
		return 0
	end
	if i.cut and i.loads and i.now - i.t0 < BossIntro.LOAD and not st.skip then st.light = math.max(i.now, i.t0) end
	local w = i.cut and 1 or math.min(ease((i.now - st.from) / BossIntro.IN), ease(left / BossIntro.OUT))
	local hit = i.now - i.t0 >= BossIntro.SETTLE and (i.hp < st.hp or i.bosshp < st.bosshp)
	if not st.skip and (fresh or i.tap and i.now > st.from or hit) then st.skip = i.now end
	st.hp, st.bosshp = i.hp, i.bosshp -- HP that only went up (set at the spawn) is no hit
	if st.skip then
		st.light = nil
		local k = 1 - (i.now - st.skip) / BossIntro.SKIP
		if k <= 0 then st.state = "done"; return 0 end
		w = w * ease(k)
	end
	return w
end

function BossIntro.tap(st, keys, pad, live, mask, pads) -- pads: the pad's buttons that count | nil: BossIntro.PAD
	pads = pads or BossIntro.PAD
	keys, pad = bit.band(keys, mask), bit.band(pad, pads)
	local new = st.keys ~= nil and bit.bor(bit.band(keys, bit.bnot(st.keys)), bit.band(pad, bit.bnot(st.pad))) or 0
	st.keys, st.pad = keys, pad
	return new ~= 0 or bit.band(live, pads) ~= 0
end

function BossIntro.shot(f, boss)
	local s = ease(f)
	local function to(a, b) return a + (b - a) * s end
	local r = math.rad(boss.yaw + to(BossIntro.SIDE_FAR, BossIntro.SIDE_NEAR))
	local d = to(BossIntro.FAR, BossIntro.NEAR)
	return { x = boss.x + math.cos(r) * d, y = boss.y + math.sin(r) * d, z = boss.z + to(BossIntro.EYE_LOW, BossIntro.EYE_HIGH) },
		{ x = boss.x, y = boss.y, z = boss.z + BossIntro.LOOK }
end

function BossIntro.room(dist, frac)
	local d = frac and dist * frac - BossIntro.WALL or dist
	if d < BossIntro.MIN_DIST then return nil end
	return d
end

-- ---------------------------------------------------------------- KH2's own (header)
local G, TICKS = 60, 512 -- a second (EXE; EXE)
local FRAME = 18 -- ticks: one frame of the file, 1/30 s (17.07)
BossIntro.APART = 72 -- cm between two fighters (ours; KH2 has one): their KH2 bodies are 70 wide (DATA P_EX100 row 1, r 35), so the row stays when the scene is over
BossIntro.OPEN = 30 -- GFR: the room's own way out of black as the scene begins, by the same fader (FOOTAGE AP, not in the event)
BossIntro.TRAIL = 0.5 -- GUESS from FOOTAGE (AP): the old picture is about as strong as the new one
BossIntro.STAYS = 0.95 -- GUESS: how much of it is left a GFR later
BossIntro.TRAIL_LEN, BossIntro.TRAIL_OUT = 24, 8 -- GFR it lasts, and the last of them in which it goes (FOOTAGE AP: from 280 on, 296 to 304). The effect is the same bytes in all
-- three missions (DATA `miss`), Sephiroth's begins at 240, two before his scene's end (FOOTAGE P3: gone by 259)

function BossIntro.len(start) return start and start.len / G or BossIntro.LEN end
-- a cut = a value held for one frame of the file (curve 0), then the next: in the eye's own channels. Or a line of no more than one KH2 frame (DATA HB01_MS601.bar: 162 -> 163, 6.4 m):
-- on that the picture is KH2's of the last whole frame, never one from the middle of the room (more pictures a second than KH2's 60)
local ONE = 9 -- ticks: a KH2 frame (8.53), the keys lie on whole ticks
local function cut(a, b) return b[1] - a[1] <= (a[2] == 0 and FRAME or ONE) end
function BossIntro.clock(start, g)
	local c = math.min(g - G / TICKS, start.home or start.len)
	local t = c * TICKS / G
	for _, s in ipairs(start.shots) do
		local keys = s[3][1]
		for i = 1, #keys - 1 do
			local a, b = keys[i], keys[i + 1]
			if t < a[1] then break end
			if t < b[1] and a[2] ~= 0 and cut(a, b) then return math.min(c, math.floor(g + 1e-4) - G / TICKS) end
		end
	end
	return c
end

function BossIntro.part(start, clock)
	local t, last = clock * TICKS / G, 0
	for _, s in ipairs(start.shots) do
		for c = 1, 3 do
			local keys = s[3][c]
			for i = 1, #keys - 1 do
				local a, b = keys[i], keys[i + 1]
				if cut(a, b) and b[1] <= t and b[1] > last then last = b[1] end
			end
		end
	end
	return last
end

function BossIntro.home(start, g)
	if not start.home then return 0 end
	return ease((g - start.home) / (start.len - start.home))
end

-- the fader (EXE, its step EXE): two full frames, then as many steps down as the event says; kind 0 black, 5 white
local function away(age, n) return age < 2 and 1 or math.max(0, 1 - (age - 1) / n) end
function BossIntro.fade(start, g)
	local f
	for _, r in ipairs(start.fades) do if r[1] <= g and (r[3] == 0 or r[3] == 5) then f = r end end
	if not f then return 0, false end
	return away(g - f[1], f[2]), f[3] == 0
end

-- the black before KH2's scene is seen, and the picture's way out of it: OPEN GFR from the scene's first moment, or from the later one in which this screen joins
function BossIntro.black(st, now)
	if st.dark then return 1 end
	return st.light and away((now - st.light) * G, BossIntro.OPEN) or 0
end

function BossIntro.trail(start, g)
	if not start.smear or g < start.smear then return 0 end
	return BossIntro.TRAIL * math.max(0, math.min(1, (start.smear + (start.smear_len or BossIntro.TRAIL_LEN) - g) / BossIntro.TRAIL_OUT))
end

function BossIntro.spots(at, dir)
	local r = at[1] + at[2]
	local step = 2 * math.asin(BossIntro.APART / 2 / r)
	local x = at.x or 0 -- (Sephiroth's: so far to the right of the middle both of them stand)
	local bx, bz = -at[1] * math.sin(dir) - x * math.cos(dir), -at[1] * math.cos(dir) + x * math.sin(dir)
	local out = {}
	for i = 0, 2 * math.floor(math.pi / 2 / step) do -- (a quarter of the way round him on either side)
		local a = dir + math.ceil(i / 2) * step * (i % 2 == 1 and 1 or -1)
		out[i + 1] = { x = bx + r * math.sin(a), z = bz + r * math.cos(a), yaw = a + math.pi }
	end
	return out
end

function BossIntro.text(t0, len, at, yaw, kind)
	local s = ("%.4f|%.4f"):format(t0, len)
	return at and s .. ("|%.4f|%.4f|%.4f|%.4f"):format(at[1], at[2], at[3], yaw) .. (kind and "|" .. kind or "") or s
end
function BossIntro.read(s, t0)
	local v = {}
	for n in tostring(s or ""):gmatch("[^|]+") do v[#v + 1] = tonumber(n) end
	if not v[2] or math.abs(v[1] - t0) > 0.05 then return { len = BossIntro.LEN } end -- (NW2Float t0: 32 bits)
	return { len = v[2], at = v[6] and { v[3], v[4], v[5] } or nil, yaw = v[6], kind = v[7] }
end

return BossIntro
