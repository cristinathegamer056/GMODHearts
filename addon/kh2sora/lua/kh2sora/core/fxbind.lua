-- How KH2 ties an effect to its owner (s9, user: Reflect's burst went with Sora). Pure: no GMod globals.
-- DATA: the PAX element's flags (+0x10) in P_EX100*.a.us and magic/*_n.mag (the same at levels 1..3 but for FULL): bit 0 = tied to his bone, bit 1 = only at
-- its start (it stays there, turned as he was), bit 2 = his place but not his turn. The names of the bits: OpenKH (Bind, BindOnlyStart, BindOnlyPos).
-- builder/tests/test_fxbind.py checks these lists against the player's own files.
--   FxBind.mode(elem) -> "start" | "pos" | nil     elem = "sora.48", "reflect_2.4", "fire_1.0~22"; nil = all of him (bit 0 alone), or not tied
--   FxBind.follows(elem, bound) -> follows, turns  bound = the pack's flag (bit 0 set, bit 2 clear)
-- finalfx (wish: Final Form's effects stood wrong): what KH2 makes of the bone (EXE the bone's matrix, EXE its use):
--   bit 2 clear: place, offset and turn all by the bone's whole matrix, not by his facing. Bit 2 set: the element's offset is laid out by the
--   bone's matrix, its turn is its own in the WORLD's axes (neither the bone nor his facing turns it).
--   FxBind.glue(elem, bound, pos, basis) -> pos, basis | nil   pos = the bone's origin (GMod), basis = the axes of what the packs hold there
--       (FX.build_batch's): FxBind.turned(a real bone's own), FxBind.root(yaw) for his origin; nil = draw it at FxBind.WORLD_YAW
--   FxBind.world(elem, bound) -> bool   bit 2: drawn in the world's axes. bound is clear for it, the lists tell it from an untied one
--   FxBind.root(yaw) -> basis   bone word 0x4000: his own axes at that yaw (GMod degrees)
local FxBind = {}

local KHCM
if include then KHCM = include("kh2sora/core/units.lua").KHCM_PER_UNIT else KHCM = require("kh2sora.core.units").KHCM_PER_UNIT end
FxBind.WORLD_YAW = 0 -- GUESS: which way of a GMod map is KH2's world +z
-- DATA P_EX100*.a.us +0x1C: the offsets (KH cm, the bone's axes) of the elements with bit 2 whose offset is not only straight up on his root. Their
-- recordings hold it in the world's axes (builder/gmod/fxdata.py), so it is taken out there and laid out by the bone
local OFFSET = {
	["sora.15"] = { 3.881, 0, 0 }, ["sora.41"] = { 13.832, 0, 0 }, ["sora.53"] = { 8.791, 0, -1.129 }, ["sora.54"] = { 7.942, -14.424, -1.202 },
	["sora.55"] = { 8.551, -14.424, 6.01 }, ["limit.42"] = { 12.02, 0, 0 }, ["master.101"] = { 9.359, 0, 0 },
	["final.26"] = { 9.586, 0, 0 }, ["final.44"] = { -60.004, 0, 0 }, ["final.47"] = { -59.985, 0, 0 },
	["anti.17"] = { 6.298, -96.292, 48.099 }, ["anti.18"] = { 10.758, 0, 0 }, ["anti.19"] = { 10.758, 0, 0 },
	["anti.24"] = { 13.102, 0, 0 }, ["anti.25"] = { 9.359, 0, 0 },
}

local START = {
	sora = "1 30 34 40 48 49 50 52 53 54 55 56",
	valor = "15",
	wisdom = "25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41 42 43",
	limit = "21 22 33 38 39 45 56",
	final = "21 22 23 24 30 31 32 33 34 36 37 38 39 40 43 52 53 54 55 56 57",
	anti = "20 100",
	blizzard = "1 7", thunder = "1", cure = "1", magnet = "1",
	reflect = "4 5 6 8 9 10 14 15 16",
}
local POS = {
	sora = "15 33 41",
	valor = "17",
	wisdom = "100",
	limit = "41 42 43 55 100",
	master = "20 21 101",
	final = "25 26 28 44 45 46 47 58 59",
	anti = "17 18 19 24 25",
	fire = "2 6 7 8 9 10 11 12", cure = "0 3 4",
}
local FULL = { ["fire_2.2"] = true, ["fire_2.10"] = true } -- Fira's rings turn with him, Fire's and Firaga's do not
local modes = {}
for mode, t in pairs({ start = START, pos = POS }) do
	for set, ids in pairs(t) do
		for id in string.gmatch(ids, "%d+") do modes[set .. "." .. id] = mode end
	end
end

local known = {} -- elem -> mode | false (no string is made in a frame)
function FxBind.mode(elem)
	local m = known[elem]
	if m == nil then
		local set, id = string.match(elem or "", "^(%a+)_?%d*%.(%d+)")
		m = set and not FULL[elem] and modes[set .. "." .. id] or false
		if elem then known[elem] = m end
	end
	return m or nil
end

-- Row flag 0x20000: it hangs on the camera, not on his bone (EXE; the bosses' own: core/bossfxplay.lua on_view), so only the one who does
-- it sees it. DATA, every file of Sora, the forms, the Keyblades, the spells, the bosses and the Heartless: of what cl_fx.lua draws only this one, the
-- red round the edges of the screen and the sparks of Limit Form's last blow on the ground (A304). = how far its plane goes to the side for each cm ahead
--   FxBind.on_view(elem) -> number | nil ; FxBind.view(right, up, forward[, k]) -> basis   (x, -y, -z) of KH2's camera, as a tied element's recording has them;
--       k = so much wider and higher ; FxBind.widen(elem, fov) -> k   1, or what a screen wider than its plane needs (ours: 119 degrees and more)
local VIEW = {
	["limit.58"] = 355.2 / 208.6,
}
function FxBind.on_view(elem) return VIEW[elem or ""] end
function FxBind.view(r, u, f, k)
	k = k or 1
	return { x = { x = r.x * k, y = r.y * k, z = r.z * k }, y = { x = u.x * k, y = u.y * k, z = u.z * k }, z = { x = -f.x, y = -f.y, z = -f.z } }
end
function FxBind.widen(elem, fov) return math.max(1, math.tan(math.rad(math.min(fov, 170) / 2)) / VIEW[elem] * 1.02) end

function FxBind.world(elem, bound) return not bound and FxBind.mode(elem) ~= nil end
function FxBind.offset(elem) return OFFSET[elem] end

--   FxBind.turned(basis) -> basis   a real bone's own axes (+x, +y, +z in GMod) -> the axes of what the packs hold of an effect
--       tied to it: (x, -y, -z). KH2 multiplies a real bone's matrix by diag(1, -1, -1) on the MODEL's side (EXE; the mesh
--       alike, EXE; the Keyblade words 0x4003 to 0x4008 end there too, EXE), so a point lies where a mesh vertex
--       with the same numbers does; the packs turn every tied element over, which is right for 0x4000 alone. cl_fx.lua boneBasis
function FxBind.turned(b)
	local y, z = b.y, b.z
	return { x = b.x, y = { x = -y.x, y = -y.y, z = -y.z }, z = { x = -z.x, y = -z.y, z = -z.z } }
end

function FxBind.root(yaw)
	local a = math.rad(yaw)
	local s, c = math.sin(a), math.cos(a)
	return { x = { x = -s, y = c, z = 0 }, y = { x = 0, y = 0, z = 1 }, z = { x = c, y = s, z = 0 } }
end

local W = FxBind.root(FxBind.WORLD_YAW)
function FxBind.glue(elem, bound, pos, basis)
	if not FxBind.world(elem, bound) then return pos, basis end
	local o = OFFSET[elem]
	if not o or not basis then return pos, nil end
	local X, Y, Z = basis.x, basis.y, basis.z
	local out = {}
	for _, k in ipairs({ "x", "y", "z" }) do
		-- + the bone's matrix on (x, -y, -z) (a tied element's axes), - the same offset as the recording holds it: (-x, -y, z)
		out[k] = pos[k] + (X[k] * o[1] - Y[k] * o[2] - Z[k] * o[3] + W.x[k] * o[1] + W.y[k] * o[2] - W.z[k] * o[3]) / KHCM
	end
	return out, nil
end

-- finalfx: bits 0x20 + 0x40 without 0x80: KH2 ends the effect when the motion that started it ends (EXE,
-- EXE), at once or fading over the frames in the element's byte +5 ("58:4" = 4; EXE). The others play to their own end.
--   FxBind.ends(elem) -> seconds | nil      GUESS-light: a frame = 1/60 s
local ENDS = {
	sora = "31:4 32 33 35:2 36:2 37 38:2 41:2 44 45 46 47 51:4 110:10 111:10",
	valor = "13:4 14:4 16:6 17:6 19:8 20:6",
	wisdom = "110:10 111:10 112:10",
	limit = "26:10 27:6 28 29:8 30 31 38 44 47 48 49 51 52 53 54 55",
	master = "20 21",
	final = "20 25 26 27 28 29 42 44 45 46 47 48 49 50 51 58:4 59:4 60:6 61:6 62:4 63:4",
	anti = "17:14 18:14 19:14 22:10 23:10 26:8 27:10",
}
local ends = {}
for set, ids in pairs(ENDS) do
	for id, f in string.gmatch(ids, "(%d+):?(%d*)") do ends[set .. "." .. id] = (tonumber(f) or 0) / 60 end
end
function FxBind.ends(elem) return ends[elem] end

-- What goes with his BODY, not with a motion (EXE): a motion ends only what has bit 0x20 (EXE puts just those on the motion's list, EXE walks
-- it). The others with 0x40 + 0x200 end when their owner is no more (EXE), over byte +5 frames = 0: at once. KH2 makes a new body at
-- a Drive and at Revert (EXE): so the drive-in's glow (sora.2 to 13) goes with the old body, and the loops of a form's start shine as long as the form is worn.
for i = 2, 13 do ends["sora." .. i] = 0 end
--   FxBind.turn(elem) -> frames, mix, last | nil   such a loop of a form's start (nil = none); past its recording it goes round in the last so many of the 160 frames the
--       packs have, behind the flash at its beginning (about 50 frames). Ours: the length whose two ends fit best; KH2 plays them on with new dice.
--       mix = the frames over which one end runs into the other, for those whose ends do not fit (up to 39 cm apart); last = it goes back from there already, not from frame 160
local TURN = {
	valor = "1:102:10 5:20 6:20",
	wisdom = "11:102:10 12:102:10 100:56:14",
	master = "5:20 6:20 100:64:10 101:50:10",
	final = "1:70 3:70 4:70 5:70 6:70 7:70 8:70 9:70 10:70 11:70 12:70 100:60:12:156",
	anti = "1:100 5:76 6:76",
}
local turns, mixes, lasts = {}, {}, {}
for set, ids in pairs(TURN) do
	for id, f, m, l in string.gmatch(ids, "(%d+):(%d+):?(%d*):?(%d*)") do
		local e = set .. "." .. id
		turns[e], mixes[e], lasts[e] = tonumber(f), tonumber(m), tonumber(l)
	end
end
function FxBind.turn(elem) return turns[elem], mixes[elem], lasts[elem] end

function FxBind.follows(elem, bound)
	local m = FxBind.mode(elem)
	if m == "start" then return false, false end
	if m == "pos" then return true, false end
	return bound and true or false, bound and true or false
end

return FxBind
