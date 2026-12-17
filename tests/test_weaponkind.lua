-- Tests for core/weaponkind.lua: which GMod weapons Sora holds how (weapons plan task 3; G6, G12, G13).
local check = require("lib.check")
local WK = require("kh2sora.core.weaponkind")

local function fixed(v) return function() return v end end

check.run("kind: crowbar / stunstick / fists are melee", function()
	check.eq(WK.kind("weapon_crowbar", "melee", {}), "melee")
	check.eq(WK.kind("weapon_stunstick", "melee", {}), "melee")
	check.eq(WK.kind("weapon_fists", "fist", {}), "melee")
end)

check.run("melee damage: crowbar 10 CLUB, stunstick 40 SHOCK, fists rnd(8, 12)", function()
	local d, t = WK.melee_damage("weapon_crowbar", {}, fixed(0))
	check.eq(d, 10) check.eq(t, "DMG_CLUB")
	d, t = WK.melee_damage("weapon_stunstick", {}, fixed(0))
	check.eq(d, 40) check.eq(t, "DMG_SHOCK")
	local a, b
	d, t = WK.melee_damage("weapon_fists", {}, function(x, y) a, b = x, y return 9 end)
	check.eq(a, 8) check.eq(b, 12) check.eq(d, 9) check.eq(t, "DMG_CLUB")
	d = WK.melee_damage("weapon_fists", { hit_damage = { 5, 6 } }, function(x, y) a, b = x, y return 5 end)
	check.eq(a, 5) check.eq(b, 6)
end)

check.run("a SWEP with a melee hold type and a Primary.Damage is melee with that damage", function()
	local info = { primary_damage = 25 }
	check.eq(WK.kind("weapon_x", "melee", info), "melee")
	local d, t = WK.melee_damage("weapon_x", info, fixed(0))
	check.eq(d, 25) check.eq(t, "DMG_CLUB")
	d, t = WK.melee_damage("weapon_x", { primary_damage = 25, primary_damagetype = 4 }, fixed(0))
	check.eq(t, 4)
end)

check.run("a melee hold type without damage is melee_hold (keeps its own attack, never 0 damage)", function()
	check.eq(WK.kind("weapon_knifey", "knife", {}), "melee_hold")
	check.eq(WK.kind("weapon_knifey", "knife", nil), "melee_hold")
	check.eq(WK.kind("weapon_sword", "melee2", { primary_damage = 0 }), "melee_hold")
end)

check.run("sticky (final review m11): the same gun dropping to a plain hold type stays a gun with its gun hold type", function()
	local k, h = WK.sticky("gun", "pistol", true, "plain", "passive", 2)
	check.eq(k, "gun") check.eq(h, "pistol")
	k, h = WK.sticky("gun", "pistol", true, "gun", "pistol", 2)
	check.eq(k, "gun") check.eq(h, "pistol")
	k, h = WK.sticky("gun", "pistol", false, "plain", "normal", 2) -- another weapon: no hold
	check.eq(k, "plain") check.eq(h, "normal")
	k, h = WK.sticky(nil, nil, false, "plain", "normal", nil) -- a plain weapon from the start
	check.eq(k, "plain") check.eq(h, "normal")
	k, h = WK.sticky("plain", "normal", true, "gun", "smg", nil) -- plain -> gun is taken at once
	check.eq(k, "gun") check.eq(h, "smg")
	k, h = WK.sticky("gun", "ar2", true, "melee_hold", "melee", 2) -- only gun -> plain is held
	check.eq(k, "melee_hold") check.eq(h, "melee")
end)

check.run("sticky (re-review m11): held only after the gun reading has lasted WK.STICK_AFTER (about 1 s)", function()
	check.eq(WK.STICK_AFTER, 1)
	local k, h = WK.sticky("gun", "pistol", true, "plain", "normal", 0) -- the very first read was a gun
	check.eq(k, "plain") check.eq(h, "normal")
	k, h = WK.sticky("gun", "pistol", true, "plain", "normal", 0.99)
	check.eq(k, "plain") check.eq(h, "normal")
	k, h = WK.sticky("gun", "pistol", true, "plain", "passive", 1.0)
	check.eq(k, "gun") check.eq(h, "pistol")
	k, h = WK.sticky("gun", "pistol", true, "plain", "passive", nil) -- age unknown: no hold
	check.eq(k, "plain") check.eq(h, "passive")
end)

check.run("gun_since (re-review m11): when the current gun stretch of this weapon began", function()
	check.eq(WK.gun_since(nil, nil, false, "gun", 10), 10)          -- first read is a gun
	check.eq(WK.gun_since("gun", 10, true, "gun", 12), 10)          -- still a gun: kept
	check.eq(WK.gun_since("gun", 10, true, "plain", 12), nil)       -- the reading was taken as plain: ends
	check.eq(WK.gun_since("gun", 10, false, "gun", 12), 12)         -- another weapon: new stretch
	check.eq(WK.gun_since("plain", nil, true, "gun", 13), 13)       -- plain -> gun: starts now
	check.eq(WK.gun_since(nil, nil, false, "melee", 13), nil)
end)

check.run("plain: normal / unknown / nil hold types", function()
	check.eq(WK.kind("weapon_x", "normal", {}), "plain")
	check.eq(WK.kind("weapon_x", "weird", {}), "plain")
	check.eq(WK.kind("weapon_x", nil, {}), "plain")
end)

check.run("gun and keyblade", function()
	check.eq(WK.kind("weapon_smg1", "smg", {}), "gun")
	for _, ht in ipairs({ "pistol", "revolver", "ar2", "shotgun", "rpg", "crossbow", "physgun", "camera", "grenade", "slam", "duel" }) do
		check.eq(WK.kind("weapon_x", ht, {}), "gun", ht)
	end
	check.eq(WK.kind("weapon_kh2_keyblade", "melee2", {}), "keyblade")
	check.eq(WK.kind("weapon_kh2_keyblade", nil, nil), "keyblade")
end)

check.run("acts", function()
	check.eq(WK.acts("pistol").idle, "ACT_HL2MP_IDLE_REVOLVER")
	check.eq(WK.acts("revolver").idle, "ACT_HL2MP_IDLE_REVOLVER")
	local a = WK.acts("smg")
	check.eq(a.idle, "ACT_HL2MP_IDLE_SMG1") check.eq(a.walk, "ACT_HL2MP_WALK_SMG1") check.eq(a.run, "ACT_HL2MP_RUN_SMG1")
	check.eq(a.attack, "ACT_HL2MP_GESTURE_RANGE_ATTACK_SMG1") check.eq(a.reload, "ACT_HL2MP_GESTURE_RELOAD_SMG1")
	check.eq(WK.acts("weird"), nil) check.eq(WK.acts(nil), nil)
end)

check.run("two_handed", function()
	for _, ht in ipairs({ "smg", "ar2", "shotgun", "crossbow", "rpg", "physgun", "pistol", "revolver", "duel" }) do
		check.eq(WK.two_handed(ht), true, ht)
	end
	check.eq(WK.two_handed("melee"), false) check.eq(WK.two_handed(nil), false)
end)

check.run("steered (W3)", function()
	check.eq(WK.steered("pistol", "weapon_pistol"), "bullet")
	check.eq(WK.steered("smg", "weapon_smg1"), "bullet")
	check.eq(WK.steered("shotgun", "weapon_shotgun"), "bullet")
	check.eq(WK.steered("crossbow", "weapon_crossbow"), "bolt")
	check.eq(WK.steered("rpg", "weapon_rpg"), nil)
	check.eq(WK.steered("physgun", "weapon_physgun"), nil)
	check.eq(WK.steered("camera", "gmod_camera"), nil)
	check.eq(WK.steered("revolver", "gmod_tool"), nil)   -- never steered
end)

check.run("grip: smg1 / ar2 keep the pull, no foregrip cut (T7 follow-up: left fist on GMod's), closed left fingers", function()
	local g = WK.grip("weapon_smg1", "smg")
	check.eq(g.hold, "gun") check.eq(g.fg, nil) check.eq(g.pull, 4)
	check.eq(#g.R, 6) check.eq(#g.L, 6) check.eq(g.ofs[1], -1.5)
	check.eq(g.L[2] >= 50, true) -- middle finger closed round the magazine
	g = WK.grip("weapon_ar2", "ar2")
	check.eq(g.fg, nil) check.eq(g.pull, 6) check.eq(g.L[2] >= 50, true)
	g = WK.grip("weapon_other_smg", "smg")
	check.eq(g.fg, nil) check.eq(g.pull, nil) check.eq(g.hold, "gun") check.eq(#g.L, 6)
end)

check.run("grip: per class, hold type fallback, plain, keyblade, melee", function()
	check.eq(WK.grip("weapon_physcannon", "physgun").R[1], WK.grip("weapon_physgun", "physgun").R[1])
	check.eq(WK.grip("weapon_physgun", "physgun").R[1], 30)
	check.eq(WK.grip("weapon_357", "revolver").L[1], 45) -- T7 follow-up: cup closed over the right fingers
	check.eq(WK.grip("gmod_tool", "revolver").L[1], 45) -- T7 follow-up: the toolgun cups like the pistol
	check.eq(WK.grip("gmod_tool", "revolver").hold, "gun")
	check.eq(WK.grip("weapon_crowbar", "melee").hold, "keyblade")
	check.eq(WK.grip("weapon_kh2_keyblade", "melee2").hold, "keyblade")
	local p = WK.grip("weapon_x", "normal")
	check.eq(p.hold, "plain") check.eq(p.R[1], 6) check.eq(p.L, nil)
	check.eq(WK.grip("weapon_x", nil).hold, "plain")
	-- a fresh table each call: callers may not corrupt the data
	local a = WK.grip("weapon_smg1", "smg") a.R[1] = 99 a.ofs[1] = 99
	check.eq(WK.grip("weapon_smg1", "smg").R[1], 6) check.eq(WK.grip("weapon_smg1", "smg").ofs[1], -1.5)
end)

check.run("grip: every melee kind has no finger curl and no gun offset; guns keep GUN_R and (-1.5, 0, 0)", function()
	for _, c in ipairs({ { "weapon_crowbar", "melee" }, { "weapon_stunstick", "melee" }, { "weapon_fists", "fist" },
		{ "weapon_x", "melee" }, { "weapon_x", "melee2" }, { "weapon_x", "knife" }, { "weapon_x", "fist" },
		{ "weapon_kh2_keyblade", "normal" } }) do
		local g = WK.grip(c[1], c[2])
		check.eq(g.R, nil, c[1] .. "/" .. c[2]) check.eq(g.L, nil) check.eq(g.hold, "keyblade")
		check.eq(g.ofs[1], 0) check.eq(g.ofs[2], 0) check.eq(g.ofs[3], 0)
	end
	for _, c in ipairs({ { "weapon_smg1", "smg" }, { "weapon_pistol", "pistol" }, { "weapon_x", "shotgun" }, { "gmod_tool", "revolver" } }) do
		local g = WK.grip(c[1], c[2])
		check.eq(g.R[1], 6) check.eq(g.R[2], 36) check.eq(g.ofs[1], -1.5)
	end
end)

check.run("length / sphere_scale with an unknown OBB fall back to the Keyblade length", function()
	check.eq(WK.length("weapon_x", nil), 33.5)
	check.eq(WK.sphere_scale(nil), 1)
	check.eq(WK.sphere_scale(WK.length("weapon_x", nil)), 1)
end)

check.run("sounds: PUBLIC HL2 names, SWEP fields", function()
	local s, h = WK.sounds("weapon_crowbar", {})
	check.eq(s, "Weapon_Crowbar.Single") check.eq(h, "Weapon_Crowbar.Melee_Hit")
	s, h = WK.sounds("weapon_stunstick", {})
	check.eq(s, "Weapon_StunStick.Swing") check.eq(h, "Weapon_StunStick.Melee_Hit")
	s, h = WK.sounds("weapon_x", { swing_sound = "a.wav", hit_sound = "b.wav" })
	check.eq(s, "a.wav") check.eq(h, "b.wav")
	s, h = WK.sounds("weapon_x", { primary_sound = "p.wav" })
	check.eq(s, "p.wav") check.eq(h, nil)
	s, h = WK.sounds("weapon_x", {})
	check.eq(s, nil) check.eq(h, nil)
end)

check.run("length and sphere_scale (G6)", function()
	check.eq(WK.length("weapon_fists", 30), 8)
	check.eq(WK.length("weapon_crowbar", 23), 23)
	check.near(WK.sphere_scale(23), 0.687, 0.001)
	check.eq(WK.sphere_scale(5), 0.25)
	check.eq(WK.sphere_scale(80), 1.5)
	check.eq(WK.sphere_scale(33.5), 1)
end)

check.run("remap_data (pre-flip I2): the client follows the SERVER's gen/combat.lua, so both realms remap alike", function()
	check.eq(WK.remap_data(true, true, false), true, "server: its own data")
	check.eq(WK.remap_data(true, false, true), false, "server without data: no remap")
	check.eq(WK.remap_data(false, false, true), true, "client without the file, server with it: remap (no PrimaryAttack mispredict)")
	check.eq(WK.remap_data(false, true, false), false, "client with the file, server without: no remap")
	check.eq(WK.remap_data(false, true, nil), false, "server flag not arrived yet")
end)

check.run("test_remap_gating", function()
	-- weapons task 8 fix 1: IN_ATTACK -> IN_BULLRUSH only when the KH2 combo can run
	check.eq(WK.remap("melee", true, true, false), true)
	check.eq(WK.remap("melee", false, true, false), false, "combat off")
	check.eq(WK.remap("melee", true, false, false), false, "no gen/combat.lua")
	check.eq(WK.remap("melee", true, true, true), false, "noclip / ladder / water / vehicle / dead")
	check.eq(WK.remap("melee_hold", true, true, false), false)
	check.eq(WK.remap("keyblade", true, true, false), false, "the Keyblade keeps IN_ATTACK")
	check.eq(WK.remap("gun", true, true, false), false)
	check.eq(WK.remap(nil, true, true, false), false)
end)

-- weapons task 10 (Review Focus 3): the lock steer and the crosshair (parallax) direction, pure
local function len(v) return math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]) end

check.run("steer_dir: unit vector from src to the lock centre", function()
	local d = WK.steer_dir({ 0, 0, 64 }, { 300, 300, 40 }, { 1, 0, 0 })
	check.near(len(d), 1, 1e-9)
	local l = math.sqrt(300 * 300 + 300 * 300 + 24 * 24)
	check.near(d[1], 300 / l, 1e-9)
	check.near(d[2], 300 / l, 1e-9)
	check.near(d[3], -24 / l, 1e-9)
end)

check.run("steer_dir: centre == src keeps the old dir (a copy)", function()
	local old = { 0, 1, 0 }
	local d = WK.steer_dir({ 5, 5, 5 }, { 5, 5, 5 }, old)
	check.eq(d[1], 0)
	check.eq(d[2], 1)
	check.eq(d[3], 0)
	check.eq(d ~= old, true, "a fresh table")
	local n = WK.steer_dir({ 5, 5, 5 }, { 5, 5, 5 + 1e-9 }, old)
	check.eq(n[2], 1, "a zero-length line counts as the same point")
end)

check.run("parallax_dir: unit and toward the hit", function()
	local d = WK.parallax_dir({ 10, 0, 60 }, { 10, 500, 60 })
	check.near(len(d), 1, 1e-9)
	check.near(d[2], 1, 1e-9)
	local e = WK.parallax_dir({ 0, 0, 0 }, { 3, 4, 12 })
	check.near(len(e), 1, 1e-9)
	check.near(e[1], 3 / 13, 1e-9)
	check.near(e[3], 12 / 13, 1e-9)
	check.eq(WK.parallax_dir({ 1, 1, 1 }, { 1, 1, 1 }), nil, "no direction to a point at src")
end)

check.run("KEYBLADE_LEN (task-8 review minor 1): exported, the Keyblade's own scale is 1", function()
	check.eq(WK.KEYBLADE_LEN, 33.5)
	check.eq(WK.sphere_scale(WK.KEYBLADE_LEN), 1)
	check.eq(WK.length("weapon_x", nil), WK.KEYBLADE_LEN)
end)
