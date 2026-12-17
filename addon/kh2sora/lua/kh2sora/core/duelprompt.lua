-- Duel prompt pick (duel plan task 4, spec 6.2). Not in KH2 (our notes). Pure: no GMod globals.
-- Under GMod: local DuelPrompt = include("kh2sora/core/duelprompt.lua").
--   DuelPrompt.pick(me, others, range, dy[, now]) -> index into others | nil
--     me = { x, y, z, yaw } (KH cm, y = up; yaw = atan2(x, z), core/movemath.lua / core/target.lua), others = rows
--     { x, y, z[, cool_until] } in KH cm (feet). In range = horizontal distance <= range AND |height difference| < dy.
--     Among those: the smallest angle from my facing, then the nearer one (angles within ANGLE_EPS count as a tie).
--     nil = none. A row with cool_until (the server's pair re-invite cooldown end, task 5 / spec 6.2, mirrored by
--     sv_duel.lua) is skipped while now < cool_until (only when now is given).
--   DuelPrompt.usable_class(class, is_npc, has_use) -> bool   the E rule (cl_reaction.lua, spec 7a): true = GMod's +use
--     may act on it, so E stays GMod's and the "Duel!" prompt hides: func_* (doors, buttons, func_healthcharger,
--     func_recharge), prop_* (pickup, prop_door_*, prop_vehicle_*), item_* (item_healthcharger, item_suitcharger), any
--     class containing door / button / charger, NPCs (HL2 citizens' follow), or a scripted entity with a Use function
--     (own or inherited from its base: the caller resolves it). GUESS: a superset of what GMod's use finds (a few things
--     that ignore +use also keep E; that only hides the prompt, it never eats GMod's use).
--   DuelPrompt.invite_chat(c, now, live, drawn_at, menu) -> "show" | "drop" | nil (wait)   the invite's chat line on the
--     invited client (project decision 2026-12-15): KH2's command menu shows the invite in its Reaction slot, so the line
--     stays back while that slot is really drawn. c = { t = when the line came } (c.seen is kept here), live = the invite
--     is in my NW2 values, drawn_at = when the slot last drew an invite | nil, menu = the command menu draws.
local DuelPrompt = {}

local ANGLE_EPS = 1e-4 -- rad; float noise only (not a KH2 value)

DuelPrompt.INVITE_WAIT = 0.5 -- GUESS, s without the slot on screen until the chat line comes (the NW2 values come later too)

function DuelPrompt.invite_chat(c, now, live, drawn_at, menu)
	if live then c.seen = true elseif c.seen then return "drop" end -- answered, cancelled or over
	if not menu then return "show" end
	if now - math.max(c.t, drawn_at or c.t) >= DuelPrompt.INVITE_WAIT then return "show" end
	return nil
end

function DuelPrompt.usable_class(class, is_npc, has_use)
	if is_npc or has_use then return true end
	local c = class or ""
	if c:find("^func_") or c:find("^prop_") or c:find("^item_") then return true end
	return c:find("door", 1, true) ~= nil or c:find("button", 1, true) ~= nil or c:find("charger", 1, true) ~= nil
end

function DuelPrompt.pick(me, others, range, dy, now)
	local fx, fz = math.sin(me.yaw or 0), math.cos(me.yaw or 0)
	local best, bestAng, bestD = nil, nil, nil
	for i, o in ipairs(others or {}) do
		local dx, dz = o.x - me.x, o.z - me.z
		local h = math.sqrt(dx * dx + dz * dz)
		local cooled = now ~= nil and o.cool_until ~= nil and now < o.cool_until
		if not cooled and h <= range and math.abs(o.y - me.y) < dy then
			local ang = 0
			if h > 0 then
				local c = (dx * fx + dz * fz) / h
				if c > 1 then c = 1 elseif c < -1 then c = -1 end
				ang = math.acos(c)
			end
			if best == nil or ang < bestAng - ANGLE_EPS or (math.abs(ang - bestAng) <= ANGLE_EPS and h < bestD) then
				best, bestAng, bestD = i, ang, h
			end
		end
	end
	return best
end

return DuelPrompt
