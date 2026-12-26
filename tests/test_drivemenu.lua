-- Tests for core/drivemenu.lua (drive task 10): the Drive picker's rows, move and pick.
local check = require("lib.check")
local DM = require("kh2sora.core.drivemenu")

local function st(t)
	t.form = t.form or 0
	t.built = t.built or { valor = true }
	t.enabled = t.enabled or { master = false, wisdom = false, limit = false, final = false } -- these tests are about the Valor row
	return t
end

check.run("test_drivemenu_rows_base", function()
	local r = DM.rows(st({ bars = 3 }))
	check.eq(#r, 1, "one row in base")
	check.eq(r[1].id, "valor", "valor row")
	check.eq(r[1].grey, false, "3 bars + built: not grey")
	r = DM.rows(st({ bars = 2 }))
	check.eq(r[1].grey, true, "2 bars: grey"); check.eq(r[1].why, "bars", "why bars")
	r = DM.rows(st({ bars = 9, built = { valor = false } }))
	check.eq(r[1].grey, true, "no build: grey"); check.eq(r[1].why, "nobuild", "why nobuild")
	r = DM.rows(st({ bars = 9, air = true }))
	check.eq(r[1].grey, false, "in the air: white (PUBLIC data_crit 368.7 s)"); check.eq(r[1].why, nil)
	r = DM.rows(st({ bars = 9, busy = true }))
	check.eq(r[1].grey, false, "the motion takes no command: not grey, the press is dropped (as Revert)"); check.eq(r[1].why, "busy")
	check.eq(DM.rows(st({ bars = 1, busy = true }))[1].why, "bars", "grey first")
end)

check.run("test_drivemenu_rows_form", function()
	local r = DM.rows(st({ form = 1, bars = 0 }))
	check.eq(#r, 1, "only one row in a form")
	check.eq(r[1].id, "revert", "revert row")
	check.eq(r[1].grey, false, "revert never grey")
end)

check.run("test_drivemenu_pick_grey", function()
	local m = DM.new(st({ bars = 2 }))
	local id, why = DM.pick(m)
	check.eq(id, nil, "grey row picks nothing"); check.eq(why, "bars", "why")
	m = DM.new(st({ bars = 3 }))
	check.eq(DM.pick(m), "valor", "valor picked")
	m = DM.new(st({ form = 1 }))
	check.eq(DM.pick(m), "revert", "revert picked")
end)

check.run("test_drivemenu_move_wraps", function()
	local m = { rows = { { id = "valor", grey = false }, { id = "revert", grey = false } }, sel = 1 }
	DM.move(m, 1); check.eq(m.sel, 2, "down")
	DM.move(m, 1); check.eq(m.sel, 1, "down from the last -> first")
	DM.move(m, -1); check.eq(m.sel, 2, "up from the first -> last")
	check.eq(DM.pick(m), "revert", "pick follows sel")
	DM.refresh(m, st({ form = 1 }))
	check.eq(m.sel, 1, "refresh clamps sel to the new rows")
	check.eq(DM.pick(m), "revert", "refreshed rows")
end)

-- master task 1: one row per Forms.ORDER key with a DEFS row, enabled, each grey by its own cost
local Forms = require("kh2sora.core.forms")
local function with_master(fn)
	check.eq(Forms.DEFS[4].key, "master"); check.eq(Forms.DEFS[4].cost, 4) -- master task 4: the real row
	fn()
end
local function ids(r)
	local o = {}
	for i, x in ipairs(r) do o[i] = x.id end
	return table.concat(o, ",")
end

check.run("test_drivemenu_rows_order", function()
	with_master(function()
		local r = DM.rows({ form = 0, bars = 9, built = { valor = true, master = true },
			enabled = { valor = true, master = true, wisdom = false, limit = false, final = false } })
		check.eq(ids(r), "valor,master", "KH2 order")
		check.eq(r[1].grey, false); check.eq(r[2].grey, false)
	end)
	-- enabled nil (stage 1 callers) = every DEFS row shown
	check.eq(ids(DM.rows({ form = 0, bars = 9, built = { valor = true } })), "valor,wisdom,limit,master,final", "no enabled table")
end)

check.run("test_drivemenu_rows_master_cost", function()
	with_master(function()
		local r = DM.rows({ form = 0, bars = 3, built = { valor = true, master = true },
			enabled = { valor = true, master = true, wisdom = false, limit = false, final = false } })
		check.eq(r[1].grey, false, "valor pays 3"); check.eq(r[2].grey, true, "master costs 4")
		check.eq(r[2].why, "bars")
		r = DM.rows({ form = 0, bars = 9, built = { valor = true, master = false },
			enabled = { valor = true, master = true, wisdom = false, limit = false, final = false } })
		check.eq(r[2].why, "nobuild", "per-form build")
	end)
end)

check.run("test_drivemenu_rows_disabled", function()
	with_master(function()
		local r = DM.rows({ form = 0, bars = 9, built = { valor = true, master = true },
			enabled = { valor = true, master = false, wisdom = false, limit = false, final = false } })
		check.eq(ids(r), "valor", "master off: no row")
		r = DM.rows({ form = 4, bars = 9, built = {}, enabled = {} })
		check.eq(ids(r), "revert", "in a form: revert only")
	end)
end)

check.run("drivemenu_revert_held_back", function()
	-- D-DF-17: KH2 drops the confirm press while the motion takes no command (EXE): not grey, no pick
	local st = { form = 1, busy = true }
	local m = DM.new(st)
	check.eq(m.rows[1].grey, false)
	local id, why = DM.pick(m)
	check.eq(id, nil); check.eq(why, "busy")
	st.busy = false
	check.eq(DM.pick(DM.refresh(m, st)), "revert", "the next press in the window is taken")
end)

-- limit task 11: in Limit Form the four Limit commands, then Revert
local function lst(t)
	t.form, t.mp = 3, t.mp or { mp = 100, charging = false }
	t.built, t.enabled = { limit = true }, { limit = true }
	return t
end
local function greys(r)
	local o = {}
	for i, e in ipairs(r) do o[i] = e.id .. (e.grey and ":" .. e.why or "") .. (e.below and "<" or "") end
	return table.concat(o, " ")
end
check.run("rows_limit_form", function()
	local r = DM.rows(lst({}))
	check.eq(greys(r), "sonic_rave ars_arcanum strike_raid ragnarok revert")
	check.eq(r[1].mp .. " " .. r[2].mp .. " " .. r[3].mp .. " " .. r[4].mp, "60 75 65 80"); check.eq(r[5].mp, nil)
end)
check.run("rows_limit_charge", function()
	check.eq(greys(DM.rows(lst({ mp = { mp = 0, charging = true } }))),
		"sonic_rave:charge ars_arcanum:charge strike_raid:charge ragnarok:charge revert")
end)
check.run("rows_limit_mp0", function() -- EXE: too little MP is no refusal
	check.eq(greys(DM.rows(lst({ mp = { mp = 0, charging = false } }))), "sonic_rave< ars_arcanum< strike_raid< ragnarok< revert")
	check.eq(greys(DM.rows(lst({ mp = { mp = 70, charging = false } }))), "sonic_rave ars_arcanum< strike_raid ragnarok< revert")
	local m = DM.new(lst({ mp = { mp = 0, charging = false } })); check.eq(DM.pick(m), "sonic_rave", "picked all the same")
end)
check.run("rows_limit_air", function()
	check.eq(greys(DM.rows(lst({ air = true }))), "sonic_rave:air ars_arcanum:air strike_raid:air ragnarok:air revert")
	check.eq(DM.rows(lst({ unfree = true }))[1].why, "busy"); check.eq(DM.rows(lst({ nodata = true }))[1].why, "nodata")
	local r = DM.rows(lst({ busy = true })); check.eq(r[5].why, "busy", "Revert's own rule, as in every form"); check.eq(r[5].grey, false)
end)
check.run("rows_base_limit", function()
	local function row(t) t.form, t.built = 0, { limit = true }; for _, e in ipairs(DM.rows(t)) do if e.id == "limit" then return e end end end
	check.eq(row({ bars = 4 }).grey, false); check.eq(row({ bars = 3 }).why, "bars")
	check.eq(row({ bars = 9, enabled = { limit = false } }), nil, "feature 0: no row (= main)")
end)

-- anti task 4
check.run("anti_revert_grey", function()
	local s = { form = 6, bars = 0, battle = true }
	local r = DM.rows(s)
	check.eq(#r, 1); check.eq(r[1].id, "revert"); check.eq(r[1].grey, true, "grey in battle (EXE)"); check.eq(r[1].why, "anti")
	local id, why = DM.pick(DM.new(s))
	check.eq(id, nil); check.eq(why, "anti")
	s.busy = true; check.eq(DM.rows(s)[1].why, "anti")
	s.battle = false; check.eq(DM.rows(s)[1].grey, false); check.eq(DM.rows(s)[1].why, "busy")
	s.busy = nil; check.eq(DM.pick(DM.new(s)), "revert")
	check.eq(DM.rows({ form = 1, battle = true })[1].grey, false, "other forms never grey")
end)

check.run("rows_no_anti", function()
	local built, enabled = {}, {}
	for _, d in pairs(Forms.DEFS) do built[d.key], enabled[d.key] = true, true end
	for _, e in ipairs({ enabled, false }) do
		for _, row in ipairs(DM.rows({ form = 0, bars = 9, built = built, enabled = e or nil })) do
			check.eq(row.id ~= "anti", true); check.eq(row.grey, false, row.id)
		end
	end
end)

-- wisdom task 10: the Wisdom row (the client wiring is per Forms.DEFS row: cl_drive.lua / cl_menu.lua have nothing of their own)
check.run("rows_wisdom", function()
	local built, on = { valor = true, wisdom = true, master = true }, { valor = true, wisdom = true, limit = false, master = true, final = false }
	local r = DM.rows({ form = 0, bars = 3, built = built, enabled = on })
	check.eq(ids(r), "valor,wisdom,master", "KH2 order")
	check.eq(r[2].grey, false, "3 bars pay for Wisdom"); check.eq(r[3].why, "bars")
	check.eq(DM.rows({ form = 0, bars = 2, built = built, enabled = on })[2].why, "bars")
	check.eq(DM.rows({ form = 0, bars = 9, built = { valor = true }, enabled = on })[2].why, "nobuild", "a client without the files")
	check.eq(DM.rows({ form = 0, bars = 9, air = true, built = built, enabled = on })[2].why, nil, "in the air too")
	check.eq(ids(DM.rows({ form = 0, bars = 9, built = built, enabled = { valor = true, wisdom = false, limit = false, master = true, final = false } })),
		"valor,master", "kh2sora_feature_wisdom 0: no row")
	local m = DM.new({ form = 0, bars = 9, built = built, enabled = on })
	DM.move(m, 1)
	check.eq(DM.pick(m), "wisdom")
	check.eq(ids(DM.rows({ form = 2 })), "revert")
end)

-- final task 7: the Final row (project decision 6: always in the picker while the feature is on, no "random Final")
check.run("rows_final", function()
	local built, on = { valor = true, master = true, final = true }, { valor = true, wisdom = false, limit = false, master = true, final = true }
	local r = DM.rows({ form = 0, bars = 4, built = built, enabled = on })
	check.eq(ids(r), "valor,master,final", "KH2 order"); check.eq(r[3].why, "bars", "Final costs 5")
	check.eq(DM.rows({ form = 0, bars = 5, built = built, enabled = on })[3].grey, false)
	check.eq(DM.rows({ form = 0, bars = 9, built = { valor = true }, enabled = on })[3].why, "nobuild", "a client without the files")
	check.eq(ids(DM.rows({ form = 5 })), "revert")
end)

check.run("test_drivemenu_rows_over", function() -- D-HUD-65: the fight is decided: the forms and the Limits are grey, Revert is not
	check.eq(DM.rows(st({ bars = 9, over = true }))[1].why, "over"); check.eq(DM.rows(st({ bars = 9, over = true }))[1].grey, true)
	check.eq(DM.rows(st({ bars = 1, over = true }))[1].why, "bars")
	local r = DM.rows(st({ form = 3, over = true, mp = { mp = 100 } }))
	check.eq(r[1].grey, true); check.eq(r[1].why, "over"); check.eq(r[#r].id, "revert"); check.eq(r[#r].grey, false)
	check.eq(DM.rows(st({ form = 1, over = true }))[1].grey, false)
end)

-- user, 2026-12-26: Anti Form in the list
check.run("drivemenu_anti_row: last, only when asked for, 3 bars, grey with the same reasons; without the wish the list is the same", function()
	local all = { valor = true, wisdom = true, limit = true, master = true, final = true, anti = true }
	local function list(t) t.form, t.built, t.enabled = t.form or 0, t.built or all, t.enabled or all; return DM.rows(t) end
	check.eq(ids(list({ bars = 9 })), "valor,wisdom,limit,master,final"); check.eq(ids(list({ bars = 9, anti = false })), "valor,wisdom,limit,master,final")
	local r = list({ bars = 3, anti = true }); check.eq(ids(r), "valor,wisdom,limit,master,final,anti"); check.eq(r[6].grey, false); check.eq(r[6].why, nil)
	r = list({ bars = 2, anti = true }); check.eq(r[6].grey, true); check.eq(r[6].why, "bars")
	r = list({ bars = 9, anti = true, built = { valor = true } }); check.eq(r[6].grey, true); check.eq(r[6].why, "nobuild")
	r = list({ bars = 9, anti = true, over = true }); check.eq(r[6].why, "over"); r = list({ bars = 9, anti = true, busy = true }); check.eq(r[6].grey, false); check.eq(r[6].why, "busy")
	check.eq(ids(list({ bars = 9, anti = true, enabled = { anti = false } })), "valor,wisdom,limit,master,final", "Anti Form is off on this server")
	check.eq(ids(list({ bars = 9, anti = true, form = 1 })), "revert")
end)

check.run("drivemenu_anti_revert: grey in a fight after a surprise, free when he chose it", function()
	local r = DM.rows({ form = 6, battle = true, anti = true }); check.eq(r[1].grey, true); check.eq(r[1].why, "anti")
	r = DM.rows({ form = 6, battle = true, chosen = true }); check.eq(#r, 1); check.eq(r[1].id, "revert"); check.eq(r[1].grey, false); check.eq(r[1].why, nil)
	check.eq(DM.rows({ form = 6, battle = true, chosen = true, busy = true })[1].why, "busy")
end)
