-- Beaten by one of the four newest bosses while friends still fight him: his own view follows a friend, and a quiet line says how to go back (decided, 2026-12-31; D-BOSS-689; core/follow.lua).
-- Only his picture and that line: no command, no key and no time of his is touched here. What brings him back is as it was (GMod's own respawn; a pad: cl_comfort.lua), and with his first
-- moment alive there is nothing of this any more. cl_float.lua asks, behind the gamemode's CalcView.
--   KH2Sora.FollowView(me, ent, base) -> pos, pitch, yaw | nil       ent = his floating body | nil (a ragdoll); base = { pos, pitch, yaw } the picture he would have. nil: that one
--   KH2Sora.FollowEye(me, look, eye) -> eye      his own picture while his body comes down: not through the wall of the room
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Follow = include("kh2sora/core/follow.lua")
local Glyph = include("kh2sora/core/glyph.lua")
assert(Follow and Glyph, "kh2sora: core/follow.lua or core/glyph.lua did not load")

local st -- { ent = his body, view = Follow.new(), since, last (RealTime), frame, on = a friend is followed, line = since when it is there } | nil

local function fallen(me) return KH2Sora.BossFallen and KH2Sora.BossFallen(me) or nil end
local function up(p) return p:Alive() and not (KH2Sora.DownT0 and KH2Sora.DownT0(p) > 0) end
local function scene(p) return KH2Sora.BossScene ~= nil and KH2Sora.BossScene(p) ~= nil end
-- the friends who live and fight that boss (or stand in the end scene of his that they have won)
local function friends(me, boss)
	local out = {}
	for _, p in ipairs(player.GetAll()) do
		if p ~= me and IsValid(p) and up(p) and not p:IsDormant() and (KH2Sora.BossBody(p, boss) or scene(p)) then
			local at = p:GetPos()
			out[#out + 1] = { id = p, x = at.x, y = at.y, z = at.z }
		end
	end
	return out
end

function KH2Sora.FollowEye(me, look, eye)
	local boss = fallen(me)
	if not boss or not KH2Sora.BossRoomEye then return eye end
	return KH2Sora.BossRoomEye(boss, look, eye)
end

function KH2Sora.FollowView(me, ent, base)
	local boss = fallen(me)
	if not boss or me:Alive() then st = nil; return nil end
	local now, frame = RealTime(), FrameNumber()
	if st and (st.ent ~= ent or frame - st.frame > 2) then st = nil end -- (another death; or he had another view meanwhile)
	if not st then st = { ent = ent, since = CurTime(), last = now, view = Follow.new() } end
	if st.frame == frame then -- (asked again in the same picture)
		local v = st.view
		if v.pos then return v.pos, v.pitch, v.yaw end
		return nil
	end
	local dt = math.min(now - st.last, 0.1)
	st.last, st.frame = now, frame
	if IsValid(ent) then
		if CurTime() < ent:GetT0() + Follow.start(ent.GetFall and ent:GetFall()) then return nil end
	elseif CurTime() < st.since + Follow.start(0) then return nil end
	local list = friends(me, boss)
	local at = IsValid(ent) and ent:GetPos() or me:GetPos()
	local id = Follow.pick(st.view, list, at)
	local friend
	for _, f in ipairs(list) do if f.id == id then friend = f end end
	st.on = id
	local b = KH2Sora.BossPlace and KH2Sora.BossPlace(boss) or boss:GetPos()
	return Follow.view(st.view, { dt = dt, id = id, friend = friend, boss = b, from = base, wall = function(look, eye)
		return KH2Sora.FollowEye(me, Vector(look.x, look.y, look.z), Vector(eye.x, eye.y, eye.z))
	end })
end

-- the line, as our own messages look (cl_ownlines.lua), smaller and at the lower edge. Not one of them: those go into the chat of somebody without a command menu, and stay for their time
local FONT, SIZE, PAD, LOW, FADE = "kh2sora_followline", 17, 7, 56, 0.4 -- px at 1080 lines; s
local fontPx
local function wanted(me)
	if not st or not st.on or not IsValid(me) or me:Alive() or not fallen(me) or FrameNumber() - (st.frame or 0) > 2 then return false end
	local gm = gmod.GetGamemode()
	if not (gm and gm.IsSandboxDerived) then return false end -- (a gamemode with rounds lets nobody back when he likes)
	if not IsValid(st.on) or not up(st.on) then return false end -- (he may have left since the last view)
	if scene(st.on) or KH2Sora.BossStage and KH2Sora.BossStage() or KH2Sora.BossIntroHides and KH2Sora.BossIntroHides() then return false end
	return not (KH2Sora.OwnCovered and KH2Sora.OwnCovered())
end
hook.Add("HUDPaint", "kh2sora_follow", function()
	if not st then return end
	if not wanted(LocalPlayer()) then st.line = nil; return end
	st.line = st.line or RealTime()
	local a = math.min(1, (RealTime() - st.line) / FADE)
	local k = ScrH() / 1080
	local px = math.max(12, math.floor(SIZE * k + 0.5))
	if fontPx ~= px then
		fontPx = px
		surface.CreateFont(FONT, { font = "Verdana", size = px, weight = 600, extended = true })
	end
	local text = Follow.hint(Glyph.device(KH2Sora.InputDevice, KH2Sora.PadName and KH2Sora.PadName()), input.LookupBinding("+jump"))
	surface.SetFont(FONT)
	local w, h = surface.GetTextSize(text)
	local pad = math.floor(PAD * k)
	local x, y = math.floor((ScrW() - w) / 2) - pad, math.floor(ScrH() - LOW * k - h)
	surface.SetDrawColor(8, 16, 48, 130 * a)
	surface.DrawRect(x, y - math.floor(pad / 2), w + 2 * pad, h + pad)
	surface.SetDrawColor(120, 170, 255, 150 * a)
	surface.DrawRect(x, y - math.floor(pad / 2), math.max(2, math.floor(2 * k)), h + pad)
	surface.SetTextColor(255, 255, 255, 205 * a)
	surface.SetTextPos(x + pad, y)
	surface.DrawText(text)
end)
