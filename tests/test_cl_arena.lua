-- cl_arena.lua (D-BOSS-97) under small GMod stubs: who sees the glass, the order of the drawing, and that every end gives the map back.
local check = require("lib.check")
local hooks, logs, now, made, dead, mats, order = {}, {}, 100, 0, 0, {}, {}
local rt, whites = nil, {}
local function did(s) if rt then whites[#whites + 1] = s else order[#order + 1] = s end end
local function mt() return setmetatable({}, { __index = function() return function() end end }) end
_G.Vector = function(x, y, z) return { x = x or 0, y = y or 0, z = z or 0, SetUnpacked = function(s, a, b, c) s.x, s.y, s.z = a, b, c end } end
_G.Angle, _G.Color, _G.color_white, _G.Matrix = function() return {} end, function() return {} end, {}, mt
local clock, pieceMs, frameMs = 0, 0, 7
_G.SysTime, _G.MATERIAL_FOG_NONE = function() return clock end, 0
_G.RealFrameTime = function() return frameMs / 1000 end
local eyeZ = 90
_G.CurTime, _G.RealTime, _G.EyePos = function() return now end, function() return now end, function() return Vector(0, 0, eyeZ) end
_G.ScrW, _G.ScrH = function() return 1280 end, function() return 720 end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end, Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local cvar = true
local shade = true -- kh2sora_boss_shadows
local room, told = "1", {} -- kh2sora_boss_room: does he see the room (sv_ring.lua)
_G.RunConsoleCommand = function(n, v) check.eq(n, "kh2sora_boss_room"); room = v; told[#told + 1] = v end
_G.CreateClientConVar = function(n, d, save, info)
	if n == "kh2sora_boss_room" then check.eq(d .. tostring(save) .. tostring(info), "1falsetrue"); return { GetBool = function() return room == "1" end } end
	check.eq(d .. tostring(save) .. tostring(info), n == "kh2sora_boss_arena" and "1truetrue" or "1truefalse", n)
	check.eq(n == "kh2sora_boss_arena" or n == "kh2sora_boss_shadows", true, n)
	return { GetBool = function() if n == "kh2sora_boss_arena" then return cvar end return shade end } end
local badMat, failDraw, failMesh = nil, nil, nil
local near = {}
_G.Material = function(n) clock = clock + pieceMs / 1000 mats[#mats + 1] = n return { n = n, IsError = function() return n == badMat end, SetVector = function() end, SetMatrix = function() end } end
_G.CreateMaterial = function(n) return { n = n, SetTexture = function() end } end
_G.Mesh = function(m) made = made + 1
	return { BuildFromTriangles = function(_, t) assert(#t > 0 and #t % 3 == 0) end, Draw = function() if m.n == failMesh then error("no mesh") end did(m.n) end, IsValid = function() return true end, Destroy = function() dead = dead + 1 end } end
local over, blend, stencil, ref, deep = nil, false, false, 0, false
local laid = {} -- the corners of the shadows: { r } of each
_G.mesh = setmetatable({ Color = function(g) if not rt then assert(deep, "it would stand in front of the fighters") laid[#laid + 1] = g end end }, { __index = function() return function() end end })
local pushed = 0
local noZ, inCam = false, 0
_G.cam = setmetatable({ IgnoreZ = function(v) noZ = v end, PushModelMatrix = function() pushed = pushed + 1 end, PopModelMatrix = function() pushed = pushed - 1 end,
	Start = function(v) if v.type == "3D" then inCam = inCam + 1 end end, End = function() inCam = inCam - 1 end, Start2D = function() if rt then inCam = inCam + 1 end end, End2D = function() if rt then inCam = inCam - 1 end end }, { __index = function() return function() end end })
_G.surface = { SetDrawColor = function(_, _, _, a) did("black" .. a) end, DrawRect = function() end }
local even, tone, fog = false, 7, 1
local tint = "0 0 0 1" -- the last thing's colour
local MAP_TONE = { x = 7 }
_G.GetRenderTargetEx = function(n) return { GetName = function() return n end } end
_G.GetConVar = function() return nil end
for i, k in ipairs({ "STENCIL_ALWAYS", "STENCIL_EQUAL", "STENCIL_KEEP", "STENCIL_REPLACE", "BLEND_ZERO", "BLEND_ONE_MINUS_SRC_COLOR", "BLENDFUNC_ADD",
	"RT_SIZE_LITERAL", "MATERIAL_RT_DEPTH_NONE", "IMAGE_FORMAT_BGRA8888" }) do _G[k] = i end
local function put_back() return over == nil and blend == false and stencil == false and rt == nil and not deep and inCam == 0 and not noZ and pushed == 0 end
_G.render = setmetatable({ GetRenderTarget = function() return rt end, Clear = function(r, g, b, _, d) assert(not (rt and d), "the page has no depth: nothing would be cleared") did(r + g + b == 0 and "clear" or ("clear%d,%d,%d"):format(r, g, b)) end, ClearDepth = function() did("depth") end,
	SuppressEngineLighting = function(v) even = v end, GetToneMappingScaleLinear = function() return MAP_TONE end, SetToneMappingScaleLinear = function(v) tone = v == MAP_TONE and 7 or v end,
	PushRenderTarget = function() rt = {} end, PopRenderTarget = function() rt = nil end, MaterialOverride = function(m) over = m end,
	OverrideBlend = function(v) blend = v end, OverrideDepthEnable = function(v) deep = v end, SetStencilEnable = function(v) stencil = v end, SetStencilReferenceValue = function(v) ref = v end,
	SetColorModulation = function(r, g, b) tint = r .. " " .. g .. " " .. b end, SetBlend = function(v) tint = tint .. " " .. v end,
	GetFogMode = function() return fog end, FogMode = function(v) fog = v end },
	{ __index = function() return function() end end })
local hump = 0
_G.util = { TraceLine = function(a) return { Hit = true, HitPos = Vector(0, 0, a.start.x > 0 and hump or 0) } end }
_G.MASK_SOLID_BRUSHONLY, _G.MATERIAL_TRIANGLES = 1, 0
local beam
_G.ents = { FindByClass = function(c) return c == "beam" and { beam } or {} end, FindInSphere = function() return near end }

local function ent(o)
	o.nw = o.nw or {}
	o.GetNW2Float = function(s, k, d) return s.nw[k] or d end
	o.GetRingYaw = function(s) return s.yaw or 0 end
	o.GetPos = function() return Vector(o.px or 0, 0, o.pz or 0) end
	o.LookupBone = function() return nil end
	o.GetNoDraw = function(s) return s.nodraw == true end
	o.SetNoDraw = function(s, v) s.nodraw = v end
	o.IsPlayer = function() return o.player == true end
	return o
end
local wep = ent({ DrawWorldModel = function() did("weapon") end })
local me = ent({ player = true, GetActiveWeapon = function() return wep end })
function me:DrawModel() if rt then check.eq(tint, "1 1 1 1", "his silhouette is whole, whatever colour the last thing had") tint = "0 0 0 1" end if failDraw == true or failDraw == "shadow" and rt then error("boom") end assert((even or rt) and fog == 0) did("me") end
_G.LocalPlayer = function() return me end
local who = "roxas"
local boss, scene, down, bosses, reads, tbl, asked = nil, nil, 0, {}, 0, nil, {}
local wall
local function full()
	local tri = { 0, 1, 0, 0, 0, 255, 255, 1, 1, 0, 0, 0, 255, 255, 0, 1, 1, 0, 0, 255, 255 }
	return { v = 1, roxas = { glass = "glass", r = 1250, source = "pc", glow = { mat = "glow", r = 1320, strength = 0.5 },
		clouds = { { mat = "cloud", solid = true, u = 0.1, v = 0, tris = tri } }, wall = wall and { { mat = "wall", solid = true, u = 0, v = 0, tris = tri } } or nil } }
end
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, BossList = function() return bosses end,
	BossOf = function(p) return IsValid(boss) and p.fights and boss or nil end, BossRing = function() return { x = 0, y = 0, z = 0, r = 500 } end,
	BossScene = function(p) return p == me and scene or nil end, DownT0 = function(p) return p == me and down or 0 end,
	GenLoad = { when = function(_, rel, o, fn) reads = reads + 1 asked[#asked + 1] = rel:match("gen/(.+)%.lua$") check.eq(o.mine, true) check.eq(o.once, true) fn(tbl) end } }

local function load()
	hooks, logs, made, dead, mats, order, reads, asked = {}, {}, 0, 0, {}, {}, 0, {}
	boss, scene, down, bosses, cvar, badMat, failDraw, rt, me.fights, me.nw = nil, nil, 0, {}, true, nil, nil, nil, false, {}
	failMesh, pushed, near, pieceMs, frameMs = nil, 0, {}, 0, 7
	KH2Sora.ArenaWarm = nil
	beam = ent({})
	KH2Sora.ArenaDraw, KH2Sora.ArenaSkip, KH2Sora.ArenaWake = nil, nil, nil
	KH2Sora.ArenaShadow, KH2Sora.FormDrawn, me.pz, me.px, whites, laid = nil, nil, nil, nil, {}, {}
	over, blend, stencil, inCam = nil, false, false, 0
	assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_arenashadow.lua"))()
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_arena.lua"))()
end
local function call(boss_)
	boss = ent({ kh2sora_boss = true, GetBossName = function() return who end })
	function boss:Draw() did("boss") end
	bosses, me.fights = { boss }, boss_ ~= "watch"
	KH2Sora.ArenaWake()
end
local function once() if hooks["Think/kh2sora_arena"] then hooks["Think/kh2sora_arena"]() end end
-- the table and the pieces take a frame each
local function think() for _ = 1, 60 do once() end end
-- one picture as the engine makes it: the solid pass, the players and entities in it, then our effects
local covered -- what KH2Sora.ArenaCovers says while the map is drawn
local function frame(noMe, one, sky) -- sky = what GMod says of it and of the 3D sky
	local s2, s3 = false, false if sky then s2, s3 = sky[1], sky[2] end
	order = {}
	if one then once() else think() end
	local pre = hooks["PreDrawOpaqueRenderables/kh2sora_arena"]
	if pre then pre(false, s2, s3) end
	if not noMe and not (hooks["PrePlayerDraw/kh2sora_arena"] and hooks["PrePlayerDraw/kh2sora_arena"](me)) then did("me on the map") end
	if IsValid(boss) and not (KH2Sora.ArenaSkip and KH2Sora.ArenaSkip(boss, boss.Draw, boss)) then did("boss on the map") end
	covered = KH2Sora.ArenaCovers and KH2Sora.ArenaCovers()
	if KH2Sora.ArenaDraw then KH2Sora.ArenaDraw(false, s2, s3) end
	if KH2Sora.ArenaDraw then KH2Sora.ArenaDraw(false, s2, s3) end
	did("effects")
	return table.concat(order, " ")
end
local MAP, GLASS = "me on the map boss on the map effects", "clear cloud glass glow me weapon boss effects"
local function asMap(why) -- nothing of ours is left
	for k in pairs(hooks) do check.eq(k == "Think/kh2sora_arena" or k == "ShutDown/kh2sora_arena", true, k) end
	check.eq(KH2Sora.ArenaBegan, nil)
	check.eq(KH2Sora.ArenaDraw, nil) check.eq(KH2Sora.ArenaSkip, nil) check.eq(KH2Sora.ArenaCovers, nil) check.eq(made, dead, "meshes freed") check.eq(beam:GetNoDraw(), false)
	check.eq(logs[#logs]:find(why, 1, true) ~= nil, true, logs[#logs])
end

check.run("nobody fights: no hook, no table, no picture", function()
	tbl = full() load()
	check.eq(hooks["Think/kh2sora_arena"], nil) check.eq(reads, 0) check.eq(#mats, 0)
	call("watch")
	check.eq(frame(), MAP, "a watcher") check.eq(reads, 0) check.eq(#mats, 0) check.eq(made, 0)
end)

check.run("an ordinary enemy is never on the glass: not drawn, not named; as soon as the glass is off it is on the map again", function()
	tbl = full() load() call() frame()
	local m = ent({ kh2sora_boss = true, kh2sora_mob = true })
	check.eq(KH2Sora.ArenaHides(m), true); check.eq(KH2Sora.ArenaHides(boss), false)
	local pre = hooks["PreDrawOpaqueRenderables/kh2sora_arena"]
	pre(false, false, false)
	order = {}
	check.eq(KH2Sora.ArenaSkip(m, function() did("enemy") end), true, "not in the map's pass either")
	KH2Sora.ArenaDraw(false, false, false)
	check.eq(table.concat(order, " "):find("enemy"), nil)
	cvar = false frame() check.eq(KH2Sora.ArenaHides, nil)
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
	check.eq(KH2Sora.ArenaBegan, now, "for cl_bosswall.lua: both come out of the black together")
	now = now + 0.375 check.eq(frame(false, true), "black128 depth me weapon boss effects")
	check.eq(covered, false, "the map is still seen through the black")
	now = now + 1.2 check.eq(frame(false, true), GLASS) check.eq(covered, true, "the whole picture is wiped: the map need not be drawn")
	check.eq(KH2Sora.ArenaCovers(), false, "after it, and in the sky's pass before it")
	hooks["PreDrawOpaqueRenderables/kh2sora_arena"](false, false, false) check.eq(KH2Sora.ArenaCovers(), true)
	rt = {} check.eq(KH2Sora.ArenaCovers(), false, "a picture into another target") rt = nil
	-- a map without a 3D sky (gm_twilight_town) has its sky in the main picture: GMod says sky = true, sky3d = false there (live 2026-12-24)
	local pre = hooks["PreDrawOpaqueRenderables/kh2sora_arena"]
	KH2Sora.ArenaDraw(false, false, false) pre(false, true, true) check.eq(KH2Sora.ArenaCovers(), false, "the 3D sky's own pass") pre(false, true) check.eq(KH2Sora.ArenaCovers(), false, "an older GMod")
	pre(false, true, false) check.eq(KH2Sora.ArenaCovers(), true, "the sky in the main picture")
	check.eq(frame(false, true, { true, false }), GLASS, "the sky in the main picture")
	check.eq(frame(false, true, { true, true }), MAP, "the 3D sky's own pass") check.eq(frame(false, true, { true }), MAP, "an older GMod")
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
check.run("under KH2's start scene it is there at once, without our own fade; that scene is black until then (ArenaLoads)", function()
	load() check.eq(KH2Sora.ArenaLoads(), true, "asked before the first look: not known yet")
	call() me.nw.kh2sora_introt = now KH2Sora.BossIntroHolds = function() return true end
	once() check.eq(KH2Sora.ArenaLoads(), true)
	check.eq(frame(), GLASS) check.eq(KH2Sora.ArenaBegan, 0) check.eq(KH2Sora.ArenaLoads(), false)
	load() call() cvar = false once() check.eq(KH2Sora.ArenaLoads(), false, "the normal map")
	load() call() badMat = "glass" think() check.eq(KH2Sora.ArenaLoads(), false, "it does not work here")
	tbl = nil load() call() think() check.eq(KH2Sora.ArenaLoads(), false, "a build without it") tbl = full()
	KH2Sora.BossIntroHolds = nil
end)
check.run("another picture (water, a camera): nothing is wiped or put off", function()
	load() call() frame()
	hooks["PreDrawOpaqueRenderables/kh2sora_arena"](false, false, false) rt = {} order = {}
	check.eq(KH2Sora.ArenaSkip(boss, boss.Draw, boss), nil) KH2Sora.ArenaDraw(false, false, false) check.eq(#order, 0)
	rt = nil KH2Sora.ArenaDraw(true, false, false) KH2Sora.ArenaDraw(false, true, true) KH2Sora.ArenaDraw(false, false, true) check.eq(#order, 0)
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
check.run("Twilight Town's hidden arena: whoever has been taken there keeps the picture when he is beaten, while the friends fight on, when the boss has gone; his own body lies in it if he does not float; home: the map's again", function()
	local taken, alive, high = true, true, -1e9
	local rag = ent({ DrawModel = function() did("his body") end })
	local function begin() load() KH2Sora.TownArenaUp = function(p) return taken and p == me end KH2Sora.TownArenaIn = function(v) return v.z >= high end taken, alive, high = true, true, -1e9 me.Alive = function() return alive end me.GetRagdollEntity = function() return rag end call() frame() end
	begin() me.fights, down = false, 90 check.eq(frame(), GLASS) down, alive = 0, false
	check.eq(frame(true), "clear cloud glass glow boss his body effects", "the others fight on")
	rag.nodraw = true check.eq(frame(true), "clear cloud glass glow boss effects", "he floats: that is drawn by itself") rag.nodraw = false
	boss.removed, bosses = true, {} for _ = 1, 3 do check.eq(frame(true), "clear cloud glass glow his body effects", "the fight is over for all") end
	taken, alive = false, true frame() check.eq(frame(), "me on the map effects") asMap("why=boss gone") check.eq(hooks["Think/kh2sora_arena"], nil)
	begin() me.fights = false boss.removed, bosses = true, {} check.eq(frame(), "clear cloud glass glow me weapon effects", "alive, on his way home") cvar = false check.eq(frame(), "clear cloud glass glow me weapon effects", "whatever the setting says") cvar = true
	-- a fight in the Sandlot just before: its arena is not the one up there
	begin() me.fights = false high = 1e9 check.eq(frame(), MAP, "the old fight's place lies in the town") boss.removed, bosses = true, {} check.eq(frame(), "me on the map effects")
	KH2Sora.TownArenaUp, KH2Sora.TownArenaIn, me.Alive = nil, nil, nil
end)
check.run("the setting on Normal map (user's wish: up there only the boss's own arena): in the hidden arena he has it all the same, from before the boss is there to his way home; down on the map the setting counts, also in the middle", function()
	local taken, high, goes, alive = true, true, false, true
	local function begin(up, build) load() tbl = build ~= "none" and full() or nil cvar, taken, high, alive = false, up, up, true
		KH2Sora.TownArenaUp = function(p) return taken and p == me end KH2Sora.TownArenaIn = function() return high end KH2Sora.TownGoesUp = function() return goes end me.Alive = function() return alive end end
	begin(true) check.eq(KH2Sora.ArenaLoads(), true, "the dark waits for it") call() check.eq(frame(), GLASS) check.eq(KH2Sora.ArenaLoads(), false)
	cvar = true check.eq(frame(), GLASS) cvar = false check.eq(frame(), GLASS) check.eq(#logs, 1, "switched up there: nothing is built again")
	me.fights, down = false, 90 check.eq(frame(), GLASS, "beaten") down, alive = 0, false check.eq(frame(true):find("^clear cloud glass glow") ~= nil, true, "dead, he looks on")
	boss.removed, bosses = true, {} check.eq(frame(true):find("^clear cloud glass glow") ~= nil, true, "the fight is over for all")
	taken, alive = false, true check.eq(frame(), "me on the map effects", "home") check.eq(hooks["Think/kh2sora_arena"], nil)
	-- won: the end scene, and home in its white
	begin(true) call() frame() me.fights, scene = false, 10 check.eq(frame(), GLASS) taken = false check.eq(frame(), GLASS, "as with the setting on: to the scene's end") scene = nil check.eq(frame(), MAP)
	-- home by his own word, his friends fight on up there
	begin(true) call() frame() me.fights, taken = false, false check.eq(frame(), MAP) asMap("why=not fighting")
	-- down in the Sandlot, while the floor stands up there for others
	begin(false) call() check.eq(frame(), MAP) check.eq(KH2Sora.ArenaLoads(), false) check.eq(reads, 0) cvar = true check.eq(frame(), GLASS) cvar = false check.eq(frame(), MAP) asMap("why=setting")
	-- somebody on the floor who does not fight: no arena of a fight he is not in
	begin(true) call("watch") check.eq(frame(), MAP)
	-- a build without it, or a damaged one: the plain floor, and the dark does not wait for it
	begin(true, "none") call() check.eq(frame(), MAP) check.eq(KH2Sora.ArenaLoads(), false)
	begin(true) badMat = "glass" call() check.eq(frame(), MAP) check.eq(KH2Sora.ArenaLoads(), false)
	-- read ahead on the way up, not before
	begin(false) local n = 0 local function add(_, fn) n = n + 1 fn() end
	KH2Sora.ArenaWarm(add, "roxas") check.eq(n, 0) goes = true KH2Sora.ArenaWarm(add, "roxas") KH2Sora.ArenaWarm(add, "roxas") check.eq(table.concat(mats, " "), "glass glow cloud") goes = false
	tbl = full() KH2Sora.TownArenaUp, KH2Sora.TownArenaIn, KH2Sora.TownGoesUp, me.Alive = nil, nil, nil, nil
end)
check.run("a new boss right after the old one: its own place", function()
	load() call() frame() boss.removed = true call() check.eq(frame(), GLASS) check.eq(made, 6) check.eq(dead, 3)
end)
check.run("a build without the glass, a picture that fails: the map and one line", function()
	tbl = nil load() call() check.eq(frame(), MAP) frame() frame() check.eq(#logs, 1) asMap("run Setup again")
	tbl = full() load() badMat = "glow" call() check.eq(frame(), MAP) frame() asMap("glow did not load: this fight stays on the map")
	-- the server hears it, once each way: what only that room has does not stop his shots then
	room, told = "1", {} tbl = nil load() call() frame() frame() frame() check.eq(table.concat(told, " "), "0")
	tbl = full() badMat = nil load() call() frame() frame() check.eq(table.concat(told, " "), "0 1", "a fight in which it is there")
end)
check.run("an error while drawing: everything is put back, this fight stays on the map", function()
	load() call() frame() failDraw = true frame() check.eq(even, false) check.eq(tone, 7) check.eq(fog, 1) asMap("boom")
	-- the shadows give back what they found, and that is the arena's own (no haze): the map's comes back after it
	failDraw = nil load() call() frame() local A = KH2Sora.ArenaShadow local clean, draw_, broke, put = A.clean, me.DrawModel, false, 0
	A.clean = function() clean() fog = 0 if broke then put = put + 1 end end me.DrawModel = function(...) broke = broke or not rt return draw_(...) end
	failDraw = true frame() check.eq(fog, 1) check.eq(put, 1, "asked to, after the error") A.clean, me.DrawModel = clean, draw_
	failDraw = nil check.eq(frame(), MAP)
	boss.removed = true call() check.eq(frame(), GLASS, "the next fight tries again")
end)
check.run("Space Paranoids' lines have this place's exposure while it is drawn, then the map's, also after an error", function()
	local said = {}
	KH2Sora.CostumeGlow = function(e) said[#said + 1] = e .. (type(tone) == "table" and "" or " outside") end
	load() call() frame() said = {} check.eq(frame(), GLASS) check.eq(table.concat(said, ", "), "1, 7 outside")
	said, failDraw = {}, true frame() check.eq(table.concat(said, ", "), "1, 7 outside") asMap("boom")
	failDraw, KH2Sora.CostumeGlow = nil, nil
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
	for _ = 1, 8 do local pre = hooks["PreDrawOpaqueRenderables/kh2sora_arena"] if pre then pre(false, s2, s3) end end
	asMap("see-through pass is stopped")
end)

-- Data Axel's room: layers instead of the glass
local function axels()
	local t = full()
	local function tri(up) return { 0, up, 0, 0, 0, 128, 128, 128, 255, 1, up, 0, 0, 0, 128, 128, 128, 255, 0, up, 1, 0, 0, 128, 128, 128, 255 } end
	local function l(mat, up, add) return { mat = mat, solid = not add, add = add == true, u = 0, v = 0.005, tris = tri(up) } end
	t.axel = { r = 830, back = { 17, 27, 54 }, source = "ps2", layers = { l("floor", 0), l("ceiling", 1000), l("grid", 980), l("lines", 0.2, true), l("shine", 0, true) } }
	return t
end
local ROOM = "clear17,27,54 floor ceiling grid lines shine me weapon boss effects"
check.run("his room: its plain colour over all of the map, floor and ceiling, the lights on it, then the fighters", function()
	who = "axel" tbl = axels() load() call()
	check.eq(frame(), ROOM) check.eq(frame(), ROOM) check.eq(made, 5) check.eq(pushed, 0) check.eq(tone, 7) check.eq(fog, 1)
	check.eq(logs[#logs]:find("ARENA on boss=axel", 1, true) ~= nil, true)
	cvar = false check.eq(frame(), MAP) asMap("why=setting") cvar = true check.eq(frame(), ROOM)
	boss.removed, bosses = true, {} frame() asMap("why=boss gone")
end)
check.run("his room's fans: three times over the grids, only from below; a picture that is gone costs only them", function()
	local with = axels() with.axel.fans = { mat = "fan", tris = with.axel.layers[1].tris, at = { { 0, 1039, 1 }, { 600, 1039, 1 }, { -600, 1039, 1 } }, turn = 0.026 }
	tbl = with load() call() check.eq(frame(), "clear17,27,54 floor ceiling grid fan fan fan lines shine me weapon boss effects") check.eq(made, 6) check.eq(pushed, 0)
	eyeZ = 500 check.eq(frame(), "clear17,27,54 floor lines shine me weapon boss effects") eyeZ = 90
	cvar = false frame() check.eq(dead, 6) cvar = true
	load() badMat = "fan" call() check.eq(frame(), ROOM) check.eq(logs[1]:find("no fans", 1, true) ~= nil, true) check.eq(#logs, 2)
	with.axel.fans.turn = 0 / 0 load() call() check.eq(frame(), ROOM) frame() frame() check.eq(#logs, 2) check.eq(logs[1]:find("fans in this build are damaged", 1, true) ~= nil, true)
	tbl = axels()
end)
check.run("his room: from over the ceiling the fight is still seen", function()
	load() call() eyeZ = 500 check.eq(frame(), "clear17,27,54 floor lines shine me weapon boss effects") eyeZ = 380 check.eq(frame(), ROOM) eyeZ = 90
end)
check.run("his room: the floor's lights never flicker into it (no depth test), all else has it", function()
	load() call() frame()
	local got, M = {}, _G.render
	local was = rawget(M, "SetMaterial")
	M.SetMaterial = function(m) if not rt then got[#got + 1] = m.n .. (noZ and "!" or "") end end
	frame() M.SetMaterial = was
	check.eq(table.concat(got, " "), "floor kh2sora_arenashadow_d! ceiling grid lines! shine!") check.eq(noZ, false)
end)
local function drawn() -- the materials of a picture, "!" = without the depth test
	local got, was = {}, rawget(_G.render, "SetMaterial")
	_G.render.SetMaterial = function(m) if not rt then got[#got + 1] = m.n .. (noZ and "!" or "") end end
	frame() _G.render.SetMaterial = was check.eq(noZ, false) check.eq(pushed, 0)
	return table.concat(got, " ")
end
check.run("his room on uneven ground: a hump hides the lights behind it (depth test)", function()
	hump = 5 load() call() frame() check.eq(drawn(), "floor kh2sora_arenashadow_d ceiling grid lines shine") hump = 0
end)
check.run("Roxas' glow: without the depth test only over flat glass and with the eye clearly above it; else as ever", function()
	who = "roxas" load() call() frame()
	eyeZ = 90 check.eq(drawn(), "cloud! glass glow! kh2sora_arenashadow_d!") eyeZ = 1200 check.eq(drawn(), "cloud! glass glow!", "(no shadow from so far)")
	eyeZ = 12.2 check.eq(drawn(), "cloud! glass glow kh2sora_arenashadow_d!") eyeZ = -50 check.eq(drawn(), "cloud! glass glow kh2sora_arenashadow_d!") eyeZ = 90
	hump = 5 load() call() frame() check.eq(drawn(), "cloud! glass glow kh2sora_arenashadow_d") hump = 0 who = "axel"
end)
check.run("his room: it gets dark with the map, the colour behind it too", function()
	load() call() KH2Sora.MapDim = function() return 0.5, 0.5, 0.5 end
	check.eq(frame():match("^%S+"), "clear9,14,27") KH2Sora.MapDim = nil
	load() call() me.nw.kh2sora_introt = now check.eq(frame(), "black0 depth me weapon boss effects") now = now + 0.75 check.eq(frame():match("^%S+"), "clear")
	now = now + 2 check.eq(frame(), ROOM)
end)
check.run("his room is damaged, or a picture of it: this fight stays on the map, one line; Roxas has his glass", function()
	tbl = axels() tbl.axel.layers[2].tris[7] = 0 / 0 load() call() check.eq(frame(), MAP) frame() check.eq(#logs, 1) asMap("this fight stays on the map")
	tbl = axels() load() badMat = "grid" call() check.eq(frame(), MAP) asMap("grid did not load")
	tbl = axels() load() call() frame() failMesh = "lines" frame() check.eq(pushed, 0) check.eq(noZ, false) asMap("no mesh")
	tbl = axels() tbl.axel = nil load() call() check.eq(frame(), MAP) asMap("no glass platform for axel")
	who = "roxas" tbl = axels() tbl.axel.layers = 5 load() call() check.eq(frame(), GLASS)
end)
check.run("his room's pictures are read ahead", function()
	tbl = axels() load() local function add(_, fn) fn() end
	KH2Sora.ArenaWarm(add, "axel") KH2Sora.ArenaWarm(add, "axel") check.eq(table.concat(mats, " "), "floor ceiling grid lines shine")
	tbl = full()
end)

-- shadows (D-BOSS-200)
local function shadows() -- of the last picture: each one's strength
	whites, laid = {}, {}
	frame()
	local t = {}
	for i = 1, #laid, 6 do t[#t + 1] = laid[i] end
	return table.concat(t, " ")
end
check.run("shadows: each fighter once more, with what he holds, seen from above; half the light; all of the engine's state is put back", function()
	for _, b in ipairs({ "roxas", "axel" }) do
		who = b tbl = b == "axel" and axels() or full() load() call() frame()
		check.eq(shadows(), "128 128", b) check.eq(table.concat(whites, " "), "clear me weapon boss clear clear") check.eq(put_back(), true)
		check.eq(frame(), b == "axel" and ROOM or GLASS, "the picture itself is drawn as before")
	end
end)
check.run("shadows: on the solid floor, before its lights; the lines and all else take none", function()
	who = "axel" tbl = axels() tbl.axel.layers[1].v = 0 table.insert(tbl.axel.layers, 2, { mat = "moving", solid = true, add = false, u = 0, v = 0.005, tris = tbl.axel.layers[1].tris })
	load() call() frame()
	local got, was = {}, rawget(_G.render, "SetMaterial")
	local d = _G.Mesh
	_G.render.SetMaterial = function(m) if not rt then got[#got + 1] = m end end
	shadows() _G.render.SetMaterial = was
	local names = {} for i, m in ipairs(got) do names[i] = m.n end
	check.eq(table.concat(names, " "), "floor moving kh2sora_arenashadow_d ceiling grid lines shine") check.eq(_G.Mesh, d)
end)
check.run("shadows: a jump makes it weaker, 3 m up there is none; none in Anti Form, none for who is outside", function()
	who = "roxas" tbl = full() load() call() frame()
	me.pz = 150 / 2.54 check.eq(shadows(), "64 128") me.pz = 310 / 2.54 check.eq(shadows(), "128") me.pz = nil
	KH2Sora.FormDrawn = function() return "anti" end check.eq(shadows(), "128") KH2Sora.FormDrawn = function() return "final" end check.eq(shadows(), "128 128") KH2Sora.FormDrawn = nil
	me.px = 700 check.eq(shadows(), "128") me.px = nil
	eyeZ = 2100 / 2.54 check.eq(shadows(), "") eyeZ = 90
end)
-- the pictures taken for the shadows: each one's tile, middle and half
local function views()
	local t, was, start = {}, rawget(_G.cam, "Start"), _G.cam.Start
	_G.cam.Start = function(v) if rt and v.ortho then t[#t + 1] = { tile = v.x .. " " .. v.y, x = v.origin.x, y = v.origin.y, half = v.ortho.right } end return start(v) end
	local s = shadows()
	_G.cam.Start = was
	return t, s
end
check.run("shadows: Anti Form draws nothing on the page; no tile is used twice", function()
	who = "roxas" tbl = full() load() call() frame()
	KH2Sora.FormDrawn = function() return "anti" end
	local v, s = views()
	check.eq(s, "128") check.eq(#v, 1) check.eq(table.concat(whites, " "), "clear boss clear clear")
	-- his first picture as Anti Form: only his draw tells it
	local form = "final"
	KH2Sora.FormDrawn = function() return form end
	local draw = me.DrawModel
	me.DrawModel = function(self) if rt then form = "anti" end draw(self) end
	v, s = views()
	me.DrawModel = draw
	check.eq(s, "128", "nothing of his is laid") check.eq(#v, 2) check.eq(v[1].tile ~= v[2].tile, true, "and the boss does not get his tile")
	KH2Sora.FormDrawn = nil
end)
check.run("shadows: a Keyblade thrown far from its owner, and Axel's chakrams, are in the picture", function()
	who = "axel" tbl = axels() load() call() frame()
	local at = Vector(268, 0, 40)
	local kb = ent({ GetBonePosition = function() return at end })
	kb.LookupBone = function(_, b) return b == "kb02" and 3 or nil end
	KH2Sora.PartEnt = function(_, name) return name == "keyblade" and kb or nil end
	local v = views()
	check.near(v[1].half, 234.5, 1e-6) check.near(v[1].x, 158.5, 1e-6) check.near(v[2].half, 76, 1e-6)
	at = Vector(20, 0, 40) v = views() check.near(v[1].half, 76, 1e-6) check.near(v[1].x, 0, 1e-6)
	KH2Sora.PartEnt = nil
	boss.LookupBone = function(_, b) return b == "b235" and 5 or nil end
	boss.GetBonePosition = function() return Vector(0, -160, 60) end
	v = views() check.near(v[1].half, 76, 1e-6) check.near(v[2].half, 180.5, 1e-6) check.near(v[2].y, -104.5, 1e-6)
end)
check.run("shadows: a fighter held in a capture has his under him where he is drawn, and nobody asks for his or his Keyblade's bones before he is there", function()
	who = "axel" tbl = axels() load() call() frame()
	local put = 0
	KH2Sora.ApplyDrawOrigin = function(p) check.eq(p, me) put = put + 1 me.px, me.pz = 120, 20 end
	local kb = ent({ GetBonePosition = function() check.eq(me.px, 120, "his Keyblade's") return Vector(me.px, 0, 40) end })
	kb.LookupBone = function(_, b) return b == "kb02" and 3 or nil end
	KH2Sora.PartEnt = function(_, name) return name == "keyblade" and kb or nil end
	me.LookupBone = function(_, b) check.eq(me.px, 120, "his own") return b == "b000" and 1 or nil end
	me.GetBonePosition = function() return Vector(120, 0, 60) end
	local v
	for _ = 1, 2 do me.px, me.pz = 0, 0 v = views() check.near(v[1].x, 120, 1e-6) end
	check.eq(put >= 2, true) check.eq(#v, 2)
	KH2Sora.ApplyDrawOrigin, KH2Sora.PartEnt, me.px, me.pz, me.GetBonePosition = nil, nil, nil, nil, nil
	me.LookupBone = function() return nil end
end)
check.run("shadows: a boss who fades takes his with him (EXE); gone: none; the picture for it is his whole shape", function()
	who = "roxas" tbl = full() load() call() frame()
	local a = 1
	KH2Sora.BossAlpha = function(e) check.eq(e, boss) return a end
	KH2Sora.BossDraw = function(e, whole) check.eq(e, boss) check.eq(whole, true) did("boss") end
	check.eq(shadows(), "128 128") a = 0.5 check.eq(shadows(), "128 64") check.eq(table.concat(whites, " "), "clear me weapon boss clear clear")
	a = 0 check.eq(shadows(), "128")
	KH2Sora.BossAlpha, KH2Sora.BossDraw = nil, nil
end)
check.run("shadows: Strike Raid's Keyblades have their own; a boss's hidden weapon has none", function()
	who = "roxas" tbl = full() load() call() frame()
	local ally = ent({ kh2sora_ally = true, hide = 0, GetMHide = function(s) return s.hide end })
	function ally:Draw() did("ally") end
	KH2Sora.LimitThrown = function() return { { at = Vector(200, 50, 40), draw = function() did("thrown") end }, { at = Vector(-90, 0, 40), draw = function() did("thrown") end } } end
	local function go()
		hooks["PreDrawOpaqueRenderables/kh2sora_arena"](false, false, false)
		KH2Sora.ArenaSkip("limit", function() end) KH2Sora.ArenaSkip(ally, ally.Draw, ally)
		whites, laid = {}, {} KH2Sora.ArenaDraw(false, false, false)
		return table.concat(whites, " "), #laid / 6
	end
	local w, k = go() check.eq(w, "clear thrown thrown ally clear clear") check.eq(k, 3)
	ally.hide = 1 w, k = go() check.eq(w, "clear thrown thrown clear clear") check.eq(k, 2)
	KH2Sora.LimitThrown = nil
end)
check.run("shadows: white for each one, also when a draw took it off", function()
	who = "roxas" tbl = full() load() call() frame()
	local draw, seen, bd = me.DrawModel, nil, boss.Draw
	me.DrawModel = function(self) draw(self) if rt then render.MaterialOverride(nil) end end
	boss.Draw = function(self) if rt then seen = over ~= nil end bd(self) end
	shadows() me.DrawModel = draw check.eq(seen, true)
end)
check.run("shadows: on uneven ground, as many corners as the mesh was opened for, on the floor", function()
	who = "axel" tbl = axels() hump = 5 load() call() frame()
	local real, tris, corners, z = _G.mesh, 0, 0, {}
	_G.mesh = setmetatable({ Begin = function(_, k) if not rt then tris = tris + k end end,
		Position = function(v) if not rt then corners = corners + 1 z[v.z] = true end end, Color = real.Color }, { __index = function() return function() end end })
	shadows() _G.mesh = real hump = 0 who = "roxas" tbl = full()
	check.eq(tris > 4, true) check.eq(corners, tris * 3) check.eq(z[0] and z[5] or false, true, "low and high ground") check.eq(put_back(), true)
end)
check.run("shadows: eight fighters, the boss and an NPC", function()
	load() call() frame()
	near = { ent({ IsNPC = function() return true end, IsNextBot = function() return false end, IsDormant = function() return false end, DrawModel = function() did("npc") end }) }
	now = now + 1 frame()
	local others_ = {}
	for i = 1, 7 do others_[i] = ent({ player = true, fights = true, DrawModel = function() did("p" .. i) end, GetActiveWeapon = function() return nil end }) end
	local pre = hooks["PreDrawOpaqueRenderables/kh2sora_arena"] pre(false, false, false)
	hooks["PrePlayerDraw/kh2sora_arena"](me) for i = 1, 7 do hooks["PrePlayerDraw/kh2sora_arena"](others_[i]) end KH2Sora.ArenaSkip(boss, boss.Draw, boss)
	whites, laid = {}, {} KH2Sora.ArenaDraw(false, false, false)
	check.eq(#laid / 6, 10) check.eq(put_back(), true)
end)
check.run("shadows: an error in them costs only them", function()
	load() call() failDraw = "shadow" check.eq(frame(), GLASS) check.eq(put_back(), true) check.eq(logs[#logs]:find("ARENA shadows: error", 1, true) ~= nil, true)
	local k = #logs check.eq(shadows(), "") check.eq(frame(), GLASS) check.eq(#logs, k, "said once") failDraw = nil
end)
check.run("shadows: the player's switch counts at once, both ways; off = nobody drawn twice, no page, no mark", function()
	for _, b in ipairs({ "roxas", "axel" }) do
		who = b tbl = b == "axel" and axels() or full() load()
		local pages, marks, wasRT, wasSt = 0, 0, _G.GetRenderTargetEx, rawget(_G.render, "SetStencilEnable")
		_G.GetRenderTargetEx = function(n) pages = pages + 1 return wasRT(n) end
		_G.render.SetStencilEnable = function(v) marks = marks + 1 wasSt(v) end
		shade = false call() frame()
		check.eq(shadows(), "", b) check.eq(#whites, 0) check.eq(pages, 0) check.eq(marks, 0) check.eq(put_back(), true)
		check.eq(frame(), b == "axel" and ROOM or GLASS, "the picture is as ever")
		shade = true check.eq(shadows(), "128 128") check.eq(pages, 2) check.eq(marks > 0, true)
		local m = marks
		shade = false check.eq(shadows(), "") check.eq(#whites, 0) check.eq(marks, m) check.eq(put_back(), true)
		shade = true check.eq(shadows(), "128 128") check.eq(pages, 2, "made once")
		_G.GetRenderTargetEx, _G.render.SetStencilEnable = wasRT, wasSt
	end
	who = "roxas" tbl = full()
end)
check.run("shadows: the cost line counts only from when it is asked for", function()
	who = "roxas" tbl = full() load()
	local want, was, sys, t = false, _G.GetConVar, _G.SysTime, 0
	_G.GetConVar = function(n) return n == "kh2sora_debug_fx_cost" and { GetBool = function() return want end } or nil end
	_G.SysTime = function() t = t + 0.001 return t end
	call() frame()
	for _ = 1, 20 do now = now + 0.01 frame() end
	want = true
	local function said() for i = #logs, 1, -1 do local d = logs[i]:match("^ARENA shadows n=.* draw=([%d.]+) soft=.* lay=") if d then return tonumber(d) end end end
	check.eq(said(), nil)
	now = now + 2 frame() local first = said()
	now = now + 2 frame()
	check.eq(first ~= nil and first > 0, true) check.eq(first, said(), "the first line is as the next ones")
	_G.GetConVar, _G.SysTime = was, sys
end)
check.run("shadows: with the normal map nothing of them runs", function()
	load() call() frame() cvar = false whites = {} check.eq(frame(), MAP) check.eq(#whites, 0) cvar = true
end)
check.run("a skateboard that lies on the map is gone with it, not drawn on the glass", function()
	load() tbl = full() call() frame()
	local env = setmetatable({ ENT = {}, AddCSLuaFile = function() end, SERVER = false, CLIENT = true }, { __index = _G })
	setfenv(assert(loadfile("addon/kh2sora/lua/entities/kh2sora_board.lua")), env)()
	local b, seen = ent({ px = 537 }), 0
	b.Draw = env.ENT.Draw
	KH2Sora.BoardDrawParked = function() seen = seen + 1 did("board") end
	order = {}
	hooks["PreDrawOpaqueRenderables/kh2sora_arena"](false, false, false)
	b:Draw()
	hooks["PostDrawTranslucentRenderables/kh2sora_arena"](false, false, false)
	check.eq(seen, 0, table.concat(order, " "))
	KH2Sora.ArenaCovers = nil b:Draw() check.eq(seen, 1, "the map is there: so is the board")
	KH2Sora.BoardDrawParked = nil
end)

-- Sephiroth's room (Sephiroth plan Task 6): a land with a sky. What is farther than 40 m is drawn small round the eye, then the depth is cleared: every map's far clipping is nearer
local function depths()
	local t = full()
	local tri = axels().axel.layers[1].tris
	local function l(mat, part, solid) return { mat = mat, part = part, solid = solid ~= false, add = false, shade = part == "floor", u = 0, v = 0.005, tris = tri } end
	t.sephiroth = { r = 1522, back = { 0, 0, 0 }, source = "pc", layers = { l("dome", "sky"), l("clouds", "sky", false), l("castle", "far"), l("smoke", "far", false), l("floor", "floor"), l("rock", "near"), l("rim", "near", false) },
		cogs = { mat = "cog", tris = tri, at = { { at = { 0, 0, 9000 }, size = 1, turn = 0.01 }, { at = { 5, 0, 9000 }, size = 1, turn = 0.01 } } },
		light = { colours = { { 64, 128, 32, 64 }, { 128, 0, 0, 0 } }, faces = { { 1, 3000, -2700, 1000, -3000, -2700, 1000, 0, -2700, 9000 } } } }
	return t
end
local LAND = "clear dome clouds castle cog cog smoke depth floor rock rim me weapon boss effects"
check.run("a land: sky, what is far, the depth cleared, floor and rock, the see-through rims, then the fighters", function()
	who = "sephiroth" tbl = depths() load() call()
	check.eq(frame(), LAND) check.eq(frame(), LAND) check.eq(made, 8) check.eq(pushed, 0) check.eq(put_back(), true) check.eq(#logs, 1)
	check.eq(drawn(), "dome! clouds! castle cog smoke floor kh2sora_arenashadow_d! rock rim", "the shadows lie on the floor; the rocks after them")
	eyeZ = 1500 check.eq(frame(), LAND, "also from high over it: there is no ceiling") eyeZ = 90
	cvar = false check.eq(frame(), MAP) asMap("why=setting") check.eq(dead, 8) cvar = true
end)
check.run("a land: sky and far parts are drawn round the eye at a tenth, the near ones at their own size", function()
	local wasM, C, now_ = _G.Matrix, _G.cam, nil
	_G.Matrix = function() return setmetatable({ Identity = function(m) m.k = nil end, Scale = function(m, v) m.k = v.x end }, { __index = function() return function() end end }) end
	local push, pop, R, got, stack = C.PushModelMatrix, C.PopModelMatrix, _G.render, {}, {}
	C.PushModelMatrix = function(m) stack[#stack + 1] = m now_ = m push(m) end C.PopModelMatrix = function() stack[#stack] = nil now_ = stack[#stack] pop() end
	load() call() frame()
	local was = rawget(R, "SetMaterial")
	R.SetMaterial = function(m) if not rt and now_ then got[#got + 1] = m.n .. "=" .. tostring(rawget(now_, "k") or 1) end end
	frame() R.SetMaterial = was C.PushModelMatrix, C.PopModelMatrix, _G.Matrix = push, pop, wasM
	check.eq((table.concat(got, " "):gsub(" kh2sora_%S+", "")), "dome=0.1 clouds=0.1 castle=0.1 smoke=0.1 floor=1 rock=1 rim=1")
end)
check.run("a land: each figure has the colour of the ground he is over, and his shadow is as dark as it says; other rooms: as ever", function()
	load() call() frame()
	local R, lit, by = _G.render, nil, {}
	local was = rawget(R, "ResetModelLighting")
	R.ResetModelLighting = function(r, g, b) lit = ("%.3f %.3f %.3f"):format(r, g, b) end
	local wasMe, wasBoss = me.DrawModel, boss.Draw
	me.DrawModel = function(s) if not rt then by.me = lit end return wasMe(s) end
	boss.Draw = function(s) if not rt then by.boss = lit end return wasBoss(s) end
	local first = ("%.3f %.3f %.3f"):format(0.5 ^ 2.2, 1, 0.25 ^ 2.2)
	frame() check.eq(by.me, first) check.eq(by.boss, first) check.eq(shadows(), "64 64", "64 of 128")
	me.px = 1100 / 2.54 -- over the dark patch
	for _ = 1, 40 do now = now + 1 / 60 frame() end
	check.eq(by.me, "1.000 0.000 0.000") check.eq(by.boss, first) check.eq(shadows(), "64", "and no shadow there")
	me.px = nil now = now + 1 / 60 frame() check.eq(by.me ~= first and by.me ~= "1.000 0.000 0.000", true, "16 of 128 a KH2 frame, not at once: " .. by.me)
	me.DrawModel = wasMe
	who = "roxas" tbl = full() load() call() me.DrawModel = function(s) if not rt then by.me = lit end return wasMe(s) end frame() check.eq(by.me, "1.000 1.000 1.000") check.eq(shadows(), "128 128")
	me.DrawModel, R.ResetModelLighting = wasMe, was who = "sephiroth" tbl = depths()
end)
check.run("a land without its cogs, or with damaged colours: the rest is there, one line", function()
	load() badMat = "cog" call() check.eq(frame(), (LAND:gsub("cog cog ", ""))) check.eq(#logs, 2) check.eq(logs[1]:find("no cogs", 1, true) ~= nil, true)
	tbl = depths() tbl.sephiroth.light.colours[1][2] = "x" load() call() check.eq(frame(), LAND) check.eq(#logs, 2) tbl = depths()
	load() badMat = "castle" call() check.eq(frame(), MAP) asMap("castle did not load")
end)
check.run("a land with nobody fighting: no picture is loaded", function()
	load() check.eq(#mats, 0) call("watch") check.eq(frame(), MAP) check.eq(#mats, 0) who = "roxas" tbl = full()
end)

check.run("each fight reads its own file, once: Sephiroth's large one is never read for the others; a build without it: his fight on the map, theirs as ever", function()
	local function files() return table.concat(asked, " ") end
	who = "roxas" tbl = full() load() call() frame() check.eq(files(), "arena")
	who = "axel" tbl = axels() boss.removed, bosses = true, {} frame() call() frame() check.eq(files(), "arena", "one file for the two")
	who = "sephiroth" tbl = depths() boss.removed, bosses = true, {} frame() call() check.eq(frame(), LAND) check.eq(files(), "arena arena_sephiroth")
	load() check.eq(KH2Sora.ArenaLoads(), true) local function add(_, fn) fn() end
	KH2Sora.ArenaWarm(add, "sephiroth") check.eq(files(), "arena_sephiroth") check.eq(#mats, 0) KH2Sora.ArenaWarm(add, "sephiroth") check.eq(#mats, 8) check.eq(files(), "arena_sephiroth")
	tbl = nil load() call() check.eq(frame(), MAP) check.eq(KH2Sora.ArenaLoads(), false) asMap("this build") check.eq(files(), "arena_sephiroth")
	who = "roxas" tbl = full() boss.removed, bosses = true, {} frame() call() check.eq(KH2Sora.ArenaLoads(), true, "Roxas' is not read yet") check.eq(frame(), GLASS) check.eq(files(), "arena_sephiroth arena")
end)
