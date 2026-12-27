-- Our own swimming (core/swim.lua, D-EM-3) on whoever is drawn in deep water: client, for every Sora on this screen, from what sh_anim.lua drew him in, his speed and his turning.
-- The bones are changed as the engine has just worked them out ("BuildBonePositions"), so all that hangs on him goes with them: hair, clothes, face, shadow, reflection.
--   KH2Sora.SwimBody(ent, ply)       ent is a body that plays ply's motions (his Drive Form's: cl_parts.lua); his own is taken care of here
--   KH2Sora.Swimming(ply) -> bool    he swims or treads water: no Keyblade in his hand (cl_parts.lua)
-- kh2sora_debug_swim 0 (test): KH2's Glide and Fall as they are
local Swim = include("kh2sora/core/swim.lua")
assert(Swim, "kh2sora: core/swim.lua did not load")
local cvOn = CreateClientConVar("kh2sora_debug_swim", "1", false, false, "test: 0 = Sora lies in KH2's Glide in the water, without our own swimming", 0, 1)
local FAR = 3000 * 3000 -- u: farther than this nobody sees his arms
local state = setmetatable({}, { __mode = "k" }) -- player -> Swim.new(), while there is something to see
local owner = setmetatable({}, { __mode = "k" }) -- body -> player
local calls = setmetatable({}, { __mode = "k" }) -- body -> its callback's id
local rigs = {} -- model -> Swim.rig | false

local function rigOf(ent)
	local model = ent:GetModel() or ""
	local r = rigs[model]
	if r == nil then
		r = Swim.rig(ent:GetBoneCount(), function(i) return ent:GetBoneName(i) end, function(i) return ent:GetBoneParent(i) end) or false
		rigs[model] = r
		if not r then KH2Sora.Log("SWIM not his skeleton: %s", model) end
	end
	return r
end

local B, M = {}, {} -- (one body at a time)
local function build(ent)
	local ply = owner[ent]
	local st = ply and state[ply]
	if not st or st.w <= 0 or st.far then return end
	local rig = rigOf(ent)
	if not rig then return end
	for i = 0, rig.n - 1 do
		local m = rig.group[i] ~= 0 and ent:GetBoneMatrix(i) or false
		M[i] = m
		if m then
			local o = i * 12
			B[o + 1], B[o + 2], B[o + 3], B[o + 4], B[o + 5], B[o + 6], B[o + 7], B[o + 8], B[o + 9], B[o + 10], B[o + 11], B[o + 12] = m:Unpack()
		end
	end
	for _, i in ipairs(rig.need) do if not M[i] then return end end -- (the engine did not work out all of him this time)
	local p, a = ent:GetPos(), ent:GetRenderAngles() or ent:GetAngles()
	Swim.pose(rig, st, B, p.x, p.y, p.z, math.rad(a.y))
	for i = 0, rig.n - 1 do
		local m = M[i]
		if m then
			local o = i * 12
			m:SetUnpacked(B[o + 1], B[o + 2], B[o + 3], B[o + 4], B[o + 5], B[o + 6], B[o + 7], B[o + 8], B[o + 9], B[o + 10], B[o + 11], B[o + 12], 0, 0, 0, 1)
			ent:SetBoneMatrix(i, m)
		end
	end
end
function KH2Sora.SwimBody(ent, ply)
	if owner[ent] == nil then calls[ent] = ent:AddCallback("BuildBonePositions", build) end
	owner[ent] = ply
end

-- A full network update (a hitch, lag, a far jump) makes the player anew on this screen, without the callback, and he is still the same key here (seen live with cl_feet.lua)
hook.Add("EntityRemoved", "kh2sora_swim", function(ent)
	if calls[ent] then ent:RemoveCallback("BuildBonePositions", calls[ent]) end -- (should it outlive the update: never two)
	owner[ent], state[ent], calls[ent] = nil, nil, nil
end)

function KH2Sora.Swimming(ply) return state[ply] ~= nil and state[ply].deep == true end

hook.Add("Think", "kh2sora_swim", function()
	local dt, eye = FrameTime(), EyePos()
	for _, ply in ipairs(player.GetAll()) do
		local st = state[ply]
		-- (asked for those only whom the engine moves, or who still come out of it)
		if st or KH2Sora.EngineWay and KH2Sora.IsSora(ply) and KH2Sora.EngineWay(ply) == "water" then
			local pick = cvOn:GetBool() and not ply:IsDormant() and KH2Sora.IsSora(ply) and KH2Sora.Anim(ply) or nil
			local deep = pick ~= nil and pick.swim == true
			if deep and not st then
				st = Swim.new(ply:EntIndex())
				state[ply] = st
				KH2Sora.SwimBody(ply, ply)
			end
			if st then
				local v = ply:GetVelocity()
				local k, h = 1 - math.exp(-dt * 12), v:Length2D() -- (another player's speed comes in steps)
				st.vh = (st.vh or h) + (h - (st.vh or h)) * k
				st.vz = (st.vz or v.z) + (v.z - (st.vz or v.z)) * k
				st.deep, st.far = deep, ply:GetPos():DistToSqr(eye) > FAR
				if not Swim.step(st, dt, deep, st.vh, st.vz, math.rad(pick and pick.draw_yaw or KH2Sora.DrawYaw(ply))) then state[ply] = nil end
			end
		end
	end
end)
