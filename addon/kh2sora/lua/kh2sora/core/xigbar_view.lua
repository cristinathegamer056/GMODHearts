-- The view through Xigbar's scope, on the screen of the one he aims at (four members plan, G3 lane V). Pure. Where its words come from: head of core/boss_xigbar.lua, core/xigbar_link.lua;
-- the engine's side: cl_boss_xigbar.lua. Under GMod: include("kh2sora/core/xigbar_view.lua"); LuaJIT: require("kh2sora.core.xigbar_view").
-- KH2: camera_begin_scope (EXE) sets where the camera belongs, Link.eye; the shown one follows with the spring every camera of KH2 has (EXE, core/fieldcam.lua), from the
-- picture before it (FOOTAGE: it flies from behind him over his shoulder into the scope). That is the eye alone: what it looks at is set anew in every frame, the shown one too (EXE
-- writes +0x84 and +8), so the aim is always the middle. Its angle of view is the field's, 1.5 rad.
-- Times: now = the server's (s), t = the one everything of the boss is drawn at, a little before it. Places: cm, any axes.
--   View.new() -> V
--   View.tell(V, text, now, fights)     his text, every frame. fights = still in the fight: then the view waits with its end for the drawn moment too
--   View.clear(V)                       he is down, away, or wants no scope: nothing any more, and this scope does not come back
--   View.on(V, t) -> bool
--   View.cam(V, t, o) -> { eye, look, fov, roll (rad) } | nil     o = { start = fn() -> such a table: the picture before it, him = his place, at = what he aims at | false, zoom,
--       wall = fn(from, to) -> place | nil }. The table is used again. Any number of times a frame
--   View.pic(V, now, t) -> seq, frame, x, y | nil      his picture: its number in his script, KH2 frames since it began, units from the middle
--   View.cover(cover, w, h) -> k         how much larger the white is drawn. cover = half of what it hides (gen/scope), w, h = the screen in units
local Link, FieldCam, Params
if include then
	Link, FieldCam, Params = include("kh2sora/core/xigbar_link.lua"), include("kh2sora/core/fieldcam.lua"), include("kh2sora/core/params.lua")
else
	Link, FieldCam, Params = require("kh2sora.core.xigbar_link"), require("kh2sora.core.fieldcam"), require("kh2sora.core.params")
end
local View = {}

local STEP = 1 / 60
local LONG = 0.5 -- s without a picture: it is where it belongs at once (ours)
local WAIT = 0.5 -- s: the drawn time is never farther behind (ours)
local WITH = { [0] = true, [3] = true } -- pictures that begin with the drawn frame, with the view and its end. The rest at once: Break is open from the server's moment on (as the prompts, cl_bosshud.lua)
local GLIDE = 30 -- 1/s: the picture's place comes in whole units (DATA L21364), some of them a second (ours)
View.WHITE = 4 -- his picture for everybody: his room changes behind it
local HALF_H = 208 -- units: half of KH2's screen

local P
local function copy(v) return { x = v.x, y = v.y, z = v.z } end

function View.new() return { over = 0 } end

local function drop(V) V.v, V.til, V.pics, V.c, V.text = nil, nil, nil, nil, V.text end
function View.clear(V)
	if V.v then V.over = V.v.t0 end
	drop(V)
end

function View.tell(V, text, now, fights)
	if text == V.text then return end
	V.text = text
	local v = Link.read(text)
	local scope = v and v.scope and v.t0 > V.over
	if scope then
		if not V.v or V.v.t0 ~= v.t0 then V.c = nil end
		V.v, V.til = v, nil
	elseif V.v then
		if fights then V.til = V.til or now else V.v, V.c = nil, nil end
	end
	if not v or v.seq < 0 or v.scope and not scope then
		V.pics = nil
		return
	end
	local p = V.pics
	if not p or p.seq ~= v.seq or p.t ~= v.t then
		local same = p and p.seq ~= View.WHITE and v.seq ~= View.WHITE -- (his script changes one picture; the white is one of its own)
		V.pics = { seq = v.seq, t = v.t, x = same and p.x or v.x, y = same and p.y or v.y, at = now, before = p }
	end
	p = V.pics
	if p.before then p.before.before = nil end
	p.tx, p.ty = v.x, v.y
end

function View.on(V, t)
	local v = V.v
	if not v or t < v.t0 then return false end
	if V.til and (t >= V.til or V.til - t > WAIT) then
		View.clear({ v = nil, over = 0 })
		V.over, V.v, V.til, V.c = v.t0, nil, nil, nil
		return false
	end
	return true
end

local function aims(c, o, v)
	if o.at then c.at, c.zoom = copy(o.at), o.zoom end
	if o.him then c.him = copy(o.him) end
	local a, at = c.him, c.at
	if not (a and at) then return end
	c.lookT = copy(at)
	local x, y, z = Link.eye(a.x, a.y, a.z + v.height, at.x, at.y, at.z, c.zoom or Link.ZOOM, v.closeup)
	c.eyeT = { x = x, y = y, z = z }
	local w = o.wall and o.wall(c.lookT, c.eyeT)
	if w then c.eyeT = copy(w) end
end

local function mix(a, b, k, o)
	o.x, o.y, o.z = a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k, a.z + (b.z - a.z) * k
	return o
end
function View.cam(V, t, o)
	if not View.on(V, t) then return nil end
	P = P or FieldCam.preset(0)
	local v, c = V.v, V.c
	if not c then
		local s = o.start()
		c = { eye = copy(s.eye), look = copy(s.look), fov = s.fov, roll = s.roll or 0, fovT = Params.camFovH.value, prevFovT = Params.camFovH.value, t = t, left = 0, out = { eye = {}, look = {} } }
		c.lookT, c.eyeT = c.look, c.eye
		c.was = { eye = c.eye, look = c.look, fov = c.fov, roll = c.roll }
		aims(c, o, v)
		c.look, c.prevEyeT = c.lookT, c.eyeT
		c.was.look = c.look
		V.c = c
	end
	local dt = t - c.t
	if dt > 0 then
		c.t = t
		if dt > LONG then
			aims(c, o, v)
			c.eye, c.look, c.prevEyeT, c.fov, c.roll, c.left = c.eyeT, c.lookT, c.eyeT, c.fovT, 0, 0
			c.was = { eye = c.eye, look = c.look, fov = c.fov, roll = 0 }
			dt = 0
		end
		c.left = c.left + dt
		local k = FieldCam.follow_k(nil, P)
		while c.left >= STEP - 1e-9 do
			c.left = math.max(0, c.left - STEP)
			c.was = { eye = c.eye, look = c.look, fov = c.fov, roll = c.roll }
			c.prevEyeT, c.prevFovT = c.eyeT, c.fovT
			aims(c, o, v)
			c.look = c.lookT
			c.eye = FieldCam.spring(c.eye, c.eyeT, c.prevEyeT, k, P.springRest)
			FieldCam.lens(c, k, P)
		end
	end
	local w, r, n = c.was, c.out, c.left / STEP
	mix(w.eye, c.eye, n, r.eye); mix(w.look, c.look, n, r.look)
	r.fov, r.roll = w.fov + (c.fov - w.fov) * n, w.roll + (c.roll - w.roll) * n
	local at = o.wall and o.wall(r.look, r.eye)
	if at then r.eye.x, r.eye.y, r.eye.z = at.x, at.y, at.z end
	return r
end

function View.pic(V, now, t)
	local p = V.pics
	if not p then return nil end
	local clock = WITH[p.seq] and t or now
	if clock < p.t and WITH[p.seq] then
		p = p.before
		if not p then return nil end
		clock = WITH[p.seq] and t or now
	elseif p.before then p.before = nil end
	local k = p.at and p.at < now and 1 - math.exp((p.at - now) * GLIDE) or 0
	p.at = now
	p.x, p.y = p.x + (p.tx - p.x) * k, p.y + (p.ty - p.y) * k
	return p.seq, math.max(0, (clock - p.t) * 60), p.x, p.y
end

function View.cover(cover, w, h) return math.max(1, w / 2 / cover, h / 2 / HALF_H) end

return View
