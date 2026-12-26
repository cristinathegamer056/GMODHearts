-- The Drive picker's state as pure logic (drive task 10; cl_drive.lua draws it and sends the pick). No GMod globals.
-- Under GMod: local DriveMenu = include("kh2sora/core/drivemenu.lua").
--   DriveMenu.rows(st) -> { { id = <form key> | "revert", grey = bool, why = nil | "bars" | "nobuild" | "busy" } }
--     st = { form = KS_form (0 = base), bars = whole Drive bars held, built = { [key] = this client has the form's
--     models }, enabled = { [key] = bool } (nil = every row; master task 1), air = Sora is airborne (the Limit rows) }. Base -> one row per
--     Forms.ORDER key with a DEFS row and enabled[key] ~= false, grey when bars < that row's cost ("bars"), the client
--     lacks the form's models ("nobuild": spec "a build without them = picker shows the form greyed"). Not in the air (EXE, PUBLIC; D-DF-4).
--     Check order: nobuild, bars. In a form -> revert only. Any of them is refused ("busy", never drawn grey: EXE does not ask the
--     motion) while st.busy = the motion takes no command (D-DF-4, D-DF-17).
--     In Limit Form (limit task 11) KH2's four Limit commands come first: { id = "sonic_rave" .., mp = cost, grey, why = "nodata" | "limit" (st.limit_runs: the last
--       one's shots still fly) | "air" | "busy" (st.unfree: not on his feet and free) | "charge" (st.mp = { mp, charging }), below = true: less MP than it costs, not grey
--       (EXE state 2, EXE: it starts all the same) }.
--     anti task 4: in Anti with st.battle (KS_bmode 1) Revert is grey, why "anti" (EXE).
--     st.chosen: he chose Anti himself, Revert is free. st.anti: Anti Form stands last in the list, for its pickCost (decided, 2026-12-26, D-AF-17).
--     A greyed row only tells the player early; the server (sv_drive.lua Drive.decide) checks everything again.
--     st.over (KH2Sora.FightOver): the fight is decided, no form and no Limit can be used, grey, why "over" (EXE, D-HUD-65).
--   DriveMenu.new(st) -> m { rows, sel = 1 }; DriveMenu.refresh(m, st) rebuilds the rows (sel kept, clamped).
--   DriveMenu.move(m, d) -> sel (wraps both ways); DriveMenu.pick(m) -> id | nil, why (grey -> nil + the row's why).
local Forms, Limit
if include then
	Forms = include("kh2sora/core/forms.lua")
	Limit = include("kh2sora/core/limit.lua")
else
	Forms = require("kh2sora.core.forms")
	Limit = require("kh2sora.core.limit")
end

local DM = {}

local WITH_ANTI = { "anti" }
for i, key in ipairs(Forms.ORDER) do table.insert(WITH_ANTI, i, key) end

function DM.rows(st)
	if st.form == Limit.FORM then
		local rows, mp = {}, st.mp or {}
		local why = st.nodata and "nodata" or st.limit_runs and "limit" or st.air and "air" or st.unfree and "busy" or mp.charging and "charge" or st.over and "over" or nil
		for i, c in ipairs(Limit.CMDS) do
			rows[i] = { id = c.key, mp = c.mp, grey = why ~= nil, why = why, below = not why and (mp.mp or 0) < c.mp or nil }
		end
		rows[#rows + 1] = { id = "revert", grey = false, why = st.busy and "busy" or nil }
		return rows
	end
	if (st.form or 0) ~= 0 then
		local f = Forms.DEFS[st.form]
		if st.battle and not st.chosen and f and f.anti and f.anti.is then
			return { { id = "revert", grey = true, why = "anti" } }
		end
		return { { id = "revert", grey = false, why = st.busy and "busy" or nil } }
	end
	local rows = {}
	for _, key in ipairs(st.anti and WITH_ANTI or Forms.ORDER) do
		local id = Forms.id_of(key)
		if id and not (st.enabled and st.enabled[key] == false) then
			local why
			if not (st.built and st.built[key]) then
				why = "nobuild"
			elseif (st.bars or 0) < Forms.pick_cost(id) then
				why = "bars"
			elseif st.over then
				why = "over"
			end
			rows[#rows + 1] = { id = key, grey = why ~= nil, why = why or st.busy and "busy" or nil }
		end
	end
	return rows
end

function DM.new(st)
	return { rows = DM.rows(st), sel = 1 }
end

function DM.refresh(m, st)
	m.rows = DM.rows(st)
	if m.sel > #m.rows then m.sel = #m.rows end
	if m.sel < 1 then m.sel = 1 end
	return m
end

function DM.move(m, d)
	local n = #m.rows
	if n == 0 then return m.sel end
	m.sel = ((m.sel - 1 + d) % n) + 1
	return m.sel
end

function DM.pick(m)
	local r = m.rows[m.sel]
	if not r then return nil, "norow" end
	if r.why then return nil, r.why end -- "busy" (Revert) is not grey: the press is dropped, the picker stays open
	return r.id
end

return DM
