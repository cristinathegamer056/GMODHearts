-- core/loco.lua's state as a flat table of numbers / bools, so the move glue can keep it in the player's NetworkVars
-- (predicted with the player) and rebuild it every tick. Pure: no GMod globals.
-- Under GMod: local Pack = include("kh2sora/core/loco_pack.lua"). Under LuaJIT tests: require("kh2sora.core.loco_pack").
--   Pack.pack(state) -> flat { [field] = number|bool }     (state.ev is per step and not kept)
--   Pack.unpack(flat) -> state                              (a state Loco.step accepts)
--   Pack.FIELDS = { {name, "Float"|"Int"|"Bool"}, ... }     every key of a packed table, with a NetworkVar type
--   Pack.mode_id(name) -> 1.. (0 = unknown; 12 / 13 = the phase 3 swings, 14 / 15 = guard / reflect, 16 / 17 = wall / airwall, 18 = airrecover, 19 / 20 = drive / entry, 21 = adodge, 22 = item, 23 = cast, 24 / 25 = qrun / qrun_end, 26 / 27 = glide / hover, appended so the old ids stay), Pack.mode_name(id) -> name | nil (0 = none: no Loco state yet)
-- drive task 6: form (Int, the Drive Form id: 0 base, 1 Valor), drive_done (Int, the last Drive queue seq the step took:
--   KS_drive_done, R4: the server's queue reset sets it = DriveSeq), hjump (Bool, this jump is the High Jump B003 / slot
--   806: R5, so client and server pick the same motion after an unpack), drive_to (the form the drive-in swaps to; a Float
--   slot holding a small id: the Int budget keeps its last free slot, R4).
-- master task 4: adodge_ok (Bool: this airtime may still Aerial Dodge, KH2 +0x124 bit 1; a Bool, so the last Int slot stays free).
-- Keep FIELDS in step with Loco.new's fields (tests/test_loco_pack.lua runs a whole script through pack / unpack).
local Hurt
if include then
	Hurt = include("kh2sora/core/hurt.lua")
else
	Hurt = require("kh2sora.core.hurt")
end
local Attack
if include then
	Attack = include("kh2sora/core/attack.lua")
else
	Attack = require("kh2sora.core.attack")
end
local Pack = {}

Pack.MODES = { "idle", "walk", "run", "jump", "fall", "land", "roll", "flinch", "airflinch", "blow", "blowland", "attack", "airattack",
	"guard", "reflect", "wall", "airwall", "airrecover", "drive", "entry", "adodge", "item", "cast", "qrun", "qrun_end", "glide", "hover",
	"limit", "airlimit", "hang", "climb" } -- the branches agree on these numbers. 14 / 15: guard task 3, 16 / 17: fx plan task 6
	-- (the wall rebound), 18: aerial recovery plan task 2 (A212), 19 / 20: drive task 6 (A120 drive-in, the form's entry), 21: master task 4 (A160 Aerial Dodge), 22: items task 3 (A110), 23: magic task 7 (a spell's cast motion,
	-- state.atk), 24 / 25: wisdom task 6 (A150 / A151 Quick Run), 26 / 27: final task 4 (E170-E173), 28 / 29: limit task 7 (a Limit command's motion on the
	-- floor / in the air, state.atk), appended; 30 / 31: the ledge grab (A100 / A101)
local MODE_ID = {}
for i, m in ipairs(Pack.MODES) do MODE_ID[m] = i end

function Pack.mode_id(name)
	return MODE_ID[name] or 0
end

function Pack.mode_name(id)
	return Pack.MODES[id]
end

Pack.FIELDS = {
	{ "mode", "Int" }, { "gfr", "Int" },
	{ "vx", "Float" }, { "vy", "Float" }, { "vz", "Float" },
	{ "yaw", "Float" }, { "want_yaw", "Float" }, { "y", "Float" },
	{ "arc_h", "Float" }, { "arc_apex", "Float" }, { "arc_base", "Float" }, { "air", "Float" },
	{ "takeoff", "Int" }, { "hvx", "Float" }, { "hvz", "Float" },
	{ "held", "Bool" }, { "released", "Bool" }, { "no_steer", "Int" }, { "land_age", "Int" },
	{ "last_drop", "Float" }, { "ceiling_hit", "Bool" },
	{ "iframes", "Int" }, { "roll_air", "Bool" }, { "cvx", "Float" }, { "cvz", "Float" },
	{ "hfront", "Bool" }, { "hlow", "Bool" },
	{ "push_v", "Float" }, { "pdx", "Float" }, { "pdz", "Float" },
	{ "bvxz", "Float" }, { "bvy", "Float" }, { "bmin", "Float" }, { "bdx", "Float" }, { "bdz", "Float" },
	-- phase 3 task 4 (the Float budget is near full: Int / Bool only). atk = the swing's KH2 motion number (0 = none).
	{ "atk", "Int" }, { "d74", "Int" }, { "d75", "Int" }, { "cmd_lock", "Int" }, { "connected", "Bool" }, { "swing", "Int" },
	-- weapons task 4: the gun facing (KH yaw rad; = yaw with no aim)
	{ "gun_face", "Float" },
	-- guard task 3 (Int): the 80 KH frames after a block, the last block seq taken
	{ "guard_inv", "Int" }, { "block_done", "Int" },
	-- sound plan fix wave: the mode start counter (Loco.next_seq; cl_sound.lua's exact restart key)
	{ "mseq", "Int" },
	-- aircombo1 final review fix 4 (appended): the root yaw A332 / A333 folded into yaw so far (Loco spin_rewind gives it back on a cut)
	{ "spin_yaw", "Float" },
	-- drive task 6 (appended)
	{ "form", "Int" }, { "drive_done", "Int" }, { "hjump", "Bool" }, { "drive_to", "Float" },
	-- master task 4 (appended)
	{ "adodge_ok", "Bool" },
	-- final task 4 (appended): the glide leans left / right (its motion)
	{ "gbank_l", "Bool" }, { "gbank_r", "Bool" },
	{ "hang_off", "Bool" }, -- ledge grab (appended): no new grab before the floor
}

function Pack.pack(s)
	return {
		mode = Pack.mode_id(s.mode), gfr = s.gfr,
		vx = s.vel.x, vy = s.vel.y, vz = s.vel.z,
		yaw = s.yaw, want_yaw = s.want_yaw, y = s.y,
		arc_h = s.arc.h, arc_apex = s.arc.apex, arc_base = s.arc.base, air = s.air,
		takeoff = s.takeoff, hvx = s.hvel.x, hvz = s.hvel.z,
		held = s.held and true or false, released = s.released and true or false,
		no_steer = s.no_steer, land_age = s.land_age,
		last_drop = s.last_drop, ceiling_hit = s.ceiling_hit and true or false,
		iframes = s.iframes, roll_air = s.roll_air and true or false,
		cvx = s.carry.x, cvz = s.carry.z,
		hfront = s.hfront and true or false, hlow = s.hlow and true or false,
		push_v = s.push.v, pdx = s.pdir.x, pdz = s.pdir.z,
		bvxz = s.blow.vxz, bvy = s.blow.vy, bmin = s.blow.minxz, bdx = s.bdir.x, bdz = s.bdir.z,
		atk = Attack.motion_id(s.atk), d74 = s.d74 or 0, d75 = s.d75 or 0, cmd_lock = s.cmd_lock or 0,
		connected = s.connected and true or false, swing = s.swing or 0,
		gun_face = s.gun_face or s.yaw,
		guard_inv = s.guard_inv or 0, block_done = s.block_done or 0,
		mseq = s.mseq or 0,
		spin_yaw = s.spin_yaw or 0,
		form = s.form or 0, drive_done = s.drive_done or 0, hjump = s.hjump and true or false, drive_to = s.drive_to or 0,
		adodge_ok = s.adodge_ok and true or false,
		gbank_l = s.bank == "l", gbank_r = s.bank == "r",
		hang_off = s.hang_off and true or false,
	}
end

function Pack.unpack(f)
	local mode = Pack.mode_name(f.mode) or "idle"
	local hfront, hlow = f.hfront and true or false, f.hlow and true or false
	return {
		mode = mode, gfr = f.gfr or 0,
		vel = { x = f.vx or 0, y = f.vy or 0, z = f.vz or 0 },
		yaw = f.yaw or 0, want_yaw = f.want_yaw or 0, y = f.y or 0,
		ev = {},
		arc = { h = f.arc_h or 0, apex = f.arc_apex or 0, base = f.arc_base or 0 },
		air = f.air or 0,
		takeoff = f.takeoff or 0, hvel = { x = f.hvx or 0, z = f.hvz or 0 },
		held = f.held and true or false, released = f.released and true or false,
		no_steer = f.no_steer or 0, land_age = f.land_age or -1,
		last_drop = f.last_drop or 0, ceiling_hit = f.ceiling_hit and true or false,
		iframes = f.iframes or 0, roll_air = f.roll_air and true or false,
		carry = { x = f.cvx or 0, z = f.cvz or 0 },
		anim = Hurt.anim(mode, hfront, hlow), hfront = hfront, hlow = hlow,
		push = { v = f.push_v or 0, total = 0, frames = 0 }, pdir = { x = f.pdx or 0, z = f.pdz or 0 },
		blow = { vxz = f.bvxz or 0, vy = f.bvy or 0, minxz = f.bmin or 0, x = 0, y = 0, frames = 0 },
		bdir = { x = f.bdx or 0, z = f.bdz or 0 },
		atk = Attack.motion_name(f.atk), d74 = f.d74 or 0, d75 = f.d75 or 0, cmd_lock = f.cmd_lock or 0,
		connected = f.connected and true or false, swing = f.swing or 0,
		gun_face = f.gun_face or f.yaw or 0,
		guard_inv = f.guard_inv or 0, block_done = f.block_done or 0,
		mseq = f.mseq or 0,
		spin_yaw = f.spin_yaw or 0,
		form = f.form or 0, drive_done = f.drive_done or 0, hjump = f.hjump and true or false,
		jump_seq = f.hjump and "hjump" or "jump",
		drive_to = math.floor((f.drive_to or 0) + 0.5),
		adodge_ok = f.adodge_ok and true or false,
		bank = f.gbank_l and "l" or f.gbank_r and "r" or nil,
		hang_off = f.hang_off and true or false,
	}
end

return Pack
