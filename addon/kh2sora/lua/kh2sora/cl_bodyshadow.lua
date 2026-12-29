-- The shadow GMod lays on a map shows whom one plays: Roxas, a costume, a Drive Form, with hair, coat and Keyblades (decided, 2026-12-28, as Roxas: "I can see that it's
-- sora's shadow"). D-FX-60.
-- The engine draws a shadow from the models of an entity and of all that hangs on it (SDK 2013 clientshadowmgr.cpp DrawShadowHierarchy), with a material of its own, but
-- leaves out what has EF_NODRAW. So the player's Sora body cast it whoever he was (it is hidden by a material: sh_character.lua), and the parts, which cl_parts.lua draws
-- itself, never did.
-- Here: models of the same looks once more, in his pose, that are never drawn (an empty RenderOverride) but cast: the body, and hanging on it hair, coat and Keyblades. The engine puts
-- what hangs on a caster into the one shadow, so nothing gets dark twice. The player's own is off as long. The fingers are left out: nobody sees them in a shadow.
-- A gun in his hands is an entity of its own and casts by itself, as ever.
-- Not where our own shadows are (a boss's arena, Twilight Town), not for a dead one (his ragdoll: cl_parts.lua), nor who is not drawn (first person). core/bodyshadow.lua says who.
-- Setting: kh2sora_body_shadow 1 = this, 0 = GMod's own shadow, that of normal Sora's body (this client only)
-- Log: "BSHADOW ply=%d is=ours|none|gmod parts=%d" on each change ; kh2sora_debug_fx_cost 1: once a second "BSHADOW cost on= n= mean= ms frame= ms" (the
-- processor's time in here; a whole picture, with the setting 0 too)
local BodyShadow = include("kh2sora/core/bodyshadow.lua")
assert(BodyShadow, "kh2sora: bodyshadow.lua failed to load")
local cv = CreateClientConVar("kh2sora_body_shadow", "1", true, false, "1 = your shadow on the ground shows whom you play (Roxas, a costume, a form, the Keyblade), 0 = GMod's own (this client only)", 0, 1)
local cvCost

local cast = {} -- player -> { key, body, parts = { model .. }, src = { what each copies }, is }
local off = {} -- player -> true: we took GMod's shadow of him away

local function nothing() end
local function model(path, parent)
	local c = ClientsideModel(path, RENDERGROUP_OPAQUE)
	if not IsValid(c) then return nil end
	c.RenderOverride = nothing
	if parent then
		c:SetParent(parent)
		c:SetPos(parent:GetPos())
		c:SetAngles(parent:GetAngles())
		c:AddEffects(EF_BONEMERGE)
	end
	c:SetPlaybackRate(0)
	return c
end
local function casts(c) -- once, when it stands in his pose. Never off and on again: a Keyblade put away and taken out = other models, made with their room
	if c.kh2sora_casts then return end
	c.kh2sora_casts = true
	c:DrawShadow(true)
	c:CreateShadow()
end
-- Roxas' own bones (rx00 ..: hair, collar, jacket). The model that casts has them by the engine's springs, which nothing holds here: his jacket flapped in the shadow and not on him (decided,
-- 2026-12-28). So they are laid as on the model that is drawn: each against the bone of Sora's it hangs on, there and here. That model's bones may be a picture old; its own are not used then for his place
local function own(c)
	local list, up = {}, nil
	for i = 0, 127 do
		local b = c:LookupBone(string.format("rx%02d", i))
		if b then
			up = c:GetBoneParent(b)
			while up and up >= 0 and string.sub(c:GetBoneName(up) or "", 1, 2) == "rx" do up = c:GetBoneParent(up) end
			if not up or up < 0 then return nil end -- (a new model knows no parents yet)
			list[#list + 1] = { b, up, c:GetBoneName(b), c:GetBoneName(up) }
		end
	end
	return list
end
local function follow(c) -- BuildBonePositions of a caster
	local from = c.kh2sora_from
	if not IsValid(from) then return end
	c.kh2sora_own = c.kh2sora_own or own(c)
	local ids = c.kh2sora_ids or {}
	c.kh2sora_ids = ids
	local map = ids[from]
	if not map then
		map = {}
		ids[from] = map
		for i, o in ipairs(c.kh2sora_own or {}) do map[i] = { from:LookupBone(o[3]) or false, from:LookupBone(o[4]) or false } end
		if not c.kh2sora_own then ids[from] = nil return end
	end
	for i, o in ipairs(c.kh2sora_own) do
		local m = map[i]
		local there, bone, here = m[2] and from:GetBoneMatrix(m[2]), m[1] and from:GetBoneMatrix(m[1]), c:GetBoneMatrix(o[2])
		local back = there and bone and here and there:GetInverse()
		if back then c:SetBoneMatrix(o[1], here * back * bone) end
	end
end
local function drop(ply)
	local s = cast[ply]
	cast[ply] = nil
	if not s then return end
	for _, c in ipairs(s.parts) do if IsValid(c) then c:Remove() end end
	if IsValid(s.body) then s.body:Remove() end
end
local function giveBack(ply)
	if not off[ply] then return end
	off[ply] = nil
	if IsValid(ply) then
		ply:DrawShadow(true)
		ply:CreateShadow()
	end
end
local function whole(s)
	if not IsValid(s.body) then return false end
	for _, c in ipairs(s.parts) do if not IsValid(c) then return false end end
	return true
end
local refused = {} -- key -> true: the engine made no model of one of them; GMod's own then, and not tried again every picture
local function make(ply, look, key)
	local s = { key = key, parts = {} }
	s.body = model(look.body)
	for i, path in ipairs(s.body and look.parts or {}) do
		local c = model(path, s.body)
		if not c then break end
		s.parts[i] = c
		if c:LookupBone("rx00") then c:AddCallback("BuildBonePositions", follow) end
	end
	cast[ply] = s
	if not s.body or #s.parts < #look.parts then
		drop(ply)
		refused[key] = true
		KH2Sora.Log("BSHADOW no model for %s: GMod's own shadow", key)
		return nil
	end
	if KH2Sora.SwimBody then KH2Sora.SwimBody(s.body, ply) end -- (his legs on a slope, his strokes: as a form's body)
	if KH2Sora.FeetBody then KH2Sora.FeetBody(s.body, ply) end
	return s
end

-- the pose of a gun is set on the player's own bones (cl_gunpose.lua): the same on the caster, while he has something else than the Keyblade in his hands
local ZERO = Angle(0, 0, 0)
local function bones(ply, s)
	local has = KH2Sora.WeaponKind ~= nil and KH2Sora.WeaponKind(ply) ~= "keyblade" and ply:HasBoneManipulations()
	if not has and not s.moved then return end
	s.map = s.map or {}
	s.moved = has
	for i = 0, ply:GetBoneCount() - 1 do
		local id = s.map[i]
		if id == nil then
			id = s.body:LookupBone(ply:GetBoneName(i) or "") or false
			s.map[i] = id
		end
		if id then s.body:ManipulateBoneAngles(id, has and ply:GetManipulateBoneAngles(i) or ZERO) end
	end
end

-- The engine makes the shadow's picture as large as the boxes of the models say, and a hanging model's box stands at his feet, not in his hand: the Keyblade's tip was cut off
-- (seen in the game). It measures them again only when the root has another place or angle (SDK 2013 clientshadowmgr.cpp UpdateShadow), not for another pose: a blow on the spot had
-- the room of the stance before it. So at a new room the root, which nobody sees, goes up or down by a hundredth of a unit. The root's box is that of his move and round the Keyblades as they are held now (their hit boxes: a few bones' own boxes, DATA)
local moves = {} -- body model -> sequence -> { corner, corner }
local HAIR = 0.01
local function place(s) s.body:SetPos(Vector(s.at[1], s.at[2], s.at[3] + (s.up and HAIR or 0))) end
local function room(s, blades)
	local b = s.body
	local seq, path = b:GetSequence(), b:GetModel()
	local t = moves[path] or {}
	moves[path] = t
	local box = t[seq]
	if not box then
		local mn, mx = b:GetModelBounds()
		local info = b:GetSequenceInfo(seq)
		mn, mx = Vector(mn[1], mn[2], mn[3]), Vector(mx[1], mx[2], mx[3])
		if info and info.bbmin then
			BodyShadow.grow(mn, mx, info.bbmin[1], info.bbmin[2], info.bbmin[3])
			BodyShadow.grow(mn, mx, info.bbmax[1], info.bbmax[2], info.bbmax[3])
		end
		box = { mn, mx }
		t[seq] = box
	end
	local mn, mx = Vector(box[1][1], box[1][2], box[1][3]), Vector(box[2][1], box[2][2], box[2][3])
	for i, c in ipairs(s.parts) do
		if blades[i] then
			c:SetupBones()
			for h = 0, (c:GetHitBoxCount(0) or 0) - 1 do
				local lo, hi = c:GetHitBoxBounds(h, 0)
				local m = lo and c:GetBoneMatrix(c:GetHitBoxBone(h, 0) or 0)
				for k = 0, m and 7 or -1 do
					local v = b:WorldToLocal(m * Vector(k % 2 == 0 and lo[1] or hi[1], k % 4 < 2 and lo[2] or hi[2], k < 4 and lo[3] or hi[3]))
					BodyShadow.grow(mn, mx, v[1], v[2], v[3])
				end
			end
		end
	end
	BodyShadow.steps(mn, mx, 4)
	local o, u = s.mn, s.mx
	if o and o[1] == mn[1] and o[2] == mn[2] and o[3] == mn[3] and u[1] == mx[1] and u[2] == mx[2] and u[3] == mx[3] then return end
	s.mn, s.mx, s.up = mn, mx, not s.up
	b:SetRenderBounds(mn, mx)
	place(s)
end

local ctx = {}
local function who(ply, p, look)
	local me = ply == LocalPlayer()
	ctx.on, ctx.look, ctx.alive = cv:GetBool(), look ~= nil and not refused[look.key], ply:Alive()
	ctx.dormant, ctx.nodraw = ply:IsDormant(), ply:GetNoDraw()
	ctx.first = me and not ply:ShouldDrawLocalPlayer()
	ctx.standin = KH2Sora.StandIn ~= nil and KH2Sora.StandIn(ply)
	ctx.arena, ctx.town = KH2Sora.ArenaDraw ~= nil, KH2Sora.TownLight ~= nil
	ctx.foreign = not off[ply] and ply:IsEffectActive(EF_NOSHADOW)
	ctx.form = look and look.form
	return BodyShadow.who(ctx)
end

local function step(ply)
	local p = cv:GetBool() and KH2Sora.Anim(ply) or nil
	local look = p and KH2Sora.ShadowLook(ply, p) or nil
	if look then look.key = BodyShadow.key(look) end
	local is = who(ply, p, look)
	local s = cast[ply]
	if s and (is ~= "ours" or s.key ~= look.key or not whole(s)) then drop(ply) s = nil end
	if is == "ours" and not s then
		s = make(ply, look, look.key)
		if not s then is = nil end
	end
	if ply.kh2sora_bshadow ~= is then
		ply.kh2sora_bshadow = is
		KH2Sora.Log("BSHADOW ply=%d is=%s parts=%d", ply:EntIndex(), is or "gmod", s and #s.parts + 1 or 0)
	end
	if not is then giveBack(ply) return false end
	-- in every picture: GMod turns it on again at a respawn, the server's word on his effects too
	if not off[ply] or not ply:IsEffectActive(EF_NOSHADOW) then
		off[ply] = true
		ply:DrawShadow(false)
		ply:DestroyShadow()
	end
	if not s then return true end
	local b = s.body
	s.at = p.draw_org or ply:GetPos()
	place(s)
	b:SetAngles(ply:GetRenderAngles() or ply:GetAngles())
	local size = ply:GetModelScale()
	if b:GetModelScale() ~= size then b:SetModelScale(size) end
	KH2Sora.FormSeq(b, p)
	b:SetCycle(p.cycle)
	b:InvalidateBoneCache()
	bones(ply, s)
	casts(b)
	for i, c in ipairs(s.parts) do
		c.kh2sora_from = look.from and look.from[i]
		KH2Sora.FormSeq(c, p)
		c:SetCycle(p.cycle)
		c:InvalidateBoneCache()
		if c:GetSkin() ~= look.skins[i] then c:SetSkin(look.skins[i]) end
		casts(c)
	end
	room(s, look.blades)
	b:MarkShadowAsDirty()
	return true
end

local cost = { ms = 0, n = 0, at = 0, from = 0 }
local bad = {}
hook.Add("PreRender", "kh2sora_bodyshadow", function() -- before the engine makes its shadows, after everybody has been put where he is in this picture
	local t0 = SysTime()
	for ply in pairs(cast) do if not IsValid(ply) then drop(ply) end end
	for ply in pairs(off) do if not IsValid(ply) then off[ply] = nil end end
	local n = 0
	for _, ply in ipairs(player.GetAll()) do
		if bad[ply] then -- (once a mistake, GMod's own for him from then on)
		elseif KH2Sora.AnimActive(ply) then
			local ok, r = pcall(step, ply)
			if not ok then
				bad[ply] = true
				drop(ply)
				giveBack(ply)
				ErrorNoHalt("kh2sora: BSHADOW error: " .. tostring(r) .. "\n")
			elseif r then n = n + 1 end
		elseif cast[ply] or off[ply] then
			drop(ply)
			giveBack(ply)
			ply.kh2sora_bshadow = nil
		end
	end
	cvCost = cvCost or GetConVar("kh2sora_debug_fx_cost")
	if not (cvCost and cvCost:GetBool()) then return end
	cost.ms, cost.n = cost.ms + (SysTime() - t0) * 1000, cost.n + 1
	if RealTime() < cost.at then return end
	KH2Sora.Log("BSHADOW cost on=%d n=%d mean=%.3f ms frame=%.3f ms", cv:GetBool() and 1 or 0, n, cost.ms / cost.n, (t0 - cost.from) * 1000 / cost.n)
	cost.ms, cost.n, cost.at, cost.from = 0, 0, RealTime() + 1, t0
end)

hook.Add("EntityRemoved", "kh2sora_bodyshadow", function(ent)
	if cast[ent] then drop(ent) end
	off[ent], bad[ent] = nil, nil
end)
