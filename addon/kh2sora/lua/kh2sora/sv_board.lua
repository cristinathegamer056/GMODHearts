-- KH2's skateboard, server (rules core/board.lua, both realms sh_board.lua): who gets on, and the boards that lie about.
--   kh2sora_board [0|1|2]              console command of a player: 1 = under his feet where he stands, 0 = away, also in the air, 2 = the deck of his settings, only while he rides ; none = the other way round
--   kh2sora_board_hop <entity number>  KH2's "Hop On": onto that board, at its place and way
--   KH2Sora.BoardGet(ply) / BoardAway(ply) / BoardHop(ply, ent)      the same ; -> nil | the key of Board.WHY he has been told
--   KH2Sora.BoardStep(ply, s, pos)     sh_board.lua: his step got on, off, or refused it
-- A request is only written here (BoardQ); his own next step takes it, so both sides ride from the same one. A duel or a boss fight takes him off by itself (KH2Sora.BoardBan, every step).
-- Boards on the ground (entities/kh2sora_board.lua): "Get Off" and a hit leave his lying there, one for each player, for STAY s or until he has another one, dies or leaves (ours: KH2's stays);
-- anybody may take it. KH2's own of Twilight Town (`boards` of an area's ground table) stand while the area does; a taken one is back after STAY s
if not SERVER then return end
local Board = KH2Sora.Board
local Units, Params = include("kh2sora/core/units.lua"), include("kh2sora/core/params.lua")
local Actor, Costume, Character = include("kh2sora/core/actor.lua"), include("kh2sora/core/costume.lua"), include("kh2sora/core/character.lua")
local cvCostumes = GetConVar("kh2sora_feature_costumes")
local STAY, LOOK = 60, 1 -- s (ours)
local LATE, MOST = 0.03, 0.2 -- s: his press was made on his PC so long ago, and his ping ; at most (ours). KH2's rule is asked for where he stands now, less the way he runs in that time
local CLASS = "kh2sora_board"

local loose = setmetatable({}, { __mode = "k" }) -- player -> his board that lies there
local wants = setmetatable({}, { __mode = "k" }) -- player -> the board he is getting on
local parked, stood = {}, "" -- KH2's: [id] = { x, y, z, yaw, skin, ent, back }, which areas they are of

local function lay(pos, yaw, skin, owner)
	local e = ents.Create(CLASS)
	if not IsValid(e) then return nil end
	e.kh2sora_setup = true
	e.owner, e.ends = owner, owner and CurTime() + STAY or nil
	e:SetPos(pos)
	e:SetAngles(Angle(0, yaw, 0))
	e:SetSkin(skin)
	e:Spawn()
	return e
end
local function pick(ply) -- the end of one: `ply` has it under his feet now
	local e = wants[ply]
	wants[ply] = nil
	if not IsValid(e) then return end
	for _, r in pairs(parked) do if r.ent == e then r.ent, r.back = nil, CurTime() + STAY end end
	e:Remove()
end
local function leave(ply) -- nobody has it after all
	local e = wants[ply]
	wants[ply] = nil
	if IsValid(e) then e.taken = nil e:SetNoDraw(false) end
end
local function away(ply) if IsValid(loose[ply]) then loose[ply]:Remove() end loose[ply] = nil end

function KH2Sora.BoardStays(e) -- the entity asks, now and then
	if e.taken and CurTime() > e.taken then -- (his step never came: a seat, water, his death)
		for p, w in pairs(wants) do if w == e then wants[p] = nil end end
		e.taken = nil
		e:SetNoDraw(false)
	end
	if not KH2Sora.BoardOn() then return false end
	if not e.ends then return true end
	return CurTime() < e.ends and KH2Sora.IsSora(e.owner) and e.owner:Alive()
end

local function told(ply, why)
	if not ply:IsBot() then KH2Sora.Say(ply, Board.WHY[why]) end
	return why
end
local function ask(ply, req, skin)
	ply:SetBoardQ(Vector((math.floor(ply:GetBoardQ().x + 0.5) + 1) % 60000, Board.REQ[req], skin or KH2Sora.BoardSkin(ply)))
end
local function yes() return true end
local function on() return cvCostumes ~= nil and cvCostumes:GetBool() end
local function deck(ply, costumes) -- costumes: may he wear one ; (his own words, not what the others have been told: that follows up to 0.5 s later. Which costumes a build has only each PC knows)
	local who = Character.clean(ply:GetInfo("kh2sora_character"))
	local wears = costumes and Costume.shown(ply:GetInfo("kh2sora_costume"), who, yes) or "none"
	return Board.SKIN[Board.deck(ply:GetInfo("kh2sora_board_deck"), wears, who == "roxas")]
end

function KH2Sora.BoardGet(ply)
	if not KH2Sora.BoardMode(ply) then
		local why = KH2Sora.BoardRefuse(ply)
		if why then return told(ply, why) end
	end
	ask(ply, "on", deck(ply, on()))
end
function KH2Sora.BoardAway(ply)
	if KH2Sora.BoardMode(ply) then ask(ply, "off") end
end
-- where he stands on a board that lies at `at` | nil: he rides from where he is. Straight there, when nothing is in the way and there is room ; else on foot, a step's height up at a time:
-- on a slope or at a kerb his square hull is in the ground there. Beside a wall as near as he fits, at most half his width from it (so no wall can be between), and in nobody
local HALF, STEP, DEEP = 16, 18, 36 -- u (DEEP: down from a bench is no matter; KH2 offers it from 32 u over the board at most)
local function beside(ply, at)
	local mn, mx = ply:GetHull()
	local from, over = ply:GetStepPos(), Vector(0, 0, 1)
	local function hull(a, b) return util.TraceHull({ start = a, endpos = b, mins = mn, maxs = mx, mask = MASK_PLAYERSOLID, filter = KH2Sora.NotTown and KH2Sora.NotTown(ply, ply) or ply }) end
	local tr, p = hull(from + over, at + over), at
	if tr.StartSolid or tr.Hit then
		p = KH2Sora.WalkTo(ply, from, at, DEEP)
		if not p or (p - at):Length2D() > HALF or math.abs(p.z - at.z) > STEP or hull(p + over, p + over).StartSolid then return nil end
	end
	-- down onto the ground, where the engine leaves a hull: 1/32 u over it. The board lies exactly on it: there he would be in the ground, find no floor and hang (seen in the game 2026-12-25)
	local on = hull(p + over, p - Vector(0, 0, 4))
	return Vector(p.x, p.y, math.max(on.Hit and not on.StartSolid and on.HitPos.z or p.z, p.z + 1 / 32))
end
KH2Sora.BoardPlace = beside -- (tools/town/rideboard.lua asks it on KH2's own streets)

function KH2Sora.BoardHop(ply, e)
	if not IsValid(e) or e:GetClass() ~= CLASS or e.taken or KH2Sora.BoardMode(ply) then return end
	if not KH2Sora.IsSora(ply) or not ply.GetStepPos then return told(ply, "sora") end
	local at = e:GetPos()
	local ago = math.min(LATE + (ply.Ping and ply:Ping() or 0) / 1000, MOST)
	if not KH2Sora.BoardHopAt(e, ply:GetPos(), Units.khcm_to_u(Params.runSpeed.value * 60) * ago) then return end
	local why = KH2Sora.BoardRefuse(ply)
	if why then return told(ply, why) end
	leave(ply)
	wants[ply], e.taken = e, CurTime() + 1
	e:SetNoDraw(true)
	local to = beside(ply, at)
	if to then KH2Sora.MoveBy(ply, to - ply:GetStepPos()) end
	ply:SetYaw(e:GetAngles().y)
	ply:SetYawPrev(e:GetAngles().y)
	ask(ply, "hop", e:GetSkin())
end

-- what he rode on, props and lifts too (cl_board.lua's floor asks the same). Not the tram: it stands elsewhere on each PC, so the board falls to the street
local MOVES = { [MOVETYPE_VPHYSICS] = true, [MOVETYPE_PUSH] = true }
local function under(ply, pos)
	local tram = nil
	local ask = { start = pos + Vector(0, 0, 8), endpos = pos - Vector(0, 0, 8192), mask = MASK_SOLID,
		filter = KH2Sora.NotTown(ply, function(e) return e ~= tram and not (Actor.is(e) or e:IsWeapon() or e:IsRagdoll() or KH2Sora.NoTouch(e:GetCollisionGroup())) end) }
	local tr = KH2Sora.MapLine(ask, ply)
	if tr.Hit and IsValid(tr.Entity) and tr.Entity.kh2sora_towntram then
		tram, ask.but = tr.Entity, tr.Entity
		tr = KH2Sora.MapLine(ask, ply)
	end
	if tr.StartSolid then return KH2Sora.MapLine({ start = ask.start, endpos = ask.endpos }, ply) end -- (his feet are in a prop: the map alone)
	return tr
end

function KH2Sora.BoardStep(ply, s, pos)
	local ev = s.ev
	if ev.board_refused then
		leave(ply)
		told(ply, ev.board_refused)
	elseif ev.board_on then
		away(ply)
		pick(ply)
	end
	if ev.board_off == "button" or ev.board_off == "hit" then
		away(ply)
		local tr = under(ply, pos)
		if tr.Hit and not tr.StartSolid then
			local e, on = lay(tr.HitPos, ply:GetYaw(), KH2Sora.BoardSkin(ply), ply), tr.Entity
			loose[ply] = e
			if e and IsValid(on) and not on.kh2sora_townground and MOVES[on:GetMoveType()] then e:SetParent(on) end -- (it goes where that goes)
		end
	end
end

-- the host's switch for the costumes: a deck by his clothes goes with it (here, for a client hears nothing when a replicated setting changes)
cvars.AddChangeCallback("kh2sora_feature_costumes", function()
	for _, ply in ipairs(player.GetAll()) do
		local new, was = deck(ply, on()), deck(ply, not on())
		if new ~= was and KH2Sora.BoardMode(ply) and ply:GetBoardQ().x == ply:GetBoardA().x and KH2Sora.BoardSkin(ply) == was then ask(ply, "on", new) end
	end
end, "kh2sora_board")

concommand.Add("kh2sora_board", function(ply, _, args)
	if not IsValid(ply) then return end
	local want = tonumber(args[1] or "")
	if want == nil then want = KH2Sora.BoardMode(ply) and 0 or 1 end
	if want == 2 and (not KH2Sora.BoardMode(ply) or ply:GetBoardQ().x ~= ply:GetBoardA().x) then return end -- (he has got off since ; or his step has not taken the last request yet: that one counts, or a "put away" just before was lost)
	if want == 0 then KH2Sora.BoardAway(ply) else KH2Sora.BoardGet(ply) end
end, nil, "KH2's skateboard: 1 = get on, 0 = put it away, 2 = the deck of your settings while you ride, nothing = the other way round")
concommand.Add("kh2sora_board_hop", function(ply, _, args)
	local n = tonumber(args[1] or "")
	if IsValid(ply) and n and n == math.floor(n) and n > 0 then KH2Sora.BoardHop(ply, Entity(n)) end
end, nil, "KH2's Hop On: onto the board that lies in front of you (its entity number)")

-- ---------------------------------------------------------------- KH2's own in Twilight Town
local function down() for _, r in pairs(parked) do if IsValid(r.ent) then r.ent:Remove() end end parked, stood = {}, "" end
timer.Create("kh2sora_board", LOOK, 0, function()
	local Town = KH2Sora.Town
	if not KH2Sora.BoardOn() or not Town or not KH2Sora.TownEnts or next(KH2Sora.TownEnts) == nil then
		if stood ~= "" then down() end
		return
	end
	local now, list = "", {}
	for n = 1, #Town.AREAS do
		local _, key, base = KH2Sora.TownArea(n)
		if key then
			now = now .. n .. key .. " "
			list[#list + 1] = { n, key, base }
		end
	end
	if now ~= stood then
		down()
		stood = now
		for _, a in ipairs(list) do
			local t = KH2Sora.TownTable(a[2])
			for i, b in ipairs(t and t.boards and Board.check(t) and t.boards or {}) do
				parked[a[1] * 100 + i] = { pos = a[3] + Vector(b[1], b[2], b[3]), yaw = b[4], skin = Board.SKIN[b[5]], back = 0 }
			end
		end
	end
	for _, r in pairs(parked) do
		if not IsValid(r.ent) and CurTime() >= r.back then r.ent = lay(r.pos, r.yaw, r.skin) end
	end
end)
