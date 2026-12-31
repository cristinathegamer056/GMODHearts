-- Pure helpers of the move glue (Task 12, sh_move.lua / cl_input.lua). No GMod globals.
-- Under GMod: local M = include("kh2sora/core/movemath.lua"). Under LuaJIT tests: require("kh2sora.core.movemath").
--
-- Axes. KH2 / core/loco.lua: vectors {x, y, z} in KH cm, y up, z = the yaw-0 direction, x = the yaw +pi/2 direction;
-- yaw = atan2(x, z), so +pi/2 is to the RIGHT of yaw 0 (clockwise seen from above).
-- GMod: yaw in degrees, counter-clockwise seen from above (0 = +x, +90 = +y = LEFT of +x), z up.
-- So: KH yaw = -rad(GMod yaw); GMod x = KH z, GMod y = -KH x, GMod z = KH y. Lengths go through core/units.lua.
local Units, Params
if include then
	Units = include("kh2sora/core/units.lua")
	assert(Units, "kh2sora: units.lua failed to load")
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Units = require("kh2sora.core.units")
	Params = require("kh2sora.core.params")
end

local PI = math.pi
local M = {}

-- Same boundary as Loco.wrap and FieldCam.wrap (KH2 EXE): into [-PI, PI], both ends kept as they come.
local function wrap(a)
	while a > PI do a = a - 2 * PI end
	while a < -PI do a = a + 2 * PI end
	return a
end
M.wrap = wrap

-- GMod yaw (degrees) -> KH2 yaw (radians, the convention core/loco.lua's cam_yaw / state.yaw use).
function M.cam_yaw(gmod_deg)
	return wrap(-math.rad(gmod_deg or 0))
end

-- KH2 yaw (radians) -> GMod yaw (degrees, (-180, 180]).
function M.gmod_yaw(kh_rad)
	local d = -math.deg(kh_rad or 0)
	while d > 180 do d = d - 360 end
	while d <= -180 do d = d + 360 end
	return d
end

-- KH vector (KH cm) -> GMod components (units).
function M.to_gmod(v)
	return Units.khcm_to_u(v.z), Units.khcm_to_u(-v.x), Units.khcm_to_u(v.y)
end

-- GMod components (units) -> KH vector (KH cm).
function M.from_gmod(gx, gy, gz)
	return { x = -Units.u_to_khcm(gy), y = Units.u_to_khcm(gz), z = Units.u_to_khcm(gx) }
end

-- The field camera (cl_camera.lua, core/fieldcam.lua) uses this same mapping (project decision): its eye sits at
-- look + (sin yaw, 0, cos yaw) * dist with yaw in KH2's clockwise convention, so camera yaw + = the eye swings
-- clockwise seen from above = the view turns RIGHT (GMod yaw goes down).
-- Mouse counts (InputMouseApply x, y; x + = mouse right) -> KH2 camera input in rad, GMod's own scale
-- (m_yaw / m_pitch deg per count x sensitivity). Mouse right = yaw up = view right, GMod's convention.
-- Mouse down (y +) = farther (GUESS, KH2 PC's mouse camera not traced).
function M.cam_mouse(x, y, m_yaw, m_pitch, sens)
	return math.rad((x or 0) * (m_yaw or 0) * (sens or 0)), math.rad((y or 0) * (m_pitch or 0) * (sens or 0))
end

-- Right stick (KH2 axes, x + = right, y + = up) -> FieldCam yaw_in / pitch_in. project decision: the straight Dusklight
-- port, yaw_in = +rx in KH2's own frame (stick right = yaw up = view right). EXE: yaw += on logical pad
-- bit 0x200000 (= right stick RIGHT, raw 0x10000 via the context-1 remap EXE) when the config bit
-- +0x41a4 bit 7 is 0 (Normal; 1 = Reverse swaps the bits, EXE). We play Normal.
-- KH2 PC's mouse (EXE) feeds the same right-stick bytes, so mouse right = stick right (our notes).
function M.cam_stick(rx, ry)
	return rx or 0, ry or 0
end

-- The GMod yaw (degrees) of a view from eye to look (both KH vectors).
function M.view_gmod_yaw(eye, look)
	local gx, gy = M.to_gmod({ x = look.x - eye.x, y = 0, z = look.z - eye.z })
	return math.deg(math.atan2(gy, gx))
end

-- Ground slope (our notes "Ground slopes"; EXE, ref 1.4 line 171 / 16.3): KH2 keeps the 3D
-- length of the ground move on a slope, so the horizontal speed drops by cos(slope). Takes the level move (mx, my)
-- (any unit) and the floor normal n (unit length, GMod axes); returns the move in the floor plane with the same 3D
-- length and the same heading. A normal that is not a floor (nz <= 0) or a zero move gives the level move.
function M.on_floor(mx, my, nx, ny, nz)
	local len = math.sqrt(mx * mx + my * my)
	if len == 0 or not nz or nz <= 0 then return mx, my, 0 end
	local mz = -(nx * mx + ny * my) / nz -- the point (mx, my, mz) lies in the plane through 0
	local l3 = math.sqrt(mx * mx + my * my + mz * mz)
	local k = len / l3
	return mx * k, my * k, mz * k
end

-- The stick in the user command (cl_input.lua -> sh_move.lua): raw -1..1 x 10000, forward = y (+1 up), side = x
-- (+1 right). Not a speed: the Move hook decodes it and runs it through core/stick.lua.
M.STICK_SCALE = 10000

local function clamp1(v)
	if type(v) ~= "number" or v ~= v then return 0 end
	if v > 1 then return 1 elseif v < -1 then return -1 end
	return v
end

function M.encode_stick(x, y)
	return clamp1(y) * M.STICK_SCALE, clamp1(x) * M.STICK_SCALE
end

-- forward, side (as the command carries them) -> x, y
function M.decode_stick(forward, side)
	local x = clamp1((tonumber(side) or 0) / M.STICK_SCALE)
	local y = clamp1((tonumber(forward) or 0) / M.STICK_SCALE)
	return x, y
end

-- Keyboard = a digital stick (square gate: a diagonal is (+-1, +-1)); the walk key = Params.walkTilt (0.5, GUESS: no
-- KH2 PC keyboard mapping traced; past the 60/127.5 dead zone and below the 0.8 run line).
M.WALK_TILT = Params.walkTilt.value
function M.keyboard_stick(fwd, back, left, right, walk)
	local x = (right and 1 or 0) - (left and 1 or 0)
	local y = (fwd and 1 or 0) - (back and 1 or 0)
	if walk then x, y = x * M.WALK_TILT, y * M.WALK_TILT end
	return x, y
end

-- our notes (GUESS) and its Reflect fix (kh2sora_feature_propoverlap): may a hull trace that STARTS inside
-- an entity of this kind ignore it? "actor" (NPC / NextBot / player): always (row 27). "physics" (a non-world entity
-- with a physics object, e.g. a blocked thrown crate left overlapping Sora): only with props_on; otherwise the floor
-- trace started solid, found no floor and the walk-off turned the Reflect into a fall. "world" / "other": never.
-- review-reflect C1 / I1: the "physics" kind = a FREE physics prop only, decided from data both realms have (the class
-- name and the networked move type; GetPhysicsObject is NULL on a client, and on the server nearly every solid has
-- one): prop_physics* / func_physbox* moving by VPhysics, not a vehicle. Doors, brushes, trains, dynamic props, ragdolls
-- and vehicles stay solid ("other").
-- A door that turns is a kind of its own, "door" (a player's film, 2026-12-28: he opened one, ran through, it swung into him and he hung there, for the hull that starts in
-- it could go nowhere and found no floor): solid from outside, but one that has him inside lets him walk out, with props_on. Doors that slide stay "other": a lift is one
local DOORS = { prop_door_rotating = true, func_door_rotating = true }
local PHYS_CLASS = { "^prop_physics", "^func_physbox" }
function M.prop_kind(class, vphysics, vehicle)
	if DOORS[class] then return "door" end
	if type(class) ~= "string" or not vphysics or vehicle then return "other" end
	for _, pat in ipairs(PHYS_CLASS) do
		if class:find(pat) then return "physics" end
	end
	return "other"
end

function M.overlap_skips(kind, props_on)
	return kind == "actor" or (props_on == true and (kind == "physics" or kind == "door"))
end

-- P2 (kh2sora_feature_actorpush): KH2's actor push-out (EXE, called per actor pair by the move solve
-- EXE BEFORE the map collision). A push body is an ellipsoid (collision shape 0: radius r across, half-height h
-- up); two overlap when their centre distance scaled by (r sum, h sum, r sum) is under 1 (EXE). The depth
-- (EXE) is horizontal only: to the ellipse's edge at that height, times (r sum + margin) / r sum (margin
-- EXE = 5 cm). dx, dy, dz = B's centre - A's (GMod u, z up); rs, hs, margin in u. -> px, py (A -> B) or nil.
-- The same centre: KH2 pushes along its +x (= GMod -y) by r sum + margin.
function M.push_pen(dx, dy, dz, rs, hs, margin)
	local nx, ny, nz = dx / rs, dy / rs, dz / hs
	if nx * nx + ny * ny + nz * nz >= 1 then return nil end
	local h2 = nx * nx + ny * ny
	local k = rs + margin
	if h2 <= 0 then return 0, -k end
	local f = (math.sqrt(math.abs((1 - nz * nz) / h2)) - 1) * k
	return nx * f, ny * f
end

-- The same for one who came by `way` to where he is now (d away: x, y, z), `move` = what Sora goes in this step (KH, cm), in n frames: KH2 adds both frame by frame and solves the bodies' push
-- after each (EXE). fa = Sora's share of a push. -> the whole pen | nil (they never touched)
function M.push_way(way, d, move, n, rs, hs, margin, fa)
	local mx, my = M.to_gmod(move)
	n = math.max(n, math.ceil(math.sqrt(way.x * way.x + way.y * way.y) / (0.8 * rs))) -- (ours: his places and Sora's are not told in the same tick, so a frame can hold more than one's way)
	local sx, sy, hit = 0, 0, false
	for i = 1, n do
		local k = i / n
		local px, py = M.push_pen(d.x - way.x * (1 - k) - mx * k + sx * fa, d.y - way.y * (1 - k) - my * k + sy * fa, d.z - way.z * (1 - k), rs, hs, margin)
		if px then sx, sy, hit = sx + px, sy + py, true end
	end
	if hit then return sx, sy end
end

-- EXE: A moves by -pen x fa, B by +pen x fb, from the weights (EXE: objentry +0x50, the
-- "Weight" field, PUBLIC OpenKH; Sora P_EX100 = 100, DATA). An immovable actor (EXE: weight 0, among other
-- flags not modelled here) takes none of it; both immovable: KH2 drops the push gathered so far (cancel = true).
function M.push_split(wa, wb)
	local ia, ib = not (wa > 0), not (wb > 0)
	if ia and ib then return 0, 0, true end
	if ib then return 1, 0 end
	if ia then return 0, 1 end
	return wb / (wa + wb), wa / (wa + wb)
end

-- npchead work: is a jump of his origin WITH height (dz, jl across) the engine's physics shadow, kept outside an actor's box?
-- KH2's actors never carry or stop each other (the push above is horizontal only, the floor test is the map's, EXE):
-- Sora coming down on one slides off its side while he falls through. The shadow stays on the actor's top instead (or under its
-- bottom) and drags his origin there. feet, head = his hull's ends where the mover has him; bot, top = the actor's box; ox, oy = how far
-- the two boxes overlap across; slack, max = the level rule's. True only towards that top / bottom and not past it.
-- A jump over max (a strider, an antlion guard: he is far under its top before he is out at its side): only straight up / down (jl within
-- slack) and no longer than the body is high. A real teleport would have to end inside the same body, right over / under where he was.
local RISE_SKIN = 6 -- u (GUESS: the shadow was seen up to 4.7 u over a citizen's top, npchead_mp 2026-12-15; its bounce as he falls onto it)
function M.shadow_rise(dz, jl, feet, head, bot, top, ox, oy, slack, max)
	if ox <= -slack or oy <= -slack or jl > math.max(ox, oy, 0) + slack then return false end
	if math.abs(dz) > max and (jl > slack or math.abs(dz) > top - bot + RISE_SKIN) then return false end
	if feet >= top or head <= bot then return false end
	if dz > 0 then return feet + dz <= top + RISE_SKIN end
	return dz < 0 and head + dz >= bot - RISE_SKIN
end

-- C4 (kh2sora_feature_chaintime): the frame after the last physics step that reads a press made at a tick's start, the
-- clock then being rest whole GFR + frac past that step: the next frame (ceil), at least 1 (the step itself has run)
function M.press_frame(rest, frac)
	return math.max(1, math.ceil(rest + frac - 1e-6))
end

-- GFR waiting for a physics step: (rest + gfr) -> number of steps of `step` GFR, the GFR left over.
function M.take_steps(rest, gfr, step)
	local total = (rest or 0) + (gfr or 0)
	local n = math.floor(total / step)
	return n, total - n * step
end

-- One NetworkVar holds both the whole GFR left over (0 or 1) and the clock's fraction: value = rest + frac.
function M.clock_split(v)
	if type(v) ~= "number" or v ~= v or v < 0 then return 0, 0 end
	local rest = math.floor(v)
	local frac = v - rest
	if rest > 1 then rest = 1 end
	return rest, frac
end

function M.clock_join(rest, frac)
	return rest + frac
end

return M
