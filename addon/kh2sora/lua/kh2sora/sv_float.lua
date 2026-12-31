-- Sora floats where he died instead of lying there as a ragdoll, server (D-BOSS-89; core/floating.lua, entities/kh2sora_float.lua). GMod's death is
-- not touched: it comes when it comes, once, with its kill notice, its respawn time and its ragdoll (each client hides that one while it shows him
-- floating, cl_float.lua). So every kind of death works, and other addons see what they always saw.
--   Only where GMod's own ragdoll is his body: no loud death (DoPlayerDeath: an admin's silent kill has none) or a gamemode with corpses of its own
--   (they are searched, carried ..) = nothing here.
--   Whose choice: the dead player's own kh2sora_float (user info), seen the same by all; the server's kh2sora_feature_float 0 = nobody floats.
--   No such motion on the server's model (a build made before it) = the ragdoll, one line.
--   Gone: his next life, he left, he is no Sora any more, his ragdoll was taken away (corpse addons). After a map cleanup he is there again (sandbox modes).
-- Logs: "FLOAT ply=%d at=%.0f,%.0f,%.0f cut=0|1", "FLOAT no motion on %s: ragdoll (run Setup again)"
KH2Sora = KH2Sora or {}
local Floating = include("kh2sora/core/floating.lua")
local Actor = include("kh2sora/core/actor.lua")
assert(Floating and Actor, "kh2sora: core/floating.lua or core/actor.lua did not load")

local cvOn = GetConVar("kh2sora_feature_float")
local bodies = setmetatable({}, { __mode = "k" }) -- player -> his entity
local keep = setmetatable({}, { __mode = "k" }) -- player -> how he floats, while he does: a map cleanup takes the entity, he gets it again
local died = setmetatable({}, { __mode = "k" }) -- player -> { pos, yaw, cut }: between DoPlayerDeath and PostPlayerDeath

local function drop(ply)
	local e = bodies[ply]
	bodies[ply], died[ply], keep[ply] = nil, nil, nil
	if IsValid(e) then e:Remove() end
end
-- his ragdoll is there: an addon with corpses of its own takes it away (at the death or a little later) and lays one of them there, he does not float then
local function whole(rag) return IsValid(rag) and not (rag.IsMarkedForDeletion and rag:IsMarkedForDeletion()) end
function KH2Sora.FloatStays(ent)
	local p = ent:GetPly()
	if not IsValid(p) or bodies[p] ~= ent then return false end
	if not p:Alive() and KH2Sora.IsSora(p) and (ent.kh2sora_again or whole(ent.kh2sora_rag)) then
		-- D-BOSS-688: over the arena's floor he floats, over the map's bare ground he hung about hip-high: down, once that boss is gone and the arena with him
		local k = keep[p]
		if k and k.rest > 0 and not k.restAt and not (KH2Sora.BossFallen and KH2Sora.BossFallen(p)) then
			k.restAt = CurTime()
			ent:SetRest(k.restAt)
		end
		return true
	end
	keep[p] = nil
	return false
end

-- the last moment his own place and facing are there: his reset (sh_player_class.lua) comes with PostPlayerDeath
hook.Add("DoPlayerDeath", "kh2sora_float", function(ply)
	if not KH2Sora.IsSora(ply) then return end
	died[ply] = { pos = ply:GetPos(), yaw = ply.GetYaw and ply:GetYaw() or ply:EyeAngles().y, cut = ply.kh2sora_dying == true }
	died[ply].low = ply.kh2sora_dying and KH2Sora.BossLies and KH2Sora.BossLies(ply) or nil
end)

local said = false
local function hasMotion(ply)
	local id = ply:LookupSequence(Floating.SEQ)
	if id and id >= 0 then return true end
	if not said then
		said = true
		KH2Sora.Log("FLOAT no motion on %s: ragdoll (run Setup again)", tostring(ply:GetModel()))
	end
	return false
end

local function vec(p) return Vector(p.x, p.y, p.z) end
local function put(ply, k, rag) -- rag nil: again, after a map cleanup (his ragdoll went with it)
	local ent = ents.Create("kh2sora_float")
	if not IsValid(ent) then return end
	ent.kh2sora_setup, ent.kh2sora_rag, ent.kh2sora_again = true, rag, rag == nil
	ent:SetModel(ply:GetModel())
	ent:SetPos(k.at)
	ent:SetAngles(Angle(0, k.yaw, 0))
	ent:SetPly(ply)
	ent:SetFrom(k.from)
	ent:SetFromYaw(k.fromYaw)
	ent:SetT0(k.t0)
	ent:SetCut(k.cut or rag == nil)
	ent:SetFall(rag and k.fall or 0)
	ent:SetRestBy(k.rest)
	ent:SetRest(k.restAt or 0)
	ent:DrawShadow(false) -- (its own would be one of the undrawn entity, on a PC without a build of an error model; cl_float.lua draws his)
	bodies[ply] = ent
	ent:Spawn()
end
local UNEVEN = 64 -- u, ours: so far under the ring's own height the ground of its floor may lie
local function make(ply, d)
	local rag = ply:GetRagdollEntity()
	local solid = KH2Sora.NotTown(ply, function(e) return e ~= rag and not Actor.is(e) end)
	local at, yaw, floor = Floating.place({ pos = d.pos, yaw = d.yaw, reach = d.low and math.max(0, d.pos.z - d.low) + UNEVEN or nil, line = function(a, b)
		local tr = util.TraceLine({ start = vec(a), endpos = vec(b), mask = MASK_SOLID, filter = solid })
		return tr.StartSolid and 0 or tr.Fraction, tr.StartSolid == true
	end })
	keep[ply] = { at = vec(at), yaw = yaw, from = d.pos, fromYaw = d.yaw, t0 = CurTime(), cut = d.cut, fall = d.low and Floating.fall(d.pos.z, at.z) or 0,
		rest = d.low and floor and math.max(0, at.z - floor) or 0 } -- (the motion itself keeps his lowest point 6 cm over its origin)
	put(ply, keep[ply], rag)
	KH2Sora.Log("FLOAT ply=%d at=%.0f,%.0f,%.0f cut=%d", ply:EntIndex(), at.x, at.y, at.z, d.cut and 1 or 0)
end

-- the same tick as the ragdoll, so a client gets both together
hook.Add("PostPlayerDeath", "kh2sora_float", function(ply)
	local d = died[ply]
	drop(ply)
	if not d or not (cvOn and cvOn:GetBool()) or not KH2Sora.IsSora(ply) then return end
	if not Floating.wanted(ply:GetInfo("kh2sora_float")) then return end
	local rag = ply:GetRagdollEntity()
	if not whole(rag) or rag:GetClass() ~= "hl2mp_ragdoll" or not hasMotion(ply) then return end
	local ok, err = pcall(make, ply, d)
	if not ok then -- the ragdoll is there
		KH2Sora.Log("FLOAT ERROR %s", tostring(err))
		drop(ply)
	end
end)
hook.Add("PlayerSpawn", "kh2sora_float", drop)
hook.Add("PlayerDisconnected", "kh2sora_float", drop)
-- in sandbox and what is built on it only: in a gamemode of rounds the cleanup begins the next round, for one who died in the last and still watches
hook.Add("PostCleanupMap", "kh2sora_float", function()
	local gm = gmod.GetGamemode()
	if not (gm and gm.IsSandboxDerived) then
		for ply in pairs(keep) do keep[ply] = nil end
		return
	end
	for ply, k in pairs(keep) do
		local e = bodies[ply]
		if whole(e) then e.kh2sora_again = true -- (kept by the cleanup, only his ragdoll went)
		elseif IsValid(ply) and not ply:Alive() and KH2Sora.IsSora(ply) then
			local ok, err = pcall(put, ply, k, nil)
			if not ok then KH2Sora.Log("FLOAT ERROR %s", tostring(err)) end
		end
	end
end)
