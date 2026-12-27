-- Sephiroth's pull in the real Move hook (sh_move.lua, tests/lib/move_stub.lua), and what sv_boss.lua tells the players of it (tests/lib/seph_glue.lua: his glue with a made-up script).
local check = require("lib.check")
local Stub = require("lib.move_stub")
local Units = require("kh2sora.core.units")
local BossGen = require("kh2sora.core.bossgen")
local HIS = BossGen.PULL.sephiroth
local V = Stub.V
local function world(server) return Stub.new({ server = server, cv = {}, gen = {} }) end
-- a Sora 1,000 cm (GMod +x) from the middle of a pull that begins at t0 -> p, boss
local function sora(W, cm, t0, name)
	local p = W.player({ id = 1 })
	p.GetNW2Int = function(_, _, d) return d end
	p.pos = V(Units.khcm_to_u(cm), 0, 0)
	local b = { GetPullT0 = function(s) return s.t0 end, GetPullPos = function() return V(0, 0, 0) end, GetBossName = function() return name or "sephiroth" end, t0 = t0 }
	W.KH.BossOf = function(q) return q == p and not p.watcher and b or nil end
	return p, b
end
local function cm(p) return Units.u_to_khcm(p.pos.x) end

check.run("both sides draw him in by 6 cm a GFR from the moment it begins on and for its length, no earlier and no longer", function()
	for _, server in ipairs({ true, false }) do
		local W = world(server)
		W.use()
		local p, b = sora(W, 1000, 0)
		for _ = 1, 20 do W.tick({ [p] = {} }) end
		check.near(cm(p), 1000, 0.01, "none")
		b.t0 = CurTime() + 0.3
		local n0; for n = 1, 60 do W.tick({ [p] = {} }); if cm(p) < 999.9 then n0 = n break end end
		check.near(n0 * engine.TickInterval(), 0.3, 0.05)
		local x, t = cm(p), CurTime()
		for _ = 1, 60 do W.tick({ [p] = {} }) end
		check.near((x - cm(p)) / ((CurTime() - t) * 60), 6, 0.25)
		b.t0 = CurTime() - HIS.len / 60; W.tick({ [p] = {} }); W.tick({ [p] = {} }); x = cm(p) -- (a step under way is drawn to its end)
		for _ = 1, 10 do W.tick({ [p] = {} }) end
		check.near(cm(p), x, 0.01, "over by itself")
	end
end)

check.run("who runs straight away gets on, 2 cm a GFR; in the air it pulls as well", function()
	local W = world(true); W.use()
	local p, b = sora(W, 600, 1e-3)
	b.t0 = CurTime()
	local x = cm(p)
	for _ = 1, 100 do W.tick({ [p] = { y = 1, yaw = 0 } }) end
	check.near(cm(p) - x, 180, 60)
	p, b = sora(W, 1000, 1e-3); b.t0 = CurTime()
	W.tick({ [p] = { down = { [IN_JUMP] = true } } })
	for _ = 1, 8 do W.tick({ [p] = {} }) end
	check.eq(p.pos.z > 1, true, "in the air"); check.eq(cm(p) < 970, true, cm(p))
end)

check.run("held, a watcher, another boss, a boss entity from before: nobody is drawn", function()
	for _, how in ipairs({ "held", "watcher", "axel", "old" }) do
		local W = world(true); W.use()
		local p, b = sora(W, 1000, 1e-3, how == "axel" and "axel" or nil)
		b.t0 = CurTime()
		W.KH.BossHolding = function() return true end
		if how == "held" then p.GetNW2Int = function(_, k, d) return k == "kh2sora_cap" and 254 or d end elseif how == "watcher" then p.watcher = true elseif how == "old" then b.GetPullT0 = nil end
		for _ = 1, 20 do W.tick({ [p] = {} }) end
		check.near(cm(p), 1000, 0.01, how)
	end
end)
