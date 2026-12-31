-- L3 (or a key bound to kh2sora_sheath): Sora's Keyblade away / out (rules: core/sheath.lua). NW2Bool kh2sora_kb_away, written by the server
-- only, so every player sees it. Normal Sora only: in a Drive Form the button does nothing. The moves stay as they are: attack, guard, magic, a Limit or a Drive has the Keyblade out at once.
--   KH2Sora.EmptyHands(ply) -> bool   normal Sora with nothing in his hands: put away, or another weapon is out and not drawn
--     (sh_anim.lua: KH2's walk / run without the Keyblade)
--   KH2Sora.KbAway(ply) -> bool   not drawn now (cl_parts.lua: no blade, no trail), also in a gesture (sh_gesture.lua)
-- Log: "kh2sora: SHEATH ply=%d away=0|1 why=button|use|form|fight|spawn"
KH2Sora = KH2Sora or {}
local Sheath = include("kh2sora/core/sheath.lua")
local Pack = include("kh2sora/core/loco_pack.lua")
assert(Sheath and Pack, "kh2sora: sh_sheath.lua: a core file did not load")
local NW = "kh2sora_kb_away"
local function mode(ply) return ply.GetMode and Pack.mode_name(ply:GetMode()) or nil end
local function form(ply) return ply.GetKS_form and ply:GetKS_form() or 0 end

function KH2Sora.KbAway(ply) return KH2Sora.GestureOf ~= nil and KH2Sora.GestureOf(ply) ~= nil or Sheath.hidden(ply:GetNW2Bool(NW, false), mode(ply), form(ply)) end

local WepDraw = include("kh2sora/core/wepdraw.lua")
local cvCombat
function KH2Sora.EmptyHands(ply)
	if form(ply) ~= 0 then return false end
	if KH2Sora.HasKeyblade(ply) then return KH2Sora.KbAway(ply) end
	cvCombat = cvCombat or GetConVar("kh2sora_feature_combat")
	if not (cvCombat and cvCombat:GetBool()) then return false end -- the Keyblade is always drawn then (cl_parts.lua)
	return not (KH2Sora.WeaponsOn and KH2Sora.WeaponsOn() and WepDraw.held(KH2Sora.WeaponKind(ply)))
end

if SERVER then
	local function set(ply, away, why)
		if ply:GetNW2Bool(NW, false) == away then return end
		ply:SetNW2Bool(NW, away)
		KH2Sora.Log("SHEATH ply=%d away=%d why=%s", ply:EntIndex(), away and 1 or 0, why)
	end
	concommand.Add("kh2sora_sheath", function(ply)
		if not IsValid(ply) or not KH2Sora.IsSora(ply) or not ply:Alive() or not KH2Sora.HasKeyblade(ply) then return end
		local now = RealTime()
		if now - (ply.kh2sora_sheath_t or -1) < 0.1 then return end
		ply.kh2sora_sheath_t = now
		local away = not ply:GetNW2Bool(NW, false)
		if away and not Sheath.may(mode(ply), form(ply)) then return end -- in the middle of a swing, or in a Drive Form
		set(ply, away, "button")
	end, nil, "KH2 Sora: put the Keyblade away / take it out (L3 on a controller; bind it to a key)")
	hook.Add("Think", "kh2sora_sheath", function()
		for _, ply in ipairs(player.GetAll()) do
			if KH2Sora.IsSora(ply) then
				local battle = ply.GetKS_bmode ~= nil and ply:GetKS_bmode() == 1
				if ply:GetNW2Bool(NW, false) and Sheath.out(mode(ply), battle, ply.kh2sora_sheath_b, form(ply)) then
					set(ply, false, form(ply) ~= 0 and "form" or Sheath.uses(mode(ply)) and "use" or "fight")
				end
				ply.kh2sora_sheath_b = battle
			end
		end
	end)
	hook.Add("PlayerSpawn", "kh2sora_sheath", function(ply) set(ply, false, "spawn") end)
	return
end

local L3 = 0x0040 -- cl_pad.lua Pad.BTN.L3
local st = {}
hook.Add("CreateMove", "kh2sora_sheath", function(cmd)
	if cmd:CommandNumber() == 0 then return end -- a scratch command
	local ply = LocalPlayer()
	if not IsValid(ply) or not KH2Sora.IsSora(ply) then return end
	local live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
	local nopad = GetConVar("kh2sora_debug_nopad")
	local pad = not live and not (nopad and nopad:GetBool()) and KH2Sora.Pad and KH2Sora.Pad.Read() or nil
	if Sheath.press(st, bit.band(live and live.buttons or pad and pad.buttons or 0, L3) ~= 0) and not gui.IsGameUIVisible() then
		RunConsoleCommand("kh2sora_sheath")
	end
end)
