-- The hem of Roxas' jacket on Sora's body (D-ROX-2). Pure: no GMod globals, plain numbers, no garbage.
-- His nine hem bones hang on the chest, each a stick with only its tip in the cloth. KH2 made them for his own body, which bends between belly and chest
-- otherwise than Sora's (standing: 18 degrees against 2). Fixed to the chest the front stood 6 cm off his shirt (KH2: 3) and the back went into him; in the
-- moves KH2 never gave him (the roll, every Drive Form) it went 4.5 cm into him on average (decided, 2026-12-24). So the hem follows the lower back (b065)
-- instead: the way his own does in KH2 (nearer to KH2 in 34 of his 38 motions, by numbers).
--   matrix = 3 x 4 numbers by rows (VMatrix:Unpack's first twelve); its z is the stick. Units: Source.
--   Hem.BONES = { { bone, length of its stick } .. }
--   Hem.body() -> { chest, back, hips, hipR, kneeR, hipL, kneeL } of matrices to fill (Hem.JOINTS = their bones; "knee" = half way down the thigh)
--   Hem.own(seq) -> bend | nil                 his own move `seq` whose hem is turned: chest against back in HIS body there (3 x 3, DATA)
--   Hem.turn(out, body, bend, w) -> 3 x 3      the turn of a hem that hangs on the chest, so that it hangs on the back as in his body; w = 0 .. 1 of it
--   Hem.hangs(seq, form) -> { back, front, always } | false   his own move `seq` (form = he is in a Drive Form: only the glides) in which the hem goes along with his low back (HANG below): how for the back's corners
--     and for the front's (Hem.part(i) = 1 | 2); always = 1: all of it, 0: as far as he bends (Hem.bent(body) -> 0 .. 1)
--   Hem.carry(out, body, q, w, m) -> m         hem bone m carried along so, turned and moved; q = one of those two; w = 0 .. 1 of it
--   Hem.state() -> st                          what a player's hem did a picture ago (one for his physics model)
--   Hem.tick(st, t)                            a picture at the time t (seconds); asked again in the same picture it counts from the last one again
--   Hem.lean(out, body, st) -> 3 x 3           Hem.turn for Hem.IDLE's bend, at most FAST a second
--   Hem.loose(out, turn, body, rest, now) -> m a hem bone in a move he lacks: rest (against the chest) turned so (Hem.lean's), SWING of what the physics
--     makes of it (now)
--   Hem.clear(out, body, m, len, i, st, most, all) -> m   hem bone i lifted outwards until its stick is out of the body: up fast, down slowly; not seen for half a
--     second: at once; most = no further than that (radians), a small one (under 20 degrees): up slowly too; 0 = let it be: what lift there is sinks away. all = the nine as they hang before
--     any of them is lifted (false: one that is let be): then the cloth between him and his neighbours is looked at, too
--   Hem.most(seq, i) -> radians | nil         that for the hem bone i in his own move `seq`; nil = as far as it takes
--   Hem.lift(body, m, len, i, all) -> angle, ox, oy, oz   how far (radians), and towards where (across the stick); no memory in it
--   Hem.size(m) -> how large the player is (SetModelScale is in every bone)   Hem.times(out, m, s) -> m, all twelve numbers times s: divided by his size
--     the bones are those of the same body at its own size, so everything here is worked out there and put back
--   Hem.front(out, body, f, now) -> m           f = Hem.FRONT[i]: a bone of the black shirt's front edge (below), hung on the low back joint; `now` = as it stands
--   Hem.sign(out, chest, now) -> m             the Nobody sign at his zip (Hem.SIGN = its bone), swung forward just as far as it takes to lie on the shirt
--   Hem.mul(out, a, b) -> a * b                Hem.spin(out, d, m) -> m turned by the 3 x 3 d where it stands
local Hem = {}

Hem.BONES = { { "rx08", 5.371 }, { "rx13", 6.392 }, { "rx14", 6.418 }, { "rx15", 5.913 }, { "rx16", 5.476 }, { "rx43", 7.012 }, { "rx44", 6.418 }, { "rx45", 5.913 }, { "rx46", 5.476 } }
Hem.JOINTS = { chest = "b068", back = "b065", hips = "b003", hipR = "b011", kneeR = "b023", hipL = "b040", kneeL = "b052", low = "b002", belly = "b066" }
Hem.SWING = 0.35 -- ours: the physics' 28 degrees stood out by themselves

-- The black shirt under the jacket: its lower edge hangs on the low back joint b002 all round, like the trousers' top (the same corners' bones: they cannot
-- part), but for the front: two corners and the zip hang on the belly b066, and KH2's motions turn them back towards that joint. On Sora's body, which bends
-- between the two otherwise, and in the moves he lacks, they went into him, and the trousers came out through the shirt (decided, 2026-12-24; 10 cm in the
-- hover). So these three hang on the low joint too. DATA (idle, frame 0): { bone, its place against b002, against b066, which way is ahead for it }
Hem.FRONT = {
	{ "rx49", { -0.0800, -0.9211, 0.3810, 2.2325, -0.2505, 0.3886, 0.8867, -0.9307, -0.9648, -0.0245, -0.2618, -2.3394 },
		{ -0.0801, -0.9211, 0.3810, 2.2324, 0.0924, -0.3874, -0.9173, -1.3624, 0.9925, -0.0383, 0.1161, 2.2531 }, { 0.9769, 0.0035, 0.2138 } },
	{ "rx50", { 0.1278, -0.9632, -0.2364, -2.2320, -0.3653, -0.2673, 0.8917, -0.9307, -0.9221, -0.0276, -0.3860, -2.3400 },
		{ 0.1277, -0.9632, -0.2365, -2.2321, 0.2125, 0.2594, -0.9421, -1.3624, 0.9688, 0.0701, 0.2378, 2.2534 }, { 0.9404, 0.0418, 0.3375 } },
	{ "rx51", { 0.0008, -0.9960, 0.0893, 0.0003, -0.3451, 0.0836, 0.9348, -0.9586, -0.9386, -0.0316, -0.3437, -2.8586 },
		{ 0.0007, -0.9960, 0.0893, 0.0002, 0.1900, -0.0875, -0.9779, -1.4181, 0.9818, 0.0177, 0.1892, 2.7699 }, { 0.9557, 0.0269, 0.2930 } },
}

-- DATA (P_EX110.mset, the mean over each motion; it moves at most 13 degrees round it. In his faster moves the bend changes too much for one number: those
-- hang on the chest)
local OWN = {
	idle = { 0.9940, 0.1075, 0.0183, -0.1060, 0.9919, -0.0707, -0.0257, 0.0684, 0.9973 },
	bidle = { 0.9970, 0.0047, 0.0775, 0.0062, 0.9902, -0.1394, -0.0774, 0.1395, 0.9872 },
	bwalk = { 0.9853, 0.1384, 0.0999, -0.1181, 0.9753, -0.1867, -0.1233, 0.1722, 0.9773 },
	a010_24 = { 0.9922, -0.0705, 0.1030, 0.0882, 0.9799, -0.1787, -0.0884, 0.1864, 0.9785 },
	a010_27 = { 0.9979, -0.0149, 0.0633, 0.0237, 0.9898, -0.1407, -0.0606, 0.1419, 0.9880 },
}
Hem.IDLE = OWN.idle
function Hem.own(seq) return OWN[string.match(seq or "", "^(.-)_b%d+$") or seq or ""] end

-- The jump and the landing: KH2's Roxas stays upright there, Sora's chest goes 60 to 75 degrees forward over his hips and stands 26 cm away from where Roxas' is. The hem
-- went with it and left his whole back bare (decided, 2026-12-26: black shirt through the white jacket when he jumps). A turn alone left it up there: it has to MOVE
-- with the low back too. DATA (P_EX110.mset, his jump from GFR 8 on, where he hangs still: 2 to 6 degrees, 2 cm): the chest against the low back in HIS body, 3 x 4.
-- His four front corners 65 % of the way to his idle's (ours): else his bent belly comes through them. The more he bends, the more of it: no step, no clock
local BACKS = { 0.9848, 0.0660, -0.1604, 0.4781, -0.1456, 0.8169, -0.5581, 10.3613, 0.0942, 0.5730, 0.8141, 5.2697 }
local FORES = { 0.9935, 0.1042, -0.0460, 0.7776, -0.1125, 0.9617, -0.2500, 11.3511, 0.0182, 0.2536, 0.9671, 2.2130 }
-- The High Jump: after the flip he rises with his arms out, bent by 25 degrees only, but his hips tilt away under the jacket: it ended in an arch over his low back, half
-- of it bare (decided, 2026-12-26); in the glides (his battle run's hem: Character.air) all of it. KH2 gives Roxas no such moves. So nearly his idle's place (DATA), turned by
-- up to 8 degrees and moved by up to 2 cm (ours): fitted by numbers for the least black from behind, the cloth at about its length, all the way through the flip and the
-- lean of the glides; the back a little outwards, in the glides 1.8 cm more: he lies in the air there
local FLIPB = { 0.9998, -0.0152, 0.0140, 0.6176, 0.0143, 0.9979, 0.0629, 11.6793, -0.0149, -0.0627, 0.9979, 0.3100 }
local FLIPF = { 0.9956, 0.0925, 0.0125, 0.6058, -0.0928, 0.9954, 0.0256, 12.5297, -0.0101, -0.0266, 0.9996, 1.0513 }
local GLIDEB = { 0.9998, -0.0152, 0.0140, 0.6176, 0.0143, 0.9979, 0.0629, 11.6793, -0.0149, -0.0627, 0.9979, -0.3900 }
local BENDS, GLIDE = { BACKS, FORES, 0 }, { GLIDEB, FLIPF, 1 }
local HANG, KNOWN = { jump = BENDS, land = BENDS, fall = BENDS, hjump = { FLIPB, FLIPF, 1 }, glide = GLIDE, glide_l = GLIDE, glide_r = GLIDE }, {}
function Hem.hangs(seq, form)
	if not seq then return false end
	local k = KNOWN[seq]
	if k == nil then k = HANG[string.match(seq, "^(.-)_b%d+$") or seq] or false; KNOWN[seq] = k end
	return (not form or k == GLIDE) and k
end
local UPRIGHT, BENT = 20, 50 -- degrees between chest and low back (their y is up)
function Hem.bent(b)
	local c, a = b.chest, b.back
	local w = (math.deg(math.acos(math.max(-1, math.min(1, c[2] * a[2] + c[6] * a[6] + c[10] * a[10])))) - UPRIGHT) / (BENT - UPRIGHT)
	w = math.min(math.max(w, 0), 1)
	return w * w * (3 - 2 * w)
end

function Hem.body()
	local b = {}
	for k in pairs(Hem.JOINTS) do b[k] = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0 } end
	return b
end

function Hem.mul(o, a, b)
	local a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12 = a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12]
	local b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12 = b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12]
	o[1], o[2], o[3], o[4] = a1 * b1 + a2 * b5 + a3 * b9, a1 * b2 + a2 * b6 + a3 * b10, a1 * b3 + a2 * b7 + a3 * b11, a1 * b4 + a2 * b8 + a3 * b12 + a4
	o[5], o[6], o[7], o[8] = a5 * b1 + a6 * b5 + a7 * b9, a5 * b2 + a6 * b6 + a7 * b10, a5 * b3 + a6 * b7 + a7 * b11, a5 * b4 + a6 * b8 + a7 * b12 + a8
	o[9], o[10], o[11], o[12] = a9 * b1 + a10 * b5 + a11 * b9, a9 * b2 + a10 * b6 + a11 * b10, a9 * b3 + a10 * b7 + a11 * b11, a9 * b4 + a10 * b8 + a11 * b12 + a12
	return o
end

function Hem.size(m) return math.sqrt(m[1] * m[1] + m[5] * m[5] + m[9] * m[9]) end
function Hem.times(o, m, s)
	for i = 1, 12 do o[i] = m[i] * s end
	return o
end

function Hem.spin(o, d, m)
	local m1, m2, m3, m5, m6, m7, m9, m10, m11 = m[1], m[2], m[3], m[5], m[6], m[7], m[9], m[10], m[11]
	o[1], o[2], o[3], o[4] = d[1] * m1 + d[2] * m5 + d[3] * m9, d[1] * m2 + d[2] * m6 + d[3] * m10, d[1] * m3 + d[2] * m7 + d[3] * m11, m[4]
	o[5], o[6], o[7], o[8] = d[4] * m1 + d[5] * m5 + d[6] * m9, d[4] * m2 + d[5] * m6 + d[6] * m10, d[4] * m3 + d[5] * m7 + d[6] * m11, m[8]
	o[9], o[10], o[11], o[12] = d[7] * m1 + d[8] * m5 + d[9] * m9, d[7] * m2 + d[8] * m6 + d[9] * m10, d[7] * m3 + d[8] * m7 + d[9] * m11, m[12]
	return o
end

-- a turn of `s`, `c` = sine and cosine about the unit axis x, y, z
local function about(o, x, y, z, s, c)
	local t = 1 - c
	o[1], o[2], o[3] = t * x * x + c, t * x * y - s * z, t * x * z + s * y
	o[4], o[5], o[6] = t * x * y + s * z, t * y * y + c, t * y * z - s * x
	o[7], o[8], o[9] = t * x * z - s * y, t * y * z + s * x, t * z * z + c
	return o
end

local EYE = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
function Hem.turn(o, body, q, w, place) -- place: q is 3 x 4 (HANG)
	local a, b = body.back, body.chest
	local q1, q2, q3, q4, q5, q6, q7, q8, q9 = q[1], q[2], q[3], q[4], q[5], q[6], q[7], q[8], q[9]
	if place then q4, q5, q6, q7, q8, q9 = q[5], q[6], q[7], q[9], q[10], q[11] end
	-- back * bend * chest^-1
	local t1, t2, t3 = a[1] * q1 + a[2] * q4 + a[3] * q7, a[1] * q2 + a[2] * q5 + a[3] * q8, a[1] * q3 + a[2] * q6 + a[3] * q9
	local t4, t5, t6 = a[5] * q1 + a[6] * q4 + a[7] * q7, a[5] * q2 + a[6] * q5 + a[7] * q8, a[5] * q3 + a[6] * q6 + a[7] * q9
	local t7, t8, t9 = a[9] * q1 + a[10] * q4 + a[11] * q7, a[9] * q2 + a[10] * q5 + a[11] * q8, a[9] * q3 + a[10] * q6 + a[11] * q9
	local d1, d2, d3 = t1 * b[1] + t2 * b[2] + t3 * b[3], t1 * b[5] + t2 * b[6] + t3 * b[7], t1 * b[9] + t2 * b[10] + t3 * b[11]
	local d4, d5, d6 = t4 * b[1] + t5 * b[2] + t6 * b[3], t4 * b[5] + t5 * b[6] + t6 * b[7], t4 * b[9] + t5 * b[10] + t6 * b[11]
	local d7, d8, d9 = t7 * b[1] + t8 * b[2] + t9 * b[3], t7 * b[5] + t8 * b[6] + t9 * b[7], t7 * b[9] + t8 * b[10] + t9 * b[11]
	if w >= 1 then
		o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9] = d1, d2, d3, d4, d5, d6, d7, d8, d9
		return o
	end
	local x, y, z = d8 - d6, d3 - d7, d4 - d2
	local l = math.sqrt(x * x + y * y + z * z)
	if w <= 0 or l < 1e-6 then
		for i = 1, 9 do o[i] = EYE[i] end
		return o
	end
	local ang = math.atan2(l, d1 + d5 + d9 - 1) * w
	return about(o, x / l, y / l, z / l, math.sin(ang), math.cos(ang))
end

local W1 = {}
function Hem.carry(o, body, q, w, m)
	local a, c, x, y, z = body.back, body.chest, m[4], m[8], m[12]
	Hem.turn(W1, body, q, 1, true)
	local dx, dy, dz = x - c[4], y - c[8], z - c[12]
	local u = a[1] * q[4] + a[2] * q[8] + a[3] * q[12] + a[4] + W1[1] * dx + W1[2] * dy + W1[3] * dz
	local v = a[5] * q[4] + a[6] * q[8] + a[7] * q[12] + a[8] + W1[4] * dx + W1[5] * dy + W1[6] * dz
	local t = a[9] * q[4] + a[10] * q[8] + a[11] * q[12] + a[12] + W1[7] * dx + W1[8] * dy + W1[9] * dz
	if w < 1 then Hem.turn(W1, body, q, w, true) end
	Hem.spin(o, W1, m)
	o[4], o[8], o[12] = x + (u - x) * w, y + (v - y) * w, z + (t - z) * w
	return o
end

-- the body where the hem lies, measured on his mesh (DATA, bind pose) with a finger's width of cloth: two ellipses that widen downwards, one on the hips, one
-- on the back; the thighs as round bars. Height from the joint, half width to the side, half depth
local CM = 1 / 2.54
local GAP = 1.6 * CM
-- round the corners of his shirt (DATA, bind pose: its edge, its belt line). b003's own x points AHEAD, its z to his side: until 2026-12-26 this oval lay across him, too deep and too narrow
local HIPS = { -3 * CM, 3 * CM, 15 * CM, 13.35 * CM + GAP, 17.6 * CM + GAP, 9.55 * CM + GAP, 11.4 * CM + GAP, 0, 0.75 * CM } -- from, wide until, to; wide x, z; narrow x, z; its middle: -, ahead (1.5 cm longer to the front than the shirt: else his right front panel sank into its edge in the battle stance)
local BACK = { 0, 0, 14 * CM, 10.8 * CM + GAP, 8.6 * CM + GAP, 9.5 * CM + GAP, 8.4 * CM + GAP }
local THIGH = 10.8 * CM + GAP
-- the shirt's waist, a ring of corners on the belly joint, 6 cm under the seam the hem's sticks start from (DATA, bind pose; its middle lies a little ahead of the joint)
local WAIST = { -2.5 * CM, -2.5 * CM, 8 * CM, 10 * CM, 8.2 * CM, 10 * CM, 8.2 * CM, 0.75 * CM }
-- The cloth between two sticks is straight: both outside of him, it can still cut across a corner of the shirt. So its middle is looked at as well, without the finger's width
local NEXT = { { 5, 9 }, { 3 }, { 2, 4 }, { 3, 5 }, { 4, 1 }, { 7 }, { 6, 8 }, { 7, 9 }, { 8, 1 } } -- who hangs beside whom (the jacket is open between 2 and 6)
local HIGH, DEEP = { 0.35, 0.5 }, { 0.65, 0.95 } -- how far down the sticks: at the waist, over the hips
local SIDE = { [4] = 5, [5] = 4, [8] = 9, [9] = 8 } -- at the waist 3 mm more here: he twists there
-- outwards for each hem bone, across its stick in its own x, y (DATA: where its cloth lies round him as he stands). In the bone's own axes, so that the way out
-- turns with the hem and not with a back that whirls away under it
local OUT = { { -0.9998, -0.0212 }, { 0.9259, -0.3778 }, { 0.4859, -0.8740 }, { -0.3297, -0.9441 }, { -0.8252, -0.5649 }, { 0.9693, 0.2460 },
	{ 0.5988, 0.8009 }, { -0.4163, 0.9092 }, { -0.8630, 0.5052 } }

-- how deep a point lies in a trunk (its ellipse, cut off flat above and below) or in a thigh; below 0 = outside. uy, uz = "up" in the joint's own axes (DATA)
local function trunk(m, s, uy, uz, x, y, z)
	local dx, dy, dz = x - m[4], y - m[8], z - m[12]
	local side = m[1] * dx + m[5] * dy + m[9] * dz - (s[9] or 0)
	local ly, lz = m[2] * dx + m[6] * dy + m[10] * dz, m[3] * dx + m[7] * dy + m[11] * dz
	local h, fore = uy * ly + uz * lz, uy * lz - uz * ly - (s[8] or 0)
	local f = h <= s[2] and 0 or h >= s[3] and 1 or (h - s[2]) / (s[3] - s[2])
	local rx, rz = s[4] + (s[6] - s[4]) * f, s[5] + (s[7] - s[5]) * f
	return math.min((1 - math.sqrt((side / rx) ^ 2 + (fore / rz) ^ 2)) * math.min(rx, rz), h - s[1], s[3] - h)
end
local function thigh(a, b, x, y, z) -- b = half way to the knee
	local ax, ay, az = a[4], a[8], a[12]
	local vx, vy, vz = (b[4] - ax) * 2, (b[8] - ay) * 2, (b[12] - az) * 2
	local u = ((x - ax) * vx + (y - ay) * vy + (z - az) * vz) / math.max(vx * vx + vy * vy + vz * vz, 1e-6)
	u = math.min(math.max(u, 0), 1)
	local dx, dy, dz = x - ax - u * vx, y - ay - u * vy, z - az - u * vz
	return THIGH - math.sqrt(dx * dx + dy * dy + dz * dz)
end
local function deep(b, x, y, z)
	return math.max(trunk(b.hips, HIPS, -0.9986, 0.0537, x, y, z), trunk(b.back, BACK, 1, 0, x, y, z), thigh(b.hipR, b.kneeR, x, y, z), thigh(b.hipL, b.kneeL, x, y, z))
end

-- how deep the cloth half way between a stick (from p along x, y, z) and its neighbour (q, l long) lies
local function between(b, px, py, pz, x, y, z, q, l, more)
	local d = -1e9
	for r = 1, 2 do
		local f = HIGH[r]
		d = math.max(d, more + trunk(b.belly, WAIST, 1, 0, (px + x * f + q[4] + q[3] * l * f) / 2, (py + y * f + q[8] + q[7] * l * f) / 2, (pz + z * f + q[12] + q[11] * l * f) / 2))
		f = DEEP[r]
		local u, v, w = (px + x * f + q[4] + q[3] * l * f) / 2, (py + y * f + q[8] + q[7] * l * f) / 2, (pz + z * f + q[12] + q[11] * l * f) / 2
		d = math.max(d, trunk(b.hips, HIPS, -0.9986, 0.0537, u, v, w) - GAP, trunk(b.back, BACK, 1, 0, u, v, w) - GAP)
	end
	return d
end

-- A push to the nearest place outside flipped from one side of a thigh to the other between two pictures (review, 2026-12-24: more than 20 degrees in 211 of
-- his 315 moves). So the stick only ever swings OUTWARDS, over what it is in at the start and as far as that goes; the first BAND of depth count little by
-- little. FAR in STEPS: the angle is a sum, so it has no steps itself
local STEPS, FAR, BAND = 12, math.rad(110), 1 * CM
function Hem.lift(b, m, len, i, all)
	local a, px, py, pz, dx, dy, dz = OUT[i], m[4], m[8], m[12], m[3], m[7], m[11]
	local ox, oy, oz = m[1] * a[1] + m[2] * a[2], m[5] * a[1] + m[6] * a[2], m[9] * a[1] + m[10] * a[2]
	local angle, w = 0, 1
	for k = 0, STEPS do
		local s, e = math.sin(FAR * k / STEPS) * len, math.cos(FAR * k / STEPS) * len
		local x, y, z = dx * e + ox * s, dy * e + oy * s, dz * e + oz * s
		-- its tip and its middle (the cloth between the sticks)
		local d = math.max(deep(b, px + x, py + y, pz + z), deep(b, px + x * 0.6, py + y * 0.6, pz + z * 0.6))
		if all and d < BAND * w then -- (deeper already: no need to look)
			for n = 1, #NEXT[i] do
				local j = NEXT[i][n]
				if all[j] then d = math.max(d, between(b, px, py, pz, x, y, z, all[j], Hem.BONES[j][2], SIDE[i] == j and 0.3 * CM or 0)) end
			end
		end
		w = math.min(w, d / BAND)
		if w <= 0 then break end
		angle = angle + w * FAR / STEPS
	end
	return angle, ox, oy, oz
end

local R, D = {}, {}
-- the memory: KH2's cloth has weight, so it is thrown up at most FAST and sinks back at SLOW (degrees a second). The turn with the back
-- (Hem.lean) and the lift (Hem.clear) have FAST each: two steps of 12 add up to 24 degrees a picture at most, the swing on top
local FAST, SLOW, STALE = math.rad(720), math.rad(240), 0.5
function Hem.state()
	local st = { dt = 0, lift = {}, was = {}, q = {}, qwas = {} }
	for i = 1, #Hem.BONES do st.lift[i], st.was[i] = 0, 0 end
	return st
end
-- his four front corners where a raised thigh would throw them up once a stride, up to 78 degrees: a stiff flap in front of his belly (review, 2026-12-26). A
-- little of it keeps his sides clean from behind (12 degrees: nearly all there is to gain). In the jump it gains nothing: KH2's as it is
local FRONTS, STRIDE, FLAP = { [2] = true, [3] = true, [6] = true, [7] = true }, { run = true, nrun = true, brun = true, land = true, climb = true }, math.rad(12)
local CALM = math.rad(20) -- a limit under this is one of the strides: up slowly as well
local HIGHEST = math.rad(55) -- in his other own moves: about where they stood before the cloth between two corners was looked at; higher is a blade in front of him (guard, item)
function Hem.part(i) return FRONTS[i] and 2 or 1 end
local BASE = {} -- move -> its name without the blend
function Hem.most(seq, i)
	if not seq then return nil end
	local n = BASE[seq]
	if not n then n = string.match(seq, "^(.-)_b%d+$") or seq; BASE[seq] = n end
	if n == "hover" then return 0 end -- hangs as it is (Character.air; the user likes it)
	if n == "hjump" or HANG[n] == GLIDE then return 0 end -- its place is fitted (HANG): a lift from there threw one corner of his back up to his shoulder
	if not FRONTS[i] then return nil end
	if n == "jump" then return 0 end
	return (STRIDE[n] or string.sub(n, 1, 6) == "board_") and FLAP or HIGHEST
end
function Hem.tick(st, t)
	if st.t == t then return end
	local dt = st.t and t - st.t or STALE + 1
	local old = dt < 0 or dt > STALE -- not drawn, or in moves of his own meanwhile: nothing to go on from
	for i = 1, #Hem.BONES do st.was[i] = old and 0 or st.lift[i] end
	for i = 1, 9 do st.qwas[i] = not old and st.q[i] or nil end
	st.t, st.dt, st.new = t, old and 1 / 60 or dt, old
end

local function dot(q, i, p, k) return q[i] * p[k] + q[i + 1] * p[k + 1] + q[i + 2] * p[k + 2] end
function Hem.lean(o, body, st)
	local a, c, b, q, p = body.chest, body.back, Hem.IDLE, st.q, st.qwas
	-- chest^-1 * back * bend: the turn as the chest sees it
	for r = 1, 3 do
		local x, y, z = a[r], a[r + 4], a[r + 8]
		local u, v, w = x * c[1] + y * c[5] + z * c[9], x * c[2] + y * c[6] + z * c[10], x * c[3] + y * c[7] + z * c[11]
		q[r * 3 - 2], q[r * 3 - 1], q[r * 3] = u * b[1] + v * b[4] + w * b[7], u * b[2] + v * b[5] + w * b[8], u * b[3] + v * b[6] + w * b[9]
	end
	if p[9] then
		-- from the last picture's to this one's
		local x, y, z = dot(q, 7, p, 4) - dot(q, 4, p, 7), dot(q, 1, p, 7) - dot(q, 7, p, 1), dot(q, 4, p, 1) - dot(q, 1, p, 4)
		local l = math.sqrt(x * x + y * y + z * z)
		if l > 1e-6 and math.atan2(l, dot(q, 1, p, 1) + dot(q, 4, p, 4) + dot(q, 7, p, 7) - 1) > FAST * st.dt then
			about(D, x / l, y / l, z / l, math.sin(FAST * st.dt), math.cos(FAST * st.dt))
			for k = 1, 3 do for r = 0, 2 do q[r * 3 + k] = D[r * 3 + 1] * p[k] + D[r * 3 + 2] * p[k + 3] + D[r * 3 + 3] * p[k + 6] end end
		end
	end
	for r = 0, 2 do
		local x, y, z = a[r * 4 + 1], a[r * 4 + 2], a[r * 4 + 3]
		local u, v, w = x * q[1] + y * q[4] + z * q[7], x * q[2] + y * q[5] + z * q[8], x * q[3] + y * q[6] + z * q[9]
		for k = 0, 2 do o[r * 3 + k + 1] = u * a[k * 4 + 1] + v * a[k * 4 + 2] + w * a[k * 4 + 3] end
	end
	return o
end

function Hem.clear(o, body, m, len, i, st, most, all)
	local zx, zy, zz = m[3], m[7], m[11]
	local was = st.was[i]
	local angle, ox, oy, oz = 0, 0, 0, 0
	if most ~= 0 or was > 0 then angle, ox, oy, oz = Hem.lift(body, m, len, i, all) end
	if most then angle = math.min(angle, most) end
	if not st.new then angle = math.max(math.min(angle, was + (most and most < CALM and SLOW or FAST) * st.dt), was - SLOW * st.dt) end
	st.lift[i] = angle
	if angle > 1e-6 then return Hem.spin(o, about(D, zy * oz - zz * oy, zz * ox - zx * oz, zx * oy - zy * ox, math.sin(angle), math.cos(angle)), m) end
	for k = 1, 12 do o[k] = m[k] end
	return o
end
function Hem.loose(o, T, body, rest, now)
	Hem.mul(R, body.chest, rest)
	local s, k = Hem.SWING, 1 - Hem.SWING -- the swing first (against the chest), then all of it onto the back
	local ax, ay, az = R[3] * k + now[3] * s, R[7] * k + now[7] * s, R[11] * k + now[11] * s
	local n = math.max(math.sqrt(ax * ax + ay * ay + az * az), 1e-6)
	ax, ay, az = ax / n, ay / n, az / n
	local dx, dy, dz = T[1] * ax + T[2] * ay + T[3] * az, T[4] * ax + T[5] * ay + T[6] * az, T[7] * ax + T[8] * ay + T[9] * az
	local px, py, pz = now[4], now[8], now[12]
	Hem.spin(o, T, R)
	o[4], o[8], o[12] = px, py, pz
	-- the shortest turn that brings the stick there
	local zx, zy, zz = o[3], o[7], o[11]
	local x, y, z, c = zy * dz - zz * dy, zz * dx - zx * dz, zx * dy - zy * dx, zx * dx + zy * dy + zz * dz
	local l = math.sqrt(x * x + y * y + z * z)
	if l > 1e-6 then Hem.spin(o, about(D, x / l, y / l, z / l, l, c), o) end
	return o
end

-- the swing (KH2's or the physics', against the belly it was made for): SWING of it, and only outwards: inwards are the trousers
function Hem.front(o, body, f, now)
	Hem.mul(R, body.belly, f[3])
	local nx, ny, nz = now[3], now[7], now[11]
	local s, a = Hem.SWING, f[4]
	local x, y, z = (R[1] * nx + R[5] * ny + R[9] * nz) * s, (R[2] * nx + R[6] * ny + R[10] * nz) * s, (R[3] * nx + R[7] * ny + R[11] * nz) * s + 1 - s
	local n = math.max(math.sqrt(x * x + y * y + z * z), 1e-6)
	x, y, z = x / n, y / n, z / n
	local inwards = a[1] * x + a[2] * y + a[3] * z - a[3] -- against its rest 0, 0, 1
	if inwards < 0 then
		x, y, z = x - a[1] * inwards, y - a[2] * inwards, z - a[3] * inwards
		n = math.max(math.sqrt(x * x + y * y + z * z), 1e-6)
		x, y, z = x / n, y / n, z / n
	end
	Hem.mul(o, body.low, f[2])
	local l = math.sqrt(x * x + y * y) -- the shortest turn from 0, 0, 1 to there, in its own axes
	if l < 1e-6 then return o end
	about(D, -y / l, x / l, 0, l, z)
	local o1, o2, o3, o5, o6, o7, o9, o10, o11 = o[1], o[2], o[3], o[5], o[6], o[7], o[9], o[10], o[11]
	o[1], o[2], o[3] = o1 * D[1] + o2 * D[4] + o3 * D[7], o1 * D[2] + o2 * D[5] + o3 * D[8], o1 * D[3] + o2 * D[6] + o3 * D[9]
	o[5], o[6], o[7] = o5 * D[1] + o6 * D[4] + o7 * D[7], o5 * D[2] + o6 * D[5] + o7 * D[8], o5 * D[3] + o6 * D[6] + o7 * D[9]
	o[9], o[10], o[11] = o9 * D[1] + o10 * D[4] + o11 * D[7], o9 * D[2] + o10 * D[5] + o11 * D[8], o9 * D[3] + o10 * D[6] + o11 * D[9]
	return o
end

-- The Nobody sign on the zip under his collar (rx48, on the zip's slider, on the chest). KH2 itself has it 5 mm in his shirt in every picture as he stands
-- (2 cm in some swings) and one of its lower tips is gone; the user wants it whole (2026-12-24, a named exception: D-ROX-2). Shirt and slider are both stiff
-- on the chest, so its place there is all that counts. DATA, in b068's axes (y up, z ahead): the shirt's outline down the middle, upwards; the sign's tips and
-- its heart in its own axes
Hem.SIGN = "rx48"
local SHIRT = { { -5.328, 3.546 }, { -3.515, 3.405 }, { -1.275, 2.476 }, { -0.964, 2.185 } }
local TIPS = { { -0.033, 0.974, 2.769 }, { 0.026, -1.271, 2.646 }, { 0.041, -1.147, 0.402 }, { -0.018, 1.097, 0.525 }, { -0.001, -0.123, 2.248 } }
local AIR, SIDE, ARM, MOST = 0.15 * CM, 5.5 * CM, 2 * CM, math.rad(15)
local function shirt(y)
	local a, b = SHIRT[1], SHIRT[2]
	for i = 3, #SHIRT do if y > b[1] then a, b = b, SHIRT[i] end end
	return a[2] + (b[2] - a[2]) * (math.max(y, SHIRT[1][1]) - a[1]) / (b[1] - a[1])
end
function Hem.sign(o, c, now)
	local dx, dy, dz = now[4] - c[4], now[8] - c[8], now[12] - c[12]
	local py, pz = c[2] * dx + c[6] * dy + c[10] * dz, c[3] * dx + c[7] * dy + c[11] * dz
	local angle = 0
	for _ = 1, 3 do -- (a turn is no straight line: twice more for the rest)
		local s, e, most = math.sin(angle), math.cos(angle), 0
		for i = 1, #TIPS do
			local t = TIPS[i]
			local x, y, z = now[1] * t[1] + now[2] * t[2] + now[3] * t[3], now[5] * t[1] + now[6] * t[2] + now[7] * t[3], now[9] * t[1] + now[10] * t[2] + now[11] * t[3]
			local side = math.abs(c[1] * (dx + x) + c[5] * (dy + y) + c[9] * (dz + z))
			local v, w = c[2] * x + c[6] * y + c[10] * z, c[3] * x + c[7] * y + c[11] * z
			v, w = v * e + w * s, w * e - v * s
			-- how far it is in the shirt, against how far down it hangs (what hangs level with its ring is not moved by a turn); round his side there is none
			if v < 0 then most = math.max(most, (shirt(py + v) + AIR - pz - w) * math.min(-v / ARM, math.max(SIDE - side, 0) / ARM, 1) / math.max(-v, ARM)) end
		end
		if most <= 0 then break end
		angle = math.min(angle + most, MOST) -- (no memory: his place and the way out never change sides, so it goes as smoothly as the sign itself)
	end
	if angle > 0 then return Hem.spin(o, about(D, -c[1], -c[5], -c[9], math.sin(angle), math.cos(angle)), now) end
	for i = 1, 12 do o[i] = now[i] end
	return o
end

return Hem
