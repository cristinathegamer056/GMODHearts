-- Name tags over other players, multiplayer only: rules in core/nametag.lua, the four looks in cl_nametaglooks.lua. In a boss fight only the others in it
-- have one, small. In front of the world, behind every HUD (HUDPaintBackground, by cl_ownlines.lua: our message box lies over them); Garry's Mod's own name under the crosshair is off meanwhile.
-- Host: kh2sora_feature_nametags (0 = nobody has any, for example for hide and seek). Each player's own: kh2sora_nametags 0|1, kh2sora_nametag_look.
--   KH2Sora.NameTagPreview(w, h, x0, y0) -> drawn      the settings screen's picture of the chosen look: one from close by, one from afar. Alone too
--   KH2Sora.NameTagsOn() -> bool                       ours are on here now: another addon's names step back (Spike for GMod, NAMETAGS_ASK below)
--   KH2Sora.NameTagsSpike() -> bool                    a Spike for GMod that does not ask yet shows everybody's name (its spike_nametags 1): ours stay off (the settings screen)
--   KH2Sora.TagsShown() -> n                           in the last picture (tests)
-- What costs most (is there a wall, how his name is written, who he is) is asked five times a second a player: for all who come at once in the first picture, then spread.
local NameTag = include("kh2sora/core/nametag.lua")
local Forms, Actor = include("kh2sora/core/forms.lua"), include("kh2sora/core/actor.lua")
assert(NameTag and Forms and Actor and KH2Sora.TagLooks, "kh2sora: a file of cl_nametag.lua did not load")
local cvOn = CreateClientConVar("kh2sora_nametags", "1", true, false, "1 = the names of other players over their heads", 0, 1)
local cvLook = CreateClientConVar("kh2sora_nametag_look", NameTag.DEFAULT, true, false, "how they look: letters, plate, ring, glass")
local cvHost = GetConVar("kh2sora_feature_nametags")
local M, LIFT, EVERY = 0.0254, 7, 0.2 -- metres a unit (core/units.lua); units over his head, seconds between two looks for a wall (GUESS, ours)

-- Agreement: a Spike for GMod with SpikeGmod.NAMETAGS_ASK = true draws no names (and leaves GMod's own alone) while KH2Sora.NameTagsOn() is true
local spikeTags
function KH2Sora.NameTagsSpike()
	local S = _G.SpikeGmod
	if S == nil or S.NAMETAGS_ASK == true then return false end
	spikeTags = spikeTags or GetConVar("spike_nametags")
	return spikeTags ~= nil and spikeTags:GetBool()
end
-- Only in Sandbox and in modes made from it. Any other mode has rules about who may know whom (Trouble in Terrorist Town: a disguised traitor) and words
-- of its own under the crosshair (HUDDrawTargetID). Asked each time: the mode is not there yet while this file loads
function KH2Sora.NameTagsMode()
	local gm = gmod.GetGamemode()
	return gm ~= nil and gm.IsSandboxDerived == true
end
local function on()
	return cvHost ~= nil and cvHost:GetBool() and cvOn:GetBool() and not game.SinglePlayer() and KH2Sora.NameTagsMode() and not KH2Sora.NameTagsSpike()
end
KH2Sora.NameTagsOn = on

local tags = setmetatable({}, { __mode = "k" }) -- player -> his tag, kept
local list, e, shown = {}, {}, 0
local HEAD = LIFT + 4 -- the wall is asked for at his head, so far under the tag's foot: the tag must not look over a wall he stands behind
local at, head, trace, hit = Vector(0, 0, 0), Vector(0, 0, 0), {}, {}
local function seeThrough(ply) -- cloaked (asked in every picture: his tag must go and come with him)
	if ply.GetColor4Part then local _, _, _, a = ply:GetColor4Part(); return a < 30 end
	return ply:GetColor().a < 30
end

-- What hides him: the map, props, doors, cars. Source leaves every model out unless the mask asks for creatures too, so it does, and the filter leaves out
-- whoever has a body, weapons, our own things, what cannot be seen, and the seats he and I sit in with what they belong to (an addon's car is the parent of
-- its seats). The map's own glass is no wall (no CONTENTS_WINDOW). A prop set to "not solid" hides nobody: no trace meets it
local seat1, seat2, car1, car2
local function seats(me, ply)
	seat1, seat2 = me.GetVehicle and me:GetVehicle() or nil, ply.GetVehicle and ply:GetVehicle() or nil
	if not IsValid(seat1) then seat1 = nil end
	if not IsValid(seat2) then seat2 = nil end
	car1, car2 = seat1 and seat1:GetParent() or nil, seat2 and seat2:GetParent() or nil
end
-- Twilight Town (sh_mapask.lua): its houses are no map to the engine. Asked are KH2's attack walls, which are nearest to what one sees: its body ground also stops
-- him where nothing is to be seen (three areas' pictures against the walls, 2026-12-25: it hides up to 30 of 100 who are in sight, these 1)
trace.output, trace.mask, trace.town = hit, bit.bor(MASK_OPAQUE, CONTENTS_MONSTER), "attack"
function trace.filter(ent)
	if ent == seat1 or ent == seat2 or ent == car1 or ent == car2 then return false end
	return not (Actor.is(ent) or ent:IsWeapon() or ent:IsRagdoll() or ent:GetClass():sub(1, 7) == "kh2sora"
		or ent:GetNoDraw() or seeThrough(ent))
end

-- KH2's Sora does not duck: his box halves when he holds crouch (GMod), he stands as high as ever
local function top(ply, t) return (t.sora and NameTag.top(t.now, t.rox) or ply:OBBMaxs().z) * t.scale end
local RISE = 120 -- u/s (GUESS, ours)
local function where(ply, t) -- the place over his head -> at
	local mode = KH2Sora.BoardMode and ply:Alive() and KH2Sora.BoardMode(ply) or nil -- a trick on the skateboard lifts his head
	if mode or t.up then t.up = math.Approach(t.up or 0, NameTag.board(mode), FrameTime() * RISE) end
	local ent = ply
	local fl = not ply:Alive() and KH2Sora.FloatOf and KH2Sora.FloatOf(ply)
	if fl and IsValid(fl.body) then ent = fl.body
	elseif not ply:Alive() then local rag = ply:GetRagdollEntity(); if IsValid(rag) then ent = rag end end
	at:Set(ent:GetPos())
	at.z = at.z + (ent == ply and top(ply, t) + (t.up or 0) * t.scale or 40) + LIFT
	head:Set(at)
	head.z = at.z - HEAD
end

local measureFont
local function measure(s) surface.SetFont(measureFont); return (surface.GetTextSize(s)) end

local function paint()
	shown = 0
	if not on() then return end
	local me = LocalPlayer()
	if not IsValid(me) then return end
	local look, s, eye, now = NameTag.look(cvLook:GetString()), ScrH() / 1080, EyePos(), RealTime()
	local fight, n = KH2Sora.InBossFight ~= nil and KH2Sora.InBossFight(me), 0
	e.scene = KH2Sora.BossScene ~= nil and KH2Sora.BossScene(me) ~= nil
	e.i_fight, e.single = fight, false
	if e.scene then return end
	for _, ply in ipairs(player.GetAll()) do
		local t = tags[ply]
		if ply ~= me and not t then t = { id = ply:EntIndex(), next = 0, vis = 0 }; tags[ply] = t end
		if ply ~= me and ply:IsDormant() then t.next, t.vis = 0, 0
		elseif ply ~= me then
			e.alive, e.down = ply:Alive(), KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(ply) > 0
			e.spectating = ply:GetObserverMode() ~= OBS_MODE_NONE
			e.unseen = ply:GetNoDraw() or seeThrough(ply) or KH2Sora.TownUnseen ~= nil and KH2Sora.TownUnseen(ply) -- (in an area of the town that is not drawn: cl_townload.lua)
			e.hidden = KH2Sora.ArenaHides ~= nil and KH2Sora.ArenaHides(ply) == true or KH2Sora.BossAlone ~= nil and KH2Sora.BossAlone(ply)
			e.together = fight and KH2Sora.BossFriends(me, ply)
			if now >= (t.who or 0) then -- what seldom changes: five times a second
				t.who = now + (t.who and EVERY or EVERY * (0.5 + t.id % 8 / 16))
				t.sora = KH2Sora.IsSora(ply)
				t.rox = t.sora and KH2Sora.CharacterOf ~= nil and KH2Sora.CharacterOf(ply) == "roxas"
				t.scale = ply:GetModelScale()
				t.duel = KH2Sora.DuelCanHit ~= nil and KH2Sora.DuelCanHit(me, ply)
			end
			e.duel = t.duel
			t.now = t.sora and Forms.name(ply.GetKS_form and ply:GetKS_form() or 0) or nil
			local kind = NameTag.kind(e)
			local size, a
			if kind then
				where(ply, t)
				size, a = NameTag.show(kind, eye:Distance(at) * M, t.size)
			end
			if size then
				if now >= t.next or t.look ~= look or t.size ~= size or t.s ~= s then
					-- the first time each at another moment, so that never all are asked in one picture
					t.next = now + (t.next == 0 and EVERY * (0.5 + t.id % 8 / 16) or EVERY)
					if KH2Sora.ArenaHides ~= nil then t.wall = false -- a boss's arena is on the screen: the map stands there unseen
					else
						seats(me, ply)
						trace.start, trace.endpos = eye, head
						KH2Sora.MapLine(trace, me) -- (me: without the town's build I see no house)
						t.wall = hit.Hit
					end
					local raw = ply:Nick()
					if t.raw ~= raw or t.look ~= look or t.size ~= size or t.s ~= s then
						local width
						measureFont, width = KH2Sora.TagFont(look, size, s, raw)
						t.raw, t.look, t.size, t.s = raw, look, size, s
						t.name = NameTag.name(raw, measure, width)
						t.w0 = nil
					end
				end
				t.vis = math.Approach(t.vis, t.wall and 0 or 1, FrameTime() * 8) -- in and out in an eighth of a second (GUESS, ours)
				local sp = t.vis > 0 and at:ToScreen()
				if sp and sp.visible then
					local form, roxas = t.now, t.rox
					local fresh = t.w0 == nil or t.form ~= form or t.roxas ~= roxas
					t.form, t.roxas = form, roxas
					local room = KH2Sora.TagRoom(t)
					if t.room ~= room then
						t.room = t.room and math.Approach(t.room, room, FrameTime() * 5) or room -- 0.2 s (GUESS, ours)
						fresh = true
					end
					if fresh then
						t.w0, t.h0 = KH2Sora.TagSize(look, t, s)
					end
					t.kind = kind
					t.text, t.field = NameTag.colour(kind)
					t.share, t.tone = NameTag.health(ply:Health(), ply:GetMaxHealth(), e.down)
					t.far, t.a = eye:Distance(at), a * t.vis
					t.w, t.h = t.w0, t.h0
					t.x, t.y = sp.x - t.w / 2, sp.y - t.h
					n = n + 1
					list[n] = t
				end
			else
				t.next, t.vis = 0, 0
			end
		end
	end
	for i = n + 1, #list do list[i] = nil end
	NameTag.apart(list, n)
	KH2Sora.TagsDraw(look, list, n, s)
	shown = n
end
hook.Add("EntityRemoved", "kh2sora_nametag", function(ent, full) if not full and tags[ent] then KH2Sora.TagDrop(tags[ent]); tags[ent] = nil end end)
KH2Sora.NameTagsPaint = paint -- (cl_ownlines.lua calls it, before our message box)
hook.Add("HUDDrawTargetID", "kh2sora_nametag", function() if on() then return true end end)
function KH2Sora.TagsShown() return shown end

local pv = { { name = "Sora", form = "final", share = 0.8, tone = "green", kind = "other", size = "full" }, { name = "Sora", share = 0.4, tone = "yellow", kind = "fight", size = "small" } }
for _, t in ipairs(pv) do t.text, t.field = NameTag.colour(t.kind) end
function KH2Sora.NameTagPreview(w, h, x0, y0)
	local look = NameTag.look(cvLook:GetString())
	local s = math.min(w / 472, h / 278) -- (the menu's picture on a 1080 screen)
	x0, y0 = x0 or 0, y0 or 0
	surface.SetDrawColor(70, 92, 74, 255)
	surface.DrawRect(x0, y0, w, h) -- as in the grass: the tags' own dark rims must show
	KH2Sora.TagLooks[look](pv[1], x0 + w / 2, y0 + 150 * s, s * 1.2, 1)
	KH2Sora.TagLooks[look](pv[2], x0 + w / 2, y0 + 245 * s, s * 1.2, 1)
	return true
end
