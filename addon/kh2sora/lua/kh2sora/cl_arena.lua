-- The glass platform of a boss fight (D-BOSS-97; user 2026-12-22): on a fighter's own screen the map is gone and KH2's own stained glass lies in
-- the ring, under KH2's clouds. Nothing in the world changes: the ground, the hits and everybody else's screen are the map's.
-- How: the engine draws the map as always. Before the first of our own effects the picture and its depth are wiped; then come clouds, tower,
-- glass, glow and the fighters (no shadows: KH2 has none on this glass, FOOTAGE), and after them our effects as ever. A fighter's own draw in the
-- solid pass is put off till then (ArenaSkip), so nothing is drawn twice, and whoever the engine leaves out (first person, out of sight) stays out.
-- The map's fog and exposure are off for all of it.
-- With nobody fighting nothing here runs and no picture is loaded: KH2Sora.BossAdd (cl_boss.lua) wakes it, it ends with the last boss.
--   KH2Sora.ArenaWake()                 a boss is here
--   KH2Sora.ArenaWarm(add, boss)        cl_fxready.lua: add(key, fn) for the table and each picture
--   KH2Sora.ArenaDraw(depth, sky, sky3d) | nil    every effect hook of PostDrawTranslucentRenderables calls it first; the first one draws. nil = no glass
--   KH2Sora.ArenaSkip(key, fn, a, b) -> true | nil   "not now": fn(a, b) is called on the glass, once for a key (an entity, a name). The field is nil = no glass
--   KH2Sora.ArenaHides(ply) -> bool | nil   he is not seen on this screen now (outside the ring): his name must not show either. nil = no glass
-- Setting: kh2sora_boss_arena 1 = the glass platform, 0 = the normal map; read every frame. Log: "ARENA on ..", "ARENA off why=..", "ARENA <what is missing>"
local Arena = include("kh2sora/core/arena.lua")
local ArenaData = include("kh2sora/core/arenadata.lua")
assert(Arena and ArenaData, "kh2sora: a core file of cl_arena.lua did not load")

local cv = CreateClientConVar("kh2sora_boss_arena", "1", true, false, "Boss fights: 1 = on KH2's glass platform, 0 = on the normal map (this client only)", 0, 1)
local HOOK = "kh2sora_arena"
-- building: ms a frame, or half of a long frame up to MOST (a slow PC, a game that still loads), MOST in any case after LATE s; corners between two looks at the clock
local SLICE, MOST, LATE, PIECE = 4, 50, 1, 400
local OPENING = 10 -- s: built so soon after the fight's start it fades in; the setting changed later = there at once
local LIGHT = 1 -- the fighters as their pictures are, from every side, whatever the map's light is (FOOTAGE, by one picture: hair and skin nearly as in the video, his black shorts lighter)
local DRAWN_LATE = { "beam" } -- of the map's own things these are drawn after us: hidden while the glass is there

local data = nil -- gen/arena.lua's | false = none; read at the first boss
local place = nil -- the fight he is or was in: { ent, name, x, y, z, r, yaw }
local on = nil -- the glass on his screen now: { place, E, k, glass, glow, clouds, wall = { { mat, mesh, layer } }, world }
local bad = nil -- the boss entity whose glass did not work: his fight stays on the map
local pending, missed = false, 0
local queue, n, queued = {}, 0, {}
local hidden, near, lookAt = {}, {}, 0 -- the map's things hidden; NPCs near the ring; when to look for both again

local function log(...) KH2Sora.Log(...) end
local function mainPass(depth, sky, sky3d) return not (depth or sky or sky3d) and not render.GetRenderTarget() end

-- ------------------------------------------------------------------ build and drop
local function ground(p)
	local s, e = Vector(0, 0, p.z + 40), Vector(0, 0, p.z - 60)
	local ask = { start = s, endpos = e, mask = MASK_SOLID_BRUSHONLY }
	return function(x, y) -- in the world
		s.x, s.y, e.x, e.y = x, y, x, y
		local t = util.TraceLine(ask)
		return t.Hit and not t.StartSolid and t.HitPos.z - p.z or nil
	end
end

local function meshOf(mat, t)
	local m = Mesh(mat)
	m:BuildFromTriangles(t)
	return m
end
local function corners(list, piece)
	local t = {}
	for i, v in ipairs(list) do
		t[i] = { pos = Vector(v.x, v.y, v.z), u = v.u, v = v.v, color = color_white }
		if i % PIECE == 0 then piece("corners") end
	end
	return t
end
local function material(name)
	local m = Material(name)
	if m:IsError() then error("the picture " .. name .. " did not load", 0) end
	return m
end

local function drop(why)
	local o = on
	on, pending, missed, n, queue, queued = nil, false, 0, 0, {}, {}
	KH2Sora.ArenaDraw, KH2Sora.ArenaSkip, KH2Sora.ArenaHides = nil, nil, nil
	hook.Remove("PreDrawOpaqueRenderables", HOOK)
	hook.Remove("PrePlayerDraw", HOOK)
	hook.Remove("PostDrawTranslucentRenderables", HOOK)
	hook.Remove("OnScreenSizeChanged", HOOK)
	hook.Remove("HUDDrawTargetID", HOOK)
	for e in pairs(hidden) do if IsValid(e) then e:SetNoDraw(false) end end
	hidden, near, lookAt = {}, {}, 0
	if not o then return end
	for _, m in ipairs(o.meshes) do if m:IsValid() then m:Destroy() end end
	log("ARENA off why=%s", why)
end

local function fail(what)
	bad = place and place.ent
	drop("error")
	log("ARENA %s: this fight stays on the map", tostring(what))
end

-- in pieces over some frames (a coroutine: step): all at once it is 0.1 to 0.2 s. Until it is all
-- there the screen stays the map's (show): with few frames a second the picture was black for 4 to 5 s
local function build(o, piece)
	local p, E, k = o.place, o.E, o.k
	local function keep(m) o.meshes[#o.meshes + 1] = m return m end
	local c, s = math.cos(math.rad(p.yaw)), math.sin(math.rad(p.yaw))
	local R, high = E.r * k, ground(p)
	local asked = 0
	local glass, glow, low = Arena.mesh(R, E.glow and E.glow.r * k or R, function(x, y)
		asked = asked + 1
		if asked % 50 == 0 then piece("ground") end
		return high(p.x + x * c - y * s, p.y + x * s + y * c)
	end)
	piece("mesh")
	o.glassMat = material(E.glass)
	piece("glass")
	o.glass = keep(meshOf(o.glassMat, corners(glass, piece)))
	if E.glow then
		o.glowMat = material(E.glow.mat)
		piece("glow")
		o.glow = keep(meshOf(o.glowMat, corners(glow, piece)))
	end
	local function layers(list)
		local out = {}
		for i, l in ipairs(list or {}) do
			local t, v, w = {}, l.tris, ArenaData.VERT
			for a = 1, #v, w do
				local x, y, z = ArenaData.gmod(v[a], v[a + 1], v[a + 2])
				local lit = v[a + 5]
				t[#t + 1] = { pos = Vector(x * k, y * k, z * k), u = v[a + 3], v = v[a + 4], color = Color(lit, lit, lit, v[a + 6]) }
				if #t % PIECE == 0 then piece("corners") end
			end
			piece("table")
			local mat = material(l.mat)
			piece(l.mat)
			out[i] = { mat = mat, mesh = keep(meshOf(mat, t)), layer = l, move = Matrix() }
		end
		return out
	end
	o.clouds, o.wall = layers(E.clouds), layers(E.wall)
	o.under = Matrix()
	o.under:SetTranslation(Vector(p.x, p.y, p.z + low))
	o.under:SetAngles(Angle(0, p.yaw, 0))
	o.world = Matrix()
	o.world:SetTranslation(Vector(p.x, p.y, p.z))
	o.world:SetAngles(Angle(0, p.yaw, 0))
	o.sky = Matrix()
	o.ready = true
end

-- ------------------------------------------------------------------ drawing
local GREY = Vector(1, 1, 1)
local function tint(mat, r, g, b)
	GREY.x, GREY.y, GREY.z = r, g, b
	mat:SetVector("$color2", GREY)
end

local pushed = 0 -- matrices of ours that are on: an error between push and pop leaves none
local function push(m) cam.PushModelMatrix(m) pushed = pushed + 1 end
local function pop() pushed = pushed - 1 cam.PopModelMatrix() end

local SHIFT = Vector(0, 0, 0)
local function floor(o, light)
	local r, g, b = light, light, light
	local dr, dg, db = 1, 1, 1
	if KH2Sora.MapDim then dr, dg, db = KH2Sora.MapDim() end -- a Limit and a Drive make the map darker, and this is the map now
	if dr then r, g, b = r * dr, g * dg, b * db end
	local p, eye, gfr = o.place, EyePos(), CurTime() * 60
	if #o.clouds > 0 then
		local x, y, z, s = Arena.near(eye.x, eye.y, eye.z, p.x, p.y, p.z)
		o.sky:Identity()
		o.sky:SetTranslation(Vector(x, y, z))
		o.sky:SetAngles(Angle(0, p.yaw, 0))
		o.sky:Scale(Vector(s, s, s))
		push(o.sky)
		cam.IgnoreZ(true)
		render.OverrideDepthEnable(true, false)
		for _, c in ipairs(o.clouds) do
			SHIFT.x, SHIFT.y = ArenaData.shift(c.layer, gfr)
			c.move:SetTranslation(SHIFT)
			c.mat:SetMatrix("$basetexturetransform", c.move)
			tint(c.mat, r, g, b)
			render.SetMaterial(c.mat)
			c.mesh:Draw()
		end
		render.OverrideDepthEnable(false)
		cam.IgnoreZ(false)
		pop()
	end
	if #o.wall > 0 then -- the tower under it
		push(o.under)
		for _, w in ipairs(o.wall) do
			tint(w.mat, r, g, b)
			render.SetMaterial(w.mat)
			w.mesh:Draw()
		end
		pop()
	end
	push(o.world)
	tint(o.glassMat, r, g, b)
	render.SetMaterial(o.glassMat)
	o.glass:Draw()
	if o.glow then
		local w = o.E.glow.strength
		tint(o.glowMat, r * w, g * w, b * w)
		render.SetMaterial(o.glowMat)
		o.glow:Draw()
	end
	pop()
end

local function weapon(p) -- what a fighter holds: an entity of its own, drawn in the solid pass and wiped with it
	local w = p:GetActiveWeapon()
	if not IsValid(w) or w:GetNoDraw() then return end
	if w.RenderOverride then w:RenderOverride()
	elseif w.DrawWorldModel then w:DrawWorldModel()
	else w:DrawModel() end
end

-- NPCs and NextBots that walked into the ring: they can hit, so they are seen (the engine's own draw of them was wiped)
local function others(o)
	local p = o.place
	for _, e in ipairs(near) do
		if IsValid(e) and not e:GetNoDraw() and not e:IsDormant() then
			local at = e:GetPos()
			if (at.x - p.x) ^ 2 + (at.y - p.y) ^ 2 <= (p.r + ArenaData.OVER) ^ 2 then
				if e.RenderOverride then e:RenderOverride() elseif e.Draw then e:Draw() else e:DrawModel() end
				if e.GetActiveWeapon then weapon(e) end
			end
		end
	end
end

local function all(o)
	local black, light = Arena.fade(CurTime(), o.t0)
	if black >= 1 then render.Clear(0, 0, 0, 255, true, true) else
		cam.Start2D()
		surface.SetDrawColor(0, 0, 0, math.floor(black * 255 + 0.5))
		surface.DrawRect(0, 0, ScrW(), ScrH())
		cam.End2D()
		render.ClearDepth()
	end
	render.SetToneMappingScaleLinear(Vector(1, 1, 1)) -- the map's exposure is not this place's
	if black >= 1 then floor(o, light) end
	render.SuppressEngineLighting(true)
	render.ResetModelLighting(LIGHT, LIGHT, LIGHT)
	for i = 1, n do
		local q = queue[i]
		if type(q.key) == "string" or IsValid(q.key) then
			q.fn(q.a, q.b)
			if type(q.key) ~= "string" and q.key:IsPlayer() then weapon(q.key) end
		end
	end
	others(o)
end

local function draw(depth, sky, sky3d)
	if not pending or not on or not mainPass(depth, sky, sky3d) then return end
	pending, missed = false, 0
	local tone, fog = render.GetToneMappingScaleLinear(), render.GetFogMode()
	render.FogMode(MATERIAL_FOG_NONE)
	local ok, err = pcall(all, on)
	render.SuppressEngineLighting(false)
	render.SetToneMappingScaleLinear(tone)
	render.FogMode(fog)
	for i = 1, n do queued[queue[i].key] = nil end
	n = 0
	if ok then return end
	while pushed > 0 do pop() end
	render.OverrideDepthEnable(false)
	cam.IgnoreZ(false)
	fail("error: " .. tostring(err))
end

-- who stands outside the ring is on the map, and that is gone
local function inFight(p)
	return KH2Sora.BossOf(p) == on.place.ent or KH2Sora.BossScene ~= nil and KH2Sora.BossScene(p) ~= nil or KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(p) > 0
end

local function hides(p) return p:IsPlayer() and not inFight(p) end
local function nameOff() -- GMod's name under the crosshair: true = not drawn
	local e = LocalPlayer():GetEyeTrace().Entity
	if IsValid(e) and hides(e) then return true end
end

local function skip(key, fn, a, b)
	if not pending or render.GetRenderTarget() then return nil end
	if queued[key] then return true end
	if type(key) ~= "string" and hides(key) then return true end
	n = n + 1
	local q = queue[n] or {}
	queue[n], queued[key] = q, true
	q.key, q.fn, q.a, q.b = key, fn, a, b
	return true
end

local function show(o) -- it is all there: from here on this screen is the glass's
	local begun = LocalPlayer():GetNW2Float("kh2sora_introt", 0)
	o.t0 = not o.place.seen and begun > 0 and o.born - begun < OPENING and CurTime() or 0 -- it fades in at the fight's start only
	o.place.seen = true
	KH2Sora.ArenaDraw, KH2Sora.ArenaSkip, KH2Sora.ArenaHides = draw, skip, hides
	hook.Add("PreDrawOpaqueRenderables", HOOK, function(depth, sky, sky3d)
		if not mainPass(depth, sky, sky3d) then return end
		if pending then -- the last picture's see-through pass never came (another addon stops it): nobody would be seen
			missed = missed + 1
			if missed > 5 then return fail("the see-through pass is stopped") end
		end
		for i = 1, n do queued[queue[i].key] = nil end
		n, pending = 0, true
	end)
	hook.Add("PrePlayerDraw", HOOK, function(ply) return skip(ply, ply.DrawModel, ply) end)
	hook.Add("PostDrawTranslucentRenderables", HOOK, draw)
	hook.Add("HUDDrawTargetID", HOOK, nameOff)
end

local function start(p)
	local E, why = ArenaData.entry(data or nil, p.name)
	if not E then error(why, 0) end
	local o = { place = p, E = E, k = ArenaData.scale(E, p.r), meshes = {}, clouds = {}, wall = {}, born = CurTime(), worst = 0, sum = 0, what = "-" }
	o.co = coroutine.create(build)
	on = o
	hook.Add("OnScreenSizeChanged", HOOK, function() drop("screen") end) -- the meshes are gone then: the next Think builds them again
end

local function step() -- the next pieces of it
	local o, t0 = on, SysTime()
	local t, most = 0, CurTime() - o.born > LATE and MOST or math.max(SLICE, math.min(MOST, RealFrameTime() * 500))
	repeat
		local was = t
		local ok, name = coroutine.resume(o.co, o, coroutine.yield)
		if not ok then return fail(name) end
		t = (SysTime() - t0) * 1000
		if t - was > o.worst then o.worst, o.what = t - was, name or "end" end
	until o.ready or t > most
	o.sum, o.frames = o.sum + t, (o.frames or 0) + 1
	if o.ready then
		show(o)
		log("ARENA on boss=%s r=%.0f yaw=%.0f from=%s ms=%.1f in %d frames, worst=%.1f (%s)", o.place.name, o.place.r, o.place.yaw, tostring(o.E.source), o.sum, o.frames, o.worst, o.what)
	end
end

-- ------------------------------------------------------------------ when
local function look()
	if RealTime() < lookAt then return end
	lookAt = RealTime() + 0.25
	near = {}
	for _, e in ipairs(ents.FindInSphere(Vector(on.place.x, on.place.y, on.place.z), on.place.r * 1.5)) do
		if e:IsNPC() or e:IsNextBot() then near[#near + 1] = e end
	end
	for _, c in ipairs(DRAWN_LATE) do
		for _, e in ipairs(ents.FindByClass(c)) do
			if not e:GetNoDraw() then hidden[e] = true e:SetNoDraw(true) end
		end
	end
end

local function readData()
	data = false
	KH2Sora.GenLoad:when("kh2sora/gen/arena.lua", { mine = true, once = true }, function(t) data = t or false end)
end

-- a fight may come (cl_fxready.lua: he has fought lately): the table, then each picture, as pieces of its list. Asked again and again:
-- once a boss's pictures are in the list there is nothing more to do
local warmed = nil
function KH2Sora.ArenaWarm(add, boss)
	if warmed == boss or not cv:GetBool() then return end
	if data == nil then return add("arena table", readData) end
	warmed = boss
	local E = data and ArenaData.entry(data, boss)
	if not E then return end
	local function one(name) add(name, function() Material(name) end) end
	one(E.glass)
	if E.glow then one(E.glow.mat) end
	for _, l in ipairs(E.clouds) do one(l.mat) end
	for _, l in ipairs(E.wall or {}) do one(l.mat) end
end

local function think()
	local me = LocalPlayer()
	if not IsValid(me) then return end
	local boss = KH2Sora.BossOf(me)
	local ring = boss and KH2Sora.BossRing(me)
	if ring and boss:GetBossName() ~= "" and not (place and place.ent == boss) then
		place = { ent = boss, name = boss:GetBossName(), x = ring.x, y = ring.y, z = ring.z, r = ring.r, yaw = boss:GetRingYaw() }
	end
	local here = place ~= nil and IsValid(place.ent)
	local want = here and bad ~= place.ent and Arena.want({ setting = cv:GetBool(), ring = true, fighter = ring ~= nil and boss == place.ent,
		scene = KH2Sora.BossScene ~= nil and KH2Sora.BossScene(me) ~= nil, down = KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(me) > 0 })
	if on and (not want or on.place ~= place) then drop(not here and "boss gone" or not cv:GetBool() and "setting" or "not fighting") end
	if want and not on then
		if data == nil then
			readData()
			return -- (a frame of its own)
		end
		local ok, err = pcall(start, place)
		if not ok then fail(err) end
	end
	if on and not on.ready then step() end
	if on and on.ready then look() end
	if not here then
		place, bad = nil, nil
		if #KH2Sora.BossList() == 0 then hook.Remove("Think", HOOK) end
	end
end

function KH2Sora.ArenaWake() hook.Add("Think", HOOK, think) end
if KH2Sora.BossList and #KH2Sora.BossList() > 0 then KH2Sora.ArenaWake() end -- (this file was loaded again)
hook.Add("ShutDown", HOOK, function() drop("shutdown") end)
