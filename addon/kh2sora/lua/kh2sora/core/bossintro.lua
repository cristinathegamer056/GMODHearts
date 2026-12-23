-- The fight's intro camera (D-BOSS-32): one short shot of the boss while his script's battle_start waits. Pure: no GMod
-- globals. Glue: cl_boss.lua (KH2Sora.BossIntroView), mixed into the KH2 camera's own view by cl_camera.lua.
-- The shot is OURS, not KH2's: only its length is KH2's (DATA B_EX390 L35088: 230 frames). All other numbers: ours.
--   BossIntro.new() -> st
--   BossIntro.step(st, i) -> w   0 = the normal camera .. 1 = the shot; once per drawn frame
--     i = { now, t0 (server time; 0 = this player is no fighter), want (his setting), ok (alive, Sora, on foot, KH2 camera),
--           boss (his fight still has a boss), busy (a menu, a Drive, a capture), press (attack / jump down), tap (another action since the last step), frame (the drawn frame's number), hp, bosshp }
--     st.state: "wait" -> "run" -> "done" (one run per t0). At once: ok / boss / want off, busy. Over SKIP s: a new press,
--     a tap, this fighter's or the boss's HP going down (a hit can end the wait early; not in the first SETTLE s: the spawn
--     itself sets HP). busy before the start only delays it. Not stepped for more than AWAY frames (another view had the
--     screen: a vehicle, a gun's shoulder view, a capture) = done. Frames, not seconds: a loading hitch is one long frame.
--   BossIntro.tap(st, keys, pad, live, mask) -> bool   a fresh action button (once per real command): keys = the command's
--     buttons (only mask's count), pad = held pad buttons (only PAD's: no L1, stick clicks, Options), live = short presses
--   BossIntro.shot(f, boss) -> eye, look   f = 0..1 of the wait; boss = feet { x, y, z, yaw } (GMod u, degrees)
--   BossIntro.room(dist, frac) -> dist | nil   the eye's distance with a wall at frac of the line; nil = no room for a shot
local BossIntro = {}

BossIntro.LEN = 230 / 60 -- s, DATA B_EX390 L35088
BossIntro.IN = 0.5 -- s: into the shot
BossIntro.OUT = 0.6 -- s: back, done exactly when the wait ends
BossIntro.SKIP = 0.2 -- s: back after a press or a hit
BossIntro.MIN = 1.5 -- s: with less of the wait left it does not start
BossIntro.SETTLE = 0.3 -- s after t0: HP going down is the spawn's own (sv_boss.lua hpApply)
BossIntro.AWAY = 3 -- frames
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
		st.t0, st.state, st.from, st.skip, st.held = i.t0, "wait", nil, nil, true
	end
	if st.state == "run" and i.frame - st.frame > BossIntro.AWAY then st.state = "done" end
	st.frame = i.frame
	local fresh = i.press and not st.held
	st.held = i.press
	if i.t0 <= 0 or st.state == "done" then return 0 end
	local left = i.t0 + BossIntro.LEN - i.now
	if st.state == "wait" then
		if left < BossIntro.MIN then st.state = "done"; return 0 end
		if not (i.want and i.ok and i.boss) or i.busy then return 0 end
		st.state, st.from, st.hp, st.bosshp = "run", i.now, i.hp, i.bosshp
	elseif not (i.want and i.ok and i.boss) or i.busy or left <= 0 then
		st.state = "done"
		return 0
	end
	local w = math.min(ease((i.now - st.from) / BossIntro.IN), ease(left / BossIntro.OUT))
	local hit = i.now - i.t0 >= BossIntro.SETTLE and (i.hp < st.hp or i.bosshp < st.bosshp)
	if not st.skip and (fresh or i.tap and i.now > st.from or hit) then st.skip = i.now end
	st.hp, st.bosshp = i.hp, i.bosshp -- HP that only went up (set at the spawn) is no hit
	if st.skip then
		local k = 1 - (i.now - st.skip) / BossIntro.SKIP
		if k <= 0 then st.state = "done"; return 0 end
		w = w * ease(k)
	end
	return w
end

function BossIntro.tap(st, keys, pad, live, mask)
	keys, pad = bit.band(keys, mask), bit.band(pad, BossIntro.PAD)
	local new = st.keys ~= nil and bit.bor(bit.band(keys, bit.bnot(st.keys)), bit.band(pad, bit.bnot(st.pad))) or 0
	st.keys, st.pad = keys, pad
	return new ~= 0 or bit.band(live, BossIntro.PAD) ~= 0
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

return BossIntro
