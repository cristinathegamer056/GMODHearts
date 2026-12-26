-- KH2 Anti Form, server side (anti task 5; kh2sora_feature_anti, 0 = no roll, no point, no line). The rules are pure in
-- core/anti.lua; the gauge is sv_drive.lua's. Only the server rolls and owns points, spend, form, heal block and x1.5: a
-- client learns the result from DriveReq, like any Drive.
--   KH2Sora.AntiRoll(ply, chosen) -> form   sv_drive.lua, once per accepted Drive, before the spend (the spend is the RESULT's
--     cost, EXE). One generator per map, seeded from the clock (GUESS: KH2's is shared with the whole game).
--   KH2Sora.AntiReady() -> bool             this server can move, hit with and draw Anti: gen/forms.lua + gen/anti_combat.lua
--     (FormData), gen/anti_bodyvol.lua (his hit shapes; else he would hit nothing) and the body model. If not, the roll keeps the
--     chosen form (nodata=1). A client without the body draws base Sora (cl_parts.lua PARTS fallback).
--   KH2Sora.AntiPicks(ply) -> bool          he may ask for Anti himself: his own kh2sora_anti_pick (userinfo) and the host's kh2sora_feature_antipick
--     (decided, 2026-12-26; D-AF-17). Such a Drive is never rolled and moves no Anti points, so the surprise's odds stay KH2's (core/anti.lua: Anti has no rule).
--   KH2Sora.AntiRefund(ply)                 sv_drive.lua gave a Drive's spend back (the step refused it, or it was dropped from
--     the queue): its Anti points go back too. In KH2 the gate comes before the roll.
--   KH2Sora.AntiHook(ply, form)             sv_drive.lua at every form_enter, after the full HP: form 6 -> heal baseline, weapon away.
--   KH2Sora.AntiDamage(ply, dmg)            sv_hurt.lua, after its own rules let the damage through: x1.5 (EXE).
--   KH2Sora.InAnti(ply) -> bool             he is in Anti Form, where nothing heals him (sv_magic.lua: a friend's Cure passes him over)
--   Points: ply.kh2sora_anti = { pts, undo }: for the session, kept through death, Revert and become (project decision); gone
--     on disconnect and map change.
--   In Anti (the gauge AND KS_form say 6): health never rises (checked every tick and before every hit; armour may: user 2026-12-15); no weapon but the
--     Keyblade can be taken out (its model is not drawn: Task 6). When Anti ends, however it ends, the weapon he held comes
--     back if he is alive and still has it.
-- Logs: kh2sora: ANTI roll ply=%d form=%s pts=%d chance=%d r=%d battle=%d -> %s pts=%d nodata=%d   (r=-1: no roll, Final)
--       kh2sora: ANTI refund ply=%d pts=%d
--       kh2sora: ANTI enter ply=%d hp=%d holster=%s / ANTI exit ply=%d weapon=%s                   ("-" = none)
--       kh2sora: ANTI heal ply=%d from=%d to=%d                                                     per rise taken back
if not SERVER then return end
KH2Sora = KH2Sora or {}

local Anti = include("kh2sora/core/anti.lua")
local Forms = include("kh2sora/core/forms.lua")
assert(Anti and Forms, "kh2sora: core/anti.lua / forms.lua did not load")

local ANTI = Forms.ID.anti
local KEYBLADE = "weapon_kh2_keyblade"
local BODY = "models/kh2sora/anti_body.mdl"
local cvAnti = GetConVar("kh2sora_feature_anti")
local cvScale = GetConVar("kh2sora_hp_scale")

local function on() return cvAnti ~= nil and cvAnti:GetBool() end
local function idx(ply) return ply:EntIndex() end

local rng
local function generator()
	rng = rng or Anti.rng(math.floor(os.time() * 1000 + SysTime() * 1000))
	return rng
end

local function points(ply)
	local a = ply.kh2sora_anti
	if not a then
		a = { pts = 0 }
		ply.kh2sora_anti = a
	end
	return a
end

function KH2Sora.AntiReady()
	if not (KH2Sora.FormData and KH2Sora.FormData[ANTI] == true) then return false end
	if not (KH2Sora.BodyVolData and KH2Sora.BodyVolData[ANTI] == true) then return false end -- sv_combat.lua: his hit shapes
	return file.Exists(BODY, "GAME") == true
end

local function cvBool(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end
function KH2Sora.AntiPicks(ply)
	return Forms.picks(ANTI, cvBool, ply.GetInfo ~= nil and ply:GetInfo("kh2sora_anti_pick") == "1")
end

function KH2Sora.AntiRoll(ply, chosen)
	local was = ply.kh2sora_anti
	if was then was.undo = nil end
	if not on() then return chosen end
	local a = points(ply)
	local form, log = Anti.roll(a, chosen, ply:GetKS_bmode() == 1, generator(),
		{ force = ply.kh2sora_antiforce == true, has_anti = KH2Sora.AntiReady() })
	if not log then return form end
	if log.r >= 0 then ply.kh2sora_antiforce = nil end
	a.undo = log.pts0
	KH2Sora.Log("ANTI roll ply=%d form=%s pts=%d chance=%d r=%d battle=%d -> %s pts=%d nodata=%d", idx(ply),
		tostring(Forms.name(chosen)), log.pts0, log.chance, log.r, log.battle and 1 or 0, tostring(Forms.name(form)), log.pts1,
		log.nodata and 1 or 0)
	return form
end

function KH2Sora.AntiRefund(ply)
	local a = ply.kh2sora_anti
	if not a or not a.undo then return end
	a.pts, a.undo = a.undo, nil
	KH2Sora.Log("ANTI refund ply=%d pts=%d", idx(ply), a.pts)
end

-- debug (sh_debug.lua) and tests
function KH2Sora.AntiPts(ply) return ply.kh2sora_anti and ply.kh2sora_anti.pts or 0 end
function KH2Sora.AntiSetPts(ply, n)
	local a = points(ply)
	a.pts, a.undo = math.max(0, math.floor(n)), nil
	return a.pts
end
function KH2Sora.AntiForce(ply, yes) ply.kh2sora_antiforce = yes and true or nil end

-- ---------------------------------------------------------------- while in Anti: ply.kh2sora_anti_now = { base, saved }
-- KS_form too: a respawn or a reset zeroes it before the gauge hears of it
local function inAnti(ply)
	local g = ply.kh2sora_drive
	return g ~= nil and g.form == ANTI and ply.GetKS_form ~= nil and ply:GetKS_form() == ANTI and ply:Alive()
end

function KH2Sora.InAnti(ply) return ply.kh2sora_anti_now ~= nil and inAnti(ply) end

local function clamp(ply, now)
	local hp, back = ply:Health(), nil
	now.base, back = Anti.heal_clamp(now.base, hp)
	if back then
		ply:SetHealth(back)
		local t = SysTime()
		if t - (now.healLog or -1) >= 1 then -- a charger heals every tick: one line a second
			now.healLog = t
			KH2Sora.Log("ANTI heal ply=%d from=%d to=%d", idx(ply), hp, back)
		end
	end
end

function KH2Sora.AntiHook(ply, form)
	if form ~= ANTI then return end
	local w = ply:GetActiveWeapon()
	local class = IsValid(w) and w:GetClass() or nil
	local now = { base = ply:Health(), saved = class ~= KEYBLADE and class or nil }
	ply.kh2sora_anti_now = now
	if now.saved then
		if ply:HasWeapon(KEYBLADE) then ply:SelectWeapon(KEYBLADE) else ply:SetActiveWeapon(NULL) end
	end
	KH2Sora.Log("ANTI enter ply=%d hp=%d holster=%s", idx(ply), now.base, now.saved or "-")
end

local function leave(ply, now)
	ply.kh2sora_anti_now = nil
	local back = ply:Alive() and Anti.weapon_back(now.saved, function(c) return ply:HasWeapon(c) end) or nil
	if back then ply:SelectWeapon(back) end
	KH2Sora.Log("ANTI exit ply=%d weapon=%s", idx(ply), back or "-")
end

function KH2Sora.AntiDamage(ply, dmg)
	local now = ply.kh2sora_anti_now
	if not now or not inAnti(ply) then return end
	clamp(ply, now) -- a heal in this same tick is gone before the hit lands
	local inf = dmg:GetInflictor()
	local unit = IsValid(inf) and inf:GetClass() == KEYBLADE and cvScale and cvScale:GetFloat() or nil
	dmg:SetDamage(Anti.damage(dmg:GetDamage(), unit))
end

hook.Add("Tick", "kh2sora_anti", function()
	for _, ply in ipairs(player.GetAll()) do
		local now = ply.kh2sora_anti_now
		if now then
			if inAnti(ply) then clamp(ply, now)
			-- (in the end scene of a beaten boss no weapon changes hands, sv_boss.lua: it comes back after it)
			elseif not (ply:Alive() and KH2Sora.BossScene and KH2Sora.BossScene(ply)) then leave(ply, now) end
		end
	end
end)

hook.Add("PlayerSwitchWeapon", "kh2sora_anti", function(ply, _, new)
	if ply.kh2sora_anti_now and IsValid(new) and new:GetClass() ~= KEYBLADE and inAnti(ply) then return true end
end)

hook.Add("PlayerDisconnected", "kh2sora_anti", function(ply)
	ply.kh2sora_anti, ply.kh2sora_anti_now, ply.kh2sora_antiforce = nil, nil, nil
end)
