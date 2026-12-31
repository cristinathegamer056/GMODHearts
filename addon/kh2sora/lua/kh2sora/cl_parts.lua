-- Client: the extra parts (fingers, hair, coat) and the Keyblade on every Sora player (Task 13; replaces the Task 7
-- spike_model.lua). Works for the local player (third person) and for other players alike.
--   While KH2Sora.AnimActive(ply) (kh2sora_feature_anim 1, class player_kh2sora, model sora_body): one clientside model
--   per part, parented to the player with EF_BONEMERGE (the shared bones follow the body by name; the part's own
--   sequence animates its owned bones). They are drawn from PostPlayerDraw, so they show exactly when the body does
--   (not in first person, not when the player is hidden or dead: on death they are hidden, not removed), each time with
--   the body's sequence and cycle.
--   Death (phase 3 task 12, a project decision s5: GMod's engine ragdoll): GMod's ragdoll is the body model only, so the
--   parts but the Keyblade (fingers, hair, coat) get their own bonemerged copies on ply:GetRagdollEntity(), posed with
--   the body's last drawn sequence and cycle; they go with the ragdoll (removed when it is gone or replaced).
--   The default build (since s6) has sora_body.phy (15 solids) and the ragdoll falls; a Convert-Sora.ps1 -NoPhys build has
--   no physics model and GMod's ragdoll cannot simulate: it stays in the pose he died in (our notes "death ragdoll"). Log (kh2sora_debug_anim 1 only): "kh2sora: PARTS ragdoll n=<count> ply=<entindex> rag=<entindex> physobjs=<n>
--   pose=<sequence> <cycle>", "kh2sora: PARTS ragdoll remove ply=<entindex>".
--   The Keyblade part (spec 7, project decision fix 1): with kh2sora_feature_combat 0 it is always drawn (as in phase 2); with
--   combat 1 it is hidden while another weapon than the Keyblade is active (kh2sora_debug_anim 1: "kh2sora: PARTS keyblade drawn=0|1").
--   Weapons task 6 fix 1: with kh2sora_feature_weapons 1 it is also hidden (any combat setting) while GMod's weapon is
--   drawn in his hand (a held kind), so he never holds two weapons.
--   KH2's animated bone scale (our notes): lua/kh2sora/gen/scalekeys.lua (built by builder/gmod, KH2-derived,
--   gitignored) holds per-frame ManipulateBoneScale factors; applied in PrePlayerDraw on whichever model has the bone
--   (the body if it has it, else the part). Missing file: no scale (logged once).
--   Lost parts (1.0.1, seen online): while a player is out of this client's sight (PVS), or gets into a seat or vehicle, the
--   engine takes his parts off him; they stayed at that place. His death ragdoll's too. Back in sight (NotifyShouldTransmit), or with another parent at the draw, they are put
--   on him again (hold()); a part that is gone has all of his made anew. Logs: "kh2sora: PARTS rehold ply=<entindex> n=<n>",
--   "PARTS remove .. why=lost".
--   Not active any more (feature off, kh2sora_become 0, another model, player gone): the parts are removed and the
--   scale manipulations reset.
--   s3: the held GMod weapon's world model is hidden by sh_anim.lua (server, ply:DrawWorldModel) while AnimActive;
--   weapons task 6: not with kh2sora_feature_weapons 1 and a held kind (cl_weapons.lua draws it in his hand).
--   KH2Sora.PartEnt(ply, "fingers"|"keyblade") -> the part's clientside model or nil (weapons task 6: finger grips,
--   the Keyblade's blade line).
--   Logs: "kh2sora: PARTS attach n=<count> ply=<entindex> scalebones=<n>", "kh2sora: PARTS remove ply=<entindex>
--   why=<reason>"; with kh2sora_debug_anim 1, once a second per scaled bone of the local player:
--   "kh2sora: SCALE <motion> <bone> on=<model> want=x,y,z matrix=<the bone matrix scale, previous frame>".
--   Drive Forms (drive task 9, kh2sora_feature_drive 1 only; 0 = everything above exactly as before, no form file read):
--   while a Sora is in a form (KS_form ~= 0: set at the drive-in's swap, so the entry A121 is the form's too) this client
--   draws, from PrePlayerDraw (which then returns true: the player's own body and the base parts are not drawn), the
--   form's body models/kh2sora/<form>_body.mdl (a clientside model at his drawn origin / render angles, the sequence of
--   KH2Sora.Anim(ply): pick.seq, else pick.base, else idle (R17), cycle pick.cycle; KH2 bone scale from
--   gen/<form>_scalekeys.lua), <form>_fingers / _hair / _coat bonemerged to it, the right Keyblade (the Kingdom Key; with
--   kh2sora_feature_keyblades 1 the held one, log "kb_r=<set>") and the left one (Forms.draw_plan:
--   kb/<set>_<form>_<hand>.mdl; the form row's kbCvar, e.g. kh2sora_valor_keyblade; master task 1) bonemerged to it
--   (both play the body's sequence / cycle; hidden by the
--   same rule as the base Keyblade part). Fallback (Review Focus 3, Forms.draw_plan): no form body in this client's build
--   -> base Sora drawn as usual (his model plays the form's motions by name, idle where it lacks one); no model for the
--   chosen left set -> the right blade only. The models are made in Think when KS_form / the set changes, removed when
--   the form ends, the feature goes 0 or the Sora's parts go. The drawn origin (sh_anim.lua KH2Sora.ApplyDrawOrigin) and
--   cl_fx.lua's drawn stamp (KH2Sora.FX.stamp) are called from the form draw, as the hooks it stops would.
--   KH2Sora.PartEnt(ply, "body" | "keyblade_l") -> the form's body / left Keyblade while the form is drawn; "keyblade" ->
--   the form's right Keyblade then (cl_fx.lua's trail basis), else the base part. KH2Sora.FormDrawn(ply) -> form key | nil.
--   In a form he has clothes of his own (sh_formclothes.lua), and in a form's clothes in his normal state (sh_costume.lua OutfitSkin) too: a skin of these models. Log "kh2sora: PARTS clothes ply=<entindex> form=<key> skin=<n>" on each change.
--   Logs: "kh2sora: PARTS form ply=<entindex> form=<key|base> body=1|0 kb_l=<set>|none" on each change, "kh2sora: PARTS
--   fallback ply=<entindex> why=nomodel|noset", "kh2sora: PARTS form no <file>" (a missing form part, once per file).
--   Roxas (sh_character.lua): his models (models/kh2sora/roxas/<body>_{body,fingers,own}.mdl) hang on the same body in the places of the fingers, hair
--   and coat; Sora's body and those three are not drawn. roxas/sora_moves.mdl = the own part again, with KH2's own motion of his hair and clothes: drawn
--   instead of sora_own.mdl (physics) in the moves he has in KH2 (hairPick), the change faded over the move's own KH2 blend. Hover, glide, Aerial Dodge and
--   a form's fall: those of his own fall (Character.air), in a form on the form's body. Every other rule above stays. KH2Sora.PartEnt(ply, "skin") = the model with his face.
KH2Sora = KH2Sora or {}

local WepDraw = include("kh2sora/core/wepdraw.lua") -- weapons task 6 fix 1: the Keyblade part's draw rule
assert(WepDraw, "kh2sora: wepdraw.lua failed to load")
local DrawHook = include("kh2sora/core/drawhook.lua") -- its chat lines; cl_drawhook.lua guards the two draw hooks below
assert(DrawHook, "kh2sora: drawhook.lua failed to load")
local Hem = include("kh2sora/core/hem.lua")
assert(Hem, "kh2sora: hem.lua failed to load")
local Character = include("kh2sora/core/character.lua")
assert(Character, "kh2sora: character.lua failed to load")

local PARTS = {
	"models/kh2sora/sora_fingers.mdl", "models/kh2sora/sora_hair.mdl", "models/kh2sora/sora_coat.mdl",
	"models/kh2sora/keyblade_kingdomkey.mdl", -- its root bone b178 = Sora's palm (DATA bake, builder/gmod/split.py)
}

local SCALEKEYS = "kh2sora/gen/scalekeys.lua"
local keys
-- release task 1: KH2Sora.GenLoad (sh_gen.lua): main's path = the server's file; kh2sora_feature_ownbuild 1 = this PC's
-- own build (a drawn table: used whenever this PC has it); a remote client may get it a few ticks after load
KH2Sora.GenLoad:when(SCALEKEYS, { once = true }, function(t)
	keys = t
	if not keys then
		KH2Sora.Log("PARTS no %s: KH2 bone scale off (run tools\\Convert-Sora.ps1)", SCALEKEYS)
	end
end)
local ONE = Vector(1, 1, 1)
local boneMoved = KH2Sora.BoneMoved or function() end -- cl_bonemover.lua

local kids = {} -- player -> { list = { clientside models }, scale = { bone name -> { ent, id } } [, form = form draw] }
local rags = {} -- player -> { rag = ragdoll entity, list = { clientside models } } (phase 3 task 12)

local cvDebugAnim = nil -- kh2sora_debug_anim (sh_anim.lua), looked up once it exists
local function debugAnim()
	cvDebugAnim = cvDebugAnim or GetConVar("kh2sora_debug_anim")
	return cvDebugAnim ~= nil and cvDebugAnim:GetBool()
end

local function ragRemove(ply)
	local r = rags[ply]
	if not r then return end
	rags[ply] = nil
	for _, c in ipairs(r.list) do
		if IsValid(c) then c:Remove() end
	end
	if debugAnim() then KH2Sora.Log("PARTS ragdoll remove ply=%s", IsValid(ply) and ply:EntIndex() or "?") end
end

-- ragdoll task 4 (debug, kh2sora_debug_anim 1): "kh2sora: RAGFALL rag=<idx> t=<0|1> head_z=<u> pelvis_z=<u> speed=<u/s>"
-- at attach (t=0) and 1 s later (t=1): world z of b140 (head) and b000 (root/pelvis) bones, speed = the fastest
-- physics object's speed (0 when the ragdoll has no physics). Proves the .phy ragdoll falls (head_z drops).
local function boneZ(ent, bone)
	local id = ent:LookupBone(bone)
	local pos = id and ent:GetBonePosition(id)
	return pos and pos.z or 0
end
local function ragFall(rag, t, ref)
	local speed = 0
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local po = rag:GetPhysicsObjectNum(i)
		if IsValid(po) then speed = math.max(speed, po:GetVelocity():Length()) end
	end
	local head, pelvis = "b140", "b000"
	if ref then head, pelvis = "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Pelvis" end
	KH2Sora.Log("RAGFALL%s rag=%d t=%d head_z=%.1f pelvis_z=%.1f speed=%.1f", ref and " ref" or "", rag:EntIndex(), t,
		boneZ(rag, head), boneZ(rag, pelvis), speed)
end

-- ragdoll tune (s6, debug, kh2sora_debug_anim 1): a NON-Sora player's death ragdoll (a GMod player model) gets the
-- same lines as "RAGFALL ref" (head/pelvis = ValveBiped bones), so its fall can be compared from the same spot
-- (tests/live/ragdoll_ref.live). The test view below follows it too.
local refRags = {}
local function refWatch(ply)
	if not debugAnim() or kids[ply] or ply:Alive() then return end
	local rag = ply:GetRagdollEntity()
	if not IsValid(rag) or refRags[ply] == rag then return end
	refRags[ply] = rag
	ragFall(rag, 0, true)
	local ri = rag:EntIndex()
	timer.Simple(1, function()
		if IsValid(rag) then ragFall(rag, 1, true) else KH2Sora.Log("RAGFALL ref rag=%d t=1 gone", ri) end
	end)
end

-- Roxas or a costume is there whole or not at all: the engine made no model of one of them (too many, a damaged file) -> what there is goes, and he is
-- normal Sora. Said once a model
local refusedSaid = {}
local function whole(list, want, mdl)
	if #list >= want then return true end
	for i = #list, 1, -1 do list[i]:Remove(); list[i] = nil end
	if not refusedSaid[mdl] then
		refusedSaid[mdl] = true
		KH2Sora.Log("PARTS not all of %s could be made: normal Sora", mdl)
	end
	return false
end

-- the parts but the Keyblade on his death ragdoll, posed as the body was last drawn (k.lastName / k.lastCyc)
local function outfit(list, look) -- a Drive Form's clothes on normal Sora: his own models in the form's pictures (sh_costume.lua); once all of them are there
	if KH2Sora.OutfitDress then for _, c in ipairs(list) do KH2Sora.OutfitDress(c, look) end end
end
local ragAttach
function ragAttach(ply, rag, k, plain) -- plain: as normal Sora, whatever he wore
	local list = {}
	local name, cyc = k and k.lastName, k and k.lastCyc or 0
	local skin = not plain and k ~= nil and k.named ~= nil and k.named.skin ~= nil
	local mdls = skin and k.mdls or PARTS
	for i, mdl in ipairs(mdls) do
		if i ~= #mdls then -- not the Keyblade (the last)
			local c = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
			if IsValid(c) then
				c:SetParent(rag)
				c:SetPos(rag:GetPos())
				c:SetAngles(rag:GetAngles())
				c:AddEffects(EF_BONEMERGE)
				if name then
					local id = c:LookupSequence(name)
					if id and id >= 0 then c:ResetSequence(id) end
				end
				c:SetPlaybackRate(0)
				c:SetCycle(cyc)
				list[#list + 1] = c
			end
		end
	end
	if skin and not whole(list, #mdls - 1, mdls[1]) then return ragAttach(ply, rag, k, true) end
	if skin then outfit(list, k.look) end
	if skin and k.clothes then for _, c in ipairs(list) do c:SetSkin(k.clothes) end end -- (Roxas: what he wore in his normal state)
	rags[ply] = { rag = rag, list = list, skin = skin }
	if skin and IsValid(list[1]) then -- the ragdoll is Sora's hidden body: its shadow is that of the body he wore (one model: two would get dark twice)
		rag:DrawShadow(false)
		list[1]:CreateShadow()
	end
	if debugAnim() then
		KH2Sora.Log("PARTS ragdoll n=%d ply=%d rag=%d physobjs=%d pose=%s %.3f", #list, ply:EntIndex(), rag:EntIndex(),
			rag:GetPhysicsObjectCount(), name or "?", cyc)
		ragFall(rag, 0)
		local ri = rag:EntIndex()
		timer.Simple(1, function()
			if IsValid(rag) and debugAnim() then ragFall(rag, 1) else KH2Sora.Log("RAGFALL rag=%d t=1 gone", ri) end
		end)
	end
end

function KH2Sora.RagSkin(ply) -- the model with his face on his death ragdoll | nil: normal Sora's, that is the ragdoll itself
	local r = rags[ply]
	return r and r.skin and r.list[1] or nil
end

-- how a dead Sora is put together elsewhere (cl_float.lua): his parts but the Keyblade (plain = normal Sora's, should one not be made), the one with his face when he is no Sora, his last drawn pose
function KH2Sora.DeathLook(ply)
	local k = kids[ply]
	local out = { plain = { PARTS[1], PARTS[2], PARTS[3] }, mdls = {}, char = k and k.char or KH2Sora.LookOf(ply), skin = k and k.named and k.named.skin or nil, name = k and k.lastName or nil, cycle = k and k.lastCyc or 0 }
	local look = k and k.look or out.char -- (whom he is drawn as: attach)
	if look ~= "sora" then out.moves = Character.moves(look, KH2Sora.HasFile) end -- the last of mdls again, with KH2's own motion of hair and clothes
	local his = not k and KH2Sora.LookModels(out.char, "sora") -- (never drawn here: he died before this player came)
	if his then
		for i, m in ipairs(his) do
			out.mdls[i] = m[2]
			if m[1] == "body" then out.skin = m[2] end
		end
		return out
	end
	local mdls = k and k.mdls or PARTS
	for i = 1, #mdls - 1 do out.mdls[i] = mdls[i] end
	return out
end

local function scaleTargets(ply, list)
	local out = {}
	if not keys then return out end
	local names = {}
	for _, bones in pairs(keys) do
		for b in pairs(bones) do names[b] = true end
	end
	for b in pairs(names) do
		local id = ply:LookupBone(b)
		if id then
			out[b] = { ply, id }
		else
			for _, c in ipairs(list) do
				local cid = c:LookupBone(b)
				if cid then
					out[b] = { c, cid }
					break
				end
			end
		end
	end
	return out
end

local formRemove -- drive task 9 (below)

local function remove(ply, why)
	local k = kids[ply]
	if not k then return end
	kids[ply] = nil
	formRemove(k)
	for _, c in ipairs(k.list) do
		if IsValid(c) then c:Remove() end
	end
	if IsValid(ply) then
		KH2Sora.HideBody(ply, false)
		for _, t in pairs(k.scale) do
			if t[1] == ply and t.on ~= nil then ply:ManipulateBoneScale(t[2], ONE) end -- (never drawn here: nothing to set back, and setting it makes a bone object)
		end
	end
	KH2Sora.KbDrop(k)
	KH2Sora.Log("PARTS remove ply=%s why=%s", IsValid(ply) and ply:EntIndex() or "?", why)
end

-- a part on its player (or form body): bonemerged, at his place
local function putOn(c, parent)
	c:SetParent(parent)
	c:SetPos(parent:GetPos())
	c:SetAngles(parent:GetAngles())
	c:AddEffects(EF_BONEMERGE)
end

-- 1.0.1: is the part still on him? again = he was out of sight: take it off first, the engine may still name him as the parent
local function hold(c, parent, again)
	if not again and c:GetParent() == parent then return 0 end
	c:SetParent(NULL)
	putOn(c, parent)
	c:InvalidateBoneCache()
	return 1
end

-- 1.0.1: a part the engine removed (GMod issue 3184: on a bad line)
local function lost(k)
	for _, c in ipairs(k.list) do
		if not IsValid(c) then return true end
	end
	if k.kb and not IsValid(k.kb.ent) then return true end
	for _, c in ipairs(k.form and k.form.list or {}) do
		if not IsValid(c) then return true end
	end
	return false
end

-- Roxas' hair and clothes: the model for the move `name`, KH2's own motion or physics -> the one NOT drawn now
-- the hem of his jacket (core/hem.lua): in the moves he lacks and in the forms it hangs on his back; in his own standing moves it is turned as his own body
-- bends (not in the Aerial Dodge, a form's fall). It stays out of him in all of them but the hover and the glides. The front edge of the black shirt under it (Hem.FRONT) hangs
-- on the low back joint b002 in every move, or the trousers come out through it; the Nobody sign at his zip lies on the shirt (Hem.sign)
local hemRest, hemBody = nil, Hem.body() -- hem bone -> its place against the chest in his idle | false (a build without the bones)
local M4, M5 = {}, {}
local function read(o, m)
	o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8], o[9], o[10], o[11], o[12] = m:Unpack()
	return o
end
local function hemIds(c)
	local ids = { hem = {}, front = {} }
	for k, n in pairs(Hem.JOINTS) do
		ids[k] = c:LookupBone(n)
		if not ids[k] then return false end
	end
	for i, b in ipairs(Hem.BONES) do
		ids.hem[i] = c:LookupBone(b[1])
		if not ids.hem[i] then return false end
	end
	for i, f in ipairs(Hem.FRONT) do ids.front[i] = c:LookupBone(f[1]) or false end
	ids.sign = c:LookupBone(Hem.SIGN)
	return ids
end
local function hemLoad(path) -- once: a model of its own in frame 0 of his idle, asked and removed
	hemRest = false
	local c = ClientsideModel(path, RENDERGROUP_OPAQUE)
	if not IsValid(c) then return end
	c:SetNoDraw(true)
	c:ResetSequence(c:LookupSequence("idle"))
	c:SetPlaybackRate(0)
	c:SetCycle(0)
	c:SetupBones()
	local ids = hemIds(c)
	local chest = ids and c:GetBoneMatrix(ids.chest)
	if chest then
		local rest, m, inv = {}, read({}, chest), nil
		inv = { m[1], m[5], m[9], -(m[1] * m[4] + m[5] * m[8] + m[9] * m[12]), m[2], m[6], m[10], -(m[2] * m[4] + m[6] * m[8] + m[10] * m[12]),
			m[3], m[7], m[11], -(m[3] * m[4] + m[7] * m[8] + m[11] * m[12]) }
		for i = 1, #Hem.BONES do
			local b = c:GetBoneMatrix(ids.hem[i])
			if not b then rest = false break end
			rest[i] = Hem.mul({}, inv, read({}, b))
		end
		hemRest = rest
	end
	c:Remove()
end
-- (GetBoneMatrix makes a new matrix each time: nothing is asked for that is not used, nor twice in one go)
local ALL, FEW = {}, { "chest", "back", "low", "belly" } -- FEW: all that front, sign, turn, lean and loose look at (clear: his hips and thighs too)
for k in pairs(Hem.JOINTS) do ALL[#ALL + 1] = k end
local HEMS = {} -- hemFix's matrices of the hem, as it set them
local HUNG = {} -- hemClear: the nine at his own size, before any of them is lifted
local NEAR = {} -- the same, false where a corner is let be: its neighbour does not have to make up for it
for i = 1, #Hem.BONES do HUNG[i] = {} end
local function hemJoints(ids, c, want, chest) -- his joints at his own size -> how large he is | nil; chest = its matrix if somebody asked already
	for i = 1, #want do
		local k = want[i]
		local m = k == "chest" and chest or c:GetBoneMatrix(ids[k])
		if not m then return nil end
		read(hemBody[k], m)
	end
	local s = Hem.size(hemBody.chest)
	if s < 0.01 then return nil end -- (somebody hides his bones)
	if math.abs(s - 1) > 1e-4 then
		for i = 1, #want do Hem.times(hemBody[want[i]], hemBody[want[i]], 1 / s) end
	else
		s = 1
	end
	return s
end
local function hemPut(c, id, m, s)
	if s ~= 1 then Hem.times(M4, M4, s) end
	m:SetUnpacked(M4[1], M4[2], M4[3], M4[4], M4[5], M4[6], M4[7], M4[8], M4[9], M4[10], M4[11], M4[12], 0, 0, 0, 1)
	c:SetBoneMatrix(id, m)
end
local function hemFix(h, c, chest) -- -> how large he is, if hemClear can go on from here (all joints read); true: the hem was set, by HEMS
	local ids = h.hemIds[c]
	local size = ids and hemJoints(ids, c, c == h.now and ALL or FEW, chest)
	if not size then return end
	for i, f in ipairs(Hem.FRONT) do
		local m = ids.front[i] and c:GetBoneMatrix(ids.front[i])
		if m then
			read(M4, m)
			if size ~= 1 then Hem.times(M4, M4, 1 / size) end
			Hem.front(M4, hemBody, f, M4)
			hemPut(c, ids.front[i], m, size)
		end
	end
	local sign = ids.sign and c:GetBoneMatrix(ids.sign)
	if sign then
		read(M4, sign)
		if size ~= 1 then Hem.times(M4, M4, 1 / size) end
		Hem.sign(M4, hemBody.chest, M4)
		hemPut(c, ids.sign, sign, size)
	end
	local carry = 0
	if c == h.moves then
		carry = h.hang > 0 and h.hang * (h.hangQ[3] + (1 - h.hangQ[3]) * Hem.bent(hemBody)) or 0
		if h.hemW <= 0 and carry <= 0 then return c == h.now and size or nil end
		Hem.turn(M5, hemBody, h.hemQ, h.hemW * (1 - carry)) -- (both follow his back: never twice)
	elseif hemRest then
		Hem.tick(h.hemS, CurTime())
		Hem.lean(M5, hemBody, h.hemS)
	else
		return
	end
	for i = 1, #Hem.BONES do
		local m = c:GetBoneMatrix(ids.hem[i])
		if m then
			read(M4, m)
			if size ~= 1 then Hem.times(M4, M4, 1 / size) end
			if c == h.moves then
				Hem.spin(M4, M5, M4)
				if carry > 0 then Hem.carry(M4, hemBody, h.hangQ[Hem.part(i)], carry, M4) end
			else
				Hem.loose(M4, M5, hemBody, hemRest[i], M4)
			end
			hemPut(c, ids.hem[i], m, size)
		end
		HEMS[i] = m
	end
	if c == h.now then return size, true end
end
local function most(h, c, i) -- how far a corner of it may be lifted
	if c ~= h.moves then return nil end
	return Hem.most(h.name, i)
end
local function hemClear(h, c, size, known) -- size, known = hemFix's, just before with nothing in between; the hem out of him; after a fade, too: the mix of two moves lies between them, where he may be
	local ids = h.hemIds[c]
	if not ids or not hemRest then return end
	size = size or hemJoints(ids, c, ALL)
	if not size then return end
	Hem.tick(h.hemS, CurTime())
	local all = c == h.moves and NEAR or nil -- (in Sora's moves and the forms the hem hangs by physics: there it would stand open)
	for i = 1, #Hem.BONES do
		local m = known and HEMS[i] or c:GetBoneMatrix(ids.hem[i])
		HEMS[i] = m
		if m then
			read(HUNG[i], m)
			if size ~= 1 then Hem.times(HUNG[i], HUNG[i], 1 / size) end
			NEAR[i] = most(h, c, i) ~= 0 and HUNG[i]
		else
			all = nil
		end
	end
	for i = 1, #Hem.BONES do
		if HEMS[i] then
			Hem.clear(M4, hemBody, HUNG[i], Hem.BONES[i][2], i, h.hemS, most(h, c, i), all)
			hemPut(c, ids.hem[i], HEMS[i], size)
		end
	end
end
local function hairSize(h, c) -- -> his chest's matrix; the engine's jigglebones know no size: a player made small had hair as large as before
	local ids = h.hemIds[c]
	local chest = ids and c:GetBoneMatrix(ids.chest)
	if not chest then return end
	local s = Hem.size(read(M4, chest))
	if s < 0.01 or math.abs(s - 1) <= 1e-4 then return chest end
	local v = Vector(s, s, s)
	for _, b in ipairs(h.bones) do
		local m = c:GetBoneMatrix(b[c])
		if m then
			m:SetScale(v)
			c:SetBoneMatrix(b[c], m)
		end
	end
	return chest
end
-- h.hang: how much of Hem.carry; h.hemW, h.hemQ: how much of the turn, and his body's bend; from one move of his to the next over 10 frames (the models' own blend is 8 to 16)
local function hemStep(h, name, t, fresh)
	local q = not h.form and not h.air and h.has[name] and Hem.own(name) or nil
	local a = fresh and 1 or math.min(math.max(t - (h.hemT or t), 0) * 6, 1)
	h.hemT = t
	if q then
		local b = h.hemW <= 0 and 1 or a
		for i = 1, 9 do h.hemQ[i] = h.hemQ[i] + (q[i] - h.hemQ[i]) * b end
	end
	-- his jumps, fall, landing and glides: the hem goes along with his low back, in the High Jump and the glides all the way, else as far as he bends (Hem.bent: that has no steps itself); in over 5 frames, out over 10
	local hang = h.has[name] and Hem.hangs(name, h.form)
	if hang then -- how it hangs, from one of them to the next over 10 frames as well
		local b, q = h.hang <= 0 and 1 or a, h.hangQ
		for p = 1, 2 do for i = 1, 12 do q[p][i] = (q[p][i] or 0) + (hang[p][i] - (q[p][i] or 0)) * b end end
		q[3] = q[3] + (hang[3] - q[3]) * b
	end
	h.hang = fresh and (hang and 1 or 0) or hang and math.min(h.hang + a * 2, 1) or math.max(h.hang - a, 0)
	h.hemW = fresh and (q and 1 or 0) or q and math.min(h.hemW + a, 1) or math.max(h.hemW - a, 0)
end

-- which of them are hair: what hangs on the head's top joint (split.py: b141). Asked while its bones are built: a new model knows no parents (all -1)
local function hairBones(h)
	local head = h.moves:LookupBone("b141")
	for _, b in ipairs(h.bones) do
		local up = b[h.moves]
		h.known = h.known or h.moves:GetBoneParent(up) >= 0
		while up and up >= 0 and up ~= head do up = h.moves:GetBoneParent(up) end
		b.hair = head ~= nil and up == head
	end
end
local function hairBlend(h, c) -- BuildBonePositions: from the other model's bones to c's own
	if h.hemIds[c] == nil then h.hemIds[c] = hemIds(c) end
	local chest, size, known = c == h.swing and hairSize(h, c) or nil, nil, nil -- first: what follows counts on it
	if c == h.now or c == h.from then size, known = hemFix(h, c, chest) end
	if h.now ~= c then return end -- (the one he comes from: its hem is lifted once, after the mix)
	if not h.known and c == h.moves then hairBones(h) end
	local from = h.from and IsValid(h.from) and h.from or nil
	local swings = c == h.moves and h.loose > 0 and IsValid(h.swing) and h.swing or nil -- the hair on its own (hairPick)
	if not from and not swings then
		hemClear(h, c, size, known)
		return
	end
	for _, b in ipairs(h.bones) do
		local src, w = from, h.f
		if swings and b.hair then src, w = swings, 1 - h.loose end
		if c == h.swing and b.hair then w = 1 - (1 - w) * (1 - (h.left or 0)) end -- it swung before the change already: nothing to fade
		local old, new = src and src:GetBoneMatrix(b[src]), src and c:GetBoneMatrix(b[c])
		if old and new then
			local f, u = LerpVector(w, old:GetForward(), new:GetForward()), LerpVector(w, old:GetUp(), new:GetUp())
			new:SetTranslation(LerpVector(w, old:GetTranslation(), new:GetTranslation()))
			new:SetAngles(f:AngleEx(u))
			c:SetBoneMatrix(b[c], new)
		end
	end
	hairSize(h, c) -- (the angles were set anew)
	hemClear(h, c)
end
local function hairMake(swing, moves, form)
	local h = { swing = swing, moves = moves, form = form, has = {}, still = {}, at = {}, bones = {}, f = 1, loose = 0, hemIds = {}, hemW = 0, hang = 0, hangQ = { {}, {}, 0 }, hemS = Hem.state(), hemQ = { 1, 0, 0, 0, 1, 0, 0, 0, 1 } }
	if hemRest == nil and hemIds(swing) then hemLoad(moves:GetModel()) end
	for i = 0, 127 do
		local n = string.format("rx%02d", i)
		local a, b = swing:LookupBone(n), moves:LookupBone(n)
		if a and b then h.bones[#h.bones + 1] = { [swing] = a, [moves] = b } end
	end
	for _, c in ipairs({ swing, moves }) do c:AddCallback("BuildBonePositions", function(e) hairBlend(h, e) end) end
	return h
end
local function hairPick(h, name)
	local air = h.has[name]
	if air == nil then -- false = physics, true = this very move, else the move he takes them from (a form: only those)
		local hair
		air, hair, h.at[name] = Character.air(name, h.form)
		h.still[name] = hair == false
		air = air or not h.form and name
		air = air and (h.moves:LookupSequence(air) or -1) >= 0 and ((h.form or air ~= name) and air or true)
		h.has[name] = air
	end
	h.air, h.sway, h.name = air and air ~= true and air or nil, h.at[name], name
	local want, t = h.has[name] and h.moves or h.swing, CurTime()
	-- the jacket of his fall, the hair swinging as before: h.loose = how much, over the glide's own blend (16 frames)
	local loose, was = h.still[name] and air and 1 or 0, h.loose
	if h.now ~= h.moves then h.loose = loose end -- it swung until now, or goes to physics whole
	local step = math.max(t - (h.looseT or t), 0) * 60 / 16
	h.loose, h.looseT = loose > h.loose and math.min(h.loose + step, 1) or math.max(h.loose - step, loose), t
	if h.loose > 0 and want == h.moves and IsValid(h.swing) then
		h.swing:InvalidateBoneCache()
		h.swing:SetupBones()
	end
	hemStep(h, name, t, want == h.moves and h.now ~= want)
	if h.now ~= want then
		-- a move of his own in between: the turn with the back starts anew; the lift goes on, it is the same in both
		if want == h.swing and not h.from then h.hemS.q[9] = nil end
		local gfr = math.max(tonumber(string.match(name, "_b(%d+)$")) or 0, 6) -- at a KH2 cut too (6 = ours): physics is not KH2's pose
		h.from, h.t0, h.len, h.now = h.now, t, gfr / 60, want
		h.left = want == h.swing and was or 0 -- how loose the hair was
		if debugAnim() then KH2Sora.Log("PARTS hair=%s seq=%s fade=%d", want == h.moves and "kh2" or "physics", name, gfr) end
	end
	if h.from then
		h.f = (t - h.t0) / h.len
		if h.f >= 1 or h.f < 0 or not IsValid(h.from) then
			h.from = nil
		else
			h.from:InvalidateBoneCache()
			h.from:SetupBones()
		end
	end
	return want == h.moves and h.swing or h.moves
end
-- the move and cycle his hair and clothes play in the model c: by its own clock, the body's move is another one
local function hairPlay(h, c, name, cyc)
	if not h or c ~= h.moves then return name, cyc end
	local t = CurTime()
	if not h.air then
		h.last, h.lastCyc, h.lastT = name, cyc, t
		return name, cyc
	end
	if h.sway then
		local s = h.sway
		h.last = nil
		-- from the hover into a glide its middle goes over softly: three frames of it in 0.4 s
		local dt = t - (h.midT or -1)
		h.mid = dt >= 0 and dt < 0.2 and h.mid + math.max(math.min(s.mid - h.mid, dt * 7.5), -dt * 7.5) or s.mid
		h.midT = t
		return h.air, (h.mid + s.sway * math.sin(t * 2 * math.pi / s.every)) / s.last
	end
	if h.lenOf ~= h.air then
		h.lenOf, h.len1 = h.air, math.max(c:SequenceDuration(c:LookupSequence(h.air)) or 0, 0.1)
	end
	if h.last then -- out of that very move of his: on from where it was
		if string.gsub(h.last, "_b%d+$", "") == string.gsub(h.air, "_b%d+$", "") then h.phase = h.lastCyc - h.lastT / h.len1 end
		h.last = nil
	end
	return h.air, (t / h.len1 + (h.phase or 0)) % 1
end

local function dress(c, ply) if KH2Sora.KbDress then KH2Sora.KbDress(c, ply) end end -- a costume's colours (cl_kbdress.lua)
local SORAS = { fingers = PARTS[1], hair = PARTS[2], coat = PARTS[3] }
local function attach(ply)
	local list = {}
	local char = KH2Sora.LookOf(ply) -- Roxas or a costume: his own body hidden, these in its place (sh_costume.lua)
	local skin = KH2Sora.LookModels(char, "sora")
	local mdls, named = PARTS, SORAS
	if skin then
		mdls, named = {}, {}
		for i, m in ipairs(skin) do mdls[i], named[m[1]] = m[2], m[2] end
		named.skin = named.body
		mdls[#mdls + 1] = PARTS[#PARTS]
	end
	local function make(from, to)
		for i = from, to do
			local mdl = mdls[i]
			local c = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
			if IsValid(c) then
				c:SetNoDraw(true) -- drawn from PostPlayerDraw only
				putOn(c, ply)
				c:SetPlaybackRate(0)
				list[#list + 1] = c
			else
				KH2Sora.Log("PARTS could not create %s", mdl)
			end
		end
	end
	make(1, #mdls - 1)
	if skin and not whole(list, #skin, skin[1][2]) then
		skin, mdls, named = nil, PARTS, SORAS
		make(1, #mdls - 1)
	end
	if skin then outfit(list, char) end
	make(#mdls, #mdls) -- the Keyblade
	local bladeIdx = nil
	for i, c in ipairs(list) do
		if c:GetModel() == PARTS[#PARTS] then bladeIdx = i; dress(c, ply) end
	end
	local hair, moves = nil, skin and bladeIdx == #mdls and Character.moves(char, KH2Sora.HasFile) -- all his parts are there
	if moves then
		local c = ClientsideModel(moves, RENDERGROUP_OPAQUE)
		if IsValid(c) then
			c:SetNoDraw(true)
			putOn(c, ply)
			c:SetPlaybackRate(0)
			list[#list + 1] = c
			hair = hairMake(list[bladeIdx - 1], c) -- his own part stands just before the Keyblade
		end
	end
	kids[ply] = { list = list, scale = scaleTargets(ply, list), scaleKeys = keys ~= nil, bladeIdx = bladeIdx, char = char, look = skin and char or "sora", mdls = mdls, named = named, hair = hair } -- char = whom he should be, look = whom he is
	KH2Sora.Log("PARTS attach n=%d ply=%d scalebones=%d%s", #list, ply:EntIndex(), table.Count(kids[ply].scale), skin and " as=" .. char or "")
end

local PART_MODEL = { keyblade = PARTS[4], keyblade_kk = PARTS[4] }
function KH2Sora.PartEnt(ply, name)
	local k = kids[ply]
	if not k then return nil end
	if name == "keyblade" and KH2Sora.KbThrown and KH2Sora.KbThrown(ply) then return nil end -- limit task 10: it is in the air
	-- drive task 9: the form's models while the form is drawn
	local f = k.formDrawn and k.form
	if f then
		if name == "body" then return f.body end
		if name == "skin" then return f.skin end
		if name == "keyblade" or name == "keyblade_kk" then return IsValid(f.kb_r) and f.kb_r or nil end
		if name == "keyblade_l" then return IsValid(f.kb_l) and f.kb_l or nil end
	end
	if name == "keyblade" and k.kb and IsValid(k.kb.ent) then return k.kb.ent end -- keyblades task 8
	local mdl = PART_MODEL[name] or k.named and name ~= "body" and k.named[name]
	if not mdl then return nil end
	for _, c in ipairs(k.list) do
		if IsValid(c) and c:GetModel() == mdl then return c end
	end
	return nil
end

-- fx plan task 5: is the Keyblade part drawn on this Sora (the last draw's rule above)? cl_fx.lua draws no trail
-- without it (KH2 ends the trail when the weapon is hidden, EXE with EXE)
function KH2Sora.BladeDrawn(ply)
	local k = kids[ply]
	return k ~= nil and k.blade == true
end

-- release task 2: a Sora drawn as the stand-in model (cl_standin.lua: no build on this PC) gets no parts
local function standIn(ply) return KH2Sora.StandIn ~= nil and KH2Sora.StandIn(ply) end

hook.Add("Think", "kh2sora_parts", function()
	for ply, r in pairs(rags) do
		if not IsValid(ply) or not IsValid(r.rag) or ply:GetRagdollEntity() ~= r.rag or KH2Sora.FloatOf and KH2Sora.FloatOf(ply) then ragRemove(ply) end
	end
	for ply, k in pairs(kids) do
		if IsValid(ply) and not ply:Alive() and not rags[ply] and not (KH2Sora.FloatOf and KH2Sora.FloatOf(ply)) then -- (he floats: cl_float.lua)
			local rag = ply:GetRagdollEntity()
			if IsValid(rag) then ragAttach(ply, rag, k) end
		end
	end
	for ply in pairs(kids) do
		if not IsValid(ply) then
			remove(ply, "gone")
		elseif not KH2Sora.AnimActive(ply) then
			remove(ply, "inactive")
		elseif standIn(ply) then
			remove(ply, "standin")
		elseif KH2Sora.LookOf(ply) ~= kids[ply].char then
			remove(ply, "character") -- made anew just below
		elseif lost(kids[ply]) then
			remove(ply, "lost") -- made anew just below
		end
	end
	for _, ply in ipairs(player.GetAll()) do
		if not kids[ply] and KH2Sora.AnimActive(ply) and not standIn(ply) then attach(ply) end
		refWatch(ply)
	end
	for ply, k in pairs(kids) do
		if IsValid(ply) then
			if k.named and k.named.skin then KH2Sora.HideBody(ply, true) end
			KH2Sora.FormEnsure(ply, k)
			KH2Sora.FormDress(ply, k)
			KH2Sora.KbEnsure(ply, k)
		end
	end
	for ply, r in pairs(rags) do -- 1.0.1
		if r.skin then KH2Sora.HideBody(r.rag, true) end
		if IsValid(r.rag) and not r.rag:IsDormant() then
			local n = 0
			for _, c in ipairs(r.list) do
				if IsValid(c) then n = n + hold(c, r.rag, r.again) end
			end
			r.again = nil
			if n > 0 then KH2Sora.Log("PARTS rehold ragdoll=%d n=%d", r.rag:EntIndex(), n) end
		end
	end
end)

hook.Add("EntityRemoved", "kh2sora_parts", function(ent)
	if kids[ent] then remove(ent, "removed") end
	if rags[ent] then ragRemove(ent) end
end)

-- 1.0.1: he is in this client's sight again (false = he leaves it)
hook.Add("NotifyShouldTransmit", "kh2sora_parts", function(ent, inSight)
	local k = kids[ent]
	if k and inSight then k.again = true end
	for _, r in pairs(rags) do
		if r.rag == ent and inSight then r.again = true end
	end
end)

-- KH2Sora.PartsOf = the player whose parts are being drawn right now, else nil. For each part that hangs on him the engine asks for his bones again: a
-- whole run of the player draw hooks with flags 0 that draws nothing (4 of the 5 runs in every pass). Our hooks were through with him before the first
-- part, so they leave at once then
-- KH2 bone scale for this frame (lerp between the two baked frames around p.frame)
local drawing = false -- a bonemerged part's DrawModel runs the player's draw hooks again: no re-entry

-- one model's KH2 bone scale at frame p.frame of motion keys (seq -> bone -> flat x,y,z per frame), targets bone -> {ent, id}. His own body's bones may be
-- set up already in this picture (the arena's shadows ask for his hips, sh_anim.lua puts him where he is drawn): with the last scale. So again, if it changed
local function applyScale(ply, k, targets, allKeys, p)
	local seqKeys = allKeys[p.base]
	local probe = debugAnim()
	local f0 = math.floor(p.frame)
	local w = p.frame - f0
	local anew = false
	for b, t in pairs(targets) do
		local a = seqKeys and seqKeys[b]
		local ent = t[1]
		if IsValid(ent) then
			if ent == ply then boneMoved(ply) end
			if a then
				local i0 = 3 * f0
				-- drive task 9: a frame past the keys (the base model drawing a form's longer motion: fallback) holds the
				-- last frame (main never asks past them)
				if i0 + 3 > #a then i0 = math.max(0, 3 * (math.floor(#a / 3) - 1)) end
				local i1 = (3 * (f0 + 1) < #a) and 3 * (f0 + 1) or i0
				local v = t.scale -- (one Vector a bone, used again: the engine copies it)
				if not v then v = Vector(1, 1, 1) t.scale = v end
				local x, y, z = Lerp(w, a[i0 + 1], a[i1 + 1]), Lerp(w, a[i0 + 2], a[i1 + 2]), Lerp(w, a[i0 + 3], a[i1 + 3])
				if ent == ply and (not t.on or v.x ~= x or v.y ~= y or v.z ~= z) then anew = true end
				v.x, v.y, v.z, t.on = x, y, z, true
				ent:ManipulateBoneScale(t[2], v)
				if probe and ply == LocalPlayer() and RealTime() >= (k.probeAt or 0) then
					-- the bone matrix is from the last bone setup (the previous frame)
					local m = ent:GetBoneMatrix(t[2])
					KH2Sora.Log("SCALE %s %s on=%s want=%.3f,%.3f,%.3f matrix=%s", p.base, b,
						string.GetFileFromFilename(ent:GetModel()), v.x, v.y, v.z, m and tostring(m:GetScale()) or "?")
				end
			else
				if ent == ply and t.on then anew = true end
				t.on = false
				ent:ManipulateBoneScale(t[2], ONE)
			end
		end
	end
	if anew then ply:InvalidateBoneCache() end
	if probe and ply == LocalPlayer() and RealTime() >= (k.probeAt or 0) then k.probeAt = RealTime() + 1 end
end

local cvCombat = nil -- kh2sora_feature_combat (replicated), looked up once it exists

-- ---- drive task 9: the form body (header) ----
local Forms = include("kh2sora/core/forms.lua")
assert(Forms, "kh2sora: forms.lua failed to load")
local cvDrive = GetConVar("kh2sora_feature_drive")
local fallbackSaid = {} -- "ply:form:why" -> true (the PARTS fallback line, once)
local cvFormKb = {} -- master task 1: form id -> its kbCvar ConVar | false (a one-Keyblade form)
local function formKbSet(id)
	local cv = cvFormKb[id]
	if cv == nil then
		local d = Forms.DEFS[id]
		cv = d and d.kbCvar and GetConVar(d.kbCvar) or false
		cvFormKb[id] = cv
	end
	return cv and string.lower(cv:GetString()) or ""
end
local function driveOn() return cvDrive ~= nil and cvDrive:GetBool() end

local hasCache = {} -- model path -> bool (this client's build; fixed for the session)
local function hasModel(path)
	local v = hasCache[path]
	if v == nil then
		v = file.Exists(path, "GAME")
		hasCache[path] = v
	end
	return v
end

local formKeys = {} -- form key -> gen/<form>_scalekeys.lua table | false (read on the first form draw only)
local function formScaleKeys(key)
	local t = formKeys[key]
	if t == nil then
		local rel = "kh2sora/gen/" .. key .. "_scalekeys.lua"
		local r, why = KH2Sora.GenLoad:read(rel, { once = true })
		if why == "pending" then return nil end -- the server's mode not known yet: ask again next draw
		t = r or false
		if not t then KH2Sora.Log("PARTS no %s: the form's KH2 bone scale off (run tools\\Convert-Sora.ps1)", rel) end
		formKeys[key] = t
	end
	return t or nil
end

local missingLogged = {}
local function formModel(path, parent)
	if not hasModel(path) then
		if not missingLogged[path] then
			missingLogged[path] = true
			KH2Sora.Log("PARTS form no %s", path)
		end
		return nil
	end
	local c = ClientsideModel(path, RENDERGROUP_OPAQUE)
	if not IsValid(c) then
		KH2Sora.Log("PARTS could not create %s", path)
		return nil
	end
	c:SetNoDraw(true) -- drawn from PrePlayerDraw only
	if parent then putOn(c, parent) end
	c:SetPlaybackRate(0)
	return c
end

-- ---- keyblades task 8: the held Keyblade drawn in the Keyblade part's place (kh2sora_feature_keyblades 1) ----
-- k.kb = { ent, set } while he holds another Keyblade than the Kingdom Key and this client's build has its model
-- (Keyblades.mesh; the animation comes from its $includemodel). Else nil: the Kingdom Key part itself is drawn. That part stays
-- in k.list, undrawn while k.kb is (cl_weapons.lua measures its blade line for other melee weapons: PartEnt "keyblade_kk").
-- Log "PARTS kb ply=%d set=%s mesh=%s" on each change; a missing model: "KB fallback why=nomodel set=%s" once per set.
local Keyblades = include("kh2sora/core/keyblades.lua")
assert(Keyblades, "kh2sora: keyblades.lua failed to load")
function KH2Sora.KbDrop(k)
	local b = k.kb
	k.kb, k.kbSet = nil, nil
	if b and IsValid(b.ent) then b.ent:Remove() end
end
function KH2Sora.KbEnsure(ply, k)
	local set = KH2Sora.KbOn and KH2Sora.KbOn() and KH2Sora.HeldKeyblade(ply) or nil
	if set == k.kbSet then return end
	KH2Sora.KbDrop(k)
	k.kbSet = set
	if not set then return end
	local path = set ~= "00" and Keyblades.mesh(set, "sora", "r", hasModel) or nil
	local c = path and formModel(path, ply) or nil
	if c then
		dress(c, ply)
		k.kb = { ent = c, set = set }
	elseif set ~= "00" then
		KH2Sora.KbFallback("nomodel", set)
	end
	KH2Sora.Log("PARTS kb ply=%d set=%s mesh=%s", ply:EntIndex(), set, c and path or PARTS[#PARTS])
end
-- the set code of the Keyblade this client draws in his right (left = true: left) hand; "00" while it draws the Kingdom Key
-- for one it lacks (the trail then has the Kingdom Key's span too)
function KH2Sora.DrawnKb(ply, left)
	local k = kids[ply]
	if not k then return "00" end
	local f = k.formDrawn and k.form
	if f then return left and f.set_l or f.set_r or "00" end
	return k.kb and IsValid(k.kb.ent) and k.kb.set or "00"
end

formRemove = function(k)
	local f = k.form
	if not f then return end
	k.form, k.formDrawn = nil, false
	for _, c in ipairs(f.list) do
		if IsValid(c) then c:Remove() end
	end
end

-- a form's fingers, hair and coat (Roxas: his own three; a costume: its four of that form) -> { { path, skin = it is his body } .. }
local function formParts(char, key)
	local out = {}
	for i, m in ipairs(KH2Sora.LookModels(char, key) or {}) do out[i] = { m[2], skin = m[1] == "body" } end -- Roxas stays Roxas in a form (user 2026-12-19)
	if #out > 0 then return out end
	for i, part in ipairs({ "fingers", "hair", "coat" }) do out[i] = { "models/kh2sora/" .. key .. "_" .. part .. ".mdl", skin = false } end
	return out
end
-- before a boss fight (cl_fxready.lua, D-FX-26): what this player's form `want` will draw -> { path .. } | nil: no Drive, no such body. The first
-- model of a kind is read from the disk when it is made; so one is made and removed at once (KH2Sora.FormWarm), the engine keeps what it read
function KH2Sora.FormNeeds(ply, want)
	local k, key = kids[ply], Forms.name(want)
	local bodyPath = key and "models/kh2sora/" .. key .. "_body.mdl"
	if not (k and key and driveOn() and hasModel(bodyPath)) then return nil end
	local main = KH2Sora.KbOn and KH2Sora.KbOn() and KH2Sora.HeldKeyblade(ply) or nil
	local plan, out = Forms.draw_plan(want, true, formKbSet(want), hasModel, main), { bodyPath }
	for _, p in ipairs(formParts(k.look, key)) do out[#out + 1] = p[1] end
	out[#out + 1] = Character.models(k.look, key, hasModel) and Character.moves(k.look, hasModel) or nil
	if not Forms.DEFS[want].noKeyblade then out[#out + 1] = plan.kb_r or "models/kh2sora/kb/00_" .. key .. "_r.mdl" end
	out[#out + 1] = plan.kb_l
	return out
end
function KH2Sora.FormWarm(path)
	local c = hasModel(path) and ClientsideModel(path, RENDERGROUP_OPAQUE)
	if not IsValid(c) then return end
	c:SetNoDraw(true)
	c:Remove()
end
KH2Sora.FormKeys = formScaleKeys

-- Think: make / drop the form's models when the wanted form or the left set changes (no file read with the feature 0)
function KH2Sora.FormEnsure(ply, k)
	local want = driveOn() and ply.GetKS_form and ply:GetKS_form() or 0
	local set = want ~= 0 and formKbSet(want) or ""
	-- keyblades task 10: the held Keyblade is in the form's right hand (nil = feature 0: the Kingdom Key)
	local main = want ~= 0 and KH2Sora.KbOn and KH2Sora.KbOn() and KH2Sora.HeldKeyblade(ply) or nil
	local sig = want ~= 0 and (want .. ":" .. set .. (main and ":" .. main or "")) or nil
	if sig == k.formSig then return end
	local was = k.formSig
	k.formSig = sig
	formRemove(k)
	if not sig then
		if was then KH2Sora.Log("PARTS form ply=%d form=base body=0 kb_l=none", ply:EntIndex()) end
		return
	end
	local key = Forms.name(want)
	local bodyPath = key and ("models/kh2sora/" .. key .. "_body.mdl")
	local plan = Forms.draw_plan(want, bodyPath ~= nil and hasModel(bodyPath), set, hasModel, main)
	local f = { id = want, key = key, list = {}, parts = {} }
	if plan.body then
		f.body = formModel(bodyPath)
		if not f.body then plan = Forms.draw_plan(want, false, set, hasModel, main) end
	end
	if f.body then
		f.list[1] = f.body
		if KH2Sora.SwimBody then KH2Sora.SwimBody(f.body, ply) end
		if KH2Sora.FeetBody then KH2Sora.FeetBody(f.body, ply) end
		local function parts(look)
			local all, his = formParts(look, key), false
			for _, p in ipairs(all) do
				local c = formModel(p[1], f.body)
				if c then
					if p.skin then f.skin = c end
					f.parts[#f.parts + 1] = c
				end
				his = his or p.skin
			end
			if his and not whole(f.parts, #all, all[1][1]) then
				f.skin = nil
				return parts("sora")
			end
		end
		parts(k.look)
		for _, c in ipairs(f.parts) do f.list[#f.list + 1] = c end
		-- in the air his hair and clothes are his own fall's (Character.air): Roxas alone, and only when all of his parts are there (f.skin; k.look, not k.char)
		local moves = f.skin and Character.moves(k.look, hasModel)
		moves = moves and #f.parts == 3 and formModel(moves, f.body)
		if moves then
			f.list[#f.list + 1] = moves
			f.hair = hairMake(f.parts[3], moves, true)
		end
		-- anti task 6: a form without Keyblades (DEFS noKeyblade) has none here either
		local noKb = Forms.DEFS[want].noKeyblade
		f.kb_r = not noKb and formModel(plan.kb_r or "models/kh2sora/kb/00_" .. key .. "_r.mdl", f.body) or nil
		if f.kb_r then f.list[#f.list + 1] = f.kb_r; dress(f.kb_r, ply) end
		f.kb_l = plan.kb_l and formModel(plan.kb_l, f.body) or nil
		if f.kb_l then f.list[#f.list + 1] = f.kb_l; dress(f.kb_l, ply) end
		f.set_r, f.set_l = plan.set_r, f.kb_l and plan.set_l or nil -- keyblades task 8: DrawnKb
		if main and not noKb and f.set_r ~= main then KH2Sora.KbFallback("nomodel", main) end
		local sk = formScaleKeys(key)
		f.scale = {}
		if sk then
			local names = {}
			for _, bones in pairs(sk) do
				for b in pairs(bones) do names[b] = true end
			end
			for b in pairs(names) do
				for _, c in ipairs(f.list) do
					local id = c:LookupBone(b)
					if id then
						f.scale[b] = { c, id }
						break
					end
				end
			end
		end
		f.keys = sk
	end
	k.form = f
	KH2Sora.Log("PARTS form ply=%d form=%s body=%d kb_l=%s%s", ply:EntIndex(), tostring(key), f.body and 1 or 0,
		f.kb_l and plan.set_l or "none", main and f.body and plan.set_r and " kb_r=" .. plan.set_r or "")
	-- master1 review: once per player, form and why (not every Drive)
	local fk = plan.why and (ply:EntIndex() .. ":" .. tostring(key) .. ":" .. plan.why)
	if fk and not fallbackSaid[fk] then
		fallbackSaid[fk] = true
		KH2Sora.Log("PARTS fallback ply=%d why=%s", ply:EntIndex(), plan.why)
		if bodyPath and not f.body and KH2Sora.TellOnce then -- the file is there and no model came of it: that is not Setup's
			local why = hasModel(bodyPath) and "broken" or "nomodel"
			KH2Sora.TellOnce("form_" .. why, DrawHook.CHAT[why])
		end
	end
end

-- Roxas's own clothes in a form (sh_formclothes.lua): a skin of his models, so switching them makes nothing anew. A model from an older build has none: the
-- engine draws its first
local function formClothes(ply, k)
	local base = k.look == "roxas" and KH2Sora.OutfitSkin and KH2Sora.OutfitSkin(ply) or 0 -- a form's clothes in his normal state
	if (k.clothes or 0) ~= base then
		k.clothes = base
		for i, c in ipairs(k.list) do if i ~= k.bladeIdx and IsValid(c) then c:SetSkin(base) end end
		KH2Sora.Log("PARTS clothes ply=%d form=none skin=%d", ply:EntIndex(), base)
	end
	local f = k.form
	if not (f and f.skin and k.look == "roxas" and KH2Sora.FormClothes) then return end
	local n = KH2Sora.FormClothes(ply, f.key)
	if (f.clothes or 0) == n then return end
	f.clothes = n
	for _, c in ipairs(f.parts) do if IsValid(c) then c:SetSkin(n) end end
	if f.hair and IsValid(f.hair.moves) then f.hair.moves:SetSkin(n) end
	KH2Sora.Log("PARTS clothes ply=%d form=%s skin=%d", ply:EntIndex(), tostring(f.key), n)
end
KH2Sora.FormDress = formClothes

function KH2Sora.FormDrawn(ply)
	local k = kids[ply]
	return k ~= nil and k.formDrawn and k.form and k.form.key or nil
end

-- the pick's sequence on a form model (R17: idle where it lacks the motion; said once per model and motion)
local function formSeq(c, p)
	if c.kh2sora_seqName == p.seq then return end
	c.kh2sora_seqName = p.seq
	local id = c:LookupSequence(p.seq)
	if not id or id < 0 then id = c:LookupSequence(p.base) end
	if (not id or id < 0) and p.engine then id = c:LookupSequence(KH2Sora.AnimPick.FALLBACK[p.base] or p.base) end -- (most forms have no Glide of their own; cl_swim.lua makes the rest)
	if not id or id < 0 then
		c.kh2sora_missing = c.kh2sora_missing or {}
		if not c.kh2sora_missing[p.base] then
			c.kh2sora_missing[p.base] = true
			KH2Sora.Log("PARTS no sequence %s on %s: idle", p.base, string.GetFileFromFilename(c:GetModel() or "?"))
		end
		id = c:LookupSequence("idle")
	end
	if id and id >= 0 then c:ResetSequence(id) end
end

KH2Sora.FormSeq = formSeq
-- What he is drawn with in the pick p, for his shadow (cl_bodyshadow.lua) -> nil: he has no parts here | one table for all, good until the next call:
-- { body = the model that carries the rest, parts = { path .. } hair, coat, Keyblades, skins = { .. }, blades = { true for a Keyblade }, form = key | nil, from = { the model that is drawn: of Roxas' two for hair and clothes the one whose turn it is } }; what is not drawn now (a Keyblade put away, thrown) is not in it
local shadowLook = { parts = {}, skins = {}, blades = {}, from = {} }
function KH2Sora.ShadowLook(ply, p)
	local k = kids[ply]
	if not k then return nil end
	local t = shadowLook
	for i = #t.parts, 1, -1 do t.parts[i], t.skins[i], t.blades[i], t.from[i] = nil, nil, nil, nil end
	local blade = k.blade == true -- (the last draw's rule)
	local thrown = KH2Sora.KbThrown ~= nil and KH2Sora.KbThrown(ply)
	local function add(c, show, kb)
		if not show or not IsValid(c) then return end
		local i = #t.parts + 1
		t.parts[i], t.skins[i], t.blades[i] = c:GetModel(), c:GetSkin() or 0, kb == true
		local h = k.form and k.form.hair
		if not (h and c == h.swing) then h = k.hair end
		t.from[i] = h and c == h.swing and IsValid(h.now) and h.now or c
	end
	local f = k.form
	if f and IsValid(f.body) and p.form == f.id and driveOn() then
		t.form, t.body = f.key, (IsValid(f.skin) and f.skin or f.body):GetModel()
		for _, c in ipairs(f.parts) do
			if c ~= f.skin and IsValid(c) and not c:GetModel():find("_fingers", 1, true) then add(c, true) end
		end
		add(f.kb_r, blade and not thrown, true)
		add(f.kb_l, blade, true)
		return t
	end
	local skin = k.named and k.named.skin
	t.form, t.body = nil, skin or ply:GetModel()
	for i, c in ipairs(k.list) do
		local path = i ~= k.bladeIdx and IsValid(c) and c:GetModel()
		if path and path ~= skin and not (k.hair and c == k.hair.moves) and not path:find("_fingers", 1, true) then add(c, true) end
	end
	add(k.kb and IsValid(k.kb.ent) and k.kb.ent or k.list[k.bladeIdx or 0], blade and not thrown, true)
	return t
end

local function away(ply) return KH2Sora.BossHandsFull ~= nil and KH2Sora.BossHandsFull(ply) or KH2Sora.KbAway ~= nil and KH2Sora.KbAway(ply) or KH2Sora.Swimming ~= nil and KH2Sora.Swimming(ply) end -- L3 (sh_sheath.lua); both hands are busy in the water (cl_swim.lua)
local function drawForm(ply, k, f, p, flags)
	if KH2Sora.ApplyDrawOrigin then KH2Sora.ApplyDrawOrigin(ply) end
	k.lastName, k.lastCyc = p.seq, p.cycle -- (as drawParts: what he dies in)
	local body = f.body
	body:SetPos(ply:GetPos())
	body:SetAngles(ply:GetRenderAngles())
	-- the Keyblades: the base Keyblade part's rule (drawParts)
	cvCombat = cvCombat or GetConVar("kh2sora_feature_combat")
	local held = KH2Sora.WeaponsOn ~= nil and KH2Sora.WeaponsOn() and WepDraw.held(KH2Sora.WeaponKind(ply))
	local blade = WepDraw.blade_drawn(cvCombat ~= nil and cvCombat:GetBool(), KH2Sora.HasKeyblade == nil or
		KH2Sora.HasKeyblade(ply), held) and not away(ply) and not Forms.DEFS[f.id].noKeyblade -- (cl_fx.lua: no trail either)
	if k.blade ~= blade then
		k.blade = blade
		if debugAnim() then KH2Sora.Log("PARTS keyblade drawn=%d ply=%d", blade and 1 or 0, ply:EntIndex()) end
	end
	if f.keys then applyScale(ply, k, f.scale, f.keys, p) end
	local h, other = f.hair, nil
	if h and IsValid(h.swing) and IsValid(h.moves) then
		-- his body in this picture's pose first: hairPick asks for bones that hang on it (else his hair stood where his head was a picture ago)
		formSeq(body, p)
		body:SetPlaybackRate(0)
		body:SetCycle(p.cycle)
		body:InvalidateBoneCache()
		body:SetupBones()
		other = hairPick(h, p.seq)
	end
	for _, c in ipairs(f.list) do
		if IsValid(c) and c ~= other then
			local seq, cyc = hairPlay(h, c, p.seq, p.cycle)
			if seq == p.seq then
				formSeq(c, p)
			elseif c.kh2sora_seqName ~= seq then
				c.kh2sora_seqName = seq
				c:ResetSequence(c:LookupSequence(seq))
			end
			c:SetPlaybackRate(0)
			c:SetCycle(cyc)
		end
	end
	local thrown = KH2Sora.KbThrown ~= nil and KH2Sora.KbThrown(ply) -- limit task 10: Strike Raid's Keyblade is in the air
	for _, c in ipairs(f.list) do
		if IsValid(c) and c ~= other and (blade or (c ~= f.kb_r and c ~= f.kb_l)) and not (thrown and c == f.kb_r) then
			c:InvalidateBoneCache()
			if KH2Sora.TownLight then KH2Sora.TownLight(ply) end -- Twilight Town: his ground's colour (cl_townsky.lua)
			if f.skin and c == f.body then c:SetupBones() else c:DrawModel(flags) end -- Roxas' parts hang on it
		end
	end
	if KH2Sora.FX and KH2Sora.FX.stamp then KH2Sora.FX.stamp(ply) end
end

local formErr = {}
local partsAlone
hook.Add("PrePlayerDraw", "kh2sora_parts", function(ply, flags)
	local k = kids[ply]
	if drawing or not k then return end
	if KH2Sora.BossAlone and KH2Sora.BossAlone(ply) then return true end -- (cl_boss.lua: a scene that shows one Sora)
	if KH2Sora.ArenaSkip and KH2Sora.ArenaSkip(ply, ply.DrawModel, ply) then return true end -- a fighter on the glass platform: a little later (cl_arena.lua)
	-- drive task 9: the form drawn instead of the player (only with kh2sora_feature_drive 1: k.form exists only then)
	local f = k.form
	if f and IsValid(f.body) and driveOn() then
		local p = KH2Sora.Anim(ply)
		if p and p.form == f.id then
			drawing = true
			local ok, err = pcall(drawForm, ply, k, f, p, flags)
			drawing = false
			if KH2Sora.TownUnlight then KH2Sora.TownUnlight() end
			if ok then
				k.formDrawn = true
				return true
			end
			local msg = tostring(err)
			if not formErr[msg] then
				formErr[msg] = true
				ErrorNoHalt("kh2sora: PARTS form draw error: " .. msg .. "\n")
				if KH2Sora.TellOnce then KH2Sora.TellOnce("form_broken", DrawHook.CHAT.broken) end
			end
		end
	end
	k.formDrawn = false
	-- his silhouette (cl_arenashadow.lua shoot): one white material over all, so the hidden body would be in it too. The parts alone then
	if KH2Sora.ShadowPage and k.named and k.named.skin then
		if KH2Sora.ApplyDrawOrigin then KH2Sora.ApplyDrawOrigin(ply) end
		ply:SetupBones()
		partsAlone(ply, flags)
		return true
	end
	if not keys then return end
	local p = KH2Sora.Anim(ply)
	if not p then return end
	if not k.scaleKeys then -- release task 1: keys that arrived after this player's parts were made (a late remote client)
		k.scale, k.scaleKeys = scaleTargets(ply, k.list), true
	end
	applyScale(ply, k, k.scale, keys, p)
end)

-- the parts: the body's sequence (by name: the same variant, so the same KH2 fade) and cycle, then drawn

-- P5 (fx plan): the water passes (reflection, refraction) are drawn before the main view, with the parts' bones still last
-- frame's: only those two targets get the bone refresh (not mirrors / cameras / other addons' RT views)
-- fx final review I2: only with kh2sora_feature_fx 1 (feature 0 = main: no render-target query, no extra SetupBones)
local cvFx = nil
local function fxOn()
	cvFx = cvFx or GetConVar("kh2sora_feature_fx")
	return cvFx ~= nil and cvFx:GetBool()
end
local function waterPass()
	local rt = render.GetRenderTarget()
	if not rt then return false end
	local n = string.lower(rt:GetName() or "")
	return n == "_rt_waterreflection" or n == "_rt_waterrefraction"
end

-- cost of that refresh (kh2sora_debug_fx_cost 1, client): ms per frame that drew a water pass, one line per 300 frames
local cvCost, refl = nil, { frame = -1, ms = 0, n = 0, sum = 0, max = 0, draws = 0 }
local function reflCost(ms)
	cvCost = cvCost or GetConVar("kh2sora_debug_fx_cost")
	if not (cvCost and cvCost:GetBool()) then return end
	local fn = FrameNumber()
	if refl.frame ~= fn then
		if refl.frame >= 0 then
			refl.n, refl.sum, refl.max = refl.n + 1, refl.sum + refl.ms, math.max(refl.max, refl.ms)
		end
		refl.frame, refl.ms = fn, 0
		if refl.n >= 300 then
			KH2Sora.Log("PARTS water refresh cost frames=%d mean=%.3f ms max=%.3f ms sora_draws=%d", refl.n, refl.sum / refl.n,
				refl.max, refl.draws)
			refl.n, refl.sum, refl.max, refl.draws = 0, 0, 0, 0
		end
	end
	refl.ms = refl.ms + ms
	refl.draws = refl.draws + 1
end

local function drawParts(ply, k, flags)
	local seq, cyc = ply:GetSequence(), ply:GetCycle()
	local name = ply:GetSequenceName(seq)
	k.lastName, k.lastCyc = name, cyc -- the death ragdoll's parts take this pose (ragAttach)
	if ply == LocalPlayer() and debugAnim() then
		-- what is drawn this frame vs the pick of this frame (and the Loco clock it came from)
		local p = KH2Sora.Anim(ply)
		if p and (p.seq ~= k.drawSeq or math.floor(p.t / 10) ~= k.drawTick) then
			k.drawSeq, k.drawTick = p.seq, math.floor(p.t / 10)
			-- kb= the Keyblade part's own sequence / cycle (set on the previous frame): phase 3 Task 10, the Keyblade
			-- bones (228+) are animated by its sequence, not by the bonemerge, so it must play the body's swing and frame
			local kb = k.kb and IsValid(k.kb.ent) and k.kb.ent or k.list[k.bladeIdx or #k.list]
			local kbs = IsValid(kb) and string.format("%s %.3f", kb:GetSequenceName(kb:GetSequence()), kb:GetCycle()) or "-"
			KH2Sora.Log("DRAW seq=%s cycle=%.3f want=%s %.3f frame=%.2f modegfr=%d clockfrac=%.2f kb=%s", name, cyc, p.seq,
				p.cycle, p.frame, ply.GetModeGFR and ply:GetModeGFR() or -1, ply.GetClockFrac and ply:GetClockFrac() or -1,
				kbs)
		end
	end
	-- phase 3 task 12 (spec 7, project decision fix 1): combat 0 = always drawn (phase 2; the SWEP is only given with combat 1);
	-- combat 1 = drawn only while the Keyblade is the active weapon (logged on each change: "kh2sora: PARTS keyblade
	-- drawn=0|1 ply=<entindex>")
	cvCombat = cvCombat or GetConVar("kh2sora_feature_combat")
	-- weapons task 6 fix 1 (project decision): hidden whenever another weapon is drawn in his hand
	-- (kh2sora_feature_weapons 1 and a held kind, core/wepdraw.lua), whatever combat is: never two weapons in one hand
	local held = KH2Sora.WeaponsOn ~= nil and KH2Sora.WeaponsOn() and WepDraw.held(KH2Sora.WeaponKind(ply))
	local blade = WepDraw.blade_drawn(cvCombat ~= nil and cvCombat:GetBool(), KH2Sora.HasKeyblade == nil or
		KH2Sora.HasKeyblade(ply), held) and not away(ply)
	if k.blade ~= blade then
		k.blade = blade
		if debugAnim() then KH2Sora.Log("PARTS keyblade drawn=%d ply=%d", blade and 1 or 0, ply:EntIndex()) end
	end
	local again, n = k.again, 0
	k.again = nil
	for _, c in ipairs(k.list) do
		if IsValid(c) then n = n + hold(c, ply, again) end
	end
	if k.kb and IsValid(k.kb.ent) then n = n + hold(k.kb.ent, ply, again) end
	if n > 0 then KH2Sora.Log("PARTS rehold ply=%d n=%d", ply:EntIndex(), n) end
	local thrown = KH2Sora.KbThrown ~= nil and KH2Sora.KbThrown(ply) -- limit task 10: Strike Raid's Keyblade is in the air
	local rtPass = fxOn() and waterPass()
	local t0 = rtPass and SysTime() or 0
	if rtPass then ply:SetupBones() end
	local setup = rtPass and (SysTime() - t0) or 0
	local other = k.hair and hairPick(k.hair, name)
	for i, c in ipairs(k.list) do
		if i == k.bladeIdx and k.kb and IsValid(k.kb.ent) then c = k.kb.ent end -- keyblades task 8
		if IsValid(c) and c ~= other and (blade and not thrown or i ~= k.bladeIdx) then
			local name, cyc = hairPlay(k.hair, c, name, cyc)
			if c.kh2sora_seqName ~= name then
				local id = c:LookupSequence(name)
				if id and id >= 0 then
					c:ResetSequence(id)
				else
					-- the part keeps its last sequence (an older model build without this motion): say so once
					c.kh2sora_missing = c.kh2sora_missing or {}
					if not c.kh2sora_missing[name] then
						c.kh2sora_missing[name] = true
						KH2Sora.Log("PARTS no sequence %s on %s", name, string.GetFileFromFilename(c:GetModel() or "?"))
					end
				end
				c.kh2sora_seqName = name
			end
			c:SetPlaybackRate(0)
			c:SetCycle(cyc)
			-- the Keyblade's own bones may be set up already in this picture (the arena's shadows ask where it is): with the last cycle, from where he stood
			-- then. Again, as drawForm does (wish: gone from his hand in Overtaker). Hair and clothes have bones of
			-- their own too (Roxas'), but nobody asks for those before
			if i == k.bladeIdx then c:InvalidateBoneCache() end
			-- P5 (fx plan): in a water pass (the reflection is drawn before the main view) the part's bone
			-- cache is still last frame's: set the bones up from the cycle just set, after the body's own
			if rtPass then
				local t1 = SysTime()
				c:SetupBones()
				setup = setup + (SysTime() - t1)
			end
			if KH2Sora.TownLight then KH2Sora.TownLight(ply) end -- his ground's colour, until TownUnlight: a part's draw runs the players' hooks first (cl_townsky.lua)
			-- keyblades task 2 (kh2sora_dbg_kb_spike only): the shared-animation blade drawn in place of the Keyblade part
			if i == k.bladeIdx and KH2Sora.KbSpike and ply == LocalPlayer() then
				KH2Sora.KbSpike(ply, c, name, cyc, flags)
			else
				c:DrawModel(flags)
			end
		end
	end
	if rtPass then reflCost(setup * 1000) end
end

partsAlone = function(ply, flags)
	local k = kids[ply]
	if drawing or not k then return end
	drawing, KH2Sora.PartsOf = true, ply
	local ok, err = pcall(drawParts, ply, k, flags)
	drawing, KH2Sora.PartsOf = false, nil
	if KH2Sora.TownUnlight then KH2Sora.TownUnlight() end
	if not ok then ErrorNoHalt("kh2sora: PARTS draw error: " .. tostring(err) .. "\n") end
end
hook.Add("PostPlayerDraw", "kh2sora_parts", partsAlone)

-- Test view (screenshots of the local Sora; tests/live/anim.live): kh2sora_debug_anim_view 1 = a camera
-- kh2sora_debug_anim_dist units in front of the player (yaw kh2sora_debug_anim_yaw from his facing), looking at him.
-- Weapons task 6: kh2sora_debug_anim_focus rhand|lhand centres it on his right / left hand bone (b172 / b080) for
-- close-ups (tests/live/weapons_hold.live); "" = his body as before.
local cvView = CreateClientConVar("kh2sora_debug_anim_view", "0", false, false, "1 = test camera on the local Sora", 0, 1)
local cvDist = CreateClientConVar("kh2sora_debug_anim_dist", "110", false, false, "test camera distance (units)")
local cvUp = CreateClientConVar("kh2sora_debug_anim_up", "8", false, false, "test camera: units over what it looks at")
local cvYaw = CreateClientConVar("kh2sora_debug_anim_yaw", "0", false, false, "test camera yaw from his facing (deg)")
local cvFocus = CreateClientConVar("kh2sora_debug_anim_focus", "", false, false,
	"test camera centre: rhand = right hand (b172), lhand = left hand (b080), head (neck b136), anything else (\"\", body) = his body")
-- Weapons T11 arm follow-up 2: kh2sora_debug_anim_ref eye = the yaw is from his aim (eye yaw), not his drawn facing
local cvRef = CreateClientConVar("kh2sora_debug_anim_ref", "", false, false, "test camera yaw from: eye = his aim, else facing")
local FOCUS_BONE = { head = "b136", rhand = "b172", lhand = "b080" }
-- Weapons task 9 (G11): the test view also wins over the shoulder camera (cl_camera.lua asks KH2Sora.DebugViewOn and
-- steps aside; KH2Sora.CameraActive is false while the shoulder camera has any weight).
function KH2Sora.DebugViewOn(ply)
	return cvView:GetBool() and (kids[ply] ~= nil or debugAnim()) and true or false
end
hook.Add("CalcView", "kh2sora_anim_view", function(ply, origin, angles, fov)
	if not cvView:GetBool() then return end
	if not kids[ply] and not debugAnim() then return end -- a non-Sora player only for the ragdoll_ref test
	if KH2Sora.CameraActive and KH2Sora.CameraActive() then return end -- the KH2 camera has the view
	local center = ply:GetPos() + Vector(0, 0, 36)
	local fb = FOCUS_BONE[cvFocus:GetString()]
	local fid = fb and ply:Alive() and ply:LookupBone(fb)
	local fm = fid and ply:GetBoneMatrix(fid) or nil -- task 11: fid false (dead / no bone) gave fm = false, then focus = true
	local focus = fm ~= nil
	if focus then center = fm:GetTranslation() end -- eye 3 u above a hand, 8 u above the body centre (GUESS, test camera)
	local r = rags[ply] -- dead: look at the ragdoll's root (ragdoll task 4 side shots)
	if not ply:Alive() and r and IsValid(r.rag) then center = r.rag:GetPos() + Vector(0, 0, 12) end
	local rr = refRags[ply]
	if not kids[ply] and not ply:Alive() and IsValid(rr) then center = rr:GetPos() + Vector(0, 0, 12) end
	local ry = cvRef:GetString() == "eye" and ply:EyeAngles().y or ply:GetRenderAngles().y
	local dir = Angle(0, ry + cvYaw:GetFloat(), 0):Forward()
	local eye = center + dir * cvDist:GetFloat() + Vector(0, 0, focus and 3 or cvUp:GetFloat())
	return { origin = eye, angles = (center - eye):Angle(), fov = fov, drawviewer = true }
end)
