-- Saix, his server half: only what no other boss has (four members plan). The hooks, their arguments and callers: head of sv_boss.lua
-- Whoever carries a claymore walks by his own stick (his script, DATA B_EX220_LV99.bdx L441: the wish of the player's object, 30 cm a GFR). The stick is in his commands (cl_input.lua, as
-- sh_move.lua reads it); held, no step of his runs, so it is kept from there. Lines: "kh2sora: BOSS saix claymore <id> taken | gone" (kh2sora_debug_boss 1)
return function(M, D)
	local MoveMath, Stick = include("kh2sora/core/movemath.lua"), include("kh2sora/core/stick.lua")
	local HOOK = "kh2sora_saix_stick"
	local wish = setmetatable({}, { __mode = "k" }) -- player -> { side, ahead (-1 .. 1), GMod yaw of his view }
	local who = {} -- id -> true: carries one now (the log)
	local function forget() hook.Remove("StartCommand", HOOK); wish = setmetatable({}, { __mode = "k" }) end
	return {
		start = function(f)
			hook.Add("StartCommand", HOOK, function(p, cmd)
				if p:GetNW2Int("kh2sora_cap", 0) <= 0 then wish[p] = nil; return end
				local w = wish[p]
				if not w then w = {}; wish[p] = w end
				w[1], w[2] = MoveMath.decode_stick(cmd:GetForwardMove(), cmd:GetSideMove())
				w[3] = cmd:GetViewAngles().y
			end)
		end,
		stick = function(f, id)
			local p = f.ply[id]
			local w = IsValid(p) and wish[p]
			if not w then return nil end
			local s = Stick.read(w[1], w[2])
			if s.mag <= 0 then return 0, 0, 0 end
			local yaw = MoveMath.cam_yaw(w[3]) + s.dir -- (boss space has Loco's axes: x = GMod's -y, z = its x)
			return math.sin(yaw), math.cos(yaw), s.mag
		end,
		frame = D.debug and function(f)
			if not D.debug() then return end
			local now = {}
			for _, V in ipairs(f.run.kin and f.run.kin.bodies or {}) do
				local id = M.BossRun.carried(f.run, V)
				if id then now[id] = true; if not who[id] then D.log("saix claymore %d taken", id) end end
			end
			for id in pairs(who) do if not now[id] then D.log("saix claymore %d gone", id) end end
			who = now
		end or nil,
		over = forget,
	}
end
