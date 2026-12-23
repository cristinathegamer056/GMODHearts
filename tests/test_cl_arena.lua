-- cl_arena.lua (D-BOSS-97) under small GMod stubs: who sees the glass, the order of the drawing, and that every end gives the map back.
local check = require("lib.check")
local hooks, logs, now, rt, made, dead, mats, order = {}, {}, 100, nil, 0, 0, {}, {}
local function did(s) order[#order + 1] = s end
local function mt() return setmetatable({}, { __index = function() return function() end end }) end
_G.Vector = function(x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end
_G.Angle, _G.Color, _G.color_white, _G.Matrix = function() return {} end, function() return {} end, {}, mt
local clock, pieceMs, frameMs = 0, 0, 7
_G.SysTime, _G.MATERIAL_FOG_NONE = function() return clock end, 0
_G.RealFrameTime = function() return frameMs / 1000 end
_G.CurTime, _G.RealTime, _G.EyePos = function() return now end, function() return now end, function() return Vector(0, 0, 90) end
_G.ScrW, _G.ScrH = function() return 1280 end, function() return 720 end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end, Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local cvar = true
_G.CreateClientConVar = function(n, d, save) check.eq(n .. d .. tostring(save), "kh2sora_boss_arena1true") return { GetBool = function() return cvar end } end
local badMat, failDraw, failMesh = nil, nil, nil
local near = {}
_G.Material = function(n) clock = clock + pieceMs / 1000 mats[#mats + 1] = n return { n = n, IsError = function() return n == badMat end, SetVector = function() end, SetMatrix = function() end } end
_G.CreateMaterial = function(n) return { n = n } end
_G.Mesh = function(m) made = made + 1
	return { BuildFromTriangles = function(_, t) assert(#t > 0 and #t % 3 == 0) end, Draw = function() if m.n == failMesh then error("no mesh") end did(m.n) end, IsValid = function() return true end, Destroy = function() dead = dead + 1 end } end
_G.mesh = mt()
local pushed = 0
_G.cam = setmetatable({ PushModelMatrix = function() pushed = pushed + 1 end, PopModelMatrix = function() pushed = pushed - 1 end }, { __index = function() return function() end end })
_G.surface = { SetDrawColor = function(_, _, _, a) did("black" .. a) end, DrawRect = function() end }
local even, tone, fog = false, 7, 1
_G.render = setmetatable({ GetRenderTarget = function() return rt end, Clear = function() did("clear") end, ClearDepth = function() did("depth") end,
	SuppressEngineLighting = function(v) even = v end, GetToneMappingScaleLinear = function() return 7 end, SetToneMappingScaleLinear = function(v) tone = v end,
	GetFogMode = function() return 1 end, FogMode = function(v) fog = v end },
	{ __index = function() return function() end end })
_G.util = { TraceLine = function() return { Hit = true, HitPos = Vector(0, 0, 0) } end }
_G.MASK_SOLID_BRUSHONLY, _G.MATERIAL_TRIANGLES = 1, 0
local beam
_G.ents = { FindByClass = function(c) return c == "beam" and { beam } or {} end, FindInSphere = function() return near end }

local function ent(o)
	o.nw = o.nw or {}
	o.GetNW2Float = function(s, k, d) return s.nw[k] or d end
	o.GetRingYaw = function(s) return s.yaw or 0 end
	o.GetPos = function() return Vector(0, 0, 0) end
	o.GetNoDraw = function(s) return s.nodraw == true end
	o.SetNoDraw = function(s, v) s.nodraw = v end
	o.IsPlayer = function() return o.player == true end
	return o
end
local wep = ent({ DrawWorldModel = function() did("weapon") end })
local me = ent({ player = true, GetActiveWeapon = function() return wep end })
function me:DrawModel() if failDraw then error("boom") end assert(even and fog == 0) did("me") end
_G.LocalPlayer = function() return me end
local boss, scene, down, bosses, reads, tbl = nil, nil, 0, {}, 0, nil
local wall
local function full()
	local tri = { 0, 1, 0, 0, 0, 255, 255, 1, 1, 0, 0, 0, 255, 255, 0, 1, 1, 0, 0, 255, 255 }
	return { v = 1, roxas = { glass = "glass", r = 1250, source = "pc", glow = { mat = "glow", r = 1320, strength = 0.5 },
		clouds = { { mat = "cloud", solid = true, u = 0.1, v = 0, tris = tri } }, wall = wall and { { mat = "wall", solid = true, u = 0, v = 0, tris = tri } } or nil } }
end
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, BossList = function() return bosses end,
	BossOf = function(p) return IsValid(boss) and p.fights and boss or nil end, BossRing = function() return { x = 0, y = 0, z = 0, r = 500 } end,
	BossScene = function(p) return p == me and scene or nil end, DownT0 = function(p) return p == me and down or 0 end,
	GenLoad = { when = function(_, rel, o, fn) reads = reads + 1 check.eq(rel, "kh2sora/gen/arena.lua") check.eq(o.mine, true) fn(tbl) end } }

local function load()
	hooks, logs, made, dead, mats, order, reads = {}, {}, 0, 0, {}, {}, 0
	boss, scene, down, bosses, cvar, badMat, failDraw, rt, me.fights, me.nw = nil, nil, 0, {}, true, nil, nil, nil, false, {}
	failMesh, pushed, near, pieceMs, frameMs = nil, 0, {}, 0, 7
	KH2Sora.ArenaWarm = nil
	beam = ent({})
	KH2Sora.ArenaDraw, KH2Sora.ArenaSkip, KH2Sora.ArenaWake = nil, nil, nil
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_arena.lua"))()
end
local function call(boss_)
	boss = ent({ kh2sora_boss = true, GetBossName = function() return "roxas" end })
	function boss:Draw() did("boss") end
	bosses, me.fights = { boss }, boss_ ~= "watch"
	KH2Sora.ArenaWake()
end
local function once() if hooks["Think/kh2sora_arena"] then hooks["Think/kh2sora_arena"]() end end
-- the table and the pieces take a frame each
local function think() for _ = 1, 60 do once() end end
-- one picture as the engine makes it: the solid pass, the players and entities in it, then our effects
local function frame(noMe, one)
	order = {}
	if one then once() else think() end
	local pre = hooks["PreDrawOpaqueRenderables/kh2sora_arena"]
	if pre then pre(false, false, false) end
	if not noMe and not (hooks["PrePlayerDraw/kh2sora_arena"] and hooks["PrePlayerDraw/kh2sora_arena"](me)) then did("me on the map") end
	if IsValid(boss) and not (KH2Sora.ArenaSkip and KH2Sora.ArenaSkip(boss, boss.Draw, boss)) then did("boss on the map") end
	if KH2Sora.ArenaDraw then KH2Sora.ArenaDraw(false, false, false) end
	if KH2Sora.ArenaDraw then KH2Sora.ArenaDraw(false, false, false) end
	did("effects")
	return table.concat(order, " ")
end
local MAP, GLASS = "me on the map boss on the map effects", "clear cloud glass glow me weapon boss effects"
local function asMap(why) -- nothing of ours is left
	for k in pairs(hooks) do check.eq(k == "Think/kh2sora_arena" or k == "ShutDown/kh2sora_arena", true, k) end
	check.eq(KH2Sora.ArenaDraw, nil) check.eq(KH2Sora.ArenaSkip, nil) check.eq(made, dead, "meshes freed") check.eq(beam:GetNoDraw(), false)
	check.eq(logs[#logs]:find(why, 1, true) ~= nil, true, logs[#logs])
end

check.run("nobody fights: no hook, no table, no picture", function()
	tbl = full() load()
	check.eq(hooks["Think/kh2sora_arena"], nil) check.eq(reads, 0) check.eq(#mats, 0)
	call("watch")
	check.eq(frame(), MAP, "a watcher") check.eq(reads, 0) check.eq(#mats, 0) check.eq(made, 0)
end)
check.run("a fighter: wiped once, clouds, glass, glow, then the fighters, then the effects", function()
	load() call()
	check.eq(frame(), GLASS) check.eq(frame(), GLASS) check.eq(reads, 1) check.eq(made, 3) check.eq(beam:GetNoDraw(), true) check.eq(even, false) check.eq(tone, 7) check.eq(fog, 1)
	check.eq(frame(true), "clear cloud glass glow boss effects", "whom the engine leaves out stays out")
end)
check.run("the tower: before the glass, only when the build has it", function()
	wall = true tbl = full() load() call() check.eq(frame(), "clear cloud wall glass glow me weapon boss effects") check.eq(made, 4)
	wall = nil tbl = full() load() call() check.eq(frame(), GLASS)
end)
check.run("it is built in pieces: the map stays as it is until all of it is there, then it goes black", function()
	load() call() me.nw.kh2sora_introt = now pieceMs = 10
	check.eq(frame(false, true), MAP, "the table is read")
	local n = 0
	while made < 3 and n < 20 do
		n, now = n + 1, now + 0.5 -- (two pictures a second: the whole fade's time goes by)
		local got = frame(false, true)
		check.eq(got, made < 3 and MAP or "black0 depth me weapon boss effects") check.eq(KH2Sora.ArenaSkip ~= nil, made == 3)
	end
	check.eq(made, 3) check.eq(n >= 3, true)
	now = now + 0.375 check.eq(frame(false, true), "black128 depth me weapon boss effects")
	now = now + 1.2 check.eq(frame(false, true), GLASS)
end)
check.run("long frames: more of it in each", function()
	local function frames(ms)
		load() call() pieceMs, frameMs = 5, ms once()
		local n = 0
		while made < 3 and n < 50 do n = n + 1 once() end
		return n
	end
	local fast, slow = frames(7), frames(200)
	check.eq(fast >= 3, true, "one picture a frame at 144 fps") check.eq(slow, 1, "all in one at 5 fps")
end)
check.run("the setting, a new screen size in the middle of a fight: no fade", function()
	load() call() me.nw.kh2sora_introt = now frame() now = now + 60
	cvar = false check.eq(frame(), MAP) cvar = true check.eq(frame(), GLASS)
	hooks["OnScreenSizeChanged/kh2sora_arena"]() check.eq(frame(), GLASS)
	load() cvar = false call() me.nw.kh2sora_introt = now frame() now = now + 60 cvar = true check.eq(frame(), GLASS, "off at the start")
end)
check.run("read ahead for who fought lately: the table, then each picture as a piece; nothing with the setting off", function()
	tbl = full() load()
	local got = {}
	local function add(k, fn) got[#got + 1] = k fn() end
	cvar = false KH2Sora.ArenaWarm(add, "roxas") check.eq(#got, 0) check.eq(reads, 0)
	cvar = true KH2Sora.ArenaWarm(add, "roxas") check.eq(reads, 1) check.eq(#mats, 0)
	KH2Sora.ArenaWarm(add, "roxas") check.eq(table.concat(mats, " "), "glass glow cloud") check.eq(made, 0)
	local AD, asked = require("kh2sora.core.arenadata"), 0
	local entry = AD.entry
	AD.entry = function(...) asked = asked + 1 return entry(...) end
	local n = #got
	for _ = 1, 5 do KH2Sora.ArenaWarm(add, "roxas") end
	check.eq(asked, 0, "in the list already: the table is not checked again") check.eq(#got, n)
	for _ = 1, 5 do KH2Sora.ArenaWarm(add, "axel") end
	check.eq(asked, 1, "another boss, not in this build: once") check.eq(#mats, 3)
	AD.entry = entry
	tbl = nil load() KH2Sora.ArenaWarm(add, "roxas") KH2Sora.ArenaWarm(add, "roxas") check.eq(#mats, 0) check.eq(#logs, 0)
	tbl = full()
end)
check.run("it comes: black over the map, then the light", function()
	load() call() me.nw.kh2sora_introt = now
	check.eq(frame(), "black0 depth me weapon boss effects")
	now = now + 2
	check.eq(frame(), GLASS)
end)
check.run("another picture (water, a camera): nothing is wiped or put off", function()
	load() call() frame()
	hooks["PreDrawOpaqueRenderables/kh2sora_arena"](false, false, false) rt = {} order = {}
	check.eq(KH2Sora.ArenaSkip(boss, boss.Draw, boss), nil) KH2Sora.ArenaDraw(false, false, false) check.eq(#order, 0)
	rt = nil KH2Sora.ArenaDraw(true, false, false) KH2Sora.ArenaDraw(false, true, false) KH2Sora.ArenaDraw(false, false, true) check.eq(#order, 0)
end)
check.run("the setting counts at once, both ways", function()
	load() call() frame()
	cvar = false check.eq(frame(), MAP) asMap("why=setting")
	cvar = true check.eq(frame(), GLASS)
end)
check.run("every end gives the map back at once", function()
	load() call() frame() boss.removed, bosses = true, {} frame() asMap("why=boss gone") check.eq(hooks["Think/kh2sora_arena"], nil)
	load() call() frame() me.fights = false check.eq(frame(), MAP, "he is out") asMap("why=not fighting")
	load() call() frame() me.fights, scene = false, 10 check.eq(frame(), GLASS, "his end scene") scene = nil check.eq(frame(), MAP)
	load() call() frame() me.fights, down = false, 90 check.eq(frame(), GLASS, "beaten") down = 0 check.eq(frame(), MAP)
	load() call() frame() hooks["ShutDown/kh2sora_arena"]() asMap("why=shutdown")
end)
check.run("a new boss right after the old one: its own place", function()
	load() call() frame() boss.removed = true call() check.eq(frame(), GLASS) check.eq(made, 6) check.eq(dead, 3)
end)
check.run("a build without the glass, a picture that fails: the map and one line", function()
	tbl = nil load() call() check.eq(frame(), MAP) frame() frame() check.eq(#logs, 1) asMap("run Setup again")
	tbl = full() load() badMat = "glow" call() check.eq(frame(), MAP) frame() asMap("glow did not load: this fight stays on the map")
end)
check.run("an error while drawing: everything is put back, this fight stays on the map", function()
	load() call() frame() failDraw = true frame() check.eq(even, false) check.eq(tone, 7) check.eq(fog, 1) asMap("boom")
	failDraw = nil check.eq(frame(), MAP)
	boss.removed = true call() check.eq(frame(), GLASS, "the next fight tries again")
end)
check.run("an error between the matrices: none stays pushed", function()
	for _, m in ipairs({ "cloud", "wall", "glass" }) do
		wall = true tbl = full() load() call() failMesh = m frame() check.eq(pushed, 0, m) asMap("no mesh")
	end
	wall = nil tbl = full()
end)
check.run("the screen's size changes in a fight: built again, the old meshes are gone", function()
	load() call() frame()
	hooks["OnScreenSizeChanged/kh2sora_arena"]() asMap("why=screen")
	check.eq(frame(), GLASS) check.eq(made, 6) check.eq(dead, 3)
end)
check.run("an NPC inside the ring is seen, one outside is not", function()
	load() call()
	local function npc(x, how) local e = ent({ IsNPC = function() return how == "npc" end, IsNextBot = function() return how == "nextbot" end, IsDormant = function() return false end })
		e.GetPos = function() return Vector(x, 0, 0) end
		if how == "nextbot" then e.Draw = function() did("nextbot") end else e.DrawModel = function() did(how .. x) end end
		return e
	end
	local hiddenOne = npc(50, "npc") hiddenOne.nodraw = true
	near = { npc(100, "npc"), npc(900, "npc"), npc(200, "nextbot"), npc(100, "prop"), hiddenOne }
	check.eq(frame(), "clear cloud glass glow me weapon boss npc100 nextbot effects")
	near[1].removed = true check.eq(frame(), "clear cloud glass glow me weapon boss nextbot effects")
end)
check.run("GMod's name of whoever he looks at: a fighter's yes, a watcher's no", function()
	load() call() check.eq(hooks["HUDDrawTargetID/kh2sora_arena"], nil)
	frame()
	local other = ent({ player = true })
	local tag = hooks["HUDDrawTargetID/kh2sora_arena"]
	me.GetEyeTrace = function() return { Entity = other } end
	check.eq(tag(), true, "outside the ring: not drawn") check.eq(KH2Sora.ArenaHides(other), true)
	other.fights = true check.eq(tag(), nil) check.eq(KH2Sora.ArenaHides(other), false)
	me.GetEyeTrace = function() return { Entity = nil } end check.eq(tag(), nil)
	me.GetEyeTrace = function() return { Entity = ent({}) } end check.eq(tag(), nil, "a prop")
	cvar = false frame() check.eq(hooks["HUDDrawTargetID/kh2sora_arena"], nil) check.eq(KH2Sora.ArenaHides, nil)
end)
check.run("another addon stops the see-through pass: nobody stays unseen", function()
	load() call() think()
	for _ = 1, 8 do local pre = hooks["PreDrawOpaqueRenderables/kh2sora_arena"] if pre then pre(false, false, false) end end
	asMap("see-through pass is stopped")
end)
