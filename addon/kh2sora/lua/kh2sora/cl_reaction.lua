-- Reaction slot (duel plan task 4, spec 6.2 / 6.3 / 6.7). Client. Not in KH2 as a duel (our notes); the
-- slot itself stands in for KH2's reaction command (Triangle). A PLACEHOLDER drawing: the KH2 HUD comes in phase 4.
--
-- API (one slot; the highest priority entry wins; later reaction commands and the phase 4 HUD reuse it):
--   KH2Sora.ReactionSlot.set(id, { text =, sub =, until_t =, glyph =, action =, ent =, keys = { use =, reload = } })
--   KH2Sora.ReactionSlot.clear(id)
--   KH2Sora.ReactionSlot.top() -> entry | nil      (entry.id = its id; an entry past until_t (CurTime) is dropped)
--   KH2Sora.ReactionSlot.drawn(id)   cl_cmenu.lua: KH2's slot art drew this entry in this frame
--   ids by priority: "boss_rc" (cl_bosshud.lua, plan 3 Task 5: a boss's reaction command; action "boss", .cmd / .slot) > "limit_react" (cl_limit.lua: a Limit's follow-up; the button is its own then) > "duel_invite" > "duel_prompt" > "duel_wait" > "duel_msg" (unknown ids rank below them).
--   action = "req" | "accept" (what the reaction key does, cl_input.lua); keys = which GMod keys the entry consumes
--   (use = E / IN_USE, reload = R / IN_RELOAD). Triangle / D-pad Down are not GMod keys and are never masked.
--
-- Duel entries (Think, from the NW2 values sv_duel.lua writes):
--   duel_invite  someone invited me (kh2sora_duel_inv valid, kh2sora_duel_inv_t > CurTime):
--                "Accept — <name> <seconds>", sub "R / ↓ Decline"; action accept; takes E and R for its lifetime
--   duel_prompt  spec 6.2: duel feature on (KH2Sora.DuelOn); I am Sora, alive, Keyblade out, not hurt (Loco mode not
--                flinch / airflinch / blow / blowland, spec 7a), not in a duel, no outgoing invite; another player who
--                is Sora, alive, Keyblade out, not in a duel, within RANGE (horizontal) and |dy| < DY (core/duelprompt.lua
--                picks the one nearest my facing, then distance): "Duel! <name>"; action req; takes E.
--                The target's Keyblade is checked too (the server refuses no_keyblade otherwise). COOLDOWN (task 5,
--                spec 6.2): a player the server put in the pair's re-invite cooldown with me (net "kh2sora_duel_cool",
--                sv_duel.lua: Entity other, Float end CurTime) is skipped until then (DuelPrompt.pick cool_until).
--                E RULE (spec 7a, the ledger): the prompt is hidden, and E stays GMod's use, when the eye trace
--                (ply:GetEyeTrace()) hits, within USE_REACH of the eye, an entity that is "usable"
--                (DuelPrompt.usable_class, task 5): class func_* (doors, buttons, func_healthcharger, func_recharge),
--                prop_* (physics props: E picks them up; prop_door_*; prop_vehicle_*), item_* (item_healthcharger,
--                item_suitcharger), any class containing "door", "button" or "charger", any NPC (HL2 citizens'
--                follow), or a scripted entity with a Use function, own or inherited (scripted_ents.Get resolves the
--                base chain). Players, the world and anything farther are not usable.
--   duel_wait    I invited someone (kh2sora_duel_out valid): "Waiting for <name>..." (no action, takes nothing)
--   duel_msg     my duel just started (kh2sora_duel_opp became valid): "Duel!" for MSG_TIME s
--
-- Nobody in a boss fight (KH2Sora.InBossFight, D-BOSS-92) has or is offered any of the first three: the reaction button is his boss's.
--
-- The invite's chat line (net "kh2sora_duel_invchat", sv_duel.lua) is printed here: at once without KH2's command menu, not
-- at all while its slot shows the invite, and after DuelPrompt.INVITE_WAIT s when that slot is not really drawn.
-- While KH2's command menu draws (KH2Sora.CMenuActive, HUD H2) cl_cmenu.lua draws the top entry in KH2's slot art instead.
-- Drawing (HUDPaint, only for the local Sora): a dark box bottom-left above where KH2's command menu will be, a
-- triangle glyph (surface.DrawPoly) when the entry has an action, the text and the sub line. Size / place / colours GUESS.
-- Logs (kh2sora_debug_duel 1, on change): "kh2sora: duel: prompt <name>|none (<why>)" and "kh2sora: duel: slot <id>|none
-- <text>", "kh2sora: duel: invite chat shown|hidden menu=0|1 after=<s>s" (hidden = logged when the invite is over),
-- "kh2sora: duel: eye <entity> d=<u>" (the eye trace's entity, while someone is in range); always: "kh2sora: duel: cooldown with <name> +<s>s" when the server's cooldown message arrives (rare).
KH2Sora = KH2Sora or {}

local Units = include("kh2sora/core/units.lua")
assert(Units, "kh2sora: core/units.lua did not load")
local M = include("kh2sora/core/movemath.lua")
assert(M, "kh2sora: core/movemath.lua did not load")
local DuelPrompt = include("kh2sora/core/duelprompt.lua")
assert(DuelPrompt, "kh2sora: core/duelprompt.lua did not load")
local Pack = include("kh2sora/core/loco_pack.lua")
assert(Pack, "kh2sora: core/loco_pack.lua did not load")

local RANGE = 250 -- GUESS, KH cm, horizontal prompt range (spec 6.2; sv_duel.lua adds its slack)
local DY = 150 -- GUESS, KH cm, |height difference| (spec 6.2)
local MSG_TIME = 2 -- GUESS, s, the "Duel!" start message (spec 6.4)
local USE_REACH = 100 -- GUESS, GMod units from the eye: GMod's own +use reach is about 72-85 u; a little more is safe

local PRIO = { boss_rc = 6, limit_react = 5, duel_invite = 4, duel_prompt = 3, duel_wait = 2, duel_msg = 1 }
local HURT = { flinch = true, airflinch = true, blow = true, blowland = true } -- core/loco.lua HURT

local cvDebug = GetConVar("kh2sora_debug_duel")

-- ---------------------------------------------------------------- slot API
local RS = KH2Sora.ReactionSlot or {}
KH2Sora.ReactionSlot = RS
RS.entries = RS.entries or {}

function RS.set(id, e)
	e = e or {}
	e.id = id
	RS.entries[id] = e
	return e
end

function RS.clear(id)
	RS.entries[id] = nil
end

function RS.top()
	local now = CurTime()
	local best, bp = nil, -1
	for id, e in pairs(RS.entries) do
		if e.until_t and now >= e.until_t then
			RS.entries[id] = nil
		else
			local p = PRIO[id] or 0
			if p > bp then best, bp = e, p end
		end
	end
	return best
end

local inviteDrawn = nil -- RealTime when KH2's slot last drew an invite
function RS.drawn(id)
	if id == "duel_invite" then inviteDrawn = RealTime() end
end

-- ---------------------------------------------------------------- duel state -> entries
local function debugOn() return cvDebug and cvDebug:GetBool() end

local function usable(ent, eye, hit)
	if not IsValid(ent) or ent:IsPlayer() or ent:IsWorld() then return false end
	if eye:DistToSqr(hit) > USE_REACH * USE_REACH then return false end
	local c = ent:GetClass()
	local hasUse = false
	if not ent:IsNPC() then
		local t = scripted_ents.Get(c) -- the base chain merged in (GetStored is the raw table): inherited Use counts
		hasUse = istable(t) and isfunction(t.Use)
	end
	return DuelPrompt.usable_class(c, ent:IsNPC(), hasUse)
end
KH2Sora.DuelUsable = usable

-- the server's pair cooldowns with me (sv_duel.lua "kh2sora_duel_cool"): player entity -> end CurTime
local cool = {}
KH2Sora.DuelCool = cool
net.Receive("kh2sora_duel_cool", function()
	local other, t = net.ReadEntity(), net.ReadFloat()
	if not IsValid(other) then return end
	cool[other] = t
	KH2Sora.Log("duel: cooldown with %s +%.1fs", other:Nick(), t - CurTime())
end)

-- the invite's chat line, kept back while KH2's slot shows it (header)
local held = nil -- { t, text }
net.Receive("kh2sora_duel_invchat", function() held = { t = RealTime(), text = net.ReadString() } end)
local function inviteChat(ply, live)
	if not held then return end
	local menu = KH2Sora.CMenuActive ~= nil and KH2Sora.CMenuActive()
	local what = DuelPrompt.invite_chat(held, RealTime(), live, inviteDrawn, menu)
	if not what then return end
	if what == "show" then
		ply:ChatPrint(held.text)
		if KH2Sora.OwnLine then KH2Sora.OwnLine(held.text) end
	end
	if debugOn() then KH2Sora.Log("duel: invite chat %s menu=%d after=%.2fs", what == "show" and "shown" or "hidden", menu and 1 or 0, RealTime() - held.t) end
	held = nil
end

local function inBoss(p) return KH2Sora.InBossFight ~= nil and KH2Sora.InBossFight(p) end

local function fitFor(p)
	return IsValid(p) and p:Alive() and KH2Sora.IsSora(p) and KH2Sora.HasKeyblade(p) and not inBoss(p)
		and not IsValid(p:GetNW2Entity("kh2sora_duel_opp", NULL))
end

local function hurt(ply)
	if not ply.GetMode then return false end
	local n = Pack.mode_name(ply:GetMode())
	return n ~= nil and HURT[n] == true
end

local lastEye = nil -- debug: the eye trace's entity (kh2sora_debug_duel 1, on change)

-- -> target player | nil, why (debug only)
local function promptTarget(ply)
	if not KH2Sora.DuelOn() then return nil, "off" end
	if not fitFor(ply) then return nil, "me" end
	if hurt(ply) then return nil, "hurt" end
	if IsValid(ply:GetNW2Entity("kh2sora_duel_out", NULL)) then return nil, "out" end
	local pos = ply:GetPos()
	local k = M.from_gmod(pos.x, pos.y, pos.z)
	local me = { x = k.x, y = k.y, z = k.z, yaw = M.cam_yaw(ply.GetYaw and ply:GetYaw() or ply:EyeAngles().y) }
	local rows, ents = {}, {}
	for _, p in ipairs(player.GetAll()) do
		if p ~= ply and fitFor(p) then
			local q = p:GetPos()
			local r = M.from_gmod(q.x, q.y, q.z)
			r.cool_until = cool[p]
			rows[#rows + 1] = r
			ents[#ents + 1] = p
		end
	end
	local now = CurTime()
	for e, t in pairs(cool) do if not IsValid(e) or t <= now then cool[e] = nil end end
	local i = DuelPrompt.pick(me, rows, RANGE, DY, now)
	if not i then
		-- debug only: say "cooldown" when the cooldown is what hid someone in range
		if next(cool) ~= nil and DuelPrompt.pick(me, rows, RANGE, DY) then return nil, "cooldown" end
		return nil, "none"
	end
	-- weapons task 9 fix: the line the engine's +use takes (KH2Sora.UseDir), not the crosshair-steered eye trace
	local tr = util.TraceLine(util.GetPlayerTrace(ply, KH2Sora.UseDir and KH2Sora.UseDir(ply) or ply:GetAimVector()))
	if tr and debugOn() then
		local ek = tostring(tr.Entity) .. string.format(" d=%.0f", ply:EyePos():Distance(tr.HitPos))
		if IsValid(tr.Entity) and ek ~= lastEye then KH2Sora.Log("duel: eye %s", ek) end
		lastEye = ek
	end
	if tr and usable(tr.Entity, ply:EyePos(), tr.HitPos) then return nil, "use" end
	return ents[i]
end

local lastOpp = NULL
local lastPrompt, lastSlot = nil, nil

hook.Add("Think", "kh2sora_reaction", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local sora = KH2Sora.IsSora(ply)
	-- invited
	local inv = ply:GetNW2Entity("kh2sora_duel_inv", NULL)
	local invT = ply:GetNW2Float("kh2sora_duel_inv_t", 0)
	local now = CurTime()
	local calm = sora and not inBoss(ply)
	if inBoss(ply) then held = nil end -- (an invite that came with the boss: the server drops it)
	if calm and IsValid(inv) and invT > now then
		RS.set("duel_invite", { text = string.format("Accept \226\128\148 %s %d", inv:Nick(), math.ceil(invT - now)),
			sub = "R / \226\134\147 Decline", until_t = invT, glyph = true, action = "accept",
			keys = { use = true, reload = true } })
	else
		RS.clear("duel_invite")
	end
	inviteChat(ply, IsValid(inv) and invT > now)
	-- prompt
	local t, why = nil, "notsora"
	if sora then t, why = promptTarget(ply) end
	if IsValid(t) then
		RS.set("duel_prompt", { text = "Duel! " .. t:Nick(), glyph = true, action = "req", ent = t, keys = { use = true } })
	else
		RS.clear("duel_prompt")
	end
	-- waiting
	local out = ply:GetNW2Entity("kh2sora_duel_out", NULL)
	if calm and IsValid(out) then
		RS.set("duel_wait", { text = "Waiting for " .. out:Nick() .. "..." })
	else
		RS.clear("duel_wait")
	end
	-- start message
	local opp = ply:GetNW2Entity("kh2sora_duel_opp", NULL)
	if IsValid(opp) and opp ~= lastOpp then RS.set("duel_msg", { text = "Duel!", until_t = now + MSG_TIME }) end
	if not IsValid(opp) and IsValid(lastOpp) then RS.clear("duel_msg") end
	lastOpp = opp
	if debugOn() then
		local pk = IsValid(t) and t:Nick() or ("none (" .. tostring(why) .. ")")
		if pk ~= lastPrompt then
			lastPrompt = pk
			KH2Sora.Log("duel: prompt %s", pk)
		end
		local e = RS.top()
		local sk = e and (e.id .. " " .. (e.text or "")) or "none"
		if e and e.id == "duel_invite" then sk = e.id .. " " .. inv:Nick() end -- no per-second countdown spam
		if sk ~= lastSlot then
			lastSlot = sk
			KH2Sora.Log("duel: slot %s%s", e and sk or "none", e and e.sub and (" | " .. e.sub) or "")
		end
	else
		lastPrompt, lastSlot = nil, nil
	end
end)

-- ---------------------------------------------------------------- drawing (placeholder, GUESS)
local fontScale = -1
local function fonts()
	local s = math.max(0.7, ScrH() / 1080) -- small windows (test copies, 540 lines) stay readable
	if s == fontScale then return s end
	fontScale = s
	surface.CreateFont("kh2sora_reaction", { font = "Verdana", size = math.max(18, math.floor(30 * s)), weight = 800 })
	surface.CreateFont("kh2sora_reaction_sub", { font = "Verdana", size = math.max(14, math.floor(20 * s)), weight = 600 })
	return s
end

local COL_BOX = Color(10, 20, 50, 200)
local COL_EDGE = Color(140, 190, 255, 255)
local COL_TEXT = Color(255, 255, 255, 255)
local COL_SUB = Color(200, 210, 230, 255)
local COL_TRI = Color(60, 220, 160, 255) -- PlayStation Triangle green (GUESS)
local COL_TRI_IN = Color(10, 20, 50, 255)

local function triangle(cx, cy, r)
	draw.NoTexture()
	surface.SetDrawColor(COL_TRI)
	surface.DrawPoly({ { x = cx, y = cy - r }, { x = cx + r * 0.95, y = cy + r * 0.65 }, { x = cx - r * 0.95, y = cy + r * 0.65 } })
	local q = r * 0.55
	surface.SetDrawColor(COL_TRI_IN)
	surface.DrawPoly({ { x = cx, y = cy - q }, { x = cx + q * 0.95, y = cy + q * 0.65 }, { x = cx - q * 0.95, y = cy + q * 0.65 } })
end

hook.Add("HUDPaint", "kh2sora_reaction", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not KH2Sora.IsSora(ply) then return end
	if KH2Sora.CMenuActive and KH2Sora.CMenuActive() then return end -- HUD H2: KH2's own slot
	if KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then return end -- HUD H4: not under the ability screen
	local e = RS.top()
	if not e then return end
	local s = fonts()
	surface.SetFont("kh2sora_reaction")
	local tw = surface.GetTextSize(e.text or "")
	if e.sub then
		surface.SetFont("kh2sora_reaction_sub")
		tw = math.max(tw, (surface.GetTextSize(e.sub)))
	end
	local x = math.floor(ScrW() * 0.03)
	local w = math.max(math.floor(240 * s), tw + math.floor((e.glyph and 66 or 28) * s))
	local h = math.floor((e.sub and 84 or 54) * s)
	-- bottom-left, between GMod's chat (about 0.55-0.75 of the height) and the health HUD; the phase 4 command menu
	-- will take this corner and the slot moves above it then
	local y = math.floor(ScrH() * 0.765)
	surface.SetDrawColor(COL_BOX)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(COL_EDGE)
	surface.DrawOutlinedRect(x, y, w, h, math.max(1, math.floor(2 * s)))
	local tx = x + math.floor(14 * s)
	local ty = y + math.floor(27 * s)
	if e.glyph then
		triangle(tx + math.floor(14 * s), ty, math.floor(14 * s))
		tx = tx + math.floor(38 * s)
	end
	draw.SimpleText(e.text or "", "kh2sora_reaction", tx, ty, COL_TEXT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	if e.sub then
		draw.SimpleText(e.sub, "kh2sora_reaction_sub", tx, ty + math.floor(32 * s), COL_SUB, TEXT_ALIGN_LEFT,
			TEXT_ALIGN_CENTER)
	end
end)
