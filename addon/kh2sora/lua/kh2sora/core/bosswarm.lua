-- What a boss's first spawn would have to read, read before it: one piece a call, some seconds after the map has loaded or the bosses were switched
-- on. Pure. Under GMod: include("kh2sora/core/bosswarm.lua"); LuaJIT: require("kh2sora.core.bosswarm").
--   Warm.new() -> W
--   Warm.tick(W, on, steps) -> name | nil, err    call it once a second. on = bosses are on and somebody is here; steps() -> { { name, fn } .. } | nil
--       (not known yet: asked again). The piece done in this call; err = it failed (left out: the spawn reads it and says so itself)
--   W.done    everything was read
local Warm = {}
Warm.WAIT = 5 -- calls first (ours): the map's own loading is over

function Warm.new() return { n = 0 } end
function Warm.tick(W, on, steps)
	if W.done then return nil end
	if not on then W.n = 0 return nil end
	W.n = W.n + 1
	if W.n <= Warm.WAIT then return nil end
	if not W.list then
		W.list, W.i = steps(), 0
		if not W.list then return nil end
	end
	W.i = W.i + 1
	local s = W.list[W.i]
	local ok, err = true, nil
	if s then ok, err = pcall(s[2]) end
	if W.i >= #W.list then W.done = true end -- (a piece may have added others)
	if not s then return nil end
	return s[1], not ok and tostring(err) or nil
end

return Warm
