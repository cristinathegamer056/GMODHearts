-- GMod weapons held by Sora (weapons plan task 3). Shared. Pure tables: core/weaponkind.lua.
--   KH2Sora.WeaponsOn() -> bool                  kh2sora_feature_weapons is 1
--   KH2Sora.WeaponKind(ply) -> kind|nil, wep, ht kind of Sora's active weapon ("keyblade" | "melee" | "melee_hold" |
--                                                "gun" | "plain"); nil when not Sora, no weapon, or the feature is 0
--                                                and the weapon is not the Keyblade. Cached per weapon entity + hold type.
--                                                Final review m11: a gun whose hold type flips to a plain one keeps
--                                                "gun" and its last gun hold type (WK.sticky) while it stays out.
--   KH2Sora.WeaponInfo(wep) -> info table for WK (SWEP fields), KH2Sora.ComboWeapon(ply) -> bool (Keyblade, or a
--                                                "melee" kind with the feature on: the KH2 combo drives the attack)
--   KH2Sora.MeleeCombo(ply) -> bool              WK.remap: a "melee" kind, kh2sora_feature_combat 1, gen/combat.lua
--                                                loaded and not KH2Sora.EngineMoves (task 8 fix 1): its swing is the
--                                                KH2 combo; else IN_ATTACK reaches the weapon's own attack. Pre-flip:
--                                                "loaded" = on the SERVER (global kh2sora_combat_data) in both realms
-- Task 8 (G3, melee primary suppression): a shared StartCommand hook moves IN_ATTACK to IN_BULLRUSH while
--   KH2Sora.MeleeCombo(ply) (predicted on the client, enforced on the server), so the weapon's own PrimaryAttack never
--   runs; sh_move.lua reads the combo press from IN_BULLRUSH for these weapons. IN_ATTACK2 / IN_RELOAD are untouched (the
--   weapon's own). With kh2sora_feature_combat 0 the melee weapon keeps its own attack (no KH2 combo to give it).
-- Debug log (kh2sora_debug_weapons 1): "kh2sora: WPN kind=<kind> class=<class> ht=<ht> ply=<idx>" on change;
--   server, once per press: "kh2sora: WPN remap attack->bullrush class=<class> ply=<idx>"; server, every damage a Sora
--   player deals: "kh2sora: WPN dmg ent=<ent> amount=<n> by=<inflictor class>" (task 8: proves a melee weapon's damage
--   comes only with HIT lines; plan task 10 names the same line).
-- Task 9: KH2Sora.ShoulderCamOn(ply) -> bool   the shoulder camera is wanted (core/shouldercam.lua SC.wanted: feature
--   weapons, kind gun, alive, not in a vehicle, not KH2Sora.EngineMoves (W8), no lock with kh2sora_feature_lockon 1);
--   cl_camera.lua blends to it. Independent of kh2sora_feature_camera (G11).
-- Task 10: KH2Sora.LockWeapon(ply) -> bool   the weapon out can lock on (below).
-- The skateboard (core/board.lua): KH2 has no fighting on it. While he rides KH2Sora.WeaponKind is nil (no gun or club in his hand, no gun facing, no gun camera, no combo) and the
--   StartCommand hook "kh2sora_board" gives his attack to the board as IN_BULLRUSH and takes the weapon's other buttons and Use away.
-- Task 9 fix 1 / follow-up: the crosshair aim (ShoulderEye, ShoulderAim, every weapon's aim) is sh_shoulderaim.lua.
KH2Sora = KH2Sora or {}

local WK = include("kh2sora/core/weaponkind.lua")
assert(WK, "kh2sora: core/weaponkind.lua did not load")
KH2Sora.WK = WK

local cvFeature = GetConVar("kh2sora_feature_weapons")
local cvDebug = GetConVar("kh2sora_debug_weapons")
local cvCombat = GetConVar("kh2sora_feature_combat")
local cvLockon = GetConVar("kh2sora_feature_lockon")
local SC = include("kh2sora/core/shouldercam.lua")
assert(SC, "kh2sora: core/shouldercam.lua did not load")

function KH2Sora.WeaponsOn()
	return cvFeature ~= nil and cvFeature:GetBool()
end

function KH2Sora.WeaponDebug()
	return cvDebug ~= nil and cvDebug:GetBool()
end

-- SWEP fields the kinds need (Primary.Damage, Primary.DamageType, HitDamage, SwingSound / HitSound, Primary.Sound)
function KH2Sora.WeaponInfo(wep)
	local p = wep.Primary
	if type(p) ~= "table" then p = {} end
	local dmg = p.Damage
	local hd = wep.HitDamage
	if type(hd) ~= "number" and type(hd) ~= "table" then hd = nil end
	return {
		primary_damage = type(dmg) == "number" and dmg or nil,
		primary_damagetype = type(p.DamageType) == "number" and p.DamageType or nil,
		hit_damage = hd,
		swing_sound = type(wep.SwingSound) == "string" and wep.SwingSound or nil,
		hit_sound = type(wep.HitSound) == "string" and wep.HitSound or nil,
		primary_sound = type(p.Sound) == "string" and p.Sound or nil,
	}
end

local function rides(ply) return KH2Sora.BoardMode ~= nil and KH2Sora.BoardMode(ply) ~= nil end
local function kindOf(ply) -- what he carries, in a gesture too
	if not KH2Sora.IsSora(ply) or rides(ply) then return nil end
	local w = ply:GetActiveWeapon()
	if not IsValid(w) then return nil end
	local class = w:GetClass()
	if class ~= "weapon_kh2_keyblade" and not KH2Sora.WeaponsOn() then return nil end
	local ht = w:GetHoldType()
	local c = ply.kh2sora_wk
	local same = c ~= nil and c.wep == w and c.ht == ht
	if same and (c.settled or CurTime() > c.recheck) then return c.kind, w, c.hto end
	-- fix 1: on the client a freshly given SWEP's Lua table (Primary.Damage) can arrive after the entity (measured on
	-- g2: weapon_kh2test_club was "melee_hold" on the client, "melee" on the server); a scripted weapon that comes out
	-- melee_hold / plain is re-read for 1 s before the kind is kept
	local info = KH2Sora.WeaponInfo(w)
	local raw = WK.kind(class, ht, info)
	local settled = not w:IsScripted() or (raw ~= "melee_hold" and raw ~= "plain")
	-- final review m11: a gun that flips to a plain hold type keeps its gun kind and hold type (WK.sticky), once the
	-- gun reading has lasted WK.STICK_AFTER (pre-flip: a plain SWEP briefly read as a gun is not kept one)
	local sameW, now = c ~= nil and c.wep == w, CurTime()
	local gunAge = (sameW and c.gun_since) and (now - c.gun_since) or nil
	local kind, hto = WK.sticky(c and c.kind, c and c.hto, sameW, raw, ht, gunAge)
	ply.kh2sora_wk = { wep = w, ht = ht, hto = hto, kind = kind, settled = settled,
		recheck = same and c.recheck or (now + 1),
		gun_since = WK.gun_since(c and c.kind, c and c.gun_since, sameW, kind, now) }
	if KH2Sora.WeaponDebug() and (not same or c.kind ~= kind) then
		KH2Sora.Log("WPN kind=%s class=%s ht=%s ply=%d dmg=%s%s", kind, class, tostring(hto), ply:EntIndex(),
			tostring(info.primary_damage), hto ~= ht and (" held_from=" .. tostring(ht)) or "")
	end
	return kind, w, hto
end

function KH2Sora.WeaponKind(ply)
	if KH2Sora.GestureOf and KH2Sora.GestureOf(ply) then return nil end -- (a gesture: empty hands)
	return kindOf(ply)
end

-- these two in a gesture as well: the attack that ends it (sh_gesture.lua GestureLatch) is KH2's combo with a melee weapon, never the weapon's own
function KH2Sora.ComboWeapon(ply)
	local kind = kindOf(ply)
	return kind == "keyblade" or kind == "melee"
end

function KH2Sora.ShoulderCamOn(ply)
	if not (IsValid(ply) and KH2Sora.WeaponsOn()) or rides(ply) then return false end
	local lock = cvLockon ~= nil and cvLockon:GetBool() and ply.GetLockTarget ~= nil and IsValid(ply:GetLockTarget())
	return SC.wanted({
		feature = true, kind = KH2Sora.WeaponKind(ply), alive = ply:Alive(), vehicle = ply:InVehicle(),
		engine = KH2Sora.EngineMoves ~= nil and KH2Sora.EngineMoves(ply) or false, lock = lock,
	})
end

-- Task 10 (W7, spec Goal 5): lock-on works with any weapon: the Keyblade (feature weapons 0 too, as before), or any
-- other weapon Sora holds with kh2sora_feature_weapons 1 (plain kind included). The toggle is IN_ALT1 with every weapon
-- (cl_input.lua: pad R1 / live R1 / mouse 3, the Keyblade's mouse 2), so IN_ATTACK2 stays another weapon's secondary.
function KH2Sora.LockWeapon(ply)
	if rides(ply) then return false end
	if KH2Sora.HasKeyblade(ply) then return true end
	return KH2Sora.WeaponsOn() and KH2Sora.WeaponKind(ply) ~= nil
end

function KH2Sora.MeleeCombo(ply)
	local kind = kindOf(ply)
	if kind ~= "melee" then return false end
	-- pre-flip (I2): the client predicts with the server's gen/combat.lua flag, not its own (WK.remap_data)
	local data = WK.remap_data(SERVER, KH2Sora.CombatData, GetGlobalBool("kh2sora_combat_data", false))
	return WK.remap(kind, cvCombat ~= nil and cvCombat:GetBool(), data,
		KH2Sora.EngineMoves ~= nil and KH2Sora.EngineMoves(ply) or false)
end

local band, bor, bnot = bit.band, bit.bor, bit.bnot
-- on the skateboard, both sides and whatever is in his hand: attack = its trick (sh_move.lua reads IN_BULLRUSH). Use only on the server: on his own PC this can run before
-- cl_input.lua, which still has to see E for the prompt and takes it away itself
hook.Add("StartCommand", "kh2sora_board", function(ply, cmd)
	if not rides(ply) then return end
	local b = cmd:GetButtons()
	if band(b, IN_ATTACK) ~= 0 then b = bor(b, IN_BULLRUSH) end
	cmd:SetButtons(band(b, bnot(bor(IN_ATTACK, IN_ATTACK2, IN_RELOAD, SERVER and IN_USE or 0))))
end)
hook.Add("StartCommand", "kh2sora_weapons_remap", function(ply, cmd)
	if not KH2Sora.WeaponsOn() then return end
	local b = cmd:GetButtons()
	-- our notes: cl_input.lua already sends a pad / live press as IN_BULLRUSH for a combo melee weapon (the log
	-- below still counts it as the press)
	if band(b, bor(IN_ATTACK, IN_BULLRUSH)) == 0 then
		ply.kh2sora_remap_down = nil
		return
	end
	if not KH2Sora.MeleeCombo(ply) then return end
	cmd:SetButtons(bor(band(b, bnot(IN_ATTACK)), IN_BULLRUSH))
	if SERVER and not ply.kh2sora_remap_down and KH2Sora.WeaponDebug() then
		local w = ply:GetActiveWeapon()
		KH2Sora.Log("WPN remap attack->bullrush class=%s ply=%d", IsValid(w) and w:GetClass() or "?", ply:EntIndex())
	end
	ply.kh2sora_remap_down = true
end)

if SERVER then
	hook.Add("EntityTakeDamage", "kh2sora_weapons_dmglog", function(ent, dmg)
		if not KH2Sora.WeaponsOn() or not KH2Sora.WeaponDebug() then return end
		local a = dmg:GetAttacker()
		if not (IsValid(a) and a:IsPlayer() and KH2Sora.IsSora(a)) then return end
		local inf = dmg:GetInflictor()
		KH2Sora.Log("WPN dmg ent=%s amount=%.1f by=%s", tostring(ent), dmg:GetDamage(), IsValid(inf) and inf:GetClass() or "?")
	end)
end
