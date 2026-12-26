-- the Keyblades in the worlds' colours: KH2Sora.KbDress (cl_kbdress.lua): every material its copy or itself, never one that is not there
local check = require("lib.check")
local Costume = require("kh2sora.core.costume")
local gen, files, logs = nil, {}, {}
_G.include = function(p) return dofile("addon/kh2sora/lua/" .. p) end
_G.IsValid = function(e) return e ~= nil and not e.gone end
local loaded
_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end, GenLoad = { when = function(_, rel, o, f) check.eq(rel, "kh2sora/gen/costumes.lua"); check.eq(o.mine, true); loaded = f end },
	CostumeOf = function(p) return p.wears or "none" end, HasFile = function(f) return files[f] == true end }
dofile("addon/kh2sora/lua/kh2sora/cl_kbdress.lua")
local SETS = {}
for _, r in ipairs(require("kh2sora.core.forms").KEYBLADES) do SETS[#SETS + 1] = r.set or r[1] end
local function build(skip)
	gen, files = { v = 1, kb = {} }, {}
	for _, s in ipairs(SETS) do for _, a in ipairs({ "", "_a" }) do
		local r = {}
		for _, w in ipairs({ "nm", "tr", "wi" }) do
			local n = "kbw_" .. w .. "_" .. s .. "_t0" .. a
			r[w] = n
			if n ~= skip then files["materials/models/kh2sora/" .. n .. ".vmt"] = true end
		end
		gen.kb["kb_" .. s .. "_t0" .. a] = r
		if s == "00" then gen.kb["sora_t7" .. a] = r end
	end end
	loaded(gen)
end
local function blade(names) local e = { subs = {}, sets = 0 }
	function e:GetMaterials() local o = {}; for i, n in ipairs(names) do o[i] = "models/kh2sora/" .. n end return o end
	function e:SetSubMaterial(i, m) self.subs[i] = m; self.sets = self.sets + 1 end
	return e end
check.run("24 Keyblades in 4 costumes: each its own copy; Christmas Town has Halloween Town's; back to normal: cleared", function()
	check.eq(#SETS, 24); build()
	for _, s in ipairs(SETS) do for i = 2, #Costume.LIST do
		local key = Costume.LIST[i][1]
		local e = blade({ "kb_" .. s .. "_t0", "kb_" .. s .. "_t0_a" })
		KH2Sora.KbDress(e, { wears = key })
		local w = Costume.KB[key]
		check.eq(e.subs[0], "models/kh2sora/kbw_" .. w .. "_" .. s .. "_t0"); check.eq(e.subs[1], "models/kh2sora/kbw_" .. w .. "_" .. s .. "_t0_a")
		KH2Sora.KbDress(e, {}); check.eq(next(e.subs), nil)
	end end
	check.eq(Costume.KB.xm, "nm")
end)
check.run("the Kingdom Key that hangs on Sora; one thrown by two Soras in turn; nothing is set twice", function()
	build()
	local e, a, b, c = blade({ "sora_t7", "sora_t7_a" }), { wears = "wi" }, { wears = "tr" }, {}
	KH2Sora.KbDress(e, a); check.eq(e.subs[0], "models/kh2sora/kbw_wi_00_t0")
	local n = e.sets; KH2Sora.KbDress(e, a); check.eq(e.sets, n)
	KH2Sora.KbDress(e, b); check.eq(e.subs[1], "models/kh2sora/kbw_tr_00_t0_a"); KH2Sora.KbDress(e, c); check.eq(next(e.subs), nil)
end)
check.run("a build without a world's colours, without one picture, from before them: the normal ones", function()
	build("kbw_wi_00_t0_a")
	local e = blade({ "kb_00_t0", "kb_00_t0_a" }); KH2Sora.KbDress(e, { wears = "wi" }); check.eq(e.subs[0], "models/kh2sora/kbw_wi_00_t0"); check.eq(e.subs[1], nil)
	for _, r in pairs(gen.kb) do r.tr = nil end
	e = blade({ "kb_00_t0" }); KH2Sora.KbDress(e, { wears = "tr" }); check.eq(next(e.subs), nil); check.eq(e.sets, 0)
	loaded({ v = 1, wi = { tris = 5 } }); KH2Sora.KbDress(e, { wears = "wi" }); check.eq(next(e.subs), nil)
	loaded(nil); KH2Sora.KbDress(e, { wears = "wi" }); check.eq(next(e.subs), nil)
	KH2Sora.KbDress(nil, { wears = "wi" }); KH2Sora.KbDress({ gone = true }, { wears = "wi" })
end)
