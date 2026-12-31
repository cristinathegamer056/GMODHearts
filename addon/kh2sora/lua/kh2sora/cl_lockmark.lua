-- Target marker (phase 3 task 11). Client. KH2's own marks (s9, user) from the player's own build: tt0field 'fiel' (Params.hudMarkAg,
-- core/lockmark.lua; KH2Sora.Hud.mark), at KH2's size (half the HUD's) whatever the distance. Without them (kh2sora_feature_hud 0, no build, one
-- made before s9) the plain diamonds below. Only with kh2sora_feature_lockon 1 (the auto mark too: combat alone draws nothing). While
-- the local player is Sora with the Keyblade out (weapons task 10: or any weapon that can lock, KH2Sora.LockWeapon:
-- kh2sora_feature_weapons 1), HUDPaint draws it at the
-- target's centre (the world OBB centre, the point core/target.lua and the lock camera use):
--   LockTarget valid (R1 / mouse 2 lock, kh2sora_feature_lockon 1)  -> blue-white diamond, double outline
--   else AutoTarget valid (the attack's auto target)                 -> yellow diamond
-- The diamonds' size, colours and shape are GUESS. Nothing is drawn when the centre is off screen or behind the view.
-- Log (kh2sora_debug_camera 1): "kh2sora: MARK kind=lock|auto|none ent=.. at=x,y" when the marked target changes
-- (at = screen position 0..1).
KH2Sora = KH2Sora or {}

local cvDebug = GetConVar("kh2sora_debug_camera")
local cvLockon = GetConVar("kh2sora_feature_lockon") -- the whole marker belongs to the lock-on feature (project decision)

local COL_LOCK = Color(200, 225, 255, 255) -- blue-white (GUESS)
local COL_AUTO = Color(255, 220, 40, 255)  -- yellow (GUESS)
local SIZE = 14 -- half size in px at 1080 lines (GUESS), scaled with the screen height

local LockMark = include("kh2sora/core/lockmark.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")
local HudSeq = include("kh2sora/core/hudseq.lua")
assert(LockMark and HudLayout and HudSeq, "kh2sora: a HUD core file did not load")
local marks = LockMark.new()

local lastKey = nil
-- a boss: his lock-on part on its bone as he is drawn (EXE), so it goes down with him when he kneels
local function centre(ent)
	return ent.kh2sora_boss and KH2Sora.BossMarkPos and KH2Sora.BossMarkPos(ent) or KH2Sora.BossCenter and KH2Sora.BossCenter(ent)
		or ent:LocalToWorld(ent:OBBCenter())
end

-- KH2's marks: the one that is on, and the one that goes (at its last place when its target is gone)
local function drawMarks(kind, ent)
	LockMark.step(marks, kind, kind ~= "none" and ent or nil, FrameTime())
	local d, L = KH2Sora.Hud.data, HudLayout.frame(ScrW(), ScrH())
	for _, m in ipairs(marks) do
		if m.ent ~= nil and IsValid(m.ent) then m.pos = centre(m.ent) end
		if m.mode and m.pos then
			local f, sc = HudSeq.frame(d, "mark", m.seq), m.pos:ToScreen()
			if LockMark.over(m) then
				m.mode = nil
			elseif sc.visible then
				KH2Sora.HudDraw.ux = L.ux * LockMark.SCALE
				KH2Sora.HudDraw.part("mark", m.seq.ag, f, sc.x, sc.y, L.unit * LockMark.SCALE)
				KH2Sora.HudDraw.ux = nil
			end
		end
	end
end

local function diamond(x, y, r, col)
	surface.SetDrawColor(col)
	surface.DrawLine(x, y - r, x + r, y)
	surface.DrawLine(x + r, y, x, y + r)
	surface.DrawLine(x, y + r, x - r, y)
	surface.DrawLine(x - r, y, x, y - r)
end

hook.Add("HUDPaint", "kh2sora_lockmark", function()
	if not (cvLockon and cvLockon:GetBool()) then
		lastKey = nil -- logged afresh when the feature comes back
		LockMark.reset(marks)
		return
	end
	local ply = LocalPlayer()
	if not IsValid(ply) or not (KH2Sora.IsSora and KH2Sora.IsSora(ply)) or not (KH2Sora.LockWeapon and KH2Sora.LockWeapon(ply))
		or KH2Sora.BossGrip and KH2Sora.BossGrip() -- (a boss hangs on him: cl_bosshud.lua)
		or KH2Sora.XigbarNoBar and KH2Sora.BossOf(ply) and KH2Sora.XigbarNoBar(KH2Sora.BossOf(ply)) then -- (his scope and the shots round it have no target: FOOTAGE ps_3900 45.5 to 49 s)
		LockMark.reset(marks)
		return
	end
	local kind, ent = "none", NULL
	local lock = ply.GetLockTarget and ply:GetLockTarget() or NULL
	local auto = ply.GetAutoTarget and ply:GetAutoTarget() or NULL
	if IsValid(lock) then
		kind, ent = "lock", lock
	elseif IsValid(auto) then
		kind, ent = "auto", auto
	end
	local art = KH2Sora.HudOn and KH2Sora.HudOn() and KH2Sora.Hud.mark
	if not art or KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then LockMark.reset(marks) else drawMarks(kind, ent) end
	local sc
	if IsValid(ent) then
		sc = centre(ent):ToScreen()
		if sc.visible and not art then
			local r = math.max(6, math.floor(SIZE * ScrH() / 1080))
			if kind == "lock" then
				diamond(sc.x, sc.y, r, COL_LOCK)
				diamond(sc.x, sc.y, r + 3, COL_LOCK)
			else
				diamond(sc.x, sc.y, r, COL_AUTO)
			end
		end
	end
	local key = kind .. tostring(ent)
	if key ~= lastKey then
		lastKey = key
		if cvDebug and cvDebug:GetBool() then
			if sc then
				KH2Sora.Log("MARK kind=%s ent=%s at=%.2f,%.2f visible=%d", kind, tostring(ent), sc.x / ScrW(), sc.y / ScrH(),
					sc.visible and 1 or 0)
			else
				KH2Sora.Log("MARK kind=none")
			end
		end
	end
end)
