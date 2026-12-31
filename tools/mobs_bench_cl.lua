-- What many Heartless and Nobodies cost a client's pictures, offline: the real cl_boss.lua, cl_mob.lua and cl_bossfx.lua on stubs that cost next to nothing. So it is
-- the time of our Lua alone. Not in it: the engine's work (bones, skins, drawing, the meshes), cl_fx.lua's own share (its materials, one mesh for many: here each batch is
-- built by itself, which is dearer than there), sounds, HUD, the world. Those only the game can tell (tests/live/mobs_cost_new.live). One at a time; the median of several runs.
--   luajit tools/mobs_bench_cl.lua <kind[+kind..]> <enemies> <players> <pictures> [time|work|same|prof] [out]      (cwd = repo root)
--   KH2SORA_MOB_GEN = folders of gen tables, ";" between them; KH2SORA_MOB_PACKS = the addon folder with data_static (nothing: no effects drawn, fx= says it);
--   KH2SORA_PYTHON = a python that unpacks LZMA (the game's util.Decompress)
--   modes as tools/mobs_bench.lua: "BENCHCL .. ms=", "WORKCL .. ops=", same = every call that reaches a model or the effects' drawing, picture by picture (never in git)
-- 60 pictures a second; each enemy walks, changes its motion about once a second to one of its own at random, and starts the effects that motion names.
package.path = "addon/kh2sora/lua/?.lua;addon/kh2sora/lua/?/init.lua;tests/?.lua;" .. package.path
local kinds, N, P, PICS, mode, out = arg[1], tonumber(arg[2]), tonumber(arg[3]), tonumber(arg[4]), arg[5] or "time", arg[6]
local gens, packDir, python = os.getenv("KH2SORA_MOB_GEN"), os.getenv("KH2SORA_MOB_PACKS"), os.getenv("KH2SORA_PYTHON")
if not (kinds and N and P and PICS and gens) then io.stderr:write("mobs_bench_cl: <kind[+kind]> <enemies> <players> <pictures> [time|work|same|prof] [out], KH2SORA_MOB_GEN\n"); os.exit(2) end
jit.opt.start("maxtrace=4000", "maxmcode=8192") -- (core/fastcode.lua, as the game has it)
local now, frame, hooks, log = 100, 1, {}, nil
if mode == "same" or mode == "work" then -- (entities in one order, whatever address their table has)
	local real = pairs
	_G.pairs = function(t)
		local k = real(t)(t)
		if type(k) ~= "table" then return real(t) end
		local l, i = {}, 0
		for key in real(t) do l[#l + 1] = key end
		table.sort(l, function(a, b) return (a.idx or 0) < (b.idx or 0) end)
		return function() repeat i = i + 1 until l[i] == nil or t[l[i]] ~= nil return l[i], l[i] and t[l[i]] end
	end
end
local function none() end
local cv = { kh2sora_enemy_effects = 24, kh2sora_debug_boss = 0, kh2sora_debug_fx = 0, kh2sora_feature_bosses = 1, kh2sora_feature_enemies = 1, kh2sora_feature_fx = 1, cl_updaterate = 66,
	kh2sora_standin_model = "" }
local known = {}
local function var(n)
	local v = cv[n]
	if v == nil then return nil end
	known[n] = known[n] or { GetBool = function() return v ~= 0 and v ~= "" end, GetFloat = function() return v end, GetInt = function() return v end, GetString = function() return tostring(v) end }
	return known[n]
end
_G.CLIENT, _G.SERVER = true, false
_G.GetConVar = var
_G.CreateClientConVar = function(n, d) if cv[n] == nil then cv[n] = tonumber(d) or d end return var(n) end
_G.CurTime, _G.RealTime, _G.UnPredictedCurTime, _G.SysTime = function() return now end, function() return now end, function() return now end, os.clock
_G.FrameNumber = function() return frame end
_G.engine = { TickInterval = function() return 0.015 end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.EF_BONEMERGE, _G.RENDERGROUP_OPAQUE, _G.MASK_WATER = 1, 7, 0
local V = {}
V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
local EYE, FWD, RIGHT, UP = Vector(-600, 0, 120), Vector(1, 0, 0), Vector(0, -1, 0), Vector(0, 0, 1)
_G.Angle = function(p, y, r) return { p = p, y = y, r = r, Forward = function() return FWD end, Right = function() return RIGHT end, Up = function() return UP end } end
local LOOK = Angle(0, 0, 0)
_G.EyePos, _G.EyeVector, _G.EyeAngles = function() return EYE end, function() return FWD end, function() return LOOK end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.game = { SinglePlayer = function() return P == 1 end }
_G.net = { Start = none, WriteUInt = none, SendToServer = none, Receive = none }
_G.language = { Add = none }
_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
_G.render = { GetRenderTarget = none, SetBlend = none, OverrideDepthEnable = none, OverrideColorWriteEnable = none }
_G.GetGlobal2String = function(_, d) return d end
local HIT = { Hit = false }
_G.util = { TraceHull = function() return HIT end, TraceLine = function() return HIT end }
local function readFile(p) local f = io.open(p, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
_G.file = { Exists = function(p) if p:match("^models/") then return true end local f = packDir and io.open(packDir .. "/" .. p, "rb"); if f then f:close(); return true end return false end }
local TMP = (os.getenv("TEMP") or "."):gsub("\\", "/") .. "/mobs_bench_cl_" .. tostring({}):match("%x+$")
util.Decompress = function(s)
	local f = assert(io.open(TMP, "wb")); f:write(s); f:close()
	assert(os.execute(('""%s" -I -c "import lzma,sys;d=open(sys.argv[1],\'rb\').read();d=lzma.decompress(d[:5]+bytes([255]*8)+d[13:],format=lzma.FORMAT_ALONE);open(sys.argv[2],\'wb\').write(d)" "%s" "%s.o""'):format(python, TMP, TMP)) == 0, "python")
	local d = readFile(TMP .. ".o")
	os.remove(TMP); os.remove(TMP .. ".o")
	return d
end

local function text(v)
	if type(v) == "number" then return ("%.14g"):format(v) end
	if type(v) ~= "table" then return tostring(v) end
	if v.idx then return "#" .. v.idx end
	if v.y then return (v.p and "a" or "v") .. text(v.x or v.p) .. "," .. text(v.y) .. "," .. text(v.z or v.r) end
	return "{}"
end
local M = {}
M.__index = M
local function heard(n, ret) -- a call that reaches the engine
	M[n] = mode ~= "same" and (ret or none) or function(s, ...)
		if log then
			local l = { s.idx, n }
			for i = 1, select("#", ...) do l[#l + 1] = text((select(i, ...))) end
			log:write(table.concat(l, " "), "\n")
		end
		if ret then return ret(s, ...) end
	end
end
for _, n in ipairs({ "SetPlaybackRate", "SetCycle", "SetBodygroup", "ManipulateBoneScale", "DrawModel", "SetupBones", "SetNoDraw", "SetParent", "AddEffects", "DrawShadow", "SetRenderBounds",
	"SetRenderOrigin", "SetRenderAngles", "InvalidateBoneCache", "ResetSequence" }) do heard(n) end
heard("SetSequence", function(s, i) s.seq = i end)
heard("SetPos", function(s, v) local p = s.pos; p.x, p.y, p.z = v.x, v.y, v.z end)
heard("SetAngles", function(s, a) s.ang.y = a.y end)
function M:GetModel() return self.path end
local seqs, nSeq = {}, 0
function M:LookupSequence(n) if not seqs[n] then nSeq = nSeq + 1; seqs[n] = nSeq end return seqs[n] end
function M:GetSequence() return self.seq end
function M:SequenceDuration() return 1 end
function M:LookupBone(n) return tonumber(n:match("^b(%d+)$")) end
function M:GetPos() return self.pos end
function M:GetAngles() return self.ang end
function M:EntIndex() return self.idx end
function M:IsDormant() return false end
function M:IsPlayer() return false end
function M:Remove() self.removed = true end
local BM = {}
BM.__index = BM
function BM:GetTranslation() return self.at end
function BM:GetField(r) return r == 1 and self.at.x or r == 2 and self.at.y or self.at.z end
function M:GetBoneMatrix(i)
	local m = self.mats[i]
	if not m then m = setmetatable({ at = Vector() }, BM); self.mats[i] = m end
	m.at.x, m.at.y, m.at.z = self.pos.x + i % 7, self.pos.y + i % 5, self.pos.z + i % 60
	return m
end
local nIdx = 200
local function model(path)
	nIdx = nIdx + 1
	return setmetatable({ path = path, idx = nIdx, pos = Vector(), ang = Angle(0, 0, 0), mats = {}, seq = 0 }, M)
end
_G.ClientsideModel = model
local GEN = {}
local function gen(rel)
	if GEN[rel] == nil then
		GEN[rel] = false
		for dir in gens:gmatch("[^;]+") do
			local f = not GEN[rel] and loadfile(dir .. "/" .. rel)
			if f then GEN[rel] = setfenv(f, {})() end
		end
	end
	return GEN[rel] or nil
end
local FXP = require("kh2sora.core.fxplay")
local vbuf, batches = {}, 0
local WORLD = { x = { x = 1, y = 0, z = 0 }, y = { x = 0, y = 1, z = 0 }, z = { x = 0, y = 0, z = 1 } }
_G.KH2Sora = {
	Log = none, IsSora = function() return false end,
	GenLoad = { read = function(_, rel) return gen(rel:match("[^/]+$")) end },
	FX = { budget = function(x) return x end, boss_budget = function() return 1000 end, spent = none, flow_ahead = none, small = function() return 0 end,
		pack_file = function(p)
			local s = readFile(packDir .. "/" .. p)
			return s and { size = #s, read = function(a, n) return s:sub(a + 1, a + n) end, close = none } or nil
		end,
		place = function(e) return e:GetPos() end, bone_basis = function() return WORLD end, bone_at = none, draw_quads = none,
		draw = function(l)
			if log then log:write("FX") end
			for _, f in ipairs(l) do
				if log then log:write(" ", f.elem, ":", f.frame, ":", text(f.alpha), ":", text(f.pos)) end
				local fr = f.inst.e.frames[f.frame + 1]
				for _, b in ipairs(fr and fr.batches or {}) do batches = batches + 1; FXP.draw_batch(vbuf, b, f, RIGHT, UP, true) end
			end
			if log then log:write("\n") end
		end },
}
local players = {}
for i = 1, P do
	local p = model("player")
	p.idx, p.IsPlayer, p.Alive = i, function() return true end, function() return true end
	p.GetNW2Entity, p.GetNW2Int, p.GetNW2Float, p.GetNW2String = none, function(_, _, d) return d or 0 end, function(_, _, d) return d or 0 end, function(_, _, d) return d or "" end
	p.GetNW2Bool = function() return false end
	players[i] = p
end
_G.player = { GetAll = function() return players end }
_G.LocalPlayer = function() return players[1] end
_G.Entity = function(i) return players[i] end
_G.NetEnd = { server = none }
for _, f in ipairs({ "sh_mapask", "cl_boss", "cl_mob", "cl_bossfx" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end

local names, slots = {}, {}
for k in kinds:gmatch("[^+]+") do
	local g = assert(gen("boss_" .. k .. ".lua"), "no gen of " .. k)
	names[#names + 1], slots[k] = k, {}
	for s in pairs(g.motions) do table.insert(slots[k], s) end
	table.sort(slots[k])
end
math.randomseed(7)
local BC, Net = require("kh2sora.core.bossclock"), require("kh2sora.core.bossfxnet")
local list, handle = {}, 0
for i = 1, N do
	local k = names[(i - 1) % #names + 1]
	local e = model("models/kh2sora/boss/" .. k .. ".mdl")
	local v = { BossName = k, MSlot = slots[k][1], MSet = 1, MStart = now, MF0 = 0, MSpeed = 1, MBlend = 0, MHide = 0, BossHp = 50, BossHpMax = 50, Fade = 0, FadeT = 0, Slow = 0, Finish = 0,
		FloorT0 = 0, PStep = 0, PN = 0, PT = 0, RingX = 0, RingY = 0, RingZ = 0, RingR = 0 }
	for s = 0, BC.KEEP - 1 do v["PP" .. s], v["PA" .. s] = Vector(), 0 end
	e.v, e.kind, e.kh2sora_boss, e.kh2sora_mob, e.sender, e.turn = v, k, true, true, BC.sender(), i * 7 % 60
	for n in pairs(v) do e["Get" .. n] = function() return v[n] end end
	e.GetNW2Bool = function() return false end
	KH2Sora.BossAdd(e)
	list[i] = e
end
local t = 0
local function world() -- what the server would send; not counted
	t, now, frame = t + 1, now + 1 / 60, frame + 1
	for i, e in ipairs(list) do
		local v, n, s = e.v, BC.put(e.sender, now)
		v.PN, v.PT = n, e.sender.t0
		local a = t / 200 + i * 2.4
		v["PP" .. s], v["PA" .. s] = Vector((150 + 40 * math.sqrt(i)) * math.cos(a), (150 + 40 * math.sqrt(i)) * math.sin(a), 0), BC.pack(a * 57 + 90, false, false)
		if (t + e.turn) % 60 == 0 then
			local l = slots[e.kind]
			v.MSlot, v.MStart, v.MBlend = l[math.random(#l)], now, 8
			local recs, m = {}, gen("boss_" .. e.kind .. ".lua").motions[v.MSlot]
			for _, r in ipairs(m.ft or {}) do
				if r[1] == 1 then handle = handle % 60000 + 1; recs[#recs + 1] = { op = Net.OP.motion, handle = handle, id = r[3][1], t = now + r[2] / 60 } end
			end
			if recs[1] then KH2Sora.BossFxEvents(e, recs) end
		end
	end
end
local parts = { { "places", hooks["PreRender/kh2sora_boss_place"], hooks["PostRender/kh2sora_boss_place"] }, { "fx", hooks["Think/kh2sora_bossfx"], hooks["PostDrawTranslucentRenderables/kh2sora_bossfx"] },
	{ "mob", hooks["Think/kh2sora_mob"] } }
local pre, post, fxThink, fxDraw, mobThink, draw = parts[1][2], parts[1][3], parts[2][2], parts[2][3], parts[3][2], KH2Sora.BossDraw
local function picture()
	mobThink(); fxThink()
	pre()
	for i = 1, N do draw(list[i]) end
	fxDraw(false, false, false)
	post()
end
local loading = packDir and 600 or 60
for _ = 1, loading do world(); picture() end -- (the elements are unpacked meanwhile)
batches = 0
if mode == "same" then
	log = assert(io.open(out, "wb"))
	for _ = 1, PICS do world(); log:write("T ", t, "\n"); picture() end
	log:close()
	return print(("SAMECL %s n=%d p=%d pictures=%d fx=%d"):format(kinds, N, P, PICS, batches))
end
if mode == "work" then
	jit.off(); jit.flush()
	local n = 0
	for _ = 1, PICS do
		world()
		debug.sethook(function() n = n + 1 end, "", 100)
		picture()
		debug.sethook()
	end
	return print(("WORKCL %s n=%d p=%d ops=%.0f fx=%.1f"):format(kinds, N, P, n * 100 / PICS, batches / PICS))
end
for _ = 1, 1200 do world(); picture() end
batches = 0
local clock = os.clock
do local ffi = require("ffi")
	pcall(ffi.cdef, "int QueryPerformanceCounter(int64_t *); int QueryPerformanceFrequency(int64_t *);")
	local c, f = ffi.new("int64_t[1]"), ffi.new("int64_t[1]")
	if pcall(function() ffi.C.QueryPerformanceFrequency(f) end) then
		local per = tonumber(f[0])
		clock = function() ffi.C.QueryPerformanceCounter(c); return tonumber(c[0]) / per end
	end
end
local seen, samples, prof = {}, 0, mode == "prof" and require("jit.profile") or nil
if prof then prof.start("fi1", function(th, n)
	if out == "whole" then
		local was = {}
		for w in prof.dumpstack(th, "FZ;", 60):gmatch("[^;]+") do if not was[w] then was[w] = true; seen[w] = (seen[w] or 0) + n end end
	else
		local s = prof.dumpstack(th, "F", 1)
		seen[s] = (seen[s] or 0) + n
	end
	samples = samples + n
end) end
collectgarbage(); collectgarbage()
local ms, sum, kb, kbn = {}, 0, 0, 0
for i = 1, PICS do
	world()
	local g, a = collectgarbage("count"), clock()
	picture()
	local d, up = (clock() - a) * 1000, collectgarbage("count") - g
	ms[i], sum = d, sum + d
	if up >= 0 then kb, kbn = kb + up, kbn + 1 end
end
if prof then
	prof.stop()
	local l = {}
	for k, n in pairs(seen) do l[#l + 1] = { k, n } end
	table.sort(l, function(a, b) return a[2] > b[2] end)
	for i = 1, math.min(40, #l) do print(("%5.1f %%  %s"):format(l[i][2] / samples * 100, l[i][1])) end
end
table.sort(ms)
print(("BENCHCL %s n=%d p=%d jit=%s ms=%.3f p50=%.3f p99=%.3f kb=%.1f fx=%.1f"):format(kinds, N, P, jit.status() and "on" or "off", sum / PICS, ms[math.ceil(PICS / 2)], ms[math.ceil(PICS * 0.99)],
	kb / math.max(1, kbn), batches / PICS))
