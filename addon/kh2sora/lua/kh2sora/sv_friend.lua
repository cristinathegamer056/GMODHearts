-- Friendly NPCs, server half (s6). Npc:Disposition is server-only, so every Friend.REFRESH s each Sora player's
-- nearby NPCs get an NW2 bool (core/friend.lua key) = "friendly to THIS player"; sh_target.lua reads it on the client.
-- Only NPCs within the candidate sphere of a Sora are touched, and only a changed value is written (cheap).
-- The server itself asks Disposition directly (KH2Sora.IsFriendly), never the NW2 copy.
local Friend = include("kh2sora/core/friend.lua")
local Units = include("kh2sora/core/units.lua")
local Params = include("kh2sora/core/params.lua")
local BStance = include("kh2sora/core/bstance.lua")
assert(Friend and Units and Params and BStance, "kh2sora: friend.lua deps failed to load")
local cvStance = GetConVar("kh2sora_stance_range")

local PAD = 600 -- KH cm past max(lockRange, lockRelease) (a bit over sh_target's CAND_MARGIN)
local seen = {} -- ent -> { [plyIdx] = last value written }
local seenH = {} -- s7: the same for the hostile copy
local seenN = {} -- s8: the same for the neutral copy

timer.Create("kh2sora_friend", Friend.REFRESH, 0, function()
	-- s10: a longer stance and lock-on distance (kh2sora_stance_range) is predicted: his client must know who is hostile that far away
	local rad = Units.khcm_to_u(math.max(BStance.lock_cm(cvStance and cvStance:GetInt())) + PAD)
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and KH2Sora.IsSora and KH2Sora.IsSora(ply) then
			local idx, key = ply:EntIndex(), Friend.key(ply:EntIndex())
			for _, ent in ipairs(ents.FindInSphere(ply:GetPos(), rad)) do
				if IsValid(ent) and ent:IsNPC() then
					local fr = KH2Sora.IsFriendly(ply, ent)
					local s = seen[ent]
					if not s then s = {}; seen[ent] = s end
					if s[idx] ~= fr then
						s[idx] = fr
						ent:SetNW2Bool(key, fr)
						KH2Sora.Log("friend: %s %s to player %d", tostring(ent), fr and "friendly" or "not friendly", idx)
					end
				end
				if IsValid(ent) and ent:IsNPC() then -- s8: the neutral copy (never a lock target; still hit)
					local nu = KH2Sora.IsNeutral(ply, ent)
					local ns = seenN[ent]
					if not ns then ns = {}; seenN[ent] = ns end
					if ns[idx] ~= nu then
						local was = ns[idx]
						ns[idx] = nu
						ent:SetNW2Bool(Friend.nkey(idx), nu)
						if nu or was ~= nil then -- no line for the first "not neutral" (default)
							KH2Sora.Log("friend: %s %s to player %d", tostring(ent), nu and "neutral" or "not neutral", idx)
						end
					end
				end
				-- project decision: hostile (D_HT) copy for the client's battle mode (KH2Sora.IsHostile)
				if IsValid(ent) and (ent:IsNPC() or (ent.IsNextBot and ent:IsNextBot())) and KH2Sora.IsHostile then
					local ht = KH2Sora.IsHostile(ply, ent)
					local hs = seenH[ent]
					if not hs then hs = {}; seenH[ent] = hs end
					if ht ~= nil and hs[idx] ~= ht then
						hs[idx] = ht
						ent:SetNW2Bool(Friend.hkey(idx), ht)
						KH2Sora.Log("friend: %s %s to player %d", tostring(ent), ht and "hostile" or "not hostile", idx)
					end
				end
			end
		end
	end
	for e in pairs(seen) do if not IsValid(e) then seen[e] = nil end end
	for e in pairs(seenH) do if not IsValid(e) then seenH[e] = nil end end
	for e in pairs(seenN) do if not IsValid(e) then seenN[e] = nil end end
end)
