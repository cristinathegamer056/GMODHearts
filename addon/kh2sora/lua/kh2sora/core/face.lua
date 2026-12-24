-- Sora's moving face (user 2026-12-16): KH2's eye and mouth scripts, pure (no GMod globals). Data: gen/face.lua (builder/gmod/face.py, all DATA:
-- the TEXA blocks of P_EX100*.mdlx and range trigger 23 of the .mset). Glue: cl_face.lua.
--   Face.slots(body, motion, gfr) -> eyes' script, mouth's script   from 0; what the motion's ranges say at this frame (a <= gfr < b, b = -1: to
--     the end; of two for the same block the later row), else the block's default: the blink
--   Face.step(st, block, script, dt, rnd) -> picture from 0 | nil     st = {} per Sora and block, dt = GFR since the last call, rnd(a, b) = a whole
--     number; nil = the skin as it is. Another script starts at its first row. That a script's frames are GFR is a GUESS (the blink: 8 frames, then 30 .. 240)
--   Face.turned(eyes) -> the same block with the two looks to the side swapped: Roxas' eyes for Sora's motions. The eye picture lies the other way round
--     on Sora's face than on Roxas' (DATA: the UVs of both models), so the same number is Sora's one side and Roxas' other
local Face = {}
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
