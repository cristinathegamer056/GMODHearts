-- KH2's skateboard on this screen (numbers and names: core/board.lua; its rules: sh_board.lua, sv_board.lua).
-- Asleep until somebody rides, a board stands parked, or the settings screen asks for its picture.
--   The board under a rider has no entity: each screen draws it from the rider's own pick (KH2Sora.Anim: the same place, way, sequence and cycle; KH2: its motion is his - 101 with
--   the same origin), so it cannot lag behind his feet. Drawn right after him (PostPlayerDraw), so it is wherever he is: in the town's light, in his shadow, in the water's mirror
--   and in nobody's picture that leaves him out. In first person, where he is not drawn, alone (ours).
--   KH2Sora.BoardDrawParked(ent)             a parked or loose board: from its entity's Draw (entities/kh2sora_board.lua)
--   KH2Sora.BoardsBuilt() -> { [deck key] = bool } | nil      what this PC's build has; nil = no skateboard
--   KH2Sora.BoardPreview(w, h, x0, y0) -> drawn   the settings screen's picture of the deck he would get
--   KH2Sora.BoardFloor(ply, pick, at) -> u   sh_anim.lua, once a frame: looks for the floor under a rider ; how far he is drawn lower: on a slope the edge of his hull touches the
--                                            floor and his middle hangs over it
--   KH2Sora.BoardAngle(ply, yaw) -> Angle | nil     he and the board lie along that floor (ours, D-BOARD-1: KH2's stands level). nil: upright, as ever
--   KH2Sora.BoardRun(ply) -> cm a GFR | nil  cl_camera.lua: the run speed KH2's camera reads off its actor (+0x12C, EXE the turn behind him, EXE how closely it
--                                            follows). Pushing off writes 16 there, rolling 20 (EXE); the rest leaves it
-- Settings (this client's, saved): kh2sora_board_deck "auto" | a key of Board.DECKS (userinfo: the server gives him that board, everybody sees it) ; kh2sora_board_tilt 1 | 0
-- Sounds: gen/board.lua (KH2's bank se334): at[mode] = { { GFR, id }, .. } once each time the motion passes there, loop[mode] = the GFR from which the rolling goes on, steps[mode] = { GFR, .. }
-- his foot on the ground (DATA: footstep trigger, kind 0 = a run's: the four steps he has on foot); it fades out when he is in no such
-- motion, and stops when he is gone, dormant, dead, or the map ends. How far they carry: as the tram's (cl_towntram.lua).
-- The prompts "Hop On" and "Grind" (cl_reaction.lua id board_rc): KH2Sora.BoardOffer says when.
-- Log: "BOARD none in this build: <why>" (once) ; with kh2sora_debug_sound 1 "BOARD snd ply= mode= id="
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Board, SndTrig, Costume = include("kh2sora/core/board.lua"), include("kh2sora/core/sndtrig.lua"), include("kh2sora/core/costume.lua")
local Actor = include("kh2sora/core/actor.lua")
assert(Board and SndTrig and Costume and Actor, "kh2sora: a core file of cl_board.lua did not load")

local cvDeck = CreateClientConVar("kh2sora_board_deck", "auto", true, true,
	"your skateboard's look: auto = by your clothes, or sora, roxas (Twilight Town), he (Olympus Coliseum), al (Agrabah), ca (Port Royal), nm (Halloween Town), wi (Timeless River), tr (Space Paranoids)")
local function redeck() -- another one while he rides is under him at once ; 0.3 s after the last choice (he goes through the list ; the setting itself must be with the server first)
	timer.Create("kh2sora_board_deck", 0.3, 1, function()
		local me = LocalPlayer()
		if IsValid(me) and KH2Sora.BoardMode and KH2Sora.BoardMode(me) then RunConsoleCommand("kh2sora_board", "2") end
	end)
end
cvars.AddChangeCallback("kh2sora_board_deck", redeck, "kh2sora_board")
for _, n in ipairs({ "kh2sora_costume", "kh2sora_character" }) do -- by his clothes: other clothes, another deck
	cvars.AddChangeCallback(n, function() if string.lower(cvDeck:GetString()) == "auto" then redeck() end end, "kh2sora_board")
end
local cvTilt = CreateClientConVar("kh2sora_board_tilt", "1", true, false, "1 = riders of the skateboard lean with the ground on a hill, 0 = always level, as in Kingdom Hearts II (only on your screen)", 0, 1)
local cvs = {}
local function cv(n) -- (another file may make it after this one)
	cvs[n] = cvs[n] or GetConVar(n)
	return cvs[n]
end

local REL, MODEL = "kh2sora/gen/board.lua", "models/kh2sora/board.mdl"
local LEVEL, NEAR, FAR = 110, 560 / 2.54, 3550 / 2.54 -- dB ; u ; u: full up to NEAR from the camera, nothing at FAR (KH2's usual ones: cl_towntram.lua)
local STEP = 16 -- of KH2's footstep bank: a run's (core/sndtrig.lua step_index)
local FADE = 0.15 -- s. GUESS: KH2 ends the loop with the motion
local UP, DOWN, SINK = 10, 24, 20 -- u: the floor is looked for from so far over his feet to so far under them ; the farthest he is drawn lower (his hull is 16 u wide each way)
local STEEP = 0.7 -- the least height of a floor's normal: steeper is a wall (Source's own, and our mover's)
local EASE = 12 -- 1/s: two thirds of the way in 0.08 s. GUESS, ours

local function log(...) KH2Sora.Log(...) end
local function rides(p) return p ~= nil and Board.is(p.mode) end

-- ------------------------------------------------------------------ this PC's build
local data = nil -- its gen/board.lua | false: none
local function whole(t)
	return type(t) == "table" and type(t.decks) == "table" and type(t.sounds) == "table" and type(t.at) == "table" and type(t.loop) == "table"
end
local function get()
	if data ~= nil then return data end
	data = false
	local t = KH2Sora.GenLoad:read(REL, { mine = true, once = true })
	if not whole(t) then log("BOARD none in this build: no %s, or an older one (run Setup again)", REL) return data end
	if not KH2Sora.HasFile(MODEL) then log("BOARD none in this build: no %s (run Setup again)", MODEL) return data end
	t.trig = {}
	for mode, r in pairs(Board.MOTION) do -- in core/sndtrig.lua's shape
		local list = {}
		for i, e in ipairs(t.at[mode] or {}) do list[i] = { f = e[1], id = e[2] } end
		for _, f in ipairs(type(t.steps) == "table" and t.steps[mode] or {}) do list[#list + 1] = { f = f, step = true } end
		table.sort(list, function(a, b) return a.f < b.f end)
		t.trig[mode] = { len = r.frames, loop_from = r.loop, trig = list }
	end
	data = t
	return data
end

function KH2Sora.BoardsBuilt()
	local t = get()
	if not t then return nil end
	local o = {}
	for _, d in ipairs(Board.DECKS) do o[d[1]] = t.decks[d[1]] == true end
	return o
end
local function skinOf(n) -- a deck this build lacks: Twilight Town's
	local d = Board.DECKS[(n or 0) + 1]
	return d and data.decks[d[1]] == true and n or 0
end

-- ------------------------------------------------------------------ the model
local function make()
	local e = ClientsideModel(MODEL, RENDERGROUP_OPAQUE)
	if not IsValid(e) then return nil end
	e:SetNoDraw(true)
	return e
end
local function play(e, name, plain)
	if e.kh2sora_seq == name then return end
	e.kh2sora_seq = name
	local id = e:LookupSequence(name) or -1
	if id < 0 and plain then id = e:LookupSequence(plain) or -1 end
	if id >= 0 then e:ResetSequence(id) end
	e:SetPlaybackRate(0)
end
local function draw(e, whose, flags)
	e:InvalidateBoneCache() -- (the water's mirror and the shadows come before the picture itself: he may have been elsewhere there)
	if KH2Sora.TownLight then KH2Sora.TownLight(whose) end
	e:DrawModel(flags)
	if KH2Sora.TownUnlight then KH2Sora.TownUnlight() end
end

local riders = {} -- [player] = { ent, trig, inst, mode, seq, snd, loud, vol, seen }
local function under(ply, flags)
	local p = KH2Sora.Anim(ply)
	if not rides(p) or not get() then return end
	local s = riders[ply]
	if not s then
		s = {}
		riders[ply] = s
	end
	if not IsValid(s.ent) then s.ent = make() end
	local e = s.ent
	if not e then return end
	local yaw = p.draw_yaw or KH2Sora.DrawYaw and KH2Sora.DrawYaw(ply) or 0
	e:SetPos(KH2Sora.DrawOrigin(ply))
	e:SetAngles(KH2Sora.BoardAngle(ply, yaw) or Angle(0, yaw, 0))
	e:SetSkin(skinOf(KH2Sora.BoardSkin and KH2Sora.BoardSkin(ply) or 0))
	play(e, p.seq, p.base)
	e:SetCycle(p.cycle)
	draw(e, ply, flags)
end
hook.Add("PostPlayerDraw", "kh2sora_board", function(ply, flags)
	if KH2Sora.PartsOf == ply then return end -- (cl_parts.lua: the engine asks again for each part that hangs on him)
	if riders[ply] or rides(KH2Sora.Anim(ply)) then under(ply, flags) end
end)
-- (sky alone says nothing: a map without a 3D sky has sky = true in the main picture: cl_arena.lua mainPass)
hook.Add("PostDrawOpaqueRenderables", "kh2sora_board", function(depth, sky, sky3d)
	if depth or sky3d or sky3d == nil and sky then return end
	local me = LocalPlayer()
	if riders[me] and IsValid(me) and me:Alive() and not me:ShouldDrawLocalPlayer() then under(me) end
end)

local parked = nil -- one model for all that lie about
function KH2Sora.BoardDrawParked(ent)
	if not get() then return end
	if not IsValid(parked) then parked = make() end
	if not parked then return end
	parked:SetPos(ent:GetPos())
	parked:SetAngles(ent:GetAngles())
	parked:SetSkin(skinOf(ent:GetSkin()))
	play(parked, Board.PARKED)
	draw(parked, ent)
end

-- ------------------------------------------------------------------ on a hill
local lean = setmetatable({}, { __mode = "k" }) -- [player] = { x, y, z (the floor's normal, eased), sink, frame }
local ask = { start = Vector(), endpos = Vector(), mask = MASK_SOLID,
	filter = function(e) return not (Actor.is(e) or e:IsWeapon() or e:IsRagdoll() or KH2Sora.NoTouch and KH2Sora.NoTouch(e:GetCollisionGroup())) end }
local function floor(ply, at) -- -> its normal, how far under him
	ask.start = Vector(at.x, at.y, at.z + UP)
	ask.endpos = Vector(at.x, at.y, at.z - DOWN)
	local tr = KH2Sora.MapLine(ask, ply)
	if not tr or not tr.Hit or tr.StartSolid or tr.HitNormal.z < STEEP then return 0, 0, 1, 0 end
	return tr.HitNormal.x, tr.HitNormal.y, tr.HitNormal.z, math.max(0, math.min(SINK, at.z - tr.HitPos.z))
end
function KH2Sora.BoardFloor(ply, pick, at)
	local s, on = lean[ply], rides(pick)
	if not s and not on then return 0 end
	local rail = on and Board.MOTION[pick.mode].at == "rail" and KH2Sora.BoardOver
	if not cvTilt:GetBool() then
		lean[ply] = nil
		return rail and math.max(0, math.min(SINK, KH2Sora.BoardOver(ply, at) or 0)) or 0
	end
	if not s then
		s = { 0, 0, 1, 0 }
		lean[ply] = s
	end
	local frame = FrameNumber()
	if s.frame == frame then return s[4] end
	s.frame = frame
	local x, y, z, d = 0, 0, 1, 0
	if on and Board.MOTION[pick.mode].at == "ground" then x, y, z, d = floor(ply, at) end
	local over
	if rail then
		over, x, y, z = rail(ply, at)
		if not over then x, y, z = 0, 0, 1 end
	end
	local k = 1 - math.exp(-EASE * FrameTime())
	s[1], s[2], s[3], s[4] = s[1] + (x - s[1]) * k, s[2] + (y - s[2]) * k, s[3] + (z - s[3]) * k, s[4] + (d - s[4]) * k
	if over then s[4] = math.max(0, math.min(SINK, over)) end -- (no easing: his height jumps with his hull, the rail's does not)
	if not on and math.abs(s[1]) + math.abs(s[2]) + s[4] < 0.01 then
		lean[ply] = nil
		return 0
	end
	return s[4]
end
function KH2Sora.BoardAngle(ply, yaw)
	local s = lean[ply]
	if not s then return nil end
	local a = math.rad(yaw)
	local fx, fy = math.cos(a), math.sin(a)
	local up = math.atan(-(s[1] * fx + s[2] * fy) / s[3]) -- his way up the hill
	-- his right side on that floor (forward x normal): where it points up or down
	local l = math.sqrt(s[1] * s[1] + s[2] * s[2] + s[3] * s[3])
	local cu = math.cos(up)
	local side = (cu * fx * s[2] - cu * fy * s[1]) / l
	return Angle(-math.deg(up), yaw, -math.deg(math.asin(math.max(-1, math.min(1, side / cu)))))
end

-- ------------------------------------------------------------------ the camera
local runs = setmetatable({}, { __mode = "k" })
local QUICK = { board_roll = true, board_leana = true, board_leanb = true, board_land = true }
function KH2Sora.BoardRun(ply)
	local p = KH2Sora.Anim(ply)
	if not rides(p) then
		runs[ply] = nil
		return nil
	end
	if p.mode == "board_push" then runs[ply] = Board.PUSH.speed elseif QUICK[p.mode] or not runs[ply] then runs[ply] = Board.FAST.speed end
	return runs[ply]
end

-- ------------------------------------------------------------------ sounds
local function loud(ply)
	if KH2Sora.ArenaCovers and KH2Sora.ArenaCovers() or KH2Sora.TownUnseen and KH2Sora.TownUnseen(ply) then return 0 end
	local d = (MainEyePos and MainEyePos() or EyePos()):Distance(ply:GetPos())
	local gain = cv("kh2sora_snd_gain")
	return (gain and gain:GetFloat() or 1) * math.max(0, math.min(1, 1 - (d - NEAR) / (FAR - NEAR)))
end
local function quiet(s, now) -- now: he is gone, nothing may be left to fade
	if not s.snd then return end
	if now then
		s.snd:Stop()
		s.snd = nil
	elseif s.loud then
		s.snd:FadeOut(FADE)
	end
	s.loud = false
end
local function roll(ply, s, on, vol)
	if not on or vol <= 0 then return quiet(s) end
	if s.loud then
		if math.abs(vol - s.vol) > 0.01 then
			s.vol = vol
			s.snd:ChangeVolume(vol, 0)
		end
		return
	end
	if not s.snd then
		s.snd = CreateSound(ply, data.sounds.roll)
		s.snd:SetSoundLevel(LEVEL)
	end
	s.loud, s.vol = true, vol
	s.snd:PlayEx(vol, 100)
end
local function hear(ply, s, p)
	local on, debug = cv("kh2sora_feature_sound"), cv("kh2sora_debug_sound")
	if not (on and on:GetBool()) then return quiet(s, true) end
	local vol = loud(ply)
	local from = data.loop[p.mode]
	roll(ply, s, type(from) == "number" and p.frame >= from and data.sounds.roll ~= nil, vol)
	if s.mode ~= p.mode or s.seq ~= p.mseq then s.mode, s.seq, s.inst = p.mode, p.mseq, (s.inst or 0) + 1 end
	s.trig = s.trig or SndTrig.new()
	for _, t in ipairs(SndTrig.advance(s.trig, p.mode, s.inst, p.frame, data.trig[p.mode], CurTime())) do
		local file = data.sounds[t.id or 0]
		if t.step and vol > 0 and KH2Sora.Sound and KH2Sora.Sound.play_step then KH2Sora.Sound.play_step(ply, STEP) end
		if file and vol > 0 then ply:EmitSound(file, LEVEL, 100, vol, CHAN_AUTO) end
		if debug and debug:GetBool() and t.id then log("BOARD snd ply=%d mode=%s id=%s%s", ply:EntIndex(), p.mode, tostring(t.id), file and "" or " (not in this build)") end
	end
end
local function off(ply, s)
	quiet(s, not IsValid(ply) or ply:IsDormant())
	if s.snd then s.snd = nil end -- (it fades by itself; the next ride makes a new one)
	if IsValid(s.ent) then s.ent:Remove() end
	riders[ply] = nil
end

-- ------------------------------------------------------------------ the two reaction commands
local RC = "board_rc"
local function prompt(me)
	local RS = KH2Sora.ReactionSlot
	if not RS then return end
	local kind, what
	if KH2Sora.BoardOffer and IsValid(me) and me:Alive() and KH2Sora.IsSora(me) then kind, what = KH2Sora.BoardOffer(me) end
	if not kind or not get() then
		if RS.entries[RC] then RS.clear(RC) end
		return
	end
	local hop = kind == "hop"
	local why = hop and KH2Sora.BoardRefuse ~= nil and KH2Sora.BoardRefuse(me) or nil
	local dim, lasts = why ~= nil or nil, why == "form" or nil
	local text, ent, was = hop and Board.HOP or Board.GRIND, hop and what or nil, RS.entries[RC]
	if was and was.text == text and was.dim == dim and was.lasts == lasts and was.ent == ent then return end
	-- "tram" = the press goes in the command itself, so that his own PC foresees it (cl_input.lua) ; "board" = asked of the server
	-- (a dark one takes nothing: E stays Garry's Mod's own)
	RS.set(RC, { text = text, action = not dim and (hop and "board" or "tram") or nil, ent = ent, keys = { use = not dim or nil }, glyph = true, dim = dim, lasts = lasts })
end

local round = 0
hook.Add("Think", "kh2sora_board", function()
	round = round + 1
	for _, ply in ipairs(player.GetAll()) do
		local p = IsValid(ply) and not ply:IsDormant() and KH2Sora.IsSora(ply) and KH2Sora.Anim(ply) or nil
		if rides(p) and get() then
			local s = riders[ply] or {}
			riders[ply], s.seen = s, round
			hear(ply, s, p)
		end
	end
	for ply, s in pairs(riders) do if s.seen ~= round then off(ply, s) end end
	prompt(LocalPlayer())
end)
hook.Add("EntityRemoved", "kh2sora_board", function(ent) if riders[ent] then quiet(riders[ent], true) off(ent, riders[ent]) end end)
hook.Add("ShutDown", "kh2sora_board", function() for _, s in pairs(riders) do quiet(s, true) end end)

-- ------------------------------------------------------------------ the settings screen
local shown = nil
local AT, FROM = Vector(0, 0, 0), Vector(-72, 0, 0)
function KH2Sora.BoardPreview(w, h, x0, y0)
	if not get() then return false end
	if not IsValid(shown) then shown = make() end
	if not shown then return false end
	local me = LocalPlayer()
	local key = Board.deck(string.lower(cvDeck:GetString()), Costume.clean(KH2Sora.CostumeOf and IsValid(me) and KH2Sora.CostumeOf(me)),
		KH2Sora.CharacterOf ~= nil and IsValid(me) and KH2Sora.CharacterOf(me) == "roxas", function(k) return data.decks[k] == true end)
	shown:SetPos(AT)
	shown:SetAngles(Angle(0, -90 + RealTime() * 40 % 360, -90)) -- on its edge, going round: its picture is on the underside
	shown:SetSkin(Board.SKIN[key])
	play(shown, Board.PARKED)
	shown:SetCycle(0)
	cam.Start3D(FROM, Angle(0, 0, 0), 40, x0 or 0, y0 or 0, w, h, 5, 400)
	render.SuppressEngineLighting(true)
	render.SetLightingOrigin(AT)
	render.ResetModelLighting(1, 1, 1)
	render.SetColorModulation(1, 1, 1)
	render.SetBlend(1)
	shown:InvalidateBoneCache()
	shown:DrawModel()
	render.SuppressEngineLighting(false)
	cam.End3D()
	return true
end
