-- KH2's ledge grab (user 2026-12-16): the HANG ACTION (motion 7 = A100) and the climb (motion 8 = A101). Pure: no GMod globals.
-- Under GMod: local Ledge = include("kh2sora/core/ledge.lua"). Units: KH cm, GFR; a physics step = 2 GFR. Modes hang / climb (core/loco.lua).
--   EXE (the JUMP tick asks first), EXE (the test), EXE (in, tick, jump), read 2026-12-16:
--   * asked when the airtime > apex + 6, or > 15 in a fall from rest (a walk-off);
--   * his hands = feet + HangHeight 150. The edge lies from HangRangeH 30 above to HangRangeL 60 below them, at most HangRangeXZ 20 past his body
--     radius 90 away, on any side of him (no test of facing or stick), the floor under him at least HangMargin 210 below the edge;
--   * he is put at the edge: the radius out along the wall's normal, the edge at his hands, facing the wall;
--   * stick up on the pad (any amount, not turned by the camera) = the climb, its root move up 200 / forward 110 cm, then Fall; jump = drop
--     (a fall from rest) from GFR 16 (A100 range 1); the edge gone = the same drop. No other command.
--   GUESS: no second grab before the floor (KH2's +0x124 bit 14, its setter not read), only out of Jump / Fall (not an air swing, +0x18C & 0x1C).
--   Ledge.due(s) -> bool            may he grab on this step (the mover then looks for an edge)
--   Ledge.fits(e) -> bool, why      e = { top = the edge over his feet, dist = to the wall, floor = from his feet down to the floor (nil = none near) } cm
--   Ledge.up(stick) -> bool         core/stick.lua's { mag, dir }, dir 0 = up
--   Ledge.ready(root) -> bool       this build has the climb's root move (gen/rootmotion.lua climb; an older build: no grab at all)
--   Ledge.reach(), Ledge.radius() cm
local Params
if include then Params = include("kh2sora/core/params.lua") else Params = require("kh2sora.core.params") end
local Ledge = { MODES = { hang = true, climb = true } }
local function P(k) return Params[k].value end

function Ledge.radius() return P("kh2BgRadius") end
function Ledge.reach() return P("hangRangeXZ") + P("kh2BgRadius") end
function Ledge.ready(root) return root ~= nil and root.y ~= nil and root.z ~= nil end

function Ledge.due(s)
	if s.hang_off or not (s.mode == "fall" or s.mode == "jump" and s.takeoff <= 0) then return false end
	if s.arc.apex <= 0 then return s.air > P("hangFlatAir") end
	return s.air > s.arc.apex + P("hangApexPlus")
end

function Ledge.fits(e)
	local over = e.top - P("hangHeight")
	if over > P("hangRangeH") then return false, "high" end
	if over < -P("hangRangeL") then return false, "low" end
	if e.dist > Ledge.reach() then return false, "far" end
	if e.floor and e.top + e.floor < P("hangMargin") then return false, "floor" end
	return true
end

function Ledge.up(stick)
	return stick ~= nil and (stick.mag or 0) > 0 and math.cos(stick.dir or 0) > 1e-3
end

return Ledge
