-- core/bossfxnet.lua (plan 5 Task 4): a boss's effect / sound events as one binary message, and its receiver in
-- entities/kh2sora_boss.lua. The stream below keeps every value as GMod's net library would (bits, float32), so a wrong
-- order, a wrong width or an overflow shows. No GMod here.
local check = require("lib.check")
local ffi = require("ffi")
local N = require("kh2sora.core.bossfxnet")
local BossObj = require("kh2sora.core.bossobj")
local FX0 = BossObj.FX0

local function f32(v) return tonumber(ffi.new("float[1]", v)[0]) end
local function stream()
	local s = { q = {}, bits = 0, at = 0 }
	local function put(kind, bits, v) s.q[#s.q + 1] = { kind, bits, v }; s.bits = s.bits + bits end
	local function get(kind, bits)
		s.at = s.at + 1
		local e = s.q[s.at]
		assert(e, "read past the end")
		assert(e[1] == kind and e[2] == bits, ("read %s %d, written %s %d"):format(kind, bits, e[1], e[2]))
		return e[3]
	end
	s.w = {
		UInt = function(v, bits)
			assert(v == math.floor(v) and v >= 0 and v < 2 ^ bits, tostring(v) .. " does not fit " .. bits .. " bits")
			put("u", bits, v)
		end,
		Float = function(v) put("f", 32, f32(v)) end,
		Bool = function(v) assert(type(v) == "boolean"); put("b", 1, v) end,
	}
	s.r = { UInt = function(bits) return get("u", bits) end, Float = function() return get("f", 32) end, Bool = function() return get("b", 1) end }
	return s
end
local function same(a, b, msg)
	for k, v in pairs(a) do check.eq(b[k], v, msg .. "." .. k) end
	for k in pairs(b) do check.eq(a[k] ~= nil, true, msg .. ": extra field " .. k) end
end
local OP = N.OP

local ALL = {
	{ op = OP.start, handle = 1, t = 123.25, id = 0 },
	{ op = OP.start_pos, handle = 2, t = 123.25, id = 71, x = 1, y = -2, z = 918.5 },
	{ op = OP.bind, handle = 65535, t = 123.5, id = 255 },
	{ op = OP.bind_other, handle = 4, t = 123.5, id = 39, ent = 65535 },
	{ op = OP.limit, handle = 5, t = 123.5, id = 39 },
	{ op = OP.motion, handle = 6, t = 123.5, id = 14 },
	{ op = OP.death, handle = 7, t = 123.5, id = 0 },
	{ op = OP.set_pos, handle = 2, t = 123.75, x = -0.5, y = 0, z = 1250.25 },
	{ op = OP.set_rot, handle = 2, t = 123.75, x = -1.5, y = 3.125, z = 0 },
	{ op = OP.set_scale, handle = 2, t = 123.75, x = 1, y = 2, z = 0.25 },
	{ op = OP.loop_end, handle = 1, t = 124 },
	{ op = OP.loop_end_kill, handle = 1, t = 124 },
	{ op = OP.kill, handle = 1, t = 124 },
	{ op = OP.fade, handle = 1, t = 124, n = 12.5, free = true },
	{ op = OP.unbind, handle = 1, t = 124 },
	{ op = OP.se, handle = 0, t = 124.5, id = 4294967295, x = 10, y = -20.5, z = 30 },
	{ op = OP.voice, handle = 0, t = 124.5, cue = 65535, prio = 255 },
	{ op = OP.hit, handle = 0, t = 124.5, id = 5, ent = 7, x = -12.5, y = 3, z = 40, yaw = 255, off = true },
	{ op = OP.light, handle = 3, t = 125, r = 80, g = 0, b = 255, n = 60, out = false },
	{ op = OP.face, handle = 0, t = 125.25, id = 65535, on = true },
	{ op = OP.set_color, handle = 2, t = 123.75, x = 1, y = 0.5, z = 0, w = 0.25 },
	{ op = OP.hit_bg, handle = 0, t = 125.5, id = 3, x = 300, y = -20.5, z = 40, rx = 64, ry = 255, floor = true },
}

check.run("every op makes the round trip with its exact values", function()
	check.eq(#ALL, #N.NAME + 1) check.eq(#ALL <= 32, true, "5 bits")
	for i, r in ipairs(ALL) do check.eq(r.op, i - 1, "op number of row " .. i) end
	local s = stream()
	local nxt, bits = N.write(s.w, 1234, ALL)
	check.eq(nxt, nil, "all in one message")
	check.eq(bits, s.bits, "the size it answers is what it wrote")
	local ent, recs = N.read(s.r)
	check.eq(ent, 1234)
	check.eq(#recs, #ALL)
	check.eq(s.at, #s.q, "nothing left unread")
	for i, r in ipairs(ALL) do same(r, recs[i], N.NAME[r.op]) end
end)

check.run("a hit of his: the row's effect number, the struck one, the place from his feet, the turn in 256 steps", function()
	local function r(e) return N.record({ "hit", e, 77, 1, 2, 3, -90 }, 5, FX0, function(h) return h == 77 and 9 or 0 end) end
	same({ op = OP.hit, handle = 0, t = 5, id = 4, ent = 9, x = 1, y = 2, z = 3, yaw = 192, off = false }, r(4), "hit")
	check.eq(N.record({ "hit", 2, 77, 1, 2, 3, 0, true }, 5, FX0, function() return 9 end).off, true, "he takes no hurt")
	check.eq(r(0), nil, "EffectOnHit 0: nothing"); check.eq(r(nil), nil)
	check.eq(N.record({ "hit", 4, 77, 1, 2, 3 }, 5, FX0, function() return 9 end).yaw, 0, "no side: not turned")
end)

check.run("fade without free", function()
	local s = stream()
	N.write(s.w, 1, { { op = OP.fade, handle = 1, t = 0, n = 0, free = false } })
	local _, recs = N.read(s.r)
	check.eq(recs[1].free, false)
end)

local function many(n, make)
	local out = {}
	for i = 1, n do out[i] = make(i) end
	return out
end
local function sendAll(recs)
	local msgs, from = {}, 1
	while from do
		local s = stream()
		from = N.write(s.w, 7, recs, from)
		msgs[#msgs + 1] = s
	end
	return msgs
end
check.run("300 events in a tick -> two messages, 0 dropped", function()
	local recs = many(300, function(i) return { op = OP.kill, handle = i, t = 1 } end)
	local msgs = sendAll(recs)
	check.eq(#msgs, 2)
	local n = 0
	for _, s in ipairs(msgs) do
		local ent, got = N.read(s.r)
		check.eq(ent, 7)
		for _, r in ipairs(got) do n = n + 1; check.eq(r.handle, n, "in order") end
	end
	check.eq(n, 300)
	check.eq(#sendAll(many(255, function(i) return recs[i] end)), 1, "255 = one message, no empty second one")
	check.eq(#sendAll(many(256, function(i) return recs[i] end)), 2)
end)

check.run("255 records of the largest op fit GMod's 64 KB message", function()
	local big, bigop = 0, nil
	for _, r in ipairs(ALL) do
		local s = stream()
		local _, bits = N.write(s.w, 1, { r })
		if bits > big then big, bigop = bits, r end
	end
	check.eq(big, 24 + 182, N.NAME[bigop.op])
	local s = stream()
	local _, bits = N.write(s.w, 1, many(255, function() return bigop end))
	check.eq(bits, 24 + 255 * 182)
	check.eq(math.ceil(bits / 8), 5805)
	check.eq(math.ceil(bits / 8) < 65533, true)
end)

local function rec(e, t) return N.record(e, t or 1, FX0, function(h) return h == 99 and 12 or 0 end) end
check.run("the 65,537th effect's handle is 1 again (Review Focus 3)", function()
	local o = { events = {}, pos = { x = 0, y = 0, z = 0 }, def = { fx = { el = { [3] = { total = 1 } } } } }
	local function nth(n)
		o.fx_n, o.events = n - 1, {}
		require("kh2sora.core.bossfx").start(o, 3, "bind")
		return rec(BossObj.drain(o)[1]).handle
	end
	check.eq(nth(1), 1); check.eq(nth(2), 2); check.eq(nth(65535), 65535); check.eq(nth(65536), 0); check.eq(nth(65537), 1)
end)

check.run("every event of the script's calls becomes its op (core/bdxcall obj / world / battle)", function()
	local h = FX0 + 16 * 9
	local function is(e, want)
		want.handle, want.t = want.handle or 9, 50.5
		same(want, rec(e, 50.5) or {}, e[1])
	end
	is({ "fx", 5, 0, 0, handle = h }, { op = OP.start, id = 5 })
	is({ "fx_pos", 71, 1, -2, 918.5, 0, 0, handle = h }, { op = OP.start_pos, id = 71, x = 1, y = -2, z = 918.5 })
	is({ "fx_bind", 14, 0, 0, handle = h }, { op = OP.bind, id = 14 })
	is({ "fx_bind_other", 40, 99, 0, 0, handle = h }, { op = OP.bind_other, id = 40, ent = 12 })
	is({ "fx_limit", 39, 0, on = 1, handle = h }, { op = OP.limit, id = 39 })
	is({ "fx_motion", handle = h, id = 71 }, { op = OP.motion, id = 71 }) -- Task 2: handle and id by name
	is({ "fx_death", handle = h, id = 0 }, { op = OP.death, id = 0 })
	is({ "fx_set_pos", h, 1, 2, 3 }, { op = OP.set_pos, x = 1, y = 2, z = 3 })
	is({ "fx_set_rot", h, 1, 2, 0 }, { op = OP.set_rot, x = 1, y = 2, z = 0 })
	is({ "fx_set_scale", h, 1, 2, 3 }, { op = OP.set_scale, x = 1, y = 2, z = 3 })
	is({ "fx_set_color", h, 1, 0.5, 0, 0.25 }, { op = OP.set_color, x = 1, y = 0.5, z = 0, w = 0.25 })
	is({ "fx_loop_end", h }, { op = OP.loop_end })
	is({ "fx_loop_end_kill", h }, { op = OP.loop_end_kill })
	is({ "fx_kill", h }, { op = OP.kill })
	is({ "fx_fade", h, 30, 1 }, { op = OP.fade, n = 30, free = true })
	is({ "fx_fade", h, 30, 0 }, { op = OP.fade, n = 30, free = false })
	is({ "fx_unbind", h }, { op = OP.unbind })
	is({ "se", 700, 1, 2, 3 }, { op = OP.se, handle = 0, id = 700, x = 1, y = 2, z = 3 })
	is({ "voice", 9, 5 }, { op = OP.voice, handle = 0, cue = 9, prio = 5 })
	is({ "light", 80, 81, 82, 60, n = 2 }, { op = OP.light, handle = 2, r = 80, g = 81, b = 82, n = 60, out = false }) -- (Data Axel plan Task 7)
	is({ "light", 300, -1, 82, 60, n = 65537 }, { op = OP.light, handle = 1, r = 44, g = 255, b = 82, n = 60, out = false }) -- KH2 keeps a byte each
	is({ "light", "fade", 30, n = 2 }, { op = OP.light, handle = 2, r = 128, g = 128, b = 128, n = 30, out = true })
	is({ "face", 33, true }, { op = OP.face, handle = 0, id = 33, on = true })
	is({ "face", 33, false }, { op = OP.face, handle = 0, id = 33, on = false })
end)

check.run("other events are not records; an effect the message cannot name is told apart from them", function()
	for _, k in ipairs({ "screen", "part", "camera", "camera_cancel", "camera_watch", "camera_reset", "hp", "cmd_top" }) do
		local r, bad = rec({ k, 1, 2 })
		check.eq(r, nil); check.eq(bad, nil, k)
	end
	local r, bad = rec({ "fx_bind", 0xFFFFFFFF, 0, 0, handle = FX0 + 16 }) -- id -1: no element of his table
	check.eq(r, nil); check.eq(bad, true)
	r, bad = rec({ "fx_unbind", 0 }) -- the null effect: must not reach another effect's handle
	check.eq(r, nil); check.eq(bad, true)
end)

-- the receiver (entities/kh2sora_boss.lua) on a client
check.run("the receiver hands the records over; without BossFxEvents or the entity it does nothing, no error", function()
	local keep = {}
	for _, k in ipairs({ "SERVER", "CLIENT", "AddCSLuaFile", "Vector", "ENT", "net", "include", "KH2Sora", "Entity", "IsValid" }) do keep[k] = _G[k] end
	local recv, s = {}, nil
	_G.SERVER, _G.CLIENT, _G.ENT, _G.KH2Sora = false, true, {}, nil
	local shipped = {}
	_G.AddCSLuaFile = function(p) shipped[p or "self"] = true end
	_G.Vector = function() return {} end
	_G.include = function(p) return assert(loadfile("addon/kh2sora/lua/" .. p))() end
	_G.net = { Receive = function(n, fn) recv[n] = fn end, ReadUInt = function(b) return s.r.UInt(b) end,
		ReadFloat = function() return s.r.Float() end, ReadBool = function() return s.r.Bool() end }
	local boss = { valid = true, GetClass = function() return "kh2sora_boss" end }
	local prop = { valid = true, GetClass = function() return "prop_physics" end } -- the index given to something else
	_G.Entity = function(i) return i == 1234 and boss or i == 88 and prop or { valid = false } end
	_G.IsValid = function(e) return e ~= nil and e.valid == true end
	local got = {}
	local function msg(idx) s = stream(); N.write(s.w, idx, ALL); recv.kh2sora_boss_fx(1, nil) end
	local ok, err = pcall(function()
		assert(loadfile("addon/kh2sora/lua/entities/kh2sora_boss.lua"))()
		check.eq(shipped["kh2sora/core/bossfxnet.lua"], true, "the clients get the core")
		msg(1234) -- no KH2Sora at all
		_G.KH2Sora = {}
		msg(1234) -- cl_bossfx.lua not there
		KH2Sora.BossFxEvents = function(ent, recs, late) got[#got + 1] = { ent, recs, late } end
		msg(77) -- not on this client (yet)
		msg(88) -- not a boss
		check.eq(#got, 0)
		msg(1234)
		check.eq(#got, 1); check.eq(got[1][1], boss); check.eq(#got[1][2], #ALL); check.eq(got[1][3], nil)
		s = stream(); N.write(s.w, 1234, ALL); recv.kh2sora_boss_fxnow(1, nil)
		check.eq(#got, 2); check.eq(#got[2][2], #ALL); check.eq(got[2][3], true, "told later")
		for i, r in ipairs(ALL) do same(r, got[1][2][i], N.NAME[r.op]) end
	end)
	for _, k in ipairs({ "SERVER", "CLIENT", "AddCSLuaFile", "Vector", "ENT", "net", "include", "KH2Sora", "Entity", "IsValid" }) do _G[k] = keep[k] end
	assert(ok, err)
end)

check.run("who has the entity only later: what still runs, as it was started and put; what is over, ends or stood somewhere is not told", function()
	local FX0 = 1000
	local loop, once = { loop = true, total = 60, flags = 0x245 }, { total = 480, flags = 0x10001 }
	local stood = { loop = true, total = 380, flags = 0x83 }
	local o, L = { fx = {} }, {}
	local function ev(t, kind, n, row, ...)
		local e = { kind, ... }
		e.handle = FX0 + 16 * n
		if row then o.fx[e.handle] = { row = row, age = 0 }; e.id = n; table.insert(e, 1 + 1, n) else table.insert(e, 1 + 1, e.handle) end
		local r = N.record(e, t, FX0, function() return 7 end)
		N.keep(L, r, e, o)
	end
	local function told(now)
		local s = {}
		for _, r in ipairs(N.running(L, now) or {}) do s[#s + 1] = ("%s%d@%.2f"):format(N.NAME[r.op], r.handle, r.t) end
		return table.concat(s, " ")
	end
	local function age(g) for _, x in pairs(o.fx) do x.age = x.age + g end end
	check.eq(N.running(L, 1), nil)
	ev(10, "fx_bind", 1, loop) ev(10, "fx", 2, loop) ev(10, "fx_bind", 3, once) ev(10, "fx_bind", 4, stood) ev(10, "fx", 5, stood) ev(10, "fx_bind", 6, loop) ev(10, "fx_bind", 7, loop)
	ev(10, "fx_set_pos", 2, nil, 1, 2, 3) age(60) ev(11, "fx_set_pos", 2, nil, 4, 5, 6) ev(11, "fx_unbind", 1)
	ev(11, "fx_loop_end", 6) o.fx[FX0 + 16 * 7] = nil
	check.eq(told(11), "bind1@10.00 unbind1@11.00 start2@10.00 set_pos2@11.00 bind3@10.00 start5@10.00")
	local r = N.running(L, 11)[4]
	check.eq(r.x, 4) check.eq(r.y, 5) check.eq(r.z, 6, "the newest place only")
	age(361) check.eq(told(17.02), "bind1@10.00 unbind1@11.00 start2@10.00 set_pos2@11.00 start5@10.00", "less than a second of it is left")
	check.eq(told(20.02), "bind1@13.00 unbind1@14.00 start2@13.00 set_pos2@14.00 start5@13.00", "it stood still for 3 s: as old as it is")
	ev(18, "fx_bind", 8, loop) check.eq(L[7], nil, "nothing is kept of what is over")
	-- the client: only what it does not have, waiting or drawn
	local Play = require("kh2sora.core.bossfxplay")
	local q = Play.new()
	Play.step(q, { op = OP.bind, handle = 1, t = 10, id = 1 }, { loop })
	Play.push(q, { op = OP.start, handle = 2, t = 10, id = 2 })
	local new = N.unknown(q, N.running(L, 20))
	check.eq(#new, 2) check.eq(new[1].handle, 5) check.eq(new[2].handle, 8) check.eq(new[1].late and new[2].late, true)
	check.eq(Play.step(q, new[2], { [8] = loop }).late, true)
end)

check.run("a light's number is no effect's handle: the effects of that number go on, the sounds' queue too", function()
	local Play = require("kh2sora.core.bossfxplay")
	local q, el = Play.new(), { [5] = { loop = true, total = 30, tail = 24 } }
	Play.step(q, { op = OP.start, handle = 3, t = 1, id = 5 }, el)
	local inst = q.by[3]
	check.eq(inst ~= nil, true)
	for _, r in ipairs({ { op = OP.light, handle = 3, t = 2, r = 1, g = 1, b = 1, n = 0, out = true }, { op = OP.face, handle = 3, t = 2, id = 5, on = false } }) do
		check.eq(Play.step(q, r, el), nil)
	end
	check.eq(q.by[3], inst); check.eq(inst.ended, nil)
end)
