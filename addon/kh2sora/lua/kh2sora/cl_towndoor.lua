-- Doors of ours in Twilight Town (core/town.lua DOORS, D-TOWN-26): the word on the one he stands before. Triangle or E asks the server (kh2sora_town_door, sv_townload.lua).
--   KH2Sora.TownDoors(on)     true when several areas stand on this client, false when they go: no hook on any other map (cl_townload.lua)
-- Sora: KH2's Reaction slot (cl_reaction.lua, id town_door). Anybody else: a line in the look of cl_townexit.lua's, with his own key for Use, which the door then takes
if not CLIENT then return end
local HOOK, RC, FONT = "kh2sora_towndoor", "town_door", "kh2sora_towndoor"
local door, fontPx -- the one he stands before

local function before(me)
	local W = KH2Sora.TownWorld
	if not W or not IsValid(me) or not me:Alive() or me:InVehicle() or me:GetMoveType() ~= MOVETYPE_WALK or KH2Sora.ArenaSkip or KH2Sora.TownPlain and KH2Sora.TownPlain(me) then return nil end
	if KH2Sora.TownVeil and KH2Sora.TownVeil() > 0 or KH2Sora.DuelOpp and KH2Sora.DuelOpp(me) or KH2Sora.InBossFight and KH2Sora.InBossFight(me) then return nil end
	local p = me:GetPos()
	return KH2Sora.TownLoad.door(W, KH2Sora.TownWhere(p), p.x, p.y, p.z, true)
end
local function think()
	local me, RS = LocalPlayer(), KH2Sora.ReactionSlot
	door = before(me)
	if not RS then return end
	local was = RS.entries[RC]
	if not door or not KH2Sora.IsSora(me) then
		if was then RS.clear(RC) end
	elseif not was or was.text ~= door.press then
		RS.set(RC, { text = door.press, action = "town", keys = { use = true }, glyph = true })
	end
end
local function paint()
	if not door or KH2Sora.IsSora(LocalPlayer()) then return end
	local px = math.max(16, math.floor(ScrH() * 30 / 1080 + 0.5))
	if fontPx ~= px then
		fontPx = px
		surface.CreateFont(FONT, { font = "Verdana", size = px, weight = 700, extended = true })
	end
	draw.SimpleTextOutlined(string.upper(input.LookupBinding("+use") or "+use") .. ": " .. door.press, FONT, ScrW() / 2, math.floor(ScrH() * 0.62), Color(255, 255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER,
		math.max(1, math.floor(px / 15)), Color(8, 16, 48, 220))
end
local function bind(ply, name, pressed)
	if not pressed or not door or not name:find("+use", 1, true) or KH2Sora.IsSora(ply) then return end
	RunConsoleCommand("kh2sora_town_door")
	return true
end

function KH2Sora.TownDoors(on)
	if on then
		hook.Add("Think", HOOK, think)
		hook.Add("HUDPaint", HOOK, paint)
		hook.Add("PlayerBindPress", HOOK, bind)
		return
	end
	for _, ev in ipairs({ "Think", "HUDPaint", "PlayerBindPress" }) do hook.Remove(ev, HOOK) end
	door = nil
	if KH2Sora.ReactionSlot then KH2Sora.ReactionSlot.clear(RC) end
end
