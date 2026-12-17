-- The one place KH2 length units (KH cm) are converted to GMod units. Pure: no GMod globals.
-- Under GMod: local Units = include("kh2sora/core/units.lua").
local Units = {}

-- KH cm per GMod unit. 1 GMod unit = 1 inch = 2.54 cm (GMod/Hammer convention).
-- Measured and kept per our notes (Task 7): Sora's 170.7 KH cm idle height = 67.2 u, inside the
-- 72 u player hull.
Units.KHCM_PER_UNIT = 2.54

function Units.khcm_to_u(x)
	return x / Units.KHCM_PER_UNIT
end

function Units.u_to_khcm(x)
	return x * Units.KHCM_PER_UNIT
end

return Units
