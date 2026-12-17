KH2Sora = KH2Sora or {}
-- HUD polygons as meshes (HUD cost, our notes). cl_hud.lua includes this and hands it out as KH2Sora.HudDraw.mesh; the HUD files call
-- HudDraw.keep / batch (cl_hud.lua). Every surface.DrawPoly is a draw of its own; here a whole KH2 animation step is one to a few.
--   M.ready() -> meshes can be used (not: GMod without them, or TEST ONLY kh2sora_test_hudpoly 1 = every polygon by itself, as before)
--   M.begin([flat]) / M.add(mat, blend, verts, r, g, b, a, times): gather polygons (core/hudbatch.lua); M.on = gathering now
--   M.flush(): draw what was gathered, at once, and go on gathering (px, no matrix). M.finish(): the same, then stop
--   M.find(o, a, b) -> entry | nil: the meshes kept for owner table o, keys a, b
--   M.store(o, a, b, anchor, setBlend) -> entry (nil: no more meshes, M.ready() is false from now on; draw it again): what was gathered since begin(), as static meshes; stops gathering
--   M.paint(x, y, sx, sy, blend, e): draws entry e (or, e nil, what was gathered: then stops) at (x, y) px, sx / sy px per unit
--   M.drop(): frees all (HUD off, another look, another screen size, the game ends)
-- Kept meshes: the least recently drawn go first once all together hold more than MAX_QUADS quads or MAX_OBJECTS meshes.
local HudBatch = include("kh2sora/core/hudbatch.lua")

local M = {}
-- ours: a whole Drive (gauge, page, burst, digits 2 to 0, back) must fit, or its steps are built anew each time. Offline over the 28 looks: 88000 to
-- 134000 quads (most: lm0) in 10000 to 20000 IMesh objects (most: tt2); 160000 quads are about 26 MB of vertices
local MAX_QUADS, MAX_OBJECTS = 160000, 24000
local batch, under = HudBatch.new(), nil -- under = the batch a kept piece interrupted
local spare = HudBatch.new()
M.on = false
M.made, M.freed = 0, 0 -- meshes made / kept steps thrown away so far (kh2sora_dbg_hudview)
local none = false -- Mesh() gave nothing once: polygons from then on
local pushed = false -- a matrix is: for M.abort

function M.ready() -- M.cv = kh2sora_test_hudpoly (cl_hud.lua)
	return Mesh ~= nil and mesh ~= nil and not none and not (M.cv and M.cv:GetBool())
end

local VP
local function fill(r, target)
	VP = VP or Vector(0, 0, 0)
	local v = r.v
	if target then mesh.Begin(target, MATERIAL_QUADS, r.n) else mesh.Begin(MATERIAL_QUADS, r.n) end
	for i = 1, r.n * 4 * HudBatch.CORNER, HudBatch.CORNER do
		VP:SetUnpacked(v[i], v[i + 1], 0)
		mesh.Position(VP)
		mesh.TexCoord(0, v[i + 2], v[i + 3])
		mesh.Color(v[i + 4], v[i + 5], v[i + 6], v[i + 7])
		mesh.AdvanceVertex()
	end
	mesh.End()
end

-- runs (a batch, or an entry: r.obj = its mesh)
local function drawRuns(b, setBlend)
	local blend = 0
	for i = 1, b.n do
		local r = b[i]
		if r.blend ~= blend then blend = r.blend; setBlend(blend) end
		render.SetMaterial(r.mat)
		for _ = 1, r.times do
			if r.obj then r.obj:Draw() else fill(r) end
		end
	end
	if blend ~= 0 then setBlend(0) end
end

-- ---------------------------------------------------------------- gathering
function M.begin(flat)
	if M.on then under, batch, spare = batch, spare, nil end
	HudBatch.reset(batch, flat)
	M.on = true
end

-- the batch in hand is done with; the interrupted one goes on
local function stop()
	if under then spare, batch, under = batch, under, nil else M.on = false end
end

function M.abort() -- an error left something open: a batch, the matrix
	if pushed then
		pushed = false
		cam.PopModelMatrix()
	end
	if under then spare, batch, under = batch, under, nil end
	HudBatch.reset(batch)
	M.on = false
end

function M.add(mat, blend, verts, r, g, b, a, times) HudBatch.add(batch, mat, blend, verts, r, g, b, a, times) end

function M.flush(setBlend)
	drawRuns(batch, setBlend)
	HudBatch.reset(batch)
end

function M.finish(setBlend)
	M.flush(setBlend) -- emptied too: after a Mesh() that failed the opener finishes once more
	stop()
end

-- ---------------------------------------------------------------- kept meshes
local index, total, objects = {}, 0, 0 -- [o][a][b] = entry
local head = {} -- the ring of entries: head.nxt = the most recently drawn
head.nxt, head.prv = head, head

local function unlink(e) e.prv.nxt, e.nxt.prv = e.nxt, e.prv end
local function toFront(e)
	e.nxt, e.prv = head.nxt, head
	head.nxt.prv = e
	head.nxt = e
end

local function free(e)
	unlink(e)
	M.freed = M.freed + 1
	total, objects = total - e.quads, objects - e.n
	for i = 1, e.n do e[i].obj:Destroy() end
	local t = index[e.o]
	t[e.a][e.b] = nil
	if next(t[e.a]) == nil then t[e.a] = nil end
	if next(t) == nil then index[e.o] = nil end
end

function M.find(o, a, b)
	local t = index[o]
	t = t and t[a]
	local e = t and t[b]
	if e and head.nxt ~= e then unlink(e); toFront(e) end
	return e
end

function M.store(o, a, b, anchor, setBlend)
	local e = { n = batch.n, quads = 0, o = o, a = a, b = b }
	if anchor then -- a copy: HudSeq writes a long group's anchors over
		local c = anchor.c
		e.anchor = { x = anchor.x, y = anchor.y, c = { c[1], c[2], c[3], c[4] } }
	end
	for i = 1, batch.n do
		local r = batch[i]
		local obj = Mesh(r.mat)
		if not obj then
			none = true
			KH2Sora.Log("HUD meshes: Mesh() gave nothing, polygon by polygon from now on")
			for k = 1, i - 1 do e[k].obj:Destroy() end
			stop()
			if M.on then M.finish(setBlend) end -- what an open batch held already, under what follows
			M.drop()
			return nil
		end
		M.made = M.made + 1
		fill(r, obj)
		e[i] = { mat = r.mat, blend = r.blend, times = r.times, obj = obj }
		e.quads = e.quads + r.n
	end
	stop()
	local t = index[o]
	if not t then t = {}; index[o] = t end
	if not t[a] then t[a] = {} end
	t[a][b] = e
	toFront(e)
	total, objects = total + e.quads, objects + e.n
	while (total > MAX_QUADS or objects > MAX_OBJECTS) and head.prv ~= e do free(head.prv) end
	return e
end

function M.drop()
	while head.nxt ~= head do free(head.nxt) end
end

function M.kept() -- entries, quads, meshes (debug)
	local n, e = 0, head.nxt
	while e ~= head do n, e = n + 1, e.nxt end
	return n, total, objects
end

local mtx
function M.paint(x, y, sx, sy, setBlend, e)
	mtx = mtx or Matrix()
	mtx:SetField(1, 1, sx); mtx:SetField(2, 2, sy)
	mtx:SetField(1, 4, x); mtx:SetField(2, 4, y)
	if under then -- what was gathered before this piece lies under it
		drawRuns(under, setBlend)
		HudBatch.reset(under)
	elseif e and M.on then
		M.flush(setBlend)
	end
	cam.PushModelMatrix(mtx, true)
	pushed = true
	drawRuns(e or batch, setBlend)
	pushed = false
	cam.PopModelMatrix()
	if not e then stop() end
end

return M
