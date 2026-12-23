-- core/bosswarm.lua: what a boss's first spawn would read, read before it, one piece a second
local check = require("lib.check")
local Warm = require("kh2sora.core.bosswarm")

check.run("waits, then one piece a call; a piece may add others; one that fails is said and left out", function()
	local W, did, asked = Warm.new(), {}, 0
	local list
	list = { { "a", function() did[#did + 1] = "a" list[#list + 1] = { "c", function() did[#did + 1] = "c" end } end }, { "b", function() error("gone") end } }
	local function steps() asked = asked + 1 return asked > 2 and list or nil end
	for _ = 1, 20 do check.eq(Warm.tick(W, false, steps), nil) end
	check.eq(asked, 0, "bosses off: nothing, not even asked")
	for _ = 1, Warm.WAIT do check.eq(Warm.tick(W, true, steps), nil) end
	check.eq(asked, 0)
	Warm.tick(W, false, steps) -- off again: the wait starts anew
	for _ = 1, Warm.WAIT do Warm.tick(W, true, steps) end
	check.eq(asked, 0)
	check.eq(Warm.tick(W, true, steps), nil); check.eq(Warm.tick(W, true, steps), nil) -- (the server's list is not there yet)
	check.eq((Warm.tick(W, true, steps)), "a")
	local n, err = Warm.tick(W, true, steps); check.eq(n, "b"); check.eq(err:find("gone") ~= nil, true); check.eq(W.done, nil)
	check.eq((Warm.tick(W, true, steps)), "c"); check.eq(W.done, true)
	check.eq(Warm.tick(W, true, steps), nil); check.eq(table.concat(did), "ac"); check.eq(asked, 3)
end)

check.run("nothing to read: done", function()
	local W = Warm.new()
	for _ = 1, Warm.WAIT + 1 do Warm.tick(W, true, function() return {} end) end
	check.eq(W.done, true)
end)
