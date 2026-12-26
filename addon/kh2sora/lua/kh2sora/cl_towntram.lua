-- The tram of Twilight Town on this screen: the time it is drawn at, its colour, its sound. Its model hangs in the area's picture (cl_townobj.lua objects.tram). Asleep until one stands.
--   KH2Sora.TownTramClock(ply, now)     from sh_towntram.lua, in his own command. Whoever stands on it is foreseen, so he is ahead of what the server last said; the tram is drawn at HIS
--                                       time, or it would lag behind his feet by the way to the server and back. Alone on one's own PC: no such command, CurTime() is it
--   KH2Sora.TownTramThink(e)            each frame from the entity: it stands there, solid too ; its sound, that of who jumps onto it, the prompt
--   KH2Sora.TownTramShow(key, m, about) -> true | nil      about = the picture's objects.tram. Where it is in the area: m = { xx, xy, xz, x, yx, .. } as core/townobj.lua has a bone
--   KH2Sora.TownTramDress(own)          the colour of its place on its pictures: own = { [material] = 1 | 255/128 }. KH2: one colour from all sides, as every figure (cl_townsky.lua)
--   KH2Sora.TownTramQuiet(e)            it goes: no sound
-- Other players who ride are drawn where the server last had them, so they stand a little behind their place on it: v x (ping + 0.1 s), about 25 u at 100 ms (our notes).
local T = KH2Sora.TownTram
local Tram, Arena = T.Tram, include("kh2sora/core/arena.lua")
assert(Arena, "kh2sora: core/arena.lua did not load")
local LOUD = 0.8 -- DATA: the volume of its three entries in the PC's sound file (its SCD)
-- How far they carry: full up to NEAR from the camera, then evenly less, nothing at `far` (builder/town/tram.py has KH2's sources; the picture's table has far for this area). The
-- engine's own fall-off is another curve: LEVEL is so loud that it does nothing up to there, and the volume does it
local LEVEL, NEAR, FAR = 110, 560 / 2.54, 3550 / 2.54 -- dB ; u ; u, KH2's usual one (a build without the number)
local STEPS = 25 -- DATA F_TT000.mset, motions 252 and 253, trigger 2 (9, 0): the sound of his feet as at every jump (gen/sounds.lua `step`, 16 + 9)
local FADE = 0.15 -- s. GUESS: KH2 ends the loop with the motion
local JUMP, SOFTLY = 0.25, 0.05 -- s: another ping is taken at once ; of each command's difference, else

local lead = nil
function KH2Sora.TownTramClock(ply, now)
	if ply ~= LocalPlayer() or not IsFirstTimePredicted() then return end
	local mine = now - engine.TickInterval() - UnPredictedCurTime() -- (he is drawn between his last two places)
	if not lead or math.abs(mine - lead) > JUMP then lead = mine else lead = lead + (mine - lead) * SOFTLY end
end
local function drawn() return CurTime() + (lead or 0) end

local function loud(e, at)
	local far = e.far or FAR
	local d = (MainEyePos and MainEyePos() or EyePos()):Distance(at)
	return LOUD * math.max(0, math.min(1, 1 - (d - NEAR) / math.max(far - NEAR, 1)))
end
local function sound(e, time)
	if not e.noise then return end -- (none in this build, or its picture is not here yet)
	local g, was = T.stretch(e)
	local _, v = Tram.at(e.t, g, time, was)
	local moves = v > 0 and not (KH2Sora.ArenaCovers and KH2Sora.ArenaCovers())
	local vol = moves and loud(e, e:GetPos()) or 0
	if moves == (e.loud == true) then
		if moves and math.abs(vol - e.vol) > 0.01 then
			e.vol = vol
			e.snd:ChangeVolume(vol, 0)
		end
		return
	end
	e.loud, e.vol = moves, vol
	if not moves then
		e.snd:FadeOut(FADE)
		return
	end
	if not e.snd then
		e.snd = CreateSound(e, e.noise)
		e.snd:SetSoundLevel(LEVEL)
	end
	e.snd:PlayEx(vol, 100)
end

-- everybody who jumps onto it: the tram's own two sounds, and his feet
local seen = setmetatable({}, { __mode = "k" }) -- [player] = the start (KS_mseq) that was heard
local function leaps(e)
	for _, ply in ipairs(player.GetAll()) do
		local mode = ply.GetKS_mseq and ply.GetMode and T.Leap.MODES[KH2Sora.AnimPick.mode_name(ply:GetMode()) or ""]
		if not mode or ply:IsDormant() then seen[ply] = nil
		elseif seen[ply] ~= ply:GetKS_mseq() then
			seen[ply] = ply:GetKS_mseq()
			local file, vol = mode == 1 and e.jump or mode == 2 and e.jumpon, loud(e, ply:GetPos())
			if file and vol > 0 then ply:EmitSound(file, LEVEL, 100, vol, CHAN_AUTO) end
			if KH2Sora.Sound and KH2Sora.Sound.play_step then KH2Sora.Sound.play_step(ply, STEPS) end
		end
	end
end

-- KH2's two reaction commands in the Reaction slot (cl_reaction.lua): shown wherever they are offered, dark when he cannot use them now. None on the skateboard: the button is its Grind there (sh_board.lua BoardInput)
local RC = "tram_rc"
local function prompt()
	local RS, me = KH2Sora.ReactionSlot, LocalPlayer()
	if not RS then return end
	local kind = IsValid(me) and me:Alive() and KH2Sora.IsSora(me) and me:GetMoveType() ~= MOVETYPE_NOCLIP and not me:InVehicle() and not (KH2Sora.BoardMode and KH2Sora.BoardMode(me)) and T.offer(me, me:GetPos()) or nil
	if not kind then
		if RS.entries[RC] then RS.clear(RC) end
		return
	end
	local anti = me.GetKS_form ~= nil and me:GetKS_form() == T.Leap.ANTI or nil
	local dim = kind == 1 and KH2Sora.InAir(me) or anti
	local text, was = T.Leap.KINDS[kind].text, RS.entries[RC]
	if was and was.text == text and was.dim == (dim or nil) and was.lasts == anti then return end
	RS.set(RC, { text = text, action = not dim and "tram" or nil, keys = { use = not dim or nil }, glyph = true, dim = dim or nil, lasts = anti })
end

local shown = {} -- [key] = the tram
function KH2Sora.TownTramThink(e)
	local time = drawn()
	T.put(e, time)
	shown[e:GetKey()] = e
	sound(e, time)
	leaps(e)
	prompt()
end
function KH2Sora.TownTramQuiet(e)
	if e.snd then e.snd:Stop() end
	e.snd, e.loud = nil, nil
	if KH2Sora.ReactionSlot then KH2Sora.ReactionSlot.clear(RC) end
end

local P = {}
function KH2Sora.TownTramShow(key, m, about)
	local e = shown[key]
	if not IsValid(e) or not e.built then return nil end
	e.noise, e.jump, e.jumpon, e.far = about.sound, about.jump, about.jumpon, about.far -- (the files' names stand in the picture's table)
	local p = T.pose(e, drawn(), P)
	m[1], m[2], m[3], m[4] = p.c, -p.s, 0, p[1]
	m[5], m[6], m[7], m[8] = p.s, p.c, 0, p[2]
	m[9], m[10], m[11], m[12] = 0, 0, 1, p[3]
	T.put(e, drawn()) -- (a command of his may have put it elsewhere since)
	return true
end

local TINT = Vector(1, 1, 1)
function KH2Sora.TownTramDress(key, own)
	local e = shown[key]
	local r, g, b
	if KH2Sora.MapDim then r, g, b = KH2Sora.MapDim() end
	local c = KH2Sora.TownHue and IsValid(e) and KH2Sora.TownHue(e)
	for mat, k in pairs(own) do
		TINT.x = Arena.gain((r or 1) * k * (c and c[1] / 128 or 1))
		TINT.y = Arena.gain((g or 1) * k * (c and c[2] / 128 or 1))
		TINT.z = Arena.gain((b or 1) * k * (c and c[3] / 128 or 1))
		mat:SetVector("$color2", TINT)
	end
end
