-- A boss's effect and sound events as one binary net message (plan 5 Task 4, D-BOSS-27). Pure: the writer and the reader
-- are tables of functions, so the tests need no GMod (tests/test_bossfxnet.lua).
-- Under GMod: include("kh2sora/core/bossfxnet.lua"); LuaJIT: require("kh2sora.core.bossfxnet").
--
-- Net "kh2sora_boss_fx" (sv_boss.lua -> every client; entities/kh2sora_boss.lua hands it to KH2Sora.BossFxEvents):
--   UInt(16) the boss's entity index, UInt(8) n, then n records:
--   UInt(5) op, UInt(16) handle ((h - BossObj.FX0) / 16 % 65536; 0 for se / voice / face), Float t = the server time of the
--   event's own KH2 frame, then the op's payload (LAYOUT below).
-- After 65536 effects a handle comes again (the 65,537th is 1): a client drops an old instance under a reused handle.
-- A full message of the largest op (hit: 182 bits) is 24 + 255 x 182 bits = 5805 bytes; GMod's limit is 64 KB.
--
-- A record is a table with named fields: { op, handle, t, and by op: id, x, y, z, ent, n, free, cue, prio, r, g, b, out, on }.
--   x, y, z: set_pos / start_pos / se = KH2 cm in ring space (y down); set_rot = radians; set_scale = factors.
--   hit (D-BOSS-46): what a struck fighter shows. id = the row's EffectOnHit (each client finds the element), ent = he, x, y, z = GMod units
--     from his place, yaw = GMod's, 256 steps; the event = {"hit", effect, his handle, x, y, z, yaw deg | nil, off}; off = his invulnerable frames refused it
--   light (Data Axel plan Task 7): the map's colour r, g, b (a byte each, 128 = as it is) in n GFR; out = that light goes in n GFR. handle = which
--     light (1, 2, ..), not an effect's. face: a picture script of his face, id = its number, on or off (handle 0)
--   ent (bind_other): the other object's entity index, 0 = not known. n (fade): GFR. id: his PAX element id (se: sound id).
--
--   BossFxNet.record(e, t, fx0, ent_of) -> record | nil, bad   one BossObj event as a record. nil = not an effect / sound
--     event (screen, camera, ...); nil, true = one that names no effect the message can carry: an element id outside
--     0..255 (KH2 finds no element and answers 0: EXE) or a handle that is not one of ours (the null effect).
--     ent_of(engine handle) -> entity index
--   BossFxNet.write(w, ent_index, records, from) -> next, bits   one message from records[from] (default 1) on, at most
--     MAX; next = the first record left for another message (nil: all written)
--   BossFxNet.read(r) -> ent_index, records
--   w = { UInt = f(v, bits), Float = f(v), Bool = f(v) }, r = { UInt = f(bits), Float = f(), Bool = f() }
local BossFxNet = {}

BossFxNet.MAX = 255 -- records in one message (UInt 8)
BossFxNet.NAME = {
	[0] = "start", "start_pos", "bind", "bind_other", "limit", "motion", "death", "set_pos", "set_rot", "set_scale",
	"loop_end", "loop_end_kill", "kill", "fade", "unbind", "se", "voice", "hit", "light", "face",
}
BossFxNet.OP = {}
for op = 0, #BossFxNet.NAME do BossFxNet.OP[BossFxNet.NAME[op]] = op end

-- op -> its payload in order: { field, bits }; bits "f" = Float, "b" = Bool
local X, Y, Z, ID = { "x", "f" }, { "y", "f" }, { "z", "f" }, { "id", 8 }
local LAYOUT = {
	start = { ID }, start_pos = { ID, X, Y, Z }, bind = { ID }, bind_other = { ID, { "ent", 16 } }, limit = { ID },
	motion = { ID }, death = { ID },
	set_pos = { X, Y, Z }, set_rot = { X, Y, Z }, set_scale = { X, Y, Z },
	loop_end = {}, loop_end_kill = {}, kill = {}, fade = { { "n", "f" }, { "free", "b" } }, unbind = {},
	se = { { "id", 32 }, X, Y, Z }, voice = { { "cue", 16 }, { "prio", 8 } },
	hit = { ID, { "ent", 16 }, X, Y, Z, { "yaw", 8 }, { "off", "b" } },
	light = { { "r", 8 }, { "g", 8 }, { "b", 8 }, { "n", "f" }, { "out", "b" } }, face = { { "id", 16 }, { "on", "b" } },
}
local PAYLOAD = {}
for name, l in pairs(LAYOUT) do PAYLOAD[BossFxNet.OP[name]] = l end

-- BossObj's event names (core/bdxcall obj / world / battle, core/bossobj.lua) -> op name
local KIND = {
	fx = "start", fx_pos = "start_pos", fx_bind = "bind", fx_bind_other = "bind_other", fx_limit = "limit",
	fx_motion = "motion", fx_death = "death", fx_set_pos = "set_pos", fx_set_rot = "set_rot", fx_set_scale = "set_scale",
	fx_loop_end = "loop_end", fx_loop_end_kill = "loop_end_kill", fx_kill = "kill", fx_fade = "fade", fx_unbind = "unbind",
	se = "se", voice = "voice", hit = "hit", light = "light", face = "face",
}

function BossFxNet.record(e, t, fx0, ent_of)
	local kind = KIND[e[1]]
	if not kind then return nil end
	local r = { op = BossFxNet.OP[kind], handle = 0, t = t }
	if kind == "se" then
		r.id, r.x, r.y, r.z = e[2] % 2 ^ 32, e[3], e[4], e[5]
		return r
	elseif kind == "voice" then
		r.cue, r.prio = e[2] % 65536, (e[3] or 0) % 256
		return r
	end
	if kind == "hit" then
		r.id, r.ent = tonumber(e[2]) or 0, ent_of and ent_of(e[3]) or 0
		if r.id < 1 or r.id > 255 then return nil end -- EffectOnHit 0: a hit that shows nothing
		r.x, r.y, r.z, r.yaw = e[4], e[5], e[6], math.floor((e[7] or 0) % 360 * 256 / 360 + 0.5) % 256
		r.off = e[8] == true
		return r
	end
	if kind == "light" then
		r.handle, r.out = (e.n or 0) % 65536, e[2] == "fade"
		if r.out then r.r, r.g, r.b, r.n = 128, 128, 128, e[3] else r.r, r.g, r.b, r.n = e[2] % 256, e[3] % 256, e[4] % 256, e[5] end
		return r
	elseif kind == "face" then
		r.id, r.on = e[2] % 65536, e[3] == true
		return r
	end
	-- a start event has its handle by name and the element id first; the others have the handle first
	local n = ((e.handle or e[2] or 0) - fx0) / 16
	if n < 1 or n ~= math.floor(n) then return nil, true end
	r.handle = n % 65536
	if LAYOUT[kind][1] == ID then
		r.id = e.id or e[2]
		if type(r.id) ~= "number" or r.id < 0 or r.id > 255 then return nil, true end
	end
	if kind == "start_pos" or kind == "set_pos" or kind == "set_rot" or kind == "set_scale" then
		r.x, r.y, r.z = e[3], e[4], e[5]
	elseif kind == "bind_other" then
		r.ent = ent_of and ent_of(e[3]) or 0
	elseif kind == "fade" then
		r.n, r.free = e[3], e[4] == true or e[4] == 1
	end
	return r
end

function BossFxNet.write(w, ent_index, records, from)
	from = from or 1
	local last = math.min(#records, from + BossFxNet.MAX - 1)
	local bits = 0
	local function uint(v, n) w.UInt(v, n); bits = bits + n end
	uint(ent_index, 16)
	uint(last - from + 1, 8)
	for i = from, last do
		local r = records[i]
		uint(r.op, 5)
		uint(r.handle, 16)
		w.Float(r.t); bits = bits + 32
		for _, p in ipairs(PAYLOAD[r.op]) do
			local v, k = r[p[1]], p[2]
			if k == "f" then w.Float(v); bits = bits + 32 elseif k == "b" then w.Bool(v); bits = bits + 1 else uint(v, k) end
		end
	end
	return last < #records and last + 1 or nil, bits
end

function BossFxNet.read(r)
	local ent_index = r.UInt(16)
	local out = {}
	for i = 1, r.UInt(8) do
		local rec = { op = r.UInt(5), handle = r.UInt(16), t = r.Float() }
		local layout = PAYLOAD[rec.op]
		if not layout then break end -- not one of ours: its length is not known, so nothing after it can be read
		for _, p in ipairs(layout) do
			local k = p[2]
			if k == "f" then rec[p[1]] = r.Float() elseif k == "b" then rec[p[1]] = r.Bool() else rec[p[1]] = r.UInt(k) end
		end
		out[i] = rec
	end
	return ent_index, out
end

-- `hit` with this id is no EffectOnHit: the held Sora's own Keyblade stopped the blow (Sephiroth's Block; core/bossrun.lua parry): KH2's system.13
BossFxNet.PARRY = 255

return BossFxNet
