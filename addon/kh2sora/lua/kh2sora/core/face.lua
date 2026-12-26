-- Sora's moving face (user 2026-12-16): KH2's eye and mouth scripts, pure (no GMod globals). Data: gen/face.lua (builder/gmod/face.py, all DATA:
-- the TEXA blocks of P_EX100*.mdlx and range trigger 23 of the .mset). Glue: cl_face.lua.
--   Face.slots(body, motion, gfr) -> eyes' script, mouth's script   from 0; what the motion's ranges say at this frame (a <= gfr < b, b = -1: to
--     the end; of two for the same block the later row), else the block's default: the blink
--   Face.step(st, block, script, dt, rnd) -> picture from 0 | nil     st = {} per Sora and block, dt = GFR since the last call, rnd(a, b) = a whole
--     number; nil = the skin as it is. Another script starts at its first row. That a script's frames are GFR is a GUESS (the blink: 8 frames, then 30 .. 240)
--   Face.turned(eyes) -> the same block with the two looks to the side swapped: Roxas' eyes for Sora's motions. The eye picture lies the other way round
--     on Sora's face than on Roxas' (DATA: the UVs of both models), so the same number is Sora's one side and Roxas' other
--   Face.size(top, px, now) -> 1 | 2 | 4 .. top     how many times the small skin's size his painted copy is (a build with the PC version's sharper faces, user, 2026-12-26:
--     gen/face.lua hd = top, the biggest it has). px = points of the screen a unit has at him (nil: not known), now = the size he has (nil: none yet). As small as the screen
--     allows: the copy has no smaller versions of itself, a bigger one than needed would flicker (KH2's camera: size 1; 2 from about 85 units on, 4 from 43)
--   Face.share(list)     list = { { top, px, now } .. }: sets size of each, Face.size as far as the places go (Face.PLACES), the nearest on the screen first; none: he is not
--     among the Face.MOST nearest. Who has a place keeps it until another is a quarter nearer; a free one is taken at once
local Face = {}
Face.MOST = 8 -- moving faces at once (ours)
Face.PER_UNIT = 11 -- points of the small skin a unit of a face has (measured on the meshes: Sora 11, Roxas 9, Axel 13, Christmas Town 14)
Face.PLACES = { 8, 4, nil, 2 } -- how many copies of size 1, 2, 4 there are at most: 14 MB of video memory for Sora's 256 x 256
local SHOW, SKIN, JUMP = 0, 1, 2 -- 3 = stop: what is shown stays

function Face.slots(body, motion, gfr)
	local e, m = body.eyes.dfl, body.mouth.dfl
	for _, r in ipairs(body.motion[motion] or {}) do
		if gfr >= r[1] and (r[2] < 0 or gfr < r[2]) then
			e, m = body.eyes.slot[r[3]] or e, body.mouth.slot[r[3]] or m
		end
	end
	return e, m
end

function Face.step(st, block, script, dt, rnd)
	local s = block.script[script + 1]
	if not s then return nil end
	if st.script ~= script then
		st.script, st.i, st.left, st.pic = script, 0, 0, nil
	else
		st.left = st.left - dt
	end
	for _ = 1, 64 do -- (a script that is only jumps ends here)
		if st.i > 0 and st.left > 0 then break end
		st.i = st.i + 1
		local r = s[st.i]
		if r and r[1] == JUMP then
			st.i = st.i + r[4]
			r = s[st.i]
		end
		if not r or r[1] ~= SHOW and r[1] ~= SKIN then
			st.left = math.huge
			break
		end
		st.pic = r[1] == SHOW and r[4] or nil
		st.left = math.max(st.left, -60) + (r[2] < r[3] and rnd(r[2], r[3]) or r[2])
	end
	return st.pic
end

function Face.size(top, px, now)
	local s = 1
	if not px then return s end
	while s < top and px > s * Face.PER_UNIT do s = s * 2 end
	if now and s < now and now <= top and px > now / 2 * Face.PER_UNIT * 0.85 then return now end -- (not to and fro at the border)
	return s
end

local order, left = {}, {}
local function rank(f) return (f.px or 0) * (f.now == 4 and 1.95 or f.now == 2 and 1.56 or f.now and 1.25 or 1) end -- (1.25 for each step)
local function nearer(a, b)
	if a.rank ~= b.rank then return a.rank > b.rank end
	return a.i < b.i
end
function Face.share(list)
	for i = #order, 1, -1 do order[i] = nil end
	for i, f in ipairs(list) do f.i, f.rank, f.size, order[i] = i, rank(f), nil, f end
	table.sort(order, nearer)
	for s, n in pairs(Face.PLACES) do left[s] = n end
	for i = 1, math.min(#order, Face.MOST) do
		local f = order[i]
		local s = Face.size(f.top or 1, f.px, f.now)
		while s > 1 and (left[s] or 0) <= 0 do s = s / 2 end
		left[s] = left[s] - 1
		f.size = s
	end
end

local SIDES = { [1] = 3, [3] = 1 } -- DATA: both atlases (0 up, 1 a side, 2 down, 3 the other side); all others look ahead
function Face.turned(eyes)
	local out = {}
	for k, v in pairs(eyes) do out[k] = v end
	out.script = {}
	for i, s in ipairs(eyes.script) do
		out.script[i] = {}
		for j, r in ipairs(s) do out.script[i][j] = r[1] == SHOW and SIDES[r[4]] and { r[1], r[2], r[3], SIDES[r[4]] } or r end
	end
	return out
end

return Face
