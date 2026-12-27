-- Tells a player once per map, when he is Sora, that his OWN build is missing, incomplete or not the server's
-- (core/nobuild.lua NoBuild.mine): one message (cl_ownlines.lua), also logged as "kh2sora: BUILD own=missing|nomodel|half|differ". Only the tables
-- the server predicts with count, and only switches that are on; nothing when the server itself lacks them
-- (sv_nobuild.lua tells him that). Looks once a second until it has told him: a switch can be turned on later.
-- And once per map, when he fights a boss his own build lacks (cl_boss.lua draws a stand-in, no effects, no sounds): "kh2sora: BUILD own=noboss
-- boss=<name>". Any boss, by the server's list. And once per map when he sees a Heartless or a Nobody that it lacks: "kh2sora: BUILD own=nomob". A PC without any build has the line above, which says it all.
local NoBuild = include("kh2sora/core/nobuild.lua")
local Forms = include("kh2sora/core/forms.lua")

local function isOn(name)
	local cv = GetConVar(name)
	return cv ~= nil and cv:GetBool()
end

local function mineNow() return NoBuild.mine(NoBuild.needs(Forms.DEFS, isOn), KH2Sora.GenLoad:known(), file.Exists(NoBuild.MODEL, "GAME")) end
local function tell(line)
	KH2Sora.OwnLine(line)
end
local told = {}
function KH2Sora.TellOnce(key, line) -- once per map (cl_parts.lua, cl_drawhook.lua: a Drive Form that cannot be seen)
	if told[key] then return end
	told[key] = true
	tell(line)
end

-- (a boss has GetBossName a little after he is known: until then it waits. An error would stop the timer for this map)
timer.Create("kh2sora_buildtell_boss", 1, 0, function()
	local ply = LocalPlayer()
	local boss = IsValid(ply) and ply:GetNW2Entity("kh2sora_boss") or nil -- a fighter's (sv_boss.lua)
	if not IsValid(boss) or not boss.GetBossName or not KH2Sora.BossDrawn or KH2Sora.GenLoad:waiting() > 0 then return end
	local _, why = KH2Sora.BossDrawn(boss)
	if why ~= "standin" or mineNow() == "missing" then return end
	timer.Remove("kh2sora_buildtell_boss")
	local name = boss:GetBossName()
	tell(NoBuild.boss_chat(NoBuild.boss_label(GetGlobal2String("kh2sora_boss_list", ""), name)))
	KH2Sora.Log("BUILD own=noboss boss=%s", name)
end)

timer.Create("kh2sora_buildtell_mob", 1, 0, function()
	local l = KH2Sora.MobEnts
	if not l or not l[1] or not KH2Sora.BossDrawn or KH2Sora.GenLoad:waiting() > 0 then return end
	for _, e in ipairs(l) do
		if IsValid(e) and e.GetBossName and not e:IsDormant() then
			local _, why = KH2Sora.BossDrawn(e)
			if why == "standin" and mineNow() ~= "missing" then
				timer.Remove("kh2sora_buildtell_mob")
				tell(NoBuild.mob_chat())
				return KH2Sora.Log("BUILD own=nomob")
			end
		end
	end
end)

timer.Create("kh2sora_buildtell", 1, 0, function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not KH2Sora.IsSora(ply) or KH2Sora.GenLoad:waiting() > 0 then return end
	local mine = mineNow()
	if not mine then return end
	timer.Remove("kh2sora_buildtell")
	tell(NoBuild.mine_chat(mine))
	KH2Sora.Log("BUILD own=%s", mine)
end)
