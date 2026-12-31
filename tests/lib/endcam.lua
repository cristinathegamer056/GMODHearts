-- a made-up arrival / farewell (core/bossending.lua): our own numbers, no KH2 data
return function(kind)
	local function key(v) return { { 0, 0, v, 0, 0 } } end
	local arrive = kind == "arrive"
	local len = arrive and 500 or 440
	return {
		len = len, fades = { { len - 38, 40, 1 } }, mark = { 0, -300, 0 }, apart = 350,
		shots = { { 0, len, { key(100), key(150), key(-100), key(0), key(100), key(50), key(0), key(40) } } },
		him = arrive and { { 0, 233, 0, -1, -1, 0 }, { 210, 234, 0, 40, 100, 10 } } or { { 0, 234, 40, -1, -1, 0 }, { 220, 233, 0, -1, -1, 0 } },
		sora = arrive and { { 0, "EEX00001C", 0, -1, -1, 0 }, { 230, "EEX00016A", 0, 24, 104, 10 } } or { { 0, "EEX00016A", 24, 24, 104, 0 }, { 360, "EEX00001C", 0, -1, -1, 0 } },
		seen = arrive and { { 0, 1 }, { 124, 72 } } or { { 0, 72 }, { 304, 1 } },
		fx = { arrive and 40 or 220, 10, -60, 2, 1 }, se = { 0, arrive and 7315041 or 7315051 }, smear = arrive and { 364, 404 } or nil,
	}
end
