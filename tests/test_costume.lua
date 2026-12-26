-- core/costume.lua: Sora's world costumes: words, which files, what is shown.
local check = require("lib.check")
local C = require("kh2sora.core.costume")
local KEYS = { "nm", "xm", "tr", "wi" }
local function all() return true end
local function none() return false end

check.run("the list: Normal first, the four worlds as their files are called", function()
	local o = {}
	for i, r in ipairs(C.LIST) do o[i] = r[1] .. "=" .. r[2] end
	check.eq(table.concat(o, ";"), "none=Normal;nm=Halloween Town;xm=Christmas Town;tr=Space Paranoids;wi=Timeless River")
	check.eq(table.concat(C.BODIES, " "), "sora valor wisdom limit master final anti"); check.eq(table.concat(C.PARTS, " "), "body fingers hair coat")
	check.eq(C.KB.xm, "nm", "Christmas has Halloween's Keyblades"); for _, k in ipairs({ "nm", "tr", "wi" }) do check.eq(C.KB[k], k) end
end)

check.run("words: a key we know, else none; what the server passes on", function()
	check.eq(C.clean("NM"), "nm"); check.eq(C.clean("zz"), "none"); check.eq(C.clean(nil), "none"); check.eq(C.clean(""), "none"); check.eq(C.clean("none"), "none")
	check.eq(C.word("zz9"), "zz9", "a newer friend's: the next PC may know it"); check.eq(C.word("WI"), "wi"); check.eq(C.word(("x"):rep(8)), ("x"):rep(8))
	for _, s in ipairs({ "a b", ("x"):rep(9), "", "nm\n", "a;b", "../nm", "é", "%s" }) do check.eq(C.word(s), "none", ("%q"):format(s)) end
	check.eq(C.word(nil), "none"); check.eq(C.word(5), "5")
end)

check.run("the models of one body", function()
	local m = C.models("tr", "valor", all)
	check.eq(#m, 4); check.eq(m[1][1], "body"); check.eq(m[1][2], "models/kh2sora/costume/tr/valor_body.mdl"); check.eq(m[4][2], "models/kh2sora/costume/tr/valor_coat.mdl")
	check.eq(C.models("none", "sora", all), nil); check.eq(C.models("zz", "sora", all), nil); check.eq(C.models("tr", "roxas", all), nil, "no such body"); check.eq(C.models("tr", "sora", none), nil)
end)

check.run("one of 28 files missing: not that costume, in no form; the others stay", function()
	for _, key in ipairs(KEYS) do
		local n = 0
		for _, body in ipairs(C.BODIES) do
			for _, part in ipairs(C.PARTS) do
				local gone = ("models/kh2sora/costume/%s/%s_%s.mdl"):format(key, body, part)
				local function has(p) return p ~= gone end
				n = n + 1
				local function built(k) return C.has(k, has) end
				local vvd = gone:gsub("%.mdl$", ".vvd"); check.eq(C.has(key, function(p) return p ~= vvd end), false, "a model without its corners: " .. vvd)
				check.eq(C.has(key, has), false, gone); check.eq(C.shown(key, "sora", built), "none", gone)
				for _, other in ipairs(KEYS) do if other ~= key then check.eq(C.shown(other, "sora", built), other) end end
			end
		end
		check.eq(n, 28); check.eq(C.has(key, all), true); check.eq(C.shown(key, "sora", all), key)
	end
	check.eq(C.has("none", all), false); check.eq(C.has("zz", all), false)
end)

check.run("Roxas wears none", function()
	check.eq(C.shown("nm", "roxas", all), "none"); check.eq(C.shown("nm", "sora", all), "nm"); check.eq(C.shown("NM", "sora", all), "nm"); check.eq(C.shown("zz9", "sora", all), "none")
end)

-- a Drive Form's clothes in the normal state (decided, 2026-12-26)
local SIX = { "valor", "wisdom", "limit", "master", "final", "anti" }
check.run("outfits: the six, named as clothes; never a world costume", function()
	local o = {}
	for i, r in ipairs(C.OUTFITS) do o[i] = r[1] .. "=" .. r[2] end
	check.eq(table.concat(o, ";"), "valor=Valor Form's clothes;wisdom=Wisdom Form's clothes;limit=Limit Form's clothes;master=Master Form's clothes;final=Final Form's clothes;anti=Anti Form's clothes")
	for _, k in ipairs(SIX) do
		check.eq(C.outfit(k:upper()), k); check.eq(C.word(k), k, "a server from before them passes it on"); check.eq(C.clean(k), "none"); check.eq(C.shown(k, "sora", all), "none"); check.eq(C.has(k, all), false)
	end
	for _, k in ipairs({ "none", "nm", "sora", "roxas", "zz", "" }) do check.eq(C.outfit(k), nil, k) end; check.eq(C.outfit(nil), nil)
end)
check.run("outfits: Sora's own four models in the form's pictures (KH2's forms have his very mesh), for his normal body only: in a real form he is the real form", function()
	local m = C.dress("valor", "sora", all)
	check.eq(#m, 4); check.eq(m[1][1], "body"); check.eq(m[1][2], "models/kh2sora/sora_body.mdl"); check.eq(m[4][2], "models/kh2sora/sora_coat.mdl")
	for _, b in ipairs(SIX) do check.eq(C.dress("valor", b, all), nil, b) end
	check.eq(C.dress("nm", "sora", all), nil); check.eq(C.dress("valor", "sora", none), nil)
	check.eq(C.picture("valor", "models/kh2sora/sora_t0_a"), "models/kh2sora/valor_t0_a"); check.eq(C.picture("anti", "models/kh2sora/sora_t1"), "models/kh2sora/anti_t1")
	for _, x in ipairs({ "models/kh2sora/kb_00_t0", "models/kh2sora/roxas_t0", "models/kh2sora/valor_t0", "models/kh2sora/sora_t3" }) do check.eq(C.picture("valor", x), nil, x) end
	check.eq(C.picture("nm", "models/kh2sora/sora_t0"), nil)
end)
check.run("outfits: one picture missing: not that outfit, the others stay", function()
	for _, f in ipairs({ "t0.vmt", "t0_a.vmt", "t1.vmt", "t2_a.vmt", "t0.vtf", "t1.vtf", "t2.vtf" }) do
		local gone = "materials/models/kh2sora/valor_" .. f
		check.eq(C.has_outfit("valor", function(p) return p ~= gone end), false, gone); check.eq(C.has_outfit("wisdom", function(p) return p ~= gone end), true)
	end
	check.eq(C.has_outfit("nm", all), false)
end)
