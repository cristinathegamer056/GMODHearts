-- A swing whose motion the build has no data for (a build from before that swing): never started, never a mode without an end.
-- Seen live: A311 (Slapshot) with a build from before the abilities: the swing's clock ran to 873 of its 56 GFR, Sora stood frozen
-- for good. Both realms decide from the SERVER's list of motions (Loco.motion_list -> Loco.set_server_motions).
local check = require("lib.check")
local Loco = require("kh2sora.core.loco")
local Abil = require("kh2sora.core.abil")
local fixture = require("fixtures.combat_ref")
local Combo = Loco.Combo

local function copy(t, drop)
	local o = {}
	for k, v in pairs(t) do o[k] = v end
	if t.motion then
		o.motion = {}
		for k, v in pairs(t.motion) do if not (drop and drop[k]) then o.motion[k] = v end end
	end
	return o
end
local GROUND = { on_ground = true, got_dz = 0, req_dz = 0 }
local SLAP = Abil.ground_stats(Abil.limits({ slapshot = 1 }).stats)
local function slap_ctx() return { targets = { { dist = 40, dy = -50, cos = 1, h = 0, locked = true } }, lock = 1 } end
local function data(drop, vdrop)
	Combo.set_data(copy(fixture, drop))
	Combo.set_data(copy(fixture.valor, vdrop), 1)
	Loco.AnimPick.set_form(1, nil)
	if Loco.set_server_motions then Loco.set_server_motions(nil) end
end
-- a client's view: the server's lists, then this client's own data
local function client_of(drop, vdrop, cdrop, cvdrop)
	data(drop, vdrop)
	local l = { [0] = Loco.motion_list(0), [1] = Loco.motion_list(1) }
	data(cdrop, cvdrop)
	Loco.set_server_motions(function(form) return l[form] end)
end
-- one press, then 400 steps (800 GFR): the swings seen, the steps in them, the refused motion
local function play(mode, input1, form)
	local s = Loco.new(0)
	s.form = form or 0
	local w = GROUND
	if mode == "air" then s.mode = "fall"; s.arc = { h = 0, apex = 0, base = 0 }; w = { on_ground = false, got_dz = 0, req_dz = 0 } end
	local out = { steps = 0 }
	for i = 1, 400 do
		local input = { drive_on = form ~= nil, form_lv = { [1] = 1 }, abil_a = true, airfinish = true, aircombo = true,
			limits = Abil.limits({ slapshot = 1 }), combo_ctx = input1 }
		input.attack_pressed = i == 1
		Loco.step(s, input, w)
		if i == 1 then out.first, out.miss = s.atk, s.ev.nomotion end
		if s.mode == "attack" or s.mode == "airattack" then out.steps = out.steps + 1 end
	end
	out.mode = s.mode
	return out
end

check.run("pick: a swing with no motion data is passed over, the next one plays, its name is told", function()
	data()
	local e = Combo.press(Combo.new(), { gfr = 0, targets = slap_ctx().targets, lock = 1, stats = SLAP })
	check.eq(e.name, "A311", "with the data: Slapshot")
	data({ a311 = true })
	local e2, _, miss = Combo.press(Combo.new(), { gfr = 0, targets = slap_ctx().targets, lock = 1, stats = SLAP })
	check.eq(e2 and e2.name ~= "A311" and fixture.motion[string.lower(e2.name)] ~= nil, true, "another swing with data")
	check.eq(miss, "A311")
end)

check.run("pick: no swing with data at all = refused, the combo count as before", function()
	data({ a300 = true, a301 = true, a302 = true, a303 = true, a304 = true, a311 = true, a330 = true, a331 = true, a332 = true, a333 = true })
	local cs = Combo.new()
	local e, _, miss = Combo.press(cs, { gfr = 0, targets = {} })
	check.eq(e, nil); check.eq(miss ~= nil, true, "named"); check.eq(cs.d74, 0); check.eq(cs.d75, 0)
end)

check.run("a row without a length is no data", function()
	local f = copy(fixture, { a311 = true })
	f.motion.a311 = { combo_from = 20 }
	Combo.set_data(f)
	local e = Combo.press(Combo.new(), { gfr = 0, targets = slap_ctx().targets, lock = 1, stats = SLAP })
	check.eq(e and e.name ~= "A311", true)
	check.eq(Combo.motion_info("A311", 99).free, false, "asked all the same: no error")
end)

check.run("Loco: the player is never frozen: ground and air, base and form", function()
	data()
	check.eq(play("ground", slap_ctx()).first, "a311", "control: the data is there")
	data({ a311 = true })
	local o = play("ground", slap_ctx())
	check.eq(o.first ~= "a311", true); check.eq(o.miss, "A311"); check.eq(o.steps < 60, true, "swing steps " .. o.steps); check.eq(o.mode, "idle")
	for name in pairs(fixture.motion) do
		if name:match("^a3%d%d$") then
			data({ [name] = true }, { [name] = true })
			for _, m in ipairs({ "ground", "air" }) do
				for _, f in ipairs({ 0, 1 }) do
					local r = play(m, { targets = {} }, f == 1 and 1 or nil)
					check.eq(r.first ~= name, true, name .. " " .. m .. " form " .. f)
					check.eq(r.steps < 120, true, name .. " " .. m .. " form " .. f .. ": swing steps " .. r.steps)
				end
			end
		end
	end
end)

check.run("Loco: a swing already playing whose data goes away ends at once (form off / new tables mid swing)", function()
	for _, air in ipairs({ false, true }) do
		data()
		local s = Loco.new(0)
		local w = GROUND
		if air then s.mode = "fall"; w = { on_ground = false, got_dz = 0, req_dz = 0 } end
		Loco.step(s, { attack_pressed = true, combo_ctx = { targets = {} } }, w)
		local atk = s.atk
		check.eq(atk ~= nil, true, "swings")
		data({ [atk] = true })
		Loco.step(s, {}, w)
		check.eq(s.mode, air and "fall" or "idle"); check.eq(s.atk, nil); check.eq(string.lower(s.ev.nomotion or ""), atk)
	end
end)

check.run("client and server answer the same when only one has the data", function()
	-- only the server lacks A311: the client (which has it) refuses it too
	data({ a311 = true }); local sv = play("ground", slap_ctx())
	client_of({ a311 = true }); local cl = play("ground", slap_ctx())
	check.eq(cl.first, sv.first); check.eq(cl.steps, sv.steps); check.eq(cl.miss, sv.miss)
	-- only the client lacks it: it predicts the same swing and holds it; the server's state ends it
	data(); sv = play("ground", slap_ctx())
	client_of(nil, nil, { a311 = true }); cl = play("ground", slap_ctx())
	check.eq(sv.first, "a311"); check.eq(cl.first, "a311"); check.eq(cl.miss, nil)
	check.eq(cl.steps >= sv.steps, true, "held, not ended early")
	-- a list that is not here yet: nothing is refused or cut
	data({ a311 = true }); Loco.set_server_motions(function() return nil end)
	check.eq(play("ground", slap_ctx()).first, "a311")
	data()
end)

check.run("motion_list: every motion with a length, fits a networked string", function()
	data({ a311 = true })
	local l = Loco.motion_list(0)
	check.eq(l:find(",a300,", 1, true) ~= nil, true); check.eq(l:find(",a311,", 1, true), nil)
	check.eq(#l < 511, true, "length " .. #l)
	check.eq(Loco.motion_list(2), l, "a form with no tables: the base's, as the pick")
	data()
end)

check.run("entry: no row, a row without a length, the server's length", function()
	local function entry_steps()
		local s = Loco.new(0)
		s.form = 1; s.mode = "entry"
		for i = 1, 500 do
			Loco.step(s, { drive_on = true, form_lv = { [1] = 1 } }, GROUND)
			if s.mode ~= "entry" then return i end
		end
		return nil
	end
	data()
	local plain = entry_steps()
	check.eq(plain ~= nil, true, "no rows: the built-in length")
	Loco.AnimPick.set_form(1, { entry = { loop = 3 } })
	check.eq(entry_steps(), plain, "no length in the row: the built-in one")
	Loco.AnimPick.set_form(1, { entry = { frames = 20 } })
	local short = entry_steps()
	check.eq(short < plain or short > plain, true, "the row's own length")
	local l = Loco.motion_list(1)
	Loco.AnimPick.set_form(1, nil)
	Loco.set_server_motions(function() return l end)
	check.eq(entry_steps(), short, "a client without the row: the server's length")
	data()
end)

check.run("a missing finisher closes the chain: refused at the limit, the next press starts a new combo", function()
	for _, air in ipairs({ false, true }) do
		data({ a303 = true, a304 = true, a332 = true, a333 = true })
		local last = air and "A331" or "A302"
		local cs = { d74 = 2, d75 = 1 }
		local from = fixture.motion[string.lower(last)].combo_from
		local p = { air = air, motion = last, gfr = from, connected = true, targets = {} }
		local e, _, miss = Combo.press(cs, p)
		check.eq(e, nil, last .. ": no plain swing in the finisher's place"); check.eq(miss ~= nil, true, "named")
		check.eq(cs.d74, 2); check.eq(cs.d75, 1)
		e = Combo.press(cs, { air = air, gfr = 0, targets = {} })
		check.eq(e ~= nil and not e.finisher, true); check.eq(cs.d74, 1)
		data()
		check.eq(Combo.press({ d74 = 2, d75 = 1 }, p).finisher, true, "control")
	end
end)

check.run("another finisher that has its data still closes the chain", function()
	for _, drop in ipairs({ "a303", "a304" }) do
		data({ [drop] = true })
		local e = Combo.press({ d74 = 2, d75 = 1 }, { motion = "A302", gfr = 44, connected = true,
			targets = { { dist = 60, dy = -50, cos = 1, h = 0, locked = false } } })
		check.eq(e == nil or (e.finisher and string.lower(e.name) ~= drop), true, drop)
	end
end)

check.run("the list and the server's own answer agree on every name", function()
	local f = copy(fixture)
	f.motion.a010_24 = { frames = 26, free_from = 0 }
	f.motion.a399 = { combo_from = 3 }
	Combo.set_data(f)
	local l = Loco.motion_list(0)
	for name in pairs(f.motion) do
		local own = Combo.can_end(name, 0)
		Loco.set_server_motions(function() return l end)
		check.eq(Combo.can_end(name, 0), own, name)
		Loco.set_server_motions(nil)
	end
	data()
end)

check.run("a list too long for one networked string goes in parts", function()
	local f = copy(fixture)
	for i = 100, 350 do f.motion["x" .. i] = { frames = 5 } end
	Combo.set_data(f)
	local l, parts = Loco.motion_list(0), Loco.motion_parts(0)
	check.eq(#l > 1022, true); check.eq(#parts, math.ceil(#l / 511))
	for _, p in ipairs(parts) do check.eq(#p <= 511, true, "fits") end
	check.eq(Loco.motion_join(function(i) return parts[i] or "" end), l)
	for gone = 1, #parts do
		check.eq(Loco.motion_join(function(i) return i ~= gone and parts[i] or "" end), nil, "part " .. gone .. " not here yet")
	end
	data()
	check.eq(#Loco.motion_parts(0), 1); check.eq(Loco.motion_join(function(i) return Loco.motion_parts(0)[i] or "" end), Loco.motion_list(0))
	check.eq(Loco.motion_join(function() return "" end), nil)
end)

check.run("has_motion: a row without a length is no motion", function()
	local f = copy(fixture)
	f.motion.a311 = { combo_from = 20 }
	Combo.set_data(f)
	check.eq(Combo.has_motion("A311"), false); check.eq(Combo.has_motion("A300"), true); check.eq(Combo.has_motion(nil), false)
	data()
end)

-- The server's list decides, never the own build (review of nomotion work): a Revert in the middle of a swing, and whether a motion
-- takes a Revert (Loco.drive_state cmd). Only one realm has the base row of the swing that plays.
local function revert_mid(mode)
	local s = Loco.new(0)
	s.form, s.mode, s.atk, s.gfr = 1, mode, "a300", 10
	if mode == "airattack" then s.arc = { h = 100, apex = 0, base = 0 } end
	Loco.step(s, { drive_on = true, form_lv = { [1] = 1 }, drive = { seq = 1, form = 0 } },
		mode == "airattack" and { on_ground = false, got_dz = 0, req_dz = 0 } or GROUND)
	return s.mode, s.ev.revert, s.ev.nomotion
end
check.run("Revert: a swing only the form has ends in the Revert itself, by the server's list", function()
	for _, mode in ipairs({ "attack", "airattack" }) do
		local over = mode == "attack" and "idle" or "fall"
		data()
		local m, rev, miss = revert_mid(mode); check.eq(m, mode, "base has it: it goes on"); check.eq(rev, "queue")
		data({ a300 = true })
		m, rev, miss = revert_mid(mode)
		check.eq(m, over, "server"); check.eq(rev, "queue"); check.eq(miss, nil, "ended by the Revert, not by the missing-data rule")
		client_of({ a300 = true })
		m, rev, miss = revert_mid(mode)
		check.eq(m, over, "a client whose own build has it"); check.eq(miss, nil)
		client_of(nil, nil, { a300 = true })
		m, rev, miss = revert_mid(mode)
		check.eq(m, mode, "a client whose own build lacks it: it goes on as on the server"); check.eq(miss, nil)
	end
	data()
end)

check.run("drive_state cmd: by the server's list, never held back for ever", function()
	local function cmd(mode) local s = Loco.new(0); s.mode, s.gfr = mode, 1; return Loco.drive_state(s).cmd end
	local g = copy(fixture); g.motion = copy({ motion = fixture.motion }).motion; g.motion.walk = { frames = 30, free_from = 20 }
	local function set(t) data({ walk = true }); if t then Combo.set_data(t) end end
	set(g); check.eq(cmd("walk"), false, "control: a row that does not take it yet")
	local l = { [0] = Loco.motion_list(0) }
	set(); check.eq(cmd("walk"), true, "no row on the server: never held back")
	local none = { [0] = Loco.motion_list(0) }
	set(g); Loco.set_server_motions(function(f) return none[f] end); check.eq(cmd("walk"), true, "client has the row, the server has not")
	set(); Loco.set_server_motions(function(f) return l[f] end); check.eq(cmd("walk"), false, "the server has the row, the client has not")
	set(); check.eq(Loco.drive_state(Loco.new(0)).cmd, true, "idle")
	data()
end)
