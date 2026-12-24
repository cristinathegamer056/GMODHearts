-- What a boss's first spawn would have to read, read before it: one piece a call, some seconds after the map has loaded or the bosses were switched
-- on. Pure. Under GMod: include("kh2sora/core/bosswarm.lua"); LuaJIT: require("kh2sora.core.bosswarm").
--   Warm.new() -> W
--   Warm.tick(W, on, steps) -> name | nil, err    call it once a second. on = bosses are on and somebody is here; steps() -> { { name, fn } .. } | nil
--       (not known yet: asked again). The piece done in this call; err = it failed (left out: the spawn reads it and says so itself)
--   Warm.list(W, text)    each call before it: the server's boss list ("name=Label;.."). A name that was not in it yet (a boss switched on later): all is
--       gone through again, after the same wait; what is read already costs nothing
--   W.done    everything was read
local Warm = {}
Warm.WAIT = 5 -- calls first (ours): the map's own loading is over

function Warm.new() return { n = 0, names = {} } end
function Warm.list(W, text)
	local new = false
	for name in text:gmatch("([%w_]+)=") do
		if not W.names[name] then W.names[name], new = true, true end
	end
	if new and W.list then W.list, W.done, W.n = nil, nil, 0 end
end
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
