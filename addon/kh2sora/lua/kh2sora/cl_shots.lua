-- Wisdom Form's bullets as this client draws them, and the Quick Run effect (wisdom task 9). A picture only: the hits are the server's
-- (sv_shots.lua), nothing is sent either way. Off (no pick asked, nothing drawn) while kh2sora_feature_drive or _wisdom is 0.
--   Shots: the drawn motion (KH2Sora.Anim pick.base / .frame / .mseq) of every Sora seen in a form with `shoots` runs through
--   core/sndtrig.lua against its shot frames (gen/wisdom_combat.lua), so each one starts once, at its drawn frame, from the drawn
--   Keyblade's tip. A Sora first seen mid-swing (joined, back in view) shows only the shots still to come. They fly by
--   core/shots.lua like the server's, homing on his networked target (LockTarget, else AutoTarget), one whole GFR at a time of game
--   time, drawn between two of them.
--   End: the first of what he can target (KH2Sora.TargetCands) or a solid prop that it touches, the map, or its life. The server's
--   bullet may end a frame or two apart (lag): the damage and the push are the server's.
--   Picture: KH2's recorded elements through KH2Sora.FX.code (cl_fx.lua, fxhookup work; index forms.wisdom.code shot / end0 / end3 /
--   end5) when it is there and starts something; else a plain glow (GUESS, ours: no KH2 effect) and one line "FX no wisdom effects".
--   Sounds: the shot's is in his motion table (se999 #11), an end's here (Sound.play_effect "shot21".., DATA recipe effects).
--   Quick Run: at the drawn start of motion `qrun` the effect of its level (EXE: id = level + 0x6C, LV1 none), 6 GFR later
--   its sound (DATA wait 0.1 s). Base Sora's needs FX.code to take the form 0 (index `quickrun`): until then only its sound plays.
-- Logs (kh2sora_debug_fx 1): kh2sora: SHOTDRAW spawn ply=%d el=%d fx=%d | SHOTDRAW end ply=%d el=%d why=hit|wall|life|gone age=%d |
--   QRUNDRAW ply=%d lv=%d fx=%d
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Shots = need("kh2sora/core/shots.lua")
local SndTrig = need("kh2sora/core/sndtrig.lua")
local Blade = need("kh2sora/core/blade.lua")
local Forms = need("kh2sora/core/forms.lua")
local Units = need("kh2sora/core/units.lua")
local M = need("kh2sora/core/movemath.lua")
local Params = need("kh2sora/core/params.lua")
local GFR_S = need("kh2sora/core/clock.lua").GFR_PER_SECOND

local GLOW = Units.khcm_to_u(60) -- GUESS: ours, the plain glow's width (the recorded wisdom.20 replaces it)
local GLOW_COL = Color(150, 200, 255) -- GUESS: ours
local QRUN_WAIT = 6 -- DATA sounds_recipe.json effects sora.110 / wisdom.110 wait 0.1 s (builder wait_gfr)
local QRUN = { trig = { { f = 0, what = "fx" }, { f = QRUN_WAIT, what = "snd" } }, len = math.huge }
local MAXGAP = 32 -- GFR flown in one frame at most: a longer stop ends every bullet anyway

local cvDrive, cvWisdom = GetConVar("kh2sora_feature_drive"), GetConVar("kh2sora_feature_wisdom")
local cvDebug
local mat
local live, per, acc, last, serial = {}, setmetatable({}, { __mode = "k" }), 0, nil, 0
local trigs = setmetatable({}, { __mode = "k" }) -- gen motion row -> { len, trig }
local saidNoFx = false

local function on() return cvDrive ~= nil and cvDrive:GetBool() and cvWisdom ~= nil and cvWisdom:GetBool() end
local function dbg(fmt, ...)
	cvDebug = cvDebug or GetConVar("kh2sora_debug_fx")
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(fmt, ...) end
end
local function kh(v) return M.from_gmod(v.x, v.y, v.z) end
local function gm(p) return Vector(M.to_gmod(p)) end

local function effect(ply, what, at, tag) -- -> how many recorded elements started
	local fx = KH2Sora.FX
	if not fx or not fx.code then return 0 end
	return fx.code(ply, what, at, tag) or 0
end

local function wall(a, b, ply)
	local tr = KH2Sora.MapLine({ start = gm(a), endpos = gm(b), mask = MASK_SOLID, filter = Shots.stops, town = "attack" }, ply)
	if tr.StartSolid then return a end
	return tr.Hit and kh(tr.HitPos) or nil
end

-- where the drawn bullet is now: between its last two GFR
local function drawn(b)
	local p, q = b.prev, b.pos
	return gm({ x = p.x + (q.x - p.x) * acc, y = p.y + (q.y - p.y) * acc, z = p.z + (q.z - p.z) * acc })
end

local function finish(b, why)
	if b.why then return end
	b.why = why
	dbg("SHOTDRAW end ply=%d el=%d why=%s age=%d", IsValid(b.ply) and b.ply:EntIndex() or 0, b.el, why, b.age)
	if b.fx and KH2Sora.FX and KH2Sora.FX.code_end then KH2Sora.FX.code_end(b.ply, b.tag) end
	if why ~= "hit" and why ~= "wall" then return end -- faded away: no burst (GUESS-light: Kairi)
	local at, sub = gm(b.pos), Shots.sub(b.el)
	effect(b.ply, "end" .. sub / 256, at, b.tag .. "e")
	if KH2Sora.Sound and KH2Sora.Sound.play_effect then KH2Sora.Sound.play_effect(at, "shot" .. Shots.burst(sub), b.form) end
end

local function shoot(ply, pick, t, row)
	local feet = kh(pick.draw_org or ply:GetPos())
	local yaw = M.cam_yaw(pick.draw_yaw or KH2Sora.DrawYaw(ply))
	local tip = row.tip and row.tip[t.f] or { 0, 100, 0 } -- no tip: about his chest (GUESS, as sv_shots.lua)
	local from = Blade.world_point({ x = tip[1], y = tip[2], z = tip[3] }, feet, yaw)
	local b = Shots.new(from, { x = math.sin(yaw), y = 0, z = math.cos(yaw) }, t.el)
	serial = serial + 1
	b.ply, b.form, b.tag = ply, pick.form, "shot" .. serial
	local lock, auto = ply.GetLockTarget and ply:GetLockTarget(), ply.GetAutoTarget and ply:GetAutoTarget()
	b.tgt = IsValid(lock) and lock or IsValid(auto) and auto or nil
	local inWall = wall({ x = feet.x, y = from.y, z = feet.z }, from, ply) ~= nil
	local n = inWall and 0 or effect(ply, "shot", function() return not b.why and drawn(b) or nil end, b.tag)
	b.fx = n > 0
	if not b.fx and not inWall and not saidNoFx then
		saidNoFx = true
		KH2Sora.Log("FX no wisdom effects: a plain glow for his shots (kh2sora_feature_fx 1 and a Convert-Sora with the recording draw KH2's)")
	end
	dbg("SHOTDRAW spawn ply=%d el=%d fx=%d", ply:EntIndex(), t.el, n)
	if inWall then return finish(b, "wall") end
	live[#live + 1] = b
end

local function quickrun(ply, pick, what)
	local lvs = {}
	for id, d in pairs(Forms.DEFS) do
		local c = d.lvCvar and GetConVar(d.lvCvar)
		lvs[id] = c and c:GetInt() or nil
	end
	local lv = Forms.growth_level("quickrun", pick.form or 0, lvs, true)
	if lv < 2 then return end
	if what == "fx" then
		dbg("QRUNDRAW ply=%d lv=%d fx=%d", ply:EntIndex(), lv, effect(ply, "qrun" .. lv, nil, "qrun"))
	elseif KH2Sora.Sound and KH2Sora.Sound.play_effect then
		KH2Sora.Sound.play_effect(ply:GetPos(), "qrun", pick.form)
	end
end

local function trigOf(row)
	local t = trigs[row]
	if not t then
		t = { len = math.huge, trig = {} } -- a swing never loops: a frame going back is a prediction correction, however far
		for i, s in ipairs(row.shots or {}) do t.trig[i] = { f = s[1], el = s[2] } end
		trigs[row] = t
	end
	return t
end

local function watch(ply, now)
	local s = per[ply]
	if not s then
		s = SndTrig.new()
		per[ply] = s
		SndTrig.pause(s) -- first sight mid-motion: a resume, no burst
	end
	local pick = not ply:IsDormant() and not (KH2Sora.StandIn and KH2Sora.StandIn(ply)) and KH2Sora.Anim(ply) or nil
	if not pick or not pick.base then
		SndTrig.pause(s)
		return
	end
	local def, row = Forms.DEFS[pick.form or 0], nil
	if def and def.shoots and (pick.mode == "attack" or pick.mode == "airattack") then
		local gen = KH2Sora.FormGen and KH2Sora.FormGen[pick.form]
		row = gen and gen.motion and gen.motion[pick.base]
	end
	local data = row and trigOf(row) or pick.base == "qrun" and QRUN or nil
	for _, t in ipairs(SndTrig.advance(s, pick.base, pick.mseq, pick.frame or 0, data, now)) do
		if t.el then shoot(ply, pick, t, row) else quickrun(ply, pick, t.what) end
	end
end

local Actor = include("kh2sora/core/actor.lua")
-- the targets of one owner, once per frame (several bullets of one Sora share them)
local function bodies(ply, memo)
	local l = memo[ply]
	if l then return l end
	l = {}
	for _, c in ipairs((KH2Sora.TargetCands(ply, ply:GetPos()))) do
		local h = c.h or Params.tgtUp.value
		-- (drawn only: a boss's body where he is seen, as the bullet's aim below; the rows hold his newest networked place)
		local d = KH2Sora.IsBoss and KH2Sora.IsBoss(c.ent) and kh(Actor.point_drawn(c.ent)) or c
		if c.alive ~= false then
			local t = { ent = c.ent, pos = { x = d.x, y = d.y - h, z = d.z }, r = c.r or Params.tgtR.value, h = h * 2 }
			l[#l + 1] = d ~= c and KH2Sora.BossTarget and KH2Sora.BossTarget(t, kh) or t
		end
	end
	memo[ply] = l
	return l
end

local function fly(b, memo)
	local p = b.ply
	if not IsValid(p) or not p:Alive() or not KH2Sora.IsSora(p) or not p.GetKS_form or p:GetKS_form() ~= b.form then return finish(b, "gone") end
	if b.tgt and (not IsValid(b.tgt) or KH2Sora.IsDead(b.tgt)) then b.tgt = nil end
	local alive = Shots.step(b, b.tgt and kh(Actor.point_drawn(b.tgt)) or nil)
	local stop = wall(b.prev, b.pos, p)
	if stop then b.pos = stop end
	if Shots.hits(b, bodies(p, memo)) then return finish(b, "hit") end
	if stop then return finish(b, "wall") end
	if not alive then finish(b, "life") end
end

hook.Add("Think", "kh2sora_shots", function()
	local now = UnPredictedCurTime()
	if not on() then
		for _, b in ipairs(live) do finish(b, "gone") end
		if #live > 0 or next(per) then live, per = {}, setmetatable({}, { __mode = "k" }) end
		last = nil
		return
	end
	local dt = math.max(0, now - (last or now))
	last = now
	if #live > 0 then -- the ones of this frame start after it: drawn once at the tip
		acc = acc + math.min(MAXGAP, dt * GFR_S)
		local n = math.floor(acc + 1e-6)
		acc = math.max(0, acc - n)
		local memo, left = {}, 0
		for i = 1, #live do
			local b = live[i]
			for _ = 1, n do
				if b.why then break end
				fly(b, memo)
			end
			live[i] = nil
			if not b.why then
				left = left + 1
				live[left] = b
			end
		end
	else
		acc = 0
	end
	for _, ply in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(ply) and ply.GetKS_form then watch(ply, now) end
	end
	for _, b in ipairs(Shots.budget(live, Params.shotMaxLive.value)) do finish(b, "gone") end
end)

hook.Add("PostDrawTranslucentRenderables", "kh2sora_shots", function(depth, sky, sky3d)
	if KH2Sora.TownOrder then KH2Sora.TownOrder.first(depth, sky, sky3d) end -- what Twilight Town still owes (cl_townorder.lua)
	if KH2Sora.ArenaDraw then KH2Sora.ArenaDraw(depth, sky, sky3d) end -- then the glass platform, over all of the map (cl_arena.lua)
	if #live == 0 or depth or sky then return end
	for _, b in ipairs(live) do
		if not b.fx and not (KH2Sora.BossAlone and KH2Sora.BossAlone(b.ply)) then
			mat = mat or Material("sprites/light_glow02_add") -- GMod's own
			render.SetMaterial(mat)
			local a = Shots.alpha(b)
			render.DrawSprite(drawn(b), GLOW * a, GLOW * a, GLOW_COL)
		end
	end
end)

function KH2Sora.ShotsDrawn() return live end -- tests
