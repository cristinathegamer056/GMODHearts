-- GMod's screen effects are off while the local player is Sora (decided, s10): the red damage flash and marks, the post-processing of
-- GMod's own menu, the engine's motion blur, colour fades (a map's, the game's). Each player's own kh2sora_gmod_effects 1 = they stay.
-- The shake and the view kick: KH2's camera makes its own view (cl_camera.lua), neither is in it.
-- Logs: "kh2sora: SCREENFX off hooks=N" / "SCREENFX on"; kh2sora_debug_screenfx 1: "SCREENFX view d=.. n=.." twice a second = the farthest the drawn
-- eye was from the camera's own (a shake would show)
if not CLIENT then return end
local ScreenFx = include("kh2sora/core/screenfx.lua")
assert(ScreenFx, "kh2sora: core/screenfx.lua did not load")

local cvKeep = CreateClientConVar("kh2sora_gmod_effects", "0", true, false, "1 = Garry's Mod's own screen effects stay on while you are Sora", 0, 1)
local cvDebug = CreateClientConVar("kh2sora_debug_screenfx", "0", false, false, "debug: log how far the drawn eye is from the camera's", 0, 1)
local st, sora, off = {}, false, false
local CLEAR = Color(0, 0, 0, 0)

hook.Add("Think", "kh2sora_screenfx", function()
	local me = LocalPlayer()
	if not IsValid(me) then return end
	sora = ScreenFx.sora(sora, me:Alive(), KH2Sora.IsSora(me))
	local want = sora and not cvKeep:GetBool()
	if not want and not off then return end
	local n = ScreenFx.step(st, want, hook.GetTable(), hook.Add, hook.Remove)
	-- GMod's old depth of field is made of effects in the world, not of a hook
	local dof = GetConVar("pp_dof")
	if want then
		if DOF_Ents and DOF_Ents[1] and DOF_Kill then DOF_Kill() end
		me:ScreenFade(SCREENFADE.IN + SCREENFADE.PURGE, CLEAR, 0.01, 0) -- throws every running fade away
	elseif dof and dof:GetBool() and DOF_Start then
		DOF_Start()
	end
	if want ~= off then KH2Sora.Log(want and "SCREENFX off hooks=%d" or "SCREENFX on", n) end
	off = want
end)

hook.Add("HUDShouldDraw", "kh2sora_screenfx", function(name)
	if off and ScreenFx.hud(name) then return false end
end)

hook.Add("GetMotionBlurValues", "kh2sora_screenfx", function()
	if off then return 0, 0, 0, 0 end
end)

local far, frames, due = 0, 0, 0
hook.Add("RenderScene", "kh2sora_screenfx", function(origin)
	if not cvDebug:GetBool() or not KH2Sora.LastEye then return end
	far, frames = math.max(far, origin:Distance(KH2Sora.LastEye)), frames + 1
	if RealTime() < due then return end
	KH2Sora.Log("SCREENFX view d=%.2f n=%d", far, frames)
	far, frames, due = 0, 0, RealTime() + 0.5
end)
