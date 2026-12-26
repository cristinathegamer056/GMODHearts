-- The closed ways out of the Twilight Town map: whoever comes near the wall in one of them, Sora or not, reads that this way is closed
-- (town plan Task 11, D-TOWN-6; the rules: core/townexit.lua). On his own screen only, from his own build's ground table.
--   KH2Sora.TownExits(on)     true when the town's area is put up on this client, false when it goes: no hook on any other map
-- Asks KH2Sora.TownArea() -> area, key, base and KH2Sora.TownTable(key) (sh_town.lua) ten times a second, so a change of the day needs no call.
if not CLIENT then return end
local TownExit = include("kh2sora/core/townexit.lua")

local EVERY, FONT = 0.1, "kh2sora_townexit"
local st, walls, from, place = TownExit.new(), {}, nil, nil
local world, his, line = nil, {}, TownExit.LINE -- several areas (cl_townload.lua): the walls of ways that are closed for him alone
local dist, look = math.huge, 0
local fontPx

local function measure()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() or not KH2Sora.TownArea or KH2Sora.TownPlain and KH2Sora.TownPlain(ply) then return math.huge end
	if KH2Sora.ArenaSkip then return math.huge end -- (a boss fight on the glass platform: no exit to be seen)
	local p, w = ply:GetPos(), KH2Sora.TownWorld
	local n = w and KH2Sora.TownWhere(p) or nil
	local area, key, base = KH2Sora.TownArea(n)
	local t = area and KH2Sora.TownTable(key)
	if not t then return math.huge end
	if from ~= t or place ~= base or world ~= w then
		local shut, at = t.body, { base.x, base.y, base.z }
		his = {}
		if w then
			shut, his = KH2Sora.TownLoad.shut(w, n, t.body)
			his = TownExit.walls(his, at)
		end
		from, place, world, walls = t, base, w, TownExit.walls(shut, at)
	end
	local far, own = TownExit.near(walls, p.x, p.y, p.z), TownExit.near(his, p.x, p.y, p.z)
	if math.min(far, own) <= TownExit.NEAR then line = own < far and TownExit.SETUP or TownExit.LINE end
	return math.min(far, own)
end

local function paint()
	local now = CurTime()
	if now >= look or look > now + EVERY then look, dist = now + EVERY, measure() end
	local a = TownExit.step(st, dist, now)
	if a <= 0 then return end
	local px = math.max(16, math.floor(ScrH() * 30 / 1080 + 0.5))
	if fontPx ~= px then
		fontPx = px
		surface.CreateFont(FONT, { font = "Verdana", size = px, weight = 700, extended = true })
	end
	draw.SimpleTextOutlined(line, FONT, ScrW() / 2, math.floor(ScrH() * 0.22), Color(255, 255, 255, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER,
		math.max(1, math.floor(px / 15)), Color(8, 16, 48, 220 * a))
end

function KH2Sora.TownExits(on)
	if not on then return hook.Remove("HUDPaint", "kh2sora_townexit") end
	hook.Add("HUDPaint", "kh2sora_townexit", paint)
end
