-- cl_bossfx.lua (plan 5 Task 5) under small GMod stubs, with the real cl_boss.lua and cores: which of the server's effect
-- records are drawn, where, and what one missing file or switch does. Made-up elements, packs and gen tables.
local check = require("lib.check")
local N = require("kh2sora.core.bossfxnet")
local FxPack = require("kh2sora.core.fxpack")
local K = require("kh2sora.core.units").KHCM_PER_UNIT
local FxBind = require("kh2sora.core.fxbind")
local OP = N.OP

local now, ms = 100, 0
local LERP = 0.015 -- the host draws him one tick behind, as tests/test_cl_boss.lua
_G.game = { SinglePlayer = function() return true end }
local Ring = require("lib.bossring")
local cv = {}
local function convar(n)
	return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(cv[n]) or 0 end,
		GetInt = function() return tonumber(cv[n]) or 0 end, GetString = function() return tostring(cv[n] or "") end }
end
local hooks, logs, drawn, present, ents_ = {}, {}, {}, {}, {}
local inOrder -- the elements' ids in the order they are drawn
_G.CLIENT, _G.CreateClientConVar = true, function() return convar("none") end
_G.GetConVar = function(n) if n == "sv_maxupdaterate" then return nil end return convar(n) end
local frameNo = 0
_G.FrameNumber = function() return frameNo end
_G.CurTime, _G.RealTime, _G.SysTime = function() return now end, function() return now end, function() return ms / 1000 end
_G.engine = { TickInterval = function() return 0.015 end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.EF_BONEMERGE, _G.RENDERGROUP_OPAQUE = 1, 7
_G.Vector = function(x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.file = { Exists = function(p) return present[p] == true end }
_G.util = { Decompress = function(s) return s end }
local asks = {} -- the entities whose running effects were asked for
_G.net = require("lib.netend_stub")({ Start = function(n) assert(n == "kh2sora_boss_fxask") end, WriteUInt = function(v) asks[#asks + 1] = v end, SendToServer = function() end })
local searched = 0
_G.ents = { FindByClass = function()
	searched = searched + 1
	local t = {}
	for _, e in pairs(ents_) do if e.boss and not e.removed then t[#t + 1] = e end end
	return t
end }
_G.Entity = function(i) return ents_[i] end
_G.UnPredictedCurTime = function() return now end
local target -- the render target of the pass: { name, w, h } | nil
_G.ScrW, _G.ScrH = function() return target and target[2] or 1280 end, function() return target and target[3] or 720 end
_G.render = { GetRenderTarget = function()
	return target and { GetName = function() return target[1] end, Width = function() return target[2] end, Height = function() return target[3] end } or nil
end }
local eye -- the view: place, yaw
_G.EyePos = function() return Vector(eye[1], eye[2], eye[3]) end
_G.EyeAngles = function()
	local c, s = math.cos(math.rad(eye[4])), math.sin(math.rad(eye[4]))
	return { Forward = function() return Vector(c, s, 0) end, Right = function() return Vector(s, -c, 0) end, Up = function() return Vector(0, 0, 1) end }
end
local me -- the local player
_G.LocalPlayer = function() return me end
_G.player = { GetAll = function()
	local t = {}
	for i = 1, 40 do
		local e = ents_[i]
		if e and e.fighter and not e.removed then t[#t + 1] = e end
	end
	return t
end }

local function matrix(x, y, z, bone)
	return { GetField = function(_, r, c) assert(c == 4) return r == 1 and x or r == 2 and y or z end, GetTranslation = function() return Vector(x, y, z) end, bone = bone }
end
local function model(path, bones)
	local m = { path = path, bones = bones, pos = Vector(0, 0, 0), yaw = 0 }
	for _, n in ipairs({ "SetSequence", "ResetSequence", "SetPlaybackRate", "SetCycle", "SetBodygroup", "ManipulateBoneScale", "DrawModel",
		"SetupBones", "SetNoDraw", "SetParent", "AddEffects", "SetPos", "SetAngles", "DrawShadow", "SetRenderBounds", "SetRenderOrigin",
		"SetRenderAngles", "InvalidateBoneCache" }) do m[n] = function() end end
	function m:GetModel() return self.path end
	function m:LookupSequence() return 1 end
	function m:SequenceDuration() return 1 end
	function m:GetSequence() return 1 end
	function m:LookupBone(n) return self.bones[n] and tonumber(n:sub(2)) or nil end
	function m:GetBoneMatrix(i)
		assert(not self.removed, "a bone of a removed model")
		local b = self.bones[string.format("b%03d", i)]
		return b and matrix(b[1], b[2], b[3], i)
	end
	function m:GetPos() return self.pos end
	function m:GetAngles() return Angle(0, self.yaw, 0) end
	function m:Remove() self.removed = true end
	return m
end
local second = { b107 = { 0, 0, 107 }, b120 = { 9, 9, 9 } }
local made
_G.ClientsideModel = function(p)
	made = model(p, second)
	return made
end
local function boss(i, name)
	local e = model("models/kh2sora/boss/" .. name .. ".mdl", { b096 = { 0, 0, 96 }, b120 = { 0, 0, 120 + i } })
	e.i, e.boss, e.kh2sora_boss, e.nw, e.nw2 = i, true, true, { BossName = name, MSlot = 0, MSet = 1, MStart = 1, MF0 = 0, MSpeed = 1 }, {}
	for _, n in ipairs({ "BossName", "MSlot", "MSet", "MStart", "MF0", "MSpeed", "BossHp", "BossHpMax" }) do
		e["Get" .. n] = function(s) return s.nw[n] end
	end
	function e:EntIndex() return self.i end
	function e:IsDormant() return self.dorm == true end
	function e:IsPlayer() return false end
	e.space = Vector(1000 * i, 0, 0) -- the ring's middle
	for _, k in ipairs({ "x", "y", "z" }) do e["GetRing" .. k:upper()] = function(s) return s.space and s.space[k] or 0 end end
	function e:GetRingR() return self.space and 500 or 0 end
	ents_[i] = e
	KH2Sora.BossAdd(e) -- (his entity's Initialize)
	Ring.give(e)
	-- his KH2 frames around t: at x a / facing ya up to it, x b / yb from it on, in no time
	function e:jump(t, a, ya, b, yb)
		for k = -6, 40 do
			local n = k >= 0
			self:frame(t + k / 60, n and b or a, 0, 0, n and yb or ya, k == 0 and a ~= b, k == 0 and ya ~= yb)
			KH2Sora.BossPlace(self) -- (this client gets every snapshot)
		end
	end
	return e
end

local function row(loop, total, tail, bound, bone, flags, scale)
	return { loop = loop, total = total, tail = tail, bound = bound, bone = bone, flags = flags, off = { 0, 0, 0 },
		scale = scale or { 1, 1, 1 }, delay = bound and 1 or 0 }
end
local EL = {
	[1] = row(true, 40, 20, true, 120, 0x281), [2] = row(true, 40, nil, true, 107, 0x281), [14] = row(true, 120, nil, false, 0, 0),
	[19] = row(true, 10, 10, true, 96, 0x10AA1, { 0, 0, 0 }), [20] = row(true, 18, 10, true, 107, 0x10AA1, { 0, 0, 0 }),
	[0] = row(true, 240, 180, true, 120, 581), -- (DATA B_EX390: his burst; 66, 69, 72, 73, 76 = the capture motions')
	[66] = row(false, 100, nil, true, 0x4000, 0x65), [69] = row(false, 60, nil, true, 0, 0x20001, { 0.618, 0.618, 0.618 }), [72] = row(false, 40, nil, true, 44, 0x865),
	[74] = row(false, 40, nil, true, 15, 0x865), [75] = row(false, 48, nil, true, 67, 0x865), [76] = row(false, 90, nil, true, 0x4000, 7),
	[9] = row(false, 30, nil, true, 0, 1), [70] = row(false, 90, nil, true, 0x4000, 3), [71] = row(false, 120, nil, true, 0x4000, 3), [73] = row(false, 48, nil, true, 67, 0x865),
}
EL[66].fade, EL[72].fade, EL[73].fade, EL[74].fade, EL[75].fade = 0, 0, 8, 4, 4 -- DATA PAX byte +5
EL[69].off = { 0, -18, 198 } -- DATA
local CAP = { [252] = { { 0, 72 }, { 0, 73 } }, [253] = { { 126, 66 }, { 126, 69 } }, [254] = { { 10, 76 } }, [255] = { { 0, 74 }, { 0, 75 } } } -- gen/fxdrive.lua boss.roxas.cap
local elems, IDX, GENS, decoded, slow
local function element(n, frames)
	elems[n] = { frames = {} }
	for i = 1, frames do elems[n].frames[i] = { batches = { { verts = { 0, 0, 0, 0, 0, 0, 0, 255, 255, 255, 255 } } } } end
end
local RAW = {} -- element -> raw bytes in the made-up pack (default: small)
FxPack.index = function(s)
	if s == "pack" then return { entries = setmetatable({}, { __index = function(_, n) return elems[n] and { raw = RAW[n] or 1000 } or nil end }) } end
	return nil, "not a KFX1 pack"
end
FxPack.element = function(_, n, _, _, pause)
	if RAW[n] then -- a large one: frame by frame, 0.5 ms each
		local E = { frames = {}, count = #elems[n].frames, bytes = 0 }
		for i, f in ipairs(elems[n].frames) do
			ms = ms + 0.5
			E.frames[i], E.bytes = f, i * RAW[n] / 2.6 / E.count
			pause(E)
		end
		decoded[#decoded + 1] = n
		return E
	end
	for _ = 1, slow or 0 do
		ms = ms + 0.5
		pause()
	end
	decoded[#decoded + 1] = n
	return elems[n], elems[n] == nil and "none" or nil
end

local spent, budget, bossShare
local boneAsked = {}
local bands = {} -- the ribbons drawn this frame: { tex, blend, verts }
local BASES = { [7] = { x = { x = 0, y = 7, z = 0 }, y = { x = 7, y = 0, z = 0 }, z = { x = 0, y = 0, z = 7 } } } -- bone -> its own axes, known by the bone's number
local function bone_basis(m, kh2)
	BASES[m.bone] = BASES[m.bone] or { x = { x = m.bone, y = 0, z = 0 }, y = { x = 0, y = m.bone, z = 0 }, z = { x = 0, y = 0, z = m.bone } }
	return kh2 == false and BASES[m.bone] or FxBind.turned(BASES[m.bone])
end
-- the way an effect's own forward points, as a GMod yaw (deg)
local function yawOf(d) return math.floor(math.deg(math.atan2(d.basis.z.y, d.basis.z.x)) + 0.5) end
local function load(o)
	o = o or {}
	RAW = {}
	now, ms, slow, logs, hooks, drawn, ents_, decoded, elems, spent = 100, 0, nil, {}, {}, {}, {}, {}, {}, 0
	eye, me, target = { 0, 0, 0, 0 }, nil, nil
	cv = { cl_interp = 0.1, cl_interp_ratio = 2, cl_updaterate = 0, kh2sora_feature_bosses = 1, kh2sora_feature_fx = 1, kh2sora_debug_fx = 1,
		kh2sora_standin_model = "models/player/kleiner.mdl" }
	present = { ["bex390.dat"] = true, ["models/kh2sora/boss/roxas.mdl"] = true, ["models/kh2sora/boss/roxas_2.mdl"] = true,
		["models/player/kleiner.mdl"] = true, ["models/stock.mdl"] = true }
	local names = {}
	for id, r in pairs(EL) do
		names[id] = "bex390." .. id
		element(names[id], (r.loop and 2 * r.total or r.total) + r.delay) -- (a recording holds the delay)
	end
	element("bex390.1~60", 80)
	IDX = { packs = { bex390 = { file = "bex390.dat" } }, boss = { roxas = { pack = "bex390", el = names, cap = CAP, tail = { [1] = "bex390.1~60" } } } }
	GENS = { roxas = { motions = { [0] = { len = 100, loop_top = 0 } }, fx = { el = EL },
		scaleparts = { models = { "boss/roxas", "boss/roxas_2" }, groups = {}, events = {}, soft = {} } } }
	budget = function(x) return math.min(x, 2.2) end
	bossShare = function() return budget(2.2) end
	if o.before then o.before() end
	_G.KH2Sora = {
		Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
		GenLoad = { read = function(_, rel, opt)
			check.eq(opt.mine, true, "this PC's own build only")
			if rel == "kh2sora/gen/fxdrive.lua" then return IDX end
			return GENS[rel:match("boss_([%w_]+)%.lua")]
		end },
		IsSora = function(p) return p.sora == true end, DrawYaw = function(p) return p.drawyaw end,
		FX = { budget = function(x) return budget(x) end, boss_budget = function() return bossShare() end, spent = function(x) spent = spent + x end, flow_ahead = function() end,
			pack_file = function(p)
				return present[p] and { size = 4, read = function() return o.pack or "pack" end, close = function() end } or nil
			end,
			place = function(e) return e:GetPos() end, bone_basis = bone_basis,
			bone_at = function(p, n, kh2)
				boneAsked[#boneAsked + 1] = p.i .. n
				check.eq(kh2, true, "the axes KH2's recordings mean")
				local b = p.bones and p.bones[n]
				if b then return Vector(b[1], b[2], b[3]), kh2 and FxBind.turned(BASES[7]) or BASES[7] end
			end,
			draw_quads = function(row, v) bands[#bands + 1] = { tex = row.tex, blend = row.blend, v = v } end,
			draw = function(l)
				drawn = {}
				for i, f in ipairs(l) do
					drawn[i] = { elem = f.elem, frame = f.frame, pos = f.pos, alpha = f.alpha, color = f.inst.color, owner = f.inst.owner, scale = f.scale, basis = f.inst.basis,
						tail = f.inst.e == elems["bex390.1~60"], over = f.inst.over == true, ord = f.inst.ord }
				end
				inOrder = {}
				for i, d in ipairs(drawn) do inOrder[i] = d.elem:match("%d+$") end
				table.sort(drawn, function(a, b) return a.ord < b.ord end) -- (as they started, for the tests that count on it)
			end },
	}
	assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_bossfx.lua"))()
end
local function frame(t, undrawn) -- t = the drawn time
	now, frameNo, bands = t + LERP + 1e-9, frameNo + 1, {}
	hooks["Think/kh2sora_bossfx"]()
	for _, e in pairs(ents_) do
		if e.boss and not undrawn and not e.removed and not e.dorm then KH2Sora.BossDraw(e) end
	end
	drawn = {}
	hooks["PostDrawTranslucentRenderables/kh2sora_bossfx"](false, false, false)
end
local function rec(op, handle, t, f)
	local r = { op = OP[op], handle = handle, t = t }
	for k, v in pairs(f or {}) do r[k] = v end
	return r
end
local function count(s)
	local n = 0
	for _, l in ipairs(logs) do if l:find(s, 1, true) then n = n + 1 end end
	return n
end
local function names()
	local t = {}
	for _, d in ipairs(drawn) do t[#t + 1] = d.elem end
	table.sort(t)
	return table.concat(t, " ")
end

check.run("a record starts on the drawn frame its time is reached, on his bone; its elements were decoded before", function()
	load()
	local e = boss(1, "roxas")
	frame(10)
	check.eq(#decoded, 17, "all of his, the tail too, from the moment he is seen")
	KH2Sora.BossFxEvents(e, { rec("bind", 5, 11, { id = 1 }), rec("bind", 6, 11, { id = 2 }) })
	frame(10.99); check.eq(#drawn, 0); check.eq(count("FX boss spawn"), 0)
	frame(11); check.eq(count("FX boss spawn ent=1 h=5 id=1 bone=b120 t=11.000"), 1); check.eq(#drawn, 0, "the delay: 1 GFR")
	frame(11 + 1 / 60)
	check.eq(names(), "bex390.1 bex390.2"); check.eq(drawn[1].frame, 1, "frame 0 is the delay")
	check.eq(drawn[1].pos.z, 121, "b120: his body has it, so not the second part's"); check.eq(drawn[2].pos.z, 107, "b107: the second part's")
	e.bones.b120[3] = 300
	frame(11 + 6 / 60); check.eq(drawn[1].frame, 6); check.eq(drawn[1].pos.z, 300, "it follows")
end)

check.run("set_color: what is drawn carries it from its KH2 frame on", function()
	load()
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 5, 11, { id = 1 }), rec("set_color", 5, 11.5, { x = 1, y = 0, z = 0.5, w = 1 }) })
	frame(11.4); check.eq(drawn[1].color, nil)
	frame(11.6); check.eq(table.concat(drawn[1].color, " "), "1 0 0.5 1")
end)

check.run("loop_end plays the recorded tail, then it is gone; kill is at once; fade lowers the alpha", function()
	load()
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 5, 11, { id = 1 }), rec("bind", 6, 11, { id = 1 }), rec("bind", 7, 11, { id = 1 }) })
	frame(12); check.eq(#drawn, 3)
	KH2Sora.BossFxEvents(e, { rec("loop_end_kill", 5, 12.1), rec("kill", 6, 12.1), rec("fade", 7, 12.1, { n = 20, free = false }) })
	frame(12.1 + 10 / 60)
	check.eq(#drawn, 2); check.eq(drawn[1].tail, true); check.eq(drawn[1].frame, 70); check.eq(drawn[1].alpha, 1)
	check.eq(drawn[2].tail, false); check.near(drawn[2].alpha, 0.5, 1e-6)
	check.eq(count("FX boss cut ent=1 h=5 id=1 op=loop_end_kill"), 1); check.eq(count("FX boss kill ent=1 h=6 id=1 why=kill"), 1)
	check.eq(count("FX boss cut ent=1 h=7 id=1 op=fade"), 1)
	frame(12.1 + 21 / 60); check.eq(#drawn, 0)
end)

check.run("his Keyblade ribbons 19 / 20 draw as recorded elements on bones 96 / 107, full size", function()
	load()
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 19 }), rec("bind", 2, 11, { id = 20 }) })
	frame(11.05)
	check.eq(names(), "bex390.19 bex390.20")
	-- the pack holds (x, -y, -z) of a bone's own point (builder/gmod/fxdata.py): the basis takes that back (EXE)
	for i, b in ipairs({ 96, 107 }) do
		local d = drawn[i].basis
		check.eq(d.x.x, b, "turned by its bone"); check.eq(d.y.y, -b); check.eq(d.z.z, -b)
	end
	check.eq(drawn[1].pos.z, 96); check.eq(drawn[2].pos.z, 107); check.eq(drawn[1].scale, 1); check.eq(drawn[2].scale, 1)
end)

check.run("a loop ended in the frame it starts in is drawn from the recording of that (D-BOSS-507)", function()
	load({ before = function()
		element("bex390.1~0", 27)
		IDX.boss.roxas.born = { [1] = { "bex390.1~0", 27 } }
	end })
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }), rec("loop_end", 1, 11) })
	frame(11 + 5 / 60); check.eq(names(), "bex390.1~0"); check.near(drawn[1].frame, 5, 1e-3)
	frame(11 + 28 / 60); check.eq(#drawn, 0)
	KH2Sora.BossFxEvents(e, { rec("bind", 2, 12, { id = 1 }), rec("loop_end", 2, 13) })
	frame(13.05); check.eq(names(), "bex390.1~60")
end)

check.run("a loop goes round where the build says its picture comes again (D-BOSS-520)", function()
	for _, turn in ipairs({ false, 25 }) do
		load({ before = function() IDX.boss.roxas.turn = turn and { [1] = turn } or nil end })
		local e = boss(1, "roxas")
		frame(10)
		KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) })
		local seen = {}
		for i = 0, 200 do frame(11 + i / 60) seen[i] = math.floor(drawn[1] and drawn[1].frame + 0.5 or -1) end
		local top = 0 for i = 0, 200 do top = math.max(top, seen[i]) end
		local back for i = 1, 200 do if seen[i] < seen[i - 1] then back = seen[i - 1] - seen[i] + 1 break end end
		check.eq(top > 25, true) check.eq(back, turn or 40, "back by one round")
	end
	IDX.boss.roxas.turn = nil
end)

check.run("his second part made again: its bones are found on the new one", function()
	load()
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 6, 11, { id = 2 }) })
	frame(11.1); check.eq(drawn[1].pos.z, 107)
	made:Remove()
	frame(11.2); check.eq(drawn[1].pos.z, 107)
end)

check.run("a lopsided element on a bone lies on the side its own numbers say; its offset too; on 0x4000 as before", function()
	load({ before = function()
		-- a point at (10, 4, 2) K of the bone's own axes, as the bake writes it
		elems["bex390.1"].frames[2].batches[1].verts = { 10 * K, -4 * K, -2 * K, 0, 0, 0, 0, 1, 1, 1, 1 }
	end })
	local e = boss(1, "roxas")
	e.bones.b120 = { 1000, 0, 0 }
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) })
	frame(11 + 1 / 60)
	local buf, d = {}, drawn[1]
	require("kh2sora.core.fxplay").build_batch(buf, elems["bex390.1"].frames[2].batches[1], d.pos, 0, Vector(0, 0, 0), Vector(0, 0, 0), true, 1, 1, d.basis)
	check.near(buf[1], 1000 + 10 * 120, 1e-6); check.near(buf[2], 4 * 120, 1e-6); check.near(buf[3], 2 * 120, 1e-6)
end)

-- live 2026-12-21: the stars of Sora's hits stood off him. KH2: on the ball he was hit on (EXE), DATA B_EX390.mdlx rows 4..8, type 2:
-- r 25 on bones 178, 6 (18 along it), 15 (18), 2 (26), 119 (7)
check.run("where a hit's spark goes: on the nearest of his balls as drawn, on the blade's side; none drawn = nil", function()
	load()
	local e = boss(1, "roxas")
	local unit = { x = { x = 1, y = 0, z = 0 }, y = { x = 0, y = 1, z = 0 }, z = { x = 0, y = 0, z = 1 } }
	KH2Sora.FX.bone_basis = function(_, kh2) check.eq(kh2, false, "the bone's own axes"); return unit end
	e.bones.b002, e.bones.b178 = { 0, 0, 40 }, { 0, 0, 80 }
	check.eq(KH2Sora.BossContact(e, Vector(-40, 0, 40)), nil, "never drawn")
	frame(10)
	local at = KH2Sora.BossPlace(e)
	local function go(x, y, z) return KH2Sora.BossContact(e, Vector(x - at.x, y - at.y, z - at.z)) end
	local p = go(26 / K - 30, 0, 40)
	check.near(p.x, 26 / K - 25 / K, 1e-6, "chest, from the front"); check.near(p.y, 0, 1e-6); check.near(p.z, 40, 1e-6)
	p = go(0, 5, 110) -- over his head
	check.near(p.z, 80 + 25 / K, 1e-6, "the top of the head's ball, no higher"); check.near(p.y, 0, 1e-6)
	e.bones.b178 = { 100, 0, 20 } -- he bent down and away: the ball goes with the bone
	p = go(100, 60, 20); check.near(p.x, 100, 1e-6); check.near(p.y, 25 / K, 1e-6)
	-- the server says which ball it was (DATA order: 178, 6, 15, 2, 119): that one, near or not; one whose bone is not here: the nearest
	p = KH2Sora.BossContact(e, Vector(100 - at.x, 60 - at.y, 20 - at.z), 4); check.near(math.sqrt((p.x - 26 / K) ^ 2 + p.y ^ 2 + (p.z - 40) ^ 2), 25 / K, 1e-6, "on the chest")
	p = KH2Sora.BossContact(e, Vector(100 - at.x, 60 - at.y, 20 - at.z), 2); check.near(p.x, 100, 1e-6)
	p = KH2Sora.BossContact(e, Vector(100 - at.x, 60 - at.y, 20 - at.z), 0); check.near(p.x, 100, 1e-6, "0 = the server does not know")
	-- the same balls for the bullets this client draws (cl_shots.lua)
	local hurt = require("kh2sora.core.actor").hurt(e)
	local was = KH2Sora.BossTarget({ ent = e, r = 9 }, function(v) return { x = v.x, y = v.y, z = v.z } end).balls[1].pos
	hurt[1].y = 10; local off = KH2Sora.BossTarget({ ent = e, r = 9 }, function(v) return { x = v.x, y = v.y, z = v.z } end).balls[1].pos; hurt[1].y = nil
	check.near(math.sqrt((off.x - was.x) ^ 2 + (off.y - was.y) ^ 2 + (off.z - was.z) ^ 2), 10 / K, 1e-6, "a ball beside its bone (Large Body)")
	local t = KH2Sora.BossTarget({ ent = e, r = 9 }, function(v) return { x = v.x, y = v.y, z = v.z } end)
	check.eq(#t.balls, 2, "those whose bone is here"); check.near(t.balls[1].pos.x, 100, 1e-6); check.near(t.balls[1].r, 25, 1e-9)
	-- a hit message comes in after the frame: his newest place is further on than the bones, which are the last picture's
	local seen = KH2Sora.BossPlace(e)
	e:jump(10.01, seen.x, 0, seen.x + 300, 0)
	now = 10.05 + LERP
	check.eq(KH2Sora.BossPlace(e).x > seen.x + 200, true, "a warp since the picture")
	p = KH2Sora.BossContact(e, Vector(100 - seen.x, 60 - seen.y, 20 - seen.z)); check.near(p.x, 100, 1e-6, "from where he was drawn"); check.near(p.y, 25 / K, 1e-6)
	for _ = 1, 5 do frameNo = frameNo + 1 end
	check.eq(go(100, 60, 20), nil, "not drawn for some frames: his bones are old")
	e.bones.b118 = { 5, 6, 50 }; frame(11) -- his lock-on part itself, for the prompt: bone 118, 12 against its x (DATA row 2)
	local q = KH2Sora.BossMarkPos(e); check.near(q.x, 5 - 12 / K, 1e-6); check.near(q.y, 6, 1e-6); check.near(q.z, 50, 1e-6)
	local z = boss(2, "zexion"); check.eq(KH2Sora.BossContact(z, Vector(0, 0, 0)), nil, "no rows of his own")
end)

check.run("0x4000 = his drawn place at its start; an unbound one = a point of his ring; a bone he lacks = his origin", function()
	load()
	local e = boss(2, "roxas")
	e.pos, e.yaw = Vector(50, 60, 7), 90
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("motion", 1, 11, { id = 71 }), rec("start_pos", 2, 11, { id = 14, x = 0, y = 0, z = 10 * K }),
		rec("bind", 3, 11, { id = 9 }) })
	frame(11); frame(11.02)
	e.pos = Vector(500, 0, 0)
	frame(11.1)
	check.eq(#drawn, 3)
	check.eq(drawn[1].pos.x, 50); check.eq(drawn[1].pos.y, 60); check.eq(yawOf(drawn[1]), 90, "turned as he is")
	check.eq(yawOf(drawn[2]), 0, "the room's axes"); check.eq(yawOf(drawn[3]), 90)
	check.near(drawn[2].pos.x, 2010, 1e-6)
	check.eq(drawn[3].pos.x, 500, "it follows"); check.eq(count("FX boss no bone b000"), 1)
end)

check.run("bind_other: on the struck fighter; an entity this client does not have, or 0: not drawn, no error", function()
	load()
	local e = boss(1, "roxas")
	for i = 11, 14 do
		ents_[i] = { GetPos = function() return Vector(i, 0, 0) end, GetAngles = function() return Angle(0, 0, 0) end,
			IsPlayer = function() return true end, IsDormant = function(s) return s.dorm == true end, sora = i ~= 12, i = i, drawyaw = 45 }
		if i == 12 then ents_[i].GetAngles = function() return Angle(0, 30, 0) end end
	end
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind_other", 1, 11, { id = 70, ent = 13 }), rec("bind_other", 2, 11, { id = 70, ent = 12 }),
		rec("bind_other", 3, 11, { id = 70, ent = 0 }), rec("bind_other", 4, 11, { id = 70, ent = 77 }) })
	frame(11.02)
	check.eq(#drawn, 2); check.eq(drawn[1].pos.x, 13); check.eq(drawn[2].pos.x, 12)
	check.eq(yawOf(drawn[1]), 45, "as that Sora is drawn"); check.eq(yawOf(drawn[2]), 30, "one who is no Sora: his own angles")
end)

-- DATA N_HB630.a.us: Heartless Angel's halo hangs on bone 140 (Sora's head), its burst on 67 (his chest); FOOTAGE: over his head, at his chest
check.run("bind_other on a bone: that bone of the struck Sora's body; one who has no such body: his middle, not his feet", function()
	load()
	local e = boss(1, "roxas")
	for i = 11, 12 do
		ents_[i] = { GetPos = function() return Vector(i, 0, 0) end, GetAngles = function() return Angle(0, 0, 0) end,
			IsPlayer = function() return true end, IsDormant = function() return false end, sora = i == 11, i = i, drawyaw = 0, bones = i == 11 and { b067 = { 11, 1, 40 } } or nil }
	end
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind_other", 1, 11, { id = 73, ent = 11 }), rec("bind_other", 2, 11, { id = 73, ent = 12 }) })
	frame(11.02)
	check.eq(#drawn, 2)
	check.near(drawn[1].pos.y, 1, 1e-6); check.near(drawn[1].pos.z, 40, 1e-6, "his chest")
	check.near(drawn[2].pos.x, 12, 1e-6); check.eq(drawn[2].pos.z > 20, true, "the middle of him")
end)

check.run("a facing snap and a warp: an effect from just before stands at the old facing / place, from just after at the new", function()
	load()
	local e = boss(1, "roxas")
	e.pos, e.yaw = Vector(900, 0, 0), 80 -- (the engine's: not looked at)
	e:jump(11, 5, 20, 500, 170)
	frame(10.9)
	KH2Sora.BossFxEvents(e, { rec("motion", 1, 10.95, { id = 71 }), rec("motion", 2, 11, { id = 71 }) })
	for t = 10.95, 11.05, 0.005 do frame(t) end
	check.eq(#drawn, 2)
	check.eq(yawOf(drawn[1]), 20); check.eq(drawn[1].pos.x, 5); check.eq(yawOf(drawn[2]), 170); check.eq(drawn[2].pos.x, 500)
end)

check.run("bind_other asks whether the struck fighter is in sight, not the boss: 4 fighters, he out of sight, one of them too", function()
	load()
	local e = boss(1, "roxas")
	for i = 11, 14 do
		ents_[i] = { GetPos = function(s) return Vector(s.x or i, 0, 0) end, IsPlayer = function() return true end, sora = true, i = i, drawyaw = 45,
			IsDormant = function(s) return s.dorm == true end }
	end
	frame(10)
	e.dorm, ents_[13].dorm = true, true
	for i = 11, 14 do KH2Sora.BossFxEvents(e, { rec("bind_other", i, 11, { id = 70, ent = i }) }) end
	frame(11); frame(11.02)
	check.eq(#drawn, 3); check.eq(count("why=unseen"), 1); check.eq(count("FX boss lost ent=1 h=13 id=70"), 1)
	ents_[13].dorm, ents_[13].x = nil, 900
	frame(11.1); check.eq(#drawn, 3, "nobody here knows where it began")
	-- the boss in sight, the fighter not
	load()
	e = boss(1, "roxas")
	ents_[11] = { GetPos = function() return Vector(11, 0, 0) end, IsPlayer = function() return true end, sora = true, i = 11, drawyaw = 45, dorm = true,
		IsDormant = function(s) return s.dorm == true end }
	frame(10); KH2Sora.BossFxEvents(e, { rec("bind_other", 1, 11, { id = 70, ent = 11 }) })
	frame(11.02); check.eq(#drawn, 0); check.eq(count("FX boss lost ent=1 h=1 id=70"), 1)
	ents_[11].dorm = nil; frame(11.1); check.eq(#drawn, 0)
end)

check.run("a warp and a facing snap inside a hitch: each effect stands where he was at its own start", function()
	load()
	local e = boss(1, "roxas")
	e.pos, e.yaw = Vector(5, 0, 0), 20
	frame(10.95)
	KH2Sora.BossFxEvents(e, { rec("motion", 1, 11, { id = 71 }), rec("motion", 2, 11.3, { id = 71 }), rec("bind", 3, 11, { id = 9 }),
		rec("bind", 4, 11, { id = 9 }), rec("unbind", 4, 11.1) })
	for k = 1, 27 do -- (the net goes on in a hitch: KH2 frames 10.95 .. 11.4 come in two snapshots)
		local n = k >= 15
		e:frame(10.95 + k / 60, n and 500 or 5, 0, 0, n and 170 or 20, k == 15, k == 15)
		if k == 14 then KH2Sora.BossPlace(e) end
	end
	frame(11.4)
	check.eq(#drawn, 4)
	check.eq(drawn[1].pos.x, 5, "began before the warp"); check.eq(yawOf(drawn[1]), 20)
	check.eq(drawn[2].pos.x, 500, "it follows him"); check.eq(yawOf(drawn[2]), 170)
	check.eq(drawn[3].pos.x, 5, "let go before the warp"); check.eq(yawOf(drawn[3]), 20)
	check.eq(drawn[4].pos.x, 500, "began after it"); check.eq(yawOf(drawn[4]), 170)
end)

check.run("an effect of the warp's own KH2 frame stands at the new place, one of the frame before at the old", function()
	for _, hz in ipairs({ 60, 144, 20 }) do
		load()
		local e = boss(1, "roxas")
		e.pos, e.yaw = Vector(5, 0, 0), 20
		frame(10.9)
		local wt = 11 -- (sv_boss.lua: a frame's place and its records carry the same time)
		KH2Sora.BossFxEvents(e, { rec("motion", 1, wt, { id = 71 }), rec("motion", 2, wt - 1 / 60, { id = 71 }) })
		e:jump(wt, 5, 20, 500, 170)
		for t = 10.9, 11.2, 1 / hz do frame(t) end
		check.eq(#drawn, 2)
		check.eq(drawn[1].pos.x, 5, hz .. " fps"); check.eq(yawOf(drawn[1]), 20); check.eq(drawn[2].pos.x, 500, hz .. " fps"); check.eq(yawOf(drawn[2]), 170)
	end
end)

-- the host has 15 ms between a record and its moment, another client 30: on a bad line it is late
check.run("a record that comes after its moment starts partway in, where he was then; one that is over by then is not drawn", function()
	load()
	local e = boss(1, "roxas")
	e:jump(11, 5, 20, 500, 170)
	frame(11.1)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 10.99, { id = 1 }), rec("motion", 2, 10.99, { id = 71 }), rec("bind", 3, 10.5, { id = 9 }) })
	frame(11.1 + 1 / 60)
	check.eq(names(), "bex390.1 bex390.71")
	for _, d in ipairs(drawn) do
		if d.elem == "bex390.1" then check.eq(d.frame, 7, "at its own frame") else check.eq(d.pos.x, 5, "where he stood") end
	end
end)

check.run("no boss: no search through the entities, drawn or not; bosses come and go from the list, 2 of 3 left", function()
	load(); searched = 0
	for i = 0, 30 do frame(10 + i / 60) end
	local a, b, c = boss(1, "roxas"), boss(2, "roxas"), boss(3, "roxas")
	for i = 0, 5 do frame(11 + i / 60) end
	check.eq(searched, 0); check.eq(#KH2Sora.BossList(), 3)
	KH2Sora.BossAdd(a); check.eq(#KH2Sora.BossList(), 3, "once each")
	KH2Sora.BossDrawGone(a) -- a full update: OnRemove runs, the entity stays
	check.eq(#KH2Sora.BossList(), 3)
	b.removed = true; frame(12); check.eq(#KH2Sora.BossList(), 2); check.eq(KH2Sora.BossList()[2], c)
	for _, e in ipairs({ a, c }) do KH2Sora.BossFxEvents(e, { rec("bind", 1, 12.1, { id = 1 }) }) end
	frame(12.2); check.eq(#drawn, 2)
end)

check.run("a hitch while he is in view loses nothing: it joins at its own frame, where he is then", function()
	load()
	local e = boss(1, "roxas")
	frame(10.99)
	KH2Sora.BossFxEvents(e, { rec("motion", 1, 11, { id = 71 }) })
	e.pos = Vector(40, 0, 0)
	frame(11.8); check.eq(names(), "bex390.71"); check.eq(drawn[1].frame, 48); check.eq(drawn[1].pos.x, 40)
end)

check.run("nothing is drawn in the depth and sky passes", function()
	load()
	local e = boss(1, "roxas")
	frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) }); frame(12); check.eq(#drawn, 1)
	for i = 1, 3 do
		drawn = {}
		hooks["PostDrawTranslucentRenderables/kh2sora_bossfx"](i == 1, i == 2, i == 3); check.eq(#drawn, 0, "pass " .. i)
	end
end)

check.run("elements this build cannot draw are named: missing in the pack's list, or not decoded; one line each, no debug", function()
	load({ before = function()
		GENS.roxas.fx.ids = { 1, 2, 70, 71 } -- 73 is not one his motions or script name
		IDX.boss.roxas.el[2], IDX.boss.roxas.el[71], IDX.boss.roxas.el[73] = nil, nil, nil
		elems["bex390.1"] = nil
	end })
	cv.kh2sora_debug_fx = 0
	local e = boss(1, "roxas")
	frame(10)
	check.eq(count("FX boss no element boss=roxas ids=2,71"), 1); check.eq(count("FX boss decode failed bex390.1 err=none"), 1)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }), rec("bind", 2, 11, { id = 2 }), rec("bind", 3, 11, { id = 73 }), rec("bind", 4, 11, { id = 73 }) })
	frame(11.1); boss(2, "roxas"); frame(11.2)
	check.eq(count("FX boss no element boss=roxas ids=73"), 1, "one nobody listed: when it is started"); check.eq(#logs, 3)
end)

-- his two ribbons (19 light, 20 dark) as gen/fxdrive.lua hands them on; the pack has no picture of them
local function ribbons()
	IDX.boss.roxas.el[19], IDX.boss.roxas.el[20] = nil, nil
	GENS.roxas.fx.ids = { 1, 19, 20 }
	GENS.roxas.scaleparts.groups[1] = { model = "boss/roxas", bodygroup = 1, bones = { 96, 107 } }
	GENS.roxas.motion_sets = { [161] = { [0] = { len = 100, loop_top = 0 } } }
	GENS.roxas.scaleparts.sets = { [161] = { events = { [0] = { [0] = { { 1, false } } } }, soft = {} } }
	IDX.boss.roxas.ribbon = {
		[19] = { tex = "fx101", blend = 0, color = { 254, 254, 254 }, tail = { { 10, 0, 0 } }, samples = 8, segs = 16, a = { bone = 96, x = 0, y = K, z = 0 }, b = { bone = 96, x = 0, y = 9 * K, z = 0 } },
		[20] = { tex = "fx102", blend = 1, color = { 210, 218, 254 }, tail = {}, samples = 6, segs = 16, a = { bone = 107, x = 0, y = K, z = 0 }, b = { bone = 107, x = 0, y = 9 * K, z = 0 } } }
end
local function swing(e, from, to, h) -- GFR from .. to: both blades move 3 u a GFR
	for g = from, to do
		e.bones.b096[1], second.b107[1] = 3 * g, 3 * g
		e.pos = Vector(3 * g, 0, 0)
		frame(11 + g / 60)
		if h then h(g) end
	end
end
local function reach() -- the longest quad edge along x of all ribbons drawn
	local far = 0
	for _, b in ipairs(bands) do for i = 1, #b.v, 36 do far = math.max(far, math.abs(b.v[i + 27] - b.v[i])) end end
	return far
end

check.run("ribbons: 19 on b096 in the light colours, 20 on b107 (the second part) in the dark ones; the tail; no line, nothing recorded", function()
	load({ before = ribbons })
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 19 }), rec("bind", 2, 11, { id = 20 }) })
	swing(e, 0, 20)
	check.eq(#bands, 2); check.eq(#drawn, 0); check.eq(count("FX boss no"), 0); check.eq(count("FX boss spawn"), 2)
	check.eq(bands[1].tex, "fx101"); check.eq(bands[1].blend, 0); check.eq(bands[1].v[6], 254); check.eq(bands[1].v[1], 60, "its new end on the blade")
	check.near(bands[1].v[2], 96, 1e-6, "the inner point"); check.near(bands[1].v[11], 9 * 96, 1e-6, "the tip's"); check.near(bands[2].v[11], 9 * 107, 1e-6)
	check.eq(bands[2].tex, "fx102"); check.eq(bands[2].blend, 1); check.eq(bands[2].v[6], 210); check.eq(bands[2].v[8], 254)
	KH2Sora.BossFxEvents(e, { rec("loop_end_kill", 1, 11 + 20.5 / 60), rec("kill", 2, 11 + 20.5 / 60) })
	swing(e, 21, 22); check.eq(#bands, 1); check.eq(bands[1].v[6], 10, "the tail's colour")
	swing(e, 23, 24); check.eq(#bands, 0)
	second.b107[1] = 0
end)

check.run("ribbons: in a new boss's fight they lie in the one list by how far the blade is, at a published one's after all of his (D-BOSS-570)", function()
	local ONE = require("kh2sora.core.bossgen").ONE_LIST
	for _, one in ipairs({ true, false }) do
		load({ before = ribbons }) ONE.roxas = one or nil
		local e = boss(1, "roxas") frame(10) eye = { -200, 0, 100, 0 }
		KH2Sora.FxGives = { fx = function() return { { elem = "sora.901", pos = Vector(500, 0, 0), inst = { ord = 90 } }, { elem = "sora.902", pos = Vector(-150, 0, 0), inst = { ord = 91 } } } end }
		KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 19 }), rec("bind", 2, 11, { id = 20 }) })
		local got local draw = KH2Sora.FX.draw KH2Sora.FX.draw = function(l) got = {} for i, f in ipairs(l) do got[i] = f.band and #f.band.v > 0 and "ribbon" or f.elem end end
		for i = 0, 20 do got = nil frame(11 + i / 60) end
		check.eq(got and table.concat(got, " ") or "", one and "sora.901 ribbon ribbon sora.902" or "") check.eq(#bands, one and 0 or 2)
		KH2Sora.FX.draw = draw
	end
	ONE.roxas = nil
end)
check.run("ribbons: an effect of more than its ribbon (the Dancer's 4, 5, 6) shows both", function()
	load({ before = function() local el = IDX.boss.roxas.el[19] ribbons() IDX.boss.roxas.el[19] = el end })
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 19 }) })
	swing(e, 0, 20)
	check.eq(#bands, 1); check.eq(#drawn, 1, "and its recording")
end)

check.run("ribbons: no streak over a warp, a facing snap, out of sight, a frame he is not drawn in, or the freeze", function()
	local function try(name, at20, after)
		load({ before = ribbons })
		local e = boss(1, "roxas")
		frame(10)
		KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 19 }) })
		swing(e, 0, 20); check.eq(#bands, 1); check.eq(reach() < 4, true)
		at20(e)
		for g = 21, 40 do
			e.bones.b096[1] = 5000 + 3 * g
			if after then after(e, g) end
			frame(11 + g / 60, e.skip); check.eq(reach() < 4, true, name .. " GFR " .. g .. ": " .. reach())
		end
		check.eq(#bands, 1, name .. ": it is back")
	end
	try("warp", function(e) e:jump(11 + 20.5 / 60, 0, 0, 900, 0) end)
	try("snap", function(e) e:jump(11 + 20.5 / 60, 0, 0, 0, 170) end)
	try("dormant", function() end, function(e, g) e.dorm = g < 24 end)
	try("not drawn", function() end, function(e, g) e.skip = g < 24 end)
	-- the freeze: the burst's record stops the clock of his other effects; he stands
	load({ before = ribbons })
	local e = boss(1, "roxas")
	frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 19 }) }); swing(e, 0, 20)
	KH2Sora.BossFxEvents(e, { rec("death", 2, 11 + 20 / 60, { id = 1 }) })
	frame(11 + 20 / 60); local n, x = #bands[1].v, bands[1].v[#bands[1].v - 8]
	for g = 21, 120 do frame(11 + g / 60) check.eq(#bands, 1, "GFR " .. g) check.eq(#bands[1].v, n) check.near(bands[1].v[#bands[1].v - 8], x, 1e-6) end
end)

check.run("ribbons: one that stands still for a duel keeps its trail as it was, also after a look elsewhere (EXE)", function()
	load({ before = ribbons })
	local e, is = boss(1, "roxas"), false
	e.kh2sora_mob = true
	e.GetNW2Bool = function(_, k, d) if k == "kh2sora_still" then return is end return d end
	frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 19 }) }); swing(e, 0, 20)
	local n, x = #bands[1].v, bands[1].v[#bands[1].v - 8]
	is = true
	for g = 21, 80 do
		local gone = g > 30 and g < 40
		frame(11 + g / 60, gone)
		if not gone then check.eq(#bands, 1, "GFR " .. g); check.eq(#bands[1].v, n, "GFR " .. g); check.near(bands[1].v[#bands[1].v - 8], x, 1e-6) else check.eq(#bands, 0) end
	end
	is = false
	for g = 81, 90 do e.bones.b096[1] = 60 + 3 * (g - 80); e.pos = Vector(e.bones.b096[1], 0, 0); frame(11 + g / 60); check.eq(#bands, 1); check.eq(reach() < 4, true, "no streak as it goes on") end
	check.eq(bands[1].v[1], 90, "and it grows on")
end)

check.run("ribbons: none while his Keyblades are hidden, and none on a build without their data (named in the setup line)", function()
	load({ before = ribbons })
	local e = boss(1, "roxas")
	frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 19 }) }); swing(e, 0, 10); check.eq(#bands, 1)
	e.nw.MSet, e.nw.MStart = 161, 11 + 10.5 / 60
	swing(e, 11, 14); check.eq(#bands, 0)
	load({ before = function() ribbons() IDX.boss.roxas.ribbon = nil end })
	e = boss(1, "roxas")
	frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 19 }) }); swing(e, 0, 10); check.eq(#bands, 0)
	check.eq(count("FX boss no element boss=roxas ids=19,20"), 1)
end)

check.run("elements that only bend the screen (boss.roxas.screen, D-FX-12): not named as missing, at setup or when started", function()
	load({ before = function()
		IDX.boss.roxas.el[1] = nil
		IDX.boss.roxas.screen = { 1, 73 }
		GENS.roxas.fx.ids = { 1, 14 }
	end })
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) })
	frame(11); frame(11.1)
	check.eq(count("FX boss no element"), 0)
end)

check.run("a PS2 build (gen rows with ps2_missing): one line, only for what he uses; the rest draws", function()
	load({ before = function()
		local el = {}
		for id, r in pairs(EL) do el[id] = r end
		for _, id in ipairs({ 14, 18, 40 }) do -- 18 / 40: nothing of his names them
			el[id] = row(true, 120, nil, false, 0, 0)
			el[id].ps2_missing = true
			IDX.boss.roxas.el[id] = nil
		end
		GENS.roxas.fx = { el = el, ids = { 1, 14, 71 } }
	end })
	for i = 1, 2 do boss(i, "roxas") end
	frame(10)
	for i = 1, 2 do
		KH2Sora.BossFxEvents(ents_[i], { rec("bind", 1, 11, { id = 1 }), rec("start_pos", 2, 11, { id = 14, x = 0, y = 0, z = 0 }), rec("motion", 3, 11, { id = 71 }) })
	end
	frame(11); frame(11.1)
	check.eq(names(), "bex390.1 bex390.1 bex390.71 bex390.71")
	check.eq(count("FX boss no element boss=roxas ids=14"), 1); check.eq(count("FX boss no element"), 1)
end)

check.run("no pack, no index, an old gen, a broken pack: one line, no error, nothing drawn", function()
	local function try(before, line, pack)
		load({ before = before, pack = pack })
		local e = boss(1, "roxas")
		frame(10)
		KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) })
		frame(11.1); frame(12)
		KH2Sora.BossFxEvents(e, { rec("bind", 2, 12, { id = 1 }), rec("kill", 1, 12) })
		KH2Sora.BossDrawGone(e); e.removed = true
		boss(2, "roxas"); frame(13)
		check.eq(#drawn, 0); check.eq(count(line), 1, line); check.eq(count("FX boss no "), 1, "one line in all"); check.eq(count("FX boss decode failed"), 0)
	end
	try(function() present["bex390.dat"] = nil end, "FX boss no pack")
	try(function() IDX = nil end, "FX boss no pack")
	try(function() IDX.boss = nil end, "FX boss no pack")
	try(function() GENS.roxas.fx = nil end, "FX boss no table")
	try(function() GENS.roxas.fx.el, IDX = nil, nil end, "FX boss no table")
	try(nil, "FX boss no pack", "junk")
end)

check.run("drawn as a stand-in: no effects, one line; the test boss's stock model: none, no line", function()
	for _, f in ipairs({ function() present["models/kh2sora/boss/roxas.mdl"] = nil end, function() GENS.roxas = nil end }) do
		load({ before = f })
		local e = boss(1, "roxas")
		for i = 0, 3 do
			frame(10 + i, true)
			KH2Sora.BossFxEvents(e, { rec("bind", i, 10 + i, { id = 1 }) })
		end
		check.eq(#drawn, 0); check.eq(count("FX boss skip why=standin"), 1); check.eq(count("FX boss"), 1)
	end
	load()
	boss(1, "test").path = "models/stock.mdl"
	frame(10); KH2Sora.BossFxEvents(ents_[1], { rec("bind", 1, 10, { id = 1 }) }); frame(11)
	check.eq(#drawn, 0); check.eq(count("FX boss"), 0)
end)

check.run("feature fx 0 or bosses 0: nothing, no line; switched off in the fight: all gone", function()
	for _, k in ipairs({ "kh2sora_feature_fx", "kh2sora_feature_bosses" }) do
		load()
		cv[k] = 0
		local e = boss(1, "roxas")
		frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) }); frame(12)
		check.eq(#drawn, 0); check.eq(#logs, 0); check.eq(#decoded, 0)
		cv[k] = 1
		frame(13); KH2Sora.BossFxEvents(e, { rec("bind", 1, 13, { id = 1 }) }); frame(14); check.eq(#drawn, 1)
		cv[k] = 0
		frame(15); check.eq(#drawn, 0)
		cv[k] = 1
		frame(16); check.eq(#drawn, 0, "it does not come back")
	end
end)

check.run("BossDrawGone / the entity removed: his effects go, the other boss keeps his", function()
	load()
	local a, b = boss(1, "roxas"), boss(2, "roxas")
	frame(10)
	for _, e in ipairs({ a, b }) do KH2Sora.BossFxEvents(e, { rec("bind", 5, 11, { id = 1 }) }) end
	frame(12); check.eq(#drawn, 2)
	KH2Sora.BossFxEvents(a, { rec("kill", 5, 12.5) })
	frame(12.5); check.eq(#drawn, 1, "the same handle on another boss"); check.eq(drawn[1].owner, b)
	KH2Sora.BossFxEvents(a, { rec("bind", 6, 12.6, { id = 1 }) })
	frame(13); check.eq(#drawn, 2)
	KH2Sora.BossDrawGone(a); check.eq(count("FX boss drop ent=1 n=1"), 1, "at once"); a.removed = true
	frame(13.1); check.eq(#drawn, 1); check.eq(drawn[1].owner, b); check.eq(count("FX boss drop ent=1 n=1"), 1)
	b.removed = true -- without OnRemove
	frame(13.2); check.eq(#drawn, 0); check.eq(count("FX boss drop ent=2 n=1"), 1)
end)

check.run("out of sight: the records are still taken; back in sight only what still lives is drawn", function()
	load()
	local e = boss(1, "roxas")
	frame(10)
	e.dorm = true
	for i = 1, 200 do KH2Sora.BossFxEvents(e, { rec("bind", i, 11 + i / 10, { id = i % 2 == 0 and 71 or 73 }) }) end
	KH2Sora.BossFxEvents(e, { rec("bind", 500, 11, { id = 1 }) })
	for t = 11, 40, 0.25 do frame(t); check.eq(#drawn, 0) end
	check.eq(count("FX boss spawn"), 201, "taken while out of sight")
	e.dorm = false
	frame(40.25); check.eq(names(), "bex390.1", "no burst of old ones")
	-- one that is tied at its start only and started out of sight, back 0.5 s later: nobody knows where that was
	e.dorm = true; KH2Sora.BossFxEvents(e, { rec("motion", 7, 41, { id = 71 }) }); frame(41)
	e.dorm = false; frame(41.5); check.eq(names(), "bex390.1"); check.eq(count("FX boss lost ent=1 h=7 id=71 why=unseen"), 1)
	-- it started and he came back within one long frame: he is in view now, nothing says he was not
	KH2Sora.BossFxEvents(e, { rec("motion", 8, 42, { id = 71 }) }); frame(42.4); check.eq(names(), "bex390.1 bex390.71")
end)

check.run("the decode stays in its budget; an effect that waits for it joins at its right frame", function()
	load()
	slow = 20 -- 10 ms an element, a pause each 0.5 ms
	local asked = {}
	budget = function(x)
		asked[#asked + 1] = x
		return math.min(x, 2.2)
	end
	local e = boss(1, "roxas")
	frame(10); check.eq(asked[1], 2.2); check.eq(ms <= 2.7, true, "ms " .. ms); check.eq(#decoded, 0)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 10.01, { id = 71 }) })
	local t, before = 10, 0
	repeat
		t, before = t + 1 / 60, ms
		frame(t)
		check.eq(ms - before <= 2.7, true, "one frame: " .. (ms - before) .. " ms")
	until #drawn > 0 or t > 12
	check.near(drawn[1].frame, (t - 10.01) * 60, 1, "joined late, at its own frame"); check.eq(drawn[1].frame > 2, true)
	check.eq(#decoded, 1, "before all the others"); check.eq(spent, 0, "his own share")
	budget = function() return 0 end
	before = ms
	frame(t + 1); check.eq(ms, before, "the others used the frame up")
end)

-- ---- plan 5 Task 6: his death burst, the capture effects on the held Sora
local function byElem() local t = {} for _, d in ipairs(drawn) do t[d.elem .. (d.owner.fighter and "@" .. d.owner.i or "")] = d end return t end
check.run("the boss this player fought last is decoded before he comes, and not again when he does", function()
	load()
	local soon = nil
	KH2Sora.FxReady = { boss = function() return soon end }
	for i = 1, 200 do frame(10 + i / 60) end
	check.eq(#decoded, 0)
	soon = "nobody"; for i = 1, 100 do frame(20 + i / 60) end; check.eq(#decoded, 0, "one this build does not know")
	soon = "roxas"; for i = 1, 900 do frame(30 + i / 60) end
	local n = #decoded
	check.eq(n > 5, true)
	for i = 1, 100 do frame(50 + i) end; check.eq(#decoded, n, "kept")
	boss(1, "roxas"); soon = nil
	for i = 1, 300 do frame(160 + i / 60) end
	check.eq(#decoded, n)
	KH2Sora.FxReady = nil
end)

check.run("the burst runs through the freeze, his others stand; from 104 all run, from 126 at a tenth; it goes with him", function()
	load()
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 10, { id = 14 }) }) -- (an old one: a loop in the room)
	KH2Sora.BossFxEvents(e, { rec("bind", 2, 10.5, { id = 1 }) })
	frame(11); local g0 = byElem()["bex390.1"].frame
	check.eq(g0, 30)
	-- the scene starts at 11; kh2sora_boss_finish came and its frames were drawn before the death record is here
	frame(11 + 1 / 60); check.eq(byElem()["bex390.0"], nil)
	KH2Sora.BossFxEvents(e, { rec("death", 3, 11, { id = 0 }) })
	for g = 2, 103 do
		frame(11 + g / 60)
		local d = byElem()
		check.eq(d["bex390.1"].frame, g0, "his others at " .. g); check.eq(d["bex390.0"].frame, g, "the burst at " .. g)
	end
	check.eq(byElem()["bex390.0"].pos.z, 121, "on b120")
	frame(11 + 124 / 60); check.eq(byElem()["bex390.1"].frame, g0 + 20); check.eq(byElem()["bex390.0"].frame, 124)
	frame(11 + 226 / 60); check.eq(byElem()["bex390.1"].frame, g0 + 32); check.eq(byElem()["bex390.0"].frame, 136)
	frame(11 + 576.5 / 60); check.eq(byElem()["bex390.0"].frame, 171, "nothing ends it")
	KH2Sora.BossDrawGone(e); e.removed = true
	frame(11 + 578 / 60); check.eq(#drawn, 0)
end)

local function fighter(i, b)
	local p = { i = i, fighter = true, sora = true, drawyaw = 10 * i, alive = true, nw2 = { kh2sora_boss = b }, bones = {
		b000 = { i, 0, 0 }, b044 = { i, 0, 44 }, b067 = { i, 0, 67 } } }
	function p:EntIndex() return self.i end
	function p:IsPlayer() return true end
	function p:Alive() return self.alive end
	function p:IsDormant() return self.dorm == true end
	function p:GetPos() return Vector(self.x or self.i, self.y or 0, 0) end
	function p:GetAngles() return Angle(0, 0, 0) end
	for _, n in ipairs({ "Int", "Float", "Entity", "String", "Vector" }) do p["GetNW2" .. n] = function(s, k, d) local v = s.nw2[k] if v == nil then return d end return v end end
	ents_[i] = p
	return p
end
local function hold(p, slot, len, t) -- sv_boss.lua holdSend; the held body is drawn on the boss's drawn time
	if slot > 0 then p.nw2.kh2sora_capon = t end
	p.nw2.kh2sora_caplen, p.nw2.kh2sora_capt, p.nw2.kh2sora_cap = len, t, slot
	p.nw2.kh2sora_capseq = slot > 0 and "roxas_cap" .. slot or ""
end
local function free(p) hold(p, 0, 0, 0) end
local real = frame
local function capNames() local t = {} for _, d in ipairs(drawn) do t[#t + 1] = d.elem:sub(8) .. "@" .. d.owner.i end table.sort(t) return table.concat(t, " ") end
local function of(id, i) return byElem()["bex390." .. id .. "@" .. (i or 11)] end

check.run("held in 252: 72 and 73 start at frame 0 on the held player, one each, on his bones 44 / 67, and follow", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e)
	real(20); check.eq(#drawn, 0)
	hold(p, 252, 40, 20.5)
	real(20.5); real(20.5 + 1 / 60)
	check.eq(capNames(), "72@11 73@11")
	check.eq(of(72).frame, 1); check.eq(of(72).pos.z, 44); check.eq(of(73).pos.z, 67)
	check.eq(yawOf(of(72)), 0, "flags bit 2: his place, the world's turn")
	p.bones.b044 = { 11, 5, 40 }
	real(20.7); check.eq(of(72).pos.y, 5, "it follows"); check.eq(#drawn, 2, "one each"); check.eq(of(72).frame, 12)
	check.eq(count("FX boss spawn ent=11"), 2)
end)

check.run("a held player has no ribbons: they are the boss's own, on his Keyblades", function()
	load({ before = function() IDX.boss.roxas.ribbon = { [72] = { a = { bone = 96 }, b = { bone = 96 } } } end })
	local e = boss(1, "roxas")
	local p = fighter(11, e)
	hold(p, 252, 40, 20); real(20); real(20.2)
	check.eq(capNames(), "72@11 73@11"); check.eq(#bands, 0)
end)

check.run("let go in 252: 72 (fade 0) is gone at once, 73 fades over its 8 GFR on the body drawn then; then his state goes", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e)
	hold(p, 252, 40, 20); real(20); real(20.2)
	free(p); real(20.3)
	check.eq(capNames(), "73@11"); check.eq(drawn[1].alpha, 1)
	p.bones = { b067 = { 11, 0, 90 } } -- a Drive form's body from now on
	real(20.3 + 2 / 60); check.near(drawn[1].alpha, 0.75, 1e-3); check.eq(drawn[1].pos.z, 90, "the bones asked every frame")
	real(20.3 + 7 / 60); check.near(drawn[1].alpha, 0.125, 1e-3)
	real(20.3 + 8 / 60); check.eq(#drawn, 0); check.eq(count("FX boss cap end ent=11"), 1)
	hold(p, 252, 40, 21); real(21.1); check.eq(capNames(), "72@11 73@11", "held again: again"); check.eq(of(72).frame, 6)
end)

check.run("let go in 253: 66 (fade 0) is gone at once, 69 is not tied and plays out its 60 GFR", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e); me = p
	hold(p, 253, 210, 20); real(20); real(20 + 130 / 60); check.eq(capNames(), "66@11 69@11")
	free(p); real(20 + 140 / 60); check.eq(capNames(), "69@11"); check.eq(drawn[1].alpha, 1)
	real(20 + 186 / 60); check.eq(capNames(), "69@11"); real(20 + 187.5 / 60); check.eq(#drawn, 0)
end)

check.run("let go in 254: 76 plays out where it started; a new hold meanwhile starts its own beside it", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e)
	p.y = 3; hold(p, 254, 200, 20); real(20); real(20 + 11 / 60); check.eq(capNames(), "76@11")
	free(p); p.y = 50; real(20.5); check.eq(capNames(), "76@11"); check.eq(drawn[1].pos.y, 3); check.eq(drawn[1].alpha, 1)
	hold(p, 255, 40, 20.6); real(20.6); real(20.7)
	check.eq(capNames(), "74@11 75@11 76@11"); check.eq(of(76).pos.y, 3); check.eq(of(74).frame, 6)
	free(p); real(20.8); real(20.8 + 2 / 60); check.eq(capNames(), "74@11 75@11 76@11"); check.near(of(74).alpha, 0.5, 1e-3)
	real(20.8 + 4 / 60); check.eq(capNames(), "76@11", "74 / 75: 4 GFR")
	real(20 + 100.5 / 60); check.eq(capNames(), "76@11"); real(20 + 101.5 / 60); check.eq(#drawn, 0)
end)

check.run("a win in a hold, or the held one out alive (no hold, no boss on him, in one tick): KH2's rule, not at once", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e)
	hold(p, 252, 40, 20); real(20); real(20.2)
	KH2Sora.BossFxEvents(e, { rec("death", 1, 20.3, { id = 0 }) })
	free(p); p.nw2.kh2sora_boss = nil
	real(20.3); check.eq(of(72), nil); check.eq(of(73).alpha, 1)
	real(20.3 + 4 / 60); check.near(of(73).alpha, 0.5, 1e-3); real(20.3 + 8 / 60); check.eq(of(73), nil)
end)

check.run("while they play out: his death or the boss's going ends them at once", function()
	for _, how in ipairs({ "dies", "boss gone", "boss removed" }) do
		load()
		local e = boss(1, "roxas")
		local p = fighter(11, e)
		hold(p, 254, 200, 20); real(20); real(20.3); free(p); p.nw2.kh2sora_boss = nil; real(20.4); check.eq(#drawn, 1, how)
		if how == "dies" then p.alive = false
		elseif how == "boss gone" then KH2Sora.BossDrawGone(e); e.removed = true; check.eq(count("FX boss cap drop ent=11 n=1"), 1, "at once")
		else e.removed = true end
		real(20.42); check.eq(#drawn, 0, how)
	end
end)

check.run("half of a hold's values here: nothing starts and nothing ends; started right once they are complete", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e)
	for _, k in ipairs({ "kh2sora_capt", "kh2sora_caplen", "kh2sora_capseq" }) do
		hold(p, 252, 40, 20); p.nw2[k] = nil
		real(20.1); check.eq(count("FX boss spawn"), 0, k)
	end
	hold(p, 252, 40, 20); real(20.1); check.eq(#drawn, 2)
	hold(p, 254, 200, 20.15); p.nw2.kh2sora_capseq = "roxas_cap252"
	real(20.2); check.eq(capNames(), "72@11 73@11", "the last one goes on"); check.eq(of(73).frame, 12)
end)

check.run("the same motion again with no free frame between: the old ones end, new ones start", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e)
	hold(p, 252, 40, 20); real(20); real(20.3)
	hold(p, 252, 40, 20.4); real(20.4 + 4 / 60)
	check.eq(count("FX boss spawn ent=11"), 4); check.eq(capNames(), "72@11 73@11 73@11"); check.eq(of(72).frame, 4)
end)

check.run("4 fighters, one held: only on him, on his own bones, on every client; 69 on his own screen only", function()
	for c, hz in ipairs({ 24, 60, 144, 3 }) do
		load()
		local e = boss(1, "roxas")
		for i = 11, 14 do fighter(i, e) end
		me = ents_[10 + c]
		KH2Sora.BossFxEvents(e, { rec("bind", 1, 20, { id = 1 }), rec("bind", 2, 20, { id = 73 }) })
		hold(ents_[13], 252, 40, 20)
		for t = 20, 20.4, 1 / hz do real(t) end
		real(20.4)
		check.eq(capNames(), "1@1 72@13 73@1 73@13", "client " .. c)
		check.eq(of(72, 13).pos.x, 13, "his bones"); check.eq(of(73, 13).pos.x, 13); check.eq(of(73, 13).frame, 24)
		hold(ents_[13], 253, 210, 21)
		for t = 21, 21 + 125 / 60, 1 / hz do real(t) check.eq(capNames():find("6[69]@"), nil, "before frame 126") end
		for t = 21 + 126 / 60, 23.5, 1 / hz do real(t) end
		real(23.5)
		check.eq(capNames(), c == 3 and "1@1 66@13 69@13" or "1@1 66@13", "client " .. c)
		check.eq(of(66, 13).frame, 24); check.eq(of(66, 13).pos.x, 13)
	end
end)

check.run("69 (flag 0x20000) hangs on the camera: its point (0, -18, 198) is 198 cm ahead of the eye and 18 up, each frame", function()
	local FXC = require("kh2sora.core.fxplay")
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e); me = p
	hold(p, 253, 210, 20); real(20)
	for _, v in ipairs({ { 100, 200, 50, 90 }, { -30, 5, 70, 0 } }) do
		eye = v
		real(20 + (130 + v[4] / 90) / 60)
		local d, buf = of(69), {}
		-- a bound recording holds (x, -y, -z) with the row's offset and scale in it; the second point is 1 K to the right
		local w = { 0, 18, -198, 0, 0, 0, 0, 1, 1, 1, 1, K, 18, -198, 0, 0, 0, 0, 1, 1, 1, 1 }
		FXC.build_batch(buf, { verts = w }, d.pos, 0, Vector(), Vector(), true, 1, d.scale, d.basis)
		local f, r = v[4] == 90 and { 0, 1 } or { 1, 0 }, v[4] == 90 and { 1, 0 } or { 0, -1 }
		check.near(buf[1], v[1] + f[1] * 198 / K, 1e-6); check.near(buf[2], v[2] + f[2] * 198 / K, 1e-6); check.near(buf[3], v[3] + 18 / K, 1e-6)
		check.near(buf[10] - buf[1], r[1], 1e-6); check.near(buf[11] - buf[2], r[2], 1e-6)
	end
end)

check.run("69 is not drawn into another view (a camera, a small view of an addon), the rest is; nothing in the water's reflection; a full-size target counts as the screen", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e); me = p
	hold(p, 253, 210, 20); real(20); real(20 + 130 / 60); check.eq(capNames(), "66@11 69@11")
	local function pass(rt)
		target, drawn = rt, {}
		hooks["PostDrawTranslucentRenderables/kh2sora_bossfx"](false, false, false)
		target = nil
		return capNames()
	end
	-- (measured in the fight, 1920 x 1080: 4.7 ms a frame with water in view, 1.7 without: the same effects three times)
	check.eq(pass({ "_rt_WaterReflection", 1024, 1024 }), "", "no mirror picture of his effects")
	for _, rt in ipairs({ { "_rt_Camera", 2048, 2048 }, { "kh2sora_hudview", 320, 180 } }) do
		check.eq(pass(rt), "66@11", rt[1])
	end
	check.eq(pass(nil), "66@11 69@11"); check.eq(pass({ "_rt_fullframefb", 1280, 720 }), "66@11 69@11", "a main view that has one: an extra picture before none")
	check.eq(count("FX boss view rt=none"), 1); check.eq(count("FX boss view rt=_rt_fullframefb 1280x720"), 1)
end)

-- _rt_waterrefraction is how you see through the surface: with nothing of his there, what lies below it would vanish
check.run("the water's refraction has his effects only while he, one of them or the camera is in water or near it; asked once a frame", function()
	load()
	local lake, hulls -- lake = { x1, x2 }: water from there to there, 40 u deep under z 0
	_G.MASK_WATER, _G.CONTENTS_WATER, _G.util.TraceLine = 16432, 32, function() return { Hit = false } end
	_G.util.TraceHull = function(t)
		hulls = hulls + 1
		check.eq(t.mask, 16432)
		local a, b = t.start.x + t.mins.x, t.start.x + t.maxs.x
		local wet = lake ~= nil and a <= lake[2] and b >= lake[1] and t.start.z + t.mins.z <= 0
		return { Hit = wet, StartSolid = wet }
	end
	local e = boss(1, "roxas") -- at 0; his ring's centre at x 1000
	local function pass(name)
		target, drawn = { name, 1280, 720 }, {}
		hooks["PostDrawTranslucentRenderables/kh2sora_bossfx"](false, false, false)
		target = nil
		return names()
	end
	local t = 11.1
	local function look(water, at) -- a new frame: the refraction's pass (twice), then the screen's as frame() has it
		t, lake, hulls, eye = t + 1 / 60, water, 0, at or { 0, 0, 5000, 0 }
		frame(t)
		check.eq(hulls, 0, "a frame without such a pass asks nothing")
		local a = pass("_rt_waterrefraction")
		check.eq(pass("_rt_WaterRefraction"), a); check.eq(hulls <= 2, true, "once a frame: " .. hulls)
		check.eq(pass("_rt_waterreflection"), "", "the mirror picture never")
		return a
	end
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) })
	frame(t); check.eq(names(), "bex390.1")
	check.eq(look(nil), "", "no water near him")
	check.eq(look({ 3000, 9000 }), "", "far off")
	check.eq(look({ -100, 100 }), "bex390.1", "he stands in it")
	check.eq(look({ 300, 900 }), "bex390.1", "the shore: his light reaches over it (9 m)")
	check.eq(look({ 3000, 9000 }, { 4000, 0, -20, 0 }), "bex390.1", "the camera is under water, he is not")
	KH2Sora.BossFxEvents(e, { rec("start_pos", 2, t, { id = 14, x = 0, y = 0, z = 2500 * K }) })
	frame(t); frame(t + 1 / 60); check.eq(names(), "bex390.1 bex390.14")
	check.eq(look({ 3400, 9000 }), "bex390.1 bex390.14", "one of his effects is over it")
	IDX.boss.roxas.layer = nil
end)

check.run("Sora's effects follow the same rule, but only for a player in a boss fight; outside of one the water has them all", function()
	load()
	local lake
	_G.MASK_WATER, _G.util.TraceLine = 16432, function() return { Hit = false } end
	_G.util.TraceHull = function(t)
		local wet = lake ~= nil and t.start.x + t.mins.x <= lake[2] and t.start.x + t.maxs.x >= lake[1]
		return { Hit = wet, StartSolid = wet }
	end
	local e = boss(1, "roxas")
	local p = fighter(11, e); me = p
	eye = { 0, 0, 5000, 0 }
	local live = {}
	local function dry(rt)
		frameNo = frameNo + 1
		target = rt and { rt, 1280, 720 } or nil
		local r = KH2Sora.BossDry("fx", live)
		target = nil
		return r
	end
	check.eq(dry(nil), false, "the screen always"); check.eq(dry("_rt_fullframefb"), false)
	check.eq(dry("_rt_WaterReflection"), true); check.eq(dry("_rt_waterrefraction"), true, "no water near")
	live[1] = { pos = Vector(20000, 0, 0) }; lake = { 20000, 20100 }
	check.eq(dry("_rt_waterrefraction"), false, "one of them is in it"); check.eq(dry("_rt_waterreflection"), true)
	live[1] = nil; check.eq(dry("_rt_waterrefraction"), true)
	p.GetNW2Entity = function() return nil end
	check.eq(dry("_rt_waterreflection"), false, "not in a fight: as ever"); check.eq(dry("_rt_waterrefraction"), false)
end)

check.run("the next capture motion of the same hold: the tied ones fade (73) or go (72), the new ones start", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e)
	hold(p, 252, 40, 20); real(20); real(20.5)
	check.eq(#drawn, 2)
	hold(p, 254, 200, 20.6); real(20.6 + 4 / 60)
	check.eq(capNames(), "73@11"); check.near(drawn[1].alpha, 0.5, 1e-3)
	p.y = 3; real(20.6 + 11 / 60); check.eq(capNames(), "76@11")
	p.y = 9; real(21); check.eq(drawn[1].pos.y, 3, "76 is tied at its start only")
end)

check.run("he dies, he leaves, the boss goes, the switch goes off: his capture effects go at once", function()
	for _, how in ipairs({ "dies", "leaves", "boss gone", "boss removed", "fx off", "other boss" }) do
		load()
		local e, e2 = boss(1, "roxas"), boss(2, "roxas")
		local p, q = fighter(11, e), fighter(12, e2)
		hold(p, 252, 40, 20); hold(q, 252, 40, 20)
		real(20); real(20.2); check.eq(#drawn, 4)
		if how == "dies" then p.alive = false
		elseif how == "leaves" then p.removed = true; p.GetNW2Int = function() error("a player who left") end
		elseif how == "boss gone" then KH2Sora.BossDrawGone(e); e.removed = true; check.eq(count("FX boss cap drop ent=11 n=2"), 1, "at once")
		elseif how == "boss removed" then e.removed = true
		elseif how == "fx off" then cv.kh2sora_feature_fx = 0
		else p.nw2.kh2sora_boss = e2; hold(p, 254, 200, 20.2) end
		real(20.25)
		check.eq(capNames(), how == "fx off" and "" or "72@12 73@12", how)
	end
end)

check.run("a client that sees him late joins at the right frame; what stands where it started is not drawn if it began out of sight", function()
	load()
	local e = boss(1, "roxas")
	local p = fighter(11, e)
	hold(p, 252, 40, 20); real(20.5); check.eq(byElem()["bex390.73@11"].frame, 30)
	p.dorm = true; real(20.6); check.eq(#drawn, 0, "out of sight")
	hold(p, 254, 200, 21)
	real(21.5); check.eq(#drawn, 0); p.dorm = nil; real(21.6); check.eq(#drawn, 0); check.eq(count("why=unseen"), 1)
end)

check.run("no cap table (an older build), a stand-in boss, a body without the bone: no error", function()
	load({ before = function() IDX.boss.roxas.cap = nil end })
	local e = boss(1, "roxas")
	hold(fighter(11, e), 252, 40, 20); real(20.1); check.eq(#drawn, 0)
	load({ before = function() present["models/kh2sora/boss/roxas.mdl"] = nil end })
	e = boss(1, "roxas")
	hold(fighter(11, e), 252, 40, 20); now = 20.1 + LERP; hooks["Think/kh2sora_bossfx"](); check.eq(#drawn, 0)
	load()
	e = boss(1, "roxas")
	local p = fighter(11, e); p.bones = {}
	hold(p, 252, 40, 20); real(20.1); check.eq(#drawn, 2); check.eq(drawn[1].pos.x, 11, "at his origin")
end)

check.run("a large element plays while it is decoded: from its first frame, no gap, and not whole at rest", function()
	load({ before = function()
		RAW["bex390.1"] = 900 * 1048576 -- (never kept whole: no room)
		element("bex390.1", 400)
	end })
	local e = boss(1, "roxas")
	for i = 0, 60 do frame(10 + i / 60) end
	local before = ms
	frame(11.1); check.eq(ms, before, "at rest nothing more is done"); check.near(ms, 45 / 2, 0.6, "its first 45 frames")
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11.2, { id = 1 }) })
	for g = 1, 200 do
		frame(11.2 + g / 60)
		check.eq(#drawn, 1, "GFR " .. g); check.eq(drawn[1].frame, g)
	end
	-- the others use every frame up: the newest frame there is stays, and it catches up after
	budget = function() return 0 end
	for g = 201, 300 do frame(11.2 + g / 60) end
	check.eq(#drawn, 1); check.eq(drawn[1].frame > 230 and drawn[1].frame < 280, true, "held at " .. drawn[1].frame)
	budget = function(x) return x end
	for g = 301, 390 do frame(11.2 + g / 60) end
	check.eq(drawn[1].frame, 390)
end)

check.run("cl_fx.lua's shares: his grows with the frame time and keeps its half; Sora's is his own; a hitch gives nothing extra", function()
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/cl_fx.lua", "rb"))
	local src = f:read("*a"):gsub("\r\n", "\n")
	f:close()
	local a = src:find("local DRIVE_BUDGET_MS, AHEAD_BUDGET_MS", 1, true)
	local _, b = src:find("function Pub%.boss_budget.-\nend\n", a)
	local no, dt = 0, 1 / 60
	local env = setmetatable({ Pub = {}, FrameNumber = function() return no end, RealFrameTime = function() return dt end }, { __index = _G })
	setfenv(assert(loadstring(src:sub(a, b or a))), env)()
	local P = env.Pub
	local function at(fps) dt, no = 1 / fps, no + 1 return P.boss_budget() end
	at(60); check.near(at(60), 2.2, 1e-9); check.near(at(144), 2.2, 1e-9)
	at(30); check.near(at(30), 4.4, 1e-9); at(24); check.near(at(24), 5.5, 1e-9); at(10); check.near(at(10), 6.6, 1e-9, "at most three times")
	at(60); at(60); check.near(at(2), 2.2, 1e-9, "one long frame"); check.near(at(60), 2.2, 1e-9)
	-- Sora's decoders had it all, before him in this frame
	at(30); no = no + 1; check.near(P.budget(2.2), 2.2, 1e-9); P.spent(2.2)
	check.near(P.boss_budget(), 2.2, 1e-9, "half of 4.4"); check.eq(P.budget(2.2), 0)
	at(60); no = no + 1; P.budget(2.2); P.spent(2.2); check.near(P.boss_budget(), 1.1, 1e-9, "half of 2.2")
	dt, no = 1 / 30, no + 1; P.budget(1); no = no + 1; P.budget(2.2); P.spent(2.2)
	-- they run after him: he leaves them theirs, and what they used in the last frame counts for him
	no = no + 1; check.near(P.boss_budget(), 2.2, 1e-9)
	check.near(P.budget(2.2), 2.2, 1e-9, "Sora's share is untouched"); check.near(P.budget(1), 1, 1e-9)
	no = no + 1; check.near(P.boss_budget(), 4.4, 1e-9, "a frame they did not use")
end)

check.run("his own share while something is due or not yet loaded at rest, else the shared one; the cost line", function()
	local boss_, shared = 0, {}
	load({ before = function() RAW["bex390.1"] = 900 * 1048576 element("bex390.1", 400) end })
	bossShare = function() boss_ = boss_ + 1 return 5 end
	budget = function(x) shared[#shared + 1] = x return x end
	cv.kh2sora_debug_fx_cost = 1
	local e = boss(1, "roxas")
	for i = 0, 60 do frame(10 + i / 60) end
	check.eq(boss_ > 0, true, "what he keeps at rest"); check.eq(spent, 0, "not charged to Sora's"); check.eq(#shared, 0)
	boss_ = 0
	for i = 61, 70 do frame(10 + i / 60) end
	check.eq(boss_, 0, "loaded")
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11.2, { id = 1 }) })
	spent = 0
	for g = 1, 130 do
		ms = ms + 7 -- (the rest of the frame is not his)
		frame(11.2 + g / 60)
	end
	check.eq(boss_ > 0, true); check.eq(spent, 0, "not charged to Sora's")
	local line, sum = nil, 0
	for _, l in ipairs(logs) do
		local a, c = l:match("^FX boss decode ms/s=([%d%.]+) longest slice=([%d%.]+) ms")
		if a then line, sum = math.max(line or 0, tonumber(c)), sum + tonumber(a) end
	end
	check.near(line, 0.5, 0.01, "one made-up frame"); check.eq(sum > 40, true, "sum " .. sum)
end)

check.run("a large element whose first frames are empty is not taken for an empty one", function()
	load({ before = function()
		RAW["bex390.1"] = 900 * 1048576
		element("bex390.1", 400)
		for i = 1, 60 do elems["bex390.1"].frames[i].batches = {} end
	end })
	local e = boss(1, "roxas")
	for i = 0, 60 do frame(10 + i / 60) end
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11.2, { id = 1 }) })
	for g = 1, 100 do frame(11.2 + g / 60) end
	check.eq(#drawn, 1); check.eq(drawn[1].frame, 100)
end)

check.run("its memory: the limit is kept while nothing plays, a debug line says how much; filling takes the small share", function()
	local shares = {}
	load({ before = function()
		for _, id in ipairs({ 1, 2, 71 }) do -- 58 MB each whole
			RAW["bex390." .. id] = 150 * 1048576
			element("bex390." .. id, 400)
		end
		for id, r in pairs(EL) do if id ~= 1 and id ~= 2 and id ~= 71 then RAW["bex390." .. id] = nil end end
		budget = function(x)
			shares[#shares + 1] = x
			return x
		end
	end })
	boss(1, "roxas")
	for i = 0, 1200 do frame(10 + i / 60) end
	check.eq(shares[1], 2.2); check.eq(shares[#shares], 1); check.eq(spent > 0, true, "filling comes out of the shared one")
	local mb
	for _, l in ipairs(logs) do mb = tonumber(l:match("FX boss memory MB=([%d%.]+)")) or mb end
	check.eq(mb ~= nil and mb > 100 and mb <= 160, true, "MB " .. tostring(mb))
end)

check.run("an element his script starts too keeps its first frames, one only a late trigger starts does not", function()
	for _, script in ipairs({ {}, { 71 } }) do
		load({ before = function()
			for id in pairs(EL) do RAW["bex390." .. id] = 300 * 1048576 end
			GENS.roxas.motions[5] = { len = 300, loop_top = 300, ft = { { 1, 200, { 71 } } } }
			GENS.roxas.fx.script = script
		end })
		boss(1, "roxas")
		for i = 0, 400 do frame(10 + i / 60) end
		local at, others = ms, 0
		for id, r in pairs(EL) do if id ~= 71 then others = others + math.min(45, #elems["bex390." .. id].frames) end end
		check.near(at, others / 2 + (script[1] and 45 / 2 or 0), 1.1, "script " .. tostring(script[1]))
	end
end)

check.run("the motion's own triggers are decoded before they come, his burst when he is low", function()
	load({ before = function()
		for id = 70, 71 do RAW["bex390." .. id] = 300 * 1048576 end -- (never kept whole: no room)
		RAW["bex390.1"] = 900 * 1048576
		element("bex390.71", 300)
		GENS.roxas.motions[5] = { len = 300, loop_top = 300, ft = { { 1, 200, { 71 } }, { 8, 3, { 393, 1 } } } }
		names0 = IDX.boss.roxas.el
		names0[0] = "bex390.0"; element("bex390.0", 200); RAW["bex390.0"] = 300 * 1048576
	end })
	local e = boss(1, "roxas")
	e.nw.BossHp, e.nw.BossHpMax = 900, 1000
	for i = 0, 120 do frame(10 + i / 60) end
	check.eq(#decoded, 13, "the small ones; the large ones only begun"); local rest = ms
	e.nw.MSlot, e.nw.MStart = 5, 12.1
	for i = 0, 60 do frame(12.1 + i / 60) end
	check.near(ms - rest, 60, 2, "71's first 120 frames, 200 GFR before its trigger")
	e.nw.BossHp = 300
	for i = 0, 60 do frame(13.2 + i / 60) end
	check.eq(decoded[#decoded], "bex390.0", "all of it")
end)

check.run("no ring from the server: one line, the bound ones are drawn", function()
	load()
	local e = boss(1, "roxas")
	e.space = nil
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("start", 1, 11, { id = 14 }), rec("bind", 2, 11, { id = 1 }) })
	frame(11.1); frame(11.2)
	check.eq(names(), "bex390.1"); check.eq(count("FX boss no ring"), 1)
end)

-- EXE: KH2 sorts its effects before it draws them; DATA his layers (gen/fxdrive.lua boss.roxas.layer)
check.run("the order they are drawn in: the far layers, then far to near, the camera's own last", function()
	load()
	local e = boss(1, "roxas")
	IDX.boss.roxas.layer = { [71] = 3, [70] = 1 }
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("start_pos", 1, 11, { id = 14, x = 0, y = 0, z = -500 * K }), rec("start_pos", 2, 11, { id = 9, x = 0, y = 0, z = 500 * K }),
		rec("bind", 3, 11, { id = 71 }), rec("start_pos", 4, 11, { id = 73, x = 0, y = 0, z = 0 }), rec("bind", 5, 11, { id = 70 }) })
	local function order() return table.concat(inOrder, " ") end
	eye = { 0, 0, 0, 0 }; frame(11.1); check.eq(order(), "70 71 9 73 14", "his ring is 1000 u ahead")
	eye = { 2000, 0, 0, 180 }; frame(11.2); check.eq(order(), "70 71 14 73 9", "from the other side")
	IDX.boss.roxas.layer = nil -- (a build from before)
	load(); e = boss(1, "roxas"); frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 5, 11, { id = 70 }), rec("bind", 6, 11, { id = 70 }), rec("bind", 7, 11, { id = 71 }) })
	frame(11.1); check.eq(order(), "70 70 71", "the same place: as they started")
end)

-- D-BOSS-55: his weapons as objects of their own (gen/fxdrive.lua boss.<name>.kb / kbtail / kbribbon / kbhit)
check.run("a weapon of his draws its own effects on its own bones, its ribbon, and what its hits show on him", function()
	load()
	local R = { tex = "fx1", blend = 0, color = { 254, 254, 254 }, tail = {}, samples = 8, segs = 8, a = { bone = 2, x = -10, y = 0, z = 0 }, b = { bone = 2, x = -80, y = 0, z = 0 } }
	IDX.boss.roxas.kb, IDX.boss.roxas.kbribbon, IDX.boss.roxas.kbhit = { light = { [5] = "rxkbl.5", [6] = "rxkbl.6" } }, { light = { [10] = R } }, { light = { [1] = 6 } }
	element("rxkbl.5", 80); element("rxkbl.6", 50)
	GENS.roxas.ally = { light = { motions = { [0] = { len = 300, loop_top = 0 } }, el = { [5] = row(true, 40, 39, true, 2, 1), [6] = row(false, 50, nil, false, 0, 0), [10] = row(true, 10, 9, true, 2, 0x10A41) } } }
	present["models/kh2sora/boss/roxas_light.mdl"] = true
	local him, e = boss(1, "roxas"), boss(3, "roxas_light")
	table.remove(KH2Sora.Bosses); e.kh2sora_boss, e.kh2sora_ally = nil, true; KH2Sora.BossAdd(e)
	e.GetMHide = function() return 0 end
	e.LookupBone = function(_, n) return n == "b002" and 7 or nil end
	e.GetBoneMatrix = function(s) return { bone = 7, GetField = function(_, r) return r == 1 and s.gx or r == 2 and 0 or 60 end, GetTranslation = function() return Vector(s.gx, 0, 60) end } end
	e.gx = 0
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 5 }), rec("bind", 2, 11, { id = 10 }), rec("hit", 0, 11, { id = 1, ent = 1, x = 0, y = 0, z = 40, yaw = 0 }) })
	for k = 0, 12 do e.gx = 3 * k; frame(11 + k / 60) end
	check.eq(names(), "rxkbl.5 rxkbl.6")
	local hit, own = drawn[1].pos.z == 40 and drawn[1] or drawn[2], drawn[1].pos.z == 60 and drawn[1] or drawn[2]
	check.near(hit.pos.z, 40, 1e-6); check.near(hit.pos.x, KH2Sora.BossPlace(him).x, 1e-6, "on the boss"); check.near(own.pos.z, 60, 1e-6, "on its own bone 2")
	check.eq(#bands, 1, "its ribbon")
	check.eq(#KH2Sora.BossList(), 1)
	table.remove(KH2Sora.BossAllies)
end)

-- Sephiroth's Block (EXE): the blow a held one's own Keyblade stops is a deflect's spark, not an element of the boss
check.run("a parried blow: the deflect's spark on that fighter, when it is drawn, once each; out of sight: none; the other records go on", function()
	load()
	local got = {}
	KH2Sora.FX.deflect = function(p, at) got[#got + 1] = { p, at } end
	local e = boss(1, "roxas")
	IDX.boss.roxas.hit = { [3] = 71 }
	local a, b = fighter(11, e), fighter(12, e); me = a
	b.dorm = true
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("hit", 0, 11, { id = 255, ent = 11, x = 5, y = -7, z = 40, yaw = 0 }), rec("hit", 0, 11, { id = 3, ent = 11, x = 5, y = 0, z = 40, yaw = 0 }),
		rec("hit", 0, 11.1, { id = 255, ent = 11, x = 1, y = 2, z = 3, yaw = 0 }), rec("hit", 0, 11, { id = 255, ent = 12, x = 0, y = 0, z = 0, yaw = 0 }) })
	frame(10.9); check.eq(#got, 0, "not before his blade is drawn there")
	a.y = 100
	frame(11.02); check.eq(#got, 1); check.eq(got[1][1], a); check.near(got[1][2].x, 16, 1e-6); check.near(got[1][2].y, 93, 1e-6); check.near(got[1][2].z, 40, 1e-6)
	check.eq(names(), "bex390.71", "his own hit beside it")
	frame(11.12); check.eq(#got, 2); frame(11.3); check.eq(#got, 2)
	KH2Sora.FX.deflect = nil
end)

-- D-BOSS-46: gen/fxdrive.lua boss.<name>.hit = { [EffectOnHit] = element }
check.run("his hits show on the struck fighter, on every client, where that one is drawn; each hit of a row its own", function()
	load()
	local e = boss(1, "roxas")
	IDX.boss.roxas.hit = { [3] = 71, [4] = 9 }
	local a, b = fighter(11, e), fighter(12, e); me = a
	frame(10)
	local sent = { rec("hit", 0, 11, { id = 3, ent = 11, x = 5, y = 0, z = 40, yaw = 0 }), rec("hit", 0, 11.2, { id = 3, ent = 11, x = 6, y = 0, z = 40, yaw = 0 }),
		rec("hit", 0, 11.2, { id = 4, ent = 12, x = -5, y = 0, z = 30, yaw = 128 }), rec("hit", 0, 11.2, { id = 5, ent = 12, x = 0, y = 0, z = 0, yaw = 0 }),
		rec("bind", 1, 11.2, { id = 1 }) }
	KH2Sora.BossFxEvents(e, sent)
	frame(10.9); check.eq(#drawn, 0, "not before his blade is drawn there")
	a.y = 100
	frame(11 + 2 / 60); check.eq(names(), "bex390.71"); check.near(drawn[1].pos.x, 11 + 5, 1e-6); check.near(drawn[1].pos.y, 100, 1e-6); check.near(drawn[1].pos.z, 40, 1e-6)
	a.y = 300
	frame(11.2 + 2 / 60); check.eq(names(), "bex390.1 bex390.71 bex390.71 bex390.9", "effect 5: this build has no picture of it")
	check.near(drawn[1].pos.y, 100, 1e-6, "the first stays where he was struck")
	check.near(drawn[2].pos.y, 300, 1e-6); check.near(drawn[2].pos.x, 17, 1e-6)
	-- on the ball of his body as drawn, when it is; who is not Sora: as the server says
	load(); e = boss(1, "roxas"); IDX.boss.roxas.hit = { [3] = 71 }; a, b = fighter(11, e), fighter(12, e); b.sora = false; frame(10)
	KH2Sora.FX.struck = function(p, way) check.eq(p, a); check.near(way.z, 40, 1e-6); return Vector(7, 8, 9) end
	KH2Sora.BossFxEvents(e, { rec("hit", 0, 11, { id = 3, ent = 11, x = 5, y = 0, z = 40, yaw = 0 }), rec("hit", 0, 11, { id = 3, ent = 12, x = 5, y = 0, z = 40, yaw = 0 }) })
	frame(11.05); check.eq(#drawn, 2); table.sort(drawn, function(s, t) return s.pos.x < t.pos.x end)
	check.near(drawn[1].pos.x, 7, 1e-6); check.near(drawn[1].pos.z, 9, 1e-6); check.near(drawn[2].pos.x, 17, 1e-6)
	-- out of sight, or not here at all: nothing, no error
	load(); e = boss(1, "roxas"); IDX.boss.roxas.hit = { [3] = 71 }; b = fighter(12, e); b.dorm = true; frame(10)
	KH2Sora.BossFxEvents(e, { rec("hit", 0, 11, { id = 3, ent = 12, x = 0, y = 0, z = 0, yaw = 0 }), rec("hit", 0, 11, { id = 3, ent = 39, x = 0, y = 0, z = 0, yaw = 0 }) })
	frame(11.1); check.eq(#drawn, 0)
	b.dorm = false; frame(11.2); check.eq(#drawn, 0, "nor later")
	-- his invulnerable frames refused it: the element for that, where there is one
	load(); e = boss(1, "roxas"); IDX.boss.roxas.hit, IDX.boss.roxas.hit_off = { [2] = 9, [3] = 9 }, { [2] = 71 }; fighter(11, e); frame(10)
	KH2Sora.BossFxEvents(e, { rec("hit", 0, 11, { id = 2, ent = 11, x = 0, y = 0, z = 0, yaw = 0, off = true }), rec("hit", 0, 11, { id = 3, ent = 11, x = 0, y = 0, z = 0, yaw = 0, off = true }) })
	frame(11.1); check.eq(names(), "bex390.71")
	-- his own guard stopped a swing (BossFxNet.MET + the guard's EffectOnHit): the element for that, from HIS place, not the one of a hit with that number
	load(); e = boss(1, "roxas"); IDX.boss.roxas.hit, IDX.boss.roxas.hit_guard = { [4] = 9 }, { [4] = 71 }; fighter(11, e); frame(10)
	KH2Sora.BossFxEvents(e, { rec("hit", 0, 11, { id = N.MET + 4, ent = 1, x = 20, y = 3, z = 50, yaw = 0 }), rec("hit", 0, 11, { id = N.MET + 2, ent = 1, x = 0, y = 0, z = 0, yaw = 0 }) })
	frame(11.1); check.eq(names(), "bex390.71")
	local at = KH2Sora.BossPlace(e)
	check.near(drawn[1].pos.x - at.x, 20, 1e-6); check.near(drawn[1].pos.y - at.y, 3, 1e-6); check.near(drawn[1].pos.z - at.z, 50, 1e-6)
	-- a build from before: nothing
	load(); e = boss(1, "roxas"); a = fighter(11, e); frame(10)
	KH2Sora.BossFxEvents(e, { rec("hit", 0, 11, { id = 3, ent = 11, x = 0, y = 0, z = 0, yaw = 0 }) })
	frame(11.1); check.eq(#drawn, 0)
end)

check.run("D-BOSS-567: a shot that met the map: the floor's or the wall's element at that place of his ring, turned to it; a build without it: nothing", function()
	load(); local e = boss(1, "roxas"); IDX.boss.roxas.hit_floor, IDX.boss.roxas.hit_wall = { [2] = 71 }, { [2] = 9 }; frame(10)
	local function met(t, id, rx, ry, floor) return rec("hit_bg", 0, t, { id = id, x = 100, y = -50, z = 200, rx = rx, ry = ry, floor = floor }) end
	KH2Sora.BossFxEvents(e, { met(11, 2, 64, 0, true), met(11, 3, 64, 0, true) })
	frame(11.05); check.eq(names(), "bex390.71")
	local R = require("kh2sora.core.ring")
	local at = Vector(R.to_gmod({ x = e:GetRingX(), y = e:GetRingY(), z = e:GetRingZ() }, 100, -50, 200))
	check.near(drawn[1].pos.x, at.x, 1e-3); check.near(drawn[1].pos.y, at.y, 1e-3); check.near(drawn[1].pos.z, at.z, 1e-3)
	local flat = drawn[1].basis
	load(); e = boss(1, "roxas"); IDX.boss.roxas.hit_wall = { [2] = 71 }; frame(10)
	KH2Sora.BossFxEvents(e, { met(11, 2, 0, 0, false), met(11, 2, 64, 0, true) })
	frame(11.05); check.eq(names(), "bex390.71", "only the wall's")
	if flat and drawn[1].basis then check.near(flat.z.x * drawn[1].basis.z.x + flat.z.y * drawn[1].basis.z.y + flat.z.z * drawn[1].basis.z.z, 0, 1e-3, "a quarter turn") end
	load(); e = boss(1, "roxas"); frame(10); KH2Sora.BossFxEvents(e, { met(11, 2, 0, 0, false) }); frame(11.05); check.eq(#drawn, 0)
end)

check.run("the blow that ends the fight: he goes at once, what it shows plays out; nothing else of his does", function()
	for _, how in ipairs({ "told", "untold" }) do
		load()
		cv.kh2sora_debug_boss = 1
		local e = boss(1, "roxas")
		IDX.boss.roxas.hit = { [3] = 71 }
		KH2Sora.Smear = function() end -- (cl_smear.lua is there in the game)
		local a = fighter(11, e); frame(10)
		KH2Sora.BossFxEvents(e, { rec("bind", 1, 10.5, { id = 1 }), rec("hit", 0, 10.9, { id = 3, ent = 11, x = 1, y = 0, z = 40, yaw = 0 }),
			rec("hit", 0, 11.1, { id = 3, ent = 11, x = 5, y = 0, z = 40, yaw = 0 }), rec("bind", 2, 11.1, { id = 1 }) })
		frame(11); check.eq(names(), "bex390.1 bex390.71")
		if how == "told" then KH2Sora.BossDrawGone(e) end
		e.removed = true; a.alive = false
		frame(11.05); check.eq(names(), "bex390.71", how .. ": the one that shows goes on")
		frame(11.2); check.eq(names(), "bex390.71 bex390.71", how .. ": the last one was still to come")
		check.near(drawn[2].pos.x, 16, 1e-6); check.near(drawn[1].frame, 0.3 * 60, 1.01)
		frame(14); check.eq(#drawn, 0, "over after its own time")
	end
	load(); local e = boss(1, "roxas"); IDX.boss.roxas.hit = { [3] = 71 }; fighter(11, e); frame(10)
	KH2Sora.BossFxEvents(e, { rec("hit", 0, 10.9, { id = 3, ent = 11, x = 1, y = 0, z = 40, yaw = 0 }) })
	frame(11); KH2Sora.BossDrawGone(e); e.removed = true; frame(11.05); check.eq(#drawn, 1)
	cv.kh2sora_feature_fx = 0; frame(11.06); cv.kh2sora_feature_fx = 1; frame(11.07); check.eq(#drawn, 0, "the switch takes them too")
	boss(2, "roxas"); frame(11.1); frame(11.2); check.eq(#drawn, 0, "for good: also when the next boss brings the elements back")
end)

check.run("beaten enemies: their shards and hearts go on where they were when the body is gone; four over all, the next one lets the oldest fade over 4 GFR", function()
	load({ before = function() GENS.roxas.fx.el = setmetatable({ [2] = row(false, 90, nil, true, 0x4000, 1) }, { __index = EL }) end })
	local m = {}
	for i = 1, 5 do m[i] = boss(i, "roxas"); m[i].kh2sora_mob = true end
	frame(10)
	for i = 1, 4 do KH2Sora.BossFxEvents(m[i], { rec("bind", i, 11, { id = 2 }) }) end
	frame(11.1); check.eq(#drawn, 4)
	local x = {}; for i, d in ipairs(drawn) do x[i] = d.pos.x end
	for i = 1, 4 do KH2Sora.BossDrawGone(m[i]); m[i].removed = true end
	frame(11.55); check.eq(#drawn, 4, "31 GFR later KH2's script takes the body away, not the light")
	table.sort(x); local y = {}; for i, d in ipairs(drawn) do y[i] = d.pos.x end; table.sort(y)
	for i = 1, 4 do check.near(y[i], x[i], 1e-6) end
	KH2Sora.BossFxEvents(m[5], { rec("bind", 9, 11.6, { id = 2 }) })
	frame(11.65); frame(11.75); check.eq(#drawn, 4, "the oldest is gone, the new one is there")
	frame(13); KH2Sora.BossDrawGone(m[5]); m[5].removed = true; frame(14); check.eq(#drawn, 0, "over after their own time")
end)

check.run("a hit left behind is let go when it is over: the 60 s without a boss run from there and his elements are forgotten", function()
	load()
	local e = boss(1, "roxas"); IDX.boss.roxas.hit = { [3] = 71 }; fighter(11, e); frame(10)
	local n = #decoded
	KH2Sora.BossFxEvents(e, { rec("hit", 0, 10.9, { id = 3, ent = 11, x = 1, y = 0, z = 40, yaw = 0 }) })
	frame(11); KH2Sora.BossDrawGone(e); e.removed = true; frame(11.05); check.eq(#drawn, 1)
	frame(14); frame(14.1); frame(80); check.eq(#drawn, 0)
	boss(2, "roxas"); frame(81); check.eq(#decoded, 2 * n, "decoded again: they had been forgotten")
end)

check.run("a draw over everything: only while no wall of the map stands before it; what hangs on the camera always", function()
	load()
	local wall, asked
	_G.MASK_SOLID_BRUSHONLY, asked = 5, 0
	_G.util.TraceLine = function(t) asked = asked + 1; check.eq(t.mask, 5); return { Hit = wall == true, Fraction = wall and 0.4 or 1 } end
	local e = boss(1, "roxas")
	elems["bex390.1"].over = true
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }), rec("bind", 2, 11, { id = 2 }) })
	frame(11.1); check.eq(asked, 1, "one look a frame, for the one that needs it")
	for _, d in ipairs(drawn) do check.eq(d.over, d.elem == "bex390.1", d.elem) end
	wall = true; frame(11.2); for _, d in ipairs(drawn) do check.eq(d.over, false) end
	local p = fighter(11, e); me = p
	elems["bex390.69"].over = true
	hold(p, 253, 210, 20); real(20); real(20 + 130 / 60)
	check.eq(of(69).over, true)
	_G.util.TraceLine = nil
end)

check.run("the ring's centre arrives after the first records: what still runs is drawn from then on, at its own frame", function()
	load()
	local e = boss(1, "roxas")
	e.space = nil
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("start", 1, 11, { id = 14 }), rec("set_pos", 1, 11, { x = 0, y = 0, z = 5 * K }) })
	frame(11.1); check.eq(#drawn, 0)
	e.space = Vector(700, 0, 0)
	frame(11.5); check.eq(#drawn, 1); check.near(drawn[1].pos.x, 705, 1e-6); check.eq(drawn[1].frame, 30)
end)

check.run("the mark and the camera on a Shadow Flare orb go with its light as it is drawn; no light (the effects are off, it is gone): the orb's newest place", function()
	load()
	local e = boss(1, "roxas")
	frame(10)
	KH2Sora.BossFxEvents(e, { rec("start", 7, 11, { id = 14 }), rec("set_pos", 7, 11, { x = 0, y = -K, z = 5 * K }), rec("set_pos", 7, 12, { x = 0, y = -K, z = 9 * K }) })
	local orb = { kh2sora_orb = true, GetBoss = function() return e end, GetFx = function(s) return s.fx or 7 end, GetNetworkOrigin = function() return Vector(1, 2, 3) end }
	frame(11.5); local c = KH2Sora.BossCenter(orb); check.near(c.x, 1005, 1e-6); check.near(c.z, 1, 1e-6)
	frame(12.1); check.near(KH2Sora.BossCenter(orb).x, 1009, 1e-6)
	orb.fx = 8; check.eq(KH2Sora.BossCenter(orb).x, 1); orb.fx = 0; check.eq(KH2Sora.BossCenter(orb).x, 1)
	orb.fx = 7; orb.GetBoss = function() return { removed = true } end; check.eq(KH2Sora.BossCenter(orb).x, 1)
end)

check.run("more than 64 at once: one line, also without debug, and 64 stay", function()
	load()
	cv.kh2sora_debug_fx = 0
	local e = boss(1, "roxas")
	frame(10)
	for i = 1, 80 do KH2Sora.BossFxEvents(e, { rec("bind", i, 11, { id = 1 }) }) end
	frame(11.1); check.eq(#drawn, 64); check.eq(count("FX boss full"), 1); check.eq(#logs, 1)
end)

check.run("not a boss, or a boss whose name is not here yet: no error, taken up when it is", function()
	load()
	local e = boss(1, "roxas")
	e.kh2sora_boss = nil
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) }); frame(12); check.eq(#drawn, 0)
	KH2Sora.BossFxEvents(nil, {})
	e.kh2sora_boss, e.nw.BossName = true, ""
	frame(12.5, true); KH2Sora.BossFxEvents(e, { rec("bind", 1, 12, { id = 1 }) })
	e.nw.BossName = "roxas"
	frame(13); KH2Sora.BossFxEvents(e, { rec("bind", 2, 13, { id = 1 }) }); frame(13.1)
	check.eq(#drawn, 1); check.eq(count("FX boss skip"), 0)
end)

check.run("60 s after the last boss his elements are forgotten; the next one decodes them again", function()
	load()
	boss(1, "roxas"); frame(10)
	local n = #decoded
	ents_[1].removed = true
	frame(11); frame(60); boss(2, "roxas"); frame(61); check.eq(#decoded, n, "still there")
	ents_[2].removed = true
	frame(62); frame(130); boss(3, "roxas"); frame(131); check.eq(#decoded, 2 * n)
end)

check.run("4 clients, two bosses, their own frame rates: the same effects at the end", function()
	local msgs = {}
	for i = 1, 60 do
		local h = i % 9
		msgs[i] = { i % 2 + 1, i % 4 == 3 and rec("loop_end", h, 11 + i / 10) or i % 7 == 0 and rec("kill", h, 11 + i / 10)
			or rec("bind", h, 11 + i / 10, { id = ({ 1, 2, 19, 71 })[i % 4 + 1] }) }
	end
	local sets = {}
	for c, hz in ipairs({ 24, 60, 144, 7 }) do
		load()
		boss(1, "roxas"); boss(2, "roxas")
		frame(10)
		for _, m in ipairs(msgs) do KH2Sora.BossFxEvents(ents_[m[1]], { m[2] }) end
		for t = 11, 17.5, 1 / hz do frame(t) end
		frame(17.5)
		local s = {}
		for _, d in ipairs(drawn) do s[#s + 1] = d.owner.i .. ":" .. d.elem .. ":" .. d.frame end
		table.sort(s)
		sets[c] = table.concat(s, " ")
	end
	check.eq(#sets[1] > 0, true)
	for c = 2, 4 do check.eq(sets[c], sets[1], "client " .. c) end
end)

check.run("Task 7: every message goes on to the sounds, with kh2sora_feature_fx 0 too", function()
	load()
	local e, got = boss(1, "roxas"), 0
	KH2Sora.BossSndEvents = function(ent, recs) check.eq(ent, e); got = got + #recs end
	KH2Sora.BossFxEvents(e, { rec("bind", 5, 11, { id = 1 }) })
	cv.kh2sora_feature_fx = 0
	KH2Sora.BossFxEvents(e, { rec("voice", 0, 11, { cue = 9, prio = 5 }), rec("bind", 6, 11, { id = 1 }) })
	check.eq(got, 3)
end)

check.run("both files are sent to the clients and loaded after cl_boss and cl_fx", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local init = f:read("*a")
	f:close()
	for _, n in ipairs({ "core/bossfxplay", "core/bossribbon", "core/bossfxload", "cl_bossfx" }) do
		check.eq(init:find('AddCSLuaFile("kh2sora/' .. n .. '.lua")', 1, true) ~= nil, true, n)
	end
	local at = init:find('include("kh2sora/cl_bossfx.lua")', 1, true)
	check.eq(at > init:find('include("kh2sora/cl_fx.lua")', 1, true) and at > init:find('include("kh2sora/cl_boss.lua")', 1, true), true)
end)

-- Data Axel plan Task 10: his burning floor for who did not see it begin. NetworkVar FloorT0 on him = since when (server time), 0 = no fire
local function axel(o) -- -> him; o.without = an element this build lacks
	local el = { [11] = row(true, 120, 90, false, 0, 0), [12] = row(true, 40, 30, false, 0, 0), [14] = row(true, 120, nil, false, 0, 0) }
	for id, r in pairs(o and o.more or {}) do el[id] = r end
	load({ before = function()
		local names = {}
		for id, r in pairs(el) do if id ~= (o and o.without) then names[id] = "bex110." .. id; element(names[id], 2 * r.total) end end
		IDX.packs.bex110, IDX.boss.axel = { file = "bex110.dat" }, { pack = "bex110", el = names }
		GENS.axel = { motions = { [0] = { len = 100, loop_top = 0 } }, fx = { el = el }, scaleparts = { models = { "boss/axel" }, groups = {}, events = {}, soft = {} } }
		present["bex110.dat"], present["models/kh2sora/boss/axel.mdl"] = true, true
	end })
	local e = boss(1, "axel")
	e.nw.FloorT0 = 0
	function e:GetFloorT0() return self.nw.FloorT0 end
	return e
end
local FIRE = "bex110.11 bex110.12"
local function shows(n, a, b, what) check.eq(names(), n, what); if a then check.eq(drawn[1].frame, a, what); check.eq(drawn[2].frame, b, what) end end

check.run("a client that comes late: the fire is 20 s old, no start came: its two loops are drawn, in the ring's middle, at the frame everybody sees", function()
	local e = axel()
	e.nw.FloorT0 = 80
	frame(100); frame(100); shows(FIRE, 120, 40, "1200 GFR old: the steady round's first frame")
	check.near(drawn[1].pos.x, 1000, 1e-6)
	frame(100 + 10 / 60); shows(FIRE, 130, 50); check.eq(count("FX boss spawn"), 2, "started once")
	e.dorm = true; frame(101); e.dorm = nil; frame(102); shows(FIRE, 120, 40, "out of sight and back")
	-- one who did see it start is at the same frame
	local f = axel(); frame(79)
	KH2Sora.BossFxEvents(f, { rec("start", 5, 80, { id = 11 }), rec("start", 6, 80, { id = 12 }) }); f.nw.FloorT0 = 80
	frame(80); frame(100 + 10 / 60); shows(FIRE, 130, 50); check.eq(count("FX boss spawn"), 2, "his two, no more")
end)

check.run("the start comes too, before or after FloorT0: each loop is drawn once in every frame", function()
	for _, first in ipairs({ "var", "event" }) do
		for _, gap in ipairs({ 0, 1, 30 }) do -- frames between the two
			local e = axel(); frame(79)
			local function var() e.nw.FloorT0 = 80 end
			local function event() KH2Sora.BossFxEvents(e, { rec("start", 5, 80, { id = 11 }), rec("start", 6, 80, { id = 12 }) }) end
			local a, b = var, event
			if first == "event" then a, b = event, var end
			a()
			for i = 0, 60 do
				if i == gap then b() end
				frame(80 + i / 60); shows(FIRE, i, i % 80, first .. " first, " .. gap .. " between, frame " .. i)
			end
			-- put out by its own events, FloorT0 a little after them: it does not come back
			KH2Sora.BossFxEvents(e, { rec("fade", 5, 82, { n = 1, free = false }), rec("loop_end", 6, 82) })
			for i = 0, 40 do if i == 3 then e.nw.FloorT0 = 0 end frame(82 + i / 60); check.eq(names(), i < 1 and FIRE or i < 30 and "bex110.12" or "", first .. " " .. gap .. ": out " .. i) end
			frame(90); check.eq(#drawn, 0)
		end
	end
end)

check.run("FloorT0 0: the disc fades over 1 GFR, element 12 plays its end (30 GFR), as his script puts them out; lit again: from its first frame", function()
	local e = axel()
	e.nw.FloorT0 = 80; frame(100); frame(100); check.eq(#drawn, 2)
	e.nw.FloorT0 = 0; frame(101); check.eq(names(), FIRE, "drawn a little behind the server")
	frame(101 + 3 / 60); check.eq(names(), "bex110.12"); frame(101 + 35 / 60); check.eq(#drawn, 0)
	frame(110); check.eq(#drawn, 0)
	e.nw.FloorT0 = 112; frame(111.5); check.eq(#drawn, 0, "not before the drawn time is there")
	frame(112); frame(112 + 7 / 60); shows(FIRE, 7, 7)
	e.nw.FloorT0 = 0; frame(113); e.nw.FloorT0 = 113.1; frame(113.1); frame(113.1 + 5 / 60); shows(FIRE, 5, 5, "lit again at once: only the new one")
end)

check.run("the fight is lost: FloorT0 0 puts out the fire of those who saw it begin too; he goes: at once", function()
	local e = axel(); frame(79)
	KH2Sora.BossFxEvents(e, { rec("start", 5, 80, { id = 11 }), rec("start", 6, 80, { id = 12 }), rec("start", 7, 80, { id = 14 }) }); e.nw.FloorT0 = 80
	frame(85); check.eq(#drawn, 3)
	e.nw.FloorT0 = 0; frame(86); frame(86 + 40 / 60); check.eq(names(), "bex110.14", "nothing else of his")
	for _, late in ipairs({ true, false }) do
		e = axel(); e.nw.FloorT0 = late and 80 or 0; frame(79)
		if not late then KH2Sora.BossFxEvents(e, { rec("start", 5, 80, { id = 11 }) }); e.nw.FloorT0 = 80 end
		frame(85); check.eq(#drawn, 2); e.removed = true; frame(85.1); check.eq(#drawn, 0)
	end
end)

check.run("no floor: an entity without FloorT0, Roxas, a build without one of the two pictures (element 12 only bends the picture): no error, nothing made up", function()
	local e = axel(); e.GetFloorT0 = nil; frame(100); frame(100); check.eq(#drawn, 0)
	e = axel({ without = 12 }); e.nw.FloorT0 = 80; frame(100); frame(100); frame(101); check.eq(names(), "bex110.11"); check.eq(count("FX boss no element"), 1)
	load(); e = boss(1, "roxas"); function e:GetFloorT0() return 80 end; frame(100); frame(100); check.eq(#drawn, 0); check.eq(count("FX boss spawn"), 0)
end)

-- (he cannot be beaten on fire in KH2; here another addon, or a host's command, can end him so)
check.run("beaten while it burns: his end scene stands still for 104 GFR, the fire does not stand in it: gone with its first picture, whoever saw it begin", function()
	for _, late in ipairs({ true, false }) do
		for _, var in ipairs({ 0, 5, 200 }) do -- frames from the blow to FloorT0 0
			local e = axel(); GENS.axel.fx.el[0] = row(true, 240, 180, false, 0, 0); frame(79)
			if not late then KH2Sora.BossFxEvents(e, { rec("start", 5, 80, { id = 11 }), rec("start", 6, 80, { id = 12 }) }) end
			KH2Sora.BossFxEvents(e, { rec("start", 7, 80, { id = 14 }) }); e.nw.FloorT0 = 80
			frame(84); frame(84.9); check.eq(names(), FIRE .. " bex110.14")
			KH2Sora.BossFxEvents(e, { rec("death", 9, 85, { id = 0 }) })
			for g = 0, 300 do
				if g == var then e.nw.FloorT0 = 0 end
				frame(85 + g / 60)
				check.eq(names(), "bex110.14", (late and "late" or "seen") .. ", var " .. var .. ", frame " .. g)
			end
		end
	end
end)

-- Data Axel plan Task 15
local MORE = { [47] = row(false, 140, nil, false, 0, 0), [5] = row(false, 90, nil, false, 0, 0), [6] = row(false, 100, nil, true, 0x4001, 0x241), [17] = row(false, 184, nil, true, 0x4000, 0x243) }
local function columns(h, t, n, id) -- n columns round the ring, 670 cm out, the first towards GMod +x
	local l = {}
	for i = 0, n - 1 do
		local a = 2 * math.pi * i / n
		l[#l + 1] = rec("start", h + i, t, { id = id or 47 }); l[#l + 1] = rec("set_pos", h + i, t, { x = -670 * math.sin(a), y = 0, z = 670 * math.cos(a) })
	end
	return l
end
check.run("columns for 8 fighters: each viewer sees the three next to himself, not to his camera; in Think and in the picture the same", function()
	for i = 0, 7 do
		local e = axel({ more = MORE }); me = fighter(11, e)
		local a = 2 * math.pi * i / 8
		me.x, me.y = 1000 + 600 / K * math.cos(a), 600 / K * math.sin(a)
		eye = { 1000 - 900 * math.cos(a), -900 * math.sin(a), 50, 0 }
		frame(79); KH2Sora.BossFxEvents(e, columns(1, 80, 8)); frame(80.1)
		check.eq(#drawn, 3)
		for _, d in ipairs(drawn) do local c = ((d.pos.x - 1000) * math.cos(a) + d.pos.y * math.sin(a)) * K / 670; check.eq(c > 0.7, true, i .. ": " .. c) end
		me.x = 1000 - 600 / K * math.cos(a); me.y = -600 / K * math.sin(a)
		local was = drawn[1].pos.x; frame(81); check.eq(#drawn, 3, "he goes to the other side: they stay"); check.eq(drawn[1].pos.x, was)
		check.eq(count("full"), 0)
	end
	local e = axel({ more = MORE }); me = nil; frame(79); KH2Sora.BossFxEvents(e, columns(1, 80, 8)); frame(80.1); check.eq(#drawn, 3, "no player yet: no error")
end)

check.run("8 fighters at the wall, columns every half second and hits all over: the floor and the dive are never dropped", function()
	local e = axel({ more = MORE }); me = fighter(11, e); IDX.boss.axel.hit = { [2] = 5 }; frame(79)
	e.nw.FloorT0 = 80
	KH2Sora.BossFxEvents(e, { rec("start", 501, 80, { id = 11 }), rec("start", 502, 80, { id = 12 }) })
	for k = 0, 9 do
		local t, l = 80.5 + k / 2, columns(k * 8 + 1, 80.5 + k / 2, 8)
		if k == 4 then l[#l + 1] = rec("motion", 600, t, { id = 17 }) end
		for i = 1, 24 do l[#l + 1] = rec("hit", 0, t + i / 100, { id = 2, ent = 11, x = i, y = 0, z = 40, yaw = 0 }) end
		KH2Sora.BossFxEvents(e, l); frame(t + 0.3)
		check.eq(names():find(FIRE, 1, true) ~= nil, true, "the floor, round " .. k); check.eq(#drawn <= 64, true)
		if k >= 4 and k < 9 then check.eq(names():find("bex110.17", 1, true) ~= nil, true, "the dive, round " .. k) end
	end
	check.eq(count("id=11 why=full"), 0); check.eq(count("id=17 why=full"), 0); check.eq(count("id=5 why=full") > 0, true, "the test does fill it")
end)

check.run("his floor lies on the ground with all its flat pictures, every element of his; Roxas' do not ask for it", function()
	local e = axel({ more = MORE }); e.nw.FloorT0 = 80; frame(100); frame(100)
	check.eq(elems["bex110.11"].lie, true); check.eq(elems["bex110.12"].lie, true)
	load(); e = boss(1, "roxas"); frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 5, 11, { id = 1 }) }); frame(11.1); check.eq(#drawn, 1); check.eq(elems["bex390.1"].lie, nil)
end)

-- EXE; gen/fxdrive.lua boss.<name>.hit_body = { [EffectOnHit] = element }
check.run("a fighter his fire hits burns: on his middle, he takes it along, one a fighter, for every client; a refused hit too; without the key nothing", function()
	local UP = 85 / K
	local e = axel({ more = MORE }); IDX.boss.axel.hit, IDX.boss.axel.hit_body = { [2] = 5 }, { [2] = 6, [3] = 6, [4] = 6 }
	local a, b = fighter(11, e), fighter(12, e); me = b
	frame(10)
	local function hit(id, ent, t, off) return rec("hit", 0, t, { id = id, ent = ent, x = 3, y = 0, z = 40, yaw = 0, off = off }) end
	KH2Sora.BossFxEvents(e, { hit(2, 11, 11), hit(4, 12, 11), hit(1, 12, 11) })
	frame(11 + 2 / 60); check.eq(names(), "bex110.5 bex110.6 bex110.6")
	local function fires() local t = {}; for _, d in ipairs(drawn) do if d.elem == "bex110.6" then t[#t + 1] = d end end table.sort(t, function(x, y) return x.pos.x < y.pos.x end) return t end
	local f = fires(); check.near(f[1].pos.x, 11, 1e-6); check.near(f[1].pos.z, UP, 1e-6); check.near(f[2].pos.x, 12, 1e-6)
	a.y = 200; frame(11.2); f = fires(); check.near(f[1].pos.y, 200, 1e-6, "with him")
	KH2Sora.BossFxEvents(e, { hit(3, 11, 11.5, true) }); frame(11.5 + 3 / 60); f = fires(); check.eq(#f, 2, "still one each"); check.eq(f[1].frame, 3, "begun anew"); check.eq(f[2].frame, 33)
	a.dorm = true; frame(11.6); check.eq(#fires(), 1); a.dorm = false; frame(11.7); check.eq(#fires(), 2, "back in sight")
	-- the blow that ends the fight
	KH2Sora.BossDrawGone(e); e.removed = true; frame(11.8); check.eq(#fires(), 2, "he goes, they burn on"); a.removed = true; frame(11.9); check.eq(#fires(), 1); frame(14); check.eq(#drawn, 0)
	e = axel({ more = MORE }); fighter(11, e); frame(10); KH2Sora.BossFxEvents(e, { hit(2, 11, 11) }); frame(11.1); check.eq(#drawn, 0, "a build from before")
end)

-- D-BOSS-560: Larxene's shock (element 18) names 0x4009, which was not known here: it hung on his feet
check.run("what a struck fighter's body shows hangs on the middle its bone word names: 0x4001 85 cm up, 0x4009 105, 0x4000 his place", function()
	for word, up in pairs({ [0x4001] = 85, [0x4009] = 105, [0x4000] = 0 }) do
		local r = {} for k, v in pairs(MORE[6]) do r[k] = v end r.bone = word
		local e = axel({ more = { [6] = r } }); IDX.boss.axel.hit_body = { [2] = 6 }
		fighter(11, e); frame(10); KH2Sora.BossFxEvents(e, { rec("hit", 0, 11, { id = 2, ent = 11, x = 3, y = 0, z = 40, yaw = 0 }) })
		frame(11.1); check.eq(#drawn, 1); check.near(drawn[1].pos.z, up / K, 1e-6, "0x" .. string.format("%x", word))
	end
end)

check.run("the heat over the burning floor (element 12, no picture of its own) is before this player's camera, while he is in the ring and it burns", function()
	local e = axel({ more = { [12] = row(true, 40, 30, false, 0, 0x20000) } }); e.nw.FloorT0 = 80; me = fighter(11, e)
	local asked = {}
	KH2Sora.Smear = function(name, t0, where, on) asked[#asked + 1] = { name = name, where = where, on = on } end
	eye = { 1000 + 100, 20, 50, 90 }
	frame(100)
	local s; for _, a in ipairs(asked) do if a.name == "bex110.12" then s = a else check.eq(a.on, nil, "the others are over by themselves") end end
	local pos, axes = s.where(); check.eq(pos.x, 1100); check.eq(pos.z, 50)
	-- a free element's recording: +x = to the left, +y up, +z ahead
	check.near(axes.z.y, 1, 1e-6); check.near(axes.y.z, 1, 1e-6); check.near(axes.x.x, -1, 1e-6); check.eq(s.on(), true)
	eye[1] = 1000 + 700; check.eq((s.where()), nil, "from outside of the ring: not"); eye[1] = 1100
	frame(100.5); e.nw.FloorT0 = 0; frame(101); frame(101 + 40 / 60); check.eq(s.on(), false, "the fire is out")
end)

check.run("D-BOSS-528: the glass of his effects is asked for before his pictures, also when none is drawn, and each picture knows its own", function()
	load()
	local e, order, l = boss(1, "roxas"), {}, nil
	KH2Sora.Smear = function() l = {} return l end
	KH2Sora.GlassRows = function(rows) order[#order + 1] = "glass" .. #rows end
	local draw = KH2Sora.FX.draw; KH2Sora.FX.draw = function(r) order[#order + 1] = "his"; check.eq(r[1].inst.glass, l); draw(r) end
	frame(10); check.eq(table.concat(order, " "), "glass0"); order = {}
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) })
	frame(12); check.eq(table.concat(order, " "), "glass1 his"); check.eq(l.hosted, true)
	KH2Sora.Smear, KH2Sora.GlassRows, KH2Sora.FX.draw = nil, nil, draw
end)

-- D-BOSS-570: KH2 has one list for all (EXE); two lists laid the light of a blow behind the glass over it
check.run("Sora's effects and spells lie among a new boss's by how far they are, whichever hook comes first, once a picture; a published boss's fight keeps two lists", function()
	local ONE = require("kh2sora.core.bossgen").ONE_LIST
	for _, n in ipairs({ "saix", "xaldin", "xigbar", "larxene" }) do check.eq(ONE[n], true, n) end
	for _, n in ipairs({ "roxas", "axel", "sephiroth" }) do check.eq(ONE[n], nil, n) end
	for _, one in ipairs({ true, false }) do
		load() ONE.roxas = one or nil eye = { -200, 0, 100, 0 }
		local e, times, gave = boss(1, "roxas"), {}, {}
		local draw = KH2Sora.FX.draw KH2Sora.FX.draw = function(l) times[#times + 1] = #l draw(l) end
		local function give(who, xs) return function()
			if gave[who] == frameNo then return nil end
			gave[who] = frameNo
			local t = {} for i, x in ipairs(xs) do t[i] = { elem = who .. ".90" .. i, pos = Vector(x, 0, 0), inst = { ord = 50 + i, view = x == 7 or nil } } end
			return t
		end end
		KH2Sora.FxGives = { fx = give("sora", { 50, -100, 7 }), magic = give("spell", { 10 }) }
		frame(10) check.eq(#times, 0, "nothing of his: the others draw their own") check.eq(gave.sora, nil)
		KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) }) frame(12)
		check.eq(table.concat(inOrder, " "), one and "901 901 1 902 903" or "1", "the camera's own last") check.eq(gave.sora == frameNo, one)
		for _, fps in ipairs({ 30, 60, 144 }) do for i = 1, 6 do -- every picture, whoever is first
			now, frameNo, times = now + 1 / fps, frameNo + 1, {} if i % 2 == 0 then KH2Sora.BossFxFirst() end hooks["PostDrawTranslucentRenderables/kh2sora_bossfx"](false, false, false)
			check.eq(#times, 1) check.eq(table.concat(inOrder, " "), one and "901 901 1 902 903" or "1", fps)
		end end
		-- Sora's hook before ours
		local hook_ = hooks["PostDrawTranslucentRenderables/kh2sora_bossfx"]
		frameNo, times = frameNo + 1, {} KH2Sora.BossFxFirst() check.eq(#times, one and 1 or 0) KH2Sora.BossFxFirst() hook_(false, false, false) check.eq(#times, 1, "once")
		check.eq(#inOrder, one and 5 or 1) KH2Sora.BossFxFirst() check.eq(#times, 1, "ours is through")
		frameNo, times = frameNo + 1, {} hook_(false, false, false) check.eq(#times, 1)
		-- a second pass of the same picture, and the water's: as before, without the others'
		hook_(false, false, false) check.eq(#times, 2)
		target = { "_rt_WaterRefraction", 512, 512 } frameNo, times = frameNo + 1, {} KH2Sora.BossFxFirst() check.eq(#times, 0) target = nil
		KH2Sora.FxGives = nil frameNo = frameNo + 1 hook_(false, false, false) check.eq(#inOrder, 1, "nobody gives") KH2Sora.FX.draw = draw
	end
	ONE.roxas = nil
end)

-- D-BOSS-566: Xigbar's 48 / 49, Xaldin's 105: the light stays where the bone was (flag 2, delay 1), the glass of the same element went on with the bone and left out its offset
check.run("the glass of an element stands where its light stands: his bone goes on, his warp takes neither along; the element's own offset is in both", function()
	local r = row(false, 40, nil, true, 120, 7); r.off = { -19, 0, 0 }
	local e, l, where = axel({ more = { [6] = r } }), nil, nil
	KH2Sora.Smear = function(_, _, w) where, l = w, { e = { m = {} } } return l end
	frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 6 }) })
	e:jump(11 + 10 / 60, 0, 0, 300, 90)
	for _, g in ipairs({ 1, 5, 20 }) do
		frame(11 + g / 60); check.eq(#drawn, 1); local d, p, axes = drawn[1], where()
		for _, k in ipairs({ "x", "y", "z" }) do check.near(p[k], d.pos[k], 1e-6, g .. k); check.near(axes.x[k], d.basis.x[k], 1e-6, g .. " axis " .. k) end
	end
	l.e.m = nil; local p = where(); check.eq(math.abs(p.x - drawn[1].pos.x) > 100, true, "an afterimage (Sephiroth's) goes with him as before")
	KH2Sora.Smear = nil
end)

check.run("Task 15, fix round 1: the wall's near side is asked for after all his effects, once a picture, also when he has none; not in the sky and depth passes", function()
	local e = axel({ more = MORE }); local order = {}
	KH2Sora.BossWallNear = function() order[#order + 1] = "near" end
	local draw = KH2Sora.FX.draw; KH2Sora.FX.draw = function(l) order[#order + 1] = "his"; draw(l) end
	frame(79); check.eq(table.concat(order, " "), "near"); order = {}
	e.nw.FloorT0 = 80; frame(100); order = {}; frame(100); check.eq(table.concat(order, " "), "his near"); order = {}
	local hook_ = hooks["PostDrawTranslucentRenderables/kh2sora_bossfx"]
	hook_(true, false, false); hook_(false, true, false); hook_(false, false, true); check.eq(#order, 0)
end)

check.run("an ordinary enemy's effects are not drawn while this screen shows KH2's arena of a boss; the boss's are", function()
	load()
	local e, m = boss(1, "roxas"), boss(2, "roxas")
	m.kh2sora_mob = true
	frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) }); KH2Sora.BossFxEvents(m, { rec("bind", 1, 11, { id = 1 }) })
	frame(12); check.eq(#drawn, 2)
	KH2Sora.ArenaSkip = function() return true end
	frame(12.1); check.eq(#drawn, 1); check.eq(drawn[1].owner, e)
	KH2Sora.ArenaSkip = nil
	frame(12.2); check.eq(#drawn, 2)
end)

check.run("an enemy past the player's own number of effects (cl_mob MobShows) draws none; a boss is never asked", function()
	load()
	local e, m = boss(1, "roxas"), boss(2, "roxas")
	m.kh2sora_mob = true
	frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }) }); KH2Sora.BossFxEvents(m, { rec("bind", 1, 11, { id = 1 }) })
	local is, asked = false, {}
	KH2Sora.MobShows = function(ent) asked[#asked + 1] = ent; return is end
	frame(12); check.eq(#drawn, 1); check.eq(drawn[1].owner, e)
	is = true; frame(12.1); check.eq(#drawn, 2, "he is near again: they go on")
	for _, a in ipairs(asked) do check.eq(a, m) end
	KH2Sora.MobShows = nil
end)

check.run("an enemy that stands still for a duel: its effects do too, and go on from there", function()
	load()
	local m, is = boss(1, "roxas"), false
	m.kh2sora_mob = true
	m.GetNW2Bool = function(_, k, d) if k == "kh2sora_still" then return is end return d end
	frame(10); KH2Sora.BossFxEvents(m, { rec("bind", 1, 11, { id = 1 }) })
	frame(11.1); local at = drawn[1].frame
	is = true; frame(11.2); check.near(drawn[1].frame, at, 1e-6); frame(11.3); check.near(drawn[1].frame, at, 1e-6)
	is = false; frame(11.35); check.near(drawn[1].frame, at + 3, 1e-6)
end)

check.run("he came later: asked for once as soon as he can be shown; what is told then is drawn as old as it is, and what it has already is not begun again", function()
	load(); asks = {}
	local e = boss(1, "roxas"); frame(20); frame(20.1); check.eq(#asks, 1); check.eq(asks[1], 1)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 20.1, { id = 1 }) }); frame(20.2); local at = drawn[1].frame; check.eq(#drawn, 1)
	KH2Sora.BossFxEvents(e, { rec("bind", 1, 20.1, { id = 1 }), rec("bind", 2, 20.1, { id = 1 }) }, true)
	frame(20.2); check.eq(#drawn, 2); check.near(drawn[1].frame, at, 1e-6); check.near(drawn[2].frame, at, 1e-6)
	KH2Sora.BossFxDrop(e); frame(20.3); check.eq(#asks, 2, "a full update: asked again")
end)

-- Sephiroth plan Task 19: black feathers of ours, from his own effects (cl_bossmood.lua BossMoodFeathers)
check.run("feathers: his own element, begun when it is asked for, once, as old as it says, on his bone; in his end scene it stands", function()
	load(); local e = boss(1, "roxas"); frame(10); check.eq(#drawn, 0)
	local give, asked = nil, {}
	KH2Sora.BossMoodFeathers = function(b, t, scene) asked[#asked + 1] = { b, scene }; local g = give; give = nil; if g then return 72, g end end
	frame(11); check.eq(#drawn, 0); check.eq(asked[1][1], e); check.eq(asked[1][2], nil)
	EL[72].bone = 120; give = 11.1; frame(11.1 + 6 / 60); check.eq(names(), "bex390.72"); check.eq(drawn[1].frame, 6); check.eq(drawn[1].pos.z, 121)
	frame(12); check.eq(#drawn, 0, "over by itself")
	-- his end scene, from 13 on: 20 GFR old already, and it stands
	KH2Sora.BossFxEvents(e, { rec("death", 3, 13, { id = 0 }) }); give = 13 - 20 / 60; frame(13.01); check.eq(asked[#asked][2], 13)
	frame(13 + 50 / 60); local d; for _, x in ipairs(drawn) do if x.elem == "bex390.72" then d = x end end; check.eq(d.frame, 20); EL[72].bone = 44
end)

-- org4 lane W: what his script makes (Saix's claymore) has effects of its own file in his pack, and holds of its own
check.run("another body of his: its own effect by the same number, and its hold's effects on the held player", function()
	load({ before = function()
		element("bex390c.1", 60)
		IDX.boss.roxas.kin = { claymore = { el = { [1] = "bex390c.1" }, cap = { [252] = { { 0, 1 } } } } }
		GENS.roxas.kin = { claymore = { motions = { [0] = { len = 100, loop_top = 0 } }, el = { [1] = EL[1] }, captures = {} } }
		present["models/kh2sora/boss/roxas_claymore.mdl"] = true
	end })
	local a, b = boss(1, "roxas"), boss(2, "roxas_claymore")
	b.GetBodyNo = function() return 1 end
	local p = fighter(11, a)
	real(20)
	KH2Sora.BossFxEvents(b, { rec("bind", 1, 20, { id = 1 }) }); real(20.1)
	check.eq(#drawn, 1); check.eq(drawn[1].elem, "bex390c.1")
	KH2Sora.BossFxEvents(b, { rec("kill", 1, 20.1) })
	hold(p, 252, 40, 20.5); p.nw2.kh2sora_capseq = "roxas_claymore_cap252"
	real(20.5); real(20.6)
	local n = 0
	for _, d in ipairs(drawn) do if d.owner == p then n = n + 1; check.eq(d.elem, "bex390c.1") end end
	check.eq(n, 1)
end)

check.run("the rays at the end of Larxene's Merge hang on the camera and are tied to her (flags 0x20061): on the screen of whom she holds, whichever of her bodies has them; an untied one is not (Axel's 12)", function()
	for _, from in ipairs({ 1, 2 }) do
		local e = axel({ more = { [55] = row(false, 60, nil, true, 0, 0x20061), [52] = row(false, 60, nil, false, 0, 0x20000) } })
		local other, far = boss(2, "axel"), boss(3, "axel") other.space = e.space -- (all bodies of a fight have one ring)
		local held, free_ = fighter(11, e), fighter(12, e)
		local by = from == 1 and e or other
		hold(held, 252, 210, 9)
		for _, who in ipairs({ held, free_ }) do me = who
			eye = { 1200, 300, 50, 90 }
			frame(10); KH2Sora.BossFxEvents(by, { rec("bind", 5, 11, { id = 55 }), rec("bind", 6, 11, { id = 52 }) }); KH2Sora.BossFxEvents(far, { rec("bind", 7, 11, { id = 55 }) }); frame(11.2)
			check.eq(names(), who == held and "bex110.55" or "", from)
			if who == held then check.near(drawn[1].pos.x, 1200, 1e-6) check.near(drawn[1].pos.y, 300, 1e-6) eye[1] = 1500 frame(11.3) check.near(drawn[1].pos.x, 1500, 1e-6, "with the camera") end
		end
	end
end)

check.run("the grain in Xigbar's scope hangs on the camera (flag 0x20000, not tied to him: DATA): only on the screen that looks through it (1, 4, 8 fighters)", function()
	for _, n in ipairs({ 1, 4, 8 }) do for id = 1, n do
		local e = axel({ more = { [52] = row(false, 60, nil, false, 0, 0x20000) } })
		for i = 1, n do local p = fighter(10 + i, e); if i == id then me = p end end
		local through = id == n
		KH2Sora.XigbarOnView = function(b) return through and b == e end
		eye = { 1200, 300, 50, 90 }
		frame(10); KH2Sora.BossFxEvents(e, { rec("bind", 5, 11, { id = 52 }) }); frame(11.2)
		check.eq(names(), id == n and "bex110.52" or "")
		if id == n then
			local d = drawn[1]; check.near(d.pos.x, 1200, 1e-6); check.near(d.pos.y, 300, 1e-6); check.near(d.basis.x.x, -1, 1e-6); check.near(d.basis.z.y, 1, 1e-6, "its recording has z ahead (54 cm), as it is not tied")
			eye[1] = 1500; frame(11.3); check.near(drawn[1].pos.x, 1500, 1e-6, "with the camera")
			through = false; frame(11.4); check.eq(names(), "", "his own view again")
		end
		KH2Sora.XigbarOnView = nil
	end end
end)

check.run("D-BOSS-604: the cubes of his arrival lie in a pack of their own; after his finish scene they run at full speed", function()
	load({ before = function()
		local el = { [1] = row(false, 60, nil, false, 0, 0), [250] = row(false, 180, nil, false, 0, 0) }
		element("bex110.1", 60); element("bossscene.0", 180)
		IDX.packs.bex110, IDX.packs.bossscene = { file = "bex110.dat" }, { file = "bossscene.dat" }
		IDX.boss.axel, IDX.pack_of = { pack = "bex110", el = { [1] = "bex110.1", [250] = "bossscene.0" } }, { ["bossscene.0"] = "bossscene", ["bex110.1"] = "bex110" }
		GENS.axel = { motions = { [0] = { len = 100, loop_top = 0 } }, fx = { el = el }, scaleparts = { models = { "boss/axel" }, groups = {}, events = {}, soft = {} } }
		present["bex110.dat"], present["bossscene.dat"], present["models/kh2sora/boss/axel.mdl"] = true, true, true
	end })
	local e = boss(1, "axel")
	frame(10); frame(10.5)
	KH2Sora.BossFxEvents(e, { rec("start_pos", 65535, 11, { id = 250, x = 0, y = 0, z = 0 }) })
	frame(11.5); check.eq(names(), "bossscene.0"); check.eq(drawn[1].frame, 30)
	e.GetFinish = function() return 12 end; frame(12)
	KH2Sora.BossFxEvents(e, { rec("start_pos", 65534, 25, { id = 250, x = 0, y = 0, z = 0 }) })
	frame(25); frame(26); check.eq(names(), "bossscene.0"); check.eq(drawn[1].frame, 60)
end)

check.run("D-BOSS-651: in his farewell nothing of the fight burns on him, for whoever sees him; a boss without one is as before", function()
	for _, with in ipairs({ true, false }) do
		load({ before = function()
			local el = { [1] = row(true, 60, 20, true, 120, 0x281), [250] = row(false, 180, nil, false, 0, 0) }
			element("bex110.1", 60); element("bossscene.0", 180)
			IDX.packs.bex110, IDX.packs.bossscene = { file = "bex110.dat" }, { file = "bossscene.dat" }
			IDX.boss.axel, IDX.pack_of = { pack = "bex110", el = { [0] = "bex110.1", [1] = "bex110.1", [250] = "bossscene.0" } }, { ["bossscene.0"] = "bossscene", ["bex110.1"] = "bex110" }
			el[0] = row(true, 240, 180, true, 120, 581)
			GENS.axel = { motions = { [0] = { len = 100, loop_top = 0 } }, fx = { el = el }, leave = with and require("lib.endcam")("leave") or nil, scaleparts = { models = { "boss/axel" }, groups = {}, events = {}, soft = {} } }
			present["bex110.dat"], present["bossscene.dat"], present["models/kh2sora/boss/axel.mdl"] = true, true, true
		end })
		local e = boss(1, "axel"); local p = fighter(11, e)
		frame(10); frame(10.5)
		KH2Sora.BossFxEvents(e, { rec("bind", 1, 11, { id = 1 }), rec("death", 2, 12, { id = 0 }) })
		frame(12); frame(12 + 570 / 60); check.eq(#drawn, 2, "the finish scene has them")
		KH2Sora.BossFxEvents(e, { rec("start_pos", 65534, 12 + (577 + 40) / 60, { id = 250, x = 0, y = 0, z = 0 }) })
		frame(12 + 578 / 60); check.eq(#drawn, with and 0 or 2)
		frame(12 + 640 / 60); check.eq(#drawn, with and 1 or 3); check.eq(byElem()["bossscene.0"] ~= nil, true, "he goes into the cubes")
	end
end)
