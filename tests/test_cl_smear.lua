-- cl_smear.lua: when the local player's picture smears and what is drawn (GMod faked)
local check = require("lib.check")
local hooks, now, conv, blur, me, drawn, copies, logs = {}, 100, 1, {}, nil, {}, 0, {}
local gen = { el = { ["sora.110"] = { n = 3, d = { [1] = { 0, 0, 100, 10, 0, 40, 1, 0, 50, 100, 10, 0, 40, 0.5 }, [2] = { 0, 0, 100, 10, 0, 40, 1 } } }, ["sora.1"] = { n = 2, b = { [1] = { 0, 0, 100, 160, -120, 0.4 } } } } }
_G.CLIENT, _G.SERVER, _G.MATERIAL_TRIANGLES = true, false, 2
local VM = {}
VM.__index = VM
function VM:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
function VM:ToScreen() return { x = self.y, y = self.z, visible = true } end
_G.Vector = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
_G.CreateClientConVar = function() return { GetBool = function() return conv ~= 0 end } end
_G.hook = { Add = function(ev, _, f) hooks[ev] = f end }
_G.IsValid = function(e) return e ~= nil end
_G.UnPredictedCurTime = function() return now end
_G.LocalPlayer = function() return me end
_G.DrawMotionBlur = function(a, b, c) blur[#blur + 1] = { a, b, c } end
_G.ScrW, _G.ScrH = function() return 1000 end, function() return 500 end
_G.EyePos = function() return Vector(-200, 0, 0) end
_G.EyeAngles = function() return { Right = function() return Vector(0, -1, 0) end, Up = function() return Vector(0, 0, 1) end, Forward = function() return Vector(1, 0, 0) end } end
local used, kept
_G.CreateMaterial = function(n) return { name = n, SetTexture = function(s, _, t) s.tex = t end } end
_G.GetRenderTarget = function(n) return n end
local target
_G.render = { UpdateScreenEffectTexture = function() copies = copies + 1 end, SetMaterial = function(m) used = m end, CopyRenderTargetToTexture = function(t) kept[#kept + 1] = t end, GetRenderTarget = function() return target end }
_G.mesh = { Begin = function(_, n) drawn[#drawn + 1] = n end, Position = function() end, TexCoord = function(_, u, v) assert(u >= 0 and u <= 1 and v >= 0 and v <= 1) end,
	Color = function() end, AdvanceVertex = function() end, End = function() end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.math.Clamp = function(v, a, b) return v < a and a or v > b and b or v end
local GL = { read = function(self, rel) assert(self.read and rel == "kh2sora/gen/fxsmear.lua") return gen end }
_G.KH2Sora = { GenLoad = GL, IsSora = function() return true end, Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	AnimPick = { mode_name = function(m) return m end } }
dofile("addon/kh2sora/lua/kh2sora/cl_smear.lua")
local mode, gfr = "idle", 0
me = { Alive = function() return true end, GetMode = function() return mode end, GetModeGFR = function() return gfr end }
local function frame(n) for _ = 1, n do now = now + 1 / 60; if mode == "drive" then gfr = gfr + 1 end; hooks.Think() end end
local function draw() drawn, copies = {}, 0; hooks.PostDrawTranslucentRenderables(false, false, false) end
local at = function() return Vector(0, 0, 0), nil, 0 end

check.run("the Drive: dark at once, the trail from its 30th frame, both gone after it", function()
	frame(1); mode, gfr = "drive", 0
	frame(20); check.eq(KH2Sora.DriveDark.w, 1); hooks.RenderScreenspaceEffects(); check.eq(#blur, 0)
	frame(15); hooks.RenderScreenspaceEffects(); check.eq(#blur, 1); check.near(blur[1][1], 1 - 0x70 / 0x80, 1e-9); check.eq(blur[1][2], 1)
	mode = "idle"; frame(30); blur = {}; hooks.RenderScreenspaceEffects(); check.eq(#blur, 0); check.eq(KH2Sora.DriveDark.w, 0)
end)

check.run("an effect's discs: one copy of the picture and one mesh a frame, for as long as it lasts", function()
	KH2Sora.Smear("sora.999", now, at); draw(); check.eq(#drawn, 0, "no such pass")
	KH2Sora.Smear("sora.110", now, at); draw(); check.eq(copies, 1); check.eq(#drawn, 1); check.eq(drawn[1], 16)
	hooks.PostDrawTranslucentRenderables(false, true, false); check.eq(#drawn, 1, "not in the sky")
	target = {}; hooks.PostDrawTranslucentRenderables(false, false, false); target = nil; check.eq(#drawn, 1, "nor in the water's picture")
	frame(2); draw(); check.eq(drawn[1], 8); frame(2); draw(); check.eq(#drawn, 0); check.eq(copies, 0, "nothing to draw: no copy")
	KH2Sora.Smear("sora.1", now, at); draw(); check.eq(#drawn, 1); frame(10); draw(); check.eq(#drawn, 0); check.eq(#logs, 0, tostring(logs[1]))
	KH2Sora.Smear("sora.110", now, function() return nil end); draw(); check.eq(copies, 0, "its owner is gone"); frame(10)
end)

check.run("the Drive's lens shows the last KH2 step's picture, with the ball in it: one kept a step, only while it runs (D-FX-17)", function()
	gen.el["sora.1"].n = 4; for i = 2, 4 do gen.el["sora.1"].b[i] = gen.el["sora.1"].b[1] end
	kept = {}; hooks.RenderScreenspaceEffects(); check.eq(#kept, 0, "nothing runs")
	KH2Sora.Smear("sora.1", now, at)
	draw(); check.eq(used.name, "kh2sora_smear", "the first step: the picture as it is"); check.eq(copies, 1)
	hooks.RenderScreenspaceEffects(); check.eq(#kept, 1)
	now = now + 1 / 120; draw(); hooks.RenderScreenspaceEffects(); check.eq(#kept, 1, "the same step: not again, whatever the frame rate"); check.eq(used.name, "kh2sora_smear")
	frame(2); draw(); check.eq(used.name, "kh2sora_smear_last"); check.eq(used.tex, kept[1]); check.eq(copies, 0, "no other copy for it")
	hooks.RenderScreenspaceEffects(); check.eq(#kept, 2)
	now = now + 1 / 120; draw(); check.eq(used.name, "kh2sora_smear_last", "still in that step: the same picture"); check.eq(used.tex, kept[1]); check.eq(kept[1] ~= kept[2], true)
	frame(2); draw(); check.eq(used.tex, kept[2])
	frame(12); hooks.RenderScreenspaceEffects(); check.eq(#kept, 2, "over")
	KH2Sora.Smear("sora.1", now, at); draw(); check.eq(used.name, "kh2sora_smear", "the next Drive does not show the last one's"); frame(12)
end)

check.run("the switch: off = none of it, also what runs", function()
	KH2Sora.Smear("sora.110", now, at); conv = 0; frame(1); draw(); check.eq(#drawn, 0)
	mode, gfr = "drive", 0; frame(40); blur = {}; hooks.RenderScreenspaceEffects(); check.eq(#blur, 0); check.eq(KH2Sora.DriveDark.w, 1, "the dark has its own switch")
	KH2Sora.Smear("sora.110", now, at); conv = 1; mode = "idle"; draw(); check.eq(#drawn, 0)
end)
