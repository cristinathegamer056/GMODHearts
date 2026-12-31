-- Stand-in model, client (release plan Task 2): with kh2sora_feature_standin 1, every Sora player whose model this PC
-- does not have (no GMODHearts build here) is drawn as a stock model (core/standin.lua) instead of ERROR models.
--   PrePlayerDraw returns true for such a player (his own body is not drawn) and draws a ClientsideModel of
--   StandIn.pick(kh2sora_standin_model) at his position / yaw, playing StandIn.seq from his Loco mode and speed.
--   cl_parts / cl_fx / cl_sound skip him (KH2Sora.StandIn(ply)). His death ragdoll (GMod's, the Sora model: ERROR
--   here) is hidden. Log once per session: "kh2sora: no local build: stand-in model for Sora players (<model>)";
--   a sequence name missing on the model: one "kh2sora: STANDIN no sequence <name> on <model>: idle" line.
--   Model validity = file on this PC's GAME path (client util.IsValidModel is false before a model is precached).
local StandIn = include("kh2sora/core/standin.lua")
local Magic = include("kh2sora/core/magic.lua") -- is_air only: no data needed

local cvOn = GetConVar("kh2sora_feature_standin")
local cvModel = GetConVar("kh2sora_standin_model")

local haveCache = {}
local function have(m)
	local v = haveCache[m]
	if v == nil then
		v = type(m) == "string" and m ~= "" and file.Exists(m, "GAME") or false
		haveCache[m] = v
	end
	return v
end

local function on() return cvOn ~= nil and cvOn:GetBool() end

-- true = this Sora player is drawn as the stand-in on this PC
function KH2Sora.StandIn(ply)
	if not on() or not IsValid(ply) or not KH2Sora.IsSora(ply) then return false end
	return StandIn.need(true, have(ply:GetModel()))
end

local ents_ = {} -- player -> { ent = ClientsideModel, model, seq }
local logged, seqMiss = false, {}

local function drop(ply)
	local e = ents_[ply]
	if e and IsValid(e.ent) then e.ent:Remove() end
	if e and IsValid(ply) then ply:DrawShadow(true) end
	ents_[ply] = nil
end

local function entFor(ply)
	local model = StandIn.pick(cvModel and cvModel:GetString() or "", have)
	local e = ents_[ply]
	if e and IsValid(e.ent) and e.model == model then return e end
	drop(ply)
	local c = ClientsideModel(model, RENDERGROUP_OPAQUE)
	if not IsValid(c) then return nil end
	c:SetNoDraw(true) -- drawn from PrePlayerDraw only
	e = { ent = c, model = model }
	ents_[ply] = e
	if not logged then
		logged = true
		KH2Sora.Log("no local build: stand-in model for Sora players (%s)", model)
	end
	return e
end

local function seqId(e, name)
	local id = e.ent:LookupSequence(name)
	if id == nil or id < 0 then
		local k = e.model .. "|" .. name
		if not seqMiss[k] then
			seqMiss[k] = true
			KH2Sora.Log("STANDIN no sequence %s on %s: idle", name, e.model)
		end
		id = e.ent:LookupSequence(StandIn.IDLE)
	end
	return id or 0
end

-- an air cast (magic review M7): the motion says so, not IsOnGround
local function airCast(ply)
	if not (ply.GetMode and ply.GetKS_atk and KH2Sora.AnimPick) or KH2Sora.AnimPick.mode_name(ply:GetMode()) ~= "cast" then return false end
	return Magic.is_air(string.format("m%03d", ply:GetKS_atk()))
end

hook.Add("PrePlayerDraw", "kh2sora_standin", function(ply)
	if KH2Sora.PartsOf == ply then return end -- (cl_parts.lua: the engine asks again for each part that hangs on him)
	if not KH2Sora.StandIn(ply) then return end
	if KH2Sora.BossAlone and KH2Sora.BossAlone(ply) then return true end -- (cl_boss.lua: a scene that shows one Sora)
	if KH2Sora.ArenaSkip and KH2Sora.ArenaSkip(ply, ply.DrawModel, ply) then return true end
	local name, rate = StandIn.seq({
		mode = ply.GetMode and KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(ply:GetMode()) or nil,
		speed_u = ply:GetVelocity():Length2D(),
		on_ground = ply:IsOnGround(),
		air_cast = airCast(ply),
		dead = not ply:Alive(),
	})
	if KH2Sora.TownUnlight then KH2Sora.TownUnlight() end -- (cl_townsky.lua's hook may have come first, and nothing of his may be drawn below)
	if not name then return true end -- dead: nothing (his ragdoll is hidden below)
	local e = entFor(ply)
	if not e then return true end
	ply:DrawShadow(false) -- his engine shadow is the ERROR model's; each frame: GMod turns it on again at a respawn (seen)
	local c = e.ent
	if e.seq ~= name then
		e.seq, e.id, e.t0 = name, seqId(e, name), CurTime()
		c:ResetSequence(e.id)
	end
	local dur = c:SequenceDuration(e.id)
	if dur and dur > 0 then c:SetCycle(((CurTime() - e.t0) * rate / dur) % 1) end
	local yaw = ply.GetYaw and ply:GetYaw() or ply:EyeAngles().y
	if KH2Sora.ApplyDrawOrigin then KH2Sora.ApplyDrawOrigin(ply) end
	c:SetPos(ply:GetPos())
	c:SetAngles(Angle(0, yaw, 0))
	c:SetupBones()
	if KH2Sora.TownLight then KH2Sora.TownLight(ply) end -- Twilight Town: his ground's colour (cl_townsky.lua)
	c:DrawModel()
	if KH2Sora.TownUnlight then KH2Sora.TownUnlight() end
	return true
end)

hook.Add("Think", "kh2sora_standin", function()
	for ply in pairs(ents_) do
		if not IsValid(ply) or not KH2Sora.StandIn(ply) then drop(ply) end
	end
	if not on() then return end
	for _, ply in ipairs(player.GetAll()) do
		if not ply:Alive() and KH2Sora.StandIn(ply) then
			local rag = ply:GetRagdollEntity()
			if IsValid(rag) and not rag:GetNoDraw() then rag:SetNoDraw(true) end
		end
	end
end)

hook.Add("EntityRemoved", "kh2sora_standin", function(ent)
	if ents_[ent] then drop(ent) end
end)
