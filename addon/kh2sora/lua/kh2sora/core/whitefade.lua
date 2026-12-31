-- A fade to white and back, in time (D-BOSS-73). Pure: no GMod globals. Under GMod: include("kh2sora/core/whitefade.lua"). Drawn by cl_white.lua.
--   WhiteFade.at(w, g) -> 0..1     w = { from =, full =[, hold =, done =] } in the unit of g (GFR: 60 a second), steps of a straight line as KH2's
--       fade (PUBLIC, two recordings of a beaten boss: 127 GFR, the brightness of the picture climbs evenly); no hold = white to the end
--   WhiteFade.cut(a, g, len) -> a | nil     broken off while it was a white: back to the picture in len, g after that; nil = over
--   WhiteFade.from(age, n) -> 0..1     KH2's fader when it goes back to the picture (EXE, its step EXE): two full
--       frames, then as many steps down as the event says
local WhiteFade = {}
function WhiteFade.from(age, n) return age < 2 and 1 or math.max(0, 1 - (age - 1) / n) end

function WhiteFade.at(w, g)
	if g < w.from then return 0 end
	if g < w.full then return (g - w.from) / (w.full - w.from) end
	if not w.hold or g < w.hold then return 1 end
	if g >= w.done then return 0 end
	return (w.done - g) / (w.done - w.hold)
end

function WhiteFade.cut(a, g, len)
	local v = a * (1 - math.max(0, g) / len)
	return v > 0 and v or nil
end

return WhiteFade
