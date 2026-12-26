-- Whom he plays as, what he wears, the crown: the server says it once to everybody, the plain value too. The engine gives a newcomer whatever the first
-- player had at joining for a value the server never set (seen in the game: every newcomer drawn as Roxas), so "not said" must not mean "plain"
local check = require("lib.check")
local FILE = "addon/kh2sora/lua/kh2sora/"
local timers, players, logs, on, now = {}, {}, {}, true, 100
_G.CurTime = function() return now end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.timer = { Create = function(n, _, _, f) timers[#timers + 1] = f end }
_G.player = { GetAll = function() return players end }
_G.GetConVar = function() return { GetBool = function() return on end } end
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
_G.SERVER, _G.CLIENT = true, false
for _, f in ipairs({ "sh_character", "sh_costume", "sh_crown", "sh_formclothes" }) do dofile(FILE .. f .. ".lua") end
local function join(info)
	local p = { info = info or {}, nw = {}, sets = 0 }
	function p:GetInfo(k) return self.info[k] or "" end
	function p:GetNW2Var(k) return self.nw[k] end
	local function set(self, k, v) self.nw[k], self.sets = v, self.sets + 1 end
	p.SetNW2String, p.SetNW2Bool = set, set
	local id = #players + 1
	function p:EntIndex() return id end
	players[#players + 1] = p
	return p
end
local function tick() now = now + 0.5 for _, f in ipairs(timers) do f() end end
local function is(p, who, wears, nocrown) check.eq(p.nw.kh2sora_character, who) check.eq(p.nw.kh2sora_costume, wears) check.eq(p.nw.kh2sora_nocrown, nocrown) check.eq(p.nw.kh2sora_plainforms, false) end

check.run("everybody's word is said a second after he came, once, also when it is plain", function()
	local roxas = join({ kh2sora_character = "roxas", kh2sora_crown = "0" })
	local plain, dressed, bot = join({ kh2sora_character = "sora", kh2sora_costume = "none", kh2sora_crown = "1" }), join({ kh2sora_costume = "nm" }), join()
	tick() tick() for i, p in ipairs(players) do check.eq(p.sets, 0, "not while he is joining, player " .. i) end
	tick()
	is(roxas, "roxas", "none", true) is(plain, "sora", "none", false) is(dressed, "sora", "nm", true) is(bot, "sora", "none", true)
	for _ = 1, 5 do tick() end
	for i, p in ipairs(players) do check.eq(p.sets, 4, "once each, player " .. i) end
	check.eq(table.concat(logs, ";"), "CHARACTER ply=1 is=roxas;COSTUME ply=3 is=nm;CROWN ply=1 on=0;CROWN ply=3 on=0;CROWN ply=4 on=0", "no line for what is plain")
	logs = {}
	roxas.info.kh2sora_character, plain.info.kh2sora_crown = "sora", "0" tick()
	is(roxas, "sora", "none", true) is(plain, "sora", "none", true) check.eq(#logs, 2) check.eq(roxas.sets, 5)
end)
check.run("costumes off as he joins: said once they are on", function()
	on = false local p = join({ kh2sora_costume = "none" }) for _ = 1, 4 do tick() end check.eq(p.nw.kh2sora_costume, nil)
	on = true tick() check.eq(p.nw.kh2sora_costume, "none")
end)
