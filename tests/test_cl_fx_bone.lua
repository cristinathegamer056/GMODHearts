-- cl_fx.lua: which way round an effect tied to a real bone hangs (user 2026-12-21: as KH2 has it). The file's own functions from
-- boneBasis to stand, run on made-up bones; core/fxbind.lua and core/fxplay.lua are the real ones.
local check = require("lib.check")
local B = require("kh2sora.core.fxbind")
local FX = require("kh2sora.core.fxplay")
local FxDrive = require("kh2sora.core.fxdrive")
local Units = require("kh2sora.core.units")
local Params = require("kh2sora.core.params")
local K = Units.KHCM_PER_UNIT

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
function VM:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
function VM:Normalize()
	local l = math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2)
	self.x, self.y, self.z = self.x / l, self.y / l, self.z / l
end
-- a converted bone at (x, 0, 0), not turned: its Source axes are GMod's, so KH2's own +x, +y, +z of it are GMod's y, z, x (builder/gmod/skel.py)
local function matrix(x) return { GetTranslation = function() return V(x, 0, 0) end, GetField = function(_, r, c) return r == c and 2 or 0 end } end
local models = 0
local function model(bones)
	models = models + 1
	local id = "model" .. models
	return { GetModel = function() return id end, LookupBone = function(_, n) return bones[n] and n end,
		GetBoneMatrix = function(_, n) return matrix(bones[n]) end, GetBoneParent = function() return -1 end }
end

local form -- the drawn form's body | nil
local parts = { keyblade = model({ kb02 = 500 }), keyblade_l = model({ kc02 = 600 }) }
local env = setmetatable({
	Vector = V, FxBind = B, FxDrive = FxDrive, Units = Units, Params = Params, TRAIL_BONE = "kb02", TRAIL_BONE_L = "kc02",
	IsValid = function(e) return e ~= nil end, dbg = function() end, at = function(p) return p.pos end, yawOf = function(p) return p.yaw end,
	Pub = { light = {}, tip = function() return V(550, 0, 0) end },
	KH2Sora = { BladeDrawn = function() return true end, FormDrawn = function() return form and "final" or nil end,
		PartEnt = function(_, what) if what == "body" then return form end return parts[what] end },
}, { __index = _G })
local f = assert(io.open("addon/kh2sora/lua/kh2sora/cl_fx.lua", "rb"))
local src = f:read("*a"):gsub("\r\n", "\n")
f:close()
local a = src:find("-- the drawn body: the form's while", 1, true)
local _, b = src:find("\nlocal function stand%(.-\nend\n", a)
local boneBasis, stand = setfenv(assert(loadstring(src:sub(a, b) .. " return boneBasis, stand")), env)()

local function sora(yaw)
	local p = model({ b002 = 100, b085 = 200 })
	p.pos, p.yaw = V(0, 0, 0), yaw or 0
	return p
end
-- where a point (x, y, z) K of the effect's own numbers lands: the bake writes (x, -y, -z) for a tied one (builder/gmod/fxdata.py)
local function point(p, elem, bone, x, y, z, bound)
	local inst = { elem = elem, e = { bound = bound ~= false } }
	check.eq(stand(inst, p, bone), true, elem)
	local v = bound == false and { -x * K, -y * K, z * K } or { x * K, -y * K, -z * K }
	local out = {}
	FX.build_batch(out, { verts = { v[1], v[2], v[3], 0, 0, 0, 0, 1, 1, 1, 1 } }, inst.pos, B.WORLD_YAW, V(0, 0, 0), V(0, 0, 0), true, 1, 1, inst.basis)
	return out[1], out[2], out[3]
end
local function at(want, msg, ...)
	local x, y, z = point(...)
	check.near(x, want[1], 1e-6, msg .. " x"); check.near(y, want[2], 1e-6, msg .. " y"); check.near(z, want[3], 1e-6, msg .. " z")
end

check.run("Sora: a lopsided element lies where a mesh vertex with the same bone-local numbers does (EXE)", function()
	at({ 104, 10, 3 }, "his body's bone", sora(), "sora.44", "b002", 10, 3, 4)
	at({ 104, 10, 3 }, "whatever way he faces: the bone turns it", sora(90), "sora.44", "b002", 10, 3, 4)
end)

check.run("a form: its own body, and both Keyblades' bones and tip (0x4003 to 0x4008 end in a real bone: EXE)", function()
	form = model({ b085 = 300 })
	at({ 304, 10, 3 }, "the form's bone", sora(), "final.27", "b085", 10, 3, 4)
	at({ 504, 10, 3 }, "right Keyblade", sora(), "final.42", "@right", 10, 3, 4)
	at({ 604, 10, 3 }, "left Keyblade", sora(), "final.53", "@left", 10, 3, 4)
	at({ 554, 10, 3 }, "the tip", sora(), "limit.22", "@tip", 10, 3, 4)
	form = nil
end)

check.run("an element with its place by the bone and its turn by the world: the offset is the bone's own numbers too", function()
	-- sora.54: offset (7.942, -14.424, -1.202) cm; its origin is where a vertex with these numbers would be
	at({ 100 - 1.202 / K, 7.942 / K, -14.424 / K }, "sora.54", sora(), "sora.54", "b002", 7.942 / K, -14.424 / K, -1.202 / K, false)
end)

check.run("the appearing Keyblade hangs on its own bone 2 the same way, each drawn frame, on 4 Soras", function()
	local from = src:find("local function drawPass()", 1, true)
	local _, to = src:find("\nend\n", from)
	local per, list, drawnList = {}, {}, nil
	local denv = setmetatable({ FrameNumber = function() return 1 end, UnPredictedCurTime = function() return 0 end, per = per, fxp = {},
		fxData = { elements = {} }, FX = { frames = function() return list end }, cvSmooth = { GetBool = function() return false end },
		boneBasis = boneBasis, stand = stand, Pub = { light = { show = function() end }, draw = function(l) drawnList = l end } }, { __index = env })
	local drawPass = setfenv(assert(loadstring(src:sub(from, to) .. " return drawPass")), denv)()
	for i = 1, 4 do
		local p = sora(30 * i)
		per[p] = { kbM = matrix(100 * i) }
		list[i] = { inst = { elem = "kbappear", kb = p } }
	end
	for turn = 0, 1 do
		for i = 1, 4 do per[list[i].inst.kb].kbM = matrix(100 * i + turn) end
		drawPass()
		check.eq(#drawnList, 4)
		for i, f in ipairs(drawnList) do
			local out = {}
			FX.build_batch(out, { verts = { 10 * K, -3 * K, -4 * K, 0, 0, 0, 0, 1, 1, 1, 1 } }, f.pos, 0, V(0, 0, 0), V(0, 0, 0), true, 1, 1, f.inst.basis)
			check.near(out[1], 100 * i + turn + 4, 1e-6); check.near(out[2], 10, 1e-6); check.near(out[3], 3, 1e-6)
		end
	end
end)

-- user, 2026-12: "a weird square red shape" in the last blow of a combo in Limit Form: KH2's red round the edges of the screen stood in the map
check.run("what hangs on the camera is before the eye in each drawn frame, and in no other view", function()
	local from = src:find("local function drawPass()", 1, true)
	local _, to = src:find("\nend\n", from)
	local eye, other, drawnList = V(0, 0, 0), false, nil
	local list = {}
	local denv = setmetatable({ FrameNumber = function() return 1 end, UnPredictedCurTime = function() return 0 end, per = {}, fxp = {},
		fxData = { elements = {} }, FX = { frames = function() return { list[1], list[2] } end }, cvSmooth = { GetBool = function() return true end },
		EyePos = function() return eye end, EyeAngles = function() return { Right = function() return V(0, -1, 0) end, Up = function() return V(0, 0, 1) end, Forward = function() return V(1, 0, 0) end } end,
		boneBasis = boneBasis, stand = stand, Pub = { light = { show = function() end }, draw = function(l) drawnList = l end, other_view = function() return other end, fov = function() return 90 end } }, { __index = env })
	setfenv(assert(loadstring(src:match("(function Pub.before_eye%(.-\nend\n)"))), denv)()
	local drawPass = setfenv(assert(loadstring(src:sub(from, to) .. " return drawPass")), denv)()
	list = { { inst = { elem = "limit.58", view = true, e = { bound = true } }, bound = true, pos = V(9, 9, 9) }, { inst = { elem = "limit.57", e = {} }, pos = V(5, 5, 5) } }
	for i = 1, 2 do
		eye = V(100 * i, 7, 30)
		drawPass()
		check.eq(#drawnList, 2)
		local f, out = drawnList[1], {}
		FX.build_batch(out, { verts = { 0, 0, -200 * K, 0, 0, 0, 0, 1, 1, 1, 1, 10 * K, 5 * K, -200 * K, 0, 0, 0, 0, 1, 1, 1, 1 } }, f.pos, 0, V(0, 0, 0), V(0, 0, 0), true, 1, 1, f.inst.basis)
		check.near(out[1], 100 * i + 200, 1e-6); check.near(out[2], 7, 1e-6); check.near(out[3], 30, 1e-6)
		check.near(out[11], 7 - 10, 1e-6, "to the right"); check.near(out[12], 35, 1e-6, "up")
	end
	other = true; drawPass(); check.eq(#drawnList, 1); check.eq(drawnList[1].inst.elem, "limit.57", "the rest is in the other view")
end)

-- D-BOSS-46: the server knows him in his stance only
check.run("where a boss hit him: on that ball of his body as he is drawn, at the same side of it", function()
	local Blade = require("kh2sora.core.blade")
	env.Pub.blade, env.Pub.need, env.need = Blade, nil, function() return Blade end
	setfenv(assert(loadstring("local boneAt = ... " .. src:match("(Pub.blade = need.-\nfunction Pub.struck.-\nend\n)"))), env)(function(_, n)
		if n == "b012" then return V(300, 0, 5), { x = { x = 0, y = 0, z = -1 }, y = {}, z = {} } end -- (his leg stands somewhere else, its bone down)
	end)
	local ply = { GetKS_form = function() return 0 end, yaw = 0 }
	local ball = Blade.body(0, V(0, 0, 0), 0)[2]
	local at = env.Pub.struck(ply, V(ball.x + ball.r, ball.y, ball.z))
	check.near(at.x, 300 + 18 / K, 1e-6); check.near(at.y, 0, 1e-6); check.near(at.z, 5 - 6 / K, 1e-6)
	ball = Blade.body(0, V(0, 0, 0), 0)[1]
	check.eq(env.Pub.struck(ply, V(ball.x + ball.r, ball.y, ball.z)), nil, "that bone is not drawn here")
end)

check.run("his origin (0x4000), his centre and a ribbon's own axes stay", function()
	local r = B.root(90)
	local inst = { elem = "sora.1", e = { bound = true } }
	stand(inst, sora(90), "@root")
	for _, k in ipairs({ "x", "y", "z" }) do for _, c in ipairs({ "x", "y", "z" }) do check.near(inst.basis[k][c], r[k][c], 1e-9) end end
	stand(inst, sora(90), "@centre"); check.eq(inst.basis, nil)
	local own = boneBasis(matrix(0), false)
	check.eq(own.x.y, 1); check.eq(own.y.z, 1); check.eq(own.z.x, 1)
	for _, m in ipairs({ boneBasis(matrix(0)), boneBasis(matrix(0), true) }) do check.eq(m.x.y, 1); check.eq(m.y.z, -1); check.eq(m.z.x, -1) end
end)
