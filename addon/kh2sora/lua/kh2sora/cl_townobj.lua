-- The moving things of Twilight Town on this screen: the trains behind the houses, the cloths of the Struggle day (plan 2026-12-24, Task 9a).
-- A part of the town's picture: cl_town.lua builds, draws and drops them; this file has no hook, no timer and reads no file of its own.
-- Where they are: core/townobj.lua, by CurTime(), so all players see the same. Pictures and table: gen/town_<key>_pic.lua `objects`.
--   KH2Sora.TownObjBuild(objects, at, piece, keep) -> h | nil    objects = the table's (nil = none: nil); at = {x, y, z} of the area. May run inside a coroutine:
--                                        piece(what) is called between two bits of work; keep(mesh) at once for each mesh (a coroutine that is given up has them)
--                                        h.mats = {[material] = 1 | 255/128 (its colours are KH2's, 128 = 1)}: for the tint of the town's own pictures
--                                        h.moves = {[material] = {u, v}}: pictures that move, rounds a GFR; cl_town.lua moves them
--   KH2Sora.TownObjDraw(h, pass, own)    own = the view stands in the area's axes (cl_town.lua near) ; "solid" | "alpha": after the area's own lists of that pass (EXE), with the town's own light set, no matrix of
--                                        the town pushed. KH2 sorts see-through things by their distance, here they come in the table's order
--   KH2Sora.TownObjDrop(h)               the meshes go (twice does no harm)
-- The tram (objects.tram): its model is built with the others and drawn after them, where cl_towntram.lua says and in the colour it gives. Its pictures are not in h.mats: h.own.
-- One mesh for each model and picture, one matrix for each place. A cloth hangs on more than one bone: its few triangles are set corner by corner.
-- Log: "TOWN moving things= left=", "TOWN no moving things: ..", "TOWN moving things: error: .."
local TownObj = include("kh2sora/core/townobj.lua")
assert(TownObj, "kh2sora: a core file of cl_townobj.lua did not load")

local PLACE, TURN, CORNER = 32, 4096, TownObj.CORNER -- builder/gmod/towndata.py
local FULL = 255 / 128
local PASS = { solid = "solid", cut = "solid", alpha = "alpha", add = "alpha" }
local PIECE = 400 -- corners between two looks at the clock
local LOW = -4000 -- u: far under every ground. KH2 lets a train wait for its next run down there

local function log(...) KH2Sora.Log(...) end
local function nothing() end
local NONE = {}

local function list(l, mat, piece, keep)
	local v, n, r = l.tris, 0, 0
	local d = { mat = mat, bone = l.bone, on = l.on, pass = PASS[l.how] }
	local corners = {}
	for a = 1, #v, CORNER do
		local x, y, z = v[a] / PLACE, v[a + 1] / PLACE, v[a + 2] / PLACE
		n, r = n + 1, math.max(r, x * x + y * y + z * z)
		if l.on then corners[n] = { x, y, z, v[a + 3] / TURN, v[a + 4] / TURN, v[a + 5], v[a + 6], v[a + 7], v[a + 8] }
		else corners[n] = { pos = Vector(x, y, z), u = v[a + 3] / TURN, v = v[a + 4] / TURN, color = Color(v[a + 5], v[a + 6], v[a + 7], v[a + 8]) } end
		if n % PIECE == 0 then piece("corners") end
	end
	d.r = math.sqrt(r)
	if l.on then
		d.corners, d.at = corners, {}
		for i = 1, n do d.at[i] = Vector(0, 0, 0) end
	else
		d.mesh = Mesh(mat)
		keep(d.mesh)
		d.mesh:BuildFromTriangles(corners)
	end
	piece("mesh")
	return d
end

local function build(h, objects, at, piece, keep)
	local ok, why = TownObj.check(objects)
	piece("moving things")
	if not ok then
		log("TOWN no moving things: the table is damaged (%s). Run Setup again", why)
		return nil
	end
	h.x, h.y, h.z, h.things, h.mats, h.moves, h.has = at[1], at[2], at[3], {}, {}, {}, {}
	local function kept(m)
		h.meshes[#h.meshes + 1] = m
		if keep then keep(m) end
	end
	local models, first, left = {}, nil, 0
	local tram = objects.tram
	for i, m in ipairs(objects.models) do
		local lists = {}
		for k, l in ipairs(m.lists) do
			local mat = Material(l.mat)
			piece(l.mat)
			if mat:IsError() then
				first, lists = first or l.mat, nil
				break
			end
			lists[k] = mat
		end
		local has = {}
		for k, l in ipairs(lists and m.lists or {}) do
			has[PASS[l.how]] = true
			local mats = h.mats
			if tram and tram.model == i then
				h.own = h.own or {}
				mats = h.own
			end
			mats[lists[k]] = l.bright and FULL or 1
			if l.u then h.moves[lists[k]] = { u = l.u, v = l.v } end
			lists[k] = list(l, lists[k], piece, kept)
		end
		if lists then lists.has = has end
		models[i] = lists
	end
	for _, o in ipairs(objects.things) do
		if models[o.model] then
			h.things[#h.things + 1] = { o = o, lists = models[o.model], bones = {} }
			for pass in pairs(models[o.model].has) do h.has[pass] = true end
		else left = left + 1 end
	end
	if tram and models[tram.model] then
		h.tram = { lists = models[tram.model], bones = { {} }, about = tram }
		for pass in pairs(h.tram.lists.has) do h.has[pass] = true end
	end
	h.matrix = Matrix()
	log("TOWN moving things=%d left=%d%s", #h.things, left, first and " (the first: " .. first .. ")" or "")
	return h
end

function KH2Sora.TownObjBuild(objects, at, piece, keep)
	if objects == nil then return nil end
	local h = { meshes = {} }
	local ok, got = pcall(build, h, objects, at, piece or nothing, keep)
	if ok then return got end
	KH2Sora.TownObjDrop(h) -- the houses do not hang on them
	log("TOWN no moving things: error: %s", tostring(got))
	return nil
end

local pushed = false
local function cloth(h, l, bones, ax, ay, az)
	local point, at = TownObj.point, l.at
	for i, c in ipairs(l.corners) do -- all of it before mesh.Begin: an error between Begin and End would stop the game's own drawing
		local x, y, z = point(bones[l.on[i]], c[1], c[2], c[3])
		at[i]:SetUnpacked(x + ax, y + ay, z + az)
	end
	render.SetMaterial(l.mat)
	mesh.Begin(MATERIAL_TRIANGLES, #at / 3)
	for i, c in ipairs(l.corners) do
		mesh.Position(at[i])
		mesh.TexCoord(0, c[4], c[5])
		mesh.Color(c[6], c[7], c[8], c[9])
		mesh.AdvanceVertex()
	end
	mesh.End()
end

local function tram(h, t) -- -> its one bone | nil: none stands
	if not (KH2Sora.TownTramShow and KH2Sora.TownTramShow(h.key, t.bones[1], t.about)) then return nil end
	KH2Sora.TownTramDress(h.key, h.own)
	return t.bones
end
local function paint(h, pass, own)
	local e, d, now = EyePos(), EyeVector(), CurTime()
	local ax, ay, az = own and 0 or h.x, own and 0 or h.y, own and 0 or h.z
	local ex, ey, ez = e.x - h.x, e.y - h.y, e.z - h.z
	for i = 1, #h.things + (h.tram and 1 or 0) do
		local t = h.things[i] or h.tram
		local bones = t.lists.has[pass] and (t.o and TownObj.bones(t.o, TownObj.time(t.o, now), t.bones) or not t.o and tram(h, t))
		for _, l in ipairs(bones and t.lists or NONE) do
			if l.pass ~= pass then -- the other pass
			elseif l.on then
				local seen = false
				for _, b in ipairs(bones) do seen = seen or TownObj.seen(b, l.r, ex, ey, ez, d.x, d.y, d.z, LOW) end
				if seen then cloth(h, l, bones, ax, ay, az) end
			else
				local m = bones[l.bone]
				if TownObj.seen(m, l.r, ex, ey, ez, d.x, d.y, d.z, LOW) then
					h.matrix:SetUnpacked(m[1], m[2], m[3], m[4] + ax, m[5], m[6], m[7], m[8] + ay, m[9], m[10], m[11], m[12] + az, 0, 0, 0, 1)
					render.SetMaterial(l.mat)
					cam.PushModelMatrix(h.matrix)
					pushed = true
					l.mesh:Draw()
					pushed = false
					cam.PopModelMatrix()
				end
			end
		end
	end
end

function KH2Sora.TownObjDraw(h, pass, own)
	pass = pass or "solid"
	if not h or h.bad or not h.has[pass] then return end
	local ok, err = pcall(paint, h, pass, own)
	if ok then return end
	if pushed then
		pushed = false
		cam.PopModelMatrix()
	end
	h.bad = true
	log("TOWN moving things: error: %s: not drawn any more", tostring(err))
end

function KH2Sora.TownObjDrop(h)
	if not h then return end
	for _, m in ipairs(h.meshes) do if m:IsValid() then m:Destroy() end end
	h.meshes, h.things, h.tram = {}, {}, nil
end
