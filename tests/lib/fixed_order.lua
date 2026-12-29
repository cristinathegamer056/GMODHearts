-- For tests whose course must be the same each time: pairs() over a table with tables as keys (entities, players) goes by their addresses, another way in every process. Here it goes
-- by a number each got when it was made, shuffled by the order's number: so there are as many ways as wanted, and each can be had again.
--   local Order = require("lib.fixed_order")     from now on pairs is this one, for everybody
--   Order.use(n)       another way (1, 2, ..); what is made from now on is numbered from 1 again
--   Order.made(o) -> o     it gets the next number. Whoever has none gets one where pairs first meets it
--   Order.loose        how often pairs met two without a number at once: their order was the address's
local Order = { loose = 0 }
local PRIME = 10007
local nr, last, by = setmetatable({}, { __mode = "k" }), 0, 1
local real, real_next, sort, kind = pairs, next, table.sort, type

function Order.made(o) last = last + 1; nr[o] = (last * by) % PRIME + last / 1e6; return o end
function Order.use(n) last, by = 0, (n * 3571) % PRIME end

local RANK = { number = 1, string = 2, boolean = 3, table = 4, ["function"] = 5, userdata = 4, cdata = 4 }
local function less(a, b)
	local ka, kb = kind(a), kind(b)
	if ka ~= kb then return RANK[ka] < RANK[kb] end
	if ka == "number" or ka == "string" then return a < b end
	if ka == "boolean" then return a and not b end
	return nr[a] < nr[b]
end
function pairs(t)
	local objects = false
	for k in real_next, t do local w = kind(k); if w ~= "number" and w ~= "string" then objects = true break end end
	if not objects then return real(t) end
	local l, new = {}, 0
	for k in real_next, t do
		l[#l + 1] = k
		local w = kind(k)
		if w ~= "number" and w ~= "string" and w ~= "boolean" and not nr[k] then new = new + 1; Order.made(k) end
	end
	if new > 1 then Order.loose = Order.loose + 1 end
	sort(l, less)
	local i = 0
	return function()
		while true do
			i = i + 1
			local k = l[i]
			if k == nil then return nil end
			local v = t[k]
			if v ~= nil then return k, v end -- (taken out on the way: not met, as with next)
		end
	end
end
_G.pairs = pairs
return Order
