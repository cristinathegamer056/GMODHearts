-- Client: GMod's own weapon world model in Sora's right hand (weapons plan task 6; decision our notes).
-- With kh2sora_feature_weapons 1, for every drawn Sora (local and remote) holding a held kind (core/wepdraw.lua: gun,
-- melee, melee_hold, plain), sh_anim.lua no longer hides the world model; it is bonemerged onto Sora's
-- ValveBiped.Bip01_R_Hand bone (child of b172, rest = b172's frame; converter, weapons task 1) and this file places that
-- bone every frame with ManipulateBoneAngles / ManipulateBonePosition (route G1: one weapon, its own muzzle, beam, glow).
--
-- Placement (project decision; core/hold.lua's header). restRH = the weapon model's own rest R_Hand bone in its
-- model space; the engine draws the bonemerged model with its R_Hand bone on ours, i.e. model origin = R_Hand x restRH^-1.
--   melee / melee_hold: R, t = Hold.melee(kb, mn, mx, hb, 0, 0)   model placement in b178's frame: the weapon's long
--                       W = Hold.melee_world(B178, R, t, restRH)  axis on the Keyblade's blade line, its handle end at
--                                                                 the Keyblade's pommel point (adj 0, roll 0)
--   gun / plain:        R, t = Hold.gun(C, grip.ofs)              R_Hand placement in b172's frame; C =
--                       W = Hold.gun_world(B172, R, t)            KH2Sora.GunPoseFrame(ply, wep, ht) (weapons task 7)
--                                                                 when it gives one, else the frozen C (G12)
--   both:               mR, mt = Hold.bone_local(B172, W)         = H172^-1 W, the R_Hand manipulation
-- kb = Hold.kb_line of the Keyblade part's mesh (util.GetModelMeshes, bind pose, b178 frame), measured once per model;
-- it can be nil (no part, no mesh): then the melee kinds use the gun hold (logged once).
-- Finger grips (WK.grip R / L, core/wepdraw.lua grip_ops) go on the finger part's bones, set on enter (kind / class /
-- model change) and cleared on leave. Melee grips are empty: Sora keeps his own Keyblade hand pose (decided, s6).
-- Every manipulation of a player (R_Hand on the body, finger bones on the finger part) is tracked and reset when the
-- held weapon changes (kind, class, model), the feature goes 0, he is not an animating Sora, dead, or leaves.
--   KH2Sora.WeaponCleanup(ply, why)                  reset and forget a player's manipulations
--   KH2Sora.WeaponModelData(path) -> d|nil           cached per world model path from one hidden ClientsideModel (made,
--                                                    measured, removed): d.mn / d.mx = OBB (model space), d.restRH =
--                                                    { R, t } or nil (no R_Hand bone), d.hb = the hand bone point
--   KH2Sora.WeaponModelSection(path, ax, station) -> points   plane cut of the model's mesh (Hold.section; task 7's
--                                                    foregrip), triangles cached per path
--   KH2Sora.WeaponModelTris(path) -> tris|nil        those triangles (model space; task 7 follow-up: left palm check)
-- T11 follow-up (wish "Draw them in his hand"): with kh2sora_feature_wephand 1 (and weapons 1) a world model without an
-- R_Hand bone (the bonemerge put it at his back) is drawn by us instead: its own draw is replaced (RenderOverride) by a
-- hidden ClientsideModel of the same model placed at Sora's R_Hand bone x WD.free_rest(OBB)^-1 (the longest axis
-- forward, the rear third in his fist). It is drawn only when the engine draws the weapon (same dormant / PVS rules)
-- and follows the pose's R_Hand (same LOD). Log "WPN free hold class= model= long=<axis>" on enter, "WPN free check
-- class= grip=<u>" with the live check (the model's grip point vs GMod's fist point through R_Hand, ~0).
-- Logs (kh2sora_debug_weapons 1): "kh2sora: WPN hold kind=%s class=%s route=bone ofs=%s", "kh2sora: WPN grip %s R=%d
-- L=%d", "kh2sora: WPN cleanup ply=%d why=%s", and every 2 s for the local player the live check of the bone route:
-- "kh2sora: WPN check class=%s body=%.3fu/%.2fdeg wep=%.3fu/%.2fdeg merged=%d" (error of Sora's R_Hand bone and of the
-- drawn weapon's own R_Hand bone vs the computed W). Once per model: "WPN model ...", "WPN kb line ...".
KH2Sora = KH2Sora or {}

local M3 = include("kh2sora/core/mat3.lua")
assert(M3, "kh2sora: mat3.lua failed to load")
local Hold = include("kh2sora/core/hold.lua")
assert(Hold, "kh2sora: hold.lua failed to load")
local WD = include("kh2sora/core/wepdraw.lua")
assert(WD, "kh2sora: wepdraw.lua failed to load")
local WK = KH2Sora.WK or include("kh2sora/core/weaponkind.lua")

local RH_BONE = "ValveBiped.Bip01_R_Hand"
-- G12 (GUESS, measured s6 look test round 1, smg idle): GMod's hand frame in Sora's b172 frame, used for gun / plain
-- whenever KH2Sora.GunPoseFrame (task 7) is missing or gives no C, and for the melee fallback
local FROZEN_C_ANG = Angle(-5.7, 80.5, 29.3)
local ZERO3 = { 0, 0, 0 }

local function dbg() return KH2Sora.WeaponDebug and KH2Sora.WeaponDebug() end

-- GMod VMatrix -> row-major 3x3 (columns normalised: bone matrices may carry KH2's bone scale)
local function rot3(m)
	local R = { {}, {}, {} }
	for j = 1, 3 do
		local x, y, z = m:GetField(1, j), m:GetField(2, j), m:GetField(3, j)
		local l = math.sqrt(x * x + y * y + z * z)
		if l < 1e-9 then l = 1 end
		R[1][j], R[2][j], R[3][j] = x / l, y / l, z / l
	end
	return R
end
local function place(m)
	local p = m:GetTranslation()
	return { R = rot3(m), t = { p.x, p.y, p.z } }
end
local function toMatrix(R)
	local m = Matrix()
	for i = 1, 3 do
		for j = 1, 3 do m:SetField(i, j, R[i][j]) end
	end
	return m
end
local function angR(a)
	local m = Matrix()
	m:SetAngles(a)
	return rot3(m)
end
local FROZEN_C = angR(FROZEN_C_ANG)
local IDENT = { R = M3.I(), t = ZERO3 }
local boneMoved = KH2Sora.BoneMoved or function() end -- cl_bonemover.lua

-- ---------- weapon model data (per world model path) ----------
local modelData = {} -- path -> data | false
function KH2Sora.WeaponModelData(path)
	if not path or path == "" then return nil end
	local d = modelData[path]
	if d ~= nil then return d or nil end
	modelData[path] = false
	local c = ClientsideModel(path, RENDERGROUP_OTHER)
	if not IsValid(c) then
		KH2Sora.Log("WPN model %s: could not create", path)
		return nil
	end
	c:SetNoDraw(true)
	c:SetPos(vector_origin)
	c:SetAngles(angle_zero)
	c:SetRenderOrigin(vector_origin)
	c:SetRenderAngles(angle_zero)
	c:InvalidateBoneCache()
	c:SetupBones()
	local mn, mx = c:OBBMins(), c:OBBMaxs()
	local b = c:LookupBone(RH_BONE)
	local m = b and c:GetBoneMatrix(b)
	d = { path = path, mn = { mn.x, mn.y, mn.z }, mx = { mx.x, mx.y, mx.z }, restRH = m and place(m) or nil }
	d.hb = d.restRH and d.restRH.t or ZERO3
	c:Remove()
	modelData[path] = d
	KH2Sora.Log("WPN model %s rh=%s obb=%.1f,%.1f,%.1f..%.1f,%.1f,%.1f", path,
		d.restRH and string.format("%.2f,%.2f,%.2f", d.hb[1], d.hb[2], d.hb[3]) or "none",
		d.mn[1], d.mn[2], d.mn[3], d.mx[1], d.mx[2], d.mx[3])
	return d
end

local modelTris = {} -- path -> { { a, b, c }, ... } | false
local modelCuts = {} -- path -> { [ax/station key] = points } (round 2: each plane cut is computed once per model)
local loadTris
-- the model's triangles in model space (cached per path), nil when the model has no mesh data
function KH2Sora.WeaponModelTris(path)
	return loadTris(path) or nil
end
function KH2Sora.WeaponModelSection(path, ax, station)
	local tris = loadTris(path)
	if not tris then return {} end
	local key = string.format("%.4f,%.4f,%.4f@%.3f", ax[1], ax[2], ax[3], station)
	local cuts = modelCuts[path]
	if not cuts then cuts = {}; modelCuts[path] = cuts end
	if not cuts[key] then cuts[key] = Hold.section(tris, ax, station) end
	return cuts[key]
end
loadTris = function(path)
	local tris = modelTris[path]
	if tris == nil then
		tris = false
		local meshes, binds = util.GetModelMeshes(path)
		-- task 7 fix: the mesh positions are turned into model space as the look test's round 3 did (vertex bone's rest
		-- matrix with the model at the origin x its bind pose); the raw positions put the foregrip cut in the wrong place
		local c = meshes and binds and ClientsideModel(path, RENDERGROUP_OTHER)
		if IsValid(c) then
			c:SetNoDraw(true)
			c:SetPos(vector_origin)
			c:SetAngles(angle_zero)
			c:SetRenderOrigin(vector_origin)
			c:SetRenderAngles(angle_zero)
			c:InvalidateBoneCache()
			c:SetupBones()
			local toModel = {}
			local function mp(v)
				local b = (v.weights and v.weights[1] and v.weights[1].bone) or 0
				if not toModel[b] then
					local bm, bp = c:GetBoneMatrix(b), binds[b] or binds[b + 1]
					toModel[b] = (bm and bp) and (bm * bp.matrix) or Matrix()
				end
				local p = toModel[b] * v.pos
				return { p.x, p.y, p.z }
			end
			tris = {}
			for _, mesh in ipairs(meshes) do
				local vs = mesh.triangles or {}
				for i = 1, #vs - 2, 3 do
					tris[#tris + 1] = { mp(vs[i]), mp(vs[i + 1]), mp(vs[i + 2]) }
				end
			end
			c:Remove()
		end
		modelTris[path] = tris
	end
	return tris
end

-- ---------- the Keyblade's blade line (per Keyblade model) ----------
local kbLines = {} -- path -> line | false
local function kbLine(ply)
	-- keyblades task 8: the Kingdom Key part's line, whichever Keyblade he holds (the other weapon's hit spheres are its too)
	local kb = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "keyblade_kk")
	if not IsValid(kb) then return nil end
	local path = kb:GetModel()
	local L = kbLines[path]
	if L ~= nil then return L or nil end
	kbLines[path] = false
	local meshes, binds = util.GetModelMeshes(path)
	local r = kb:LookupBone("b178")
	local bp = binds and r and (binds[r] or binds[r + 1])
	if not meshes or not bp then
		KH2Sora.Log("WPN kb line %s: no mesh / bind pose (melee uses the gun hold)", path)
		return nil
	end
	local pts = {}
	for _, mesh in ipairs(meshes) do
		for _, v in ipairs(mesh.verticies or mesh.triangles or {}) do
			local p = bp.matrix * v.pos
			pts[#pts + 1] = { p.x, p.y, p.z }
		end
	end
	L = Hold.kb_line(pts)
	if not L then
		KH2Sora.Log("WPN kb line %s: none from %d vertices (melee uses the gun hold)", path, #pts)
		return nil
	end
	kbLines[path] = L
	KH2Sora.Log("WPN kb line %s len=%.2f pommel=%.2f dir=%.3f,%.3f,%.3f verts=%d", path, L.len, L.pommel, L.dir[1],
		L.dir[2], L.dir[3], #pts)
	return L
end
KH2Sora.KbLine = kbLine -- fx plan task 5: cl_fx.lua's trail runs along the same blade line (b178 frame)

-- ---------- per-player state and cleanup ----------
-- global registry: a Lua refresh resets what the previous load manipulated
KH2SoraWpHold = KH2SoraWpHold or {}
local st = KH2SoraWpHold

-- fix round 1: every finger bone is recorded in s.grip.bones (by name) BEFORE it is set (WD.apply_grip), so a cleanup
-- or a retry always resets all of them
local function clearGrip(s)
	local g = s.grip
	s.grip = nil
	if not g then return end
	local f = g.ent
	WD.clear_grip(function(b)
		local id = IsValid(f) and f:LookupBone(b)
		if id then f:ManipulateBoneAngles(id, angle_zero) end
	end, g.bones)
end

local function clearHand(ply, s)
	if s.rh and IsValid(ply) then
		ply:ManipulateBoneAngles(s.rh, angle_zero)
		ply:ManipulateBonePosition(s.rh, vector_origin)
	end
	s.rh = nil
end

function KH2Sora.WeaponCleanup(ply, why)
	local s = st[ply]
	if not s then return end
	st[ply] = nil
	clearHand(ply, s)
	clearGrip(s)
	if s.free and KH2Sora.WeaponFreeLeave then KH2Sora.WeaponFreeLeave(s) end
	if dbg() then KH2Sora.Log("WPN cleanup ply=%s why=%s", IsValid(ply) and ply:EntIndex() or "?", why) end
end

for ply in pairs(st) do KH2Sora.WeaponCleanup(ply, "reload") end

-- what this player holds now: key (nil = nothing), why not, kind, weapon, hold type
local function holdKey(ply)
	if not IsValid(ply) then return nil, "gone" end
	if not KH2Sora.WeaponsOn() then return nil, "feature" end
	if not KH2Sora.AnimActive(ply) then return nil, "inactive" end
	if not ply:Alive() then return nil, "dead" end
	local kind, wep, ht = KH2Sora.WeaponKind(ply)
	if not IsValid(wep) then return nil, "noweapon" end
	local key = WD.key(true, kind, wep:GetClass(), wep:GetModel() or "")
	if not key then return nil, "kind" end
	return key, nil, kind, wep, ht
end

-- ---------- finger grips ----------
-- fix round 1: absolute angles (WD.grip_angles from the un-gripped bone frames: set, never added), s.grip set before
-- any bone is touched, and nothing is set unless every hand frame that is needed exists (else retried next frame)
local function applyGrip(ply, s)
	local f = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "fingers")
	if not IsValid(f) then return false end
	clearGrip(s)
	local g = { ent = f, bones = {} }
	s.grip = g
	f:InvalidateBoneCache()
	f:SetupBones()
	local A = WD.grip_angles(s.grip_want, function(b)
		local id = f:LookupBone(b)
		local m = id and f:GetBoneMatrix(id)
		return m and rot3(m) or nil
	end)
	if not A then
		s.grip = nil -- nothing was set; try again next frame
		return false
	end
	local counts = { R = 0, L = 0 }
	boneMoved(f)
	WD.apply_grip(function(b, R)
		local id = f:LookupBone(b)
		if id then f:ManipulateBoneAngles(id, toMatrix(R):GetAngles()) end
		local n = tonumber(b:sub(2))
		if n and n >= 179 then counts.R = counts.R + 1 else counts.L = counts.L + 1 end
	end, g.bones, A)
	if dbg() then KH2Sora.Log("WPN grip %s R=%d L=%d", s.class, counts.R, counts.L) end
	return true
end

-- ---------- a world model without R_Hand, drawn by us (T11 follow-up "Draw them in his hand") ----------
local cvFree = GetConVar("kh2sora_feature_wephand")
local function freeOn() return cvFree ~= nil and cvFree:GetBool() and KH2Sora.WeaponsOn() end
local function freeDraw(wep)
	local ply = wep:GetOwner()
	local s = IsValid(ply) and st[ply]
	local f = s and s.free
	-- fix round 2 (re-review m5): the frame the feature goes off, before frameHold restores the weapon: its own draw
	if not freeOn() then return wep:DrawModel() end
	if not f or f.wep ~= wep or not IsValid(f.csm) then return end
	local rh = ply:LookupBone(RH_BONE)
	local m = rh and ply:GetBoneMatrix(rh)
	if not m then return end
	local O = Hold.compose(place(m), Hold.inv(f.rest))
	f.csm:SetPos(Vector(O.t[1], O.t[2], O.t[3]))
	f.csm:SetAngles(toMatrix(O.R):GetAngles())
	f.csm:SetupBones()
	f.csm:DrawModel()
	f.drawn = RealTime()
end
local function freeLeave(s)
	local f = s and s.free
	if not f then return end
	-- final review m7: the SWEP's own RenderOverride (if any) is put back
	if IsValid(f.wep) and f.wep.RenderOverride == freeDraw then f.wep.RenderOverride = f.prevRO end
	if IsValid(f.csm) then f.csm:Remove() end
	s.free = nil
end
KH2Sora.WeaponFreeLeave = freeLeave
local function freeEnter(ply, s, wep, d)
	if s.free and s.free.wep == wep then return end
	freeLeave(s)
	local csm = ClientsideModel(d.path, RENDERGROUP_OPAQUE)
	if not IsValid(csm) then return end
	csm:SetNoDraw(true)
	local rest = WD.free_rest(d.mn, d.mx)
	s.free = { wep = wep, csm = csm, rest = rest, prevRO = wep.RenderOverride ~= freeDraw and wep.RenderOverride or nil }
	wep.RenderOverride = freeDraw
	if dbg() then
		local ext = { d.mx[1] - d.mn[1], d.mx[2] - d.mn[2], d.mx[3] - d.mn[3] }
		local k = (ext[1] >= ext[2] and ext[1] >= ext[3]) and "x" or (ext[2] >= ext[3] and "y" or "z")
		KH2Sora.Log("WPN free hold class=%s model=%s long=%s ply=%d", wep:GetClass(), d.path, k, ply:EntIndex())
	end
end

-- ---------- per frame ----------
local warned = {}
local function warnOnce(k, fmt, ...)
	if warned[k] then return end
	warned[k] = true
	KH2Sora.Log(fmt, ...)
end

local function frameHold(ply)
	local key, _, kind, wep, ht = holdKey(ply)
	if not key then return end
	local s = st[ply]
	if s and s.key ~= key then
		KH2Sora.WeaponCleanup(ply, "change")
		s = nil
	end
	if not s then
		s = {}
		WD.step(s, key) -- "enter": s.key = key
		st[ply] = s
		s.kind, s.class, s.ht = kind, wep:GetClass(), ht
		s.grip_want = WK.grip(s.class, ht)
		s.data = KH2Sora.WeaponModelData(wep:GetModel() or "")
		local o = s.grip_want.ofs or ZERO3
		if dbg() then
			KH2Sora.Log("WPN hold kind=%s class=%s route=bone ofs=%.1f,%.1f,%.1f ply=%d", kind, s.class, o[1], o[2], o[3],
				ply:EntIndex())
		end
	end
	local fr = FrameNumber()
	if s.frame == fr then return end -- once per frame (a part's DrawModel runs the player draw hooks again)
	s.frame = fr
	if not s.grip or s.grip.ent ~= (KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "fingers")) then applyGrip(ply, s) end
	local d = s.data
	if not d then return end -- no world model: nothing to place
	local h, rh = ply:LookupBone("b172"), ply:LookupBone(RH_BONE)
	if not h or not rh then
		return warnOnce("norh", "WPN no %s on %s (rebuild with tools\\Convert-Sora.ps1)", RH_BONE, ply:GetModel())
	end
	if not d.restRH then
		warnOnce("rest" .. d.path, "WPN model %s has no %s: not bonemerged", d.path, RH_BONE)
		if freeOn() then freeEnter(ply, s, wep, d) elseif s.free then freeLeave(s) end
	end
	local mR, mt
	s.W, s.gunLocal = nil, nil
	if WD.route(s.kind) == "melee" then
		-- melee needs this frame's b172 and b178: one forced bone setup (melee only)
		local kb = kbLine(ply)
		local b178 = ply:LookupBone("b178")
		if kb and b178 then
			ply:SetupBones()
			local hm, bm = ply:GetBoneMatrix(h), ply:GetBoneMatrix(b178)
			if hm and bm then
				local R, t = Hold.melee(kb, d.mn, d.mx, d.hb, 0, 0)
				local H172 = place(hm)
				s.W = Hold.melee_world(place(bm), R, t, d.restRH or IDENT)
				mR, mt = Hold.bone_local(H172, s.W)
			end
		else
			warnOnce("kbfb", "WPN melee without a Keyblade line (or Sora's bone b178): gun hold used")
		end
	end
	if not mR then
		-- gun / plain (and the melee fallback): bone_local(H172, gun_world(H172, C, ofs)) = (C, ofs) exactly
		-- (tests/test_wepdraw.lua), so no bone setup is needed; the live check rebuilds W from the drawn b172
		-- task 7: the pose also gives the hand offset that puts the weapon's handle in Sora's fist (nil: grip.ofs)
		local C, ofs
		-- final review I1: only a gun kind is posed (a plain kind routes like a gun for the hold, but posing it created
		-- and removed the helper every frame); plain keeps the frozen C (G12)
		if s.kind == "gun" and KH2Sora.GunPoseFrame then C, ofs = KH2Sora.GunPoseFrame(ply, wep, s.ht) end
		mR, mt = Hold.gun(C or FROZEN_C, (C and ofs) or s.grip_want.ofs or ZERO3)
		s.gunLocal = { R = mR, t = mt }
	end
	local ang, pos = toMatrix(mR):GetAngles(), Vector(mt[1], mt[2], mt[3])
	boneMoved(ply)
	ply:ManipulateBoneAngles(rh, ang)
	ply:ManipulateBonePosition(rh, pos)
	s.rh = rh
	if s.lastAng ~= ang or s.lastPos ~= pos then
		s.lastAng, s.lastPos = ang, pos
		ply:InvalidateBoneCache()
	elseif s.W then
		ply:InvalidateBoneCache() -- melee: the forced setup above ran before the new manipulation
	end
end

local holdErr = { t = 0 }
hook.Add("PrePlayerDraw", "kh2sora_weapons", function(ply)
	if KH2Sora.PartsOf == ply then return end -- (cl_parts.lua: the engine asks again for each part that hangs on him)
	local ok, err = pcall(frameHold, ply)
	if not ok then -- final review m10: the same error at most once per 10 s
		local msg = tostring(err)
		if holdErr.msg ~= msg or RealTime() > holdErr.t then
			holdErr.msg, holdErr.t = msg, RealTime() + 10
			ErrorNoHalt("kh2sora: WPN hold error: " .. msg .. "\n")
		end
	end
end)

-- live check (debug, local player, every 2 s): Sora's R_Hand bone and the drawn weapon's own R_Hand bone vs W
local checkAt = 0
hook.Add("PostPlayerDraw", "kh2sora_weapons_check", function(ply)
	if ply ~= LocalPlayer() or not dbg() or RealTime() < checkAt then return end
	local s = st[ply]
	if not s or not s.rh or not (s.W or s.gunLocal) then return end
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) then return end
	checkAt = RealTime() + 2
	local bm = ply:GetBoneMatrix(s.rh)
	local wb = wep:LookupBone(RH_BONE)
	wep:SetupBones()
	local wm = wb and wep:GetBoneMatrix(wb)
	local W = s.W
	if not W then
		local hm = ply:GetBoneMatrix(ply:LookupBone("b172"))
		if not hm then return end
		W = Hold.gun_world(place(hm), s.gunLocal.R, s.gunLocal.t)
	end
	local bd, ba, wd, wa = -1, -1, -1, -1
	if bm then bd, ba = WD.err(W, place(bm)) end
	if wm then wd, wa = WD.err(W, place(wm)) end
	KH2Sora.Log("WPN check class=%s body=%.3fu/%.2fdeg wep=%.3fu/%.2fdeg merged=%d nodraw=%d", s.class, bd, ba, wd, wa,
		wep:IsEffectActive(EF_BONEMERGE) and 1 or 0, wep:GetNoDraw() and 1 or 0)
	local f = s.free
	if f and IsValid(f.csm) and bm then
		-- the drawn model's grip point (its rear-third centre) against GMod's fist point through R_Hand (~0) and Sora's
		-- hand bone b172 (about his fist's size)
		local gm = Hold.apply(f.rest, WD.FIST_G)
		local p = f.csm:LocalToWorld(Vector(gm[1], gm[2], gm[3]))
		local q = Hold.apply(place(bm), WD.FIST_G)
		local hm = ply:GetBoneMatrix(ply:LookupBone("b172"))
		KH2Sora.Log("WPN free check class=%s grip=%.2fu hand=%.2fu drawn=%d", s.class, p:Distance(Vector(q[1], q[2], q[3])),
			hm and p:Distance(hm:GetTranslation()) or -1, (f.drawn and RealTime() - f.drawn < 0.5) and 1 or 0)
	end
end)

hook.Add("Think", "kh2sora_weapons", function()
	for ply, s in pairs(st) do
		local key, why = holdKey(ply)
		if key ~= s.key then KH2Sora.WeaponCleanup(ply, why or "change") end
	end
end)

hook.Add("EntityRemoved", "kh2sora_weapons", function(ent)
	if st[ent] then KH2Sora.WeaponCleanup(ent, "removed") end
end)
