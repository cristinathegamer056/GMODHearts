-- TEST ONLY (Task 14): a small spot list that places the player for the camera screenshots. Server.
-- Off unless kh2sora_test_camspots is 1 (default 0). Changes no global ConVar: it only sets the first player's
-- position / eye angles and four NW2 vars the camera reads (kh2sora_camspot, _yaw, _rx, _ry).
-- Reads garrysmod/data/kh2sora/camspots.txt once at the first Think after a player is in game. One spot per line:
--   name x y z yaw secs [to=x1,y1] [rx=v] [ry=v]
--     x y z yaw  GMod units / degrees; the player is placed there facing yaw (the camera restarts behind him)
--     secs       how long the spot lasts
--     to=x1,y1   glide: moves the player in a straight line to (x1, y1) over secs (position set each tick)
--     rx= ry=    the right stick the camera sees during the spot (-1..1, raw, before KH2's dead zone)
-- Logs: "kh2sora: CAMSPOT <n> <name> start pos=... yaw=..." and "kh2sora: CAMSPOT done".
local cvSpots = CreateConVar("kh2sora_test_camspots", "0", FCVAR_NONE,
	"TEST: 1 = run garrysmod/data/kh2sora/camspots.txt (camera screenshot spots)", 0, 1)

local spots, idx, t0, ply0 = nil, 0, 0, nil

local function parse(text)
	local out = {}
	for line in string.gmatch(text, "[^\r\n]+") do
		line = string.Trim(line)
		if line ~= "" and string.sub(line, 1, 1) ~= "#" then
			local w = string.Explode("%s+", line, true)
			local s = { name = w[1], pos = Vector(tonumber(w[2]), tonumber(w[3]), tonumber(w[4])),
				yaw = tonumber(w[5]) or 0, secs = tonumber(w[6]) or 5, rx = 0, ry = 0 }
			for i = 7, #w do
				local k, v = string.match(w[i], "^(%w+)=(.+)$")
				if k == "to" then
					local a, b = string.match(v, "^([%-%d%.]+),([%-%d%.]+)$")
					s.to = Vector(tonumber(a), tonumber(b), s.pos.z)
				elseif k == "rx" then s.rx = tonumber(v) or 0
				elseif k == "ry" then s.ry = tonumber(v) or 0 end
			end
			if s.pos.x and s.pos.y and s.pos.z then out[#out + 1] = s end
		end
	end
	return out
end

local function place(ply, s)
	ply:SetPos(s.pos)
	ply:SetEyeAngles(Angle(0, s.yaw, 0))
	ply:SetVelocity(-ply:GetVelocity())
	ply:SetNW2Float("kh2sora_camspot_yaw", s.yaw)
	ply:SetNW2Float("kh2sora_camspot_rx", s.rx)
	ply:SetNW2Float("kh2sora_camspot_ry", s.ry)
	ply:SetNW2Int("kh2sora_camspot", idx)
	KH2Sora.Log("CAMSPOT %d %s start pos=%.0f,%.0f,%.0f yaw=%.0f secs=%.1f%s rx=%.2f ry=%.2f", idx, s.name, s.pos.x,
		s.pos.y, s.pos.z, s.yaw, s.secs, s.to and string.format(" to=%.0f,%.0f", s.to.x, s.to.y) or "", s.rx, s.ry)
end

hook.Add("Think", "kh2sora_camspots", function()
	if not cvSpots:GetBool() then return end
	local ply = player.GetAll()[1]
	if not IsValid(ply) or not ply:Alive() then return end
	if not spots then
		local text = file.Read("kh2sora/camspots.txt", "DATA")
		spots = text and parse(text) or {}
		KH2Sora.Log("CAMSPOT %d spot(s) read", #spots)
		idx, t0, ply0 = 0, CurTime() + 3, ply -- 3 s for the client to settle first
		return
	end
	if ply ~= ply0 or idx > #spots then return end
	local now = CurTime()
	if now < t0 then
		local s = spots[idx]
		if s and s.to then -- glide
			local a = 1 - (t0 - now) / s.secs
			ply:SetPos(LerpVector(math.Clamp(a, 0, 1), s.pos, s.to))
			ply:SetVelocity(-ply:GetVelocity())
		end
		return
	end
	idx = idx + 1
	local s = spots[idx]
	if not s then
		ply:SetNW2Float("kh2sora_camspot_rx", 0)
		ply:SetNW2Float("kh2sora_camspot_ry", 0)
		KH2Sora.Log("CAMSPOT done")
		return
	end
	place(ply, s)
	t0 = now + s.secs
end)
