-- Engine calls of the groups bghit / bg / effect / screen / camera / status / area / event / tutorial / command /
-- player / magic / thread (core/bdxcall/world.lua). Meanings from the Steam PC exe (sets 0, 1, 2, 6;
-- our notes section 5). Made-up worlds, no KH2 data.
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
require("kh2sora.core.bdxcall.math")
require("kh2sora.core.bdxcall.obj")
require("kh2sora.core.bdxcall.battle")
local World = require("kh2sora.core.bdxcall.world")
local BossObj = require("kh2sora.core.bossobj")
local BossFight = require("kh2sora.core.bossfight")

local f2b, b2f, peek, poke = BdxVM.f2b, BdxVM.b2f, BdxVM.peek, BdxVM.poke
local EPS = 1e-4
local W = BdxVM.WORK
local PI = 3.1415927410125732

local NAMES = {}
for set, ids in pairs(BdxVM.CALLS) do for id, d in pairs(ids) do NAMES[d.name] = { set, id } end end

local OBJ, REC, A, B, OUT = W + 0x400, W + 0x500, W + 0x600, W + 0x610, W + 0x620

-- boss space (KH2 cm, y down): a wall at z = 500 (its face toward -z), a floor at y = 100
local function wall_world()
	return {
		line = function(a, b)
			if (a.z - 500) * (b.z - 500) <= 0 and a.z ~= b.z then
				local t = (500 - a.z) / (b.z - a.z)
				return true, { x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t, z = 500 }, { x = 0, y = 0, z = -1 }
			end
			if (a.y - 100) * (b.y - 100) <= 0 and a.y ~= b.y then
				local t = (100 - a.y) / (b.y - a.y)
				return true, { x = a.x + (b.x - a.x) * t, y = 100, z = a.z + (b.z - a.z) * t }, { x = 0, y = -1, z = 0 }
			end
			return false
		end,
	}
end

-- plan 5 Task 2: a made-up element table (7 a non-loop, 1 a loop with a 24 GFR tail)
local FX = { el = { [1] = { loop = true, total = 30, tail = 24 }, [5] = { loop = true, total = 30, tail = 24 }, [7] = { loop = false, total = 120 },
	[71] = { loop = false, total = 120, bone = 0x4000, flags = 3, off = { 0, 0, 918 } } } }
local function setup(world, fighters)
	local vm = BdxVM.new(BdxVM.load(string.rep("\0", 64)), {})
	local o = BossObj.new({ fx = FX })
	o.vm = vm
	poke(vm, OBJ + 4, o.handle)
	local fight
	if fighters then
		fight = BossFight.new({ boss = o, fighters = fighters, level = 49, rng = 1,
			pos = function(id) return 100 * id, 0, 0 end })
	end
	return vm, o, { boss = o, world = world or {}, fight = fight }, fight
end
NAMES.trap_event_is_exec = { 1, 34 } -- set 4 has a call of the same name
local function call(vm, ctx, name, args)
	local sid = assert(NAMES[name], name)
	local r = assert(BdxCall.get(sid[1], sid[2]), "not registered: " .. name)
	return r.fn(vm, args, ctx, { tag = "t" }) or {}
end
local function setv(vm, a, x, y, z, w)
	poke(vm, a, f2b(x)); poke(vm, a + 4, f2b(y)); poke(vm, a + 8, f2b(z)); poke(vm, a + 12, f2b(w or 0))
end
local function getv(vm, a) return b2f(peek(vm, a)), b2f(peek(vm, a + 4)), b2f(peek(vm, a + 8)), b2f(peek(vm, a + 12)) end

check.run("the groups are registered (34 calls, and 6 for the four members: tests/test_bdxcall_org.lua)", function()
	local want = { bghit = 5, bg = 4, effect = 11, screen = 2, camera = 5, light = 4, status = 2, area = 1, event = 1, tutorial = 1,
		command = 1, player = 1, magic = 1, thread = 1 }
	local got, n = {}, 0
	for _, d in ipairs(World.DEFS) do
		local r = BdxCall.get(d[1], d[2])
		got[r.group] = (got[r.group] or 0) + 1
		n = n + 1
		check.eq(r.tag == "GUESS" or r.tag:find(check.EXE) ~= nil, true, "tag of " .. d[1] .. "," .. d[2])
	end
	check.eq(n, 40)
	for g, k in pairs(want) do check.eq(got[g], k, g) end
end)

check.run("bghit_check_line sees a fake wall", function()
	local vm, o, ctx = setup(wall_world())
	setv(vm, A, 0, 0, 0, 1); setv(vm, B, 0, 0, 1000, 1)
	check.eq(call(vm, ctx, "trap_bghit_check_line", { REC, A, B, 0x10004 })[1], 1, "the wall is hit")
	check.eq(call(vm, ctx, "trap_bghit_is_hit", { REC })[1], 1)
	local x, y, z = getv(vm, call(vm, ctx, "trap_bghit_get_cross_pos", { REC })[1])
	check.near(z, 500, EPS, "where it hit"); check.near(x, 0, EPS)
	local nx, ny, nz = getv(vm, call(vm, ctx, "trap_bghit_get_normal", { REC })[1])
	check.near(nz, -1, EPS, "the wall's face")
	check.eq(call(vm, ctx, "trap_bghit_get_kind", { REC })[1], 1)
	-- a line that stays in front of the wall
	setv(vm, B, 0, 0, 400, 1)
	check.eq(call(vm, ctx, "trap_bghit_check_line", { REC, A, B, 0x10004 })[1], 0)
	check.eq(call(vm, ctx, "trap_bghit_is_hit", { REC })[1], 0, "+0x14 = -1")
	check.eq(peek(vm, REC + 0x14), -1)
	-- NaN parts of the inputs are set to 0 in place
	poke(vm, A, f2b(0 / 0))
	call(vm, ctx, "trap_bghit_check_line", { REC, A, B, 4 })
	check.eq(b2f(peek(vm, A)), 0)
	-- no world line at all: nothing is ever hit
	local vm2, o2, ctx2 = setup({})
	check.eq(call(vm2, ctx2, "trap_bghit_check_line", { REC, A, B, 4 })[1], 0)
end)

check.run("bg_ground_pos looks down from the point by the height", function()
	local vm, o, ctx = setup(wall_world())
	setv(vm, A, 30, 0, 20, 1)
	check.eq(call(vm, ctx, "trap_bg_ground_pos", { A, OUT, f2b(300) })[1], 1)
	local x, y, z = getv(vm, OUT)
	check.near(y, 100, EPS, "the floor"); check.near(x, 30, EPS)
	check.eq(call(vm, ctx, "trap_bg_ground_pos", { A, OUT, f2b(50) })[1], 0, "too short")
	x, y, z = getv(vm, OUT)
	check.near(y, 0, EPS, "the point itself")
end)

check.run("bg_get_random_pos: KH2's first spot on an open floor; the centre's floor when walled in", function()
	local vm, o, ctx = setup(wall_world())
	setv(vm, A, 0, 90, 0, 1) -- 10 cm above the floor
	local a = call(vm, ctx, "trap_bg_get_random_pos", { A, f2b(200), f2b(400) })[1]
	local x, y, z = getv(vm, a)
	-- seed 1 (EXE): r = 69069 x 2^-32 x 200 + 200; base = 0x1C587629 x 2^-32 x pi/4; first spoke +pi/4
	local r = 69069 * 2 ^ -32 * 200 + 200
	local ang = PI / 4 + 0x1C587629 * 2 ^ -32 * PI / 4
	check.near(x, math.sin(ang) * r, 0.01); check.near(z, math.cos(ang) * r, 0.01); check.near(y, 100, EPS, "on the floor")
	-- the next call starts from the next base (counter 1 -> 2 x pi/4)
	local a2 = call(vm, ctx, "trap_bg_get_random_pos", { A, f2b(200), f2b(400) })[1]
	local x2, _, z2 = getv(vm, a2)
	check.eq(math.abs(x2 - x) > 1 or math.abs(z2 - z) > 1, true, "another spot")
	-- every line hits: no spot passes, the centre's own floor comes back
	local vm3, o3, ctx3 = setup({ line = function(p, q) return true, { x = p.x, y = 100, z = p.z }, { x = 0, y = -1, z = 0 } end })
	setv(vm3, A, 50, 0, 60, 1)
	x, y, z = getv(vm3, call(vm3, ctx3, "trap_bg_get_random_pos", { A, f2b(200), f2b(400) })[1])
	check.near(x, 50, EPS); check.near(z, 60, EPS); check.near(y, 100, EPS)
end)

check.run("effect call sends one event", function()
	local vm, o, ctx = setup({})
	local h = call(vm, ctx, "trap_obj_effect_start", { OBJ, 7, 8, 9 })[1]
	check.eq(h ~= 0, true)
	check.eq(call(vm, ctx, "trap_effect_is_active", { h })[1], 1)
	local n = #o.events
	call(vm, ctx, "trap_effect_kill", { h })
	check.eq(#o.events, n + 1, "one event")
	local e = o.events[#o.events]
	check.eq(e[1], "fx_kill"); check.eq(e[2], h)
	check.eq(World.line(e):match("^BOSS fx (%x+) kill$"), ("%x"):format(h))
	check.eq(call(vm, ctx, "trap_effect_is_active", { h })[1], 0, "killed")
	-- a start event's line has its handle and its bone / position
	check.eq(World.line(o.events[1]), ("BOSS fx %x start 7 8 9"):format(h))
end)

check.run("effect set_pos / effect_pos / set_dir / fadeout", function()
	local vm, o, ctx = setup({})
	setv(vm, A, 1, 2, 3, 1)
	local h = call(vm, ctx, "trap_obj_effect_start_pos", { OBJ, 5, A, 0, 0 })[1]
	local x, y, z, w = getv(vm, call(vm, ctx, "trap_effect_pos", { h })[1])
	check.near(x, 1, EPS); check.near(z, 3, EPS); check.near(w, 1, EPS)
	setv(vm, B, 10, 20, 30, 1)
	call(vm, ctx, "trap_effect_set_pos", { h, B })
	x, y, z = getv(vm, call(vm, ctx, "trap_effect_pos", { h })[1])
	check.near(y, 20, EPS, "moved")
	check.eq(o.events[#o.events][1], "fx_set_pos")
	setv(vm, B, 1, 0, 0, 0)
	call(vm, ctx, "trap_effect_set_dir", { h, B })
	local e = o.events[#o.events]
	check.eq(e[1], "fx_set_rot"); check.near(e[3], 0, EPS); check.near(e[4], PI / 2, EPS, "yaw atan2(x, z)")
	setv(vm, B, 0, -1, 0, 0)
	call(vm, ctx, "trap_effect_set_dir", { h, B })
	e = o.events[#o.events]
	check.near(e[3], PI / 2, EPS, "pitch atan2(-y, |xz|)")
	call(vm, ctx, "trap_effect_fadeout", { h, f2b(0), 0 })
	check.eq(call(vm, ctx, "trap_effect_is_active", { h })[1], 0, "0 frames: gone at once")
	check.eq(call(vm, ctx, "trap_effect_is_active", { 12345 })[1], 0, "unknown handle")
	check.eq(call(vm, ctx, "trap_effect_kill", { 12345 })[1], nil, "unknown handle: nothing")
end)

check.run("the event list is bounded and drained", function()
	local o = BossObj.new({})
	for i = 1, BossObj.EVENTS_MAX + 50 do BossObj.event(o, { "se", i }) end
	check.eq(#o.events, BossObj.EVENTS_MAX)
	check.eq(o.events[#o.events][2], BossObj.EVENTS_MAX + 50, "the newest kept")
	local got = BossObj.drain(o)
	check.eq(#got, BossObj.EVENTS_MAX); check.eq(#o.events, 0)
end)

check.run("screen whiteout / whitein: frames to KH2's even count", function()
	local vm, o, ctx = setup({})
	call(vm, ctx, "func_screen_whiteout", { f2b(31) })
	local e = o.events[#o.events]
	check.eq(e[1], "screen"); check.eq(e[2], "whiteout"); check.eq(e[3], 30)
	call(vm, ctx, "func_screen_whitein", { f2b(20) })
	e = o.events[#o.events]
	check.eq(e[2], "whitein"); check.eq(e[3], 20)
	check.eq(World.line(e), "BOSS screen whitein 20")
end)

check.run("status, area, event, tutorial, form", function()
	local vm, o, ctx, fight = setup({ form = function(h) return 3 end }, { 1, 2 })
	check.eq(call(vm, ctx, "trap_status_is_force_leave", {})[1], 0, "fighters in")
	check.eq(call(vm, ctx, "trap_status_no_leave", {})[1], 1, "a boss stays in his ring")
	BossFight.out(fight, 1, "dead"); BossFight.out(fight, 2, "ring")
	check.eq(call(vm, ctx, "trap_status_is_force_leave", {})[1], 1, "all out: he leaves")
	check.eq(call(vm, ctx, "trap_area_world", {})[1], World.WORLD)
	check.eq(call(vm, ctx, "trap_event_is_exec", {})[1], 0)
	ctx.event = function() return true end; check.eq(call(vm, ctx, "trap_event_is_exec", {})[1], 1); ctx.event = nil
	check.eq(call(vm, ctx, "trap_tutorial_is_open", {})[1], 0)
	check.eq(call(vm, ctx, "trap_player_get_form", {})[1], 0, "every fighter out: no player, base form")
	local vm2, o2, ctx2 = setup({ form = function(h) return 3 end }, { 1 })
	check.eq(call(vm2, ctx2, "trap_player_get_form", {})[1], 3, "the picked fighter's form")
	call(vm2, ctx2, "trap_command_override_top", { 104, 672, 104, 104, OBJ })
	local e = o2.events[#o2.events]
	check.eq(e[1], "cmd_top"); check.eq(e[3], 672); check.eq(e[6], o2.handle)
	call(vm2, ctx2, "trap_camera_cancel", { 1 })
	check.eq(o2.events[#o2.events][1], "camera_cancel")
end)

check.run("thread_start / magic_start_thread spawn contexts; a tag ends the older one", function()
	local vm, o, ctx = setup({})
	local h1 = call(vm, ctx, "trap_thread_start", { 4, 100, 0, 77 })[1]
	check.eq(h1 ~= 0, true)
	local th1 = vm.threads[#vm.threads]
	check.eq(th1.pc, 100); check.eq(th1.stack[1], 77, "arg 4 is its argument")
	local h2 = call(vm, ctx, "trap_thread_start", { 4, 200, 0, 0 })[1]
	check.eq(th1.pc, nil, "the same tag ends the older thread")
	local th2 = vm.threads[#vm.threads]
	check.eq(th2.pc, 200); check.eq(#th2.stack, 0, "no argument when arg 4 is 0")
	call(vm, ctx, "trap_thread_start", { 0, 300, 0, 0 })
	check.eq(th2.pc, 200, "tag 0 ends nothing")
	local hm = call(vm, ctx, "trap_magic_start_thread", { 400, 5 })[1]
	local thm = vm.threads[#vm.threads]
	check.eq(thm.pc, 400); check.eq(thm.stack[1], 5); check.eq(hm ~= h2, true)
end)

check.run("effect_is_active(0) is 0, effect_pos of a root element has its offset, set_pos replaces it", function()
	local vm, o, ctx = setup({})
	check.eq(call(vm, ctx, "trap_effect_is_active", { 0 })[1], 0, "no effect yet")
	check.eq(call(vm, ctx, "trap_obj_effect_start_pos", { OBJ, 0xFFFFFFFF, A, 1, 0 })[1], 0, "id -1")
	check.eq(#o.events, 0)
	local h = call(vm, ctx, "trap_obj_effect_start_bind", { OBJ, 71, 0, 0 })[1]
	check.eq(call(vm, ctx, "trap_effect_is_active", { 0 })[1], 0)
	BossObj.tick(o, 1)
	local x, y, z = getv(vm, call(vm, ctx, "trap_effect_pos", { h })[1])
	check.near(z, -918, EPS, "behind him")
	setv(vm, B, 10, 20, 30, 1)
	call(vm, ctx, "trap_effect_set_pos", { h, B })
	x, y, z = getv(vm, call(vm, ctx, "trap_effect_pos", { h })[1])
	check.near(z, 30, EPS)
	local n = #o.events
	call(vm, ctx, "trap_obj_effect_unbind", { OBJ, h })
	local e = o.events[n + 1]
	check.eq(e[1], "fx_unbind"); check.eq(e[2], h); check.eq(e.handle, h); check.eq(e.id, 71)
	check.eq(World.line(e), ("BOSS fx %x unbind"):format(h))
	call(vm, ctx, "trap_effect_kill", { h })
	x, y, z = getv(vm, call(vm, ctx, "trap_effect_pos", { h })[1])
	check.eq(x == 0 and y == 0 and z == 0, true, "an ended effect: (0, 0, 0), ours (D-BOSS-12)")
	n = #o.events - 1
	call(vm, ctx, "trap_obj_effect_unbind", { OBJ, 12345 })
	check.eq(#o.events, n + 1, "not in the live list: nothing (EXE)")
end)

check.run("effect_loop_end: is_active reaches 0 after the element's own tail (a script waiting on it goes on)", function()
	local vm, o, ctx = setup({})
	local h = call(vm, ctx, "trap_obj_effect_start", { OBJ, 1, 2, 3 })[1]
	local h2 = call(vm, ctx, "trap_obj_effect_start", { OBJ, 1, 2, 3 })[1]
	call(vm, ctx, "trap_effect_loop_end", { h })
	call(vm, ctx, "trap_effect_loop_end_kill", { h2 })
	check.eq(call(vm, ctx, "trap_effect_is_active", { h })[1], 1, "still plays out")
	check.eq(World.LOOP_END, nil)
	for i = 1, 23 do BossObj.tick(o, 1) end
	check.eq(call(vm, ctx, "trap_effect_is_active", { h })[1], 1, "GFR 23 of the tail")
	for i = 24, 24 do BossObj.tick(o, 1) end
	check.eq(call(vm, ctx, "trap_effect_is_active", { h })[1], 0, "ended")
	check.eq(call(vm, ctx, "trap_effect_is_active", { h2 })[1], 0, "ended (kill)")
	local h3 = call(vm, ctx, "trap_obj_effect_start", { OBJ, 1, 2, 3 })[1]
	call(vm, ctx, "trap_effect_fadeout", { h3, f2b(4), 1 })
	for i = 1, 3 do BossObj.tick(o, 1) end
	check.eq(call(vm, ctx, "trap_effect_is_active", { h3 })[1], 1, "fading")
	BossObj.tick(o, 1)
	check.eq(call(vm, ctx, "trap_effect_is_active", { h3 })[1], 0, "faded out")
	check.eq(next(o.fx), nil, "no records left")
end)

check.run("thread tags are serial (two starts of one entry keep apart)", function()
	local vm, o, ctx = setup({})
	call(vm, ctx, "trap_magic_start_thread", { 400, 5 })
	call(vm, ctx, "trap_magic_start_thread", { 400, 6 })
	call(vm, ctx, "trap_thread_start", { 0, 300, 0, 0 })
	call(vm, ctx, "trap_thread_start", { 0, 300, 0, 0 })
	local n = #vm.threads
	check.eq(vm.threads[n - 3].tag ~= vm.threads[n - 2].tag, true, "magic")
	check.eq(vm.threads[n - 1].tag ~= vm.threads[n].tag, true, "thread")
	check.eq(vm.threads[n].tag:match("^thread300#%d+$") ~= nil, true, vm.threads[n].tag)
end)

-- Task 0 item 2 (plan 3): over the VM's context cap a thread start is refused: handle 0, nothing spawned, no error
check.run("thread_start / magic_start_thread over the context cap answer 0", function()
	local vm, o, ctx = setup({})
	vm.max_ctx = vm.nctx - #vm.free -- full now
	local n = #vm.threads
	check.eq(call(vm, ctx, "trap_thread_start", { 0, 300, 0, 0 })[1], 0)
	check.eq(call(vm, ctx, "trap_magic_start_thread", { 400, 5 })[1], 0)
	check.eq(#vm.threads, n)
end)

-- Data Axel plan Task 7
check.run("camera_watch(obj) / camera_reset(): events", function()
	local vm, o, ctx = setup({})
	call(vm, ctx, "trap_camera_watch", { OBJ }); call(vm, ctx, "trap_camera_reset", {})
	local e = BossObj.drain(o)
	check.eq(#e, 2); check.eq(e[1][1], "camera_watch"); check.eq(e[1][2], o.handle); check.eq(e[2][1], "camera_reset")
end)

check.run("the map's light: made, switched on (flag 1), a colour of 128 in so many GFR, faded out; each has its own number", function()
	local vm, o, ctx = setup({})
	local a = call(vm, ctx, "trap_light_create", { 0 })[1]
	call(vm, ctx, "trap_light_set_color", { a, 80, 81, 82, f2b(60) })
	check.eq(#BossObj.drain(o), 0, "without flag 1 KH2 shows nothing (EXE)")
	call(vm, ctx, "trap_light_set_flag", { a, 1 })
	call(vm, ctx, "trap_light_set_color", { a, 80, 81, 82, f2b(60) })
	call(vm, ctx, "trap_light_fadeout", { a, f2b(30) })
	local e = BossObj.drain(o)
	check.eq(#e, 2)
	check.eq(table.concat(e[1], " "), "light 80 81 82 60"); check.eq(e[1].n, 1)
	check.eq(table.concat(e[2], " "), "light fade 30"); check.eq(e[2].n, 1)
	call(vm, ctx, "trap_light_fadeout", { a, f2b(30) }); check.eq(#BossObj.drain(o), 0, "gone: it can go only once")
	local c = call(vm, ctx, "trap_light_create", { 0 })[1]
	check.eq(c ~= a and c ~= 0, true)
	call(vm, ctx, "trap_light_set_flag", { c, 1 }); call(vm, ctx, "trap_light_set_color", { c, 0, 0, 0, f2b(0) })
	check.eq(BossObj.drain(o)[1].n, 2)
	for _, n in ipairs({ "set_flag", "set_color", "fadeout" }) do call(vm, ctx, "trap_light_" .. n, { 0, 1, 1, 1, 0 }) end -- (no light: KH2 has no such case)
	check.eq(#BossObj.drain(o), 0)
	check.eq(World.line({ "light", 80, 81, 82, 60, n = 1 }), "BOSS light 80 81 82 60")
end)
