-- Heartless and Nobodies, many at once: whose effects a screen shows, how often a far one's place is sent, how far off they rest, who has a shadow. Pure. Plan 2026-12-26
-- heartless-nobodies, T5. Lengths KH cm, times KH2 frames, unless named. Under GMod: include("kh2sora/core/mobview.lua"); LuaJIT: require.
--   MobView.pick(rows, eye, fwd, n[, out]) -> out     rows = { { x, y, z, keep }, .. } (u; its order is changed), eye = { x, y, z }, fwd = where he looks: n of them, those in
--       front first, the nearest first. keep = it is being hit or holds somebody: always, over the limit too. Who was picked the last time (row.on) stays until another is
--       clearly nearer. Makes no table when it gets out
--   MobView.rate(dist) -> 1 | 2 | 4            every how many KH2 frames the place of one is sent whose nearest player is that far away (core/bossclock.lua s.step)
--   The step really used. A longer one draws it 1 or 3 frames later (BossClock.lag): changed in the middle of a walk it would be drawn back, so that waits until it has stood long
--   enough that every client draws it standing. A shorter one skips that way: half at a time, or all at once when it must be (sure: hit, holds somebody)
--   MobView.track() -> v                       one enemy's
--   MobView.placed(v, x, y, z, yaw)            its place after a KH2 frame (u, deg)
--   MobView.step(v, want[, sure]) -> 1 | 2 | 4     once a tick; the first call: as wanted
--   MobView.shadow(kind) -> bool               false: KH2 gives that kind none
local MobView = {}

MobView.EACH, MobView.SECOND = 1500, 3000 -- to 15 m each frame, to 30 m every second, farther every fourth (ours: GUESS)
MobView.REST, MobView.LOSE = 4000, 4400 -- it sees a player from 40 m on, and loses him at 44; nobody within that: it rests (ours: GUESS)
MobView.AWAKE = 10 -- s: hit from farther than that it knows who did it for so long (ours: GUESS)
MobView.IDLE = 300 -- frames until one rests that does not come to its idle motion (ours: GUESS)
MobView.STILL = 16 -- frames: the worst line a client waits for (BossClock.MAX 0.15 s) + the longest lag (3 frames) + 4
local SAME, TURN = 0.05, 0.5 -- u, deg from where it stood: still the same place
-- DATA 00objentry +0x56 (ShadowSize): M_EX020 0, M_EX420 5; M_EX990 and M_EX010 1. EXE: 0 and 4 to 6 set the object's "no shadow" (obj+0x124 bit 9)
MobView.NONE = { shadow = true, neoshadow = true }

function MobView.shadow(kind) return not MobView.NONE[kind] end
function MobView.rate(dist) return dist <= MobView.EACH and 1 or dist <= MobView.SECOND and 2 or 4 end

local BESIDE = 100 -- u behind the eye still counts as in front: its effects are wider than it is (ours)
local STAY = 0.85 -- so much nearer counts who was picked the last time (ours)
local function first(a, b)
	if a.class ~= b.class then return a.class < b.class end
	return a.rank < b.rank
end
function MobView.pick(rows, eye, fwd, n, out)
	out = out or {}
	for i = #out, 1, -1 do out[i] = nil end
	if n <= 0 then
		for i = 1, #rows do rows[i].on = false end
		return out
	end
	for i = 1, #rows do
		local r = rows[i]
		local x, y, z = r.x - eye.x, r.y - eye.y, r.z - eye.z
		r.class = r.keep and 0 or x * fwd.x + y * fwd.y + z * fwd.z >= -BESIDE and 1 or 2
		r.rank = math.sqrt(x * x + y * y + z * z) * (r.on and STAY or 1)
	end
	table.sort(rows, first)
	for i = 1, #rows do
		local r = rows[i]
		r.on = i <= n or r.class == 0
		if r.on then out[#out + 1] = r end
	end
	return out
end

function MobView.track() return { still = 0, since = 0 } end
function MobView.placed(v, x, y, z, yaw)
	v.since = v.since + 1
	if v.x and math.abs(x - v.x) + math.abs(y - v.y) + math.abs(z - v.z) <= SAME and math.abs((yaw - v.yaw + 180) % 360 - 180) <= TURN then
		v.still = v.still + 1
		return
	end
	v.x, v.y, v.z, v.yaw, v.still = x, y, z, yaw, 0
end
function MobView.step(v, want, sure)
	local s = v.step
	if not s or want < s and sure then s = want
	elseif want < s then if v.since >= MobView.STILL then s = s / 2 end
	elseif want > s then if v.still >= MobView.STILL then s = want end end
	if s ~= v.step then v.step, v.since = s, 0 end
	return s
end

return MobView
