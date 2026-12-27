-- The orbs a beaten Heartless or Nobody leaves (mobs T6): KH2's own rows (00battle przt), HP, MP and Drive orbs. Munny and items are left out (wish: no use here).
-- Its script says when and which row (EXE): hook "KH2Sora.MobEvent" { "prize", row }. The difficulty changes nothing.
--   KH2Sora.PrizeDrop(pos, row, by) -> made     the orbs of that row at pos (a Vector); by = the player who beat it | nil (the log only: KH2 drops them for everybody).
--       An orb whose own switch is off does not come (sv_drive.lua OrbOn)
--   KH2Sora.PrizeTake(ply, sort, big) -> what he got     once an orb (entities/kh2sora_driveorb.lua): health, MP (0 while MP Charge runs: that gets shorter), Drive
-- Rows: gen/prize.lua of this server's own build (builder/gmod/prizefx.py write_rows). A build without it: the Drive orbs of a small GMod target, one line.
-- Logs: "MOB prize row=%d made=%d by=%d" | "ORB take ply=%d hp=+%d | mp=+%d" | "MOB no gen/prize.lua .." | "MOB ERROR prize: .."
if not SERVER then return end
KH2Sora = KH2Sora or {}

local Orbs = include("kh2sora/core/orbs.lua")
local Actor = include("kh2sora/core/actor.lua")
local Damage = include("kh2sora/core/damage.lua")
assert(Orbs and Actor and Damage, "kh2sora: sv_prize.lua: a core did not load")

local cvOn, cvScale = GetConVar("kh2sora_feature_enemies"), GetConVar("kh2sora_hp_scale")

local rows -- nil: not asked yet; false: this build has none
local function table_()
	if rows == nil then
		local t = KH2Sora.GenLoad and KH2Sora.GenLoad:read("kh2sora/gen/prize.lua") or nil
		rows = t and type(t.rows) == "table" and t.rows or false
		if not rows then KH2Sora.Log("MOB no gen/prize.lua in this server's build (run Setup again): enemies leave Drive orbs only") end
	end
	return rows
end

function KH2Sora.PrizeDrop(pos, row, by)
	if not (cvOn and cvOn:GetBool()) then return 0 end
	local from, who = table_(), IsValid(by) and by:EntIndex() or 0
	if not from then
		local small, big = Orbs.drop(nil)
		return KH2Sora.OrbDrop(pos, small, big, "enemy", who)
	end
	local made = KH2Sora.OrbSpawn(pos, Orbs.prizes(from, row))
	KH2Sora.Log("MOB prize row=%d made=%d by=%d", row, made, who)
	return made
end

function KH2Sora.PrizeTake(ply, sort, big)
	if sort == Orbs.DRIVE then return KH2Sora.OrbTake(ply, big) end
	if not KH2Sora.IsSora(ply) then return 0 end
	local n = Orbs.points(big, sort)
	if sort == Orbs.MP then
		local add = KH2Sora.MPOrb(ply, n)
		KH2Sora.Log("ORB take ply=%d mp=+%d", ply:EntIndex(), add)
		return add
	end
	-- EXE: HP + n, at most the maximum
	local hp = ply:Health()
	local to = math.max(hp, math.min(ply:GetMaxHealth(), hp + math.max(1, math.floor(Damage.to_gmod(n, cvScale and cvScale:GetFloat() or 1) + 0.5))))
	if to > hp then ply:SetHealth(to) end
	KH2Sora.Log("ORB take ply=%d hp=+%d", ply:EntIndex(), to - hp)
	return to - hp
end

-- its target point; where the map lies between that and itself, the place it is met at (EXE)
local function place(ent)
	local from, to = ent:GetPos(), Actor.point_at(ent, ent:GetPos())
	local tr = util.TraceLine({ start = from + Vector(0, 0, 1), endpos = to, mask = MASK_SOLID, filter = function(e) return not Actor.is(e) end })
	return tr.Hit and not tr.StartSolid and tr.HitPos or to
end

hook.Add("KH2Sora.MobEvent", "kh2sora_prize", function(ent, _, ev)
	if ev[1] ~= "prize" then return end
	local ok, err = pcall(function()
		local f = KH2Sora.MobFight(ent)
		KH2Sora.PrizeDrop(place(ent), ev[2], f and f.killer)
	end)
	if not ok then KH2Sora.Log("MOB ERROR prize: %s", tostring(err)) end
end)
