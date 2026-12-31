-- Sora floats where he died, client (D-BOSS-89 to 91; core/floating.lua, sv_float.lua, entities/kh2sora_float.lua).
--   Roxas: his hair and clothes by KH2's own Game Over motion of him (roxas/sora_moves.mdl has it from this build on; before: physics, which hardly moves there).
--   Drawn: a body of his own (the entity's model) with his parts but the Keyblade on it, all in KH2's Game Over motion; from his last drawn pose with
--   the models' longest fade, while he rises to his place. GMod's ragdoll of him is hidden, not removed (other addons may look for it). Crown and
--   face as in life (sh_crown.lua, cl_face.lua ask FloatOf). His shadow is ours (Floating.ground, .shade):
--   GMod's comes from an entity's own drawn model and none came of this one (seen live, 2026-12-22); a soft one on the floor under him, slopes too, none
--   high in the air or in water.
--   This PC's build has no such motion (or no Sora at all): nothing here, his ragdoll shows as before.
--   His own view while he is dead: a quiet camera round him (Floating.view), mouse and right stick turn it. It is put behind the gamemode's CalcView, so
--   every other addon's CalcView hook has the picture before it, and a gamemode that changes the view itself, spectating or a view entity (camera
--   tools) keep it too. GMod's own would look out of the hidden ragdoll's eyes.
--   KH2Sora.FloatOf(ply) -> { ent, body, skin, pick } | nil     he floats on this screen now
-- Log: "FLOAT no motion in this PC's build: ragdolls"
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Floating = include("kh2sora/core/floating.lua")
local FieldCam = include("kh2sora/core/fieldcam.lua")
local MM = include("kh2sora/core/movemath.lua")
assert(Floating and FieldCam and MM, "kh2sora: a core file of cl_float.lua did not load")

CreateClientConVar("kh2sora_float", "1", true, true, "1 = when you are beaten as Sora you float in the air (KH2's Game Over motion), 0 = you fall as a ragdoll", 0, 1)

local rags = {} -- player -> his ragdoll while it is hidden for him: shown again when he is dead and floats no more (a map cleanup, an error here)
local floats = {} -- entity -> { ent, ply, body, list = { models }, skin, look, n, pick } | false: this PC cannot show it
local said = false

local function remove(st)
	for _, c in ipairs(st and st.list or {}) do
		if IsValid(c) then c:Remove() end
	end
end
function KH2Sora.FloatAdd(ent) if not floats[ent] then floats[ent] = {} end end
function KH2Sora.FloatGone(ent)
	remove(floats[ent])
	floats[ent] = nil
end

local function model(path)
	if not KH2Sora.HasFile(path) then return nil end
	local c = ClientsideModel(path, RENDERGROUP_OPAQUE)
	if not IsValid(c) then return nil end
	c:SetNoDraw(true) -- drawn from the entity's Draw only
	c:SetPlaybackRate(0)
	return c
end
local function clothes(st) -- Roxas in a Drive Form's clothes (sh_costume.lua): a skin of all his parts
	local n = st.skin and KH2Sora.OutfitSkin and KH2Sora.OutfitSkin(st.ply) or 0
	if n ~= st.clothes then
		st.clothes = n
		for i = 2, #st.list do st.list[i]:SetSkin(n) end
	end
	return st
end
-- -> his state with a body, or nil
local function ready(ent)
	local st = floats[ent]
	if st == nil and IsValid(ent) then st = {}; floats[ent] = st end -- (the engine made the entity anew)
	if not st then return nil end
	if st.body then
		local whole = true
		for _, c in ipairs(st.list) do whole = whole and IsValid(c) end
		if whole and st.look.char == KH2Sora.LookOf(st.ply) then return clothes(st) end -- (else: a part the engine took, another character or costume: all anew)
		remove(st)
		st.body = nil
	end
	local ply = ent:GetPly()
	if not IsValid(ply) then return nil end -- (not known yet)
	local body = model(ent:GetModel() or "")
	local id = body and body:LookupSequence(Floating.SEQ)
	if not id or id < 0 then
		if body then body:Remove() end
		floats[ent] = false
		if not said then said = true; KH2Sora.Log("FLOAT no motion in this PC's build: ragdolls") end
		return nil
	end
	st.ent, st.ply, st.body, st.list, st.n = ent, ply, body, { body }, 0
	st.look = KH2Sora.DeathLook(ply) -- cl_parts.lua: his parts, how he was drawn last
	local was = st.look.name and body:LookupSequence(st.look.name)
	if not was or was < 0 then st.look.name = nil end -- (a motion only a Drive Form has: no pose to come from, at once in the new one)
	st.ground, st.bones = nil, nil
	st.skin, st.clothes = nil, 0
	local moves = #st.look.mdls > 0 and st.look.moves and model(st.look.moves) or nil
	local fl = moves and moves:LookupSequence(Floating.SEQ)
	if moves and (not fl or fl < 0) then moves:Remove(); moves = nil end -- (a build from before it)
	st.own = moves ~= nil
	local function hang(mdls, own, look)
		for i, m in ipairs(mdls) do
			local c = i == #mdls and own or model(m)
			if c then
				c:SetParent(body)
				c:SetPos(body:GetPos())
				c:SetAngles(body:GetAngles())
				c:AddEffects(EF_BONEMERGE)
				st.list[#st.list + 1] = c
				if m == st.look.skin then st.skin = c end
				if look and KH2Sora.OutfitDress then KH2Sora.OutfitDress(c, look) end
			end
		end
	end
	hang(st.look.mdls, moves, st.look.skin and st.look.char)
	if st.look.skin and st.look.plain and #st.list <= #st.look.mdls then -- never half of Roxas or a costume (cl_parts.lua whole)
		for i = #st.list, 2, -1 do st.list[i]:Remove(); st.list[i] = nil end
		st.skin, st.own = nil, false
		hang(st.look.plain)
	end
	return clothes(st)
end
function KH2Sora.FloatOf(ply)
	for ent in pairs(floats) do
		if IsValid(ent) and ent:GetPly() == ply and not ply:Alive() then return ready(ent) end
	end
	return nil
end

local function age(ent) return math.max(0, CurTime() - ent:GetT0()) end
local function lower(ent) -- u: the arena is gone, he lies on the map's ground (D-BOSS-688)
	local t = ent.GetRest and ent:GetRest() or 0
	return t > 0 and ent:GetRestBy() * Floating.ease(math.max(0, CurTime() - t)) or 0
end
local function placeOf(ent, st)
	local fall = ent.GetFall and ent:GetFall() or 0 -- (D-BOSS-657)
	local k = fall > 0 and Floating.ease(age(ent), fall) or (ent:GetCut() or st.late) and 1 or Floating.ease(age(ent))
	local a, p, by = ent:GetAngles(), ent:GetPos(), lower(ent)
	if k < 1 then p, a = LerpVector(k, ent:GetFrom(), p), LerpAngle(k, Angle(0, ent:GetFromYaw(), 0), a) end
	return by > 0 and Vector(p.x, p.y, p.z - by) or p, a
end

local function pose(list, name, cycle)
	for _, c in ipairs(list) do
		if c.kh2sora_seqName ~= name then
			c.kh2sora_seqName = name
			local id = c:LookupSequence(name)
			if not id or id < 0 then id = c:LookupSequence(Floating.SEQ) end -- (Roxas has fewer moves of his own)
			if id and id >= 0 then c:ResetSequence(id) end
		end
		c:SetPlaybackRate(0)
		c:SetCycle(cycle)
	end
end

-- his body from above: two bones and how thick (u) he is between them (DATA bones as builder/gmod/phys.py names them)
local LINES = { { "b000", "b067", 14 }, { "b067", "b140", 11 }, { "b140", "b140", 15 }, { "b000", "b012", 9 }, { "b012", "b015", 7 }, { "b000", "b041", 9 }, { "b041", "b044", 7 },
	{ "b067", "b079", 6 }, { "b079", "b080", 5 }, { "b067", "b171", 6 }, { "b171", "b172", 5 } }
local shadowMat
local SHADOW_SEEN = 2000 -- u from the eye
local OVER = Vector(0, 0, 0) -- used again: the engine copies it
local function shadow(ent, st)
	if st.ground == nil then
		local at = ent:GetPos()
		st.ground = Floating.ground({ x = at.x, y = at.y, z = at.z, yaw = ent:GetAngles().y,
			line = function(a, b)
				local tr = KH2Sora.MapLine({ start = Vector(a.x, a.y, a.z), endpos = Vector(b.x, b.y, b.z),
					filter = function(e) return string.sub(e:GetClass(), 1, 5) == "func_" end }) -- the map; what can move away is no floor for it
				return tr.StartSolid and 0 or tr.Fraction, tr.StartSolid == true
			end,
			wet = function(p) return bit.band(util.PointContents(Vector(p.x, p.y, p.z)), CONTENTS_WATER) ~= 0 end }) or false
	end
	local g = st.ground
	if not g or st.body:GetPos():DistToSqr(EyePos()) > SHADOW_SEEN * SHADOW_SEEN then return end
	local by = lower(ent)
	if by ~= (g.by or 0) then -- (nearer to it: darker and sharper)
		for i = 1, g.nx * g.ny do if g[i] then g[i].h = math.max(0, g[i].h + (g.by or 0) - by) end end
		g.by = by
	end
	st.bones = st.bones or {}
	st.caps = st.caps or {}
	local n = 0
	for _, l in ipairs(LINES) do
		local a, b = st.bones[l[1]], st.bones[l[2]]
		if a == nil then a = st.body:LookupBone(l[1]) or false; st.bones[l[1]] = a end
		if b == nil then b = st.body:LookupBone(l[2]) or false; st.bones[l[2]] = b end
		local m, k = a and st.body:GetBoneMatrix(a), b and st.body:GetBoneMatrix(b)
		if m and k then
			n = n + 1
			local p, q, c = m:GetTranslation(), k:GetTranslation(), st.caps[n] or {}
			c[1], c[2], c[3], c[4], c[5] = p.x, p.y, q.x, q.y, l[3]
			st.caps[n] = c
		end
	end
	for i = n + 1, #st.caps do st.caps[i] = nil end
	local dark, some = Floating.shade(g, st.caps)
	if some == 0 then return end
	shadowMat = shadowMat or CreateMaterial("kh2sora_floatshadow", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$translucent"] = "1", ["$vertexcolor"] = "1",
		["$vertexalpha"] = "1", ["$nocull"] = "1" })
	local quads = {}
	for iy = 1, g.ny - 1 do
		for ix = 1, g.nx - 1 do
			local i = ix + (iy - 1) * g.nx
			local a, b, c, d = g[i], g[i + 1], g[i + 1 + g.nx], g[i + g.nx]
			if a and b and c and d and dark[i] + dark[i + 1] + dark[i + 1 + g.nx] + dark[i + g.nx] > 0
				and math.max(a.z, b.z, c.z, d.z) - math.min(a.z, b.z, c.z, d.z) < Floating.EDGE then quads[#quads + 1] = i end
		end
	end
	if #quads == 0 then return end
	render.SetMaterial(shadowMat)
	mesh.Begin(MATERIAL_QUADS, #quads)
	for _, i in ipairs(quads) do
		for _, j in ipairs({ i, i + 1, i + 1 + g.nx, i + g.nx }) do
			local v = g[j]
			OVER.x, OVER.y, OVER.z = v.x, v.y, v.z + 0.4
			mesh.Position(OVER) -- (over the floor's own picture)
			mesh.Color(0, 0, 0, math.floor(dark[j] * Floating.SHADOW_DARK * 255 + 0.5))
			mesh.TexCoord(0, 0, 0)
			mesh.AdvanceVertex()
		end
	end
	mesh.End()
end

local function draw(ent, st, flags)
	if st.n == 0 then st.late = age(ent) > Floating.RISE end -- he comes into sight later
	local pos, ang = placeOf(ent, st)
	st.body:SetPos(pos)
	st.body:SetAngles(ang)
	local f = Floating.frame(age(ent))
	local last = st.look.name
	if st.n == 0 and last and not st.late and not ent:GetCut() then
		pose(st.list, last, st.look.cycle or 0) -- one frame of it, so that the engine fades from there
	else
		pose(st.list, (st.n > 0 and last and not st.late and not ent:GetCut()) and Floating.FADED or Floating.SEQ, f / Floating.LEN)
	end
	st.n = st.n + 1
	st.pick = { base = st.own and Floating.ROXAS_FACE or Floating.SEQ, frame = f }
	st.body:InvalidateBoneCache()
	st.body:SetupBones()
	shadow(ent, st) -- on the floor first, then he over it
	for _, c in ipairs(st.list) do
		c:InvalidateBoneCache()
		if c == st.body and st.skin then -- Roxas: his parts hang on Sora's body
			KH2Sora.HideBody(c, true)
			c:SetupBones()
		else c:DrawModel(flags) end
	end
end
local drawing, errSaid = false, false
function KH2Sora.FloatDraw(ent, flags)
	local ply = ent:GetPly()
	if drawing or not IsValid(ply) or ply:Alive() then return end
	local st = ready(ent)
	if not st then return end
	drawing = true
	local ok, err = pcall(draw, ent, st, flags)
	drawing = false
	if ok then return end
	remove(st) -- he is a ragdoll on this screen then (Think shows it)
	floats[ent] = false
	if not errSaid then
		errSaid = true
		ErrorNoHalt("kh2sora: FLOAT draw error: " .. tostring(err) .. "\n")
	end
end

-- ------------------------------------------------------------------ his own view
local view -- { st (Floating.view's), at (RealTime of the last picture), frame } while it is the picture
local seen -- the last picture he had alive: { pos, pitch, yaw }
local turnX, turnY = 0, 0 -- the mouse since the last picture
local STICK_YAW, STICK_PITCH = 180, 120 -- deg a second; KH2's field camera turns 3 a frame
local HULL = Vector(6, 6, 6)

-- may the view be ours: he is dead and floats on this screen, and nobody has given him another one
local function free(me)
	if not IsValid(me) or me:Alive() then return false end
	local mode = me:GetObserverMode()
	if mode ~= OBS_MODE_NONE and mode ~= OBS_MODE_DEATHCAM then return false end -- spectating
	local e = me:GetViewEntity()
	return not (IsValid(e) and e ~= me)
end
local function mine(me) return free(me) and KH2Sora.FloatOf(me) or nil end
local function looksOn(me) return KH2Sora.FollowView ~= nil and KH2Sora.BossFallen ~= nil and KH2Sora.BossFallen(me) ~= nil end -- (D-BOSS-689, cl_follow.lua)

local function line(a, b)
	local tr = KH2Sora.MapHull({ start = Vector(a.x, a.y, a.z), endpos = Vector(b.x, b.y, b.z), mins = -HULL, maxs = HULL })
	return tr.StartSolid and 0 or tr.Fraction, tr.StartSolid == true
end
local function stick(dt) -- deg
	local nopad = GetConVar("kh2sora_debug_nopad")
	local pad = not (nopad and nopad:GetBool()) and KH2Sora.Pad and KH2Sora.Pad.Read and KH2Sora.Pad.Read() or nil
	if not pad then return 0, 0 end
	return -FieldCam.kh2_axis(pad.rx) * STICK_YAW * dt, -FieldCam.kh2_axis(pad.ry) * STICK_PITCH * dt -- right = to the right, up = looks up
end

local function picture(me, fov, origin, angles)
	local fl = mine(me)
	if not fl then
		view = nil
		if not free(me) or not looksOn(me) then return nil end
		local p, pitch, yaw = KH2Sora.FollowView(me, nil, { pos = origin, pitch = angles.p, yaw = angles.y }) -- (a ragdoll by his own choice: he looks on all the same)
		return p and { origin = Vector(p.x, p.y, p.z), angles = Angle(pitch, yaw, 0), fov = fov, drawviewer = false } or nil
	end
	if not view then
		view = { st = {}, at = RealTime(), from = not fl.viewed and not fl.ent:GetCut() and seen or nil } -- (back from another view: a cut)
		fl.viewed = true
		turnX, turnY = 0, 0
	end
	local now = RealTime()
	if view.frame ~= FrameNumber() then -- (asked again in the same frame: the same picture)
		local dt = math.min(now - view.at, 0.1)
		view.at, view.frame = now, FrameNumber()
		local mx, my = MM.cam_mouse(turnX, turnY, GetConVarNumber("m_yaw"), GetConVarNumber("m_pitch"), GetConVarNumber("sensitivity"))
		turnX, turnY = 0, 0
		local sx, sy = stick(dt)
		local at = placeOf(fl.ent, fl)
		view.pos, view.pitch, view.yaw = Floating.view(view.st, { dt = dt, centre = { x = at.x, y = at.y, z = at.z + Floating.MIDDLE },
			yaw = fl.ent:GetFromYaw(), turn = sx - math.deg(mx), tilt = sy + math.deg(my), line = line, from = view.from })
		view.from = nil
		if looksOn(me) then
			view.pos = KH2Sora.FollowEye(me, Vector(at.x, at.y, at.z + Floating.MIDDLE), Vector(view.pos.x, view.pos.y, view.pos.z))
			local p, pitch, yaw = KH2Sora.FollowView(me, fl.ent, { pos = view.pos, pitch = view.pitch, yaw = view.yaw })
			if p then view.pos, view.pitch, view.yaw = p, pitch, yaw end
		end
	end
	return { origin = Vector(view.pos.x, view.pos.y, view.pos.z), angles = Angle(view.pitch, view.yaw, 0), fov = fov, drawviewer = false }
end

-- behind the gamemode's own CalcView: it runs only when no addon's hook gave a picture, and what it changes itself stays
local function same(v, origin, angles)
	if type(v) ~= "table" then return v == nil end
	local o, a = v.origin, v.angles
	return (not o or o:DistToSqr(origin) < 0.01) and (not a or math.abs(a.p - angles.p) + math.abs(a.y - angles.y) + math.abs(a.r - angles.r) < 0.01)
end
local gave = false -- picture() has answered in the call that runs
local function restore()
	local w = KH2Sora.FloatWrap
	if w and w.gm.CalcView == w.fn then w.gm.CalcView = w.old end
	KH2Sora.FloatWrap = nil
end
restore() -- (this file loaded again)
local function wrap()
	local gm = gmod.GetGamemode()
	local w = KH2Sora.FloatWrap
	if not gm or w and w.gm == gm and gm.CalcView == w.fn then return end
	local old = gm.CalcView
	local function fn(self, ply, origin, angles, fov, ...)
		local o, a = Vector(origin.x, origin.y, origin.z), Angle(angles.p, angles.y, angles.r)
		local v
		gave = false
		if old then v = old(self, ply, origin, angles, fov, ...) end
		if ply ~= LocalPlayer() then return v end
		if gave then return v end -- an addon has put its own function round ours: ours has run in there already
		if not same(v, o, a) then view = nil; return v end
		local own = picture(ply, v and v.fov or fov, o, a)
		gave = own ~= nil
		return own or v
	end
	KH2Sora.FloatWrap = { gm = gm, fn = fn, old = old }
	gm.CalcView = fn
end

hook.Add("InputMouseApply", "kh2sora_float", function(_, x, y)
	if not view or FrameNumber() - (view.frame or 0) > 2 or not mine(LocalPlayer()) then return end
	turnX, turnY = turnX + x, turnY + y
	return true -- his aim in the next life stays where it was
end)

hook.Add("Think", "kh2sora_float", function()
	for ent, st in pairs(floats) do
		if not IsValid(ent) then
			remove(st)
			floats[ent] = nil
		elseif IsValid(ent:GetPly()) and not ent:GetPly():Alive() and ready(ent) then
			local rag = ent:GetPly():GetRagdollEntity()
			if IsValid(rag) then
				rags[ent:GetPly()] = rag
				if not rag:GetNoDraw() then rag:SetNoDraw(true) end
			end
		end
	end
	for ply, rag in pairs(rags) do
		if not IsValid(ply) or not IsValid(rag) or ply:Alive() then rags[ply] = nil -- (his next life: it stays hidden and goes)
		elseif not KH2Sora.FloatOf(ply) then
			rags[ply] = nil
			rag:SetNoDraw(false)
		end
	end
	local me = LocalPlayer()
	if not IsValid(me) then return end
	if me:Alive() then
		view = nil
		if KH2Sora.IsSora(me) then
			local a = EyeAngles()
			seen = { pos = EyePos(), pitch = a.p, yaw = a.y }
		else seen = nil end
	elseif KH2Sora.FloatOf(me) or looksOn(me) then wrap() end
end)
