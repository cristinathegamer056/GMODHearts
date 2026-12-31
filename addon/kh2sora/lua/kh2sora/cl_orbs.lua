-- KH2's Drive, HP and MP orbs on a client (entities/kh2sora_driveorb.lua is the server's half; core/orbs.lua the numbers).
-- Look: the element "orb" of this build's gen/fx.lua (builder/gmod/prizefx.py, KH2's own obj/PRIZE.mdlx: a yellow ball under a spinning swirl of light,
--   30 pictures a second, always facing the camera; no light on the ground and no shadow, KH2 has none), drawn by cl_fx.lua as every other KH2 effect, all
--   orbs in one go, the farthest first. A build from before it: KH2Sora.OrbLook() is nil and the entity draws its old glow.
-- HP and MP orbs (NetworkVar Sort): the elements "hporb" and "mporb", their own sounds (core/orbs.lua SORTS), the same glow on him.
-- Taken: the entity's Taker is set (the points were given at that moment). Each client then lets it fly round and into him (Orbs.fly: from where it is
--   seen to where he is drawn), plays se000 #31 there, and ties KH2's glow to him (elements "orbglow" / "orbglow_big").
-- Its way: the server sends its place and speed at every turn (Step goes on); in between Orbs.glide is its flight, shown orbLag s behind, so that the next
--   turn is there before it is needed.
-- Landing: a turn with a higher Landed is reached -> se000 #30 at the orb.
--   KH2Sora.OrbAdd(ent), .OrbThink(ent)   the entity's own calls
--   KH2Sora.OrbLook(sort) -> the element | nil
--   KH2Sora.OrbPlace(ent, now) -> pos (its middle), alpha | nil (it is not there any more)
--   KH2Sora.DrawOrbs()   from cl_fx.lua's draw hook (also with kh2sora_feature_fx 0: an orb must be seen)
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local Orbs = include("kh2sora/core/orbs.lua")
local Params = include("kh2sora/core/params.lua")
local Units = include("kh2sora/core/units.lua")

local LATE = 0.5 -- s: taken longer ago than that when first seen (it came into view): it is not shown flying

local all = {} -- the orbs this client knows
local glow = setmetatable({}, { __mode = "k" }) -- Sora -> Orbs.glow's

local function sortOf(e) return e.GetSort and e:GetSort() or Orbs.DRIVE end
local function kind(e) return Orbs.SORTS[sortOf(e)] or Orbs.SORTS[Orbs.DRIVE] end
function KH2Sora.OrbLook(sort)
	return KH2Sora.FX and KH2Sora.FX.elem and KH2Sora.FX.elem((Orbs.SORTS[sort or Orbs.DRIVE] or Orbs.SORTS[Orbs.DRIVE]).elem) or nil
end

function KH2Sora.OrbAdd(e) all[#all + 1] = e end

-- the point an orb flies to, where he is drawn
local function middle(ply)
	local up = Orbs.up(ply.GetKS_form and ply:GetKS_form() or 0)
	return (KH2Sora.DrawOrigin and KH2Sora.DrawOrigin(ply) or ply:GetPos()) + Vector(0, 0, Units.khcm_to_u(up))
end

local function sound(e, elem, pos)
	if KH2Sora.Sound and KH2Sora.Sound.play_effect then KH2Sora.Sound.play_effect(pos, elem) end
end

local function glowOn(ply, elem)
	if elem and KH2Sora.FX and KH2Sora.FX.body then
		KH2Sora.FX.body(ply, elem, Units.khcm_to_u(Orbs.up(ply.GetKS_form and ply:GetKS_form() or 0)))
	end
end

local LAG = math.max(Params.orbLag.value, 2.5 * engine.TickInterval()) -- (a slow server's turns come later: up to two ticks)
local HEARD = 0.3 -- s (ours): a landing longer ago than that (it came into view, the net stood still) makes no sound
local function lifted(e, pos) return pos + Vector(0, 0, Units.khcm_to_u(kind(e).radius[e:GetBig() and 2 or 1])) end

-- the turns that have come, oldest first; the one it is on is kh_way[1]
local function follow(e, now)
	local way, step = e.kh_way, e:GetStep()
	if not way then
		way = {}
		e.kh_way = way
	end
	local last = way[#way]
	if not last or last.step ~= step then
		local p, v = e:GetFrom(), e:GetSpeed()
		way[#way + 1] = {
			step = step, at = e:GetStart() + step / 60, landed = e:GetLanded(), lies = e:GetLies() and Vector(p.x, p.y, p.z) or nil,
			way = Orbs.glide(Units.u_to_khcm(p.x), Units.u_to_khcm(p.z), Units.u_to_khcm(p.y), v.x, v.y, v.z),
		}
	end
	while way[2] and way[2].at <= now - LAG do
		local was = table.remove(way, 1)
		if way[1].landed > was.landed and now - LAG - way[1].at < HEARD then
			local p = e:GetFrom()
			if way[2] then p = Vector(Units.khcm_to_u(way[1].way.from[1]), Units.khcm_to_u(way[1].way.from[3]), Units.khcm_to_u(way[1].way.from[2])) end
			sound(e, kind(e).land, p)
		end
	end
	return way[1]
end

-- its middle, before anybody took it
local function lying(e, now)
	local t = follow(e, now)
	if t.lies then return lifted(e, t.lies) end
	local gfr, after = (now - LAG - t.at) * 60, e.kh_way[2]
	local x, y, z
	local last = after and math.max(0, after.step - t.step - 1)
	if last and gfr > last then -- the step in which it touches something: straight to where that ended
		x, y, z = Orbs.glided(t.way, last)
		local to, u = after.way.from, math.min(1, gfr - last)
		x, y, z = x + (to[1] - x) * u, y + (to[2] - y) * u, z + (to[3] - z) * u
	else
		x, y, z = Orbs.glided(t.way, gfr)
	end
	return lifted(e, Vector(Units.khcm_to_u(x), Units.khcm_to_u(z), Units.khcm_to_u(y)))
end

function KH2Sora.OrbThink(e)
	if e.kh_taken then return end
	local now, ply = CurTime(), e:GetTaker()
	follow(e, now)
	if not IsValid(ply) then return end
	e.kh_taken = true
	if now - e:GetTookAt() > LATE then return end
	local to, from = middle(ply), lying(e, now)
	local d = from - to
	e.kh_fly, e.kh_at, e.kh_by = Orbs.fly(Units.u_to_khcm(d.x), Units.u_to_khcm(d.z), Units.u_to_khcm(d.y)), now, ply
	sound(e, kind(e).get, to)
	local g = glow[ply] or {}
	glow[ply] = g
	glowOn(ply, Orbs.glow(g, now, e:GetBig()))
end

function KH2Sora.OrbPlace(e, now)
	if not e.kh_taken then
		local alpha = Orbs.alpha((e:GetEnds() - now) * 60)
		if alpha <= 0 then return nil end
		return lying(e, now), alpha
	end
	local ply = e.kh_by
	if not e.kh_fly or not IsValid(ply) or not ply:Alive() then return nil end
	local x, y, z, alpha = Orbs.flown(e.kh_fly, (now - e.kh_at) * 60)
	if not x then return nil end
	return middle(ply) + Vector(Units.khcm_to_u(x), Units.khcm_to_u(z), Units.khcm_to_u(y)), alpha
end

hook.Add("Think", "kh2sora_orbs", function()
	for ply, g in pairs(glow) do
		if not IsValid(ply) or not ply:Alive() then glow[ply] = nil else glowOn(ply, Orbs.glow_next(g, CurTime())) end
	end
end)

local rows = {} -- one table an orb, used again every frame
local function far(a, b) return a.far > b.far end
local function seen() -- the rows of this picture, farthest first | nil
	if #all == 0 then return end
	local live = 0
	for _, e in ipairs(all) do
		if IsValid(e) then
			live = live + 1
			all[live] = e
		end
	end
	for i = #all, live + 1, -1 do all[i] = nil end
	if live == 0 then return end
	local looks, any = {}, false
	for sort in pairs(Orbs.SORTS) do looks[sort] = KH2Sora.OrbLook(sort); any = any or looks[sort] ~= nil end
	if not any then return end
	local now, eye, ahead, list = CurTime(), EyePos(), EyeAngles():Forward(), {}
	for _, e in ipairs(all) do
		local pos, alpha
		local look = looks[sortOf(e)]
		if look and not e:IsDormant() then pos, alpha = KH2Sora.OrbPlace(e, now) end
		local d = pos and pos - eye
		if d and d:Dot(ahead) > -20 then
			local f = rows[#list + 1] or { u = 0, yaw = 0, pos = {}, inst = {} }
			rows[#list + 1] = f
			f.elem, f.inst.e, f.far = kind(e).elem, look, d:LengthSqr()
			f.pos.x, f.pos.y, f.pos.z = pos.x, pos.y, pos.z
			f.scale, f.alpha = e:GetBig() and look.big or look.small, alpha
			f.frame = Orbs.frame(now, e:EntIndex(), #look.frames)
			f.frame_data = look.frames[f.frame + 1]
			list[#list + 1] = f
		end
	end
	if #list == 0 then return end
	table.sort(list, far)
	return list
end
local given = nil -- the picture whose orbs lie in a new boss's list (cl_fx.lua FxGives)
KH2Sora.FxGives = KH2Sora.FxGives or {}
function KH2Sora.FxGives.orbs()
	if #all == 0 or given == FrameNumber() then return nil end
	given = FrameNumber()
	return seen()
end
function KH2Sora.DrawOrbs()
	if given and given == FrameNumber() then given = nil return end
	local list = seen()
	if list then KH2Sora.FX.draw(list) end
end
