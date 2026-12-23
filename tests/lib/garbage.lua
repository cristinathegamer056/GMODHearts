-- KB of garbage a picture makes: require("lib.garbage")(paint [, pictures]) -> the lowest of three measurements, because LuaJIT's own memory counts
-- too when it compiles something meanwhile.
return function(paint, n)
	n = n or 200
	local low = math.huge
	for _ = 1, 3 do
		collectgarbage(); collectgarbage("stop")
		local k = collectgarbage("count")
		for _ = 1, n do paint() end
		low = math.min(low, (collectgarbage("count") - k) / n)
		collectgarbage("restart")
	end
	return low
end
