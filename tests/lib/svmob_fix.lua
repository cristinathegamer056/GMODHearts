-- tests/test_sv_mobview.lua's ground: sv_mob.lua on the stubs of lib/svboss_stub.lua with the hand-made enemy, as tests/test_sv_mob.lua has it. One table, the
-- environment of the test: setfenv(1, require("lib.svmob_fix"))
local S = require("lib.svboss_stub")
setfenv(1, S)
for k, v in pairs({ kh2sora_feature_enemies = "1", kh2sora_enemy_level = "1", kh2sora_enemy_limit = "9999", kh2sora_enemy_admins = "-1", kh2sora_enemy_difficulty = "1", kh2sora_debug_boss = "0" }) do cv[k] = v end
_G.FL_NOTARGET, _G.OBS_MODE_NONE = 65536, 0
_G.hook.Run = function(ev) if ev == "PlayerShouldTakeDamage" then return true end end
_G.bit = require("bit")
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.game.IsDedicated = function() return false end
function human(p)
	p.IsFlagSet = function(s) return s.hidden == true end
	p.GetObserverMode = function(s) return s.watches and 5 or 0 end
	p.InVehicle = function() return false end
	return p
end
human(p1); human(p2)
local create = _G.ents.Create
_G.ents.Create = function(c)
	local e = create(c)
	e.SetHealth = function(s, v) s.health = v end; e.SetMaxHealth = function(s, v) s.maxhealth = v end
	e.SetNoDraw = function(s, b) s.nodraw = b end
	return e
end
-- the base gamemode's name for who killed somebody
gm = { GetDeathNoticeEntityName = function(_, e) if type(e) == "string" then return e end return "#" .. (e.class or "player") end }
_G.gmod = { GetGamemode = function() return gm end }
include("kh2sora/sv_ring.lua")
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mob.lua"))()
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mobhit.lua"))()
KH2Sora.MobRegister("test", require("kh2sora.core.bosstest").mob())
function tick(n) for _ = 1, n or 1 do now = now + 1 / 60; hooks["Think/kh2sora_mob"]() end end
function put(x, y, kind) return assert(KH2Sora.MobSpawn(kind or "test", Vector(x, y or 0, 0), 0, p1)) end
function clear() for e in pairs(KH2Sora.Mobs()) do KH2Sora.MobRemove(e, "now") end; logs, sent = {}, {} end
function only(k) while players[k + 1] do table.remove(players) end end -- the first k players
return S
