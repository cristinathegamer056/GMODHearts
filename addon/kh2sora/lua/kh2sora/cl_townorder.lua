-- In which order a picture of Twilight Town is put together. KH2 draws all of the map first, its see-through things too (glass, painted light, cloths, smoke), and the effects over it.
-- The engine sorts see-through entities by where they stand, and the town is one entity: a sprite could come before the town's windows; and what draws after the solid things
-- (Data Axel's wall of fire) came before all of them: window frames, signs and painted lines lay sharp over the flames (decided, 2026-12-25). So, in each view:
--     all solid things > the figures' silhouettes > the see-through things of the area behind a passage, then of the one he is in > the town's smoke and water > what waited here
--     (the wall of fire, a half seen boss) > the engine's see-through things > a room's even haze, which lies on all of these (then the smoke comes after it) > our effects, as ever.
-- It hangs on what is asked, never on which file loaded first. PreDrawTranslucentRenderables does it all: the engine calls it after every PostDrawOpaqueRenderables hook. If another
-- addon stops that hook, the town comes when the engine draws its entity, and what waited after the last area; if that does not come either, before our first effect.
--   KH2Sora.TownOrder.solid(n)       the entity of area n was drawn, solid (entities/kh2sora_town.lua)
--   KH2Sora.TownOrder.alpha(n)       the engine asks for its see-through things: drawn unless they are there already
--   KH2Sora.TownOrder.late(fn) -> true | nil     fn() is called when the town's see-through things are there ; nil: no town in this view, or they are: draw now
--   KH2Sora.TownOrder.first(depth, sky, sky3d)   each effect hook of ours calls it first
--   KH2Sora.TownOrder.haze()         cl_town.lua: the see-through things of an area were really drawn (not under a boss's glass): the even haze is owed
--   KH2Sora.TownView                 a number for each view with the town in it (who makes something once for a view)
--   KH2Sora.TownOrder.off()          the town's picture goes (cl_town.lua, cl_townload.lua), any number of times
-- A view may be drawn in the middle of another one: each has its own list, known by its render target, its eye and the way it looks.
-- Without the town: nothing is hooked, nothing waits.
if not CLIENT then return end
local HOOK = "kh2sora_townorder"
local MOST = 4 -- views at once: one may be drawn in the middle of another (another addon's second camera)
local views, now, count, hooked = {}, nil, 0, false
local bad = {} -- mistakes that were told
KH2Sora.TownView = 0

-- the view that is drawn just now: by where it is painted, from where and which way it looks. One of an earlier picture was cut off, and counts for nothing
local function same(v, rt, e, a)
	return v.frame == FrameNumber() and v.rt == rt and v.x == e.x and v.y == e.y and v.z == e.z and v.pitch == a.p and v.yaw == a.y and v.wide == ScrW()
end
local function find()
	local rt, e, a = render.GetRenderTarget(), EyePos(), EyeAngles()
	if not (now and same(now, rt, e, a)) then
		now = nil
		for _, v in ipairs(views) do if same(v, rt, e, a) then now = v break end end
	end
	if now then KH2Sora.TownView = now.id end
	return now
end
local function began()
	local v = find()
	if not v then
		for _, w in ipairs(views) do if not v or w.id < v.id then v = w end end -- (the oldest)
		if #views < MOST then
			v = { list = {}, done = {}, wait = {} }
			views[#views + 1] = v
		end
		local e, a = EyePos(), EyeAngles()
		v.frame, v.rt, v.x, v.y, v.z, v.pitch, v.yaw, v.wide = FrameNumber(), render.GetRenderTarget(), e.x, e.y, e.z, a.p, a.y, ScrW()
	end
	count = count + 1
	v.id, v.open, v.shaded, v.haze, v.smoke = count, true, false, false, false
	for i = #v.list, 1, -1 do v.list[i] = nil end
	for i = #v.wait, 1, -1 do v.wait[i] = nil end
	for n in pairs(v.done) do v.done[n] = nil end
	now, KH2Sora.TownView = v, count
	return v
end

local function draw(v, n)
	if not v.shaded then
		v.shaded = true
		if KH2Sora.TownShadePre then KH2Sora.TownShadePre(false, false, false) end -- (everybody solid has been posed by now)
	end
	v.done[n] = true
	render.SetColorModulation(1, 1, 1) -- (the last solid thing's stay: a black crate's)
	render.SetBlend(1)
	KH2Sora.TownDraw("alpha", n)
end

local function smoke() if KH2Sora.TownFxSmoke then KH2Sora.TownFxSmoke(false, false, false) end end
local function close(v) -- all areas are there
	v.open = false
	v.haze = v.haze and KH2Sora.TownHazeEven ~= nil and KH2Sora.TownHazeEven()
	if v.haze then v.smoke = true else smoke() end
	for i = 1, #v.wait do
		local ok, err = pcall(v.wait[i])
		v.wait[i] = nil
		if not ok and not bad[err] then
			bad[err] = true
			KH2Sora.Log("TOWN order: error: %s", tostring(err))
		end
	end
end

local function all(v)
	local many = KH2Sora.TownMany
	local here, behind = many and many.shown, many and many.beside
	for turn = 1, 3 do
		for _, n in ipairs(v.list) do
			if v.done[n] == false and (turn == 3 or turn == 2 and n ~= here or n == behind) then draw(v, n) end
		end
	end
	close(v)
end

-- (sky alone says nothing: this map has no 3D sky, so GMod says sky = true in the main picture: cl_arena.lua mainPass)
local function pass(depth, sky, sky3d) return not (depth or sky3d or sky3d == nil and sky) end
local function open(depth, sky, sky3d)
	if #views == 0 or not pass(depth, sky, sky3d) then return nil end
	local v = find()
	if v and v.open then all(v) end
	return v
end

local O = {}
function O.first(depth, sky, sky3d)
	local v = open(depth, sky, sky3d)
	if not v then return end
	if v.haze then
		v.haze = false
		KH2Sora.TownHazeOver()
	end
	if v.smoke then
		v.smoke = false
		smoke()
	end
end
function O.haze() if now then now.haze = true end end
function O.solid(n)
	local v = find()
	if not v or not v.open or v.done[n] ~= nil then v = began() end
	v.done[n], v.list[#v.list + 1] = false, n
	if hooked or not (KH2Sora.TownMany or KH2Sora.TownPicture and KH2Sora.TownPicture.single()) then return end -- (somebody without the build: no picture, no hook)
	hooked = true
	hook.Add("PreDrawTranslucentRenderables", HOOK, function(depth, sky, sky3d) open(depth, sky, sky3d) end) -- (says nothing: an answer would stop the see-through things)
end
function O.alpha(n)
	local v = find()
	if not v then return KH2Sora.TownDraw("alpha", n) end
	if v.done[n] == true then return end
	draw(v, n)
	if not v.open then return end
	for _, m in ipairs(v.list) do if v.done[m] == false then return end end
	close(v)
end
function O.late(fn)
	local v = #views > 0 and find() or nil
	if not (v and v.open) then return nil end
	v.wait[#v.wait + 1] = fn
	return true
end
function O.off() -- the town's picture goes
	hook.Remove("PreDrawTranslucentRenderables", HOOK)
	views, now, hooked = {}, nil, false
end
KH2Sora.TownOrder = O
