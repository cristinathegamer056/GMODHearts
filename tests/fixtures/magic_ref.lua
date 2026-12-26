-- FIXTURE for the magic tests: the shape of the git-ignored gen/magic.lua (builder/gmod/magicdata.py), cut to what the tests read.
-- Source of the real numbers here: KH2 DATA through our own bake (03system magc / magi / cmd, 00battle atkp, P_EX100.mset; the
-- tables in our notes). Private: tests/fixtures/ is in tools/release-exclude.txt.
-- MADE UP = round numbers a test needs only as "some other row". Columns and rows no test reads are left out.
-- `combat` = the cast motions' gen/combat.lua rows (Combo.motion_info).
local function magi(fire, bliz, back, thunder)
	local t = {}
	for i = 1, 31 do t[i] = 0 end
	t[1], t[2], t[3] = fire[1], fire[2], 44 -- +0 / +4 / +8 Fire radius, height, time
	t[5], t[6], t[7], t[8] = bliz[1], bliz[2], bliz[3], back -- +16 / +20 / +24 / +28 Blizzard time, speed, radius, hitback
	t[9], t[10], t[11], t[12], t[13], t[14] = thunder[1], thunder[2], 340, 30, 6, 10 -- +32 .. +52 Thunder
	return t
end
local X = { 30, 50, 90 } -- MADE UP Blizzard
local T = { 150, 200 } -- MADE UP Thunder
local function row(sub, power, interval, sw)
	return { sub = sub, sw = sw or 0, stat = 1, power = power, react = 4, interval = interval or 0 }
end

local ref = {
	v = 1,
	spells = {
		fire = { kind = 0, cost = 12, ground = 56, finish = 57, air = 58, voice = 7, voice_fin = 11 },
		blizzard = { kind = 1, cost = 15, ground = 59, finish = 60, air = 61, voice = 7, voice_fin = 12 },
		thunder = { kind = 2, cost = 18, ground = 62, finish = 63, air = 64, voice = 7, voice_fin = 13 },
		cure = { kind = 3, cost = 255, ground = 65, air = 67, voice = 22, voice_self = 23 },
	},
	magi = {
		[0] = magi({ 200, 80 }, { 30, 40, 80 }, 50, { 150, 170 }), magi({ 200, 80 }, X, 100, T), magi({ 220, 130 }, X, 50, T),
		magi({ 220, 130 }, X, 100, T), magi({ 240, 180 }, { 26, 100, 120 }, 50, { 180, 200 }), magi({ 240, 180 }, X, 100, T),
	},
	atkp = {
		[248] = { row(0, 250) }, [249] = { row(0, 250) }, [250] = { row(0, 250) }, [251] = { row(768, 450) },
		[502] = { row(0, 50, 18), row(2, 150), row(256, 50, 18), row(258, 275), row(512, 50, 18), row(513, 50, 8), row(514, 50, 10),
			row(515, 150), row(1024, 50, 8, 1), row(1024, 50, 10, 2), row(1028, 175) },
		[708] = { row(0, 400), row(512, 500), row(1024, 600) },
	},
	motions = {
		m056 = { len = 80, cast = 22, recast = { 60, 80, 56 } }, m057 = { len = 100, cast = 28 }, m058 = { len = 84, cast = 28 },
		m059 = { len = 72, cast = 16 }, m060 = { len = 92, cast = 40 }, m061 = { len = 76, cast = 36 },
		m062 = { len = 68, cast = 18, recast = { 42, 68, 62 }, turn_target = { 0, 16, 15 } }, m063 = { len = 94, cast = 34 },
		m064 = { len = 72, cast = 30 }, m065 = { len = 68, cast = 18, turn_target = { 0, 16, 15 } }, m067 = { len = 72, cast = 30 },
	},
	combat = {
		m056 = { frames = 80, cmdlock = 8 }, m057 = { frames = 100, fin = { 54, 84 } },
		m058 = { frames = 84, nograv = { 16, 74 }, cmdlock = 20 },
		m059 = { frames = 72, combo_from = 36, turn = { { 0, 16, 15 } }, cmdlock = 8 },
		m060 = { frames = 92, fin = { 46, 76 }, turn = { { 0, 40, 15 } } },
		m061 = { frames = 76, nograv = { 16, 66 }, turn = { { 0, 40, 15 } }, cmdlock = 16 },
		m062 = { frames = 68, snap = 1, cmdlock = 8 }, m063 = { frames = 94, fin = { 42, 78 }, turn = { { 0, 12, 15 } } },
		m064 = { frames = 72, nograv = { 16, 58 }, turn = { { 0, 12, 15 } }, cmdlock = 26 },
		m065 = { frames = 68, snap = 1, cmdlock = 8 }, m067 = { frames = 72, nograv = { 16, 58 }, turn = { { 0, 12, 15 } }, cmdlock = 26 },
	},
}
for i, r in ipairs({ 280, 280, 600, 600, 1200, 1200 }) do ref.magi[i - 1][15] = r end -- +56 how far Cure reaches
return ref
