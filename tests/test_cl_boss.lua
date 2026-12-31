-- cl_boss.lua (plan 3 Task 3) under small GMod stubs: the boss posed from the server's motion record on the actor clock,
-- the parts KH2 scales to zero as bodygroups, the soft bone scale, and the stand-in on a PC without his model (Review
-- Focus 2). No KH2 data: a made-up gen table. The real engine: the in-game look (our notes).
local check = require("lib.check")
local Ring = require("lib.bossring") -- his places, as the server sends them

local logs = {}
local now = 100
local cv = { kh2sora_debug_boss = 0, cl_interp = 0.1, cl_interp_ratio = 2, cl_updaterate = 0,
	kh2sora_standin_model = "models/player/kleiner.mdl" }
_G.CreateClientConVar = function() return { GetBool = function() return false end, GetFloat = function() return 0 end, GetString = function() return "" end } end -- plan 3 Task 7: cl_boss.lua's boss test camera
_G.GetConVar = function(n)
	if cv[n] == nil then return nil end
	return { GetBool = function() return cv[n] ~= 0 end, GetFloat = function() return cv[n] end,
		GetInt = function() return cv[n] end, GetString = function() return cv[n] end }
end
_G.CurTime = function() return now end
_G.RealTime = function() return now end
_G.engine = { TickInterval = function() return 0.015 end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.EF_BONEMERGE, _G.RENDERGROUP_OPAQUE = 1, 7
local V = {}
V.__index = V
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = V.__add or function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = V.__sub or function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = V.__mul or function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
V.DistToSqr = V.DistToSqr or function(a, b) return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2 end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local hooks = {}
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.game = { SinglePlayer = function() return true end }

local present = {} -- model paths this PC has
_G.file = { Exists = function(p, where) return where == "GAME" and present[p] == true end }

-- a fake model: sequences by name, bones by name, every call recorded
local function model(path, seqs, bones)
	local m = { path = path, calls = {}, bg = {}, scale = {}, drawn = 0, removed = false }
	function m:GetModel() return self.path end
	function m:LookupSequence(n) return seqs[n] or -1 end
	function m:LookupBone(n) return bones[n] end
	function m:SetSequence(id) self.seq = id end
	function m:ResetSequence(id) self.seq = id end
	function m:GetSequence() return self.seq end
	function m:SetPlaybackRate(r) self.rate = r end
	function m:SetCycle(c) self.cycle = c end
	function m:SequenceDuration() return 1 end
	function m:SetBodygroup(g, v) self.bg[g] = v end
	function m:ManipulateBoneScale(id, v) self.scale[id] = v end
	function m:DrawModel() self.drawn = self.drawn + 1 end
	function m:SetupBones() self.setup = (self.setup or 0) + 1; self.bonesAt = { self.seq, self.cycle, self.pos and self.pos.x } end
	function m:InvalidateBoneCache() self.setup = 0 end
	function m:SetNoDraw() end
	function m:GetMaterials() return {} end
	function m:SetParent(p) self.parent = p end
	function m:AddEffects(e) self.effects = e end
	function m:SetPos(p) self.pos = p end
	function m:SetAngles(a) self.ang = a end
	function m:GetPos() return self.pos or Vector() end
	function m:GetAngles() return self.ang or Angle(0, 0, 0) end
	function m:DrawShadow(b) self.shadow = b end
	function m:SetRenderBounds(a, b) self.bounds = { a, b } end
	function m:SetRenderOrigin(v) self.rorigin = v; self.rset = true end
	function m:SetRenderAngles(a) self.rang = a end -- plan 4 Task 8
	function m:EntIndex() return 90 end
	function m:Remove() self.removed = true end
	return m
end
local SEQS = { p000 = 1, p201 = 2, p000_161 = 3, idle_all_01 = 10, run_all_01 = 11, walk_all = 12 }
local made = {}
_G.ClientsideModel = function(path)
	local c = model(path, SEQS, { b212 = 5 })
	made[#made + 1] = c
	return c
end

-- the made-up gen table (builder/gmod/bossdata.py's fields cl_boss reads)
local GEN = {
	v = 1, name = "roxas", motions = { [0] = { len = 212, loop_top = 0 }, [201] = { len = 266, loop_top = 266 } },
	motion_sets = { [161] = { [0] = { len = 78, loop_top = 18 } } }, captures = {},
	scaleparts = {
		models = { "boss/roxas", "boss/roxas_2" },
		groups = { [1] = { name = "hide1", model = "boss/roxas", part = 1, bodygroup = 1 } },
		events = { [0] = { [0] = { { 1, true } } }, [201] = { [0] = { { 1, true } } } },
		soft = { [201] = { b212 = { min = 0.5, max = 1, frames = { { 60, 61 } }, from = 60, f = { 0.5, 1, 1, 0.5, 1, 1 } },
			b130 = { min = 0.5, max = 1, frames = { { 60, 61 } }, from = 60, f = { 0.7, 1, 1, 0.7, 1, 1 } } } },
		sets = { [161] = { events = { [0] = { [0] = { { 1, false } } } }, soft = {} } },
	},
}
local genReads = 0
local genHere = true
_G.KH2Sora = {
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	GenLoad = { read = function(_, rel, opts)
		check.eq(opts and opts.mine, true, "his own build's file only")
		genReads = genReads + 1
		if genHere and rel == "kh2sora/gen/boss_roxas.lua" then return GEN, "mine", "own" end
		return nil, "missing"
	end },
}

assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()

-- the boss entity: the server's NetworkVars (entities/kh2sora_boss.lua) and the model it set
local function boss(nw)
	local e = model("models/kh2sora/boss/roxas.mdl", SEQS, { b130 = 7 })
	e.nw = nw
	for _, n in ipairs({ "BossName", "MSlot", "MSet", "MStart", "MF0", "MSpeed" }) do
		e["Get" .. n] = function(s) return s.nw[n] end
	end
	return Ring.give(e)
end
local LERP = 0.015 -- the host draws him one tick behind (core/bossclock.lua)

local function count(pat) local n = 0; for _, l in ipairs(logs) do if l:find(pat) then n = n + 1 end end; return n end

check.run("slot change sets the sequence and cycle from the actor clock", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	local e = boss({ BossName = "roxas", MSlot = 201, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	now = 100 + LERP -- drawn time = 100: 1 s after the start = GFR 60
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 2, "p201"); check.eq(e.rate, 0)
	check.near(e.cycle, 60 / 266, 1e-6, "GFR 60 of 266")
	check.eq(e.drawn, 1, "his own model drawn")
	local second = made[#made]
	check.eq(second.path, "models/kh2sora/boss/roxas_2.mdl"); check.eq(second.parent, e); check.eq(second.effects, EF_BONEMERGE)
	check.eq(second.seq, 2, "the second part plays the same sequence"); check.near(second.cycle, 60 / 266, 1e-6)
	check.eq(second.drawn, 1)
	-- soft scale (D-T7-1 as Sora's): b130 is on the body, b212 only on the second part
	check.near(e.scale[7].x, 0.7, 1e-9); check.near(second.scale[5].x, 0.5, 1e-9)
	-- the slot changes: set 2's own p000 (p000_161), from its frame 10 at half speed; the old record still applies until
	-- the drawn time reaches the new start
	e.nw.MSlot, e.nw.MSet, e.nw.MStart, e.nw.MF0, e.nw.MSpeed = 0, 161, 100.05, 10, 0.5
	now = 100.02 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 2, "drawn time before the new start: still p201")
	now = 101.05 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 3, "p000_161")
	check.near(e.cycle, (10 + 30) / 78, 1e-6, "1 s at half speed from GFR 10")
	check.eq(e.scale[7].x, 1, "no soft keys in this slot: the bone reset")
	check.eq(count("^BOSS no model"), 0)
end)

check.run("scalepart event toggles the bodygroup", function()
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 200, MF0 = 0, MSpeed = 1 })
	now = 201 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.bg[1], 0, "set 1 p000: hide1 shown")
	e.nw.MSet, e.nw.MStart = 161, 201.5
	now = 202 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.bg[1], 1, "set 2's own p000: hide1 off (KH2 scales its bones to 0.001)")
	e.nw.MSet, e.nw.MStart = 1, 202.5
	now = 203 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.bg[1], 0, "back")
end)

check.run("D-BOSS-56: Sora has his Keyblades: his hands stay empty in every motion, until the record gives them back", function()
	local e = boss({ BossName = "roxas", MSlot = 201, MSet = 1, MStart = 210, MF0 = 0, MSpeed = 1, MHide = 1 })
	e.GetMHide = function(s) return s.nw.MHide end
	now = 210.5 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.bg[1], 1, "a motion of set 1 (he is thrown up, he lands)")
	e.nw.MSet, e.nw.MSlot, e.nw.MStart, e.nw.MHide = 1, 0, 211, 0
	now = 210.9 + LERP; KH2Sora.BossDraw(e); check.eq(e.bg[1], 1, "not before the drawn time")
	now = 211.2 + LERP; KH2Sora.BossDraw(e); check.eq(e.bg[1], 0, "he took them back")
end)

check.run("parts that a boss's script switches one by one (Xigbar's arms): each its own bodygroup, at the drawn time; all back again", function()
	GEN.scaleparts.parts = { [0] = { { model = "boss/roxas", part = 0, bodygroup = 7 } }, [3] = { { model = "boss/roxas", part = 5, bodygroup = 8 }, { model = "boss/roxas", part = 6, bodygroup = 9 } } }
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 220, MF0 = 0, MSpeed = 1, MHide = 0 })
	e.GetMHide = function(s) return s.nw.MHide end
	now = 220.5 + LERP; KH2Sora.BossDraw(e)
	check.eq(e.bg[7], 0); check.eq(e.bg[8], 0); check.eq(e.bg[9], 0)
	e.nw.MStart, e.nw.MHide = 221, 2 ^ 4
	now = 220.9 + LERP; KH2Sora.BossDraw(e); check.eq(e.bg[8], 0, "not before the drawn time")
	now = 221.2 + LERP; KH2Sora.BossDraw(e); check.eq(e.bg[7], 0); check.eq(e.bg[8], 1); check.eq(e.bg[9], 1)
	e.nw.MStart, e.nw.MHide = 222, 0
	now = 222.2 + LERP; KH2Sora.BossDraw(e); check.eq(e.bg[8], 0); check.eq(e.bg[9], 0)
	GEN.scaleparts.parts = nil
end)

check.run("D-BOSS-55: a weapon of his: from his table, where its player is drawn, or in flight at its own place; hidden: nothing", function()
	present["models/kh2sora/boss/roxas_light.mdl"] = true
	GEN.ally = { light = { motions = { [0] = { len = 300, loop_top = 0 } }, el = { [5] = { loop = true } } } }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	local Pack = require("kh2sora.core.bossclock").pack
	local e = boss({ BossName = "roxas_light", MSlot = 0, MSet = 1, MStart = 220, MF0 = 0, MSpeed = 1, MHide = 0 })
	e.path, e.kh2sora_ally, e.GetMHide = "models/kh2sora/boss/roxas_light.mdl", true, function(s) return s.nw.MHide end
	local owner = { GetPos = function() return Vector(7, 8, 9) end }
	e.GetAllyOf = function() return owner end
	e.GetPN, e.GetPT = function() return 2 end, function() return 220 end
	for i = 0, 15 do
		e["GetPP" .. i] = function() return i == 2 and Vector(100, 0, 50) or Vector(0, 0, 0) end
		e["GetPA" .. i] = function() return i == 2 and Pack(90, true, true, false, 30) or Pack(45, false, false, true, 0) end
	end
	now = 220 + 1 / 60 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.drawn, 1); check.eq(e.seq, 1, "p000 of its own"); check.eq(e.rorigin.x, 7, "never behind him"); check.near(e.rang.y, 45, 0.01)
	owner.IsDormant, e.GetPos = function() return true end, function() return Vector(55, 0, 0) end
	KH2Sora.BossDraw(e); check.eq(e.rorigin.x, 55, "this client does not know where he is (dormant): the weapon's own place, the server's")
	owner.IsDormant, e.drawn = nil, 1
	now = 220 + 2 / 60 + LERP + 1e-4
	KH2Sora.BossDraw(e)
	check.eq(e.rorigin.x, 100); check.near(e.rang.p, 30, 0.1); check.near(e.rang.y, 90, 0.01)
	e.nw.MHide, e.nw.MStart = 1, 220.5
	now = 221
	KH2Sora.BossDraw(e); check.eq(e.drawn, 2, "hidden")
	e.path = "models/kh2sora/boss/other.mdl"
	KH2Sora.BossDraw(e); check.eq(e.drawn, 2, "this PC has no such model: nothing, no stand-in")
	check.eq(select(2, KH2Sora.BossFxTable("roxas_light")).fx.el[5].loop, true)
	check.eq(#KH2Sora.BossList(true), 0); KH2Sora.BossAdd(e); check.eq(KH2Sora.BossList(true)[1], e)
	for _, b in ipairs(KH2Sora.BossList()) do check.eq(b ~= e, true, "no boss: no bar, no lock-on") end
	KH2Sora.BossAllies = nil
	GEN.ally = nil
end)

check.run("no model -> stand-in, one BOSS no model line", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = nil, nil
	present["models/player/kleiner.mdl"] = true
	logs = {}
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))() -- another PC (this one has no build): a fresh client state
	local e = boss({ BossName = "roxas", MSlot = 201, MSet = 1, MStart = 300, MF0 = 0, MSpeed = 1 })
	e.path = "models/kh2sora/boss/roxas.mdl"
	now = 301
	KH2Sora.BossDraw(e)
	KH2Sora.BossDraw(e)
	local e2 = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 300, MF0 = 0, MSpeed = 1 }) -- a second fight later
	KH2Sora.BossDraw(e2)
	check.eq(e.drawn, 0, "never his (ERROR) model"); check.eq(e2.drawn, 0)
	check.eq(e.shadow, false, "no ERROR shadow either")
	local c = made[#made]
	check.eq(c.path, "models/player/kleiner.mdl"); check.eq(c.drawn >= 1, true, "the stand-in is drawn")
	check.eq(count("^BOSS no model"), 1, table.concat(logs, " | "))
	check.eq(logs[1], "BOSS no model models/kh2sora/boss/roxas.mdl on this PC: stand-in models/player/kleiner.mdl")
	KH2Sora.BossDrawGone(e)
	check.eq(made[#made - 1].removed or c.removed, true, "his stand-in goes with him")
end)

check.run("no gen table here (his model but not his motions): stand-in too", function()
	present["models/kh2sora/boss/roxas.mdl"] = true
	genHere = false
	logs = {}
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))() -- a new map: a fresh client state
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 300, MF0 = 0, MSpeed = 1 })
	KH2Sora.BossDraw(e)
	check.eq(e.drawn, 0)
	check.eq(count("^BOSS no model"), 1)
	check.eq(logs[1]:find("gen/boss_roxas.lua", 1, true) ~= nil, true, logs[1])
	genHere = true
end)

check.run("the test boss (a stock model, no gen): drawn as it is", function()
	present["models/player/combine_super_soldier.mdl"] = true
	local e = model("models/player/combine_super_soldier.mdl", {}, {})
	e.GetBossName = function() return "test" end
	for _, n in ipairs({ "MSlot", "MSet", "MStart", "MF0", "MSpeed" }) do e["Get" .. n] = function() return 0 end end
	logs = {}
	KH2Sora.BossDraw(e)
	check.eq(e.drawn, 1); check.eq(#logs, 0)
end)

-- Fix round 1 (review Important 1): two records one KH2 frame apart (a motion start, then KH2's 0 -> 2 step) must not
-- drop the old motion while the drawn time is still before the first new record's start
check.run("two records 1/60 s apart: before the first start the OLD motion is drawn", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	genHere = true
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	local e = boss({ BossName = "roxas", MSlot = 201, MSet = 1, MStart = 400, MF0 = 0, MSpeed = 1 })
	now = 401 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 2, "p201")
	-- the server: slot 0 starts at 402.0 (f0 0), and one frame later sends f0 2
	e.nw.MSlot, e.nw.MStart, e.nw.MF0 = 0, 402, 0
	now = 401.95 + LERP / 2
	KH2Sora.BossDraw(e)
	e.nw.MStart, e.nw.MF0 = 402 + 1 / 60, 2
	now = 401.97 + LERP -- drawn time 401.97: before both new starts
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 2, "still p201")
	check.near(e.cycle, (1.97 * 60) / 266, 1e-6, "p201 at its own clock, not slot 0 held at 0")
	now = 402.005 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 1, "p000 from the first record's start")
	now = 402.5 + LERP
	KH2Sora.BossDraw(e)
	check.near(e.cycle, (2 + (0.5 - 1 / 60) * 60) / 212, 1e-6, "then the second record")
end)

-- Task 7 fix round 1: across a script warp the drawn place must jump, not slide. With kh2sora_debug_boss 1 every drawn
-- frame that moves him more than STEP_LOG u logs "BOSS drawstep d=<u> t=<drawn time>" (one line of the full distance =
-- a snap; several shorter lines = a slide)
check.run("Task 7 fix 1: a drawn step over 24 u logs one drawstep line; small steps none", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	cv.kh2sora_debug_boss = 1
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	logs = {}
	for i, x in ipairs({ 0, 300, 310 }) do
		e:frame(200 + i / 60, x); now = 200 + i / 60 + LERP; KH2Sora.BossDraw(e)
	end
	cv.kh2sora_debug_boss = 0
	check.eq(count("^BOSS drawstep d=300 t="), 1, table.concat(logs, " | "))
	check.eq(count("^BOSS drawstep"), 1)
end)

-- What the user felt (2026-12-21): the engine shows an entity 8 ticks late. His places come one per KH2 frame and the client draws them
-- itself: on the host one tick behind the server, whatever the engine has him at
check.run("he is drawn at the server's own places, one tick behind; the engine's late place and angles are not looked at", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 299, MF0 = 0, MSpeed = 1 })
	KH2Sora.BossAdd(e)
	e.pos, e.ang = Vector(-77, 0, 0), Angle(0, 11, 0)
	local k = 0
	for i = 1, 200 do -- 144 fps, frames sent on the 66 / s ticks
		now = 300 + i / 144
		local tick = math.floor(now / 0.015 + 1e-6) * 0.015
		while 300 + (k + 1) / 60 <= tick + 1 / 60 - 1e-6 do k = k + 1; e:frame(300 + k / 60, k * 10, 0, 0, k * 3) end
		e.pos, e.ang = Vector(-77, 0, 0), Angle(0, 11, 0) -- the engine's, each frame
		KH2Sora.BossDraw(e)
		local g = (now - LERP - 300) * 60
		if g > 1 then
			check.near(e.rorigin.x, g * 10, 1e-6, "frame " .. i); check.near((e.rang.y - g * 3 + 180) % 360, 180, 0.02)
			check.eq(e.pos.x, e.rorigin.x, "the entity too while it is drawn: what asks it gets the same place")
			check.eq(e.bonesAt[3], e.rorigin.x, "his bones set up there, after the pose")
			check.eq(e.bonesAt[2], e.cycle)
			local p, y = KH2Sora.BossPlace(e)
			check.near(p.x, g * 10, 1e-6); check.near((y - g * 3 + 180) % 360, 180, 0.02)
		end
	end
	check.near(now - KH2Sora.BossDrawnTime(), LERP, 1e-9)
	hooks["PostRender/kh2sora_boss_place"]()
	check.eq(e.pos.x, -77, "after the frame the engine has its own again"); check.eq(e.ang.y, 11)
	-- before anything is drawn (shadows, culling), he already stands there
	hooks["PreRender/kh2sora_boss_place"]()
	check.eq(e.pos.x, e.rorigin.x)
	hooks["PostRender/kh2sora_boss_place"]()
	e.removed = true
end)

check.run("another player's client: two snapshots behind; a lost one, he goes on at KH2's speed", function()
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	_G.game = { SinglePlayer = function() return false end }
	_G.LocalPlayer = function() return { IsListenServerHost = function() return false end } end
	cv.cl_updaterate = 66
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 299, MF0 = 0, MSpeed = 1 })
	KH2Sora.BossAdd(e)
	local k, live = 0, e.ring
	local last
	for i = 1, 300 do
		now = 400 + i / 144
		local n = math.floor(now / 0.015 + 1e-6)
		e.ring = live
		while 400 + (k + 1) / 60 <= n * 0.015 + 1 / 60 - 1e-6 do k = k + 1; e:frame(400 + k / 60, k * 10) end
		if n % 40 ~= 0 then local c = {}; for a, b in pairs(live) do c[a] = b end; e.seen = c end -- every 40th is lost
		e.ring = e.seen
		KH2Sora.BossDraw(e)
		if last and i > 20 then check.near(e.rorigin.x - last, 600 / 144, 1e-6, "frame " .. i) end
		last = e.rorigin.x
	end
	check.near(now - KH2Sora.BossDrawnTime(), 0.03, 1e-9)
	_G.game, _G.LocalPlayer, cv.cl_updaterate = { SinglePlayer = function() return true end }, nil, 0
	e.removed = true
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
end)

check.run("reviews I2 / I3: a server that sends every second tick is learned, said in the log and told to the server; the host tells nothing", function()
	local sent = {}
	_G.net = require("lib.netend_stub")({ Receive = function() end, Start = function(n) sent[#sent + 1] = { n } end, WriteUInt = function(v, b) sent[#sent][2] = v; sent[#sent][3] = b end,
		SendToServer = function() sent[#sent].out = now end })
	local host
	for _, h in ipairs({ false, true }) do
		host = h
		_G.game = { SinglePlayer = function() return host end }
		_G.LocalPlayer = function() return { IsListenServerHost = function() return host end } end
		assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
		KH2Sora.Bosses = {}
		cv.cl_updaterate, cv.kh2sora_debug_boss, logs = 66, 1, {}
		local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 399, MF0 = 0, MSpeed = 1 })
		KH2Sora.BossAdd(e)
		local k, live = 0, e.ring
		for i = 1, 144 * 4 do
			now = 400 + i / 144
			local n = math.floor(now / 0.015 + 1e-6)
			e.ring = live
			while 400 + (k + 1) / 60 <= n * 0.015 + 1 / 60 - 1e-6 do k = k + 1; e:frame(400 + k / 60, k * 10) end
			if n % 2 == 0 then local c = {}; for a, b in pairs(live) do c[a] = b end; e.seen = c end
			e.ring = e.seen or live
			KH2Sora.BossDraw(e)
		end
		check.near(now - KH2Sora.BossDrawnTime(), host and 0.015 or 0.06, 1e-9)
		e.removed = true
	end
	check.eq(count("^BOSS clock delay=60.0 base=60.0 set=30.0 late=0 past=0"), 0, "(the second run's log)")
	check.eq(count("^BOSS clock delay=15.0 base=15.0 set=15.0 late=0"), 4, table.concat(logs, " | "):sub(1, 300))
	local last = sent[#sent]
	check.eq(last[1], "kh2sora_boss_lag"); check.eq(last[2], 60); check.eq(last[3], 8); check.eq(last.out < 404.01, true, "the host tells nothing")
	check.eq(#sent < 12, true, "only when it changed, a few times a second at most: " .. #sent)
	_G.net, _G.LocalPlayer, cv.cl_updaterate, cv.kh2sora_debug_boss = nil, nil, 0, 0
	_G.game = { SinglePlayer = function() return true end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
end)

check.run("both parts' bones are set up again after the pose: a shadow or another view may have done it with the last one", function()
	local e = boss({ BossName = "roxas", MSlot = 201, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	now = 100 + LERP; KH2Sora.BossDraw(e)
	local c = made[#made]
	e.setup, c.setup = 5, 5 -- (set up already)
	local at = {}
	c.DrawModel = function(s) at[#at + 1] = s.setup end
	now = now + 0.1; KH2Sora.BossDraw(e)
	check.eq(at[1], 0, "the second part forgets them before it is drawn"); check.eq(e.setup, 1)
end)

check.run("the sync probe tells his place at the mark itself, not a mix of two drawn frames", function()
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 699, MF0 = 0, MSpeed = 1 })
	cv.kh2sora_debug_boss, logs = 1, {}
	for k = 1, 14 do e:frame(699.8 + k / 60, k < 12 and 0 or (k - 12) * 50, 0, 0, 0) end -- he starts on frame 12 = 700.0
	now = 699.95 + LERP; KH2Sora.BossDraw(e)
	now = 700.03 + LERP; KH2Sora.BossDraw(e) -- one long frame over the mark
	cv.kh2sora_debug_boss = 0
	check.eq(count("^ACTOR side=cl .* pos=0%.0,0%.0,0%.0 t=700%.00"), 1, table.concat(logs, " | "))
end)

check.run("Task 7 fix 1 / anim 6: a warp is one step at its own frame, no place in between", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	cv.kh2sora_debug_boss = 1
	logs = {}
	local xs = {}
	for k = -8, 9 do e:frame(300 + k / 60, k < 0 and 5 + k or k < 5 and 500 + k or 900 + k, 0, 0, 0, k == 0 or k == 5) end -- (a second warp, known before the first is drawn)
	for i = -16, 16 do
		now = 300 + i / 120 + 1e-6 + LERP; KH2Sora.BossDraw(e)
		xs[i] = e.rorigin.x
		check.eq(KH2Sora.BossCut(e) == 0, i < 0, "cut at " .. i)
		if i >= 0 then check.near(KH2Sora.BossCut(e), 300 + (i < 10 and 0 or 5 / 60), 1e-6) end -- his ribbons start again at each
	end
	check.near(xs[-3], 3.5, 1e-3, "his own way before it"); check.near(xs[-2], 4, 1e-3); check.near(xs[-1], 4, 1e-3, "held: no way across")
	check.near(xs[0], 500, 1e-3); check.near(xs[1], 500.5, 1e-3, "and on from there")
	check.near(xs[9], 504, 1e-3); check.near(xs[10], 905, 1e-3)
	check.eq(count("^BOSS drawstep d=496 t=300%.0"), 1, table.concat(logs, " | "))
	check.eq(count("^BOSS drawstep"), 2)
	-- fix round 1, M6: what aims at his middle (lock camera, target mark) goes where he is drawn; another entity is left alone
	e.HULL_MIN, e.HULL_MAX, e.kh2sora_boss = Vector(-16, -16, 0), Vector(16, 16, 72), true
	function e:OBBMins() return Vector(-16 + 10, -16, 0 + 100) end -- his body drawn 10 u aside, 100 up (sv_boss.lua's box)
	function e:OBBMaxs() return Vector(16 + 10, 16, 72 + 100) end
	function e:LocalToWorld(v) return Vector(self.pos.x + v.x, self.pos.y + v.y, self.pos.z + v.z) end
	local c = KH2Sora.BossCenter(e)
	check.near(c.x, e.rorigin.x + 10, 1e-9); check.near(c.z, 100 + 72 / 2.54, 1e-6, "KH2's lock-on part, 72 cm up")
	check.eq(KH2Sora.BossCenter({ GetPos = function() error("asked") end }), nil)
	-- where he stood at an earlier time (what began in a long frame), also when that time came over the net as a 32 bit float
	check.near((KH2Sora.BossPlace(e, 300 - 1.001 / 60)).x, 4, 1e-3)
	check.near((KH2Sora.BossPlace(e, 300 - 0.0015)).x, 500, 1e-3, "his frame, not the one before")
	cv.kh2sora_debug_boss = 0
end)

check.run("his HP is that of the frame drawn: the bar falls with his flinch, not before it", function()
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	function e:GetBossHp() return self.hp end
	e.hp = 1000
	e:frame(500, 0); now = 500 + LERP; KH2Sora.BossDraw(e)
	check.eq(KH2Sora.BossHpDrawn(e), 1000)
	e.hp = 900; e:frame(500 + 1 / 60, 0)
	now = 500.01 + LERP; check.eq(KH2Sora.BossHpDrawn(e), 1000, "the hit's frame is not drawn yet")
	now = 500 + 1 / 60 + LERP + 1e-6; check.eq(KH2Sora.BossHpDrawn(e), 900)
	check.eq(KH2Sora.BossHpDrawn({ GetBossHp = function() return 7 end }), 7, "nothing known of him yet")
end)

-- FOUND Lar1: only the body that leads has the HP (sv_boss.lua hpVars), the others' is 0
check.run("another of his bodies leads now: the bar has the HP at once, not the 0 of the frames before; the old one keeps its last while it is still asked", function()
	local a = boss({ BossName = "larxene", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1, BodyNo = 0 })
	local e = boss({ BossName = "larxene", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1, BodyNo = 1 })
	for _, x in ipairs({ a, e }) do function x:GetBossHp() return self.hp end function x:GetBodyNo() return self.no end end
	a.no, a.hp, e.no, e.hp = 0, 800, 1, 0
	for i = 0, 3 do now = 700 + i / 60 + LERP; a:frame(700 + i / 60, 0); e:frame(700 + i / 60, 0); KH2Sora.BossHpDrawn(a); KH2Sora.BossHpDrawn(e) end
	a.no, e.no, e.hp = 1, 0, 790
	for i = 4, 8 do
		a:frame(700 + i / 60, 0); e:frame(700 + i / 60, 0)
		now = 700 + (i - 1) / 60 + LERP; check.eq(KH2Sora.BossHpDrawn(e), 790, "frame " .. i); check.eq(KH2Sora.BossHpDrawn(a), 800)
	end
end)

-- The fighter he holds: the server puts him beside the boss at once, the clients draw both, the white and the camera on one clock
check.run("a hold is shown on the boss's drawn time: before it he waits, after it he is let go; a new one follows on the last", function()
	local b = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	local p = { nw2 = {}, alive = true }
	function p:Alive() return self.alive end
	for _, n in ipairs({ "Int", "Float", "String", "Vector", "Entity" }) do
		p["GetNW2" .. n] = function(s, k, d) local v = s.nw2[k]; if v == nil then return d end return v end
	end
	now = 600
	check.eq(KH2Sora.BossHold(p), nil)
	b:frame(600.01, 0); KH2Sora.BossDraw(b)
	local at = Vector(1, 2, 3)
	p.nw2 = { kh2sora_cap = 253, kh2sora_capseq = "roxas_cap253", kh2sora_caplen = 100, kh2sora_capt = 600.01 - 1 / 60, kh2sora_capon = 600.01, kh2sora_capat = at, kh2sora_boss = b }
	local h, wait = KH2Sora.BossHold(p)
	check.eq(h, nil); check.eq(wait, true)
	now = 600.0101 + LERP
	h = KH2Sora.BossHold(p)
	check.eq(h and h.slot, 253); check.eq(h.seq, "roxas_cap253"); check.eq(h.at, at); check.eq(h.boss, b); check.eq(h.len, 100)
	-- the next one, not all of its values here yet; then complete
	p.nw2.kh2sora_cap = 254
	check.eq(KH2Sora.BossHold(p), h)
	p.nw2.kh2sora_capseq, p.nw2.kh2sora_capt, p.nw2.kh2sora_capon, p.nw2.kh2sora_capat = "roxas_cap254", 601, 601, Vector(9, 9, 9)
	now = 601; check.eq(KH2Sora.BossHold(p).slot, 253)
	check.eq(KH2Sora.BossHold(p).at, at)
	now = 601.0001 + LERP; check.eq(KH2Sora.BossHold(p).slot, 254); check.eq(KH2Sora.BossHold(p).at.x, 9)
	p.nw2.kh2sora_cap, p.nw2.kh2sora_capon = 0, 602
	now = 602; check.eq(KH2Sora.BossHold(p).slot, 254, "still, until the boss lets go on this screen")
	now = 602.0001 + LERP; h, wait = KH2Sora.BossHold(p); check.eq(h, nil); check.eq(wait, nil)
	-- the fight ends, he dies: at once
	p.nw2.kh2sora_cap, p.nw2.kh2sora_capt, p.nw2.kh2sora_capon = 254, 603, 603
	now = 604; check.eq(KH2Sora.BossHold(p).slot, 254)
	p.alive = false; check.eq(KH2Sora.BossHold(p), nil)
	p.alive = true; check.eq(KH2Sora.BossHold(p).slot, 254)
	p.nw2.kh2sora_cap = 0; check.eq(KH2Sora.BossHold(p), nil, "no time of his own for it: at once")
	-- the next hold's place comes later than the rest: never the last one's in between (sv_boss.lua clears it at the end of a hold)
	p.nw2.kh2sora_capat = Vector(0, 0, -1e6)
	p.nw2.kh2sora_cap, p.nw2.kh2sora_capt, p.nw2.kh2sora_capon = 254, 605, 605
	now = 605.1; h = KH2Sora.BossHold(p); check.eq(h.slot, 254); check.eq(h.at, nil)
	p.nw2.kh2sora_capat = Vector(3, 3, 3); check.eq(KH2Sora.BossHold(p).at.x, 3)
end)

-- Data Axel plan Task 9: Overtaker takes Sora up the wall of fire (gen captures[254].root); the others' motions have none in the table
check.run("a hold brings its motion's root from this PC's table, for sh_anim.lua to draw", function()
	local b = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	local root, gen = { x = {}, y = {}, z = {}, yaw = {} }, GEN
	KH2Sora.BossDraw(b)
	for slot, want in pairs({ [254] = root, [255] = false }) do
		local p = { nw2 = {} }
		function p:Alive() return true end
		for _, n in ipairs({ "Int", "Float", "String", "Vector", "Entity" }) do
			p["GetNW2" .. n] = function(s, k, d) local v = s.nw2[k]; if v == nil then return d end return v end
		end
		gen.captures[slot] = { len = 100, root = want or nil }
		now = now + 10; b:frame(now - 1, 0); KH2Sora.BossDraw(b)
		p.nw2 = { kh2sora_cap = slot, kh2sora_capseq = "roxas_cap" .. slot, kh2sora_caplen = 100, kh2sora_capt = now - 1, kh2sora_capon = now - 1, kh2sora_capat = Vector(1, 2, 3), kh2sora_boss = b }
		check.eq(KH2Sora.BossHold(p).root, want or nil)
		-- the boss himself is here later than the hold's values
		p.nw2.kh2sora_capt, p.nw2.kh2sora_capon, p.nw2.kh2sora_boss = now - 0.5, now - 0.5, nil
		local h = KH2Sora.BossHold(p)
		check.eq(h.boss, nil); check.eq(h.root, nil)
		p.nw2.kh2sora_boss = b
		h = KH2Sora.BossHold(p)
		check.eq(h.boss, b); check.eq(h.root, want or nil, "filled in then")
	end
end)

check.run("held by an ordinary enemy (NW2Entity kh2sora_mob): its hold, with its body and its own table's root; a boss goes before it; neither: nobody", function()
	local m = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	m.kh2sora_mob = true
	local other = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	local root, p = { x = {}, y = {}, z = {}, yaw = {} }, { nw2 = {} }
	function p:Alive() return true end
	for _, n in ipairs({ "Int", "Float", "String", "Vector", "Entity" }) do
		p["GetNW2" .. n] = function(s, k, d) local v = s.nw2[k]; if v == nil then return d end return v end
	end
	KH2Sora.BossDraw(m)
	GEN.captures[252] = { len = 100, root = root }
	now = now + 10; m:frame(now - 1, 0); KH2Sora.BossDraw(m)
	p.nw2 = { kh2sora_cap = 252, kh2sora_capseq = "roxas_cap252", kh2sora_caplen = 100, kh2sora_capt = now - 1, kh2sora_capon = now - 1, kh2sora_capat = Vector(1, 2, 3), kh2sora_mob = m }
	local h = KH2Sora.BossHold(p)
	check.eq(h.boss, m); check.eq(h.root, root); check.eq(KH2Sora.BossHolder(p), m)
	p.nw2.kh2sora_boss = other; check.eq(KH2Sora.BossHolder(p), other)
	other.removed = true; check.eq(KH2Sora.BossHolder(p), m, "one that is gone is none")
	m.removed = true; check.eq(KH2Sora.BossHolder(p), nil); check.eq(KH2Sora.BossHolder({ nw2 = {}, GetNW2Entity = function() return NULL end }), nil)
	GEN.captures[252] = nil
end)

check.run("a hold keeps the facing the server told for it; one who turns as he goes is turned between two ticks, the short way", function()
	local b = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	local p = { nw2 = {} }
	function p:Alive() return true end
	for _, n in ipairs({ "Int", "Float", "String", "Vector", "Entity" }) do
		p["GetNW2" .. n] = function(s, k, d) local v = s.nw2[k]; if v == nil then return d end return v end
	end
	local T = now + 20
	now = T; b:frame(T, 0); KH2Sora.BossDraw(b)
	p.nw2 = { kh2sora_cap = 254, kh2sora_capseq = "roxas_cap254", kh2sora_caplen = 100, kh2sora_capt = T - 1 / 60, kh2sora_capon = T, kh2sora_capat = Vector(1, 2, 3), kh2sora_capyaw = 170, kh2sora_boss = b, kh2sora_capwalk = 1 }
	KH2Sora.BossHold(p)
	now = T + 0.015; b:frame(now, 0); KH2Sora.BossDraw(b)
	p.nw2.kh2sora_capyaw = -170 -- (the same place)
	KH2Sora.BossHold(p)
	now = T + LERP + 0.0075
	local h = KH2Sora.BossHold(p)
	check.near(h.yaw, 180, 1.5, "half way over the back"); check.eq(h.at.x, 1)
	now = T + LERP + 0.02; check.eq(KH2Sora.BossHold(p).yaw, -170)
	p.nw2.kh2sora_cap, p.nw2.kh2sora_capon, p.nw2.kh2sora_capyaw = 0, now, 35
	check.eq(KH2Sora.BossHold(p).yaw, -170, "let go on the server, still drawn: the hold's")
end)

-- user, 2026-12-23: Axel was seen in the wall of fire. His script's fade (EXE: into the alpha of all he is drawn with, and his shadow's)
local function fadeRig(name)
	local e = boss({ BossName = name or "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1, FadeT = 0, Fade = 0 })
	e.GetFadeT, e.GetFade = function(s) return s.nw.FadeT end, function(s) return s.nw.Fade end
	KH2Sora.BossList = function(ally) return ally and {} or { e } end
	local R = { e = e, blend = 1, color = true, seen = {}, rt = nil }
	_G.render = { SetBlend = function(a) R.blend = a end, OverrideColorWriteEnable = function(on) R.color = not on end, OverrideDepthEnable = function(on) R.open = on end, GetRenderTarget = function() return R.rt end }
	function R.watch(m)
		m.DrawModel = function() R.seen[#R.seen + 1] = (R.open and "open " or "") .. (R.color and string.format("%.2f", R.blend) or "depth") end
	end
	R.watch(e)
	local make = _G.ClientsideModel
	_G.ClientsideModel = function(p) local c = make(p); R.watch(c); return c end
	function R.at(t, whole)
		now, R.seen = t, {}
		e:frame(t, 0)
		hooks["PreRender/kh2sora_boss_place"]()
		KH2Sora.BossDraw(e, whole)
		check.eq(R.blend, 1); check.eq(R.color, true); check.eq(R.open or false, false)
		return table.concat(R.seen, " ")
	end
	function R.done() _G.ClientsideModel, _G.render, KH2Sora.BossWallBehind = make, nil, nil end
	return R
end
check.run("he fades as his script says: body and second part, his nearest side first; gone = nothing drawn, his bones still set up; his shadow with him", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	local T, list = now + 50, KH2Sora.BossList
	local R = fadeRig()
	check.eq(R.at(T), "1.00 1.00", "never faded"); check.eq(R.e.shadow, nil, "the engine's shadow is not touched")
	R.e.nw.FadeT, R.e.nw.Fade = T + 1, 10 * 2 + 1
	check.eq(R.at(T + 1), "1.00 1.00", "not on this screen yet")
	check.eq(R.at(T + 1 + LERP + 4.9 / 60), "depth depth 0.51 0.51"); check.eq(R.e.shadow, nil)
	check.eq(R.at(T + 1 + LERP + 8 / 60), "depth depth 0.20 0.20"); check.eq(R.e.shadow, false)
	check.eq(R.at(T + 1 + LERP + 10.01 / 60), ""); check.eq(R.at(T + 3), "", "until he comes back")
	check.eq((R.e.setup or 0) > 0, true, "his bones: effects hang on them")
	check.eq(R.at(T + 3, true), "1.00 1.00", "his whole shape when asked (the arena's shadow)")
	R.rt = {}; check.eq(R.at(T + 3), "", "no mirror shows him either"); R.rt = nil
	R.e.nw.FadeT, R.e.nw.Fade = T + 4, 10 * 2
	check.eq(R.at(T + 4), "", "his way back has not begun here"); check.near(KH2Sora.BossAlpha(R.e), 0, 1e-9)
	check.eq(R.at(T + 4 + LERP + 5.1 / 60), "depth depth 0.51 0.51"); check.eq(R.at(T + 4 + LERP + 10.01 / 60), "1.00 1.00"); check.eq(R.e.shadow, true)
	R.done()
	-- who comes later: only the newest one is told
	for code, want in pairs({ [21] = "", [20] = "1.00 1.00" }) do
		R = fadeRig()
		R.e.nw.FadeT, R.e.nw.Fade = T + 9, code
		check.eq(R.at(now + 5), want, "he joins now")
		R.done()
	end
	KH2Sora.BossList = list
end)
check.run("half seen inside the wall of fire he is drawn after it, once, in this picture only; past it before it; the stand-in fades too", function()
	local T, list = now + 50, KH2Sora.BossList
	local R, inside = fadeRig(), true
	KH2Sora.BossWallBehind = function(e, at) check.eq(e, R.e); check.eq(at.x ~= nil, true) return inside end
	R.e.nw.FadeT, R.e.nw.Fade = T, 21
	check.eq(R.at(T + LERP + 5.1 / 60), "", "not yet"); KH2Sora.BossFaded(); check.eq(table.concat(R.seen, " "), "depth depth 0.49 0.49")
	KH2Sora.BossFaded(); check.eq(#R.seen, 4, "once")
	R.at(T + LERP + 6 / 60); R.at(T + LERP + 7 / 60); KH2Sora.BossFaded(); check.eq(table.concat(R.seen, " "), "depth depth 0.30 0.30")
	inside = false; check.eq(R.at(T + LERP + 8 / 60), "open 0.20 open 0.20", "past the wall: before it, and nothing of it is cut out")
	R.done()
	present["models/kh2sora/boss/roxas.mdl"] = nil
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	T = now + 50
	R = fadeRig()
	R.e.nw.FadeT, R.e.nw.Fade = T, 21
	check.eq(R.at(T + LERP + 5.1 / 60), "depth 0.49"); check.eq(R.at(T + 1), "")
	R.done()
	present["models/kh2sora/boss/roxas.mdl"] = true
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	KH2Sora.BossList = list
end)

check.run("the kill feed names him: GMod shows an entity's class there (it said #kh2sora_boss)", function()
	local got = {}
	_G.language = { Add = function(k, v) got[#got + 1] = k .. "=" .. v end }
	_G.GetGlobal2String = function(k, d) return k == "kh2sora_boss_list" and "roxas=Roxas;axel=Axel" or d end
	local b = boss({ BossName = "axel", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	KH2Sora.BossDraw(b); KH2Sora.BossDraw(b)
	check.eq(table.concat(got, ","), "kh2sora_boss=Axel", "once")
	KH2Sora.BossDraw(boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 }))
	check.eq(got[2], "kh2sora_boss=Roxas")
	-- the server's list comes after him: his bare name once, then his real one
	local list = _G.GetGlobal2String
	_G.GetGlobal2String = function(_, d) return d end
	KH2Sora.BossDraw(b); KH2Sora.BossDraw(b)
	check.eq(got[3], "kh2sora_boss=axel"); check.eq(#got, 3)
	_G.GetGlobal2String = list
	KH2Sora.BossDraw(b); KH2Sora.BossDraw(b)
	check.eq(got[4], "kh2sora_boss=Axel"); check.eq(#got, 4)
	_G.language = nil
end)

-- Data Axel plan Task 7b: the script makes the held one go, a new place each tick: drawn on the way between two of them; a placing is a cut
check.run("a held one who goes is drawn between the server's ticks; one who is put somewhere is there at once", function()
	local b = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
	local p = { nw2 = {} }
	function p:Alive() return true end
	for _, n in ipairs({ "Int", "Float", "String", "Vector", "Entity" }) do
		p["GetNW2" .. n] = function(s, k, d) local v = s.nw2[k]; if v == nil then return d end return v end
	end
	local T, STEP = 700, 12 / 2.54
	now = T; b:frame(T, 0); KH2Sora.BossDraw(b)
	p.nw2 = { kh2sora_cap = 252, kh2sora_capseq = "roxas_cap252", kh2sora_caplen = 74, kh2sora_capt = T - 1 / 60, kh2sora_capon = T, kh2sora_capat = Vector(0, 0, 0), kh2sora_boss = b, kh2sora_capwalk = 1 }
	local last, lastz, shown = nil, 0, 0
	for k = 0, 60 do -- five pictures a server tick (0.015 s: engine.TickInterval above)
		now = T + k * 0.003 + 1e-5
		local i = k / 5
		if k > 0 and k % 5 == 0 and i <= 6 then
			b:frame(T + i * 0.015, 0)
			p.nw2.kh2sora_capat = Vector(0, -0.9 * STEP * math.min(i, 5), i == 6 and 100 or 0) -- the last: put 1 m up
		end
		KH2Sora.BossDraw(b)
		local h = KH2Sora.BossHold(p)
		if h then
			local t = now - LERP - T
			check.near(h.at.y, -STEP * 60 * math.max(0, math.min(t, 5 * 0.015)), 0.02, "picture " .. k)
			if last then check.eq(last - h.at.y <= 0.9 * STEP / 5 + 0.02, true, "no jump") end
			check.eq(h.at.z == 0 or h.at.z == 100, true, "put there: not on a way"); check.eq(h.at.z == 100, t >= 6 * 0.015, "picture " .. k)
			last, lastz, shown = h.at.y, h.at.z, shown + 1
		end
	end
	check.eq(shown > 40, true, "drawn: " .. shown); check.eq(lastz, 100)
	-- without the server's word (he is only placed: Roxas) and after a pause every new place is a cut, however near
	for _, c in ipairs({ { nil, 0.015 }, { 1, 0.15 } }) do
		T = T + 5
		now = T; b:frame(T, 0); KH2Sora.BossDraw(b)
		p.nw2.kh2sora_cap = 0; now = now + 1; KH2Sora.BossHold(p); T = now + 1; now = T; b:frame(T, 0); KH2Sora.BossDraw(b)
		p.nw2.kh2sora_cap, p.nw2.kh2sora_capt, p.nw2.kh2sora_capon, p.nw2.kh2sora_capat, p.nw2.kh2sora_capwalk = 252, T - 1 / 60, T, Vector(0, 0, 0), c[1]
		local cuts, mid = 0, 0
		for k = 0, 80 do
			now = T + k * 0.003 + 1e-5
			if k == math.floor(c[2] / 0.003 + 0.5) then b:frame(T + c[2], 0); p.nw2.kh2sora_capat = Vector(0, -2, 0) end
			KH2Sora.BossDraw(b)
			local h = KH2Sora.BossHold(p)
			if h and h.at.y == -2 then cuts = cuts + 1 elseif h and h.at.y ~= 0 then mid = mid + 1 end
		end
		check.eq(mid, 0, "never on the way"); check.eq(cuts > 0, true)
	end
end)

-- Data Axel plan Task 12b: Roxas' Reversal. The take-back's hold ends where both stand; the next one begins 75 cm beside it (KH2's push, in the very frame the hold begins) and
-- then he is pulled 41.5 cm in one GFR, x 0.83 in each further one, while he turns
check.run("Reversal at 144 pictures a second: the push is a cut, from one picture to the next; then every picture is farther on his way, and he turns with it, on servers of 66, 33 and 100 ticks", function()
	-- how far one picture may go: KH2's fastest GFR in 60 / 144 of it; at 33 ticks two GFR come at once and the hold's first place counts from its beginning: a little more
	for _, c in ipairs({ { 0.015, 18.2 }, { 0.03, 22 }, { 0.01, 18.2 } }) do
		local tick, most, interval = c[1], c[2], engine.TickInterval
		engine.TickInterval = function() return tick end
		local b = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1 })
		local p = { nw2 = {} }
		function p:Alive() return true end
		for _, n in ipairs({ "Int", "Float", "String", "Vector", "Entity" }) do
			p["GetNW2" .. n] = function(s, k, d) local v = s.nw2[k]; if v == nil then return d end return v end
		end
		local GFR = 1 / 60
		local T, U = math.ceil((now + 50) / tick) * tick, 1 / 2.54
		local way, yaw = { [0] = 75 }, { [0] = 0 } -- cm, degrees by GFR
		for g = 1, 39 do way[g] = way[g - 1] + (g < 30 and 50 * 0.83 ^ g or 0); yaw[g] = yaw[g - 1] + (g < 30 and 20 * 0.83 ^ g or 0) end
		now = T; b:frame(T, 0); KH2Sora.BossDraw(b)
		p.nw2 = { kh2sora_cap = 256, kh2sora_capseq = "roxas_cap256", kh2sora_caplen = 122, kh2sora_capt = T, kh2sora_capon = T, kh2sora_capat = Vector(0, 0, 0), kh2sora_capyaw = 0, kh2sora_boss = b, kh2sora_capwalk = 0 }
		KH2Sora.BossHold(p)
		local BEFORE = 90 -- GFR in the first hold: a client learns how often this server sends
		local t0 = T + BEFORE * GFR -- the frame in which the second hold begins
		local ran, nextTick, last, lasty, mid, moving, still = 0, T + tick, nil, nil, 0, 0, 0
		for k = 1, 340 do
			now = T + k / 144
			while nextTick <= now do -- the server's tick: every KH2 frame that is due, then the values of the newest one; each stamped a frame ahead (sv_boss.lua think)
				local g = nil
				while T + ran * GFR <= nextTick + 1e-6 do ran = ran + 1; b:frame(T + ran * GFR, 0); g = ran - BEFORE end
				if g and g >= 0 and g <= 39 then
					if p.nw2.kh2sora_cap == 256 then p.nw2.kh2sora_cap, p.nw2.kh2sora_capseq, p.nw2.kh2sora_caplen, p.nw2.kh2sora_capt, p.nw2.kh2sora_capon, p.nw2.kh2sora_capwalk = 252, "roxas_cap252", 40, t0, t0, 1 end
					p.nw2.kh2sora_capat, p.nw2.kh2sora_capyaw = Vector(way[g] * U, 0, 0), yaw[g]
				end
				nextTick = nextTick + tick
			end
			KH2Sora.BossDraw(b)
			local h = KH2Sora.BossHold(p)
			if h then
				local x = h.at.x * 2.54
				if x > 0.01 and x < 74.99 then mid = mid + 1 end
				if last and last >= 74.99 then
					local d, dy = x - last, h.yaw - lasty
					check.eq(d >= -1e-6 and d <= most, true, ("tick %g, picture %d: a jump of %.1f cm at %.0f"):format(tick, k, d, x))
					check.eq(dy >= -1e-6 and dy <= most * 0.4, true, "a jerk of " .. dy .. " degrees")
					if x < 200 then moving = moving + 1; if d < 1 then still = still + 1 end end
				end
				last, lasty = x, h.yaw
			end
		end
		engine.TickInterval = interval
		check.eq(mid, 0, "never on the way of the push"); check.near(last, way[39], 0.1, "to its end"); check.eq(moving >= 8, true, moving); check.eq(still <= 1, true, "tick " .. tick .. ": standing pictures in the fast part: " .. still)
	end
end)

-- plan 4 Task 3 (blend-turn.md A / Fix 2): the record's blend (NetworkVar MBlend) picks the model's fade-in variant
-- (p<slot>_b8 / _b16, builder/gmod/qc.py), on his body and on the second part; the continuation record of the same start
-- keeps it (the fade is not cut short). Review Focus 4: a client with an old build (no _b8 sequences) still draws him,
-- with the plain sequence, and says so once.
local BSEQS = { p000 = 1, p201 = 2, p000_161 = 3, p202 = 4, p202_b8 = 5, p202_b16 = 6, p201_b8 = 7 }
local function bossWith(seqs, nw)
	local e = model("models/kh2sora/boss/roxas.mdl", seqs, { b130 = 7 })
	e.nw = nw
	for _, n in ipairs({ "BossName", "MSlot", "MSet", "MStart", "MF0", "MSpeed", "MBlend" }) do
		e["Get" .. n] = function(s) return s.nw[n] end
	end
	return Ring.give(e)
end
GEN.motions[202] = { len = 100, loop_top = 100 }

check.run("Task 3: a blended start draws p<slot>_b8; the continuation keeps it; a cut draws the plain one", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	genHere = true
	local oldMake = _G.ClientsideModel
	_G.ClientsideModel = function(path)
		local c = model(path, BSEQS, { b212 = 5 }); made[#made + 1] = c; return c
	end
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	logs = {}
	local e = bossWith(BSEQS, { BossName = "roxas", MSlot = 0, MSet = 1, MStart = 500, MF0 = 0, MSpeed = 1, MBlend = 0 })
	now = 501 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 1, "p000 (a cut)")
	local second = made[#made]
	-- 202 starts with blend 8 at 502: held at frame 0 for KH2's 0.1 s, then plays (sv_boss.lua sends two records)
	e.nw.MSlot, e.nw.MStart, e.nw.MF0, e.nw.MSpeed, e.nw.MBlend = 202, 502, 0, 0, 8
	now = 502.05 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 5, "p202_b8: Source fades from the frozen old pose (rate 0)"); check.eq(e.rate, 0)
	check.near(e.cycle, 0, 1e-9, "the new motion held at its start frame")
	check.eq(second.seq, 5, "the second part fades too")
	local sets = 0
	local set0 = e.SetSequence
	e.SetSequence = function(s, id) sets = sets + 1; set0(s, id) end
	e.nw.MStart, e.nw.MF0, e.nw.MSpeed = 502.1, 1, 1 -- the continuation record
	now = 502.2 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 5, "still p202_b8"); check.eq(sets, 0, "no sequence change: the fade runs on")
	check.near(e.cycle, (1 + 6) / 100, 1e-6, "playing from the continuation")
	-- the next motion is a cut: the plain sequence (snap)
	e.nw.MSlot, e.nw.MStart, e.nw.MF0, e.nw.MSpeed, e.nw.MBlend = 201, 503, 1, 1, 0
	now = 503.1 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 2, "p201 (a cut)")
	-- blend 16: _b16
	e.nw.MSlot, e.nw.MStart, e.nw.MF0, e.nw.MSpeed, e.nw.MBlend = 202, 504, 0, 0, 16
	now = 504.05 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 6, "p202_b16")
	check.eq(count("^BOSS no"), 0, table.concat(logs, " | "))
	_G.ClientsideModel = oldMake
end)

check.run("Task 3 (Review Focus 4): an old build with no _b8 sequences draws the plain one, one log line", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	genHere = true
	local OLD = { p000 = 1, p201 = 2, p000_161 = 3, p202 = 4 } -- a model built before the fade variants
	local oldMake = _G.ClientsideModel
	_G.ClientsideModel = function(path)
		local c = model(path, OLD, { b212 = 5 }); made[#made + 1] = c; return c
	end
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	logs = {}
	local e = bossWith(OLD, { BossName = "roxas", MSlot = 202, MSet = 1, MStart = 600, MF0 = 0, MSpeed = 0, MBlend = 8 })
	now = 600.05 + LERP
	KH2Sora.BossDraw(e)
	local second = made[#made]
	check.eq(e.seq, 4, "p202, not nothing"); check.eq(e.drawn, 1, "his model drawn")
	check.eq(second.seq, 4, "the second part too"); check.eq(second.drawn, 1)
	e.nw.MSlot, e.nw.MStart, e.nw.MF0, e.nw.MSpeed, e.nw.MBlend = 201, 601, 0, 0, 16
	now = 601.05 + LERP
	KH2Sora.BossDraw(e); KH2Sora.BossDraw(e)
	check.eq(e.seq, 2, "p201")
	check.eq(count("^BOSS no blend sequences"), 1, table.concat(logs, " | "))
	check.eq(count("^BOSS no sequence"), 0, "not the missing-sequence line")
	_G.ClientsideModel = oldMake
end)

check.run("Task 3: an entity without MBlend (or 0) draws the plain sequence", function()
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	logs = {}
	local e = boss({ BossName = "roxas", MSlot = 201, MSet = 1, MStart = 700, MF0 = 0, MSpeed = 1 })
	now = 700.5 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 2, "p201")
	check.eq(#logs, 0, table.concat(logs, " | "))
end)

check.run("Task 3: a blend with no baked fade of its own (10) draws the nearer one, said once", function()
	local oldMake = _G.ClientsideModel
	_G.ClientsideModel = function(path)
		local c = model(path, BSEQS, { b212 = 5 }); made[#made + 1] = c; return c
	end
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	logs = {}
	local e = bossWith(BSEQS, { BossName = "roxas", MSlot = 202, MSet = 1, MStart = 800, MF0 = 0, MSpeed = 0, MBlend = 10 })
	now = 800.05 + LERP
	KH2Sora.BossDraw(e); KH2Sora.BossDraw(e)
	check.eq(e.seq, 5, "p202_b8")
	check.eq(count("^BOSS blend 10 drawn as p202_b8"), 1, table.concat(logs, " | "))
	_G.ClientsideModel = oldMake
end)

-- Anim fix 6: a blended start on a warp (his 206 / 212): KH2 fades the pose and jumps only the place (EXE blends
-- the bones inside his own matrix). Both parts draw the fade-in variant, whatever effects the entity has.
_G.EF_NOINTERP = 8
check.run("anim 6: a blended start on a warp fades on BOTH parts and keeps its variant; only the place jumps", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	genHere = true
	local oldMake = _G.ClientsideModel
	_G.ClientsideModel = function(path)
		local c = model(path, BSEQS, { b212 = 5 }); made[#made + 1] = c; return c
	end
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	local e = bossWith(BSEQS, { BossName = "roxas", MSlot = 0, MSet = 1, MStart = 900, MF0 = 0, MSpeed = 1, MBlend = 0 })
	now = 901 + LERP
	KH2Sora.BossDraw(e)
	local second = made[#made]
	e.nw.MSlot, e.nw.MStart, e.nw.MF0, e.nw.MSpeed, e.nw.MBlend = 202, 902, 0, 0, 8
	e:frame(902 - 1 / 60, 5); e:frame(902, 500, 0, 0, 0, true)
	now = 902 - 0.01 + LERP; KH2Sora.BossDraw(e)
	check.eq(e.seq, 1, "the frame before: the old motion"); check.eq(e.rorigin.x, 5, "at the old place")
	for _, dt in ipairs({ 0.001, 0.02, 0.05 }) do
		now = 902 + dt + LERP; KH2Sora.BossDraw(e)
		check.eq(e.seq, 5, "p202_b8 at " .. dt); check.eq(second.seq, 5, "the second part too")
		check.eq(e.rate, 0); check.eq(e.rorigin.x, 500)
	end
	e.nw.MStart, e.nw.MF0, e.nw.MSpeed = 902.1, 1, 1
	now = 902.2 + LERP; KH2Sora.BossDraw(e)
	check.eq(e.seq, 5, "the continuation"); check.eq(second.seq, 5)
	_G.ClientsideModel = oldMake
end)

check.run("Task 3 fix 1 (minor 5): an odd blend on an old build logs only the fallback line", function()
	local OLD = { p000 = 1, p201 = 2, p000_161 = 3, p202 = 4 }
	local oldMake = _G.ClientsideModel
	_G.ClientsideModel = function(path)
		local c = model(path, OLD, { b212 = 5 }); made[#made + 1] = c; return c
	end
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	logs = {}
	local e = bossWith(OLD, { BossName = "roxas", MSlot = 202, MSet = 1, MStart = 1000, MF0 = 0, MSpeed = 0, MBlend = 10 })
	now = 1000.05 + LERP
	KH2Sora.BossDraw(e)
	check.eq(e.seq, 4)
	check.eq(#logs, 1, table.concat(logs, " | "))
	_G.ClientsideModel = oldMake
end)

-- plan 4 Task 8 (blend-turn.md B / Fix 3b): a set_dir snap (KH2: instant, on the frame of the pose cut) comes as a mark on its
-- frame: the old facing until the drawn time reaches it, then the new one. Debug: "BOSS drawturn d=<deg> t=<drawn time>" for a drawn
-- yaw step over 24 deg (one line of the whole snap = a snap; several = a spin).
check.run("Task 8: a 170 deg set_dir snap, a warp and the pose cut of one KH2 frame are drawn on the same drawn frame", function()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, true
	genHere = true
	local oldMake = _G.ClientsideModel
	_G.ClientsideModel = function(path)
		local c = model(path, BSEQS, { b212 = 5 }); made[#made + 1] = c; return c
	end
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	local e = bossWith(BSEQS, { BossName = "roxas", MSlot = 0, MSet = 1, MStart = 40000, MF0 = 0, MSpeed = 1, MBlend = 0 })
	for k = -60, 0 do e:frame(40002 + k / 60, k == 0 and 700 or 0, 0, 0, k == 0 and 170 or 0, k == 0, k == 0) end
	now = 40001.5 + LERP; KH2Sora.BossDraw(e)
	-- (the record's own time is a 32 bit float: 1.6 ms off here; it belongs to that frame all the same)
	e.nw.MSlot, e.nw.MStart, e.nw.MF0, e.nw.MSpeed = 202, 40002.0016, 0, 1
	cv.kh2sora_debug_boss = 1
	logs = {}
	for k = 1, 9 do e:frame(40002 + k / 60, 700, 0, 0, 170 + 8 * k) end
	for i = -30, 60 do
		now = 40002 + i / 1000 + 1e-5 + LERP
		KH2Sora.BossDraw(e)
		check.eq(e.seq, i < 0 and 1 or 4, "pose at " .. i); check.eq(e.rorigin.x, i < 0 and 0 or 700, "place at " .. i)
		if i < 0 then check.eq(e.rang.y, 0) else check.near(e.rang.y, 170 + 8 * i / 1000 * 60, 0.02, "turn_dir goes on smoothly, at " .. i) end
	end
	cv.kh2sora_debug_boss = 0
	check.eq(count("^BOSS drawturn d=170 t=40002%.0"), 1, "one drawn step of the whole snap: " .. table.concat(logs, " | "))
	check.eq(count("^BOSS drawturn"), 1, "no yaw in between")
	_G.ClientsideModel = oldMake
end)

check.run("Task 8: the snap test is > 24 deg in one KH2 frame (over his fastest turn, 22.5 deg a frame), wrapped", function()
	local BD = require("kh2sora.core.bossdraw")
	check.eq(BD.yaw_snap(0, 8), false, "a turn_dir step")
	check.eq(BD.yaw_snap(0, 22.5), false, "his own rate x 2")
	check.eq(BD.yaw_snap(0, 24.5), true)
	check.eq(BD.yaw_snap(175, -175), false, "10 deg across the wrap")
	check.eq(BD.yaw_snap(0, 170), true)
	check.eq(BD.yaw_snap(-90, 90), true)
end)

check.run("what his first spawn would read (sh_bosswarm.lua): his table once, then the models there are; no list yet = nil; no table = asked again", function()
	local old, list, got = { _G.GetGlobal2String, _G.util }, "", {}
	_G.GetGlobal2String = function() return list end
	_G.util = { PrecacheModel = function(m) got[#got + 1] = m end }
	check.eq(KH2Sora.BossWarmSteps(), nil)
	list = "nobody=No Body"
	local s = KH2Sora.BossWarmSteps(); check.eq(#s, 1)
	local n = genReads; s[1][2](); s[1][2](); check.eq(genReads - n, 2); check.eq(#s, 1)
	list = "roxas=Roxas"
	local had = { present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] }
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = true, nil
	s = KH2Sora.BossWarmSteps(); check.eq(s[1][1], "gen roxas"); s[1][2]()
	check.eq(#s, 2, "only what is there"); s[2][2](); check.eq(table.concat(got, " "), "models/kh2sora/boss/roxas.mdl")
	n = genReads; KH2Sora.BossFxTable("roxas"); check.eq(genReads, n, "not read again")
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_2.mdl"] = had[1], had[2]
	_G.GetGlobal2String, _G.util = old[1], old[2]
end)

check.run("Axel on a PC without him: the stand-in, one line; a hit's spark and the bullets find no balls of his (no hurt row), no error", function()
	present["models/player/kleiner.mdl"] = true
	local FX, FN = KH2Sora.FX, _G.FrameNumber
	KH2Sora.FX, _G.FrameNumber = { bone_basis = function() error("no bone of his is asked") end }, _G.FrameNumber or function() return 1 end
	logs = {}
	local e = boss({ BossName = "axel", MSlot = 0, MSet = 1, MStart = 300, MF0 = 0, MSpeed = 1 })
	e.path = "models/kh2sora/boss/axel.mdl"
	now = 301
	KH2Sora.BossDraw(e); KH2Sora.BossDraw(e)
	check.eq(e.drawn, 0); check.eq(made[#made].path, "models/player/kleiner.mdl"); check.eq(made[#made].drawn >= 1, true)
	check.eq(count("^BOSS no model models/kh2sora/boss/axel.mdl"), 1, table.concat(logs, " | "))
	local t = { ent = e, r = 9 }
	check.eq(KH2Sora.BossTarget(t, function(v) return v end), t); check.eq(t.balls, nil, "his box")
	for ball = 0, 5 do check.eq(KH2Sora.BossContact(e, Vector(-40, 0, 40), ball), nil) end
	KH2Sora.BossDrawGone(e)
	KH2Sora.FX, _G.FrameNumber = FX, FN
end)

check.run("an ordinary enemy is drawn, but is on no list of the bosses", function()
	local woke = 0
	KH2Sora.ArenaWake = function() woke = woke + 1 end
	local b, m = { kh2sora_boss = true }, { kh2sora_boss = true, kh2sora_mob = true }
	KH2Sora.BossAdd(m); check.eq(woke, 0, "no glass platform for it")
	KH2Sora.BossAdd(b); KH2Sora.BossAdd(m)
	local function n(l, e) local k = 0; for _, x in ipairs(l) do if x == e then k = k + 1 end end; return k end
	check.eq(n(KH2Sora.BossList(), m), 0); check.eq(n(KH2Sora.BossList(), b), 1)
	check.eq(n(KH2Sora.BossAll(), m), 1); check.eq(n(KH2Sora.BossAll(), b), 1)
	m.removed, b.removed = true, true
	check.eq(n(KH2Sora.BossAll(), m) + n(KH2Sora.BossAll(), b), 0)
	KH2Sora.ArenaWake = nil
end)

check.run("an enemy whose places come every 4th frame is drawn 3 frames later, on a straight line, never waiting", function()
	local FN = _G.FrameNumber
	local list, fr = KH2Sora.BossAll, 0
	_G.FrameNumber = function() fr = fr + 1; return fr end
	local BC = require("kh2sora.core.bossclock")
	local e, s, ps = boss({ BossName = "shadow", MSlot = 0, MSet = 1, MStart = 500, MF0 = 0, MSpeed = 1 }), BC.sender(), 0
	Ring.give(e)
	e.GetPStep = function() return ps end
	KH2Sora.BossAll = function() return { e } end
	s.step = 4
	local last
	for f = 1, 120 do
		now = 500 + f / 60
		if BC.due(s) then local n, i = BC.put(s, now); e.ring.PN, e.ring.PT, e.ring["PP" .. i], ps = n, s.t0, Vector(f, 0, 0), BC.pstep(s) end
		local x = KH2Sora.BossPlace(e).x
		if last and f > 20 then check.near(x - last, 1, 0.02, "frame " .. f) end
		last = x
	end
	KH2Sora.BossAll, _G.FrameNumber = list, FN
end)

-- org4 lane W: a boss of several bodies (sv_bosskin.lua)
local function kinWorld()
	GEN.kin = { claymore = { id = 2556, motions = { [3] = { len = 60, loop_top = 60 } }, el = { [5] = { loop = true } }, captures = { [252] = { len = 80, loop_top = 80, root = { from = 0 } } } } }
	KH2Sora.Bosses, KH2Sora.BossFxEvents = {}, nil
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_boss.lua"))()
	present["models/kh2sora/boss/roxas.mdl"], present["models/kh2sora/boss/roxas_claymore.mdl"] = true, true
	local function body(i, name, no, x)
		local e = boss({ BossName = name, MSlot = name == "roxas" and 0 or 3, MSet = 1, MStart = 1, MF0 = 0, MSpeed = 1 })
		e.path, e.kh2sora_boss, e.pos = "models/kh2sora/boss/" .. name .. ".mdl", true, Vector(x or 0, 0, 0)
		e.EntIndex, e.GetBodyNo, e.IsDormant = function() return i end, function() return no end, function() return false end
		e.GetRingX, e.GetRingY, e.GetRingR = function() return 5 end, function() return 6 end, function() return 900 end
		return e
	end
	return body
end

check.run("what his script makes is drawn from its row in his table, in its own motions; the kill feed keeps his name", function()
	local body = kinWorld()
	SEQS.p003 = 7
	local fed = {}
	_G.language, _G.GetGlobal2String = { Add = function(_, l) fed[#fed + 1] = l end }, function() return "roxas=Roxas" end
	local a, b = body(200, "roxas", 0), body(201, "roxas_claymore", 1)
	now = 2; KH2Sora.BossDraw(a); KH2Sora.BossDraw(b); KH2Sora.BossDraw(a)
	check.eq(b.drawn, 1); check.eq(b.seq, 7); check.eq(KH2Sora.BossFxTable("roxas_claymore").el[5].loop, true)
	check.eq(table.concat(fed, " "), "Roxas"); check.eq(KH2Sora.BossFxTable("roxas_hammer"), nil)
	_G.language, _G.GetGlobal2String = nil, nil
end)

check.run("a hold of another body's: the root of that one's motion", function()
	local body = kinWorld()
	local a = body(200, "roxas", 0)
	local p = { Alive = function() return true end }
	now = 50
	p.nw2 = { kh2sora_cap = 252, kh2sora_capseq = "roxas_claymore_cap252", kh2sora_caplen = 80, kh2sora_capt = 49, kh2sora_capon = 49, kh2sora_capat = Vector(1, 2, 3), kh2sora_boss = a }
	for _, n in ipairs({ "Int", "Float", "String", "Vector", "Entity" }) do p["GetNW2" .. n] = function(s, k, d) local v = s.nw2[k]; if v == nil then return d end return v end end
	local h = KH2Sora.BossHold(p)
	check.eq(h.root, GEN.kin.claymore.captures[252].root); check.eq(h.boss, a)
end)

check.run("the first events of a new body wait for it and for its name, in their order, 1 s at most; a boss alone: as before", function()
	local body = kinWorld()
	local real, got, here = _G.Entity, {}, {}
	_G.Entity = function(i) return here[i] end
	KH2Sora.BossFxEvents = function(e, recs, late) got[#got + 1] = e:GetBossName() .. recs[1] .. tostring(late) end
	local think = hooks["Think/kh2sora_boss_early"]
	now = 10; check.eq(KH2Sora.BossFxEarly(200, { "x" }), false, "nobody here")
	local a = body(200, "roxas", 0); here[200] = a; KH2Sora.BossAdd(a)
	check.eq(KH2Sora.BossFxEarly(200, { "x" }), false, "known")
	a.nw.BossName = ""; check.eq(KH2Sora.BossFxEarly(200, { "x" }), false, "alone, no name yet: as before"); a.nw.BossName = "roxas"
	check.eq(KH2Sora.BossFxEarly(201, { "a" }), true); think()
	local b = body(201, "", 1); here[201] = b; KH2Sora.BossAdd(b)
	check.eq(KH2Sora.BossFxEarly(201, { "b" }, true), true); think(); check.eq(#got, 0)
	b.nw.BossName = "roxas"
	check.eq(KH2Sora.BossFxEarly(201, { "c" }), true, "behind those that wait"); think()
	check.eq(table.concat(got, " "), "roxasanil roxasbtrue roxascnil"); check.eq(KH2Sora.BossFxEarly(201, { "d" }), false)
	check.eq(KH2Sora.BossFxEarly(202, { "e" }), true); now = 11.1; think()
	here[202] = body(202, "roxas", 2); think(); check.eq(#got, 3, "too old")
	_G.Entity, KH2Sora.BossFxEvents = real, nil
end)

check.run("a blow's spark: on the body it met, not on the one who leads", function()
	local body = kinWorld()
	local a, b = body(200, "roxas", 0, 0), body(201, "roxas", 1, 100)
	KH2Sora.BossAdd(a); check.eq(KH2Sora.BossStruck(a, Vector(0, 0, 0), Vector(100, 0, 0)), a, "alone")
	KH2Sora.BossAdd(b)
	check.eq(KH2Sora.BossStruck(a, Vector(-20, 0, 40), Vector(85, 0, 40)), b); check.eq(KH2Sora.BossStruck(a, Vector(20, 0, 40), Vector(10, 0, 40)), a)
	KH2Sora.Bosses, GEN.kin = {}, nil
end)

-- D-BOSS-508: the parts KH2's glow takes (their material ends in _lit)
check.run("what glows of him is drawn alone for the glow, with every material as it was after it; twice as light only where no glow is made", function()
	local frame_, vals, had = 7, {}, { _G.FrameNumber, _G.Material }
	_G.FrameNumber = function() return frame_ end
	_G.Material = function(n) return { IsError = function() return false end, GetVector = function() return vals[n] or Vector(2, 2, 2) end, SetVector = function(_, k, v) check.eq(k, "$color2") vals[n] = v end } end
	local e = boss({ BossName = "roxas", MSlot = 0, MSet = 1, MStart = 99, MF0 = 0, MSpeed = 1, FadeT = 0, Fade = 0 })
	local sub, seen = { [0] = "!face" }, nil
	function e:GetMaterials() return { "m/skin", "m/blade_lit", "m/coat" } end
	function e:GetSubMaterial(i) return sub[i] or "" end
	function e:SetSubMaterial(i, n) sub[i] = n end
	now = 101 check.eq(KH2Sora.BossMarks(), false, "not drawn yet") KH2Sora.BossDraw(e)
	local draw = e.DrawModel
	function e:DrawModel() seen = tostring(sub[0]) .. " " .. tostring(sub[1]) .. " " .. tostring(sub[2]) draw(self) end
	check.eq(KH2Sora.BossMarks(), true) check.eq(seen, "!kh2sora_nobody nil !kh2sora_nobody")
	check.eq(sub[0], "!face") check.eq(sub[1], nil) check.eq(sub[2], nil)
	check.eq(vals["m/blade_lit"], nil) KH2Sora.BossGlow(true) check.eq(vals["m/blade_lit"].x, 1) KH2Sora.BossGlow(false) check.eq(vals["m/blade_lit"].x, 2)
	frame_ = 8 check.eq(KH2Sora.BossMarks(), false, "not in this picture") KH2Sora.BossDraw(e) check.eq(KH2Sora.BossMarks(), true)
	local alpha = KH2Sora.BossAlpha KH2Sora.BossAlpha = function() return 0.9 end check.eq(KH2Sora.BossMarks(), false, "fading: 130 x 0.9 is under 128") KH2Sora.BossAlpha = alpha
	local keep = _G.render _G.render = setmetatable({}, { __index = function(_, k) error("the marks leave the exposure to the glow (D-BOSS-504): " .. k) end })
	KH2Sora.BossGlow(true) check.eq(KH2Sora.BossMarks(), true) KH2Sora.BossGlow(false) _G.render = keep
	e.GetMaterials = function() return { "m/skin" } end e.path = "other.mdl" check.eq(KH2Sora.BossMarks(), false, "none of his glows")
	_G.FrameNumber, _G.Material = had[1], had[2]
end)
