-- The wall of fire round Data Axel's ring (Data Axel plan Task 16, D-BOSS-110): part of KH2's room (map/tt20.map, element 0), 748 cm from the ring's
-- middle and up to 10.8 m high; he goes and comes through it. Drawn while a boss with an entry is there, for fighters and watchers, on the glass platform and
-- on the normal map alike (decided), whether the floor burns or not. A picture only: the ring holds the fighters, nothing here hurts.
--   Data, this PC's own build (builder/arena/wallfx.py): gen/bosswall.lua { v = 1, <boss> = { pack, r = cm, len = frames, layers = { { turn, u, v }, .. } } }
--     and data_static/kh2sora/fx/<pack>.dat (core/fxpack.lua): "<pack>.0" = the still shapes, "<pack>.1" = the flames among them, a loop of len frames.
--   The shapes are kept meshes, made once for all bosses' walls: each turns by turn / 65536 of a round and slides its picture by u, v in each of KH2's
--     steps (1/30 s; with kh2sora_fx_smooth 1 also between them). The flames face the eye, so they go the way of every other effect (KH2Sora.FX.draw).
--   When in the picture: after everything solid and before every other effect, so it hides who stands in or behind it, and what burns inside is laid over it. On
--     the glass platform that moment comes later: KH2Sora.ArenaSkip, asked behind the fighters.
--     In Twilight Town (the user's open Sandlot) it waits for the town's own see-through things: cl_townorder.lua.
--     Just before it, for those who fight inside: what lies behind it gets dark (cl_bossdark.lua; not on the glass platform).
--     From outside of the ring (a watcher) its near side is before all of that: then only the far side is drawn here, cut off by a plane where a line from
--     the eye just touches it, and the near side after his effects (KH2Sora.BossWallNear, asked by cl_bossfx.lua).
--   Colours as cl_fx.lua (D-FX-19, D-FX-21): KH2's own numbers, no exposure of the map's, the player's brightness on what is added.
-- With no such boss nothing is read, made or hooked but one Think; all of it goes with him. A part that is missing or fails: one line, this fight has none.
-- Lines: "BOSSWALL on boss= layers= corners= ms= in n frames", "BOSSWALL off why=", "BOSSWALL none: <why>"; kh2sora_debug_fx_cost 1, once a second:
--   "BOSSWALL cost mean=.. ms max=.. ms n=.." (the processor's time for all of it in a picture)
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local FX = need("kh2sora/core/fxplay.lua")
local FxPack = need("kh2sora/core/fxpack.lua")
local Units = need("kh2sora/core/units.lua")
local Ring = need("kh2sora/core/ring.lua")
local Arena = need("kh2sora/core/arena.lua")
local BossGen = need("kh2sora/core/bossgen.lua")

local HOOK = "kh2sora_bosswall"
local GEN = "kh2sora/gen/bosswall.lua"
local SLICE, DARK = 3, 25 -- ms a frame while it is made (ours); DARK: behind the black of KH2's start scene
local RISE = 0.75 -- s: it comes up when it is first there (ours: KH2's room is loaded under a black screen)
local NEAR = 64 -- u past the ring: on the glass only the wall of the fight this player stands in
local EPS = 1e-4 -- frames: FX.frames floors the time
local NONE = {}

local data = nil -- gen/bosswall.lua's | false = none
local set = nil -- what is made or being made: { E, name, shapes, fire, co, ready }
local walls = {} -- boss entity -> { x, y, z, r, yaw, born = first drawn, glass = when that glass began (KH2Sora.ArenaBegan), from = how far the wall had come up then }
local bad = setmetatable({}, { __mode = "k" }) -- boss entity -> true: his wall failed, his fight has none
local fxp = FX.new(nil)

local function flag(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end
local function scened() return KH2Sora.BossIntroHolds ~= nil and KH2Sora.BossIntroHolds() end -- KH2's start scene has this screen: it comes out of black by itself
local function on(name)
	local own = BossGen.FEATURE[name]
	return flag("kh2sora_feature_bosses") and flag("kh2sora_feature_fx") and (own == nil or flag(own))
end

-- ------------------------------------------------------------------ data
local function num(x, most) return type(x) == "number" and x == x and math.abs(x) <= most end
local function entry(name)
	if data == nil then data = KH2Sora.GenLoad:read(GEN, { mine = true, once = true }) or false end
	local e = type(data) == "table" and data[name]
	if BossGen.FEATURE[name] == nil and not e then return nil end -- (Roxas' room has none)
	if type(data) ~= "table" then return nil, "not in this build (run Setup again)" end
	if data.v ~= 1 then return nil, "this build's is of another version (run Setup again)" end
	if e == nil then return nil end
	if type(e) ~= "table" or type(e.pack) ~= "string" or not e.pack:match("^%w+$") or not (num(e.len, 1e5) and e.len >= 1) or type(e.layers) ~= "table" or #e.layers == 0 or not (num(e.r, 1e4) and e.r > 0) then return nil, "its table is broken" end
	for _, l in ipairs(e.layers) do
		if type(l) ~= "table" or not (num(l.turn, 65536) and num(l.u, 1) and num(l.v, 1)) then return nil, "its table is broken" end
	end
	return e
end

local function drop(why, stay) -- stay: the walls are still there, only what is made goes
	local s = set
	set = nil
	if stay then for _, w in pairs(walls) do w.fire = nil end else walls = {} end
	hook.Remove("PostDrawOpaqueRenderables", HOOK)
	for i = #fxp.live, 1, -1 do fxp.live[i] = nil end
	fxp.out = nil -- (its rows hold the flames too)
	if not s then return end
	if KH2Sora.BossDark then KH2Sora.BossDark.over() end
	for _, l in ipairs(s.shapes) do if l.mesh:IsValid() then l.mesh:Destroy() end end
	if s.file then s.file.close() end
	if why then KH2Sora.Log("BOSSWALL off why=%s", why) end
end
local function fail(why, ent)
	for e in pairs(walls) do bad[e] = true end
	if ent then bad[ent] = true end
	drop()
	KH2Sora.Log("BOSSWALL none: %s", tostring(why))
end

-- ------------------------------------------------------------------ made in pieces (a coroutine: step)
local mats = {}
local function material(tex, blend, i) -- one a layer: each slides its own picture
	local key = i .. "_" .. tex .. "_" .. blend
	local m = mats[key]
	if m then return m end
	local kv = { ["$basetexture"] = "kh2sora/fx/" .. tex, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$nocull"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1 }
	kv[blend == 1 and "$translucent" or "$additive"] = 1
	m = CreateMaterial("kh2sora_bosswall_" .. key, "UnlitGeneric", kv)
	m:SetVector("$color2", Vector(FX.GAIN, FX.GAIN, FX.GAIN))
	mats[key] = m
	return m
end

local function build(s)
	local pause = coroutine.yield
	local path = "data_static/kh2sora/fx/" .. s.E.pack .. ".dat"
	local P = KH2Sora.FX.pack_file(path)
	if not P then error("no file " .. path, 0) end
	s.file = P
	local idx, err = FxPack.index(P.read(0, P.size) or "", P.size)
	if not idx then error(path .. ": " .. tostring(err), 0) end
	local got = {}
	for i = 0, 1 do
		got[i], err = FxPack.element(P.read, s.E.pack .. "." .. i, util.Decompress, idx, function() pause() end)
		if not got[i] then error(path .. ": " .. tostring(err), 0) end
		got[i].store = s.E.pack .. "." .. i -- (its smoothing is kept on the disk: cl_fxstore.lua)
		for _, b in ipairs(got[i].frames[1] and got[i].frames[1].batches or NONE) do
			local pic = "materials/kh2sora/fx/" .. tostring(b.tex) .. ".vtf"
			if not file.Exists(pic, "GAME") then error("no picture " .. pic, 0) end
		end
	end
	P.close()
	s.file = nil
	local shapes = got[0].frames[1] and got[0].frames[1].batches or NONE
	if #shapes ~= #s.E.layers or #got[1].frames ~= s.E.len then error("the pack is not the table's", 0) end
	for i, b in ipairs(shapes) do
		local v, t, K = FxPack.verts(b), {}, Units.KHCM_PER_UNIT
		for k = 1, #v, 11 do -- x left, y up, z forward -> GMod's (core/fxplay.lua axes)
			t[#t + 1] = { pos = Vector(v[k + 2] / K, v[k] / K, v[k + 1] / K), u = v[k + 5], v = v[k + 6], color = Color(v[k + 7], v[k + 8], v[k + 9], v[k + 10]) }
			if #t % 400 == 0 then pause() end
		end
		local l = s.E.layers[i]
		if not l then error("the pack is not the table's", 0) end
		local m = material(b.tex, b.blend, i)
		local mesh_ = Mesh(m)
		if not mesh_ then error("Mesh() gave nothing", 0) end
		s.shapes[i] = { mat = m, mesh = mesh_, blend = b.blend, turn = l.turn, u = l.u, v = l.v, at = Matrix(), move = Matrix() }
		mesh_:BuildFromTriangles(t)
		s.corners = s.corners + #t
		pause()
	end
	s.fire = got[1]
end

local draw -- below
local function step()
	local s, t0 = set, SysTime()
	s.frames = s.frames + 1
	repeat
		local ok, err = coroutine.resume(s.co, s)
		if not ok then return fail(err) end
		s.ready = coroutine.status(s.co) == "dead"
		if s.ready then break end
	until (SysTime() - t0) * 1000 > (scened() and DARK or SLICE)
	s.ms = s.ms + (SysTime() - t0) * 1000
	if not s.ready then return end
	hook.Add("PostDrawOpaqueRenderables", HOOK, draw)
	KH2Sora.Log("BOSSWALL on boss=%s layers=%d corners=%d ms=%.1f in %d frames", s.name, #s.shapes, s.corners, s.ms, s.frames)
end

-- ------------------------------------------------------------------ drawing
-- the colours now: KH2's gain, x the player's brightness on what is added, x how dark the map is (the wall is part of the room: FOOTAGE ax_ps4 171, 194, 225 s,
-- in his storm it goes with the floor's 80 of 128; KH2Sora.MapDim, cl_limit.lua)
local bright, dimR, dimG, dimB = 1, 1, 1, 1
local function shine()
	local cv = GetConVar("kh2sora_fx_bright")
	bright = cv and (math.max(40, math.min(100, cv:GetFloat())) / 100) ^ 1.5 or 1
	local r, g, b
	if KH2Sora.MapDim then r, g, b = KH2Sora.MapDim() end
	dimR, dimG, dimB = r or 1, g or 1, b or 1
end
local function color2(x) -- (cl_fx.lua shine)
	x = FX.GAIN * x
	return x < 1 and x ^ (1 / 2.2) or x
end

-- how much of it is there, 0 .. 1
local function strength(w, glass, now)
	w.born = w.born or scened() and now - RISE or now
	local k = math.min(1, math.max(0, (now - w.born) / RISE))
	local began = glass and KH2Sora.ArenaBegan or w.glass
	if began ~= w.glass then w.glass, w.from = began, k end
	if (w.glass or 0) > 0 and now - w.glass < Arena.FULL then
		if not glass then return k end
		local black, up = Arena.fade(now, w.glass)
		return w.from * (1 - black) + up
	end
	return k
end

local pushed = false
local AT, SLIDE, WAY, LIGHT = Vector(0, 0, 0), Vector(0, 0, 0), Angle(0, 0, 0), Vector(1, 1, 1)
local function one(ent, w, glass, now)
	local k = strength(w, glass, now)
	if k <= 0 then return end
	local gfr = now * 60
	local n = flag("kh2sora_fx_smooth") and gfr / 2 or math.floor(gfr / 2)
	AT.x, AT.y, AT.z = w.x, w.y, w.z
	for _, l in ipairs(set.shapes) do
		WAY.y = (w.yaw + l.turn * n * 360 / 65536) % 360
		l.at:SetTranslation(AT)
		l.at:SetAngles(WAY)
		SLIDE.x, SLIDE.y = l.u * n % 1, l.v * n % 1
		l.move:SetTranslation(SLIDE)
		l.mat:SetMatrix("$basetexturetransform", l.move)
		l.mat:SetFloat("$alpha", k)
		local lit = l.blend == 0 and bright or 1
		if l.r ~= lit * dimR or l.g ~= lit * dimG or l.b ~= lit * dimB then
			l.r, l.g, l.b = lit * dimR, lit * dimG, lit * dimB
			LIGHT.x, LIGHT.y, LIGHT.z = color2(l.r), color2(l.g), color2(l.b)
			l.mat:SetVector("$color2", LIGHT)
		end
		render.SetMaterial(l.mat)
		if l.blend == 2 then render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_REVERSE_SUBTRACT) end
		cam.PushModelMatrix(l.at)
		pushed = true
		l.mesh:Draw()
		pushed = false
		cam.PopModelMatrix()
		if l.blend == 2 then render.OverrideBlend(false) end
	end
	-- (added light on added light: that KH2 draws the flat rim after the flames makes no difference)
	for i = #fxp.live, 1, -1 do fxp.live[i] = nil end
	local d = w.fire
	if not d then
		if not FX.spawn(fxp, set.E.pack .. ".1", { x = w.x, y = w.y, z = w.z }, w.yaw, now, nil, { e = set.fire, owner = ent, cap = 1 }) then return end
		d = fxp.live[#fxp.live]
		w.fire = d
	else
		fxp.live[#fxp.live + 1] = d
	end
	d.t0 = now - (gfr % set.E.len + EPS) / 60
	k = k * (dimR + dimG + dimB) / 3 -- (added light: less of it = darker)
	d.fade0, d.fadeLen = k < 1 and now - (1 - k) or nil, 1
	KH2Sora.FX.draw(FX.frames(fxp, now))
end

-- the eye is outside of w: what is drawn, side 1 = its near part, -1 = the far part
local clipped, wasClip = false, false
local NORMAL = Vector(0, 0, 0)
local function clip(w, side)
	local e, r = EyePos(), set.E.r / Units.KHCM_PER_UNIT
	local x, y = e.x - w.x, e.y - w.y
	local d = math.sqrt(x * x + y * y)
	if d <= r then return false end
	x, y = side * x / d, side * y / d
	NORMAL.x, NORMAL.y = x, y
	wasClip = render.EnableClipping(true)
	render.PushCustomClipPlane(NORMAL, x * w.x + y * w.y + side * r * r / d)
	clipped = true
	return true
end
local function unclip()
	if not clipped then return end
	clipped = false
	render.PopCustomClipPlane()
	render.EnableClipping(wasClip)
end

local cost = { at = 0, n = 0, sum = 0, max = 0, ms = nil } -- ms: the last picture's, whose near side may still come
local again = {} -- the walls whose near side is still to be drawn in this picture -> on the glass
-- behind the wall it is dark, for those who fight inside of it and only on a normal map (cl_bossdark.lua)
local function dark(glass, now)
	local p = LocalPlayer()
	local own = KH2Sora.BossOf and KH2Sora.BossOf(p)
	local late = own == nil and KH2Sora.InBossFight ~= nil and KH2Sora.InBossFight(p) -- (beaten, or his finish scene)
	local at, w, k = p:GetPos(), nil, 0
	for ent, x in pairs(walls) do
		if IsValid(ent) then
			w = w or x
			if not glass and (ent == own or late) and (at.x - x.x) ^ 2 + (at.y - x.y) ^ 2 < (x.r + NEAR) ^ 2 then w, k = x, strength(x, false, now) end
		end
	end
	if w then KH2Sora.BossDark.draw(w.x, w.y, w.z, set.E.r / Units.KHCM_PER_UNIT, k, glass and true or nil) end
end
local function all(glass)
	local now, me = CurTime(), glass and LocalPlayer():GetPos() or nil
	if KH2Sora.BossDark then dark(glass, now) end
	shine()
	for ent, w in pairs(walls) do
		if IsValid(ent) and (not me or (me.x - w.x) ^ 2 + (me.y - w.y) ^ 2 < (w.r + NEAR) ^ 2) then
			if clip(w, -1) then again[ent] = glass end
			one(ent, w, glass, now)
			unclip()
		end
	end
end
local function near()
	local now = CurTime()
	shine()
	for ent, glass in pairs(again) do
		local w = walls[ent]
		if IsValid(ent) and w and clip(w, 1) then
			one(ent, w, glass, now)
			unclip()
		end
	end
end
local ONE = Vector(1, 1, 1)
local function safe(glass, fn)
	if not set or not set.ready then return end
	local t0, tone = SysTime(), render.GetToneMappingScaleLinear()
	render.SetToneMappingScaleLinear(ONE)
	local ok, err = pcall(fn or all, glass)
	unclip()
	if pushed then
		pushed = false
		cam.PopModelMatrix()
	end
	render.SetToneMappingScaleLinear(tone)
	if not ok then
		render.OverrideBlend(false)
		return fail("error: " .. tostring(err))
	end
	if not flag("kh2sora_debug_fx_cost") then cost.ms = nil return end
	local ms, now = (SysTime() - t0) * 1000, CurTime()
	if fn == near then cost.ms = (cost.ms or 0) + ms return end -- (the same picture's second half)
	ms, cost.ms = cost.ms, ms
	if not ms then return end
	cost.n, cost.sum, cost.max = cost.n + 1, cost.sum + ms, math.max(cost.max, ms)
	if now - cost.at >= 1 or now < cost.at then
		KH2Sora.Log("BOSSWALL cost mean=%.3f ms max=%.3f ms n=%d", cost.sum / cost.n, cost.max, cost.n)
		cost.at, cost.n, cost.sum, cost.max = now, 0, 0, 0
	end
end
-- a wall is drawn after him in this picture: true = he is inside of it (a half seen boss: cl_boss.lua BossFaded), false = past it; nil: none
function KH2Sora.BossWallBehind(ent, at)
	local w = walls[ent]
	if not (w and set and set.ready) or render.GetRenderTarget() then return nil end
	return (at.x - w.x) ^ 2 + (at.y - w.y) ^ 2 < (set.E.r / Units.KHCM_PER_UNIT) ^ 2
end
local function drawn(glass)
	safe(glass or false)
	if KH2Sora.BossFaded then KH2Sora.BossFaded() end
end
function draw(depth, sky, sky3d)
	if depth or sky3d or sky3d == nil and sky or render.GetRenderTarget() then return end -- (as cl_arena.lua mainPass)
	for e in pairs(again) do again[e] = nil end
	if KH2Sora.ArenaSkip and KH2Sora.ArenaSkip("bosswall", drawn, true) then return end
	if KH2Sora.TownOrder and KH2Sora.TownOrder.late(drawn) then return end
	drawn(false)
end

function KH2Sora.BossWallNear()
	if next(again) == nil or render.GetRenderTarget() then return end
	safe(nil, near)
	for e in pairs(again) do again[e] = nil end
end

-- ------------------------------------------------------------------ when
local function body(ent) return ent.GetBodyNo ~= nil and ent:GetBodyNo() > 0 end -- one that does not lead
hook.Add("Think", HOOK, function()
	local list = KH2Sora.BossList and KH2Sora.BossList() or NONE
	if #list == 0 then
		if set then drop("boss gone") end
		return
	end
	local E, name, off, any = nil, nil, false, false
	for ent in pairs(walls) do if not IsValid(ent) then walls[ent] = nil end end
	for _, ent in ipairs(list) do -- a boss of several bodies has one wall, of the one who leads; it goes over when another does (sv_bosskin.lua)
		local w = walls[ent]
		if w and body(ent) then
			walls[ent] = nil
			for _, e in ipairs(list) do
				local x, y = Ring.of(e)
				if e ~= ent and not body(e) and x == w.x and y == w.y then walls[e] = walls[e] or w end
			end
		end
	end
	for _, ent in ipairs(list) do
		local n = ent:GetBossName()
		local x, y, z, r = Ring.of(ent)
		if body(ent) then n = "" end
		if KH2Sora.TownArenaHides and KH2Sora.TownArenaHides(ent) then walls[ent] = nil -- (Twilight Town: he fights high over it, out of sight)
		elseif x and n ~= "" and not on(n) then
			walls[ent], off = nil, true
		elseif x and n ~= "" and not bad[ent] then
			local e, why = entry(n)
			if why then return fail(why, ent) end
			if e then
				E, name, any = e, n, true
				local w = walls[ent] or {}
				walls[ent] = w
				w.x, w.y, w.z, w.r, w.yaw = x, y, z, r, ent:GetRingYaw()
			end
		end
	end
	if not any then
		if set then drop(off and "switch" or "boss gone") end
		return
	end
	if not set then set = { E = E, name = name, shapes = {}, corners = 0, ms = 0, frames = 0, co = coroutine.create(build) } end
	if not set.ready then step() end
end)
-- a boss here has a wall, and it is not made yet: KH2's start scene stays black until then (cl_boss.lua)
function KH2Sora.BossWallLoads()
	if set then return not set.ready end
	for _, ent in ipairs(KH2Sora.BossList and KH2Sora.BossList() or NONE) do
		local n = ent.GetBossName and ent:GetBossName() or ""
		if n ~= "" and not bad[ent] and data ~= false and on(n) and entry(n) then return true end
	end
	return false
end
hook.Add("OnScreenSizeChanged", HOOK, function() drop("screen", true) end) -- the meshes are gone then: the next Think makes them again
hook.Add("ShutDown", HOOK, function() drop("shutdown") end)
