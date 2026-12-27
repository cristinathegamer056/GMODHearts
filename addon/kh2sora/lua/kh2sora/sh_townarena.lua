-- The hidden arena of Twilight Town, both realms (rules: core/townarena.lua): its floor, and who is up there. Asleep while the floor does not stand (sv_townarena.lua puts it up).
--   KH2Sora.TownArena                        core/townarena.lua
--   KH2Sora.TownArenaFloor(ent | nil) -> ent      the floor says that it is there (nil: only asked)
--   KH2Sora.TownArenaIn(pos) -> bool         the floor stands and that place is up there. The air there is everybody's: pilots, builders. So it says nothing about a player:
--   KH2Sora.TownArenaUp(ply) -> bool         he was taken there (sv_townarena.lua) and is there
--   KH2Sora.TownArenaApart(a, b) -> bool | nil    one of the two is with the fight up there and the other is not. nil: that does not decide it (then the areas do)
local Hidden = include("kh2sora/core/townarena.lua")
assert(Hidden, "kh2sora: core/townarena.lua did not load")
KH2Sora.TownArena = Hidden

local floor = nil
function KH2Sora.TownArenaFloor(e)
	if e then floor = e end
	return IsValid(floor) and not floor:IsMarkedForDeletion() and floor or nil
end
function KH2Sora.TownArenaIn(pos) return floor ~= nil and IsValid(floor) and Hidden.inside(pos.x, pos.y, pos.z) end
local NW = "kh2sora_townup"
function KH2Sora.TownArenaUp(p)
	if not KH2Sora.TownArenaIn(p:GetPos()) then return false end
	if SERVER then return p.kh2sora_townup == true end
	return p:GetNW2Bool(NW, false)
end
if SERVER then
	function KH2Sora.TownArenaMark(p, on)
		if (p.kh2sora_townup or false) == on then return end
		p.kh2sora_townup = on
		p:SetNW2Bool(NW, on)
	end
end
local function side(e) -- nil: a thing in the air up there may be anybody's
	if e:IsPlayer() then return KH2Sora.TownArenaUp(e) end
	if not KH2Sora.TownArenaIn(e:GetPos()) then return false end
	if e.kh2sora_boss and not e.kh2sora_mob or e.kh2sora_ally then return true end
	return nil
end
function KH2Sora.TownArenaApart(a, b)
	if not floor or not IsValid(floor) then return nil end
	local x, y = side(a), side(b)
	if not x and not y then return nil end
	return x == false or y == false
end
