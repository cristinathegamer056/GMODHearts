-- KH2's enemy HP bar, server half (HUD plan H3 task 20; pure part core/ehud.lua, drawn by cl_ehud.lua). A client cannot
-- read an NPC's health reliably, so the server tells each Sora the health of the target HE locked, and nobody else.
-- Only with kh2sora_feature_hud 1.
-- Net "kh2sora_ehud", server -> that one player: UInt(13) the target's entity index (0 = none), Int(32) health, Int(32)
--   max health. Sent when the target changes (at once) or its health does (at most ehudRate times a second; the newest
--   value always follows). Nothing while nothing is locked. max = Ehud.seen: one per entity, so every Sora sees the same bar.
-- Log (kh2sora_debug_hud 1): "EHUD send ply=%d target=%s hp=%d max=%d" (target=none when it goes)
if not SERVER then return end
KH2Sora = KH2Sora or {}

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local Ehud = include("kh2sora/core/ehud.lua")
assert(Ehud, "kh2sora: core/ehud.lua did not load")

util.AddNetworkString("kh2sora_ehud")

local cvHud = GetConVar("kh2sora_feature_hud")
local cvPvp = GetConVar("kh2sora_pvp")
local cvDebug = GetConVar("kh2sora_debug_hud")

hook.Add("PlayerSpawn", "kh2sora_ehud", function(ply) ply.kh2sora_ehud_seen = nil end) -- his old health was another life's

hook.Add("Think", "kh2sora_ehud", function()
	if not (cvHud and cvHud:GetBool()) then return end
	local now = CurTime()
	for _, ply in ipairs(player.GetAll()) do
		local last = ply.kh2sora_ehud
		if not last then
			last = { id = 0, hp = 0, max = 0, t = 0 }
			ply.kh2sora_ehud = last
		end
		local ent = KH2Sora.IsSora(ply) and ply.GetLockTarget and ply:GetLockTarget() or NULL
		local id, hp, max = 0, 0, 0
		if IsValid(ent) then
			local kind = Ehud.kind(ent)
			if Ehud.shows(kind, cvPvp and cvPvp:GetBool() and not (KH2Sora.BossFriends and KH2Sora.BossFriends(ply, ent)), kind == "player" and KH2Sora.DuelCanHit(ply, ent)) then
				local rec = ent.kh2sora_ehud_seen
				if not rec then
					rec = {}
					ent.kh2sora_ehud_seen = rec
				end
				hp, max = math.floor(ent:Health()), Ehud.seen(rec, math.floor(ent:Health()), math.floor(ent:GetMaxHealth()))
				if max > 0 then id = ent:EntIndex() else hp = 0 end -- a NextBot that reports 0 / 0: no bar, not a dead one
			end
		end
		-- an entity index is used again after its owner is gone: another entity is another target
		local switch = id ~= 0 and id == last.id and ent ~= last.ent
		if switch or Ehud.should_send(last, now, id, hp, max) then
			last.id, last.hp, last.max, last.t, last.ent = id, hp, max, now, ent
			net.Start("kh2sora_ehud")
			net.WriteUInt(id, 13)
			net.WriteInt(hp, 32)
			net.WriteInt(max, 32)
			NetEnd.to(ply)
			if cvDebug and cvDebug:GetBool() then
				KH2Sora.Log("EHUD send ply=%d target=%s hp=%d max=%d", ply:EntIndex(), id == 0 and "none" or tostring(ent), hp, max)
			end
		end
	end
end)
