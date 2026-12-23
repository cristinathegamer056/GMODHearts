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
	motion_sets = { [161] = { [0] = { len = 78, loop_top = 18 } } },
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
