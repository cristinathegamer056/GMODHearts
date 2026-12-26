-- KH2's skateboard, both realms: who rides, who may get on, what the Move hook gives to and takes from core/board.lua (the rules: core/board.lua;
-- the server's half: sv_board.lua; what one sees: cl_board.lua). Switch kh2sora_feature_board (0): off, nobody gets on and who rides is off at once.
--   KH2Sora.BoardMode(ply) -> mode | nil       he rides: which of KH2's motions (Board.MOTION), from the networked Mode, for every player
--   KH2Sora.BoardSkin(ply) -> 0..7             his deck (Board.DECKS)
--   KH2Sora.BoardRefuse(ply) -> nil | key of Board.WHY      why he cannot get on now ; the server's word counts
--   KH2Sora.BoardBan(ply) -> nil | "off" | "duel" | "fight"      nobody is on it with one of these: asked for every step he rides, by both sides, so a duel or a boss's ring takes him off by itself
--   KH2Sora.BoardOffer(ply) -> nil | "hop", ent | "grind", rail id     KH2's reaction command there is for him where he stands
--   KH2Sora.BoardRails() -> { [id] = { points on the map, u } }       KH2's rails of the areas of Twilight Town that stand (their ground tables' `rails`, `rail_at`; .at = its boxes) ; id = the area's number x 100 + its place
--   KH2Sora.BoardEnts                          the boards that lie about (entities/kh2sora_board.lua puts them in)
-- For sh_move.lua: BoardRides(mode number), BoardInput (before a step), BoardAfter (after it), BoardDrop (what is asked for is dropped)
-- NetworkVars (core/netvars.lua): BoardQ is the server's, BoardA / B / C are the step's (predicted). Log (kh2sora_debug_move 1): "BOARD on|off ply= why=", "BOARD trick mode=", "BOARD rail id= s="
KH2Sora = KH2Sora or {}
local Board = include("kh2sora/core/board.lua")
local Pack = include("kh2sora/core/loco_pack.lua")
local M = include("kh2sora/core/movemath.lua")
local Units = include("kh2sora/core/units.lua")
local Params = include("kh2sora/core/params.lua")
assert(Board and Pack and M and Units and Params, "kh2sora: a core file of sh_board.lua did not load")
KH2Sora.Board = Board
local NV = include("kh2sora/core/netvars.lua").accessors(FindMetaTable and FindMetaTable("Entity"))
local cvOn, cvDebug = GetConVar("kh2sora_feature_board"), GetConVar("kh2sora_debug_move")
local LOW, HIGH = Pack.mode_id(Board.MODES[1]), Pack.mode_id(Board.MODES[#Board.MODES])
local STEP = Params.physStep.value

function KH2Sora.BoardOn() return cvOn ~= nil and cvOn:GetBool() end
function KH2Sora.BoardRides(mode) return mode >= LOW and mode <= HIGH end
function KH2Sora.BoardMode(ply)
	if not KH2Sora.IsSora(ply) or not ply.GetBoardA then return nil end
	local m = ply:GetMode()
	return m >= LOW and m <= HIGH and Pack.mode_name(m) or nil
end
function KH2Sora.BoardSkin(ply)
	local z = ply.GetBoardQ and ply:GetBoardQ().z or 0
	return math.floor(z + 0.5) % #Board.DECKS
end

function KH2Sora.BoardBan(ply)
	return not KH2Sora.BoardOn() and "off" or KH2Sora.InBossFight and KH2Sora.InBossFight(ply) and "fight" or KH2Sora.DuelOpp and KH2Sora.DuelOpp(ply) and "duel" or nil
end
function KH2Sora.BoardRefuse(ply)
	if not KH2Sora.BoardOn() then return "off" end
	if not KH2Sora.IsSora(ply) or not ply.GetBoardA then return "sora" end
	if not ply:Alive() or KH2Sora.DownT0 and KH2Sora.DownT0(ply) > 0 then return "dead" end
	if ply:InVehicle() then return "seat" end
	if ply:GetKS_form() ~= 0 or ply:GetKS_drive_to() ~= 0 then return "form" end
	local ban = KH2Sora.BoardBan(ply)
	if ban then return ban end
	local way = KH2Sora.EngineWay and KH2Sora.EngineWay(ply) -- (Garry's Mod's movement has him: sh_engmove.lua)
	if KH2Sora.EngineWet and KH2Sora.EngineWet(ply) or way == "water" then return "water" end
	if way then return "air" end -- a ladder, or on his way down from one
	if ply:GetMoveType() ~= MOVETYPE_WALK then return "fly" end
	if KH2Sora.EngineMoves and KH2Sora.EngineMoves(ply) then return "busy" end -- (a prop under GMod's "Drive")
	local st = KH2Sora.DriveState and KH2Sora.DriveState(ply)
	if not st or KH2Sora.BossHeld and KH2Sora.BossHeld(ply) > 0 or KH2Sora.TownPassing and KH2Sora.TownPassing(ply) then return "busy" end
	return not st.grounded and "air" or not st.cmd and "busy" or nil
end

-- ---------------------------------------------------------------- the rails of the town
local kept, word, looked = {}, nil, nil
function KH2Sora.BoardRails()
	local Town = KH2Sora.Town
	if not Town or not KH2Sora.TownArea or not KH2Sora.TownEnts or next(KH2Sora.TownEnts) == nil then
		if word then kept, word = {}, nil end
		return kept
	end
	if word and looked and math.abs(CurTime() - looked) < 0.25 then return kept end -- (asked several times a step on a rail; what stands changes seldom)
	looked = CurTime()
	local now = {}
	for n = 1, #Town.AREAS do
		local _, key, base = KH2Sora.TownArea(n)
		if key then now[#now + 1] = { n, key, base } end
	end
	local w = {}
	for i, a in ipairs(now) do w[i] = a[1] .. a[2] .. tostring(a[3]) end
	w = table.concat(w, " ")
	if w == word then return kept end
	local out, whole = {}, true
	for _, a in ipairs(now) do
		local t, why = KH2Sora.TownTable(a[2])
		if not t and why == "pending" then whole = false end
		if t and t.rails and Board.check(t) then
			for i, r in ipairs(t.rails) do
				local p = {}
				for k, v in ipairs(r) do p[k] = { v[1] + a[3].x, v[2] + a[3].y, v[3] + a[3].z } end
				p.at = {}
				for k, b in ipairs(t.rail_at[i]) do p.at[k] = { b[1] + a[3].x, b[2] + a[3].y, b[3] + a[3].z, b[4], b[5], b[6], b[7] } end
				out[a[1] * 100 + i] = p
			end
		end
	end
	kept, word = out, whole and w or nil
	return kept
end
local function rail(ply, pos, yaw) -- yaw: core/loco.lua's
	if KH2Sora.TownPlain and KH2Sora.TownPlain(ply) then return nil end -- (his PC has not this ground, so neither its rails)
	local fx, fy = M.to_gmod({ x = math.sin(yaw), y = 0, z = math.cos(yaw) })
	return Board.near(KH2Sora.BoardRails(), pos.x, pos.y, pos.z, fx, fy)
end
-- where he gets onto it: a rail's end may lie so close to a wall that his hull (Garry's Mod's is wider than Sora) has no room there. Then the first place farther on that has
-- some and to which nothing bars the way, FARTHER at most and before the end where he jumps off (ours) ; none: no Grind
local FARTHER, STRIDE = Board.RAIL.near, 10 -- cm
local function onto(ply, r, pos)
	local w = KH2Sora.BoardRails()[r.id]
	for d = 0, FARTHER, STRIDE do
		local s = r.s + d * r.dir
		local x, y, z, _, _, _, len = Board.at(w, s)
		if d > 0 and (r.dir == 1 and len - s or s) <= Board.RAIL.last then return nil end
		local p = KH2Sora.BoardRoom(ply, Vector(x, y, z))
		if p and KH2Sora.BoardWay(ply, pos, p) then
			r.s = s
			return r
		end
	end
end
local function track(id, s)
	local r = KH2Sora.BoardRails()[id]
	if not r then return nil end
	local x, y, z, tx, ty, tz, len = Board.at(r, s)
	local p, t = M.from_gmod(x, y, z), M.from_gmod(tx, ty, tz)
	local l = math.sqrt(t.x * t.x + t.y * t.y + t.z * t.z)
	return p.x, p.y, p.z, t.x / l, t.z / l, t.y / l, len
end

-- the rail under him where he is drawn (at: his place) -> how far he is over it, u ; its way up, as a floor's normal x, y, z | nil: on none. His hull is lifted over whatever stands up
-- beside the line (sh_move.lua CV.OnRail), most of all on a sloping one: the picture is on the line
function KH2Sora.BoardOver(ply, at)
	local A, B = ply:GetBoardA(), ply:GetBoardB()
	local r = A.y >= 3.5 and KH2Sora.BoardRails()[math.floor(B.x + 0.5)]
	if not r then return nil end
	local x, y, z, tx, ty, tz = Board.at(r, B.y)
	local flat = tx * tx + ty * ty
	if flat < 0.05 then return at.z - z, 0, 0, 1 end -- (an upright one: KH2 has none)
	x, y, z, tx, ty, tz = Board.at(r, B.y + Units.u_to_khcm(((at.x - x) * tx + (at.y - y) * ty) / flat)) -- (he is drawn a tick or two behind)
	local l = math.sqrt(tx * tx + ty * ty)
	return at.z - z, -tx / l * tz, -ty / l * tz, l
end

-- ---------------------------------------------------------------- the reaction commands
KH2Sora.BoardEnts = KH2Sora.BoardEnts or setmetatable({}, { __mode = "k" })
function KH2Sora.BoardHopAt(e, pos, slack) -- "Hop On" from there: core/board.lua Board.hop, the same on both sides
	local p = e:GetPos()
	return Board.hop(math.sqrt((p.x - pos.x) ^ 2 + (p.y - pos.y) ^ 2), pos.z - p.z, slack)
end
function KH2Sora.BoardBeside(pos) -- the nearest board he may hop on from there
	local best, near = nil, math.huge
	for e in pairs(KH2Sora.BoardEnts) do
		if IsValid(e) and not e:GetNoDraw() then
			local n = KH2Sora.BoardHopAt(e, pos)
			if n and n < near then best, near = e, n end
		end
	end
	return best
end
local ASK, asked = 0.1, setmetatable({}, { __mode = "k" }) -- s: the prompt asks every picture, and a barred way is many traces ; player -> { when, rail, side, an answer }
function KH2Sora.BoardOffer(ply)
	if not KH2Sora.BoardOn() then return nil end
	local mode = KH2Sora.BoardMode(ply)
	if mode then
		if Board.MOTION[mode].at == "rail" or ply:GetModeGFR() + STEP < Board.MOTION[mode].free then return nil end -- (his next step would not take it yet)
		local pos = ply:GetStepPos()
		local r = rail(ply, pos, M.cam_yaw(ply:GetYaw()))
		if not r then return nil end
		local a, now = asked[ply], CurTime()
		if not a or math.abs(now - a[1]) >= ASK or a[2] ~= r.id or a[3] ~= r.dir then
			a = { now, r.id, r.dir, onto(ply, r, pos) ~= nil }
			asked[ply] = a
		end
		if a[4] then return "grind", r.id end
		return nil
	end
	if next(KH2Sora.BoardEnts) == nil or not KH2Sora.IsSora(ply) or not ply:Alive() or ply:InVehicle() or ply:GetMoveType() == MOVETYPE_NOCLIP then return nil end
	local e = KH2Sora.BoardBeside(ply:GetPos())
	local st = e and KH2Sora.DriveState and KH2Sora.DriveState(ply)
	if st and st.grounded then return "hop", e end -- (KH2 offers it on the ground only)
end

-- ---------------------------------------------------------------- the Move hook's
-- pos, prev = where he stands and where the last step began ; cl = the hook's latches. Nothing at all happens for one who neither rides nor has asked
function KH2Sora.BoardInput(ply, input, s, cl, world, pos, prev)
	local rides = Board.is(s.mode)
	local A, Q = NV.GetBoardA(ply), NV.GetBoardQ(ply)
	if not rides and Q.x == A.x then return end
	s.board = s.board or Board.unpack(A, NV.GetBoardB(ply), NV.GetBoardC(ply))
	local b = { on = KH2Sora.BoardBan(ply) == nil, q = { seq = math.floor(Q.x + 0.5), req = math.floor(Q.y + 0.5) } }
	input.board = b
	if not rides then return end
	b.attack, b.square, b.grind = cl.atk, input.roll_pressed, cl.rc
	cl.atk, cl.rc = false, false
	local d = M.from_gmod(pos.x - prev.x, pos.y - prev.y, 0)
	world.mx, world.mz = d.x / STEP, d.z / STEP
	world.moved = math.sqrt(world.mx * world.mx + world.mz * world.mz)
	world.pos = M.from_gmod(pos.x, pos.y, pos.z)
	if b.grind or s.board.rail ~= 0 then
		local r = b.grind and Board.MOTION[s.mode].at ~= "rail" and rail(ply, pos, s.yaw)
		world.rail = r and onto(ply, r, pos) or nil
		world.track = track
	end
end
function KH2Sora.BoardAfter(ply, s, pos)
	local A, B, C = Board.pack(s.board)
	NV.SetBoardA(ply, Vector(A.x, A.y, A.z)) NV.SetBoardB(ply, Vector(B.x, B.y, B.z)) NV.SetBoardC(ply, Vector(C.x, C.y, C.z))
	local ev = s.ev
	if cvDebug and cvDebug:GetBool() and (SERVER or IsFirstTimePredicted()) then
		local tag, id = SERVER and "BOARD" or "BOARD pred", ply:EntIndex()
		if ev.board_on then KH2Sora.Log("%s on ply=%d skin=%d", tag, id, KH2Sora.BoardSkin(ply)) end
		if ev.board_off then KH2Sora.Log("%s off ply=%d why=%s", tag, id, ev.board_off) end
		if ev.board_refused then KH2Sora.Log("%s refused ply=%d why=%s", tag, id, ev.board_refused) end
		if ev.board_trick then KH2Sora.Log("%s trick ply=%d mode=%s", tag, id, ev.board_trick) end
		if ev.board_rail then KH2Sora.Log("%s rail ply=%d id=%d s=%.0f", tag, id, ev.board_rail, s.board.s) end
		if ev.board_rail_end then KH2Sora.Log("%s rail end ply=%d why=%s s=%.0f", tag, id, ev.board_rail_end, s.board.s) end
	end
	if SERVER and KH2Sora.BoardStep and (ev.board_on or ev.board_off or ev.board_refused) then KH2Sora.BoardStep(ply, s, pos) end
end
function KH2Sora.BoardDrop(ply)
	local A, Q = NV.GetBoardA(ply), NV.GetBoardQ(ply)
	if A.x ~= Q.x then NV.SetBoardA(ply, Vector(Q.x, 0, 0)) end
end
