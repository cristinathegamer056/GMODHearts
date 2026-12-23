-- A boss's place ring (core/bossclock.lua, entities/kh2sora_boss.lua NetworkVars PN / PT / PP<i> / PA<i>) for tests: read what the
-- server's stub entity holds (server), or play the server for a client's stub entity (give).
local BC = require("kh2sora.core.bossclock")
local R = {}

-- the frames a server entity (values in e.nw) holds now -> history (core/bossclock.lua), given back in on the next call
function R.read(e, h)
	h = h or BC.history()
	if (e.nw.PN or 0) > 0 then
		BC.take(h, e.nw.PN, e.nw.PT, function(i) local p = e.nw["PP" .. i]; return p.x, p.y, p.z, e.nw["PA" .. i] end)
	end
	return h
end
-- the newest frame he came to in no time: "cp" (a warp) | "cy" (a facing snap) -> the frame, the one before it | nil
function R.last(h, what)
	for i = #h, 1, -1 do if h[i][what] then return h[i], h[i - 1] end end
end

-- a client stub: the getters, and e:frame(t, x, y, z, yaw, warped, snapped) = the server's next KH2 frame, at time t
function R.give(e)
	local s = BC.sender()
	e.ring = { PN = 0, PT = 0 }
	for i = 0, BC.KEEP - 1 do
		e.ring["PP" .. i], e.ring["PA" .. i] = Vector(0, 0, 0), 0
		e["GetPP" .. i] = function(o) return o.ring["PP" .. i] end
		e["GetPA" .. i] = function(o) return o.ring["PA" .. i] end
	end
	function e:GetPN() return self.ring.PN end
	function e:GetPT() return self.ring.PT end
	function e:frame(t, x, y, z, yaw, warped, snapped)
		local n, i = BC.put(s, t)
		self.ring.PN, self.ring.PT = n, s.t0
		self.ring["PP" .. i], self.ring["PA" .. i] = Vector(x, y or 0, z or 0), BC.pack(yaw or 0, warped, snapped)
	end
	return e
end
return R
