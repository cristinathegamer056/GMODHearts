-- A word before the bright, flashing light of a boss (Sephiroth plan Task 14, D-BOSS-290; Data Axel's fire too; ours, KH2 has none): one line on a fighter's own screen at his first fight against him, then never
-- again on this PC. Only a fighter: the line says how to get out of the fight.
-- When: WAIT s after the fight has begun. KH2's start scene has taken the HUD away by then: our box shows the line in the scene, over the place of the command menu (cl_ownlines.lua,
-- core/ownlines.lua SOON_MARK), and it goes on there for the first seconds of the fight. Sephiroth's first white is his Flash: he only stands for the first 220 KH2 frames, 3.7 s (DATA his script). Axel's fire stands round the
-- ring from the first picture on: there the settings' word (next line) is the one that comes in time. Without that scene it is in our box at once.
-- That is short, so the settings warn before he is called as well (core/bosspage.lua help).
-- Saved as the cookie "kh2sora_light_<boss>". Not while this PC's build has not the boss: a stand-in shows no light, so the first fight with it is still to come.
if not CLIENT then return end
local WAIT, EVERY = 0.2, 0.1 -- s (ours)
local OUT = " If that can harm you, leave now: GMODHearts settings > Boss battles > Leave the fight. Brightness of the light effects (page Screen and controls) makes only part of it softer."
local LINE = { sephiroth = "Bright, flashing light: in this fight the screen turns white many times." .. OUT,
	saix = "Bright, flashing light: in this fight blasts flash, and the screen turns white several times." .. OUT,
	xaldin = "Bright, flashing light: in this fight the screen turns white several times, many times during his Jump." .. OUT,
	larxene = "Bright, flashing light: in this fight lightning strikes again and again, and the screen turns white." .. OUT,
	xigbar = "Bright, flashing light: in this fight the screen turns white several times, and shots flash." .. OUT,
	axel = "Bright, flickering fire: it fills the picture in this fight, and sometimes the screen turns white." .. OUT }
local KEY = "kh2sora_light_"

local ent, since, name = nil, 0, nil -- the boss he fights ; from when on ; his name while the line is still to come
local at = 0
hook.Add("Think", "kh2sora_bosswarn", function()
	local now = CurTime()
	if now < at and now > at - 1 then return end
	at = now + EVERY
	local me = LocalPlayer()
	local b = IsValid(me) and me:GetNW2Entity("kh2sora_boss", NULL) or nil
	if not IsValid(b) then ent, name = nil, nil return end
	if b ~= ent then
		local n = b.GetBossName and b:GetBossName() or ""
		if n == "" then return end -- (it comes a moment after him)
		ent, since = b, now
		name = LINE[n] and cookie.GetString(KEY .. n) ~= "1" and n or nil
	end
	if not name or now - since < WAIT then return end
	KH2Sora.OwnLine(LINE[name], nil, 2)
	if KH2Sora.BossFxTable(name) then cookie.Set(KEY .. name, "1") end
	name = nil
end)
