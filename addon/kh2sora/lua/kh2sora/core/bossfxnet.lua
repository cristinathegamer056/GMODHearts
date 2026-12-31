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
--   x, y, z: set_pos / start_pos / se = KH2 cm in ring space (y down); set_rot = radians; set_scale = factors; set_color = factors of red, green, blue and (w) alpha.
--   hit (D-BOSS-46): what a struck fighter shows. id = the row's EffectOnHit (each client finds the element), ent = he, x, y, z = GMod units
--     from his place, yaw = GMod's, 256 steps; the event = {"hit", effect, his handle, x, y, z, yaw deg | nil, off}; off = his invulnerable frames refused it
--   hit_bg (D-BOSS-567): a shot of his met the map. id = the row's EffectOnHit, x, y, z = there, KH2 cm in ring space, rx, ry = the element's turn (256 steps a circle), floor or not;
--     the event = {"hit_bg", effect, x, y, z, rx, ry (radians), floor}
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
--   Who has the entity only later (he joined, or saw it for the first time) asks once (net "kh2sora_boss_fxask": UInt(16) the entity) and gets what still runs,
--   in the same form (net "kh2sora_boss_fxnow"), D-MOB-305:
--   BossFxNet.keep(L, r, e, o)       the server's list L of one entity: record r of event e; o = whose effect it is (o.fx, core/bossfx.lua)
--   BossFxNet.running(L, now) -> records | nil    each one's start and what was set since. Not: what fades or plays its end, a one-time effect with less than LEFT
--     to go, one that stands where he stood at its start (that place is not in the records)
--   BossFxNet.unknown(q, records) -> records      the client: those of effects its queue q (core/bossfxplay.lua) does not have, each with late = true
local BossFxNet = {}

BossFxNet.LEFT = 60 -- GFR (ours)
BossFxNet.MAX = 255 -- records in one message (UInt 8)
BossFxNet.NAME = {
	[0] = "start", "start_pos", "bind", "bind_other", "limit", "motion", "death", "set_pos", "set_rot", "set_scale",
	"loop_end", "loop_end_kill", "kill", "fade", "unbind", "se", "voice", "hit", "light", "face", "set_color", "hit_bg",
}
BossFxNet.OP = {}
for op = 0, #BossFxNet.NAME do BossFxNet.OP[BossFxNet.NAME[op]] = op end

-- op -> its payload in order: { field, bits }; bits "f" = Float, "b" = Bool
local X, Y, Z, ID = { "x", "f" }, { "y", "f" }, { "z", "f" }, { "id", 8 }
local LAYOUT = {
	start = { ID }, start_pos = { ID, X, Y, Z }, bind = { ID }, bind_other = { ID, { "ent", 16 } }, limit = { ID },
	motion = { ID }, death = { ID },
	set_pos = { X, Y, Z }, set_rot = { X, Y, Z }, set_scale = { X, Y, Z },
	set_color = { X, Y, Z, { "w", "f" } },
	loop_end = {}, loop_end_kill = {}, kill = {}, fade = { { "n", "f" }, { "free", "b" } }, unbind = {},
	se = { { "id", 32 }, X, Y, Z }, voice = { { "cue", 16 }, { "prio", 8 } },
	hit = { ID, { "ent", 16 }, X, Y, Z, { "yaw", 8 }, { "off", "b" } },
	hit_bg = { ID, X, Y, Z, { "rx", 8 }, { "ry", 8 }, { "floor", "b" } },
	light = { { "r", 8 }, { "g", 8 }, { "b", 8 }, { "n", "f" }, { "out", "b" } }, face = { { "id", 16 }, { "on", "b" } },
}
local PAYLOAD = {}
for name, l in pairs(LAYOUT) do PAYLOAD[BossFxNet.OP[name]] = l end

-- BossObj's event names (core/bdxcall obj / world / battle, core/bossobj.lua) -> op name
local KIND = {
	fx = "start", fx_pos = "start_pos", fx_bind = "bind", fx_bind_other = "bind_other", fx_limit = "limit",
	fx_motion = "motion", fx_death = "death", fx_set_pos = "set_pos", fx_set_rot = "set_rot", fx_set_scale = "set_scale", fx_set_color = "set_color",
	fx_loop_end = "loop_end", fx_loop_end_kill = "loop_end_kill", fx_kill = "kill", fx_fade = "fade", fx_unbind = "unbind",
	se = "se", voice = "voice", hit = "hit", hit_bg = "hit_bg", light = "light", face = "face",
}

local function steps(a) return math.floor(a / (2 * math.pi) * 256 + 0.5) % 256 end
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
	if kind == "hit_bg" then
		r.id = tonumber(e[2]) or 0
		if r.id < 1 or r.id > 255 then return nil end
		r.x, r.y, r.z, r.rx, r.ry, r.floor = e[3], e[4], e[5], steps(e[6]), steps(e[7]), e[8] == true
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
	elseif kind == "set_color" then
		r.x, r.y, r.z, r.w = e[3], e[4], e[5], e[6]
	elseif kind == "bind_other" then
		r.ent = ent_of and ent_of(e[3]) or 0
	elseif kind == "fade" then
		r.n, r.free = e[3], e[4] == true or e[4] == 1
	end
	return r
end

local STARTS, PUTS, ENDS = {}, {}, {}
for op, name in pairs(BossFxNet.NAME) do
	STARTS[op] = LAYOUT[name][1] == ID and name ~= "hit" and name ~= "hit_bg" or nil
	PUTS[op] = name:find("^set_") and true or name == "unbind" or nil
	ENDS[op] = name:find("^loop_end") and true or name == "kill" or name == "fade" or nil
end
function BossFxNet.keep(L, r, e, o)
	if STARTS[r.op] then
		for h, k in pairs(L) do if not (k.o.fx and k.o.fx[k.full]) then L[h] = nil end end -- (over by itself)
		L[r.handle] = { full = e.handle, o = o, r }
	elseif ENDS[r.op] then L[r.handle] = nil
	elseif PUTS[r.op] and L[r.handle] then
		local k = L[r.handle]
		for i = 2, #k do if k[i].op == r.op then table.remove(k, i) break end end
		k[#k + 1] = r
	end
end
local STOOD = 3 -- DATA PAX row flags: bit 0 = on a bone, bit 1 = at its start only
local FREE = { [BossFxNet.OP.start] = true, [BossFxNet.OP.start_pos] = true } -- (on nobody: a point)
local DRIFT = 0.25 -- s: a clock that stood still meanwhile (a duel, an end scene)
function BossFxNet.running(L, now)
	local hs, out = {}, nil
	for h, k in pairs(L) do
		local x = k.o.fx and k.o.fx[k.full]
		local row = x and x.row
		if row and not (x.ended or x.until_) and (row.loop or (row.delay or 0) + row.total - x.age >= BossFxNet.LEFT)
			and ((row.flags or 0) % 4 ~= STOOD or FREE[k[1].op]) then hs[#hs + 1] = h end
	end
	table.sort(hs, function(a, b) return L[a].full < L[b].full end)
	for _, h in ipairs(hs) do
		local k = L[h]
		local t0 = now - k.o.fx[k.full].age / 60
		local by = math.abs(t0 - k[1].t) > DRIFT and t0 - k[1].t or 0
		out = out or {}
		for _, r in ipairs(k) do
			local c = {}
			for n, v in pairs(r) do c[n] = v end
			c.t = math.min(r.t + by, now)
			out[#out + 1] = c
		end
	end
	return out
end
function BossFxNet.unknown(q, records)
	local has, out = {}, {}
	for h in pairs(q.by) do has[h] = true end
	for _, r in ipairs(q.recs) do if STARTS[r.op] then has[r.handle] = true end end
	for _, r in ipairs(records) do
		if not has[r.handle] then
			local c = { late = true }
			for n, v in pairs(r) do c[n] = v end
			out[#out + 1] = c
		end
	end
	return out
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
-- `hit` with an id from here on: a guard on his body (Large Body's belly) met another attack: id - MET = the guard's row's EffectOnHit; which element of his file that is, each client
-- finds as a hit's, with its own bit of the key (EXE: 0x10). It stands at x, y, z from HIM (ent), not from the struck one
BossFxNet.MET = 128

return BossFxNet
