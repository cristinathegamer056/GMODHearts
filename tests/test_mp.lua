-- The shared KH2 MP pool (magic task 1 = limit task 6): core/mp.lua, and sv_mp.lua under small GMod stubs.
local check = require("lib.check")
local MP = require("kh2sora.core.mp")

check.run("mp_exact_cost", function()
	local m = MP.new(100)
	check.eq(m.mp, 100, "starts full")
	check.eq(MP.spend(m, 60), false, "no charge")
	check.eq(m.mp, 40)
	check.eq(MP.usable(m), true)
end)

check.run("mp_exact_zero", function()
	local m = MP.new(100)
	MP.set(m, 60)
	check.eq(MP.spend(m, 60), false)
	check.eq(m.mp, 0)
	check.eq(MP.charging(m), false, "exactly 0 = no MP Charge")
	check.eq(MP.usable(m), true, "0 MP is usable")
	check.eq(MP.below(m, 60), true)
	check.eq(MP.spend(m, 12), true, "a cast at 0 MP starts the charge")
end)

check.run("mp_below_cost", function()
	local m = MP.new(100)
	MP.set(m, 40)
	check.eq(MP.below(m, 60), true)
	check.eq(MP.below(m, 40), false)
	check.eq(MP.spend(m, 60), true)
	check.eq(m.mp, 0)
	check.eq(MP.charging(m), true)
	local ok, why = MP.usable(m)
	check.eq(ok, nil)
	check.eq(why, "charge")
end)

check.run("mp_spend_charging", function()
	local m = MP.new(100)
	MP.spend(m, MP.ALL)
	MP.tick(m, 100)
	local left = m.charge
	check.eq(MP.spend(m, 12), false, "a spend in MP Charge starts no second charge")
	check.eq(m.charge, left, "and does not restart the running one")
	check.eq(m.mp, 0)
end)

check.run("mp_all", function()
	local m = MP.new(999)
	check.eq(MP.spend(m, MP.ALL), true)
	check.eq(m.mp, 0)
	check.eq(MP.charging(m), true)
	m = MP.new(100)
	MP.set(m, 1)
	check.eq(MP.spend(m, MP.ALL), true, "Cure at MP 1")
	m = MP.new(255)
	check.eq(MP.spend(m, MP.ALL), true, "max 255 still charges (always)")
	m = MP.new(100)
	check.eq(MP.below(m, MP.ALL), false, "Cure is never below its cost")
end)

check.run("mp_charge_paused", function()
	local m = MP.new(100)
	MP.spend(m, MP.ALL)
	check.eq(MP.tick(m, 5000, true), false)
	check.eq(m.charge, 3000)
end)

check.run("mp_charge_refill", function()
	local m = MP.new(100)
	MP.spend(m, MP.ALL)
	check.eq(MP.tick(m, 2999), false)
	check.eq(m.mp, 0, "nothing comes back before the end")
	check.eq(MP.tick(m, 1), true)
	check.eq(m.mp, 100)
	check.eq(MP.charging(m), false)
	check.eq(MP.tick(m, 1), false, "once")
end)

check.run("mp_rate", function()
	local m = MP.new(100)
	MP.spend(m, MP.ALL)
	check.eq(MP.tick(m, 2399, false, 1.25), false)
	check.eq(MP.tick(m, 1, false, 1.25), true)
end)

check.run("mp_max_change", function()
	local m = MP.new(100)
	MP.set(m, 80)
	MP.set_max(m, 50)
	check.eq(m.mp, 50)
	MP.set_max(m, 100)
	check.eq(m.mp, 50, "kept on a rise")
	MP.spend(m, MP.ALL)
	MP.set_max(m, 200)
	check.eq(m.mp, 0)
	check.eq(MP.tick(m, 3000), true)
	check.eq(m.mp, 200)
	MP.set_max(m, 5)
	check.eq(m.max, 10)
	MP.set_max(m, 5000)
	check.eq(m.max, 999)
end)

check.run("mp_refund", function()
	local m = MP.new(100)
	local st = MP.spend(m, 60)
	MP.refund(m, 60, st)
	check.eq(m.mp, 100)
	check.eq(MP.charging(m), false)
	MP.set(m, 40)
	st = MP.spend(m, 60)
	check.eq(st, true)
	MP.refund(m, 60, st)
	check.eq(m.charge, 0)
	check.eq(m.mp, 40, "only what was paid comes back")
	MP.refund(m, 60, false)
	check.eq(m.mp, 40, "one spend is refunded once")
	m = MP.new(999)
	MP.refund(m, MP.ALL, MP.spend(m, MP.ALL))
	check.eq(m.mp, 999, "Cure's 255 = all of it comes back")
end)

check.run("mp_fill", function()
	local m = MP.new(100)
	MP.spend(m, MP.ALL)
	MP.fill(m)
	check.eq(m.mp, 100)
	check.eq(m.charge, 0)
	check.eq(MP.tick(m, 5000), false)
end)

check.run("mp_shown", function()
	local m = MP.new(100)
	MP.set(m, 40)
	local f, c = MP.shown(m)
	check.near(f, 0.4, 1e-9)
	check.eq(c, false)
	MP.spend(m, MP.ALL)
	MP.tick(m, 1500)
	f, c = MP.shown(m)
	check.near(f, 0.5, 1e-9)
	check.eq(c, true)
	check.near(MP.net_charge(m), 0.5, 1e-9)
	MP.tick(m, 1499.9)
	check.eq(MP.net_charge(m) > 0, true, "never 0 while charging")
	MP.tick(m, 1)
	check.eq(MP.net_charge(m), 0)
end)

-- ---------------------------------------------------------------- sv_mp.lua
local hooks, callbacks, logs, players = {}, {}, {}, {}
local cv = {} -- no ConVar at all at first (nil-safe)
_G.SERVER = true
_G.hook = { Add = function(ev, n, fn) hooks[ev .. "/" .. n] = fn end }
_G.cvars = { AddChangeCallback = function(n, fn) callbacks[n] = fn end }
_G.GetConVar = function(n)
	if cv[n] == nil then return nil end
	return { GetBool = function() return cv[n] ~= 0 end, GetInt = function() return cv[n] end }
end
_G.IsValid = function(e) return e ~= nil and e.valid ~= false end
_G.engine = { TickInterval = function() return 1 / 60 end } -- 1 GFR a tick
_G.player = { GetAll = function() return players end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.KH2Sora = {
	IsSora = function(e) return e.sora end,
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
}
local writes = 0
local function newPly(id)
	local nw = {}
	local p = { sora = true, nw = nw }
	p.EntIndex = function() return id end
	local function set(_, k, v) nw[k] = v; writes = writes + 1 end
	p.SetNW2Int, p.SetNW2Float = set, set
	players[#players + 1] = p
	return p
end
require("kh2sora.sv_mp")
local function tick(n) for _ = 1, n or 1 do hooks["Tick/kh2sora_mp"]() end end

check.run("sv_mp_off_is_main", function()
	local a = newPly(1)
	check.eq(KH2Sora.MPOn(), false, "no ConVar")
	tick(3)
	cv.kh2sora_feature_magic, cv.kh2sora_mp_max = 0, 100
	cv.kh2sora_feature_limit, cv.kh2sora_feature_drive = 1, 0
	check.eq(KH2Sora.MPOn(), false, "Limit needs Drive")
	tick(3)
	check.eq(KH2Sora.MPSpend(a, 12, "cast"), nil)
	KH2Sora.MPFill(a, "form")
	check.eq(writes, 0)
	check.eq(#logs, 0)
	check.eq(a.kh2sora_mp, nil)
	cv.kh2sora_feature_drive = 1
	check.eq(KH2Sora.MPOn(), true)
	cv.kh2sora_feature_drive = 0
end)

check.run("sv_mp_pool", function()
	local a = players[1]
	local b = newPly(2)
	cv.kh2sora_feature_magic = 1
	tick()
	check.eq(a.nw.kh2sora_mp, 100)
	check.eq(a.nw.kh2sora_mpmax, 100)
	check.eq(KH2Sora.MPSpend(a, 12, "cast"), false)
	check.eq(a.nw.kh2sora_mp, 88)
	check.eq(b.nw.kh2sora_mp, 100, "each player his own pool")
	check.eq(logs[#logs], "MP spend ply=1 cost=12 mp=88 charge=0 why=cast")
	check.eq(KH2Sora.MPSpend(a, 255, "cast"), true)
	check.eq(a.nw.kh2sora_mpcharge, 1)
	local w = writes
	tick(10)
	check.eq(writes - w <= 2, true, "the charge is sent in steps, not every tick")
	tick(2989)
	check.eq(a.nw.kh2sora_mp, 0)
	check.eq(a.nw.kh2sora_mpcharge > 0, true)
	tick(2)
	check.eq(a.nw.kh2sora_mp, 100)
	check.eq(a.nw.kh2sora_mpcharge, 0)
	check.eq(logs[#logs], "MP charge done ply=1")
end)

check.run("sv_mp_max_fill_pause_reset", function()
	local a, b = players[1], players[2]
	KH2Sora.MPSpend(b, 60, "limit")
	cv.kh2sora_mp_max = 50
	callbacks.kh2sora_mp_max("", "100", "50")
	check.eq(a.nw.kh2sora_mp, 50)
	check.eq(b.nw.kh2sora_mp, 40)
	check.eq(b.nw.kh2sora_mpmax, 50)
	KH2Sora.MPRefund(b, 60, false)
	check.eq(b.nw.kh2sora_mp, 50)
	KH2Sora.MPSpend(a, 255, "cast")
	KH2Sora.MPPause(a, true)
	tick(4000)
	check.eq(a.nw.kh2sora_mp, 0, "paused")
	KH2Sora.MPFill(a, "form")
	check.eq(a.nw.kh2sora_mp, 50)
	check.eq(a.nw.kh2sora_mpcharge, 0)
	check.eq(logs[#logs], "MP fill ply=1 mp=50 why=form")
	KH2Sora.MPReset(a, "death")
	check.eq(KH2Sora.MPOf(a).mp, 50, "kept across death")
end)

-- review I4: become 0 -> 1 must not fill the MP or skip MP Charge
check.run("sv_mp_not_sora_keeps", function()
	local a = players[1]
	KH2Sora.MPSet(a, 20)
	KH2Sora.MPSpend(a, 255, "cast")
	KH2Sora.MPPause(a, false)
	tick(100)
	local ch = KH2Sora.MPOf(a).charge
	local nlog = #logs
	local r, no = KH2Sora.MPSpend(a, 12, "cast")
	check.eq(r, nil, "nothing is taken while MP Charge runs, and the caller can tell (M5)") check.eq(no, "charge")
	check.eq(#logs, nlog, "no spend in the log") check.eq(KH2Sora.MPOf(a).charge, ch)
	check.eq(ch > 0 and ch < 3000, true)
	for _, why in ipairs({ "off", "class" }) do
		KH2Sora.MPReset(a, why)
		a.sora = false
		check.eq(a.nw.kh2sora_mpmax, 0, "the clients see no pool")
		check.eq(a.nw.kh2sora_mpcharge, 0)
		check.eq(KH2Sora.MPOf(a), nil)
		tick(5000)
		check.eq(a.nw.kh2sora_mpmax, 0)
		cv.kh2sora_mp_max = 80
		callbacks.kh2sora_mp_max("", "50", "80")
		check.eq(a.nw.kh2sora_mpmax, 0, "a new maximum does not show it")
		a.sora = true
		check.eq(KH2Sora.MPOf(a).charge, ch, "the charge stood still")
		check.eq(KH2Sora.MPOf(a).mp, 0)
		check.eq(a.nw.kh2sora_mpmax, 80, "seen again")
		check.eq(a.nw.kh2sora_mpcharge > 0, true)
	end
	tick(5000)
	check.eq(KH2Sora.MPOf(a).mp, 80)
	a.sora = false
	tick()
	cv.kh2sora_feature_magic = 0
	tick()
	check.eq(a.kh2sora_mp, nil, "the feature off drops it also then")
	cv.kh2sora_feature_magic = 1
	a.sora = true
	cv.kh2sora_mp_max = 50
	callbacks.kh2sora_mp_max("", "80", "50")
end)

check.run("sv_mp_feature_off_midgame", function()
	local b = players[2]
	cv.kh2sora_feature_magic = 0
	tick()
	check.eq(b.kh2sora_mp, nil)
	check.eq(b.nw.kh2sora_mpmax, 0, "clients stop drawing the bar")
	local w, l = writes, #logs
	tick(5)
	check.eq(writes, w)
	check.eq(#logs, l)
end)
