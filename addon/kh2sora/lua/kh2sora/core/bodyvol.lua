-- Sora's body attack volumes (abilities_b task 5; shared with ground abilities stage C): the hit shapes KH2 hangs on Sora himself,
-- not on the Keyblade (Explosion A315, Vicinity Break A319). Pure, no GMod globals. Under GMod: local BodyVol =
-- include("kh2sora/core/bodyvol.lua"). Server use only (sv_combat.lua, kh2sora_feature_abilities_b 1).
-- Data = gen/bodyvol.lua (DATA P_EX100.mset range 10 windows + P_EX100.mdlx type-6 collision rows; builder/gmod/combatdata.py
-- build_bodyvol). One source: body windows come from there only. gen/blade.lua also lists A315's two (group 19), which is no
-- Keyblade group, so core/blade.lua gives no sphere for them (tests/test_blade.lua bv_blade_no_double).
-- A window whose atkp has Power 0 gives no hit (atkp 124 / 406, GUESS: what they do is not traced; Vicinity Break's deflect is the
-- Keyblade's own 162 window, Blade.deflect). Except a Power-0 row of reaction class 5: Magnet Burst's pull (atkp 1900, DATA) lands like
-- any hit, with no damage, and the target is caught (core/react.lua; our notes).
-- Shapes: 3 = sphere, 0 = upright ellipsoid, half axes r / h / r (EXE; KH2's cylinder is 1, not used here).
-- Centre = the row's pos (at Sora's feet: bone 16384, or through a body bone's matrix), then ph straight up (EXE): the
-- baked per-GFR track has both. Units KH cm, KH axes (y up), yaw as core/blade.lua.
--   BodyVol.set_data(gen, atkp[, key])   gen nil (a build without the file) = no volumes; atkp = gen/combat.lua's rows; key = a form with
--     body hits ("anti": gen/anti_bodyvol.lua, its own atkp rows), nil = base Sora. The same key for has / step: no data = no shape
--   BodyVol.has(name[, key]) -> bool     the motion has a body window that can hit
--   BodyVol.deflect(name, g, key) -> { { atkp = id }, ... } | nil   the Power-0 Type-2 windows live at GFR g (Anti Form: atkp 455 in
--     F332 / F333), file order; no shape: KH2 turns a hit away wherever it lands on him (core/guard.lua ROWS)
--   BodyVol.parry(name, g[, key]) -> r | nil   the radius (KH cm) of a Power-0 Type-3 window's sphere live at GFR g: stage C's atkp 124
--     (Finishing Leap 24..38, Counterguard 0..20), the same row and sphere as Aerial Recovery's bubble (sv_hurt.lua)
--   BodyVol.step(name, f0, f1, pos, yaw[, key]) -> { {kind, c, r, h, win, wi, group, g} }   every live shape of GFR f0+1..f1, ascending
--     g; a window runs start <= g < end (end -1 = open; EXE: the attack dies on the first tick its range is off,
--     EXE), as core/blade.lua's (our notes). win = { start, stop, atkp, group, power, index },
--     wi = index = WI_BASE + its place in the motion's list (apart from the Keyblade's windows and the left hand's + 100, R11)
--   BodyVol.touch(s, mins, maxs) -> bool   s in GMod space (z up): the shape meets the box, edges included
--     (GUESS vs KH2's own body shapes: the target is its AABB, as for the Keyblade)
--   BodyVol.bound(s) -> radius    of a sphere around it
--   BodyVol.land(book, key, g, atk, now) -> row, n, sub | nil   core/rehit.lua for one touch at GFR g: nil while the attack's timer runs
--     on that target, else the hit is recorded and row = the SubId row to use (now: the shared clock in GFR, for
--     Rehit.land: with master3 work's a target's timer slots free only by it)
local Blade, Rehit
if include then
	Blade = include("kh2sora/core/blade.lua")
	Rehit = include("kh2sora/core/rehit.lua")
else
	Blade = require("kh2sora.core.blade")
	Rehit = require("kh2sora.core.rehit")
end

local BodyVol = { WI_BASE = 200 }
local ENTITY = 16384
local PULL = 5 -- atkp EnemyReaction 5 (ACTION_TORNADO)
local KIND = { [0] = "ellipsoid", [3] = "sphere" }

-- sets[key or ""] = one body's volumes: "" = base Sora, a form's key (anti task 6: "anti") = its own file
local guards = {} -- the same keys: motion -> the Power-0 Type-2 windows { start, stop, atkp }
local bubbles = {} -- the same keys: motion -> the Power-0 Type-3 windows { start, stop, r }
local sets = {} -- each: motion -> { { start, stop, atkp, group, power, index, shapes = { { kind, r, h, x, y, z, track } } } }

function BodyVol.set_data(gen, atkp, key)
	local wins = {}
	local gds = {}
	local bbs = {}
	sets[key or ""], guards[key or ""], bubbles[key or ""] = wins, gds, bbs
	for name, m in pairs(gen and gen.motion or {}) do
		local list, twins = {}, Rehit.twins(m.win)
		for i, w in ipairs(m.win) do
			local a = atkp and atkp[w[3]]
			local power = a and a.power or 0
			if power == 0 and a and a.type == 2 then
				gds[name] = gds[name] or {}
				table.insert(gds[name], { start = w[1], stop = w[2] < 0 and math.huge or w[2], atkp = w[3] })
			end
			if power == 0 and a and a.type == 3 then
				local row = (gen.shape[w[4]] or {})[1]
				bbs[name] = bbs[name] or {}
				table.insert(bbs[name], { start = w[1], stop = w[2] < 0 and math.huge or w[2], r = row and row.r })
			end
			if power > 0 or a and a.react == PULL then
				local win = { start = w[1], stop = w[2] < 0 and math.huge or w[2], atkp = w[3], group = w[4], power = power,
					index = BodyVol.WI_BASE + i, shapes = {}, twin = twins[i] }
				for _, r in ipairs(gen.shape[w[4]] or {}) do
					local tr = gen.track and gen.track[name] and gen.track[name][r.row]
					if KIND[r.shape] and (r.bone == ENTITY or tr) then
						win.shapes[#win.shapes + 1] = { kind = KIND[r.shape], r = r.r, h = r.shape == 3 and r.r or r.h,
							x = r.pos[1], y = r.pos[2] + r.ph, z = r.pos[3], track = r.bone ~= ENTITY and tr or nil }
					end
				end
				list[#list + 1] = win
			end
		end
		if #list > 0 then wins[name] = list end
	end
end

function BodyVol.has(name, key)
	local wins = sets[key or ""]
	return name ~= nil and wins ~= nil and wins[name] ~= nil
end

function BodyVol.deflect(name, g, key)
	local list, out = name and guards[key or ""] and guards[key or ""][name], nil
	for _, w in ipairs(list or {}) do
		if g >= w.start and g < w.stop then
			out = out or {}
			out[#out + 1] = w
		end
	end
	return out
end

function BodyVol.parry(name, g, key)
	local list = name and bubbles[key or ""] and bubbles[key or ""][name]
	for _, w in ipairs(list or {}) do
		if g >= w.start and g < w.stop then return w.r end
	end
	return nil
end

function BodyVol.step(name, f0, f1, pos, yaw, key)
	local out = {}
	local wins = sets[key or ""]
	local list = name and wins and wins[name]
	if not list then return out end
	for g = f0 + 1, f1 do
		for _, w in ipairs(list) do
			if g >= w.start and g < w.stop then
				for _, s in ipairs(w.shapes) do
					local l = s
					if s.track then
						local p = s.track[g]
						l = p and { x = p[1], y = p[2], z = p[3] }
					end
					if l then
						out[#out + 1] = { kind = s.kind, c = Blade.world_point(l, pos, yaw), r = s.r, h = s.h, win = w, wi = w.index,
							group = w.group, g = g }
					end
				end
			end
		end
	end
	return out
end

function BodyVol.touch(s, mins, maxs)
	return Blade.sphere_box(s.c, s.r, mins, maxs, s.kind == "ellipsoid" and s.h or nil)
end

function BodyVol.bound(s)
	return math.max(s.r, s.h)
end

function BodyVol.land(book, key, g, atk, now)
	local n = Rehit.can(book, key, g)
	if not n then return nil end
	local row, sub = Rehit.row(atk, n)
	Rehit.land(book, key, g, row.interval or 0, now)
	return row, n, sub
end

return BodyVol
