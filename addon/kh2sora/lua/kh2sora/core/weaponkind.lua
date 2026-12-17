-- Weapon kinds and tables for Sora holding GMod weapons (weapons plan task 3; pure, tests/test_weaponkind.lua; no GMod
-- globals). KH2 has no guns: everything here is PUBLIC (HL2 / GMod defaults) or GUESS (tuned in the s6 look test),
-- listed in our notes.
--   WK.kind(class, ht, info) -> "keyblade" | "melee" | "melee_hold" | "gun" | "plain"
--       info = { primary_damage = number|nil, primary_damagetype = number|nil, hit_damage = number|{a, b}|nil,
--                swing_sound, hit_sound, primary_sound = string|nil }  (read from the SWEP table by sh_weapons.lua)
--       melee = the KH2 combo drives the swing (weapon_crowbar / weapon_stunstick / weapon_fists, or a melee hold type
--       with a numeric Primary.Damage > 0); melee_hold = a melee hold type with no known damage: it keeps its own
--       attack, so nothing silently deals 0.
--   WK.melee_damage(class, info, rnd) -> dmg, dmgtype   (dmgtype: "DMG_CLUB" / "DMG_SHOCK", or the SWEP's number)
--   WK.sounds(class, info) -> swing, hit
--   WK.remap(kind, combat, data, engine) -> bool   task 8 (G3 + fix 1): IN_ATTACK becomes the KH2 combo press only for a
--       "melee" kind with kh2sora_feature_combat on, the combo data loaded and Loco moving him (engine = noclip / ladder /
--       water / vehicle / dead: false); otherwise IN_ATTACK stays the weapon's own attack
--   WK.length(class, obb_len_u) -> u ; WK.sphere_scale(len_u) -> k (G6)
--   WK.acts(ht) -> { idle, walk, run, attack, reload } ACT names | nil
--   WK.two_handed(ht) -> bool ; WK.steered(ht, class) -> "bullet" | "bolt" | nil (W3: gmod_tool never)
--   WK.grip(class, ht) -> { hold, R, L, ofs, pull } (a fresh table)
--   WK.steer_dir(src, center, dir) -> dir   task 10: the unit direction from src to the lock target's centre; the old
--       dir (a copy) when the two points coincide. Vectors are { x, y, z }.
--   WK.parallax_dir(src, hit) -> dir | nil   task 10 (G5): the unit direction from src to the crosshair hit (the
--       shoulder camera's point); nil when hit == src. sh_shoulderaim.lua calls both.
--   WK.sticky(prev_kind, prev_ht, same_weapon, kind, ht, gun_age) -> kind, ht   final review m11: the SAME weapon
--       entity that was a "gun" and now reads "plain" (an addon base that drops to passive / normal while sprinting,
--       reloading or holstering) keeps "gun" and its last gun hold type until the weapon itself changes, so the hold,
--       the pose and the shoulder camera do not leave and re-enter (and the view pitch is not levelled) on every flip.
--       Pre-flip (re-review m11): only once the gun reading has lasted WK.STICK_AFTER s (gun_age, nil = unknown = no
--       stick): a plain SWEP whose hold type is briefly a gun one (weapon_base's default before its own SetHoldType)
--       is not kept a gun.
local WK = {}

local KEYBLADE = "weapon_kh2_keyblade"

local MELEE_HT = { melee = true, melee2 = true, knife = true, fist = true }
local GUN_HT = {
	pistol = true, revolver = true, smg = true, ar2 = true, shotgun = true, rpg = true, crossbow = true,
	physgun = true, camera = true, grenade = true, slam = true, duel = true,
}

-- PUBLIC (HL2 defaults): damage, damage type name, sounds. Fists: random in HitDamage (weapon_fists.lua, PUBLIC 8..12).
local MELEE_CLASS = {
	weapon_crowbar = { dmg = 10, dtype = "DMG_CLUB", swing = "Weapon_Crowbar.Single", hit = "Weapon_Crowbar.Melee_Hit" },
	weapon_stunstick = { dmg = 40, dtype = "DMG_SHOCK", swing = "Weapon_StunStick.Swing", hit = "Weapon_StunStick.Melee_Hit" },
	weapon_fists = { hit_damage = { 8, 12 }, dtype = "DMG_CLUB" },
}

local function posnum(v) return type(v) == "number" and v > 0 end

function WK.kind(class, ht, info)
	if class == KEYBLADE then return "keyblade" end
	info = info or {}
	if MELEE_CLASS[class] then return "melee" end
	if MELEE_HT[ht] then
		return posnum(info.primary_damage) and "melee" or "melee_hold"
	end
	if GUN_HT[ht] then return "gun" end
	return "plain"
end

function WK.remap(kind, combat, data, engine)
	return kind == "melee" and combat == true and data == true and not engine
end

-- Pre-flip (final review I2): which gen/combat.lua decides the remap. The server enforces the remap with its own
-- data; a client predicts it with the SERVER's flag (networked), never its own file, so a client without
-- gen/combat.lua does not predict the weapon's own PrimaryAttack the server suppresses (and one with the file does
-- not remap when the server has none).
function WK.remap_data(is_server, local_data, server_flag)
	if is_server then return local_data == true end
	return server_flag == true
end

function WK.melee_damage(class, info, rnd)
	info = info or {}
	local c = MELEE_CLASS[class] or {}
	local dtype = c.dtype or info.primary_damagetype or "DMG_CLUB"
	local dmg
	if c.dmg then
		dmg = c.dmg
	else
		local hd = info.hit_damage or c.hit_damage
		if type(hd) == "table" then
			dmg = rnd(hd[1], hd[2])
		elseif type(hd) == "number" then
			dmg = hd
		else
			dmg = info.primary_damage or 0
		end
	end
	return dmg, dtype
end

function WK.sounds(class, info)
	info = info or {}
	local c = MELEE_CLASS[class]
	if c and c.swing then return c.swing, c.hit end
	return info.swing_sound or info.primary_sound, info.hit_sound
end

local KEYBLADE_LEN = 33.5   -- GUESS (the Keyblade blade length, G6); fallback when the OBB is unknown
WK.KEYBLADE_LEN = KEYBLADE_LEN -- task-8 review minor 1: sv_combat.lua's Keyblade swing length is this one
function WK.length(class, obb_len_u)
	if class == "weapon_fists" then return 8 end   -- GUESS
	if type(obb_len_u) ~= "number" or obb_len_u ~= obb_len_u then return KEYBLADE_LEN end
	return obb_len_u
end

-- G6 (GUESS): the Keyblade's sphere centres scaled along the blade by length / 33.5 u, clamped 0.25..1.5
function WK.sphere_scale(len_u)
	if type(len_u) ~= "number" or len_u ~= len_u then len_u = KEYBLADE_LEN end
	local k = len_u / KEYBLADE_LEN
	if k < 0.25 then k = 0.25 elseif k > 1.5 then k = 1.5 end
	return k
end

local ACT_SUFFIX = {
	smg = "SMG1", ar2 = "AR2", shotgun = "SHOTGUN", crossbow = "CROSSBOW", rpg = "RPG", physgun = "PHYSGUN",
	pistol = "REVOLVER", revolver = "REVOLVER", melee = "MELEE", melee2 = "MELEE2", knife = "KNIFE", fist = "FIST",
	camera = "CAMERA", grenade = "GRENADE", slam = "SLAM", duel = "DUEL",
}

function WK.acts(ht)
	local s = ACT_SUFFIX[ht]
	if not s then return nil end
	return {
		idle = "ACT_HL2MP_IDLE_" .. s, walk = "ACT_HL2MP_WALK_" .. s, run = "ACT_HL2MP_RUN_" .. s,
		attack = "ACT_HL2MP_GESTURE_RANGE_ATTACK_" .. s, reload = "ACT_HL2MP_GESTURE_RELOAD_" .. s,
	}
end

local TWO = { smg = true, ar2 = true, shotgun = true, crossbow = true, rpg = true, physgun = true, pistol = true,
	revolver = true, duel = true }
function WK.two_handed(ht) return TWO[ht] == true end

local BULLET = { pistol = true, revolver = true, smg = true, ar2 = true, shotgun = true }
function WK.steered(ht, class)
	if class == "gmod_tool" then return nil end
	if BULLET[ht] then return "bullet" end
	if ht == "crossbow" then return "bolt" end
	return nil
end

local EPS = 1e-6
local function unit(a, b)
	local x, y, z = b[1] - a[1], b[2] - a[2], b[3] - a[3]
	local l = math.sqrt(x * x + y * y + z * z)
	if l < EPS then return nil end
	return { x / l, y / l, z / l }
end

function WK.steer_dir(src, center, dir)
	return unit(src, center) or { dir[1], dir[2], dir[3] }
end

WK.STICK_AFTER = 1 -- s, GUESS: the 1 s re-read window sh_weapons.lua already uses (re-review m11 "about 1 s")

function WK.sticky(prev_kind, prev_ht, same_weapon, kind, ht, gun_age)
	if same_weapon and prev_kind == "gun" and kind == "plain" and gun_age ~= nil and gun_age >= WK.STICK_AFTER then
		return "gun", prev_ht
	end
	return kind, ht
end

-- When the current "gun" stretch of this weapon began (re-review m11): kind = the kind just decided (after sticky),
-- prev_* = the cached one. A gun kept by sticky keeps its start; any other kind ends it; a new weapon starts anew.
function WK.gun_since(prev_kind, prev_since, same_weapon, kind, now)
	if kind ~= "gun" then return nil end
	if same_weapon and prev_kind == "gun" and prev_since ~= nil then return prev_since end
	return now
end

function WK.parallax_dir(src, hit)
	return unit(src, hit)
end

-- Grips (GUESS, tuned in the s6 look test; scratch PROF table). Finger values per bone group:
-- { index, middle, ring, pinky, thumb swing, thumb curl } in degrees.
local GUN_R = { 6, 36, 38, 40, 35, 14 }     -- index along the trigger, the rest round the handle, thumb over it
local L_HAND = { 45, 50, 52, 54, 28, 14 }   -- pistol / revolver cup: closed over the right fingers (T7 follow-up, GUESS)
-- smg, ar2 (T7 follow-up, user: "the smg left hand is not holding onto the grip"): closed round the magazine / the
-- body behind the energy cell. GUESS (shots)
local L_LONG = { 50, 56, 58, 60, 30, 18 }
local GUN_OFS = { -1.5, 0, 0 }
-- Melee (decided, s6): Sora keeps his own Keyblade hand pose: NO added finger curl (no R / L) and no gun hand offset; the
-- weapon is placed on the Keyblade's blade line (task 5), so ofs is zero.
local MELEE_GRIP = { hold = "keyblade", ofs = { 0, 0, 0 } }

local function gun(R, L, extra)
	local g = { hold = "gun", R = R, L = L, ofs = GUN_OFS }
	if extra then for k, v in pairs(extra) do g[k] = v end end
	return g
end
local PHYS = gun({ 30, 36, 38, 40, 35, 14 }, { 26, 28, 30, 32, 26, 12 })
local CLASS_GRIP = {
	weapon_pistol = gun(GUN_R, L_HAND),
	weapon_357 = gun(GUN_R, L_HAND),
	weapon_smg1 = gun(GUN_R, L_LONG, { pull = 4 }),      -- G13 pull; the left fist goes on GMod's (front of the magazine)
	weapon_ar2 = gun(GUN_R, L_LONG, { pull = 6 }),       -- G13 pull; GMod's left fist = right behind the energy cell
	weapon_shotgun = gun(GUN_R, { 34, 36, 38, 40, 30, 16 }),
	weapon_crossbow = gun(GUN_R, { 26, 28, 30, 32, 26, 12 }),
	weapon_rpg = gun(GUN_R, { 20, 22, 24, 26, 22, 10 }),
	weapon_physgun = PHYS,
	weapon_physcannon = PHYS,
	gmod_tool = gun(GUN_R, L_HAND),   -- T7 follow-up: two-handed cup like the pistol (was no left curl)
	weapon_crowbar = MELEE_GRIP,
	weapon_stunstick = MELEE_GRIP,
	weapon_fists = MELEE_GRIP,
	[KEYBLADE] = MELEE_GRIP,
}
local HT_L = {
	pistol = L_HAND, revolver = L_HAND, smg = L_LONG, ar2 = L_LONG, shotgun = { 34, 36, 38, 40, 30, 16 },
	crossbow = { 26, 28, 30, 32, 26, 12 }, rpg = { 20, 22, 24, 26, 22, 10 }, physgun = { 26, 28, 30, 32, 26, 12 },
}

local function copy(t)
	if type(t) ~= "table" then return t end
	local c = {}
	for k, v in pairs(t) do c[k] = copy(v) end
	return c
end

function WK.grip(class, ht)
	local g = CLASS_GRIP[class]
	if g then return copy(g) end
	if MELEE_HT[ht] then return copy(MELEE_GRIP) end
	if GUN_HT[ht] then return copy(gun(GUN_R, HT_L[ht])) end
	return copy({ hold = "plain", R = GUN_R, ofs = GUN_OFS })   -- G12: plain uses the fist grip GUN_R, no pose
end

return WK
