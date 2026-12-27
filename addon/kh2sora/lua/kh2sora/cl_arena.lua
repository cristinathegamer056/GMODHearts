-- The glass platform of a boss fight (D-BOSS-97; user 2026-12-22): on a fighter's own screen the map is gone and KH2's own stained glass lies in
-- the ring, under KH2's clouds. Nothing in the world changes: the ground, the hits and everybody else's screen are the map's.
-- How: the engine draws the map as always. Before the first of our own effects the picture and its depth are wiped; then come clouds, tower,
-- glass, their shadows on it (cl_arenashadow.lua), glow and the fighters, and after them our effects as ever. A fighter's own draw in the
-- solid pass is put off till then (ArenaSkip), so nothing is drawn twice, and whoever the engine leaves out (first person, out of sight) stays out.
-- The map's fog and exposure are off for all of it.
-- A boss whose table has a room of layers instead of a glass (Data Axel, builder/arena/roombake.py) gets that: floor and ceiling at KH2's own size,
-- its plain colour behind them; all else is the same.
-- Sephiroth's is a land with a sky (builder/arena/depthsbake.py): first the sky and all that is farther than 40 m, a tenth of its size round the eye (core/arena.lua near: every map's far
-- clipping is nearer than KH2's castle), then the depth is cleared and floor and rock come at their own size. Nothing near stands behind anything far (looked at offline, 60 views). KH2 gives the
-- figures the colour of the ground they are over there, and so do we (core/townsky.lua).
-- With nobody fighting nothing here runs and no picture is loaded: KH2Sora.BossAdd (cl_boss.lua) wakes it, it ends with the last boss.
--   KH2Sora.ArenaWake()                 a boss is here
--   KH2Sora.ArenaWarm(add, boss)        cl_fxready.lua: add(key, fn) for the table and each picture
--   KH2Sora.ArenaDraw(depth, sky, sky3d) | nil    every effect hook of PostDrawTranslucentRenderables calls it first; the first one draws. nil = no glass
--   KH2Sora.ArenaSkip(key, fn, a, b) -> true | nil   "not now": fn(a, b) is called on the glass, once for a key (an entity, a name). The field is nil = no glass
--   KH2Sora.ArenaHides(ply) -> bool | nil   he is not seen on this screen now (outside the ring): his name must not show either. nil = no glass
--   KH2Sora.ArenaCovers() -> bool | nil     what is drawn of the map now will be wiped as a whole, so it need not be drawn (cl_town.lua). nil = no glass
--   KH2Sora.ArenaLoads() -> bool            it is wanted and not there yet (KH2's start scene stays black until then: cl_boss.lua)
--   KH2Sora.ArenaBegan -> s | nil           when this glass began to come out of the black (core/arena.lua fade), 0 = it was there at once (cl_bosswall.lua)
-- Setting: kh2sora_boss_arena 1 = the glass platform, 0 = the normal map; read every frame. In Twilight Town's hidden arena it does not count: there is no map up there that one
-- could want to see (user's wish, D-TOWN-24); its plain floor (cl_townarena.lua) is for a build without the picture. Log: "ARENA on ..", "ARENA off why=..", "ARENA <what is missing>"
local Arena = include("kh2sora/core/arena.lua")
local ArenaData = include("kh2sora/core/arenadata.lua")
local Sky = include("kh2sora/core/townsky.lua")
assert(Arena and ArenaData and Sky, "kh2sora: a core file of cl_arena.lua did not load")
if not KH2Sora.ArenaShadow then include("kh2sora/cl_arenashadow.lua") end
local Shadow = KH2Sora.ArenaShadow

local cv = CreateClientConVar("kh2sora_boss_arena", "1", true, true, -- (told to the server: sv_ring.lua, does the rock stop attacks)
	 "Boss fights: 1 = in KH2's own arena, 0 = on the normal map, but in Twilight Town's hidden arena always in KH2's own (this client only)", 0, 1)
local cvRoom = CreateClientConVar("kh2sora_boss_room", "1", false, true, "set by the mod: 0 = this PC could not show the boss's own arena, the fight is on the normal map") -- (told to the server: sv_ring.lua)
local function tellRoom(yes) if cvRoom:GetBool() ~= yes then RunConsoleCommand("kh2sora_boss_room", yes and "1" or "0") end end
local HOOK = "kh2sora_arena"
-- building: ms a frame, or half of a long frame up to MOST (a slow PC, a game that still loads), MOST in any case after LATE s and behind the black of KH2's start scene; corners between two looks at the clock
local SLICE, MOST, LATE, PIECE = 4, 50, 1, 400
local OPENING = 10 -- s: built so soon after the fight's start it fades in; the setting changed later = there at once
local SHADE = 160 -- u past the ring that the floor's heights are taken: a fighter HALF outside has his shadow's box to 2 HALF there (core/arenashadow.lua). The box of what
-- he throws (ROUND) may go farther: on uneven ground that part is not laid (core/arena.lua patch)
local LIGHT = 1 -- the fighters as their pictures are, from every side, whatever the map's light is (FOOTAGE, by one picture: hair and skin nearly as in the video, his black shorts lighter)
local DRAWN_LATE = { "beam" } -- of the map's own things these are drawn after us: hidden while the glass is there

local data = {} -- [ArenaData.file(boss)] = that table | false = none; each is read at the first fight against a boss whose room it has
local place = nil -- the fight he is or was in: { ent, name, x, y, z, r, yaw }
local on = nil -- the glass on his screen now: { place, E, k, glass, glow, clouds, wall, floor, high = { { mat, mesh, layer } }, world }
local bad = nil -- the boss entity whose glass did not work: his fight stays on the map
local pending, missed = false, 0
local queue, n, queued = {}, 0, {}
local hidden, near, lookAt = {}, {}, 0 -- the map's things hidden; NPCs near the ring; when to look for both again

local function log(...) KH2Sora.Log(...) end
-- (sky alone says nothing: a map without a 3D sky (gm_twilight_town) has its sky in the main picture: GMod says sky = true, sky3d = false there (live 2026-12-24))
local function mainPass(depth, sky, sky3d) return not (depth or sky3d or sky3d == nil and sky) and not render.GetRenderTarget() end

-- ------------------------------------------------------------------ build and drop
local function ground(p)
	local s, e = Vector(0, 0, p.z + 40), Vector(0, 0, p.z - 60)
	local ask = { start = s, endpos = e }
	return function(x, y) -- in the world
		s.x, s.y, e.x, e.y = x, y, x, y
		local t = KH2Sora.MapLine(ask)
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
	KH2Sora.ArenaDraw, KH2Sora.ArenaSkip, KH2Sora.ArenaHides, KH2Sora.ArenaCovers = nil, nil, nil, nil
	KH2Sora.ArenaBegan = nil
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
	tellRoom(false)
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
	local function height(x, y)
		asked = asked + 1
		if asked % 50 == 0 then piece("ground") end
		return high(p.x + x * c - y * s, p.y + x * s + y * c)
	end
	o.world = Matrix()
	o.world:SetTranslation(Vector(p.x, p.y, p.z))
	o.world:SetAngles(Angle(0, p.yaw, 0))
	o.lifted = Matrix()
	o.lifted:SetTranslation(Vector(p.x, p.y, p.z + Arena.LIFT))
	o.lifted:SetAngles(Angle(0, p.yaw, 0))
	-- the shadows' floor is the room's own; Roxas' glass is another net on the same ground, so there they lie a little higher
	o.over = Matrix()
	o.over:SetTranslation(Vector(p.x, p.y, p.z + (E.layers and Arena.LIFT or 1)))
	o.over:SetAngles(Angle(0, p.yaw, 0))
	local seen = {}
	local function known(x, y) -- (all layers and the shadows lie on the same ground: asked once)
		local key = x .. " " .. y
		if seen[key] == nil then seen[key] = height(x, y) or false end
		return seen[key] or nil
	end
	o.surf = Arena.surface(known, p.r + SHADE, p.r)
	piece("ground")
	if E.land then
		o.parts, o.sky, o.flat = { sky = {}, far = {}, floor = {}, near = {} }, Matrix(), o.surf.flat
		for _, l in ipairs(E.layers) do
			local t = l.part == "floor" and Arena.lay(l.tris, k, known, piece, p.r) or l.part == "near" and Arena.raise(l.tris, k, o.surf) or Arena.lay(l.tris, k)
			piece("table")
			for i, v in ipairs(t) do
				t[i] = { pos = Vector(v.x, v.y, v.z), u = v.u, v = v.v, color = Color(v.r, v.g, v.b, v.a) }
				if i % PIECE == 0 then piece("corners") end
			end
			local mat = material(l.mat)
			piece(l.mat)
			local to = o.parts[l.part]
			to[#to + 1] = { mat = mat, mesh = keep(meshOf(mat, t)), layer = l, move = Matrix() }
			piece("mesh")
		end
		for _, line in ipairs(E.lacks) do log("ARENA %s", line) end
		local cog = E.cogs
		local mat = cog and Material(cog.mat)
		if cog and mat:IsError() then log("ARENA the picture %s did not load: no cogs", cog.mat) cog = nil end
		if cog then
			piece(cog.mat)
			local t = {}
			for i, v in ipairs(Arena.lay(cog.tris, k)) do t[i] = { pos = Vector(v.x, v.y, v.z), u = v.u, v = v.v, color = Color(v.r, v.g, v.b, v.a) } end
			o.cogs = { mat = mat, mesh = keep(meshOf(mat, t)), at = cog.at, move = Matrix() }
		end
		if E.light then o.light = { faces = Sky.faces(E.light.faces), colours = E.light.colours, c = c, s = s, of = setmetatable({}, { __mode = "k" }) } end
		o.ready = true
		return
	end
	if E.layers then -- a room: its floor and its ceiling, each in the table's order
		o.floor, o.high, o.top, o.flat = {}, {}, math.huge, true
		for _, l in ipairs(E.layers) do
			local t, flat = Arena.lay(l.tris, k, l.low <= 1 and known or nil, piece, p.r)
			o.flat = o.flat and flat
			piece("table")
			for i, v in ipairs(t) do
				t[i] = { pos = Vector(v.x, v.y, v.z), u = v.u, v = v.v, color = Color(v.r, v.g, v.b, v.a) }
				if i % PIECE == 0 then piece("corners") end
			end
			local mat = material(l.mat)
			piece(l.mat)
			local to = l.low <= 1 and o.floor or o.high
			to[#to + 1] = { mat = mat, mesh = keep(meshOf(mat, t)), layer = l, move = Matrix() }
			if to == o.high then o.top = math.min(o.top, l.low * k) end
			piece("mesh")
		end
		local f = E.fans
		if E.fansWhy then log("ARENA %s", E.fansWhy) end
		local mat = f and Material(f.mat)
		if f and mat:IsError() then log("ARENA the picture %s did not load: no fans", f.mat) f = nil end
		if f then
			piece(f.mat)
			local t = {}
			for i, v in ipairs(Arena.lay(f.tris, k)) do t[i] = { pos = Vector(v.x, v.y, v.z), u = v.u, v = v.v, color = Color(v.r, v.g, v.b, v.a) } end
			o.fans = { mat = mat, mesh = keep(meshOf(mat, t)), at = f.at, turn = f.turn, move = Matrix() }
			piece("fans")
		end
		o.ready = true
		return
	end
	local glass, glow, low, flat = Arena.mesh(R, E.glow and E.glow.r * k or R, height)
	o.flat = flat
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
local function shades(light)
	local r, g, b = light, light, light
	local dr, dg, db = 1, 1, 1
	if KH2Sora.MapDim then dr, dg, db = KH2Sora.MapDim() end -- a Limit and a Drive make the map darker, and this is the map now
	if dr then r, g, b = r * dr, g * dg, b * db end
	return r, g, b
end

-- an error in the shadows costs only them
local function shaded(o, what, ...)
	if o.noShade then return end
	local was = pushed
	local ok, err = pcall(Shadow[what], ...)
	if ok then return end
	o.noShade = true
	while pushed > was do pop() end
	Shadow.clean()
	log("ARENA shadows: error: %s: none in this fight", tostring(err))
end

local FULL = 255 / 128 -- a room's colours are KH2's own, 128 = the picture as it is
local function room(o, r, g, b)
	local gfr = CurTime() * 60
	local function lay(list, add)
		for _, l in ipairs(list) do
			if l.layer.add == add then
				SHIFT.x, SHIFT.y = ArenaData.shift(l.layer, gfr)
				l.move:SetTranslation(SHIFT)
				l.mat:SetMatrix("$basetexturetransform", l.move)
				tint(l.mat, Arena.gain(r * FULL), Arena.gain(g * FULL), Arena.gain(b * FULL))
				render.SetMaterial(l.mat)
				if list == o.floor and not add then -- the lines take none (DATA map/tt20.map, their pieces' flag); they are the only ones that move
					shaded(o, "mark", l.layer.u == 0 and l.layer.v == 0)
				end
				l.mesh:Draw()
			end
		end
	end
	local under = EyePos().z < o.place.z + o.top -- from over the ceiling (KH2's camera never is) it would hide the fight
	push(o.world)
	lay(o.floor, false)
	shaded(o, "lay", o, push, pop)
	if under then lay(o.high, false) end
	pop()
	if under and o.fans then -- over the grids, in the dark behind them
		local f, p = o.fans, o.place
		tint(f.mat, Arena.gain(r * FULL), Arena.gain(g * FULL), Arena.gain(b * FULL))
		render.SetMaterial(f.mat)
		for _, at in ipairs(f.at) do
			local x, y, z, deg = Arena.fan(at, f.turn, o.k, p.yaw, gfr)
			f.move:SetTranslation(Vector(p.x + x, p.y + y, p.z + z))
			f.move:SetAngles(Angle(0, deg, 0))
			push(f.move)
			f.mesh:Draw()
			pop()
		end
	end
	-- the floor's lights lie on it, or 0.08 u over it. A flat floor hides nothing of itself: without the depth test they never flicker into it. On uneven
	-- ground a hump hides what is behind it: with the test, a little higher
	push(o.flat and o.world or o.lifted)
	cam.IgnoreZ(o.flat)
	lay(o.floor, true)
	cam.IgnoreZ(false)
	pop()
	if not under then return end
	push(o.world)
	lay(o.high, true)
	pop()
end

local function land(o, r, g, b)
	local gfr, p, eye = CurTime() * 60, o.place, EyePos()
	r, g, b = Arena.gain(r * FULL), Arena.gain(g * FULL), Arena.gain(b * FULL)
	local function lay(list, solid, mark)
		for _, l in ipairs(list) do
			if solid == nil or l.layer.solid == solid then
				SHIFT.x, SHIFT.y = ArenaData.shift(l.layer, gfr)
				l.move:SetTranslation(SHIFT)
				l.mat:SetMatrix("$basetexturetransform", l.move)
				tint(l.mat, r, g, b)
				render.SetMaterial(l.mat)
				if mark then shaded(o, "mark", l.layer.shade == true) end
				l.mesh:Draw()
			end
		end
	end
	local x, y, z, s = Arena.near(eye.x, eye.y, eye.z, p.x, p.y, p.z)
	local function round(m, tx, ty, tz, roll, size)
		m:Identity()
		m:SetTranslation(Vector(tx, ty, tz))
		m:SetAngles(Angle(0, p.yaw, roll))
		m:Scale(Vector(size, size, size))
		push(m)
	end
	round(o.sky, x, y, z, 0, s)
	cam.IgnoreZ(true)
	render.OverrideDepthEnable(true, false)
	lay(o.parts.sky)
	render.OverrideDepthEnable(false)
	cam.IgnoreZ(false)
	lay(o.parts.far, true)
	pop()
	if o.cogs then
		tint(o.cogs.mat, r, g, b)
		render.SetMaterial(o.cogs.mat)
		for _, c in ipairs(o.cogs.at) do -- they turn in their own plane, which looks at the arena (depthsbake.py: about the way back)
			local cx, cy, cz = Arena.fan(c.at, 0, o.k, p.yaw, 0)
			round(o.cogs.move, x + cx * s, y + cy * s, z + cz * s, -math.deg(c.turn) * gfr % 360, s * c.size)
			o.cogs.mesh:Draw()
			pop()
		end
	end
	push(o.sky)
	lay(o.parts.far, false)
	pop()
	render.ClearDepth()
	push(o.world)
	lay(o.parts.floor, true, true)
	shaded(o, "mark", false)
	shaded(o, "lay", o, push, pop)
	lay(o.parts.near, true)
	lay(o.parts.near, false)
	pop()
end

-- a land's colour for a figure: by the face under him, 16 a KH2 frame at most from one to the next (core/townsky.lua) -> { r, g, b, dark }, 128 = as he is | nil: no such colours
local function colourOf(o, ent)
	local L, p = o.light, o.place
	if not L then return nil end
	local at, now = ent:GetPos(), CurTime()
	local dx, dy = (at.x - p.x) / o.k, (at.y - p.y) / o.k
	local got = L.of[ent]
	if got and got.t == now then return got end
	local to = Sky.colour(L.colours, (Sky.number(L.faces, dx * L.c + dy * L.s, dy * L.c - dx * L.s, (at.z - p.z) / o.k)))
	if got then Sky.ease(got, to, math.max(now - got.t, 0) * 60) else
		got = { to[1], to[2], to[3], to[4] }
		L.of[ent] = got
	end
	got.t = now
	return got
end
local LINEAR = 2.2 -- (cl_townsky.lua GAMMA: the engine's light is linear, KH2's colours are not)
local function lit(o, ent)
	local c = ent and colourOf(o, ent) or o.light and o.light.colours[1]
	if c then render.ResetModelLighting((c[1] / 128) ^ LINEAR, (c[2] / 128) ^ LINEAR, (c[3] / 128) ^ LINEAR) end
end

local function floor(o, light)
	local r, g, b = shades(light)
	if o.E.land then return land(o, r, g, b) end
	if o.E.layers then return room(o, r, g, b) end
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
	shaded(o, "mark", true)
	o.glass:Draw()
	shaded(o, "mark", nil)
	if o.glow then
		local w = o.E.glow.strength
		tint(o.glowMat, r * w, g * w, b * w)
		-- from far above it flickered into the glass as thin lines (decided): over flat glass nothing drawn so far is in front of it, so without the depth test
		cam.IgnoreZ(o.flat and eye.z > p.z + Arena.OFF + Arena.LIFT)
		render.SetMaterial(o.glowMat)
		o.glow:Draw()
		cam.IgnoreZ(false)
	end
	pop()
	shaded(o, "lay", o, push, pop)
end

local weapon, other = Shadow.weapon, Shadow.other -- (what he holds is an entity of its own, drawn in the solid pass and wiped with it)

-- NPCs and NextBots that walked into the ring: they can hit, so they are seen (the engine's own draw of them was wiped)
local function others(o, fn)
	local p = o.place
	for _, e in ipairs(near) do
		if IsValid(e) and not e:GetNoDraw() and not e:IsDormant() then
			local at = e:GetPos()
			if (at.x - p.x) ^ 2 + (at.y - p.y) ^ 2 <= (p.r + ArenaData.OVER) ^ 2 then fn(e) end
		end
	end
end

-- who has a shadow: the fighters, the boss and his weapons that are out, NPCs, Keyblades in the air (Strike Raid); each with how he is drawn
local function casters(o)
	local list = {}
	for i = 1, n do
		local q = queue[i]
		local e = q.key
		if e == "limit" then
			for _, b in ipairs(KH2Sora.LimitThrown and KH2Sora.LimitThrown() or {}) do list[#list + 1] = { at = b.at, kind = "weapon", draw = b.draw } end
		elseif type(e) ~= "string" and IsValid(e) and (e:IsPlayer() or e.kh2sora_boss or e.kh2sora_ally) then
			local f = Shadow.of(e, function() q.fn(q.a, q.b) end)
			if f.alpha > 0 then list[#list + 1] = f end
		end
	end
	others(o, function(e)
		if not (e.kh2sora_boss or e.kh2sora_ally) then list[#list + 1] = { ent = e, kind = "fighter", draw = function() other(e) end } end
	end)
	if o.light then for _, f in ipairs(list) do f.dark = (f.ent and colourOf(o, f.ent) or o.light.colours[1])[4] / 128 end end
	return list
end

-- Twilight Town's hidden arena (cl_townarena.lua): there is no map to go back to up there. Whoever has been taken there keeps this picture until he is on his way home: beaten, with
-- the boss gone, out of the fight
local function up(p) return KH2Sora.TownArenaUp ~= nil and KH2Sora.TownArenaUp(p) end
local NOBODY = {}
local function all(o)
	local black, light = Arena.fade(CurTime(), o.t0)
	if black >= 1 then
		local r, g, b = 0, 0, 0
		if o.E.layers then
			local back = o.E.back
			r, g, b = shades(light)
			r, g, b = math.floor(back[1] * r + 0.5), math.floor(back[2] * g + 0.5), math.floor(back[3] * b + 0.5)
		end
		render.Clear(r, g, b, 255, true, true)
	else
		cam.Start2D()
		surface.SetDrawColor(0, 0, 0, math.floor(black * 255 + 0.5))
		surface.DrawRect(0, 0, ScrW(), ScrH())
		cam.End2D()
		render.ClearDepth()
	end
	render.SetToneMappingScaleLinear(Vector(1, 1, 1)) -- the map's exposure is not this place's
	if KH2Sora.CostumeGlow then KH2Sora.CostumeGlow(1) end -- (Space Paranoids' lines even it out: cl_costumeglow.lua)
	if black >= 1 then
		if not o.noShade then shaded(o, "take", o, Shadow.wanted() and casters(o) or NOBODY) end
		floor(o, light)
	end
	render.SuppressEngineLighting(true)
	render.ResetModelLighting(LIGHT, LIGHT, LIGHT)
	for i = 1, n do
		local q = queue[i]
		if type(q.key) == "string" or IsValid(q.key) then
			lit(o, type(q.key) ~= "string" and q.key or nil)
			q.fn(q.a, q.b)
			if type(q.key) ~= "string" and q.key:IsPlayer() then weapon(q.key) end
		end
	end
	others(o, function(e) lit(o, e) other(e) end)
	local me = LocalPlayer()
	if me.Alive and not me:Alive() and up(me) then -- (as on the map after his death: his own body lies there, when he does not float)
		local rag = me:GetRagdollEntity()
		if IsValid(rag) and not rag:GetNoDraw() then other(rag) end
	end
end

local function draw(depth, sky, sky3d)
	if not pending or not on or not mainPass(depth, sky, sky3d) then return end
	pending, missed = false, 0
	local tone, fog = render.GetToneMappingScaleLinear(), render.GetFogMode()
	render.FogMode(MATERIAL_FOG_NONE)
	local ok, err = pcall(all, on)
	if not ok then Shadow.clean() end -- (first: the haze it gives back is this place's, none)
	render.SuppressEngineLighting(false)
	render.SetToneMappingScaleLinear(tone)
	if KH2Sora.CostumeGlow then KH2Sora.CostumeGlow(tone.x) end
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
	return up(p) or KH2Sora.BossOf(p) == on.place.ent or KH2Sora.BossScene ~= nil and KH2Sora.BossScene(p) ~= nil or KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(p) > 0
end

local function hides(p) return p.kh2sora_mob == true or p:IsPlayer() and not inFight(p) end -- (Heartless and Nobodies: outside, always)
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

-- (pending: only between the start of this screen's own picture and our wipe)
local function covers() return pending and not render.GetRenderTarget() and Arena.fade(CurTime(), on.t0) >= 1 end

-- does he want KH2's arena: the setting, or a fight in the hidden arena: he is up there, on his way, or its picture is still on (his end scene)
local function asked()
	if cv:GetBool() then return true end
	local me = LocalPlayer()
	return IsValid(me) and up(me) or KH2Sora.TownGoesUp ~= nil and KH2Sora.TownGoesUp() or place ~= nil and KH2Sora.TownArenaIn ~= nil and KH2Sora.TownArenaIn(place) or false
end

local function scened() return KH2Sora.BossIntroHolds ~= nil and KH2Sora.BossIntroHolds() end -- KH2's start scene has this screen

local function show(o) -- it is all there: from here on this screen is the glass's
	local begun = LocalPlayer():GetNW2Float("kh2sora_introt", 0)
	-- it fades in at the fight's start only; not under KH2's start scene: that has its own way out of black, as KH2's room
	o.t0 = not o.place.seen and begun > 0 and o.born - begun < OPENING and not scened() and CurTime() or 0
	if o.t0 > 0 and KH2Sora.TownVeil and KH2Sora.TownVeil() >= 1 then o.t0 = o.t0 - Arena.BLACK end -- (out of the town's dark: it is black already)
	o.place.seen = true
	KH2Sora.ArenaBegan = o.t0
	KH2Sora.ArenaDraw, KH2Sora.ArenaSkip, KH2Sora.ArenaHides, KH2Sora.ArenaCovers = draw, skip, hides, covers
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
	local E, why = ArenaData.entry(data[ArenaData.file(p.name)] or nil, p.name)
	if not E then error(why, 0) end
	local o = { place = p, E = E, k = ArenaData.scale(E, p.r), meshes = {}, clouds = {}, wall = {}, born = CurTime(), worst = 0, sum = 0, what = "-" }
	o.co = coroutine.create(build)
	on = o
	hook.Add("OnScreenSizeChanged", HOOK, function() drop("screen") end) -- the meshes are gone then: the next Think builds them again
end

local function step() -- the next pieces of it
	local o, t0 = on, SysTime()
	local t, most = 0, (CurTime() - o.born > LATE or scened()) and MOST or math.max(SLICE, math.min(MOST, RealFrameTime() * 500))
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

local function readData(boss)
	local rel = ArenaData.file(boss)
	data[rel] = false
	KH2Sora.GenLoad:when(rel, { mine = true, once = true }, function(t) data[rel] = t or false end)
end

-- a fight may come (cl_fxready.lua: he has fought lately): the table, then each picture, as pieces of its list. Asked again and again:
-- once a boss's pictures are in the list there is nothing more to do
local warmed = nil
function KH2Sora.ArenaWarm(add, boss)
	if warmed == boss or not asked() then return end
	local t = data[ArenaData.file(boss)]
	if t == nil then return add("arena table", function() readData(boss) end) end
	warmed = boss
	local E = t and ArenaData.entry(t, boss)
	if not E then return end
	for _, name in ipairs(ArenaData.mats(E)) do add(name, function() Material(name) end) end
end

local function think()
	local me = LocalPlayer()
	if not IsValid(me) then return end
	local boss = KH2Sora.BossOf(me)
	local ring = boss and KH2Sora.BossRing(me)
	if ring and boss:GetBossName() ~= "" and not (place and place.ent == boss) then
		place = { ent = boss, name = boss:GetBossName(), x = ring.x, y = ring.y, z = ring.z, r = ring.r, yaw = boss:GetRingYaw() }
	end
	local there = place ~= nil and up(me) and KH2Sora.TownArenaIn(place) -- (not the arena of a fight in the town just before)
	local here = place ~= nil and (IsValid(place.ent) or there)
	local want = here and bad ~= place.ent and Arena.want({ setting = asked(), ring = true, fighter = ring ~= nil and boss == place.ent or there,
		scene = KH2Sora.BossScene ~= nil and KH2Sora.BossScene(me) ~= nil, down = KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(me) > 0 })
	if on and (not want or on.place ~= place) then drop(not here and "boss gone" or not asked() and "setting" or "not fighting") end
	if want and not on then
		if data[ArenaData.file(place.name)] == nil then
			readData(place.name)
			return -- (a frame of its own)
		end
		local ok, err = pcall(start, place)
		if ok then tellRoom(true) else fail(err) end
	end
	if on and not on.ready then step() end
	if on and on.ready then look() end
	if not here then
		place, bad = nil, nil
		if #KH2Sora.BossList() == 0 then hook.Remove("Think", HOOK) end
	end
end

function KH2Sora.ArenaLoads()
	if on then return not on.ready end
	local boss = KH2Sora.BossOf(LocalPlayer())
	local name = place and place.name or boss and boss:GetBossName() or "" -- (it may be asked before the first Think of a fight)
	return asked() and data[ArenaData.file(name)] ~= false and not (place and bad == place.ent)
end

function KH2Sora.ArenaWake() hook.Add("Think", HOOK, think) end
if KH2Sora.BossList and #KH2Sora.BossList() > 0 then KH2Sora.ArenaWake() end -- (this file was loaded again)
hook.Add("ShutDown", HOOK, function() drop("shutdown") end)
