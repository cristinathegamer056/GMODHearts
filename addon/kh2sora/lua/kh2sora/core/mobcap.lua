-- How many enemies at once: KH2's spawn limiter. Pure. Every kind has a cost (DATA 00objentry), the room a limit (the host's, 50 = KH2's room).
-- Under GMod: include("kh2sora/core/mobcap.lua"); LuaJIT: require.
--   MobCap.HEADS = 60                     never more heads than that, whatever they cost (ours)
--   MobCap.used(costs) -> n               the sum of a list of costs
--   MobCap.may(costs, cost, limit) -> bool     has one more of this cost room
local MobCap = { HEADS = 60 }

function MobCap.used(costs)
	local n = 0
	for _, c in ipairs(costs) do n = n + c end
	return n
end
function MobCap.may(costs, cost, limit)
	return #costs < MobCap.HEADS and MobCap.used(costs) + cost <= limit
end

return MobCap
