-- Sora beaten by a boss, on his own screen only (D-BOSS-81 / 82; core/soradown.lua, sv_soradown.lua): KH2's game over event: its camera (gen
-- boss_<name>.lua gameover, DATA 00battle.bin; core/evcam.lua) on the game's slow time, the smear, the white (cl_white.lua "sorawhite") and system
-- sound 19 (se000; EXE). His body on every screen: sh_anim.lua. The other screens show their own fight.
-- A build without the camera, no room for it, KH2's camera off: the camera he had. GMod's death (time or his press) ends all of it at once; a
-- white that was there goes back to the picture in SoraDown.BACK.
--   KH2Sora.DownView() -> a CalcView table | nil     cl_boss.lua heldView: the KH2 camera steps aside for it
local SoraDown = include("kh2sora/core/soradown.lua")
local WhiteFade = include("kh2sora/core/whitefade.lua")
local EvCam = include("kh2sora/core/evcam.lua")
local Units = include("kh2sora/core/units.lua")
local Actor = include("kh2sora/core/actor.lua")
assert(SoraDown and WhiteFade and EvCam and Units and Actor, "kh2sora: a core file of cl_soradown.lua did not load")

local CHEST = Units.khcm_to_u(85) -- as cl_boss.lua's cameras
local GAP = 4 -- u off a wall (ours)
local BLUR_ADD, BLUR_DRAW, BLUR_DELAY = 0.25, 0.9, 0 -- GUESS, as cl_boss.lua's (KH2's own: alpha 56 of 128, DATA)
local s -- { t0, at, yaw, cam } this time | nil
local was, left = 0, 0 -- the white drawn last, and when

-- -> the state, GFR since the blow
local function state()
	local me = LocalPlayer()
	local t0 = IsValid(me) and KH2Sora.DownT0(me) or 0
	if t0 <= 0 then s = nil; return nil end
	if not s or s.t0 ~= t0 then
		s = { t0 = t0, at = me:GetPos(), yaw = KH2Sora.DrawYaw(me), cam = KH2Sora.BossGameover(me:GetNW2String("kh2sora_downb", "")) }
		if KH2Sora.Sound and KH2Sora.Sound.play_ui then KH2Sora.Sound.play_ui("game_over") end
		KH2Sora.Log("DOWN screen camera=%d", s.cam and 1 or 0)
	end
	return s, math.max(0, (UnPredictedCurTime() - t0) * 60)
end

KH2Sora.WhiteAdd("sorawhite", function()
	local st, g = state()
	local now = UnPredictedCurTime()
	if st then
		was, left = WhiteFade.at(SoraDown.WHITE, g), now
		return was
	end
	if was <= 0 then return nil end
	local a = WhiteFade.cut(was, (now - left) * 60, SoraDown.BACK)
	if not a then was = 0 end
	return a
end)

hook.Add("RenderScreenspaceEffects", "kh2sora_soradown", function()
	if KH2Sora.ArenaBack then KH2Sora.ArenaBack() end -- (first: cl_arenaclean.lua)
	if state() and DrawMotionBlur then DrawMotionBlur(BLUR_ADD, BLUR_DRAW, BLUR_DELAY) end
end)

-- D-BOSS-84: what hangs on him or is his (cl_fx.lua) is slowed with him, on every screen; the others' effects are not
local fxAt
hook.Add("Think", "kh2sora_soradown", function()
	local now = CurTime()
	local before = fxAt or now
	fxAt = now
	if now <= before or not KH2Sora.FxHold then return end
	for _, p in ipairs(player.GetAll()) do
		local t0 = KH2Sora.DownT0(p)
		if t0 > 0 and now > t0 then
			local from = math.max(before, t0)
			local lag = now - from - (SoraDown.game((now - t0) * 60) - SoraDown.game((from - t0) * 60)) / 60
			if lag > 1e-6 then KH2Sora.FxHold(function(i) return i.owner == p or i.follow == p end, lag) end
		end
	end
end)

function KH2Sora.DownView()
	local st, g = state()
	if not (st and st.cam) or not (KH2Sora.CameraOn and KH2Sora.CameraOn(LocalPlayer())) then return nil end
	local v = EvCam.view(st.cam, SoraDown.game(g), st.at, st.yaw)
	if not v then return nil end
	local eye, look = Vector(v.eye.x, v.eye.y, v.eye.z), Vector(v.look.x, v.look.y, v.look.z)
	local ang = (look - eye):Angle()
	ang.r = v.roll
	local tr = util.TraceLine({ start = Vector(st.at.x, st.at.y, st.at.z + CHEST), endpos = eye, mask = MASK_SOLID, filter = function(e) return not Actor.is(e) end })
	if tr.StartSolid then return nil end
	if tr.Hit then eye = tr.HitPos + tr.HitNormal * GAP end
	if KH2Sora.BossRoomEye then eye = KH2Sora.BossRoomEye(LocalPlayer():GetNW2String("kh2sora_downb", ""), look, eye) end -- (D-BOSS-111)
	return { origin = eye, angles = ang, fov = v.fov, drawviewer = true }
end
