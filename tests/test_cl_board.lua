-- cl_board.lua under small GMod stubs (no game): the board under its rider, on hills, in first person, parked; its sounds and that the rolling ends; the two prompts; the menu's
-- picture. gen/board.lua is made up. The pure half: tests/test_board_screen.lua
local check = require("lib.check")
local Board = require("kh2sora.core.board")
local hooks, logs, cv, now, frame, me, all = {}, {}, { kh2sora_board_tilt = "1", kh2sora_board_deck = "auto", kh2sora_snd_gain = "1", kh2sora_feature_sound = "1" }, 10, 1, nil, {}
local V = {}
V.__index = V
function V.__sub(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
function V.__add(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
function V:Distance(o) return math.sqrt((self.x - o.x) ^ 2 + (self.y - o.y) ^ 2 + (self.z - o.z) ^ 2) end
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.CLIENT, _G.SERVER = true, false
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
local info, changed, timers, ran = {}, {}, {}, {}
_G.cvars = { AddChangeCallback = function(n, fn) changed[n] = fn end }
_G.timer = { Create = function(id, _, _, fn) timers[id] = fn end }
_G.RunConsoleCommand = function(...) ran[#ran + 1] = table.concat({ ... }, " ") end
local function var(n) return { GetBool = function() return (tonumber(cv[n]) or 0) ~= 0 end, GetString = function() return cv[n] or "" end, GetFloat = function() return tonumber(cv[n]) or 0 end } end
_G.CreateClientConVar = function(n, d, save, user) info[n] = { d, save, user } return var(n) end
_G.GetConVar = var
_G.CurTime, _G.RealTime, _G.FrameTime, _G.FrameNumber = function() return now end, function() return now end, function() return 1 / 60 end, function() return frame end
_G.LocalPlayer = function() return me end
_G.player = { GetAll = function() return all end }
_G.EyePos = function() return Vector(0, 0, 64) end
for i, k in ipairs({ "RENDERGROUP_OPAQUE", "CHAN_AUTO", "MASK_SOLID", "MOVETYPE_NOCLIP" }) do _G[k] = i end
local drawn, made, lit = {}, {}, nil
_G.ClientsideModel = function(path)
	local c = { path = path, seqs = { board_idle = 1, board_roll = 2, board_roll_b8 = 3, board_parked = 4, board_jump = 5 } }
	function c:SetNoDraw() end function c:SetPos(p) self.pos = p end function c:SetAngles(a) self.ang = a end function c:SetSkin(n) self.skin = n end
	function c:LookupSequence(n) return self.seqs[n] or -1 end function c:ResetSequence(n) self.seq = n end function c:SetCycle(n) self.cycle = n end function c:SetPlaybackRate() end
	function c:InvalidateBoneCache() end function c:Remove() self.removed = true end
	function c:DrawModel() drawn[#drawn + 1] = { path = self.path, pos = self.pos, ang = self.ang, skin = self.skin, seq = self.seq, cycle = self.cycle, lit = lit } end
	made[#made + 1] = c
	return c
end
local loops = {}
_G.CreateSound = function(_, path)
	local s = { path = path }
	function s:SetSoundLevel() end function s:PlayEx(v) self.on, self.vol = true, v end function s:ChangeVolume(v) self.vol = v end
	function s:FadeOut() self.on, self.faded = false, true end function s:Stop() self.on, self.stopped = false, true end
	loops[#loops + 1] = s
	return s
end
local floor, tan = function() return true, 0, 0, 1 end, nil -- place -> hit, height, normal x, y, z
local gen = 'return { v = 1, decks = { sora = true, roxas = true, tr = true }, sounds = { roll = "kh2sora_board/roll.wav", [18] = "kh2sora_board/18.wav", [20] = "kh2sora_board/20.wav" }, '
	.. 'at = { board_jump = { { 0, 18 }, { 6, 20 }, { 7, 99 } }, board_push = { { 10, 20 } } }, loop = { board_roll = 0, board_leana = 0, board_flip = 36 }, steps = { board_push = { 1, 40 } } }'
local offer, refuse, rcs, tick = nil, nil, {}, nil
local built = true
_G.render = setmetatable({}, { __index = function() return function() end end })
local view
_G.cam = { Start3D = function(p, a, f, x, y, w, h) view = { x, y, w, h } end, End3D = function() view.done = true end }
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, HasFile = function(p) return built or p ~= "models/kh2sora/board.mdl" end, IsSora = function(p) return p.sora ~= false end,
	GenLoad = { read = function(_, rel) assert(rel == "kh2sora/gen/board.lua") if not gen then return nil, "missing" end return assert(loadstring(gen))(), "mine" end },
	Anim = function(p) return p.pick end, DrawOrigin = function(p) return p.pick and p.pick.draw_org or p.pos end, DrawYaw = function(p) return p.yaw end,
	BoardSkin = function(p) return p.deck or 0 end, BoardMode = function(p) return p.pick and Board.is(p.pick.mode) and p.pick.mode or nil end,
	BoardRefuse = function() return refuse end, BoardOffer = function() if offer then return offer[1], offer[2] end end, CostumeOf = function(p) return p.costume or "none" end, CharacterOf = function() return "sora" end,
	MapLine = function(t) local hit, h, x, y, z = floor(t.start.x, t.start.y)
		if not hit or h < t.endpos.z or h > t.start.z then return { Hit = false } end return { Hit = true, HitPos = Vector(t.start.x, t.start.y, h), HitNormal = Vector(x, y, z) } end,
	ReactionSlot = { entries = rcs, set = function(id, e) e.id = id rcs[id] = e return e end, clear = function(id) rcs[id] = nil end } }
local function load() for k in pairs(hooks) do hooks[k] = nil end dofile("addon/kh2sora/lua/kh2sora/cl_board.lua") end
local function ply(mode, more)
	local p = { pos = Vector(100, 0, 0), yaw = 90, seen = {}, shows = true }
	function p:GetPos() return self.pos end function p:GetRenderAngles() return self.ang or Angle(0, self.yaw, 0) end function p:IsDormant() return self.dorm == true end function p:Alive() return true end
	function p:EmitSound(f, _, _, vol) self.seen[#self.seen + 1] = f if vol <= 0 then error("a silent sound") end end function p:EntIndex() return 1 end
	function p:ShouldDrawLocalPlayer() return self.shows end function p:GetMoveType() return 0 end function p:InVehicle() return false end
	function p:ride(m, f, seq) self.pick = { mode = m, base = m, seq = m, frame = f, cycle = f / 100, t = f, mseq = seq or 1 } end
	for k, v in pairs(more or {}) do p[k] = v end
	if mode then p:ride(mode, 0) else p.pick = { mode = "idle", base = "idle", seq = "idle", frame = 0, cycle = 0, mseq = 1 } end
	return p
end
local function think(dt) now, frame = now + (dt or 1 / 60), frame + 1 hooks["Think/kh2sora_board"]() end
local function post(p) drawn = {} hooks["PostPlayerDraw/kh2sora_board"](p, 1) return drawn[1] end
local function fresh(...) all = {} think() all = { ... } me = all[1] drawn, made, logs, loops, offer, refuse = {}, {}, {}, {}, nil, nil think() end
load()

check.run("settings: the deck goes to the server and is saved, the tilt is this screen's", function()
	check.eq(table.concat({ tostring(info.kh2sora_board_deck[1]), tostring(info.kh2sora_board_deck[2]), tostring(info.kh2sora_board_deck[3]) }, " "), "auto true true")
	check.eq(info.kh2sora_board_tilt[1] .. tostring(info.kh2sora_board_tilt[2]) .. tostring(info.kh2sora_board_tilt[3]), "1truefalse")
end)

check.run("another deck chosen while he rides: the server is told once he has chosen; not on foot, nor when he has got off meanwhile", function()
	local a = ply("board_roll"); fresh(a)
	local function pick() changed.kh2sora_board_deck("kh2sora_board_deck", "auto", "tr") end
	local function wait() local f = timers.kh2sora_board_deck; timers.kh2sora_board_deck = nil; if f then f() end end
	pick(); pick(); check.eq(#ran, 0); wait(); wait(); check.eq(table.concat(ran, ","), "kh2sora_board 2")
	pick(); a.pick.mode = "idle"; wait(); pick(); wait(); check.eq(#ran, 1)
	me = nil; pick(); wait(); check.eq(#ran, 1)
	me = a; a.pick.mode = "board_roll"
	for i, n in ipairs({ "kh2sora_costume", "kh2sora_character" }) do changed[n](n, "none", "tr"); wait(); check.eq(#ran, 1 + i, "by his clothes: " .. n) end
	cv.kh2sora_board_deck = "he"; changed.kh2sora_costume("kh2sora_costume", "tr", "nm"); wait(); check.eq(#ran, 3, "his own choice stays"); cv.kh2sora_board_deck = "auto"
end)

check.run("the board: at his drawn place, his way, his sequence and cycle, his deck; one for each; gone when he is off", function()
	local a, b = ply("board_roll", { deck = 7 }), ply("board_jump", { deck = 1, pos = Vector(500, 0, 0) })
	fresh(a, b)
	a.pick.draw_org, a.pick.seq, a.pick.cycle = Vector(101, 2, 0), "board_roll_b8", 0.25
	local d = post(a)
	check.eq(d.pos.x, 101); check.eq(d.ang.y, 90); check.eq(d.seq, 3); check.eq(d.cycle, 0.25); check.eq(d.skin, 7); check.eq(d.path, "models/kh2sora/board.mdl")
	a.pick.seq = "board_roll_b16"; check.eq(post(a).seq, 2, "a fade it lacks: the plain one")
	check.eq(post(b).skin, 1); check.eq(#made, 2)
	KH2Sora.PartsOf = a; check.eq(post(a), nil, "the engine asks again for a part that hangs on him"); KH2Sora.PartsOf = nil
	a:ride("idle", 0); a.pick.mode = "idle"; think(); check.eq(post(a), nil); check.eq(made[1].removed, true); check.eq(made[2].removed, nil)
end)

check.run("a deck this PC's build lacks: Twilight Town's; no build: no board, no list, one line", function()
	local a = ply("board_roll", { deck = 4 }); fresh(a); check.eq(post(a).skin, 0)
	local got = KH2Sora.BoardsBuilt(); check.eq(got.sora, true); check.eq(got.tr, true); check.eq(got.ca, false)
	local was = gen
	for _, bad in ipairs({ false, "return { v = 1 }", "return 3" }) do
		gen = bad; load(); fresh(a); check.eq(post(a), nil); check.eq(KH2Sora.BoardsBuilt(), nil); think(); think(); check.eq(#loops, 0); check.eq(KH2Sora.BoardPreview(100, 50, 0, 0), false)
		KH2Sora.BoardDrawParked(ply()); check.eq(#drawn, 0)
		local n = 0; for _, l in ipairs(logs) do if l:find("BOARD none", 1, true) then n = n + 1 end end; check.eq(n, 1)
	end
	gen, built = was, false; load(); fresh(a); check.eq(post(a), nil, "the table without the model"); built = true; load()
end)

check.run("the town's light is on it, and off again after it", function()
	local a = ply("board_roll"); fresh(a)
	KH2Sora.TownLight, KH2Sora.TownUnlight = function(e) lit = e return true end, function() lit = nil end
	check.eq(post(a).lit, a); check.eq(lit, nil)
	local e = ply(); e.GetAngles, e.GetSkin = function() return Angle(0, 30, 0) end, function() return 1 end
	drawn = {}; KH2Sora.BoardDrawParked(e); check.eq(drawn[1].lit, e); check.eq(lit, nil); check.eq(drawn[1].seq, 4); check.eq(drawn[1].skin, 1); check.eq(drawn[1].ang.y, 30)
	KH2Sora.TownLight, KH2Sora.TownUnlight = nil, nil
end)

check.run("first person: his own board alone, once a picture, not in the sky's pass; third person: only with his body", function()
	local a = ply("board_roll"); a.shows = false; fresh(a)
	local draw = hooks["PostDrawOpaqueRenderables/kh2sora_board"]
	drawn = {}; draw(false, true, false); check.eq(#drawn, 1); draw(false, true, true); draw(true, false, false); check.eq(#drawn, 1)
	a.shows = true; drawn = {}; draw(false, false, false); check.eq(#drawn, 0)
	a.shows = false; a.pick.mode = "idle"; think(); draw(false, false, false); check.eq(#drawn, 0)
end)

check.run("on a hill he and his board lie along it, eased; uphill = nose up; the board stands on the floor; level in the air, on a rail and with the setting off", function()
	local a = ply("board_roll"); fresh(a)
	local s, c = math.sin(math.rad(30)), math.cos(math.rad(30))
	floor = function() return true, -9, 0, -s, c end -- the ground rises toward +y, his way; his middle is 9 u over it
	local first, sink
	for i = 1, 90 do
		think()
		sink = KH2Sora.BoardFloor(a, a.pick, a.pos)
		first = first or KH2Sora.BoardAngle(a, 90).p
	end
	local g = KH2Sora.BoardAngle(a, 90)
	check.eq(first < 0 and first > -20, true, "eased: " .. first); check.near(g.p, -30, 0.2); check.near(g.r, 0, 0.2); check.eq(g.y, 90); check.near(sink, 9, 0.1)
	g = KH2Sora.BoardAngle(a, 0); check.near(g.p, 0, 0.2); check.near(g.r, 30, 0.2, "the hill rises to his left, so his right side hangs down")
	g = KH2Sora.BoardAngle(a, 180); check.near(g.r, -30, 0.2)
	g = KH2Sora.BoardAngle(a, 270); check.near(g.p, 30, 0.2, "downhill")
	for _, m in ipairs({ "board_jump", "board_grind" }) do
		a:ride(m, 0); for _ = 1, 90 do think(); sink = KH2Sora.BoardFloor(a, a.pick, a.pos) end
		check.near(KH2Sora.BoardAngle(a, 90).p, 0, 0.2, m); check.near(sink, 0, 0.1)
		a:ride("board_roll", 0); for _ = 1, 90 do think(); KH2Sora.BoardFloor(a, a.pick, a.pos) end
	end
	KH2Sora.BoardOver = function() return 7, 0, -s, c end -- a rail that goes up toward +y, his hull 7 u over it
	a:ride("board_grind", 0); think(); check.near(KH2Sora.BoardFloor(a, a.pick, a.pos), 7, 1e-9, "on the line at once"); for _ = 1, 90 do think(); KH2Sora.BoardFloor(a, a.pick, a.pos) end; check.near(KH2Sora.BoardAngle(a, 90).p, -30, 0.2)
	cv.kh2sora_board_tilt = "0"; think(); check.near(KH2Sora.BoardFloor(a, a.pick, a.pos), 7, 1e-9, "level, but on the line"); check.eq(KH2Sora.BoardAngle(a, 90), nil); cv.kh2sora_board_tilt = "1"
	KH2Sora.BoardOver = nil; a:ride("board_roll", 0); for _ = 1, 90 do think(); KH2Sora.BoardFloor(a, a.pick, a.pos) end
	cv.kh2sora_board_tilt = "0"; think(); check.eq(KH2Sora.BoardFloor(a, a.pick, a.pos), 0); check.eq(KH2Sora.BoardAngle(a, 90), nil); cv.kh2sora_board_tilt = "1"
	floor = function() return true, -9, 0, -1, 0.05 end; for _ = 1, 90 do think(); KH2Sora.BoardFloor(a, a.pick, a.pos) end
	check.near(KH2Sora.BoardAngle(a, 90).p, 0, 0.2, "a wall is no floor")
	a.pick.mode = "idle"; for _ = 1, 90 do think(); KH2Sora.BoardFloor(a, a.pick, a.pos) end; check.eq(KH2Sora.BoardFloor(a, a.pick, a.pos), 0); check.eq(KH2Sora.BoardAngle(a, 90), nil, "on foot: as ever, a moment later")
	floor = function() return true, 0, 0, 0, 1 end
end)

check.run("sounds: each at its frame, once, again with the next start or round; what the build lacks plays nothing", function()
	local a = ply("board_jump"); fresh(a)
	check.eq(table.concat(a.seen, " "), "kh2sora_board/18.wav")
	for f = 1, 20 do a:ride("board_jump", f); think() end
	check.eq(table.concat(a.seen, " "), "kh2sora_board/18.wav kh2sora_board/20.wav")
	a.seen = {}; a:ride("board_jump", 0, 2); think(); check.eq(#a.seen, 1, "a new jump")
	a.seen = {}; for i = 0, 150 do a:ride("board_push", i % 50, 3); think() end; check.eq(#a.seen, 3, "three pushes, three strokes")
	local feet = {}; KH2Sora.Sound = { play_step = function(p, k) feet[#feet + 1] = k end }; for i = 0, 99 do a:ride("board_push", i % 50, 7); think() end; check.eq(table.concat(feet, " "), "16 16 16 16", "his foot, twice a push"); KH2Sora.Sound = nil
	a.seen = {}; a.pos = Vector(5000, 0, 0); a:ride("board_jump", 0, 4); think(); check.eq(#a.seen, 0, "too far to hear")
	a.pos, cv.kh2sora_feature_sound = Vector(100, 0, 0), "0"; a:ride("board_jump", 0, 5); think(); check.eq(#a.seen, 0); cv.kh2sora_feature_sound = "1"
end)

check.run("the rolling: on while he rolls, one sound through roll and lean, softer from afar; ends in every way he can stop", function()
	local ends = {
		{ "jump", function(a) a:ride("board_jump", 0, 9) think() end }, { "off", function(a) a:ride("idle", 0, 9) a.pick.mode = "idle" think() end },
		{ "dead: no motion", function(a) a.pick = nil think() end }, { "out of sight", function(a) a.dorm = true think() end },
		{ "left the server", function() all = {} think() end }, { "his entity goes", function(a) hooks["EntityRemoved/kh2sora_board"](a) all = {} end },
		{ "the map ends", function() hooks["ShutDown/kh2sora_board"]() end }, { "sound switched off", function() cv.kh2sora_feature_sound = "0" think() cv.kh2sora_feature_sound = "1" end },
		{ "a boss's arena covers him", function() KH2Sora.ArenaCovers = function() return true end think() KH2Sora.ArenaCovers = nil end },
	}
	for _, e in ipairs(ends) do
		local a = ply("board_roll"); fresh(a)
		check.eq(#loops, 1, e[1]); check.eq(loops[1].on, true); check.eq(loops[1].path, "kh2sora_board/roll.wav")
		local near = loops[1].vol
		a:ride("board_leana", 0, 2); a.pos = Vector(700, 0, 0); think(); check.eq(#loops, 1); check.eq(loops[1].on, true); check.eq(loops[1].vol < near, true)
		e[2](a); check.eq(loops[1].on, false, e[1])
	end
	local f = ply("board_flip"); fresh(f); check.eq(#loops, 0); f:ride("board_flip", 35, 1); think(); check.eq(#loops, 0, "a Heelflip: the wheels are in the air"); f:ride("board_flip", 36, 1); think(); check.eq(loops[1].on, true)
	local a = ply("board_roll"); fresh(a); a:ride("board_jump", 0, 2); think(); a:ride("board_roll", 0, 3); think()
	local n = 0; for _, l in ipairs(loops) do if l.on then n = n + 1 end end; check.eq(n, 1, "and begins again after the jump")
end)

check.run("prompts: Hop On at a parked board (dark while he may not), Grind near a rail; gone with the offer", function()
	local a = ply("board_roll"); fresh(a)
	offer = { "grind", 903 }; think(); local e = rcs.board_rc; check.eq(e.text, "Grind"); check.eq(e.action, "tram"); check.eq(e.keys.use, true); check.eq(e.glyph, true); check.eq(e.dim, nil)
	think(); check.eq(rcs.board_rc, e, "kept")
	a.pick.mode = "idle"; local ent = { EntIndex = function() return 77 end }
	offer = { "hop", ent }; think(); e = rcs.board_rc; check.eq(e.text, "Hop On"); check.eq(e.action, "board"); check.eq(e.ent, ent); check.eq(e.dim, nil)
	refuse = "busy"; think(); check.eq(rcs.board_rc.dim, true); check.eq(rcs.board_rc.lasts, nil, "a swing: soon over")
	refuse = "form"; think(); check.eq(rcs.board_rc.dim, true); check.eq(rcs.board_rc.lasts, true, "it does not hide the offer of a duel (cl_reaction.lua)"); check.eq(rcs.board_rc.keys.use, nil, "E stays Garry's Mod's: a door, his seat"); check.eq(rcs.board_rc.action, nil)
	offer = nil; think(); check.eq(rcs.board_rc, nil)
	offer = { "hop", ent }; refuse = nil; a.sora = false; think(); check.eq(rcs.board_rc, nil, "not as a normal player")
	offer = nil
end)

check.run("without the rules (part B not there): nothing, no error", function()
	local a = ply("board_roll"); fresh(a)
	local o, r, s = KH2Sora.BoardOffer, KH2Sora.BoardRefuse, KH2Sora.BoardSkin
	KH2Sora.BoardOffer, KH2Sora.BoardRefuse, KH2Sora.BoardSkin = nil, nil, nil
	think(); check.eq(post(a).skin, 0)
	KH2Sora.BoardOffer, KH2Sora.BoardRefuse, KH2Sora.BoardSkin = o, r, s
end)

check.run("the menu's picture: the deck he would get, in its place on the screen", function()
	local a = ply(nil, { costume = "tr" }); fresh(a)
	drawn = {}; check.eq(KH2Sora.BoardPreview(472, 278, 1250, 300), true); check.eq(drawn[1].skin, 7, "by his clothes"); check.eq(table.concat(view, " "), "1250 300 472 278"); check.eq(view.done, true)
	cv.kh2sora_board_deck = "roxas"; drawn = {}; KH2Sora.BoardPreview(472, 278, 0, 0); check.eq(drawn[1].skin, 1); cv.kh2sora_board_deck = "auto"
end)

check.run("the camera's run speed on the board (EXE write it, EXE read it): 16 from a push on, 20 once he rolls; on foot none", function()
	local a = ply("board_idle"); fresh(a)
	local function at(m) a:ride(m, 0) think() return KH2Sora.BoardRun(a) end
	check.eq(at("board_push"), 16); check.eq(at("board_jump"), 16, "kept in the air"); check.eq(at("board_roll"), 20); check.eq(at("board_leana"), 20); check.eq(at("board_idle"), 20); check.eq(at("board_flip"), 20); check.eq(at("board_push"), 16)
	check.eq(at("board_land"), 20, "a landing starts in FAST")
	a.pick.mode = "idle"; think(); check.eq(KH2Sora.BoardRun(a), nil)
	local was = gen; gen = false; load(); a:ride("board_roll", 0); think(); check.eq(KH2Sora.BoardRun(a), 20, "the camera needs no build"); gen = was; load()
end)
