-- KH2's skateboard: its numbers, and the names on which its three parts agree. Pure: no GMod globals.
-- Under GMod: local Board = include("kh2sora/core/board.lua"). core/loco.lua calls Board.step round its own step and gives its own functions as Board.L (Loco.Board is that instance).
-- Sources: EXE = the PC version (Steam), DATA = obj/F_TT010.mdlx (its script), F_TT010_SORA.mset, F_TT010.mset. cm and GFR (1/60 s), "a step" = 2 GFR, as core/loco.lua.
--   Board.MODES = { mode, .. }         one mode of core/loco.lua for each of KH2's motions, so that KS mode / ModeGFR / KS_mseq ARE its clock on every screen. The mode's name is the
--                                      sequence's name on Sora's model and on the board's. They go to the end of core/loco_pack.lua's MODES in this order (B)
--   Board.is(mode) -> bool             he rides
--   Board.MOTION[mode] = { id, frames, loop, at, free, still }     id = KH2's motion number of the rider (the board's own = id - 101) ; frames = GFR ; loop = the GFR it goes back to,
--                                      nil = it holds its end ; at = "ground" | "air" | "rail" ; free = from this GFR the next command is taken (a trick's motion plays to its end or to the floor all the same) ; still = before this GFR the
--                                      stick does nothing
--   Board.blend(from, to) -> 0 | 4 | 8 | 16      KH2's cross-fade, GFR
--   Board.DECKS = { { key, name, KH2's file } x 8 }      the board model's skin = the place in this list - 1
--   Board.deck(want, costume, roxas, has) -> key         want = "auto" | a key ; has(key) = this build has it. "auto" = the one of his clothes' world
--   Board.WHY[key] = the one line why he cannot get on (KH2Sora.BoardRefuse gives the key)
--   Board.MENU[at] = { { button, text } x 3 | x 2 }      KH2's three command menus. button = "attack" | "jump" | "square" (by what it does on foot, whatever the layout)
-- All pure (tests/test_board_rules.lua):
--   Board.new() -> b                   what he carries beside core/loco.lua's state, s.board = { done = the request taken last (BoardQ x), fast = rolls at FAST, else PUSH, pushed = a push went through,
--                                      on = he is on the rail (else on his way to it), rail = its id (0), s = cm from its first point, dir = 1 | -1, from = { x, y, z } where he left for it }
--   Board.pack(b) -> A, B, C           three tables { x, y, z } for the NetworkVars BoardA (done, flags 1 fast + 2 pushed + 4 on, free) / BoardB (rail, s, dir) / BoardC ; Board.unpack(A, B, C) -> b
--   Board.step(s, input, world) -> request | nil         called round Loco.step as the ledge grab and the tram's jumps are ; nil = not on the board (any more): the ordinary step goes on
--                                      input.board = { on, q = { seq, req }, attack, square, grind } | nil (nil: neither rides he nor was anything asked) ; the jump is input.jump_pressed / jump_down
--                                      world.moved = cm a GFR really gone (level) in the last step, mx, mz = its parts (KH axes) ; world.pos = his place { x, y, z }, KH cm, the mover's axes
--                                      world.rail = Board.near's answer | nil (asked with a press only) ; world.track(id, s) -> x, y, z, tx, tz, ty, length: that rail's place in world.pos' axes | nil
--                                      s.ev.board_on = true ; s.ev.board_off = "button" | "hit" | "menu" | "off" ; s.ev.board_trick = mode ; s.ev.board_refused = key of Board.WHY
--                                      s.ev.board_rail = id ; s.ev.board_rail_end = "end" | "cmd" | "blocked"
--   Board.hop(d, z, slack) -> n | nil  is "Hop On" offered: d = how far his feet are from the board's middle, level, z = how high over its ground, both in u ; n = how near (0 .. 1: the least of several boards
--                                      counts) ; slack | nil = u he may have gone since he pressed (the server)
--   Board.check(t) -> bool             the ground table's `boards`, `rails` and `rail_at` are whole (nil, nil: a build without: true)
--   Board.near(rails, x, y, z, fx, fy) -> { id, s, dir, x, y, z, left } | nil      the rail KH2's "Grind" is offered for at that place, facing (fx, fy). Places in u, s and left in cm
--                                      rails[id].at = its boxes { { x, y, z, yaw, half sizes along yaw, across, up }, .. }: KH2 knows one rail at a time, that of the LAST box of the area's list
--                                      he stands in, asked anew every step (EXE case 9). No `at`: a rail without boxes (tests)
--   Board.at(rail, s) -> x, y, z, tx, ty, tz, length     its place (u) and way at s cm from its first point ; its length, cm
local Board = {}

-- ---------------------------------------------------------------- the ground (EXE)
Board.PUSH = { speed = 16, turn = 0.10471976 } -- cm a GFR ; rad a GFR (6 degrees): pushing off                 EXE
-- (turn = the number he turns with, +0x134. He turns by it twice: once every GFR toward where the stick points, as in every action with flag 0x100 (EXE; the board's action
-- EXE has 0x100), and with the stick once more in the ride's own physics (EXE, x 2 in a step of 2 GFR). So 15 / 12 degrees a GFR with the stick, 7.5 / 6 without)
Board.FAST = { speed = 20, turn = 0.1308997 } -- 7.5 degrees                                                   EXE
-- walk and run speed are the same number in both: how far the stick is out does not matter (EXE writes +0x128 and +0x12C)
Board.KEEP = 0.4 -- a step with the stick: v = 0.4 v + 0.6 x the speed along his nose                           EXE
Board.ROLL = 0.985 -- a step without                                                                           EXE
Board.BRAKE = 0.9 -- .. when his way is more than BRAKE_AT from his nose                                       EXE
Board.BRAKE_AT = 0.34906584 -- rad, 20 degrees                                                                 EXE
Board.STAND = 2 -- cm a GFR really moved: slower, and no stick = he stands                                     EXE
Board.QUICK = 8 -- .. at least: a whole push goes over into FAST; a landing starts in FAST                     EXE
Board.AGAIN = 16 -- .. slower while he rolls out: the stick begins with a push again                           EXE
Board.LEAN = 0.6 -- x FAST.turn: his way is farther than this from where the stick points = he leans           EXE

-- ---------------------------------------------------------------- the air: core/loco.lua's own arc, airKeep, airBrake, turnSpeed, hopMin, shortHop, ceilingStop, apexEarly
Board.JUMP = 385 -- cm, whatever High Jump he has                                                              EXE
Board.AIR = 20 -- cm a GFR, the stick in the air                                                               EXE
Board.LIFT = { board_walk = 5, board_spin = 10 } -- cm: a new arc from where he is                             DATA script L1319, L1740
-- letting go of the button cuts the jump short exactly as on foot (EXE = Params.shortHop) ; no take-off frames (DATA motion 255: trigger 0 at GFR 0)

-- ---------------------------------------------------------------- rails (EXE)
Board.RAIL = {
	speed = 24, -- cm a GFR                                                                                    EXE
	near = 300, -- cm to the rail's nearest place, in space: less ; and more than this from there to its end   EXE
	glide = 10, -- GFR to get there, on sin(a quarter turn)                                                    EXE
	high = 30, wide = 50, -- cm: he is there already                                                           EXE
	last = 200, -- cm before its end he jumps off, JUMP high, no short hop                                     EXE
	off = 48, -- cm: so far over the line he may be, a bench's end under him (ours: sh_move.lua CV.LIFT)
	pop = 200, -- cm: Pop-Jump                                                                                 DATA script L970
}

-- ---------------------------------------------------------------- motions (DATA F_TT010_SORA.mset 252 .. 270; the lean's sides: the sign in EXE)
Board.MOTION = {
	board_idle = { id = 252, frames = 180, loop = 0, at = "ground", free = 0 },
	board_push = { id = 253, frames = 50, loop = 0, at = "ground", free = 0 },
	board_roll = { id = 254, frames = 100, loop = 0, at = "ground", free = 0 },
	board_leana = { id = 261, frames = 120, loop = 0, at = "ground", free = 0 }, -- way - stick > LEAN
	board_leanb = { id = 262, frames = 120, loop = 0, at = "ground", free = 0 }, -- way - stick < -LEAN
	board_jump = { id = 255, frames = 32, loop = 18, at = "air", free = 0 },
	board_fall = { id = 256, frames = 14, loop = 0, at = "air", free = 0 },
	board_land = { id = 257, frames = 48, at = "ground", free = 0, still = 7 }, -- (a jump cuts it at once, the ground's motions from GFR 7: ranges 26 and 2)
	board_flip = { id = 266, frames = 70, at = "ground", free = 25 }, -- Heelflip
	board_spin = { id = 267, frames = 50, at = "air", free = 25 }, -- 360 Spin
	board_walk = { id = 268, frames = 48, at = "air", free = 25 }, -- Air Walk
	board_grab = { id = 265, frames = 70, at = "air", free = 20 }, -- Method Grab
	board_grind = { id = 269, frames = 120, loop = 28, at = "rail", free = 0 }, -- gliding onto the rail too
	board_stand = { id = 270, frames = 60, loop = 0, at = "rail", free = 0 }, -- Handstand: goes on until another command
}
Board.MODES = { "board_idle", "board_push", "board_roll", "board_leana", "board_leanb", "board_jump", "board_fall", "board_land", "board_flip", "board_spin", "board_walk", "board_grab",
	"board_grind", "board_stand" }
Board.PARKED = "board_parked" -- the board's own rest pose (DATA its motion 0): only on the board's model

local LEANS = { board_leana = true, board_leanb = true }
local CUT = { board_idle = true, board_jump = true, board_land = true, board_flip = true, board_spin = true, board_walk = true, board_grab = true, board_grind = true }
-- EXE (4), EXE (8, 16), EXE (0) ; the script's tricks 0, Handstand 8 (DATA)
function Board.blend(from, to)
	if to == "board_idle" and Board.MOTION[from] then return (from == "board_land" or from == "board_flip") and 0 or 8 end -- (those two have it queued behind them)
	if CUT[to] then return 0 end
	if to == "board_roll" and (LEANS[from] or from == "board_land") then return 16 end -- (out of a landing without the stick KH2 has 8, as out of a Heelflip: its idle is queued behind it)
	if LEANS[to] and from ~= "board_push" then return 16 end
	if to == "board_roll" and from == "board_push" or LEANS[to] then return 4 end
	return 8
end

function Board.is(mode) return Board.MOTION[mode] ~= nil end

Board.MENU = { -- EXE (tables EXE .. 4B8), DATA 03system: the commands' names. attack = Cross (slot 4), jump = Circle (command 454, slot 1: EXE) ; square: the one that is left
	ground = { { "attack", "Heelflip", "board_flip" }, { "jump", "Jump", "board_jump" }, { "square", "Get Off" } },
	air = { { "attack", "360° Spin", "board_spin" }, { "jump", "Air Walk", "board_walk" }, { "square", "Method Grab", "board_grab" } },
	rail = { { "attack", "360° Spin", "board_spin" }, { "jump", "Pop-Jump", "board_jump" }, { "square", "Handstand", "board_stand" } },
}
Board.HOP, Board.GRIND = "Hop On", "Grind" -- the two reaction commands (Triangle / E)
-- where "Hop On" is offered: the board's ball for it (r 50 cm, its middle 50 over its bone 2, so 62.5 over the ground: DATA F_TT010.mdlx BAR type 23, 7th row, command 327) touches Sora's egg (35 wide,
-- 55 high, its middle 85 over his feet: DATA P_EX100 / P_EX110.mdlx type 1); EXE. Level: the sum of the two radii, up: of the two heights.
-- His facing does not count (DATA 03system command 327 has no angle; EXE) ; only from the ground
local WIDE, HIGH, MIDDLE = 50 + 35, 50 + 55, 85 - 62.5 -- cm
local U = 2.54 -- cm in a u (core/units.lua)
function Board.hop(d, z, slack)
	local a, b = math.max(0, d - (slack or 0)) * U / WIDE, (z * U + MIDDLE) / HIGH
	local n = a * a + b * b
	return n < 1 and n or nil
end

-- ---------------------------------------------------------------- decks (DATA obj/<file>.mdlx: one mesh, eight pictures)
Board.DECKS = {
	{ "sora", "Twilight Town", "F_TT010_SORA" }, { "roxas", "Twilight Town (Roxas)", "F_TT010" }, { "he", "Olympus Coliseum", "F_TT010_HE" }, { "al", "Agrabah", "F_TT010_AL" },
	{ "ca", "Port Royal", "F_TT010_CA" }, { "nm", "Halloween Town", "F_TT010_NM" }, { "wi", "Timeless River", "F_TT010_WI" }, { "tr", "Space Paranoids", "F_TT010_TR" },
}
Board.SKIN = {}
for i, d in ipairs(Board.DECKS) do Board.SKIN[d[1]] = i - 1 end
Board.WEAR = { nm = "nm", xm = "nm", tr = "tr", wi = "wi" } -- core/costume.lua's keys (Christmas Town is reached from Halloween Town: ours)
function Board.deck(want, costume, roxas, has)
	local key = Board.SKIN[want] and want or Board.WEAR[costume] or roxas and "roxas" or "sora"
	return (not has or has(key)) and key or "sora"
end

-- ---------------------------------------------------------------- the wire
Board.REQ = { on = 1, off = 2, hop = 3 } -- the NetworkVar BoardQ (the server's): x = the number of the request, y = one of these, z = skin
Board.WHY = { -- each a whole line for the player
	off = "The host has switched the skateboard off.",
	sora = "Become Sora first.",
	dead = "Not while Sora is down.",
	form = "No skateboard in a Drive Form.",
	fight = "No skateboard in a boss fight.",
	duel = "No skateboard in a duel.",
	seat = "Not from a seat.",
	fly = "Not while you fly.",
	water = "Not in water.",
	air = "Stand on the ground first.",
	busy = "Not right now.",
}

-- ---------------------------------------------------------------- what he carries
function Board.new() return { done = 0, fast = false, pushed = false, on = false, rail = 0, s = 0, dir = 1, from = { x = 0, y = 0, z = 0 } } end
function Board.pack(b)
	return { x = b.done, y = (b.fast and 1 or 0) + (b.pushed and 2 or 0) + (b.on and 4 or 0), z = 0 }, { x = b.rail, y = b.s, z = b.dir }, { x = b.from.x, y = b.from.y, z = b.from.z }
end
function Board.unpack(A, B, C)
	local f = math.floor(A.y + 0.5)
	return { done = math.floor(A.x + 0.5), fast = f % 2 == 1, pushed = math.floor(f / 2) % 2 == 1, on = f >= 4, rail = math.floor(B.x + 0.5), s = B.y, dir = B.z < 0 and -1 or 1,
		from = { x = C.x, y = C.y, z = C.z } }
end

-- ---------------------------------------------------------------- rails: straight lines between KH2's points (KH2 may round the corners: not read)
local sqrt, abs, sin, cos, atan2, floor, max, min = math.sqrt, math.abs, math.sin, math.cos, math.atan2, math.floor, math.max, math.min
local CM = 2.54 -- cm in a u (core/units.lua)
local function whole(v) return type(v) == "number" and v == v and abs(v) <= 32768 end
local function points(r)
	if type(r) ~= "table" or #r < 2 or #r > 200 then return false end
	for i, p in ipairs(r) do
		if type(p) ~= "table" or not (whole(p[1]) and whole(p[2]) and whole(p[3])) then return false end
		local q = r[i - 1]
		if q and (p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2 < 1e-4 then return false end
	end
	return true
end
function Board.check(t)
	local function each(l, most, ok)
		if l == nil then return true end
		if type(l) ~= "table" or #l > most then return false end
		for _, v in ipairs(l) do if not ok(v) then return false end end
		return true
	end
	local function box(b)
		if type(b) ~= "table" then return false end
		for i = 1, 7 do if not whole(b[i]) then return false end end
		return b[5] > 0 and b[6] > 0 and b[7] > 0
	end
	return each(t.rails, 99, points) and (t.rails == nil or type(t.rail_at) == "table" and #t.rail_at == #t.rails)
		and each(t.rail_at, 99, function(l) return type(l) == "table" and #l > 0 and each(l, 20, box) end)
		and each(t.boards, 32, function(b) return type(b) == "table" and whole(b[1]) and whole(b[2]) and whole(b[3]) and whole(b[4]) and Board.SKIN[b[5] or ""] ~= nil end)
end
function Board.at(rail, s)
	local left, len, x, y, z, tx, ty, tz = s, 0, nil, nil, nil, nil, nil, nil
	for i = 2, #rail do
		local a, b = rail[i - 1], rail[i]
		local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
		local d = sqrt(dx * dx + dy * dy + dz * dz)
		local cm = d * CM
		len = len + cm
		if not x and (left <= cm or i == #rail) then
			local k = max(0, min(1, left / cm))
			x, y, z, tx, ty, tz = a[1] + dx * k, a[2] + dy * k, a[3] + dz * k, dx / d, dy / d, dz / d
		end
		left = left - cm
	end
	return x, y, z, tx, ty, tz, len
end
local LOW = 2 -- u: so far under a box he is still in it (ours: KH2's end exactly at the ground, and ours lies up to that much lower or higher)
local function inside(boxes, x, y, z) -- EXE
	for _, b in ipairs(boxes) do
		local a = b[4] * math.pi / 180
		local c, s, dx, dy, dz = cos(a), sin(a), x - b[1], y - b[2], z - b[3]
		if abs(dx * c + dy * s) <= b[5] and abs(dy * c - dx * s) <= b[6] and dz <= b[7] and dz >= -b[7] - LOW then return true end
	end
	return false
end
function Board.near(rails, x, y, z, fx, fy)
	local R, best, d2 = Board.RAIL, nil, (Board.RAIL.near / CM) ^ 2
	local last = {} -- [area] = the last one whose box he is in
	for id, rail in pairs(rails) do
		local a = floor(id / 100)
		if rail.at and id > (last[a] or 0) and inside(rail.at, x, y, z) then last[a] = id end
	end
	for id, rail in pairs(rails) do
		if not rail.at or last[floor(id / 100)] == id then
			local from = 0
			for i = 2, #rail do
				local a, b = rail[i - 1], rail[i]
				local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
				local l2 = dx * dx + dy * dy + dz * dz
				local k = max(0, min(1, ((x - a[1]) * dx + (y - a[2]) * dy + (z - a[3]) * dz) / l2))
				local px, py, pz = a[1] + dx * k, a[2] + dy * k, a[3] + dz * k
				local e2, l = (px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2, sqrt(l2) * CM
				if e2 < d2 or best and e2 == d2 and id < best.id then
					d2 = e2
					best = { id = id, s = from + l * k, x = px, y = py, z = pz, dir = (dx * fx + dy * fy) >= 0 and 1 or -1 }
				end
				from = from + l
			end
		end
	end
	if not best then return nil end
	local e = rails[best.id][best.dir == 1 and #rails[best.id] or 1]
	best.left = sqrt((e[1] - x) ^ 2 + (e[2] - y) ^ 2 + (e[3] - z) ^ 2) * CM -- from him, as KH2 measures it
	return best.left > R.near and best or nil
end

-- ---------------------------------------------------------------- the step. L = core/loco.lua's own: P, set_mode, arc_start, next_seq, arc_at, wrap, step_turn, touched_down, intent, free(s) (a command is
-- taken now), aloft(s) (in the air on foot), hit, class, push_step, REBOUND, GROUND (a step's world without one)
local MOTION, COS = Board.MOTION, cos(Board.BRAKE_AT)
local LIMIT = 16 -- core/limit.lua REQ: a Drive request from here on is a Limit command
local function begin(s, mode) -- also the same one again
	s.mode, s.gfr, s.anim = mode, 0, nil
	s.mseq = Board.L.next_seq(s)
end
local function let_go(s) s.held, s.released = false, false end
local function trick(s, mode) begin(s, mode) s.ev.board_trick = mode end

local function jump(s, high, held) -- EXE: a new arc from here ; s.vel is what he takes along
	begin(s, "board_jump")
	Board.L.arc_start(s, high, s.y)
	s.held, s.released = held and true or false, false
	s.ev.launch = true
end
local function lift(s, w, mode) -- the script's obj_jump_direct: with what he has really moved
	trick(s, mode)
	s.vel.x, s.vel.z = w.mx or s.vel.x, w.mz or s.vel.z
	Board.L.arc_start(s, Board.LIFT[mode], s.y)
	let_go(s)
end

-- what the last move came to
local function result(s, b, w)
	local L, step = Board.L, Board.L.P("physStep")
	local got, req, at = w.got_dz or 0, w.req_dz or 0, MOTION[s.mode].at
	s.y = s.y + got
	s.ceiling_hit = false
	if at == "air" then
		s.ceiling_hit = req > 0 and got / req < L.P("ceilingStop")
		if L.touched_down(w, got, req) then -- EXE
			begin(s, "board_land")
			s.gfr = -step -- (its first step shows GFR 0, as the Land on foot)
			b.fast = (w.moved or 0) >= Board.QUICK
			s.vel.y, s.ceiling_hit, s.last_drop = 0, false, 0
			let_go(s)
			s.ev.landed = true
		end
	elseif at == "ground" then
		if w.on_ground == false then -- the ordinary walk-off (core/loco.lua leave_ground)
			local cap, v = L.P("walkoffCarryMax"), sqrt(s.vel.x * s.vel.x + s.vel.z * s.vel.z)
			if v > cap then s.vel.x, s.vel.z = s.vel.x * cap / v, s.vel.z * cap / v end
			L.arc_start(s, 0, s.y)
			if (s.last_drop or 0) > 0 then
				local G = L.P("gravity")
				s.air = s.last_drop / step / G
				s.arc.base = s.y + 0.5 * G * s.air * s.air
			end
			begin(s, "board_fall")
			s.gfr = -step
			let_go(s)
			s.ev.walkoff = true
		else
			s.last_drop = got < 0 and -got or 0
		end
	end
end

-- EXE: which motion, how fast he may be. g0 = the clock before this step
local function ride(s, b, speed, dir, moved, g0)
	local m, r = s.mode, MOTION[s.mode]
	local over = m == "board_flip" or m == "board_land"
	local fresh = m == "board_idle" or over and s.gfr >= r.frames -- (KH2's idle is queued behind those two)
	local takes = not over or fresh or r.still ~= nil and s.gfr >= r.still -- ranges 0 / 2
	local round = not over and s.gfr >= r.frames and floor(g0 / r.frames) ~= floor(s.gfr / r.frames) -- the motion has come round in this step
	local function to(mode) if takes and s.mode ~= mode then begin(s, mode) end end
	if speed <= 0 then
		if moved < Board.STAND then
			b.pushed = false
			s.vel.x, s.vel.z = 0, 0
			if m ~= "board_land" or fresh then to("board_idle") end
		elseif fresh or m == "board_push" or round then
			to("board_roll")
			if moved < Board.AGAIN then b.pushed = false end
		elseif LEANS[m] then
			to("board_roll")
		end
	elseif m == "board_push" then
		if not round then return end
		b.pushed = true
		if moved >= Board.QUICK then
			b.fast = true
			to("board_roll")
		end
	elseif fresh or not b.pushed then
		b.fast = false
		to("board_push")
	else
		local off = Board.L.wrap(atan2(s.vel.x, s.vel.z) - dir)
		local lean = Board.FAST.turn * Board.LEAN
		to(off > lean and "board_leana" or off < -lean and "board_leanb" or "board_roll")
	end
end

-- EXE
local function roll(s, b, speed, dir, step)
	local L, v = Board.L, s.vel
	local row = b.fast and Board.FAST or Board.PUSH
	if speed > 0 then
		s.want_yaw = L.wrap(dir)
		s.yaw = L.step_turn(s.yaw, s.want_yaw, 2 * row.turn * step)
		local k = Board.KEEP * sqrt(v.x * v.x + v.z * v.z) + (1 - Board.KEEP) * row.speed
		v.x, v.z = sin(s.yaw) * k, cos(s.yaw) * k
	else
		s.yaw = L.step_turn(s.yaw, s.want_yaw, row.turn * step)
		local d = sqrt(v.x * v.x + v.z * v.z)
		local k = d > 0 and abs(v.x * sin(s.yaw) + v.z * cos(s.yaw)) < COS * d and Board.BRAKE or Board.ROLL
		v.x, v.z = v.x * k, v.z * k
	end
	v.y = 0
	return { x = v.x * step, y = 0, z = v.z * step }
end

-- EXE: his jump's own rules (core/loco.lua) with Board.AIR
local function fly(s, speed, dir, step)
	local L, v, m = Board.L, s.vel, s.mode
	local hop, early = L.P("hopMin"), L.P("apexEarly")
	if (m == "board_spin" or m == "board_walk") and s.gfr >= MOTION[m].frames then begin(s, "board_fall") end
	if s.ceiling_hit and hop < s.air and s.air < s.arc.apex then
		L.arc_start(s, 0, s.y)
		let_go(s)
		if s.mode == "board_jump" then begin(s, "board_fall") end
		s.ev.ceiling = true
	end
	s.ceiling_hit = false
	if s.released and hop < s.air and s.air < s.arc.apex - early then
		L.arc_start(s, L.P("shortHop"), L.arc_at(s.arc, max(s.air, hop + 2)))
		let_go(s)
		if s.mode == "board_jump" then begin(s, "board_fall") end
		s.ev.short_hop = true
	elseif s.arc.apex <= s.air + early then
		let_go(s)
		if s.mode == "board_jump" then begin(s, "board_fall") end
	end
	s.air = s.air + step
	if speed > 0 then
		local k = L.P("airKeep")
		v.x, v.z = k * v.x + (1 - k) * sin(dir) * Board.AIR, k * v.z + (1 - k) * cos(dir) * Board.AIR
		s.want_yaw = L.wrap(dir)
	else
		local k = L.P("airBrake")
		v.x, v.z = v.x * k, v.z * k
	end
	s.yaw = L.step_turn(s.yaw, s.want_yaw, L.P("turnSpeed") * step)
	local dy = max(L.arc_at(s.arc, s.air) - s.y, -L.P("fallMax") * step)
	v.y = dy / step
	return { x = v.x * step, y = dy, z = v.z * step }
end

local function off_rail(s, b, why)
	b.rail, b.on = 0, false
	s.ev.board_rail_end = why
end
-- EXE (onto it), EXE (along it) -> the move, how far up the rail is | nil: he is off it now
local function along(s, b, w, step)
	local R, L, p = Board.RAIL, Board.L, w.pos
	local function lost()
		off_rail(s, b, "blocked")
		L.arc_start(s, 0, s.y)
		let_go(s)
		s.vel.y = 0
		begin(s, "board_fall")
	end
	if not w.track or not p then return lost() end
	local x, y, z, tx, tz, ty, len = w.track(b.rail, b.s)
	if not x then return lost() end
	if not b.on then
		local k = min(1, s.gfr / R.glide)
		k = sin(k * math.pi / 2)
		local f = b.from
		local gx, gy, gz = f.x + (x - f.x) * k, f.y + (y - f.y) * k, f.z + (z - f.z) * k
		b.on = s.gfr >= R.glide or s.gfr > 0 and abs(y - p.y) < R.high and (x - p.x) ^ 2 + (z - p.z) ^ 2 < R.wide ^ 2
		if b.on then gx, gy, gz = x, y, z end
		s.vel.x, s.vel.y, s.vel.z = (gx - p.x) / step, (gy - p.y) / step, (gz - p.z) / step
		return { x = gx - p.x, y = gy - p.y, z = gz - p.z }, y - p.y
	end
	if (x - p.x) ^ 2 + (z - p.z) ^ 2 > R.speed ^ 2 or abs(y - p.y) > R.off then return lost() end -- something stood in the way (ours: KH2's rails are free)
	local function face(way)
		if tx * tx + tz * tz > 1e-9 then s.yaw = atan2(tx * way, tz * way) end
		s.want_yaw = s.yaw
	end
	face(b.dir)
	local ex, _, ez = w.track(b.rail, b.dir == 1 and len or 0)
	if (ex - p.x) ^ 2 + (ez - p.z) ^ 2 < R.last ^ 2 then
		s.vel.x, s.vel.z = tx * b.dir * R.speed, tz * b.dir * R.speed
		off_rail(s, b, "end")
		jump(s, Board.JUMP, false)
		return nil
	end
	b.s = max(0, min(len, b.s + b.dir * R.speed * step))
	local nx, ny, nz = w.track(b.rail, b.s)
	s.vel.x, s.vel.y, s.vel.z = (nx - p.x) / step, (ny - p.y) / step, (nz - p.z) / step
	return { x = nx - p.x, y = ny - p.y, z = nz - p.z }, ny - p.y
end

-- one press a step ; none is kept (KH2 has no buffer) -> "off"
local function command(s, b, input, w, speed, dir)
	local r, i = MOTION[s.mode], input.board
	if s.gfr < r.free or r.at == "rail" and not b.on then return end
	if i.grind and r.at ~= "rail" and w.rail and w.pos then
		begin(s, "board_grind")
		b.rail, b.s, b.dir, b.on = w.rail.id, w.rail.s, w.rail.dir, false
		b.from = { x = w.pos.x, y = w.pos.y, z = w.pos.z }
		let_go(s)
		s.ev.board_rail = b.rail
	elseif input.jump_pressed then
		if r.at == "air" then return lift(s, w, "board_walk") end
		if r.at == "rail" then
			s.vel.x, s.vel.z = w.mx or s.vel.x, w.mz or s.vel.z
			off_rail(s, b, "cmd")
			return jump(s, Board.RAIL.pop, false)
		end
		local want = speed > 0 and (b.fast and Board.FAST.speed or Board.PUSH.speed) or 0 -- EXE: his own speed, when it is more
		if want > 0 and sqrt(s.vel.x ^ 2 + s.vel.z ^ 2) <= want then s.vel.x, s.vel.z = sin(dir) * want, cos(dir) * want end
		jump(s, Board.JUMP, input.jump_down)
	elseif i.attack then
		if r.at == "ground" then return trick(s, "board_flip") end
		if r.at == "rail" then off_rail(s, b, "cmd") end
		lift(s, w, "board_spin")
	elseif i.square then
		if r.at == "ground" then return "off" end
		trick(s, r.at == "air" and "board_grab" or "board_stand")
	end
end

local function start(s, b) -- EXE
	Board.L.set_mode(s, "board_idle") -- (a swing or a spell in its free frames ends here: else its blade went on hitting, on foot again afterwards)
	b.fast, b.pushed, b.on, b.rail = false, false, false, 0
	s.vel.x, s.vel.y, s.vel.z, s.want_yaw = 0, 0, 0, s.yaw
	let_go(s)
	s.push.v, s.land_age, s.takeoff, s.no_steer, s.ceiling_hit, s.last_drop = 0, -1, 0, 0, false, 0
	s.hjump, s.jump_seq, s.roll_air, s.bank, s.adodge_ok = false, "jump", false, nil, false
	s.d74, s.d75, s.cmd_lock = 0, 0, 0
	s.ev.board_on = true
end
local function leave(s, b, why, w) -- the rest of this step is the ordinary one's: a fall goes on as his own
	local at = MOTION[s.mode].at
	if at == "rail" then
		off_rail(s, b, "cmd")
		Board.L.arc_start(s, 0, s.y + (w.got_dz or 0))
	end
	Board.L.set_mode(s, at == "ground" and "idle" or "fall")
	let_go(s)
	b.fast, b.pushed = false, false
	s.ceiling_hit, s.land_age, s.takeoff, s.adodge_ok = false, -1, 0, false -- (no Aerial Dodge on top of the board's jump: ours)
	s.ev.board_off = why
end

function Board.step(s, input, world)
	local L, w, i = Board.L, world or Board.L.GROUND, input.board
	local on, b = MOTION[s.mode] ~= nil, s.board
	if not b then b = Board.new() s.board = b end
	s.ev = {}
	local want = nil
	if i and i.q and i.q.seq ~= b.done then b.done, want = i.q.seq, i.q.req end
	local fresh = false
	local hit = input.hit
	if not on then
		if want ~= Board.REQ.on and want ~= Board.REQ.hop then return nil end
		local q, k = input.drive, input.block
		local why = not i.on and "off" or (s.form or 0) ~= 0 and "form" or (L.aloft(s) or w.on_ground == false) and "air"
			or (hit or q and q.seq ~= nil and q.seq ~= (s.drive_done or 0) or k and k.seq ~= nil and k.seq ~= (s.block_done or 0) or not L.free(s)) and "busy" or nil
		if why then
			s.ev.board_refused = why
			return nil
		end
		s.y = s.y + (w.got_dz or 0)
		start(s, b)
		fresh = true
	elseif not (i and i.on) or (s.form or 0) ~= 0 then
		leave(s, b, "off", w)
		return nil
	elseif want == Board.REQ.off then
		leave(s, b, "menu", w)
		return nil
	end
	s.hit_result, s.block_result = nil, nil
	if hit then
		local c = L.class(hit.react)
		if hit.react == L.REBOUND or (s.iframes or 0) > 0 or (s.guard_inv or 0) > 0 then
			s.hit_result = false
		elseif c == 0 then
			s.hit_result = "none"
		elseif c == 1 then
			s.hit_result = L.hit(s, hit)
		else
			leave(s, b, "hit", w)
			return nil
		end
		s.ev.hit = true
	end
	local step = L.P("physStep")
	s.guard_inv, s.iframes, s.cmd_lock = max(0, (s.guard_inv or 0) - step), max(0, (s.iframes or 0) - step), max(0, (s.cmd_lock or 0) - step)
	-- what else was asked of him: none of it on the board
	local k, q = input.block, input.drive
	if k and k.seq ~= nil and k.seq ~= (s.block_done or 0) then s.block_done, s.block_result, s.ev.block = k.seq, "late", true end
	if q and q.seq ~= nil and q.seq ~= (s.drive_done or 0) then
		s.drive_done = q.seq
		if (q.form or 0) >= LIMIT then s.ev.limit_refused = "form" else s.ev.drive_refused = (q.form or 0) == 0 and "noform" or "busy" end
	end
	if input.item then s.ev.item_refused = "busy" end

	if not fresh then result(s, b, w) end
	local g0 = s.gfr
	if not fresh then s.gfr = g0 + step + (input.kh2clock and g0 == 0 and L.P("firstFrameSkip") or 0) end
	if s.held and not input.jump_down then s.held, s.released = false, true end
	local stick = input.stick
	local speed, dir = L.intent(stick), (input.cam_yaw or 0) + (stick and stick.dir or 0)
	if not fresh and command(s, b, input, w, speed, dir) == "off" then
		leave(s, b, "button", w)
		s.done = true -- (what the last move came to is in his state already: Loco's own step must not take it once more)
		return nil
	end
	local mv, up
	if MOTION[s.mode].at == "rail" then mv, up = along(s, b, w, step) end
	if not mv and MOTION[s.mode].at == "air" then mv = fly(s, speed, dir, step) end
	local air = mv ~= nil
	if not mv then
		local still = MOTION[s.mode].still
		if still and s.gfr < still then speed = 0 end
		ride(s, b, speed, dir, fresh and 0 or w.moved or 0, g0)
		mv = roll(s, b, speed, dir, step)
	end
	s.gun_face = s.yaw
	local edge = nil
	if s.push.v ~= 0 then -- (a mere push, as on foot)
		if not air then edge = L.P("edgeProbe") end
		local d = L.push_step(s.push)
		mv.x, mv.z = mv.x + s.pdir.x * d, mv.z + s.pdir.z * d
	end
	-- rail: cm from him up to the rail he is on or on his way to (sh_move.lua CV.OnRail)
	return { move = mv, anim = s.mode, air = air, edge = edge, split = not air or nil, rail = MOTION[s.mode].at == "rail" and up or nil }
end

return Board
