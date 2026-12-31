-- Xigbar, his client half: only what no other boss has (four members plan). Run at the end of cl_boss.lua on every client.
-- Lane V's file (G3, the view through his scope). What it reads and where that comes from: head of core/boss_xigbar.lua. The rules: core/xigbar_view.lua
-- On the screen of the one he aims at alone (project decision): KH2's camera of the scope and KH2's picture of it, under the whole HUD (FOOTAGE: the command menu lies over it); the others see him
-- aim. The one white for everybody (his room changes) is a picture of the same kind and comes to all fighters.
-- Who plays in first person keeps his own view, as in the script's other cameras (D-BOSS-39), and so has no picture; so does who switches it off (kh2sora_boss_scope 0, told to nobody:
-- Break is offered to him all the same). The stick goes by the picture that is shown (cl_camera.lua asks KH2Sora.BossHoldAngles).
--   KH2Sora.XigbarView(shot, last) -> view | nil    cl_boss.lua heldView. shot = the server time of the script's newest camera for this player: a later one than the scope's goes before it.
--       last = that camera's last picture, if it was on until now: { eye, look, roll, fov }
--   KH2Sora.XigbarOnView(boss) -> bool     this screen looks through his scope now: what hangs on the camera there is drawn (cl_bossfx.lua)
-- Log: "BOSS scope view on | off", once "BOSS scope: no picture (..)" with a build made before it
local View = include("kh2sora/core/xigbar_view.lua")
local HudSeq, HudLayout, Units = include("kh2sora/core/hudseq.lua"), include("kh2sora/core/hudlayout.lua"), include("kh2sora/core/units.lua")
assert(View and HudSeq and HudLayout and Units, "kh2sora: a core file of cl_boss_xigbar.lua did not load")
local cv = CreateClientConVar("kh2sora_boss_scope", "1", true, false, "Data Xigbar aims at you: 1 = you look through his scope as in KH2, 0 = your own camera stays", 0, 1)

local U = Units.khcm_to_u(1)
local DEG = math.pi / 180
local FOV = 1.5 -- rad: the KH2 camera's (core/params.lua camFovH), when no camera of the script was before it
local WALL_GAP, FLOOR = 4, 8 -- u: before a wall ; the line to the eye begins so far over what he aims at (it may lie on the floor) (ours)
local WHITE = View.WHITE

local V = View.new()
local seen, shown = nil, false -- when a view was last given out ; it is on (log)
local art, read = nil, false -- gen/scope/xigbar.lua | nil ; it was asked for

local function cm(v) return { x = v.x / U, y = v.y / U, z = v.z / U } end
local function vec(v) return Vector(v.x * U, v.y * U, v.z * U) end
local function wall(from, to)
	local a = vec(from)
	a.z = a.z + FLOOR
	local tr = KH2Sora.MapLine({ start = a, endpos = vec(to) })
	return tr.Hit and not tr.StartSolid and cm(tr.HitPos + tr.HitNormal * WALL_GAP) or nil
end

-- his fighter here -> me, him | nil: everything of the scope is gone
local function fight()
	local me = LocalPlayer()
	local b = IsValid(me) and KH2Sora.BossHolder(me) or nil
	if not (b and b.GetBossName and b:GetBossName() == "xigbar") then
		if V.text then View.tell(V, "", CurTime(), false); V = View.new() end
		return nil
	end
	View.tell(V, me:GetNW2String("kh2sora_xigview", ""), CurTime(), true)
	if not me:Alive() then View.clear(V) return nil end
	return me, b
end
local function wants(me)
	return cv:GetBool() and (KH2Sora.CameraOn ~= nil and KH2Sora.CameraOn(me) or KH2Sora.BossHold ~= nil and KH2Sora.BossHold(me) ~= nil)
end

local function note(on)
	if on == shown then return end
	shown = on
	KH2Sora.Log("BOSS scope view %s", on and "on" or "off")
end
local o, from = { wall = wall }, nil
function o.start() -- the picture before it
	if from then return { eye = cm(from.eye), look = cm(from.look), fov = from.fov * DEG, roll = from.roll * DEG } end
	local eye, ang = EyePos(), EyeAngles()
	local far = o.at and eye:Distance(vec(o.at)) or 1
	return { eye = cm(eye), look = cm(eye + ang:Forward() * far), fov = FOV, roll = ang.r * DEG }
end
function KH2Sora.XigbarView(shot, last)
	local me, b = fight()
	local t = me and KH2Sora.BossDrawnTime() or 0
	local on = me ~= nil and View.on(V, t) and wants(me) and not (shot > V.v.t0 and shot <= t)
	if not on then note(false) seen = nil return nil end
	local at = me:GetNW2Vector("kh2sora_xigaim", nil)
	o.him, o.at, o.zoom, from = cm(KH2Sora.BossPlace(b)), at and cm(at) or false, me:GetNW2Float("kh2sora_xigzoom", 0.5), last
	local c = View.cam(V, t, o)
	note(true)
	seen = b
	local eye = vec(c.eye)
	local ang = (vec(c.look) - eye):Angle()
	ang.r = c.roll / DEG
	return { origin = eye, angles = ang, fov = c.fov / DEG, drawviewer = true }
end
function KH2Sora.XigbarOnView(ent) return seen ~= nil and seen == ent end
function KH2Sora.XigbarNoBar(ent) -- his HP bar goes with the first cut and comes back with the player's own camera (FOOTAGE ps_3900, 46 to 66 s)
	return KH2Sora.XigbarOnView(ent) or ent:GetBossName() == "xigbar" and KH2Sora.BossHoldView ~= nil and KH2Sora.BossHoldView()
end

local function picture()
	if not read then
		read = true
		local t = KH2Sora.GenLoad:read("kh2sora/gen/scope/xigbar.lua", { mine = true, once = true })
		local ok, why = false, "not in this build"
		if type(t) == "table" then
			ok, why = pcall(function() for n = 0, WHITE do HudSeq.frame(t, "scope", HudSeq.new(assert(t.ags[n + 1], "group"))) end assert(t.cover > 0) end)
			-- KH2's own curves and ends (EXE): Break's rays and rings shoot out at once and fade slower and slower (D-BOSS-666)
			if ok then for _, ag in pairs(t.ags) do HudSeq.exact(t, "scope", ag) HudSeq.ends(t, "scope", ag) end end
			if ok then ok, why = KH2Sora.HudExtra("scope", t) end
		end
		if not ok then KH2Sora.Log("BOSS scope: no picture (%s)", tostring(why)) end
		art = ok and t or nil
	end
	return art
end

local st = HudSeq.new(0)
hook.Add("PreDrawHUD", "kh2sora_xigbar_scope", function() -- before every HUD, whatever hook that is drawn in
	local me = fight()
	if not (me and picture()) then return end -- (read as soon as he is there: not in the picture in which it is needed)
	local seq, f, x, y = View.pic(V, CurTime(), KH2Sora.BossDrawnTime())
	local ag = seq and art.ags[seq + 1]
	if not ag or seq ~= WHITE and not wants(me) then return end
	st.ag, st.t, st.done = ag, f, false
	f = HudSeq.frame(art, "scope", st)
	if st.done then return end -- it plays once
	local L, D = HudLayout.frame(ScrW(), ScrH()), KH2Sora.HudDraw
	local k = seq == WHITE and View.cover(art.cover, L.w / L.ux, L.h / L.unit) or 1
	local lit = art.light and (art.light.ag == nil or art.light.ag == ag) and art.light or nil -- (the disc: only the white is added light throughout, D-BOSS-568)
	local function paint()
		cam.Start2D() -- (this hook promises no 2D space)
		D.ux = L.ux * k
		local ok, err = pcall(lit and D.light or D.part, "scope", ag, f, L.w / 2 + x * L.ux, L.h / 2 + y * L.unit, L.unit * k, lit)
		D.ux = nil
		cam.End2D()
		if not ok then error(err, 0) end
	end
	local ok, err = pcall(paint)
	if ok and KH2Sora.SmearAgain then ok, err = pcall(KH2Sora.SmearAgain, paint) end -- (what shows the frame before shows this too: cl_smear.lua)
	if not ok then
		D.abort()
		art = nil
		KH2Sora.Log("BOSS scope: no picture (%s)", tostring(err))
	end
end)
