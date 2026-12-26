-- Tests for core/fxdrive.lua (fxhook job): the Drive form effect packs in game, the pure part. Made-up index tables only
-- (gen/fxdrive.lua is KH2-derived and git-ignored).
local check = require("lib.check")
local FxDrive = require("kh2sora.core.fxdrive")

local IDX = {
	frameHz = 60,
	change = { "sora.1", "sora.2" },
	revert = { "sora.15", "sora.16" },
	packs = { drive = { file = "data_static/kh2sora/fx/drive.dat" }, valor = { file = "data_static/kh2sora/fx/valor.dat" } },
	pack_of = { ["sora.1"] = "drive", ["sora.2"] = "drive", ["sora.15"] = "drive", ["sora.16"] = "drive",
		["valor.0"] = "valor", ["valor.1"] = "valor", ["valor.13"] = "valor", ["valor.15"] = "valor" },
	triggers = { s210 = { { 0, "sora.1" }, { 0, "sora.2" } } },
	forms = { valor = { elements = { "valor.0", "valor.1", "valor.13", "valor.15" }, entry = { "valor.1" },
		aerialrec = "valor.0",
		triggers = { s215 = { { 0, "valor.1" } }, a304 = { { 0, "valor.13" }, { 42, "valor.15" } },
			airrecover = { { 0, "valor.0" } } } } },
}

check.run("fxdrive_bone_name", function()
	check.eq(FxDrive.bone_name(16384), nil, "root = the origin")
	check.eq(FxDrive.bone_name(nil), nil)
	check.eq(FxDrive.bone_name(16389), "@right", "the right Keyblade's own bone, not his hand (finalfx)")
	check.eq(FxDrive.bone_name(16390), "@left"); check.eq(table.concat(FxDrive.place_order("@left"), " "), "@left b086")
	check.eq(FxDrive.bone_name(67), "b067")
	check.eq(FxDrive.bone_name(2), "b002")
	check.eq(FxDrive.bone_name(16391), nil, "another 0x4000 word: the origin")
	check.eq(FxDrive.bone_name(-1), nil)
end)

check.run("fx_bone_names", function()
	-- the 0x4000 words (builder/gmod/fxdata.py `bone`): tip and centre = GUESS (Kairi)
	check.eq(FxDrive.bone_name(16387), "@tip", "0x4003: the Keyblade tip")
	check.eq(FxDrive.bone_name(16393), "@centre", "0x4009: the body centre")
	check.eq(FxDrive.bone_name(16388), nil, "0x4004: not known, his origin")
	check.eq(FxDrive.bone_name(16384), nil); check.eq(FxDrive.bone_name(16389), "@right"); check.eq(FxDrive.bone_name(0), "b000")
end)

check.run("fx_place_fallback", function()
	check.eq(table.concat(FxDrive.place_order("@tip"), " "), "@tip b178", "no Keyblade: the hand, then (nothing) his origin")
	check.eq(table.concat(FxDrive.place_order("b067"), " "), "b067", "a body bone: only itself")
	check.eq(table.concat(FxDrive.place_order("@centre"), " "), "@centre")
	check.eq(#FxDrive.place_order(nil), 0, "his origin")
	check.eq(FxDrive.place_order("@tip"), FxDrive.place_order("@tip"), "no new table per drawn frame")
end)

check.run("fxdrive_motion_tables", function()
	local base = FxDrive.motion_tables(IDX, nil)
	check.eq(base.s210, nil, "slot keys mapped to motion names")
	check.eq(#base.drivein.trig, 2)
	check.eq(base.drivein.trig[1].f, 0)
	check.eq(base.drivein.trig[2].elem, "sora.2")
	check.eq(base.drivein.len > 1e6, true, "one-shot: never a wrap")
	local v = FxDrive.motion_tables(IDX, "valor")
	check.eq(v.entry.trig[1].elem, "valor.1")
	check.eq(v.a304.trig[2].f, 42)
	check.eq(v.airrecover.trig[1].elem, "valor.0")
	check.eq(v.drivein, nil, "the form's table has no drive-in")
	check.eq(next(FxDrive.motion_tables(IDX, "wisdom")), nil, "no such form: empty")
	check.eq(next(FxDrive.motion_tables(nil, nil)), nil)
	check.eq(FxDrive.motion_tables(IDX, "valor"), v, "cached per index + form")
end)

-- fx hookup task 2: base Sora's ability effects (packs ground / air), Drive not needed
local AIDX = {
	ground = { a314 = { "sora.30", "sora.31", "sora.32" }, a315 = { "sora.44" } }, air = { a343 = { "sora.35", "sora.36" } },
	bodyhit = { [1] = "sora.14", [2] = "sora.42", [3] = "sora.43" },
	pack_of = { ["sora.30"] = "ground", ["sora.42"] = "ground", ["sora.35"] = "air" },
	triggers = { a314 = { { 24, "sora.31" }, { 28, "sora.30" } }, s776 = { { 18, "sora.35" } }, s664 = { { 0, "sora.44" } },
		s999 = { { 0, "sora.1" } }, s210 = { { 0, "sora.1" } } },
	forms = { valor = { elements = { "valor.1" } } },
}
check.run("fx_ability_tables", function()
	local pk, names = FxDrive.ability_of(AIDX, "a314")
	check.eq(pk, "ground"); check.eq(table.concat(names, " "), "sora.30 sora.31 sora.32")
	check.eq((FxDrive.ability_of(AIDX, "a343")), "air")
	check.eq(FxDrive.ability_of(AIDX, "a300"), nil); check.eq(FxDrive.ability_of(AIDX, nil), nil)
	check.eq(FxDrive.ability_of(IDX, "a314"), nil, "an index without the packs"); check.eq(FxDrive.ability_of(nil, "a314"), nil)
	local t = FxDrive.motion_tables(AIDX, nil)
	check.eq(t.a343.trig[1].elem, "sora.35", "a slot slots.json does not name: its move by the index's own element lists")
	check.eq(t.a315.trig[1].elem, "sora.44"); check.eq(t.a314.trig[2].f, 28)
	check.eq(t.s999 ~= nil, true, "no move's elements: the key stays"); check.eq(t.drivein ~= nil, true)
	for _, m in ipairs({ "a314", "a315", "a316", "a318", "a319", "a320", "a321", "a343", "a346" }) do
		check.eq(FxDrive.ABILITY[m], true, m)
	end
	check.eq(FxDrive.ABILITY.a300, nil)
end)

check.run("fx_move_elems", function()
	local atkp = { [911] = { effect = 2 }, [124] = { effect = 0 } }
	local function names(...) return table.concat(FxDrive.move_elems(AIDX, ...), " ") end
	check.eq(names("a314", nil, atkp), "sora.30 sora.31 sora.32")
	check.eq(names("a315", { win = { { 32, 57, 911, 19 }, { 32, 64, 124, 6 }, { 57, 64, 911, 19 } } }, atkp), "sora.44 sora.42",
		"its body windows' sparks too, each once")
	check.eq(names("a300", nil, atkp), "")
end)

check.run("fx_need_packs", function()
	local function need(drive_on, list)
		local out, t = {}, {}
		for _, s in ipairs(list) do FxDrive.need(out, AIDX, s[2], drive_on, s[1], s[3]) end
		for k in pairs(out) do t[#t + 1] = k end
		table.sort(t)
		return table.concat(t, " ")
	end
	check.eq(need(false, { { nil, "a314" } }), "ground", "no Drive needed, only its own pack")
	check.eq(need(false, { { "valor", "a300" } }), "", "a form needs Drive")
	check.eq(need(true, { { "valor", "a300" }, { nil, "a314" }, { nil, "a343" } }), "air ground valor")
	check.eq(need(true, { { nil, "drivein", "master" } }), "master", "a drive-in: the form it goes to")
	check.eq(need(true, { { "valor", "a314" } }), "valor", "in a form: the form's own elements")
	check.eq(need(true, {}), "")
end)

check.run("fx_code_names", function()
	local idx = { forms = { limit = { code = { charge = "limit.20", arcanum = { "limit.35", "limit.36" } } }, valor = {} } }
	local function names(...) return table.concat(FxDrive.code(...), " ") end
	check.eq(names(idx, "limit", "charge"), "limit.20", "a list even for one"); check.eq(names(idx, "limit", "arcanum"), "limit.35 limit.36")
	check.eq(names(idx, "limit", "shot"), ""); check.eq(names(idx, "valor", "charge"), ""); check.eq(names(idx, "anti", "charge"), "")
	check.eq(names(nil, "limit", "charge"), ""); check.eq(names({}, nil, "charge"), "")
end)

check.run("fxdrive_lists", function()
	check.eq(table.concat(FxDrive.preload(IDX, "valor"), ","), "valor.0,valor.1,valor.13,valor.15")
	check.eq(table.concat(FxDrive.preload(IDX, nil), ","), "sora.1,sora.2,sora.15,sora.16")
	check.eq(#FxDrive.preload(IDX, "final"), 0)
	check.eq(table.concat(FxDrive.revert(IDX), ","), "sora.15,sora.16")
	check.eq(FxDrive.aerialrec(IDX, "valor"), "valor.0")
	check.eq(FxDrive.aerialrec(IDX, nil), nil)
	check.eq(FxDrive.form_of("valor.13"), "valor")
	check.eq(FxDrive.form_of("sora.1"), nil)
end)

check.run("fxdrive_cache_pump_budget", function()
	local c = FxDrive.cache()
	local loads, t = {}, 0
	local function load(name)
		loads[#loads + 1] = name
		t = t + 3 -- 3 ms per element
		if name == "bad" then return nil, "broken" end
		return { name = name }
	end
	local function clock() return t end
	FxDrive.want(c, { "a", "b", "c", "bad" })
	FxDrive.want(c, { "a" }) -- already queued: once
	check.eq(FxDrive.get(c, "a"), nil, "not decoded yet")
	-- budget 5 ms: a (3), b (6 > 5: stop after b)
	check.eq(FxDrive.pump(c, load, clock, 5), 2)
	check.eq(FxDrive.get(c, "a").name, "a")
	check.eq(FxDrive.get(c, "c"), nil)
	-- at least one per pump even with no budget
	check.eq(FxDrive.pump(c, load, clock, 0), 1)
	check.eq(FxDrive.pump(c, load, clock, 100), 1)
	check.eq(FxDrive.get(c, "bad"), false, "a failed element is remembered as false")
	check.eq(FxDrive.err(c, "bad"), "broken")
	check.eq(FxDrive.pump(c, load, clock, 100), 0, "queue empty")
	check.eq(table.concat(loads, ","), "a,b,c,bad")
	FxDrive.want(c, { "a", "bad" })
	check.eq(FxDrive.pump(c, load, clock, 100), 0, "decoded / failed ones are not queued again")
	check.eq(FxDrive.busy(c), false)
end)

check.run("fxdrive_cache_drop", function()
	local c = FxDrive.cache()
	FxDrive.want(c, { "valor.1", "sora.1", "valor.13" })
	FxDrive.pump(c, function(n) return { n = n } end, function() return 0 end, 100)
	FxDrive.pump(c, function(n) return { n = n } end, function() return 0 end, 100)
	FxDrive.pump(c, function(n) return { n = n } end, function() return 0 end, 100)
	check.eq(FxDrive.count(c), 3)
	check.eq(FxDrive.drop(c, function(name) return FxDrive.form_of(name) == "valor" end), 2)
	check.eq(FxDrive.get(c, "valor.1"), nil)
	check.eq(FxDrive.get(c, "sora.1").n, "sora.1")
	FxDrive.want(c, { "x", "valor.2", "sora.5" })
	check.eq(FxDrive.drop(c, function(name) return FxDrive.form_of(name) == "valor" end), 0)
	check.eq(FxDrive.busy(c), true, "the queue keeps what the drop does not cover")
	-- review Minor 2: a queued element the drop covers leaves the queue too (not decoded and kept afterwards)
	local got = {}
	FxDrive.pump(c, function(n) got[#got + 1] = n return { n = n } end, function() return 0 end, 100)
	FxDrive.pump(c, function(n) got[#got + 1] = n return { n = n } end, function() return 0 end, 100)
	check.eq(table.concat(got, ","), "x,sora.5")
	FxDrive.want(c, { "valor.3" })
	check.eq(FxDrive.drop(c, function() return true end), 3, "x, sora.1, sora.5 (decoded)")
	check.eq(FxDrive.busy(c), false, "valor.3 left the queue")
	check.eq(FxDrive.count(c), 0)
end)

check.run("fxdrive_preload_cached", function()
	-- review Minor 1: the same table every call (no per-Think allocation)
	check.eq(FxDrive.preload(IDX, "valor"), FxDrive.preload(IDX, "valor"))
	check.eq(FxDrive.preload(IDX, nil), FxDrive.preload(IDX, nil))
end)

check.run("fxdrive_visible", function()
	-- review Minor 6: a recorded-invisible element (every batch culled by the bake) is not spawned
	check.eq(FxDrive.visible({ frames = { { batches = {} }, { batches = {} } } }), false)
	check.eq(FxDrive.visible({ frames = { { batches = {} }, { batches = { { verts = { 1 } } } } } }), true)
	check.eq(FxDrive.visible({ frames = {} }), false)
	-- the packs keep a culled batch with no vertex (valor.100 live): still invisible
	check.eq(FxDrive.visible({ frames = { { batches = { { tex = "fx3", verts = {} } } } } }), false)
	local e = { frames = { { batches = {} } } }
	FxDrive.visible(e)
	check.eq(e.visible, false, "cached on the element")
end)

check.run("fxdrive_idle_grace", function()
	-- review I2: everything decoded is dropped once nobody needed it for `grace` s (after something was held)
	local st = FxDrive.idle()
	check.eq(FxDrive.idle_step(st, false, 0, 5), false, "nothing held yet: nothing to drop")
	check.eq(FxDrive.idle_step(st, true, 1, 5), false)
	check.eq(FxDrive.idle_step(st, false, 2, 5), false)
	check.eq(FxDrive.idle_step(st, false, 5.9, 5), false, "within the grace after the last busy time (1)")
	check.eq(FxDrive.idle_step(st, false, 6.1, 5), true, "drop once")
	check.eq(FxDrive.idle_step(st, false, 9, 5), false, "not again")
	check.eq(FxDrive.idle_step(st, true, 10, 5), false)
	check.eq(FxDrive.idle_step(st, true, 14, 5), false, "busy again: the grace restarts from the last busy time")
	check.eq(FxDrive.idle_step(st, false, 18, 5), false)
	check.eq(FxDrive.idle_step(st, false, 19.5, 5), true)
end)

check.run("fxdrive_pending", function()
	-- a trigger fires before its element is decoded: it waits, then plays from its trigger time (no late start)
	local c = FxDrive.cache()
	local pend = {}
	FxDrive.defer(pend, { name = "a", t0 = 1.0 })
	FxDrive.defer(pend, { name = "b", t0 = 1.0 })
	FxDrive.defer(pend, { name = "bad", t0 = 1.0 })
	FxDrive.want(c, { "a", "bad" })
	FxDrive.pump(c, function(n) if n == "bad" then return nil, "x" end return { n = n } end, function() return 0 end, 100)
	FxDrive.pump(c, function(n) if n == "bad" then return nil, "x" end return { n = n } end, function() return 0 end, 100)
	local ready, dropped = FxDrive.flush(pend, c, 1.1, 2)
	check.eq(#ready, 1)
	check.eq(ready[1].name, "a")
	check.eq(ready[1].e.n, "a")
	check.eq(ready[1].t0, 1.0)
	check.eq(dropped, 1, "failed element dropped")
	check.eq(#pend, 1, "b still waits")
	-- too old (past maxAge seconds): dropped
	local r2, d2 = FxDrive.flush(pend, c, 3.5, 2)
	check.eq(#r2, 0); check.eq(d2, 1); check.eq(#pend, 0)
end)

check.run("fxdrive_want_key", function()
	-- re-review Minor: the preload is queued once per drive-in / form spell AND per cache epoch, so an idle drop or an
	-- fx 0 -> 1 toggle (FxDrive.drop -> a new epoch) queues it again for a Sora still in a drive-in / form
	check.eq(FxDrive.want_key("idle", nil, 1), nil)
	check.eq(FxDrive.want_key("drivein", nil, 1), "drivein#1")
	check.eq(FxDrive.want_key("a300", "valor", 1), "valor#1")
	check.eq(FxDrive.want_key("drivein", "valor", 1), "drivein#1", "drive-in wins")
	check.eq(FxDrive.want_key("a300", "valor", 2) ~= FxDrive.want_key("a300", "valor", 1), true, "a new epoch re-queues")
end)

-- master2 (conductor s8): a drive-in queues the shared drive sets and the chosen form's elements only: a Master element
-- decodes to ~73 MB, so every other form stays on disk
check.run("fxdrive_want_sets", function()
	local idx = { change = { "sora.1" }, revert = { "sora.9" },
		forms = { valor = { elements = { "valor.1" } }, master = { elements = { "master.20" } } } }
	local function names(...)
		local out = {}
		for _, l in ipairs(FxDrive.want_sets(idx, ...)) do for _, n in ipairs(l) do out[#out + 1] = n end end
		return table.concat(out, " ")
	end
	check.eq(names("drivein", nil, "valor"), "sora.1 sora.9 valor.1", "the chosen form only")
	check.eq(names("drivein", nil, "master"), "sora.1 sora.9 master.20")
	check.eq(names("drivein", nil, nil), "sora.1 sora.9", "target not known yet")
	check.eq(names("drivein", nil, "wisdom"), "sora.1 sora.9", "a form the recording lacks: no effects, no error")
	check.eq(names("a300", "valor", nil), "sora.1 sora.9 valor.1", "seen in the form already")
	check.eq(FxDrive.want_key("drivein", nil, 1, "valor"), "drivein:valor#1", "the target known later queues again")
	check.eq(FxDrive.want_key("drivein", nil, 1, nil), "drivein#1")
end)

-- master review I5: one big element is decoded over many pumps, each within its budget
check.run("fxdrive_pump_slices", function()
	local c, t = FxDrive.cache(), 0
	local function clock() return t end
	local function load(name, pause)
		for _ = 1, 10 do t = t + 3 pause() end
		if name == "bad" then return nil, "broken" end
		if name == "boom" then error("boom") end
		return { name = name }
	end
	FxDrive.want(c, { "big", "bad", "boom", "last" })
	local t0 = t
	check.eq(FxDrive.pump(c, load, clock, 5), 0, "not finished")
	check.eq(t - t0 <= 6, true, "stopped at the budget: " .. (t - t0))
	check.eq(FxDrive.get(c, "big"), nil); check.eq(FxDrive.busy(c), true)
	FxDrive.want(c, { "big" }) -- asked again while it is being decoded: still once
	local n, pumps = 0, 1
	while FxDrive.busy(c) do
		t0 = t
		n = n + FxDrive.pump(c, load, clock, 5)
		pumps = pumps + 1
		check.eq(t - t0 <= 6, true, "pump " .. pumps .. " took " .. (t - t0))
	end
	check.eq(n, 4)
	check.eq(FxDrive.get(c, "big").name, "big"); check.eq(FxDrive.get(c, "last").name, "last")
	check.eq(FxDrive.get(c, "bad"), false); check.eq(FxDrive.err(c, "bad"), "broken")
	check.eq(FxDrive.get(c, "boom"), false, "an error inside a decode fails that element only")
	check.eq(FxDrive.err(c, "boom"):find("boom") ~= nil, true)
end)

check.run("fxdrive_drop_half_decoded", function()
	local c, t = FxDrive.cache(), 0
	local function load(name, pause) for _ = 1, 10 do t = t + 3 pause() end return { name = name } end
	FxDrive.want(c, { "master.20", "sora.1" })
	FxDrive.pump(c, load, function() return t end, 5)
	FxDrive.drop(c, function(name) return FxDrive.form_of(name) == "master" end)
	while FxDrive.busy(c) do FxDrive.pump(c, load, function() return t end, 5) end
	check.eq(FxDrive.get(c, "master.20"), nil, "the half-decoded one is forgotten")
	check.eq(FxDrive.get(c, "sora.1").name, "sora.1")
end)

check.run("fxdrive_unworn_forms", function()
	-- a form nobody wears for `grace` s loses its elements while other Soras stay in other forms
	local st = {}
	local function step(worn, now)
		local out = FxDrive.unworn(st, worn, now, 5)
		table.sort(out)
		return table.concat(out, ",")
	end
	check.eq(step({ master = true, valor = true }, 0), "")
	check.eq(step({ valor = true }, 1), "")
	check.eq(step({ valor = true }, 4.9), "", "grace")
	check.eq(step({ valor = true }, 5.1), "master")
	check.eq(step({ valor = true }, 20), "", "once")
	check.eq(step({ valor = true, master = true }, 21), "")
	check.eq(step({ master = true }, 24), ""); check.eq(step({ master = true, valor = true }, 25), "")
	check.eq(step({ master = true, valor = true }, 40), "", "worn again in time")
end)

check.run("fxdrive_visible_packed", function()
	check.eq(FxDrive.visible({ frames = { { batches = { { n = 0, p = "", c = "" } } } } }), false)
	check.eq(FxDrive.visible({ frames = { { batches = {} }, { batches = { { n = 3, p = "x", c = "x" } } } } }), true)
end)

-- ---- fxsmooth ----
check.run("fxdrive_near", function()
	local D = require("kh2sora.core.fxdrive")
	local idx = { forms = { valor = {}, master = {}, final = {} } }
	local defs = { { key = "valor", cost = 3 }, { key = "wisdom", cost = 3 }, [4] = { key = "master", cost = 4 }, [5] = { key = "final", cost = 5 } }
	local off = {}
	local function near(pts) return table.concat(D.near(idx, defs, pts, function(id) return not off[id] end), ",") end
	check.eq(near(249), ""); check.eq(near(250), "valor", "no wisdom in this recording")
	check.eq(near(349), "valor"); check.eq(near(350), "valor,master"); check.eq(near(900), "valor,master,final")
	off[4] = true; check.eq(near(900), "valor,final")
end)

check.run("fxdrive_want_front", function()
	local D = require("kh2sora.core.fxdrive")
	local c = D.cache()
	c.elems.b = { bytes = 5 }; c.elems.x = false
	D.want(c, { "a", "b", "c", "d" })
	D.want(c, { "d", "b", "e", "d" }, true)
	check.eq(table.concat(c.queue, ","), "d,e,a,c"); check.eq(D.bytes(c), 5)
	local order = {}
	D.pump(c, function(n) order[#order + 1] = n return { bytes = 1 } end, function() return 0 end, 1)
	check.eq(table.concat(order, ","), "d,e,a,c", "each once"); check.eq(D.bytes(c), 9)
end)

check.run("fxdrive_slice", function()
	local D = require("kh2sora.core.fxdrive")
	local t, job, n, turns = 0, {}, 0, 0
	local function fn(pause) for i = 1, 10 do t = t + 1 n = i pause() end return "done", 7 end
	local ok, a, b
	repeat
		ok, a, b = D.slice(job, fn, function() return t end, 3)
		turns = turns + 1
	until ok
	check.eq(a, "done"); check.eq(b, 7); check.eq(n, 10); check.eq(turns, 4, "three a turn")
	ok, a, b = D.slice({}, function() error("bad") end, function() return 0 end, 1)
	check.eq(ok, true); check.eq(a, nil); check.eq(type(b), "string")
end)

check.run("fxdrive_bone_up", function()
	local D = require("kh2sora.core.fxdrive")
	local mat, par = { [3] = "hand" }, { [9] = 5, [5] = 3, [3] = 0, [7] = -1 }
	local function up(b) return D.bone_up(b, function(i) return mat[i] end, function(i) return par[i] end) end
	check.eq(up(9), "hand", "b178 without a Keyblade: the hand"); check.eq(up(3), "hand")
	check.eq(up(7), nil); check.eq(up(nil), nil)
	par[3], mat[3] = 9, nil; check.eq(up(9), nil, "never endless")
end)

check.run("fxdrive_hurried", function() -- what is needed now against what is only made ready ahead
	local c = FxDrive.cache()
	FxDrive.want(c, { "a", "b" }); check.eq(FxDrive.hurried(c), false)
	FxDrive.want(c, { "x" }, true); check.eq(FxDrive.hurried(c), true); check.eq(c.queue[1], "x")
	local t = 0
	FxDrive.pump(c, function(n) return { n = n } end, function() t = t + 1 return t end, 1)
	check.eq(c.elems.x ~= nil, true); check.eq(FxDrive.hurried(c), false, "done: the rest has time")
	FxDrive.want(c, { "b" }, true); FxDrive.drop(c, function() return true end); FxDrive.want(c, { "b" }); check.eq(FxDrive.hurried(c), false)
end)

check.run("near_picked: Anti Form in his own Drive list is made ready from its price there on, else from what the roll takes", function()
	local idx, defs = { forms = { valor = {}, anti = {} } }, { { key = "valor", cost = 3 }, { key = "anti", cost = 9, pickCost = 3 } }
	local function near(pts, own) return table.concat(FxDrive.near(idx, defs, pts, function() return true end, own), ",") end
	check.eq(near(300), "valor"); check.eq(near(900), "valor,anti"); check.eq(near(249, true), ""); check.eq(near(250, true), "anti,valor")
end)
