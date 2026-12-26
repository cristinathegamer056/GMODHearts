-- sh_crown.lua on the client: off, on again (decided s9: it did not come back), leaving Sora. GMod's client never tells a sub material
-- that was set there: GetSubMaterial answers "" (live g5)
local check = require("lib.check")
local hooks, players = {}, {}
_G.SERVER, _G.CLIENT = false, true
local default
_G.CreateClientConVar, _G.CreateMaterial = function(_, d) default = d end, function() end
_G.hook = { Add = function(ev, _, fn) hooks[ev] = fn end }
_G.player = { GetAll = function() return players end }
_G.IsValid = function(e) return e ~= nil and not e.gone end
local function ent(mdl)
	local e = { mdl = mdl, subs = {}, calls = 0 }
	function e:GetModel() return self.mdl end
	function e:GetMaterials() return self.mdl == "gman" and { "a", "b", "c" } or { "models/kh2sora/sora_t0", "models/kh2sora/sora_t2_a" } end
	function e:GetSubMaterial() return "" end
	function e:SetSubMaterial(i, m) self.subs[i] = m; self.calls = self.calls + 1 end
	return e
end
local body
_G.KH2Sora = { IsSora = function(p) return p.sora end, PartEnt = function() return body end }
dofile("addon/kh2sora/lua/kh2sora/sh_crown.lua")
local think = hooks.Think

check.run("a_new_player_starts_without_it", function() check.eq(default, "0", "as KH2 (user 2026-12-16)") end)

check.run("crown_off_and_on_again", function()
	local p = ent("sora"); p.sora = true; body = ent("valor"); players = { p }
	function p:GetNW2Bool() return self.off end
	function p:Alive() return true end
	think(); check.eq(p.calls, 0, "never touched")
	p.off = true; think(); think(); check.eq(p.subs[1], "!kh2sora_nocrown"); check.eq(body.subs[1], "!kh2sora_nocrown")
	p.off = false; think(); check.eq(p.subs[1], nil, "back"); check.eq(body.subs[1], nil, "on a form's body too")
	local n = p.calls; think(); check.eq(p.calls, n, "once")
	p.off = true; think(); p.sora, p.mdl, body = false, "gman", nil; think(); check.eq(p.subs[1], nil, "no hole in the next model")
end)

check.run("dead and floating (D-BOSS-89): off on that body too", function()
	local p, fl = ent("sora"), ent("sora")
	p.sora, p.off, body, players = true, true, nil, { p }
	function p:GetNW2Bool() return self.off end
	function p:Alive() return false end
	function p:GetRagdollEntity() return nil end
	KH2Sora.FloatOf = function(q) return q == p and { body = fl } or nil end
	think(); check.eq(fl.subs[1], "!kh2sora_nocrown")
	p.off = false; think(); check.eq(fl.subs[1], nil)
	KH2Sora.FloatOf = nil
end)
check.run("a Drive Form's clothes on normal Sora: the crown as he chose, alive, on his ragdoll and floating", function()
	local p, worn, rag, fl = ent("sora"), ent("outfit"), ent("outfit"), ent("outfit")
	local part = KH2Sora.PartEnt
	KH2Sora.PartEnt = function(_, n) return n == "skin" and worn or nil end
	p.sora, p.off, p.alive, players = true, true, true, { p }
	function p:GetNW2Bool() return self.off end
	function p:Alive() return self.alive end
	function p:GetRagdollEntity() return nil end
	think(); check.eq(worn.subs[1], "!kh2sora_nocrown"); p.off = false; think(); check.eq(worn.subs[1], nil)
	KH2Sora.PlainMaterial = function(e, i) return e == worn and i == 1 and "models/kh2sora/valor_t2_a" or nil end
	p.off = true; think(); p.off = false; think(); check.eq(worn.subs[1], "models/kh2sora/valor_t2_a", "on again: the form's own"); KH2Sora.PlainMaterial = nil
	p.alive, p.off, worn = false, true, nil
	KH2Sora.RagSkin = function(q) return q == p and rag or nil end
	think(); check.eq(rag.subs[1], "!kh2sora_nocrown")
	KH2Sora.RagSkin, KH2Sora.FloatOf = nil, function() return { body = ent("sora"), skin = fl } end
	think(); check.eq(fl.subs[1], "!kh2sora_nocrown")
	KH2Sora.FloatOf, KH2Sora.PartEnt = nil, part
end)
check.run("a costume's pictures are nobody's crown (builder/gmod/costumes.py names them)", function()
	local p, was = ent("sora2"), body
	body = ent("costume"); body.GetMaterials = function() return { "models/kh2sora/cos_wi_t0", "models/kh2sora/cos_wi_t1", "models/kh2sora/cos_wi_t2_a" } end
	p.sora, p.off, players = true, true, { p }
	function p:EntIndex() return 1 end
	function p:GetNW2Bool() return self.off end
	function p:Alive() return true end
	think(); check.eq(p.subs[1], "!kh2sora_nocrown", "his own, hidden body"); check.eq(next(body.subs), nil)
	p.off = false; think(); check.eq(next(body.subs), nil)
	body, players = was, {}
end)
