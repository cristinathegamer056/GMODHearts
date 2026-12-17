-- A server SetPos of a Sora must never be lost (map teleport, an admin's goto, another addon). When none of his commands runs in that
-- tick (late packets), the engine's physics step can put him back on his old place: his physics shadow still aims there until his
-- next command. Measured in all 3-copy logs (2026-12-15): 64 of 529 such SetPos lost, 0 of 3428 with a command in the tick.
-- So: a place somebody gave him outside his commands is kept until his next command, and set again after a step that undid it.
-- The frame: Tick hook, his commands, entity Thinks, physics step, entity I/O events (the input below), snapshot.
-- Any move that is not back to his old place (a lift, a push) is left alone. Log: "SETPOS kept ply= tc= at= old=", once each.
local MOVED = 4 -- u: less is no teleport (sh_move.lua DRAW_JUMP; the mover does not take it either)

local function far(a, b)
	local x, y, z = a.x - b.x, a.y - b.y, a.z - b.z
	return x * x + y * y + z * z > MOVED * MOVED
end
local function ours(ply)
	return KH2Sora.IsSora(ply) and ply:Alive() and ply:GetMoveType() == MOVETYPE_WALK and not ply:InVehicle() and not IsValid(ply:GetParent())
end

-- his place now, before the physics step: did somebody move him since the last look?
local function look(ply)
	if not ours(ply) then ply.kh2soraSetAt = nil return end
	local s = ply.kh2soraSetAt
	local o = ply:GetPos()
	if not s then ply.kh2soraSetAt = { last = o } return end
	if far(o, s.last) then -- (after his command too: from an entity's Think)
		s.old, s.new = s.old or s.last, o -- (old: his shadow's place, up to 40 u behind him in a fast move)
	end
	s.last = o
end

hook.Add("PlayerPostThink", "kh2sora_setpos", function(ply) -- his command ran: the engine aims at his place now
	local s = ply.kh2soraSetAt
	if s then s.last, s.old, s.new = ply:GetPos(), nil, nil s.own = s.last end -- own: where the engine's undo puts him
end)

-- Lua's own SetPos of a player tells us at once: an entity that thinks after ours was not seen (setpos run 2026-12-15: 34 of 98 lost).
-- The looks below stay for the map's teleports, which are no Lua. On the Player table only (GMod looks there first, then in Entity): props
-- and NPCs keep the engine's own. Put in once per map: a Lua refresh only changes what is asked (kh2soraSeen), whoever wrapped it since.
local meta, base = FindMetaTable("Player"), FindMetaTable("Entity")
local said = false
function meta.kh2soraSeen(ply)
	local ok, err = pcall(function() if ply.kh2soraSetAt then look(ply) end end)
	if not ok and not said then
		said = true
		KH2Sora.Log("SETPOS ERROR %s", tostring(err))
	end
end
if not meta.kh2soraSetPos then
	local before = rawget(meta, "SetPos") -- another addon's
	local function seen(ply, ...)
		meta.kh2soraSeen(ply)
		return ...
	end
	meta.kh2soraSetPos = function(ply, ...)
		return seen(ply, (before or base.SetPos)(ply, ...))
	end
	meta.SetPos = meta.kh2soraSetPos
end

local function after(ply)
	local s = ply.kh2soraSetAt
	if not s then return end
	if not ours(ply) then ply.kh2soraSetAt = nil return end
	local o = ply:GetPos()
	if s.new and far(o, s.new) and (not far(o, s.old) or s.own and not far(o, s.own)) then
		ply:SetPos(s.new)
		o = ply:GetPos()
		if not s.said then
			KH2Sora.Log("SETPOS kept ply=%d tc=%d at=%.1f,%.1f,%.1f old=%.1f,%.1f,%.1f", ply:EntIndex(), engine.TickCount(), o.x, o.y, o.z,
				s.old.x, s.old.y, s.old.z)
		end
		s.said = true
	elseif not s.new then
		s.said = nil
	end
	s.last = o
end

scripted_ents.Register({ Type = "point", Base = "base_point",
	Think = function(self) -- a teleport by another entity's Think (a map's)
		for _, ply in ipairs(player.GetAll()) do look(ply) end
		self:NextThink(CurTime())
		return true
	end,
	AcceptInput = function(_, name)
		if name ~= "kh2sora_setpos" then return end
		for _, ply in ipairs(player.GetAll()) do after(ply) end
		return true
	end }, "kh2sora_setpos")

local ent
hook.Add("Tick", "kh2sora_setpos", function()
	local any = false
	for _, ply in ipairs(player.GetAll()) do
		look(ply)
		any = any or ply.kh2soraSetAt ~= nil
	end
	if not any then return end
	if not IsValid(ent) then
		ent = ents.Create("kh2sora_setpos")
		if not IsValid(ent) then return end
		ent:Spawn()
		ent:NextThink(CurTime())
	end
	ent:Fire("kh2sora_setpos", "", 0)
end)
