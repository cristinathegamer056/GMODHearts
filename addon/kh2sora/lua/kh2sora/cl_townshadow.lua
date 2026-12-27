-- The figures' shadows on Twilight Town's ground (D-TOWN-12; plan 2026-12-24, Task 16). The town's streets are our own meshes, so the engine's shadows do not fall on
-- them. The silhouettes are those of the boss arenas (cl_arenashadow.lua, core/arenashadow.lua: from straight above, as KH2 does everywhere); the ground they lie on, whose
-- they are and how often they are made: core/townshadow.lua. How dark: the area's own number for the ground under his feet (cl_townsky.lua TownDark).
-- Nothing runs before cl_town.lua calls it, and it lives as long as the town's picture: who has no picture of the town gets none.
--   KH2Sora.TownShadeTake(t, at, piece)   while the picture is built: t = its table, at = the area's place ; TownShadeOn() it is all there ; TownShadeOff() it goes, any number of times
--   KH2Sora.TownShadeLay()                cl_town.lua, in the see-through pass, in the area's own place: over the street and its patches, under all else that is see-through
-- Several areas (cl_townload.lua): TownShadeTake(.., keep) puts what it takes into keep.shadow and leaves the one that is seen alone ; TownShadeShow(shadow | nil): from now on
--                                         that ground (nil: none) ; TownShadeFree(shadow)
-- When: the silhouettes are made before the see-through pass of the screen's own picture (everybody has been posed and drawn by then), and laid in that pass.
-- On a boss's glass platform nothing here runs while it covers the town: the arena has its own (KH2Sora.ArenaCovers).
-- Who (the skateboard under a rider is in his own silhouette, a parked one is a thing): players, NPCs, NextBots, bosses with their weapons, thrown Keyblades, a beaten Sora; then ragdolls, props, vehicles and dropped weapons (KH2 has none of those). As in the
-- arenas whoever is not drawn himself has none (first person), nor a Shadow or a Neoshadow (KH2 gives them none: core/mobview.lua). Not: what other addons make up as entities of their own.
-- After a reset of the graphics, or back by alt-tab, the page may be empty (cl_rtback.lua): all silhouettes are made anew at once. One that shows in nothing is over after a
-- second, when resting things are made anew anyway.
-- Hundreds of props: their places are asked every LOOK s, and in a picture only those that get a shadow are asked again (they may have been pushed).
-- A mistake in somebody's draw leaves out only him for as long as the town stands; in the draws of KINDS different kinds: something is wrong with ours, all are off.
-- Setting: kh2sora_town_shadows 1 = shadows in the town, 0 = none (this client only). Log: "TOWN shadows faces=", "TOWN shadows: none in this build", "TOWN shadows: <class> left out: ..", "TOWN shadows off: error: .."
-- kh2sora_debug_fx_cost 1: once a second "TOWN shadows n= mean= ..", as the arena's
local T, Shadow, Actor = include("kh2sora/core/townshadow.lua"), include("kh2sora/core/arenashadow.lua"), include("kh2sora/core/actor.lua")
local MobView = include("kh2sora/core/mobview.lua")
assert(T and Shadow and Actor and MobView, "kh2sora: a core file of cl_townshadow.lua did not load")

local cv = CreateClientConVar("kh2sora_town_shadows", "1", true, false, "On the map gm_twilight_town: 1 = everybody has a shadow on the streets, 0 = none, which is faster (this client only)", 0, 1)
local HOOK = "kh2sora_townshadow"
local LOOK = 0.25 -- s between two looks for new ones
local FIGURE = { kh2sora_bossally = true, kh2sora_float = true } -- beside players, NPCs, NextBots and bosses
local PROP = { prop_physics = true, prop_physics_multiplayer = true, prop_physics_override = true, prop_ragdoll = true, kh2sora_board = true }
local SMALL, LARGE = 4, 200 -- u: half of a thing from corner to corner; smaller and larger ones have none (ours: a wall of a house is coarse on 128 pixels)
local ROUND = Shadow.HALF * 2 ^ 0.5 -- u: as far as a figure's shadow goes round him
local TALL = 72 -- u: a figure
local AHEAD, SLACK = 400, 64 -- u: so much farther are they looked at (he and they may run between two looks: 1,600 u a second); so far may a thing have gone since
local KINDS = 3

local ground, place, on = nil, nil, false
local more = nil -- the area behind a passage near by (cl_townload.lua): { shadow = as keep.shadow, has(x, y, z) = that place is in it, side(x, y, z) = u over the passage's middle to its side | nil: not
-- in the passage, nx, ny = the way there }. Who is in it has his shadow on its ground; in the passage's middle each area has its half of it, as KH2's own two grounds are the same there
local by, by2 = {}, {}
local known, blades, lookAt = {}, {}, 0 -- [entity] = { key, ent, kind, thing, draw, .. }: whoever can have one ; thrown Keyblades
local close = {} -- the things not too far for a shadow at the last look, the nearest first
local bad, kinds = {}, 0 -- [class]: its draw makes mistakes ; how many of them
local list, due, out, count, frame, ms = {}, {}, {}, 0, 0, 0 -- this picture's
local eye, ahead
local rtN = nil -- cl_rtback.lua: how often he had been away when the page was painted

local function log(...) KH2Sora.Log(...) end

-- ------------------------------------------------------------------ who
local function kindOf(e) -- "figure" | "thing" | nil
	local class = e:GetClass()
	if FIGURE[class] or e.kh2sora_ally or Actor.is(e) then return "figure" end
	if PROP[class] or e:IsRagdoll() or e:IsVehicle() or e:IsWeapon() then return "thing" end
end
local locate
local function nearer(a, b) return a.d < b.d end
local function look()
	lookAt = RealTime() + LOOK
	for e in pairs(known) do if not IsValid(e) then known[e] = nil end end
	local A = KH2Sora.ArenaShadow
	for _, e in ipairs(ents.GetAll()) do
		local what = not known[e] and kindOf(e)
		if what then
			local f = A.of(e, e:IsPlayer() and function() e:DrawModel() end or function() A.other(e) end)
			f.key, f.thing, f.rag = e, what == "thing", e:IsRagdoll()
			known[e] = f
		end
	end
	for i = #close, 1, -1 do close[i] = nil end
	for e, f in pairs(known) do
		if e.kh2sora_boss and e.GetBossName then f.kind = e:GetBossName() end -- (his name may come later than he)
		f.none = e.kh2sora_mob == true and not MobView.shadow(f.kind)
		local at = e:GetPos()
		f.d = math.sqrt((at.x - eye.x) ^ 2 + (at.y - eye.y) ^ 2 + (at.z - eye.z) ^ 2)
		f.away = f.d > Shadow.FAR + AHEAD
		if f.thing and not f.away and not f.out then
			if not f.rag then
				local lo, hi = e:OBBMins(), e:OBBMaxs()
				f.half = math.sqrt((hi.x - lo.x) ^ 2 + (hi.y - lo.y) ^ 2 + (hi.z - lo.z) ^ 2) / 2
			end
			locate(f)
			close[#close + 1] = f
		end
	end
	table.sort(close, nearer)
end

local function shown(e, f)
	if e:IsDormant() or e:GetNoDraw() then return false end
	if e:IsPlayer() then return e:Alive() and e:GetObserverMode() == OBS_MODE_NONE and (e ~= LocalPlayer() or e:ShouldDrawLocalPlayer()) end
	return not (e:IsWeapon() and IsValid(e:GetOwner())) -- (what somebody holds is in his own shadow)
end

-- where he is, against the area's place: f.x, y, z (z = his feet)
function locate(f)
	local e = f.ent
	if e and f.thing and not f.rag then
		local lo, hi = e:WorldSpaceAABB()
		f.at = f.at or Vector()
		f.at:SetUnpacked((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2)
		f.x, f.y, f.z = f.at.x - place.x, f.at.y - place.y, lo.z - place.z
		return
	end
	local at = e and e:GetPos() or f.at
	if f.thing then f.at = at end
	f.x, f.y, f.z = at.x - place.x, at.y - place.y, at.z - place.z
end
local function rests(f) -- as it was when its silhouette was made
	local a, r = f.ent:GetAngles(), f.rest
	return r ~= nil and math.abs(r[1] - f.x) + math.abs(r[2] - f.y) + math.abs(r[3] - f.z) < 0.05 and math.abs(r[4] - a.p) + math.abs(r[5] - a.y) + math.abs(r[6] - a.r) < 0.2
end

-- the ground under a place of `place`'s axes, of the area it is in
local function floorAt(x, y, z)
	if more and more.has(x + place.x, y + place.y, z + place.z) then
		local p = more.shadow.place
		local h = T.floor(more.shadow.ground, x + place.x - p.x, y + place.y - p.y, z + place.z - p.z)
		return h and h + p.z - place.z
	end
	return T.floor(ground, x, y, z)
end
local function lay(f, r)
	local x, y, low, high = f.x + r.ox, f.y + r.oy, f.z - Shadow.HIGH - TALL, f.z + TALL
	if not more then return T.lay(ground, x, y, r.half, low, high, f.level, r, f.g, out, count) end
	local wx, wy, wz, p = x + place.x, y + place.y, f.z + place.z, more.shadow.place
	local s = more.side(wx, wy, wz)
	local both = s and math.abs(s) < r.half * 2 ^ 0.5
	local there = both or more.has(wx, wy, wz)
	local n = count
	if both or not there then
		by[1], by[2], by[3], by[4], by[5], by[6] = 0, 0, 0, more.nx, more.ny, both and more.nx * x + more.ny * y - s or math.huge
		n = T.lay(ground, x, y, r.half, low, high, f.level, r, f.g, out, n, both and by or nil)
	end
	if there then
		x, y = wx - p.x, wy - p.y
		by2[1], by2[2], by2[3], by2[4], by2[5], by2[6] = p.x - place.x, p.y - place.y, p.z - place.z, -more.nx, -more.ny, both and s - more.nx * x - more.ny * y or math.huge
		n = T.lay(more.shadow.ground, x, y, r.half, wz - p.z - Shadow.HIGH - TALL, wz - p.z + TALL, f.level, r, f.g, out, n, by2)
	end
	return n
end

-- ------------------------------------------------------------------ a picture
-- by where it was at the last look, numbers only: can it have a shadow on the screen
local function perhaps(f)
	if not f.rag and (f.half < SMALL or f.half > LARGE) then return false end
	local ex, ey, ez = eye.x - place.x, eye.y - place.y, eye.z - place.z
	if (f.x - ex) ^ 2 + (f.y - ey) ^ 2 + (f.z - ez) ^ 2 > (Shadow.FAR + SLACK) ^ 2 then return false end
	local floor = floorAt(f.x, f.y, f.z) or f.z
	return f.z - floor < Shadow.HIGH + SLACK and T.seen(ex, ey, ez, ahead.x, ahead.y, ahead.z, f.x, f.y, floor, (f.half or Shadow.HALF) * 2 ^ 0.5 + SLACK)
end

local function ask(f, A)
	local e = f.ent
	f.alpha = e and A.alpha(e) or 1
	if e and e:GetRenderMode() ~= RENDERMODE_NORMAL then f.alpha = f.alpha * e:GetColor().a / 255 end
	if f.alpha <= 0 or A.bare(e) then return end
	locate(f)
	local ex, ey, ez = eye.x - place.x, eye.y - place.y, eye.z - place.z
	f.d = math.sqrt((f.x - ex) ^ 2 + (f.y - ey) ^ 2 + (f.z - ez) ^ 2)
	if f.d >= Shadow.FAR then return end
	local r = A.kept(f.key)
	if not r then f.rest = nil end -- (somebody else has had its place on the page)
	-- over nothing that takes shadows: as KH2, which then takes his own height for the ground's (EXE)
	local floor = floorAt(f.x + (r and r.mx or 0), f.y + (r and r.my or 0), f.z) or f.z
	local round = f.half and f.half * 2 ^ 0.5 or r and r.half * 2 ^ 0.5 or ROUND
	if not T.seen(ex, ey, ez, ahead.x, ahead.y, ahead.z, f.x + (r and r.ox or 0), f.y + (r and r.oy or 0), floor, round) then return end
	local dark, level = 1, 0
	if KH2Sora.TownDark then dark, level = KH2Sora.TownDark(e, f.at) end
	f.g = math.floor(Shadow.strength(Shadow.lift(f.z, r and r.hip and f.z + r.hip, floor), f.d, dark) * f.alpha * 255 + 0.5)
	if f.g < 1 then return end
	f.level, f.made, f.still = level, r and r.made, f.thing and r ~= nil and rests(f)
	list[#list + 1] = f
end

local function failed(f, err)
	if KH2Sora.TownUnlight then KH2Sora.TownUnlight() end
	f.out = true
	local kind = IsValid(f.ent) and f.ent:GetClass() or "a thrown Keyblade"
	if bad[kind] then return end
	bad[kind], kinds = true, kinds + 1
	log("TOWN shadows: %s left out: %s", kind, tostring(err))
end

local function take(A)
	eye, ahead = EyePos(), EyeVector()
	if RealTime() >= lookAt then look() end
	for i = #list, 1, -1 do list[i] = nil end
	for e, f in pairs(known) do
		if not (f.thing or f.away or f.out or f.none) and IsValid(e) and shown(e, f) then ask(f, A) end
	end
	for i, b in ipairs(KH2Sora.LimitThrown and KH2Sora.LimitThrown() or {}) do
		local f = blades[i] or { key = "blade" .. i, kind = "weapon", thing = false }
		blades[i] = f
		f.at, f.draw = b.at, b.draw
		if not f.out then ask(f, A) end
	end
	for _, f in ipairs(close) do
		if #list >= T.MOST then break end
		if not f.out and perhaps(f) and IsValid(f.ent) and shown(f.ent, f) then ask(f, A) end
	end
	T.pick(list)
	for _, f in ipairs(list) do
		local r = A.kept(f.key)
		if r then A.use(r) end
	end
	local now = CurTime()
	T.due(list, now)
	for i = #due, 1, -1 do due[i] = nil end
	for _, f in ipairs(list) do if f.due then due[#due + 1] = f end end
	A.keep(due, place, now, failed)
	if kinds >= KINDS then error("the draws of " .. kinds .. " different kinds fail", 0) end
	if KH2Sora.TownUnlight then KH2Sora.TownUnlight() end -- (whoever hid a player after cl_townsky.lua's hook: no PostPlayerDraw came)
	for _, f in ipairs(due) do
		if f.thing and not f.out then
			local a = f.ent:GetAngles()
			f.rest = { f.x, f.y, f.z, a.p, a.y, a.r }
		end
	end
	for _, f in ipairs(list) do
		local r = A.kept(f.key)
		if r and not r.none then count = lay(f, r) end
	end
end

local function fail(err)
	local A = KH2Sora.ArenaShadow
	A.clean()
	if KH2Sora.TownUnlight then KH2Sora.TownUnlight() end
	KH2Sora.TownShadeOff()
	log("TOWN shadows off: error: %s", tostring(err))
end

-- (sky alone says nothing: this map has no 3D sky, so GMod says sky = true in the main picture: cl_arena.lua mainPass)
local took = nil
local function pre(depth, sky, sky3d)
	if depth or sky3d or sky3d == nil and sky or render.GetRenderTarget() then return end
	local view = KH2Sora.TownView
	if view ~= nil and view == took then return end -- (cl_townorder.lua has asked already, or it is a view without the town)
	took = view
	local A = KH2Sora.ArenaShadow
	count, frame = 0, FrameNumber()
	if not cv:GetBool() then return A.forget() end
	if KH2Sora.ArenaCovers and KH2Sora.ArenaCovers() then return end
	local n = KH2Sora.RtBack and KH2Sora.RtBack.n
	if n ~= rtN then
		rtN = n
		A.forget()
	end
	local t0 = SysTime()
	local ok, err = pcall(take, A)
	ms = (SysTime() - t0) * 1000
	if not ok then fail(err) end
end

function KH2Sora.TownShadeLay()
	if not on or count == 0 or frame ~= FrameNumber() or render.GetRenderTarget() then return end
	local ok, err = pcall(KH2Sora.ArenaShadow.paint, out, count, #list, ms)
	if not ok then fail(err) end
end

-- ------------------------------------------------------------------ when
function KH2Sora.TownShadeOff()
	hook.Remove("PreDrawTranslucentRenderables", HOOK)
	KH2Sora.TownShadePre = nil
	if ground and KH2Sora.ArenaShadow then KH2Sora.ArenaShadow.forget() end
	ground, place, on, more = nil, nil, false, nil
	known, blades, lookAt, list, due, out, count, close, bad, kinds = {}, {}, 0, {}, {}, {}, 0, {}, {}, 0
end

function KH2Sora.TownShadeTake(t, at, piece, keep)
	if not keep then KH2Sora.TownShadeOff() end
	local G = type(t.shade) == "table" and T.ground(t.shade.faces) or nil
	piece("shadows")
	if not G then return log("TOWN shadows: none in this build (it is older, or its table is broken). Run Setup again") end
	local where = { x = at[1], y = at[2], z = at[3], yaw = 0 }
	if keep then keep.shadow = { ground = G, place = where } else ground, place = G, where end
end

function KH2Sora.TownShadeOn()
	if on or not ground or not KH2Sora.ArenaShadow then return end
	on = true
	hook.Add("PreDrawTranslucentRenderables", HOOK, pre)
	KH2Sora.TownShadePre, took = pre, nil -- (the town's see-through things need them first: cl_townorder.lua)
	log("TOWN shadows faces=%d", #ground.tri)
end

function KH2Sora.TownShadeShow(o, second)
	if o and on and (o.ground == ground or more and more.shadow == o) then -- (over the passage's middle: who has a shadow and its silhouette stay)
		if o.ground ~= ground then
			for _, f in pairs(known) do f.rest = nil end -- (his place in the old one's axes)
			lookAt = 0
		end
		ground, place, more = o.ground, o.place, second
		return
	end
	KH2Sora.TownShadeOff()
	if not o then return end
	ground, place, more = o.ground, o.place, second
	KH2Sora.TownShadeOn()
end
function KH2Sora.TownShadeFree(o)
	if more and more.shadow == o then more = nil end
	if o.ground == ground then KH2Sora.TownShadeOff() end
end
