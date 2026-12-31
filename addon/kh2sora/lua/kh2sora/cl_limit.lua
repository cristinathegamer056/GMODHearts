-- KH2 Limit Form on the client (limit task 10): the thrown Keyblade, Ragnarok's shots, the script's effects and the follow-up prompt.
-- Nothing is sent for them: every client sees a Sora's motion reach the GFR the server spawns at (core/limit.lua cue) and steps the same
-- core/limitshot.lua with the same seed and rules (sh_limit.lua), so the picture is a few cm off the server's hits at most. Nothing runs
-- for a Sora who is not in Limit Form (form 3 only exists with kh2sora_feature_limit 1).
--   KH2Sora.KbThrown(ply) -> bool        his Keyblade is in the air: cl_parts.lua hides the one in his hand, until the catch
--   KH2Sora.LimitShotsOut(ply) -> bool   his shots fly: no new Limit yet (cl_drive.lua greys the rows; the server's own count decides)
--   KH2Sora.LimitHitAtkp(ply, base) -> 1866 | 1867 | 1862 | nil   the projectile a hit of his belongs to now (cl_fx.lua on_hit; base =
--     his swing's motion or nil): K421 / K422 = the throw; shots in the air while he swings nothing else, or in K436 / K437
--   KH2Sora.LimitDrawnHit(ply, pos)      a hit was told at pos: the nearest drawn shot ends there, as the server's did
--   KH2Sora.LimitPrompt() -> cmd | nil   what a press would do now for the local Sora (core/limit.lua offer)
-- Prompt: an entry of the reaction slot (cl_reaction.lua; KH2's own slot art while the command menu draws), so Triangle / Y / E and the
--   name (Rave, Finish, Bash, The End, Raid, Judgment, Shoot, Impact, Giga Impact) show where KH2 shows its Reaction Commands.
-- Effects: KH2Sora.FX.code / code_end (fx hookup; nil without it): charge (K435), arcanum (Ars Arcanum), trail (thrown Keyblade), catch
--   (its catch, in the air), shot. Without them a shot is a glow (GUESS look), the rest is just not there ("FX no limit effects" once).
-- The blade turns end over end round its grip in the plane of its way and p.roll, its top going forward, from 45 degrees up (DATA
-- W_EX010_KH1F slot 940: bone 0 y 90, bone 2 x 180 and z -45 .. 675 degrees, the blade on its -x; EXE trap_strike_raid_calc_xyzrot (Epic
-- EXE): the same matrix as a body that faces its way, up = p.roll). GUESS: the glow's size and colour.
-- Logs: kh2sora_debug_fx 1 "LSHOTDRAW spawn ply=%d kind=%s n=%d", "LSHOTDRAW end ply=%d kind=%s why=%s", "LPROMPT %s on|off".
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local Limit = include("kh2sora/core/limit.lua")
local Attack = include("kh2sora/core/attack.lua")
local M = include("kh2sora/core/movemath.lua")
local Units = include("kh2sora/core/units.lua")
local Params = include("kh2sora/core/params.lua")
local Glyph = include("kh2sora/core/glyph.lua")
local Keyblades = include("kh2sora/core/keyblades.lua")
local Dim = include("kh2sora/core/limitdim.lua")
local BossCmd = include("kh2sora/core/bosscmd.lua")
assert(Limit and Attack and M and Units and Params and Glyph and Keyblades, "kh2sora: cl_limit.lua deps did not load")

local BLADE = "models/kh2sora/keyblade_kingdomkey.mdl" -- every build has it (Limit's own Keyblade is the Kingdom Key: DATA W_EX010_KH1F)
local GRIP = "kb02" -- W_EX010 bone 2 (cl_fx.lua): the grip, the blade along its -y
local GLOW = Color(255, 225, 120) -- GUESS
local CATCH_UP = 30 -- GFR stepped in one frame at most
local cvDebug = GetConVar("kh2sora_debug_fx")
local cvFx = GetConVar("kh2sora_feature_fx")

local function dbg(...) if cvDebug and cvDebug:GetBool() then KH2Sora.Log(...) end end
local function gm(p) return Vector(M.to_gmod(p)) end

local per = setmetatable({}, { __mode = "k" }) -- Sora -> { cue, list = projectiles, arc, charge }
local ids, said = 0, false

-- ---------------------------------------------------------------- effects
local function code(ply, what, at, tag)
	local FX = KH2Sora.FX
	local n = FX and FX.code and FX.code(ply, what, at, tag) or 0
	if n == 0 and not said and cvFx and cvFx:GetBool() then
		said = true
		KH2Sora.Log("FX no limit effects (%s)", FX and FX.code and "run Setup" or "no effect hookup")
	end
	return n
end
local function codeEnd(ply, tag)
	local FX = KH2Sora.FX
	if FX and FX.code_end then FX.code_end(ply, tag) end
end

-- ---------------------------------------------------------------- the projectiles
local function motionRow(motion)
	local g = KH2Sora.FormGen and KH2Sora.FormGen[Limit.FORM]
	return g and g.motion and motion and g.motion[motion] or nil
end

local function drawnAt(p) -- between its last two GFRs
	local k, a, b = p.k or 1, p.was or p.pos, p.pos
	return gm({ x = a.x + (b.x - a.x) * k, y = a.y + (b.y - a.y) * k, z = a.z + (b.z - a.z) * k })
end

local function spawn(ply, st, what, late, now, seq)
	local yaw = M.cam_yaw(KH2Sora.DrawYaw and KH2Sora.DrawYaw(ply) or ply:GetAngles().y)
	local ring = what == "ring" and ply:GetKS_d75() or nil
	local list = KH2Sora.LimitSpawn(ply, { throw = not ring and what or nil, ring = ring }, KH2Sora.FX and KH2Sora.FX.place and KH2Sora.FX.place(ply) or ply:GetPos(), yaw, seq)
	for _, p in ipairs(list) do
		ids = ids + 1
		p.id, p.t0, p.n = "limit" .. ids, now - late / 60, 0
		p.fx = code(ply, p.kind == "throw" and "trail" or "shot", function() return drawnAt(p) end, p.id) > 0
		st.list[#st.list + 1] = p
	end
	dbg("LSHOTDRAW spawn ply=%d kind=%s n=%d", ply:EntIndex(), ring and "shot" or what, #list)
end

local function finish(ply, p, why)
	codeEnd(ply, p.id)
	if why == "caught" then code(ply, "catch", gm(p.pos), p.id .. "c") end
	if why == "wall" and KH2Sora.FX and KH2Sora.FX.shot_spark then KH2Sora.FX.shot_spark(ply, KH2Sora.LimitShot.atkp(p), gm(p.pos), true) end
	dbg("LSHOTDRAW end ply=%d kind=%s why=%s", ply:EntIndex(), p.kind == "throw" and (p.judgment and "judgment" or "raid") or "shot", tostring(why))
end

local function step(ply, st, ctx, now)
	local keep = {}
	for _, p in ipairs(st.list) do
		local t = (now - p.t0) * 60
		local want = math.floor(t)
		local why = nil
		for _ = 1, math.min(want - p.n, CATCH_UP) do
			p.was = { x = p.pos.x, y = p.pos.y, z = p.pos.z }
			local ok, w = KH2Sora.LimitShot.step(p, ctx)
			if not ok then
				why = w or "end"
				break
			end
		end
		p.n, p.k = math.max(p.n, want), math.max(0, math.min(1, t - want))
		if why then finish(ply, p, why) else keep[#keep + 1] = p end
	end
	st.list = keep
end

local function drop(ply)
	local st = per[ply]
	if not st then return end
	if IsValid(ply) then
		for _, p in ipairs(st.list) do codeEnd(ply, p.id) end
		codeEnd(ply, "arcanum")
		codeEnd(ply, "charge")
	end
	per[ply] = nil
end

local function watch(ply, now)
	local form = ply.GetKS_form and ply:GetKS_form() or 0
	local st = per[ply]
	if form ~= Limit.FORM and not st then return end
	if not st then
		st = { cue = {}, list = {} }
		per[ply] = st
	end
	local AP = KH2Sora.AnimPick
	local mode = ply:Alive() and AP and AP.mode_name(ply:GetMode()) or nil
	local motion = Limit.takes_react(mode) and Attack.motion_name(ply:GetKS_atk()) or nil
	local seq = ply:GetKS_swing()
	local pick = KH2Sora.Anim and KH2Sora.Anim(ply)
	local drawn = pick and pick.base == motion and motion or nil -- (one frame of the old motion can be drawn with the new one's numbers)
	local what, late = Limit.cue(st.cue, drawn, seq, pick and pick.frame or 0, motionRow(drawn))
	-- Ars Arcanum's two effects from its start to the Limit's end; K435's own to the motion's end
	local arc = motion ~= nil and Limit.cmd_of(motion) == 2
	if arc and not st.arc then code(ply, "arcanum", nil, "arcanum") elseif st.arc and not arc then codeEnd(ply, "arcanum") end
	st.arc = arc
	if st.charge and motion ~= "k435" then
		st.charge = nil
		codeEnd(ply, "charge")
	end
	if what == "charge" then
		st.charge = true
		code(ply, "charge", nil, "charge")
	elseif what then
		spawn(ply, st, what, late, now, seq)
	end
	if #st.list > 0 then step(ply, st, KH2Sora.LimitCtx(ply, mode, form, motion, seq, st.list), now) end
	if form ~= Limit.FORM and #st.list == 0 then drop(ply) end
end

function KH2Sora.KbThrown(ply)
	local st = per[ply]
	for _, p in ipairs(st and st.list or {}) do
		if p.kind == "throw" then return true end
	end
	return false
end

function KH2Sora.LimitShotsOut(ply)
	for _, p in ipairs(per[ply] and per[ply].list or {}) do
		if p.kind == "shot" then return true end
	end
	return false
end

function KH2Sora.LimitHitAtkp(ply, base)
	if base == "k421" or base == "k422" then return base == "k422" and Params.judgmentAtkp.value or Params.raidAtkp.value end
	if base == "k436" or base == "k437" then return Params.lshotAtkp.value end
	if base then return nil end
	return KH2Sora.LimitShotsOut(ply) and Params.lshotAtkp.value or nil
end

function KH2Sora.LimitDrawnHit(ply, pos)
	local st = per[ply]
	if not st then return end
	local at, best, bd = M.from_gmod(pos.x, pos.y, pos.z), nil, nil
	for i, p in ipairs(st.list) do
		if p.kind == "shot" and p.age > p.wait then
			local d = (p.pos.x - at.x) ^ 2 + (p.pos.y - at.y) ^ 2 + (p.pos.z - at.z) ^ 2
			if not bd or d < bd then best, bd = i, d end
		end
	end
	if best and bd <= (Params.lshotRadius.value * 3) ^ 2 then -- (3 radii: a body's width and the lag; GUESS)
		finish(ply, st.list[best], "hit")
		table.remove(st.list, best)
	end
end

-- ---------------------------------------------------------------- the prompt
local s = {}
function KH2Sora.LimitPrompt()
	local ply = LocalPlayer()
	local AP = KH2Sora.AnimPick
	if not IsValid(ply) or not AP or not ply.GetKS_atk or not ply:Alive() then return nil end
	s.mode = AP.mode_name(ply:GetMode())
	if not Limit.takes_react(s.mode) then return nil end
	s.atk, s.gfr, s.d74, s.d75 = Attack.motion_name(ply:GetKS_atk()), ply:GetModeGFR(), ply:GetKS_d74(), ply:GetKS_d75()
	return Limit.offer(s, motionRow(s.atk))
end

-- the local player's Limit that runs now, 1..4 (its last shots too) | nil
local lastRun = nil
function KH2Sora.LimitRuns()
	local ply = LocalPlayer()
	local AP = KH2Sora.AnimPick
	if not IsValid(ply) or not AP or not ply.GetKS_atk or not ply:Alive() then return nil end
	if Limit.takes_react(AP.mode_name(ply:GetMode())) then lastRun = Limit.cmd_of(Attack.motion_name(ply:GetKS_atk())) or lastRun
	elseif not KH2Sora.LimitShotsOut(ply) then lastRun = nil end
	return lastRun
end

local KEY = { ps = "", xbox = "Y  ", kb = "E  " } -- before the name in the plain box (its picture is a Triangle)
local shown = nil
local lit = { cmd = nil, t = 0 } -- a pressed one stays in the slot, as KH2's (FOOTAGE; core/bosscmd.lua LIT)
function KH2Sora.LimitPressed() if shown then lit.cmd, lit.t = shown, UnPredictedCurTime() + BossCmd.LIT end end
local function prompt()
	local cmd = KH2Sora.LimitPrompt()
	if not cmd and lit.cmd then
		local me = LocalPlayer()
		if UnPredictedCurTime() < lit.t and IsValid(me) and me:Alive() then return end
		lit.cmd = nil
	end
	local RS = KH2Sora.ReactionSlot
	if cmd and RS then
		local kh2 = KH2Sora.CMenuActive ~= nil and KH2Sora.CMenuActive()
		local dev = kh2 and "ps" or Glyph.device(KH2Sora.InputDevice, KH2Sora.PadName and KH2Sora.PadName())
		RS.set("limit_react", { text = KEY[dev] .. Limit.LABEL[cmd], glyph = dev == "ps" })
	end
	if cmd == shown then return end
	if shown then dbg("LPROMPT %s off", Limit.LABEL[shown]) end
	if cmd then dbg("LPROMPT %s on", Limit.LABEL[cmd]) elseif RS then RS.clear("limit_react") end
	shown = cmd
end

-- the map gets darker on his own screen while his Limit runs (core/limitdim.lua). KH2 dims the map's colours and nothing else: here the picture of
-- the map and the sky, before anything else is in it (props that belong to the map are drawn later and stay as they are)
local cvDim = CreateClientConVar and CreateClientConVar("kh2sora_limit_dim", "1", true, false, "1 = the map gets darker while your Limit runs or you Drive, as in KH2 (this client only)", 0, 1)
local dim, dimAt, dimMat = Dim.new(), nil, nil
local function dimNow()
	local r, g, b = Dim.colour(dim)
	if KH2Sora.DriveDark and (not cvDim or cvDim:GetBool()) then -- the Drive's (cl_smear.lua): KH2 multiplies all of them
		local x, y, z = Dim.colour(KH2Sora.DriveDark)
		if x then r, g, b = (r or 128) * x / 128, (g or 128) * y / 128, (b or 128) * z / 128 end
	end
	if KH2Sora.BossDim then -- a boss's (cl_bossdim.lua)
		local x, y, z = KH2Sora.BossDim()
		if x then r, g, b = (r or 128) * x / 128, (g or 128) * y / 128, (b or 128) * z / 128 end
	end
	local k = KH2Sora.BossMoodRoom and KH2Sora.BossMoodRoom() or 1 -- the player's own extra near Sephiroth's end (cl_bossmood.lua)
	if k < 1 then r, g, b = (r or 128) * k, (g or 128) * k, (b or 128) * k end
	return r, g, b
end
function KH2Sora.MapDim() -- -> r, g, b (1 = as it is) | nil: not darker (the glass platform, cl_arena.lua)
	local r, g, b = dimNow()
	if r then return r / 128, g / 128, b / 128 end
end
hook.Add("PreDrawOpaqueRenderables", "kh2sora_limit_dim", function(depth, sky, sky3d)
	local r, g, b = dimNow()
	if depth or sky3d or sky3d == nil and sky or not r or render.GetRenderTarget and render.GetRenderTarget() then return end
	dimMat = dimMat or CreateMaterial("kh2sora_limit_dim", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$vertexcolor"] = 1, ["$ignorez"] = 1, ["$nofog"] = 1 })
	render.OverrideBlend(true, BLEND_ZERO, BLEND_SRC_COLOR, BLENDFUNC_ADD) -- the picture x the colour
	local ok, err = pcall(function()
		cam.Start2D()
		surface.SetMaterial(dimMat)
		surface.SetDrawColor(math.min(255, r * 2), math.min(255, g * 2), math.min(255, b * 2), 255)
		surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
		cam.End2D()
	end)
	render.OverrideBlend(false)
	if not ok then dim.w = 0; if KH2Sora.DriveDark then KH2Sora.DriveDark.w = 0 end; if KH2Sora.BossDimDrop then KH2Sora.BossDimDrop() end; if KH2Sora.BossMoodDrop then KH2Sora.BossMoodDrop() end; KH2Sora.Log("LIMIT dim failed: %s", tostring(err)) end
end)

hook.Add("Think", "kh2sora_limit", function()
	local now = UnPredictedCurTime()
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and KH2Sora.IsSora(ply) and not ply:IsDormant() then watch(ply, now) elseif per[ply] then drop(ply) end
	end
	prompt()
	local gfr = dimAt and math.max(0, math.min(now - dimAt, 0.25)) * 60 or 0
	dimAt = now
	Dim.step(dim, cvDim and cvDim:GetBool() and (KH2Sora.LimitRuns() or KH2Sora.TrinityRuns ~= nil and KH2Sora.TrinityRuns() and Dim.TRINITY) or nil, gfr)
end)

-- ---------------------------------------------------------------- drawing
local blade, grip, glowMat, bladeBad = nil, nil, nil, false -- grip: the inverse of the grip bone's place in the model
local bladePath = nil
-- his right hand's Keyblade as cl_parts.lua draws it (keyblades task 8: KH2 throws the one he holds), else the Kingdom Key
local function bladeModel(ply)
	local set = KH2Sora.DrawnKb and KH2Sora.DrawnKb(ply) or "00"
	local path = set ~= "00" and Keyblades.mesh(set, "sora", "r", function(m) return file.Exists(m, "GAME") end)
	return path or BLADE
end
local function drawBlade(p, ply)
	if not p.model then
		p.model = bladeModel(ply)
		if p.model ~= bladePath then
			if IsValid(blade) then blade:Remove() end
			blade, grip, bladeBad, bladePath = nil, nil, false, p.model
		end
	end
	if bladeBad then return end
	if not IsValid(blade) then
		blade = ClientsideModel(bladePath, RENDERGROUP_OPAQUE)
		if not IsValid(blade) then
			bladeBad = true
			KH2Sora.Log("LSHOTDRAW no Keyblade model %s", bladePath)
			return
		end
		blade:SetNoDraw(true)
		blade:SetPos(Vector(0, 0, 0))
		blade:SetAngles(Angle(0, 0, 0))
		blade:SetupBones()
		local b = blade:LookupBone(GRIP)
		local m = b and blade:GetBoneMatrix(b)
		grip = m and m:GetInverseTR() or nil
	end
	if grip and p.roll then
		local a = 2 * math.pi * (p.n + (p.k or 0)) / Params.raidSpinGfr.value - math.pi / 4
		local d, up = gm(p.dir):GetNormalized(), gm(p.roll):GetNormalized()
		local tip, side = d * math.cos(a) - up * math.sin(a), up * -math.cos(a) - d * math.sin(a)
		local w = Matrix()
		w:SetForward(side:Cross(tip))
		w:SetRight(tip)
		w:SetUp(side)
		w:SetTranslation(drawnAt(p))
		w = w * grip
		blade:SetPos(w:GetTranslation())
		blade:SetAngles(w:GetAngles())
	else
		blade:SetPos(drawnAt(p))
	end
	if KH2Sora.KbDress then KH2Sora.KbDress(blade, ply) end -- a costume's colours: one model for everybody's throw
	blade:SetupBones()
	blade:DrawModel()
end

local function shown(ply) return IsValid(ply) and not (KH2Sora.BossAlone and KH2Sora.BossAlone(ply)) end -- (cl_boss.lua: a scene that shows one Sora)
local function blades()
	for ply, st in pairs(per) do
		for _, p in ipairs(shown(ply) and st.list or {}) do
			if p.kind == "throw" then drawBlade(p, ply) end
		end
	end
end
-- the Keyblades in the air now, for their shadows (cl_arena.lua): { { at, draw }, .. }
function KH2Sora.LimitThrown()
	local t = {}
	for ply, st in pairs(per) do
		for _, p in ipairs(shown(ply) and st.list or {}) do
			if p.kind == "throw" then t[#t + 1] = { at = drawnAt(p), draw = function() drawBlade(p, ply) end } end
		end
	end
	return t
end
hook.Add("PostDrawOpaqueRenderables", "kh2sora_limit", function(depth, sky, sky3d)
	if depth or sky3d or sky3d == nil and sky or KH2Sora.ArenaSkip and KH2Sora.ArenaSkip("limit", blades) then return end
	blades()
end)

hook.Add("PostDrawTranslucentRenderables", "kh2sora_limit", function(depth, sky, sky3d)
	if KH2Sora.TownOrder then KH2Sora.TownOrder.first(depth, sky, sky3d) end -- what Twilight Town still owes (cl_townorder.lua)
	if KH2Sora.ArenaDraw then KH2Sora.ArenaDraw(depth, sky, sky3d) end -- then the glass platform, over all of the map (cl_arena.lua)
	if depth or sky or sky3d then return end
	for ply, st in pairs(per) do
		for _, p in ipairs(shown(ply) and st.list or {}) do
			if p.kind == "shot" and not p.fx then
				glowMat = glowMat or Material("sprites/light_glow02_add")
				render.SetMaterial(glowMat)
				local size = Units.khcm_to_u(KH2Sora.LimitShot.radius(p)) * 2
				render.DrawSprite(drawnAt(p), size, size, GLOW)
			end
		end
	end
end)
