-- KH2's line out of what the engine is told (it squares its share: core/townsky.lua engine): near, far, most
return function(from, to, most)
	local function round(v) return math.floor(v * 1e6 + 0.5) / 1e6 end
	if most <= 0 then return from, to, 0 end
	local a = (math.sqrt(2) - 1) / (3 - math.sqrt(2))
	local w = (to - from) * most / (1 + a)
	local near = from + a * (1 + a) * w
	return round(near), round(near + w / (most * most)), most * most
end
