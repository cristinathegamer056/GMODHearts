-- KH2's Keyblade-on-wall event (FX plan task 6). Pure: no GMod globals. Under GMod: local WallHit = include("kh2sora/core/wallhit.lua").
--
-- EXE: an attack's BG test runs only when its atkp has Flags bit 0 (BG Hit), once per attack; the blade's line
-- cast against the world (grip -> tip) hits -> EXE (the spark "hit_guard", element 3 of W_EX010, + se500 #10) and
-- the owner's EXE: the rebound (A320 on the ground / A350 in the air, push 50). One event.
-- DATA 00battle atkp: only ids 126 (A300), 128 (A302 first hit) and 131 (A330) have BG Hit; 127, 129, 147 and every
-- finisher pass through walls.
--
--   WallHit.check(row, gfr, win, done) -> bool   true when the atkp row has BG Hit, gfr is inside the hit window (start <=
--       gfr < end, as Blade.window: win.over, else win.stop) and `done` (the caller's once-per-attack latch) is not set. The CALLER traces and latches.
--   WallHit.start(Loco, s, on) -> bool           on = kh2sora_feature_fx: starts the rebound (Loco.wall) in Sora's state s;
--       false when off or he is not in a swing.
local WallHit = {}

local FLAG_BG_HIT = 1
-- WallHit.is_wall(tr, feet_z, step, grounded, marked) -> bool, why  (grounded == false = airborne: no step rule)   tr = the blade line's trace (Hit, StartSolid, HitNormal.z, HitPos.z; GMod
--   units, z up), feet_z = Sora's origin z, step = his step height. KH2 (fx final review I4): the attack's BG line cast
--   (EXE) collects BG polygons with EXE in mode 4, which keeps only polygons
--   whose collision attribute has bit 0x80 (EXE): the map marks which faces a weapon can hit. GMod maps have no such flag,
--   so: a face steeper than walkable (|n.z| < WALL_NZ) whose contact lies at least a step above his feet (GUESS: floors,
--   ramps, displacement hills, ceilings and stair risers are not marked in KH2's maps as far as play shows).
--   marked = true: the face is one KH2 itself marks so (Twilight Town's own attack walls): it counts whatever way it looks, a floor or a stair too.
--   why = "no_hit" | "start_solid" | "floor" | "step" | nil.
local WALL_NZ = 0.7 -- GUESS: Source's walkable-floor normal limit (PUBLIC, sv: 0.7); at or above = floor / ramp -- atkp Flags bit 0 (DATA 00battle atkp, builder params_bake.py "Flags")

function WallHit.check(row, gfr, win, done)
	if done or not row or not win or gfr == nil then
		return false
	end
	if (row.flags or 0) % 2 ~= FLAG_BG_HIT then
		return false
	end
	return gfr >= win.start and gfr < (win.over or win.stop)
end

-- master review I4: every blade of the swing. keys = the form's hand keys (Blade.set_data), WallHit.BASE = base Sora's one
-- blade (no key); rows = the same form's atkp rows (nil: none); window = Blade.window. Calls fn(gfr, win, key) for every GFR
-- f0 + 1 .. f1 a BG Hit window holds, in GFR order, right hand first; stops (-> true) when fn returns true.
WallHit.BASE = { false }
function WallHit.each(name, f0, f1, keys, rows, window, fn)
	for g = f0 + 1, f1 do
		for _, k in ipairs(keys) do
			local key = k or nil
			local win = window(name, g, key)
			if WallHit.check(win and rows and rows[win.atkp], g, win, false) and fn(g, win, key) then return true end
		end
	end
	return false
end

function WallHit.is_wall(tr, feet_z, step, grounded, marked)
	if not tr or not tr.Hit then
		return false, "no_hit"
	end
	if tr.StartSolid then
		return false, "start_solid"
	end
	if marked then
		return true
	end
	local nz = tr.HitNormal and tr.HitNormal.z or 0
	if nz >= WALL_NZ or nz <= -WALL_NZ then
		return false, "floor"
	end
	-- fxfix N1: the step rule is for a grounded Sora (stair risers); in the air a low wall still counts
	if grounded ~= false and tr.HitPos and feet_z and step and tr.HitPos.z - feet_z < step then
		return false, "step"
	end
	return true
end

function WallHit.start(Loco, s, on, y)
	if not on then
		return false
	end
	return Loco.wall(s, y)
end

return WallHit
