KH2Sora = KH2Sora or {}
-- HUD polygons as meshes (HUD cost, our notes). cl_hud.lua includes this and hands it out as KH2Sora.HudDraw.mesh; the HUD files call
-- HudDraw.keep / batch (cl_hud.lua). Every surface.DrawPoly is a draw of its own; here a whole KH2 animation step is one to a few.
--   M.ready() -> meshes can be used (not: GMod without them, or TEST ONLY kh2sora_test_hudpoly 1 = every polygon by itself, as before)
--   M.begin([flat]) / M.add(mat, blend, verts, r, g, b, a, times): gather polygons (core/hudbatch.lua); M.on = gathering now
--   M.flush(): draw what was gathered, at once, and go on gathering (px, no matrix). M.finish(): the same, then stop
--   M.find(o, a, b) -> entry | nil: the meshes kept for owner table o, keys a, b
--   M.store(o, a, b, anchor, setBlend) -> entry (nil: no more meshes, M.ready() is false from now on; draw it again): what was gathered since begin(), as static meshes; stops gathering
--   M.aside(o, a, b, anchor) / M.piece(): as store(), but one mesh for each call of piece() (built ahead, cl_hud.lua); piece() -> true: nothing left
--     to do. One step at a time; one that was drawn (so stored) meanwhile is let go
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
local function corners(r)
	local v = r.v
	for i = 1, r.n * 4 * HudBatch.CORNER, HudBatch.CORNER do
		VP:SetUnpacked(v[i], v[i + 1], 0)
		mesh.Position(VP)
		mesh.TexCoord(0, v[i + 2], v[i + 3])
		mesh.Color(v[i + 4], v[i + 5], v[i + 6], v[i + 7])
		mesh.AdvanceVertex()
	end
end
local function fill(r)
	VP = VP or Vector(0, 0, 0)
	mesh.Begin(MATERIAL_QUADS, r.n)
	corners(r)
	mesh.End()
end
-- runs i .. j (their quads as often as they are drawn: n in all) as one mesh
local function fillAll(b, i, j, target, n)
	VP = VP or Vector(0, 0, 0)
	mesh.Begin(target, MATERIAL_QUADS, n)
	for k = i, j do for _ = 1, b[k].times do corners(b[k]) end end
	mesh.End()
end

-- Added light gives the same in any order, so neighbouring runs of it from one sheet, and a run that is drawn several times, can lie in one
-- mesh: a draw less each. Only where that is few quads (a Drive's burst has thousands). -> the last run that goes with run i, quads, draws
local FEW = 64
local function together(b, i)
	local r = b[i]
	if r.blend ~= 1 or r.n * r.times > FEW then return i, r.n, r.times end
	local j, n = i, r.n * r.times
	while j < b.n do
		local q = b[j + 1]
		if q.blend ~= 1 or q.mat ~= r.mat or n + q.n * q.times > FEW then break end
		j, n = j + 1, n + q.n * q.times
	end
	return j, n, 1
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

-- the entry for batch bt, no mesh in it yet
local function entry(bt, o, a, b, anchor)
	local e = { n = 0, quads = 0, own = 0, o = o, a = a, b = b } -- own = the quads before passes were joined
	for i = 1, bt.n do e.own = e.own + bt[i].n end
	if anchor then -- a copy: HudSeq writes a long group's anchors over
		local c = anchor.c
		e.anchor = { x = anchor.x, y = anchor.y, c = { c[1], c[2], c[3], c[4] } }
	end
	return e
end
-- e's next mesh, from run i of bt on -> the run after it | nil: no more meshes
local function one(bt, e, i)
	local r = bt[i]
	local j, quads, times = together(bt, i)
	local obj = Mesh(r.mat)
	if not obj then
		none = true
		KH2Sora.Log("HUD meshes: Mesh() gave nothing, polygon by polygon from now on")
		for k = 1, e.n do e[k].obj:Destroy() end
		return nil
	end
	M.made = M.made + 1
	if times == 1 then fillAll(bt, i, j, obj, quads) else fillAll({ { v = r.v, n = r.n, times = 1 } }, 1, 1, obj, quads) end
	e.n = e.n + 1
	e[e.n] = { mat = r.mat, blend = r.blend, times = times, obj = obj }
	e.quads = e.quads + quads
	return j + 1
end
local function put(e)
	local o, a = e.o, e.a
	local t = index[o]
	if not t then t = {}; index[o] = t end
	if not t[a] then t[a] = {} end
	t[a][e.b] = e
	toFront(e)
	total, objects = total + e.quads, objects + e.n
	while (total > MAX_QUADS or objects > MAX_OBJECTS) and head.prv ~= e do free(head.prv) end
end

function M.store(o, a, b, anchor, setBlend)
	local e, i = entry(batch, o, a, b, anchor), 1
	while i <= batch.n do
		i = one(batch, e, i)
		if not i then
			stop()
			if M.on then M.finish(setBlend) end -- what an open batch held already, under what follows
			M.drop()
			return nil
		end
	end
	stop()
	put(e)
	return e
end

local waiting, later, laterAt = HudBatch.new(), nil, 1 -- later = the entry of what was put aside, its polygons in waiting
local function letGo()
	if not later then return end
	for k = 1, later.n do later[k].obj:Destroy() end
	later = nil
end
function M.aside(o, a, b, anchor)
	letGo()
	batch, waiting = waiting, batch
	later, laterAt = entry(waiting, o, a, b, anchor), 1
	stop()
end
function M.piece()
	local e = later
	if not e then return true end
	local t = index[e.o]
	t = t and t[e.a]
	if t and t[e.b] then letGo() return true end
	if laterAt <= waiting.n then
		laterAt = one(waiting, e, laterAt)
		if not laterAt then
			later = nil
			M.drop()
			return true
		end
	end
	if laterAt <= waiting.n then return false end
	later = nil
	put(e)
	return true
end

M.drops = 0 -- how often all were thrown away: what is built ahead (cl_hud.lua) begins again
function M.drop()
	M.drops = M.drops + 1
	letGo()
	while head.nxt ~= head do free(head.nxt) end
end

function M.kept() -- entries, quads, meshes (debug)
	local n, e = 0, head.nxt
	while e ~= head do n, e = n + 1, e.nxt end
	return n, total, objects
end

local mtx
local mx, my, msx, msy = 0, 0, 1, 1 -- what mtx holds (each SetField is a call into the engine)
function M.paint(x, y, sx, sy, setBlend, e)
	mtx = mtx or Matrix()
	if sx ~= msx then mtx:SetField(1, 1, sx) msx = sx end
	if sy ~= msy then mtx:SetField(2, 2, sy) msy = sy end
	if x ~= mx then mtx:SetField(1, 4, x) mx = x end
	if y ~= my then mtx:SetField(2, 4, y) my = y end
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
