-- cl_smear.lua: when the local player's picture smears and what is drawn (GMod faked)
local check = require("lib.check")
local hooks, now, conv, blur, me, drawn, copies, logs = {}, 100, 1, {}, nil, {}, 0, {}
local gen = { el = { ["sora.110"] = { n = 3, d = { [1] = { 0, 0, 100, 10, 0, 40, 1, 0, 50, 100, 10, 0, 40, 0.5 }, [2] = { 0, 0, 100, 10, 0, 40, 1 } } }, ["sora.1"] = { n = 2, b = { [1] = { 0, 0, 100, 160, -120, 0.4 } } } } }
_G.CLIENT, _G.SERVER, _G.MATERIAL_TRIANGLES, _G.MATERIAL_QUADS = true, false, 2, 7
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
local uv, loose = { 0, 0 }, false
_G.render = { UpdateScreenEffectTexture = function() copies = copies + 1 end, SetMaterial = function(m) used = m end, CopyRenderTargetToTexture = function(t) kept[#kept + 1] = t end, GetRenderTarget = function() return target end }
_G.mesh = { Begin = function(_, n) drawn[#drawn + 1] = n end, Position = function() end, TexCoord = function(_, u, v) uv[1], uv[2] = math.min(uv[1], u), math.max(uv[2], u); assert(loose or u >= 0 and u <= 1 and v >= 0 and v <= 1) end,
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
local function draw() drawn, copies = {}, 0; hooks.PostDrawTranslucentRenderables(false, false, false); hooks.PreDrawEffects() end
local at = function() return Vector(0, 0, 0), nil, 0 end

check.run("the Drive: dark at once, the trail from its 30th frame, both gone after it", function()
	frame(1); mode, gfr = "drive", 0
	frame(20); check.eq(KH2Sora.DriveDark.w, 1); hooks.RenderScreenspaceEffects(); check.eq(#blur, 0)
	frame(15); hooks.RenderScreenspaceEffects(); check.eq(#blur, 1); check.near(blur[1][1], 1 - 0x70 / 0x80, 1e-9); check.eq(blur[1][2], 1)
	mode = "idle"; frame(30); blur = {}; hooks.RenderScreenspaceEffects(); check.eq(#blur, 0); check.eq(KH2Sora.DriveDark.w, 0)
end)

check.run("an effect's discs: one copy of the picture and one mesh a frame, for as long as it lasts", function()
	KH2Sora.Smear("sora.999", now, at); draw(); check.eq(#drawn, 0, "no such pass")
	KH2Sora.Smear("sora.110", now, at); draw(); check.eq(copies, 1); check.eq(#drawn, 1); check.eq(drawn[1], 8, "two discs of four quads")
	hooks.PostDrawTranslucentRenderables(false, true, false); check.eq(#drawn, 1, "not in the sky")
	target = {}; hooks.PostDrawTranslucentRenderables(false, false, false); target = nil; check.eq(#drawn, 1, "nor in the water's picture")
	frame(2); draw(); check.eq(drawn[1], 4); frame(2); draw(); check.eq(#drawn, 0); check.eq(copies, 0, "nothing to draw: no copy")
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

-- D-BOSS-270: PPP 145, the dash of Sephiroth's Flash: a soft disc that shows the picture of the step before where it is (EXE, setPrevFrameTex)
check.run("the afterimage: the step before's picture, unshifted; none in its first step, and it waits for a lens", function()
	loose = true; gen.el["made.42"] = { n = 4, p = {} }; for i = 1, 4 do gen.el["made.42"].p[i] = { 0, 0, 100, 0, 0, 40, 1 } end
	kept = {}; KH2Sora.Smear("made.42", now, at)
	draw(); check.eq(#drawn, 0, "no picture from before it: nothing"); check.eq(copies, 0)
	hooks.RenderScreenspaceEffects(); check.eq(#kept, 1); hooks.RenderScreenspaceEffects(); check.eq(#kept, 1, "one a step")
	frame(2); draw(); check.eq(#drawn, 1); check.eq(drawn[1], 4, "eight triangles"); check.eq(used.name, "kh2sora_smear_last"); check.eq(used.tex, kept[1]); check.eq(copies, 0)
	local same, outside, was, pos = true, false, { mesh.Position, mesh.TexCoord }, nil
	mesh.Position = function(v) pos = { v.y, v.z } end
	mesh.TexCoord = function(_, u, v) same, outside = same and math.abs(u - pos[1] / 1000) < 1e-9 and math.abs(v - pos[2] / 500) < 1e-9, outside or pos[1] < 0 end
	draw(); mesh.Position, mesh.TexCoord = was[1], was[2]; check.eq(outside, true, "the disc goes over the screen's edge")
	check.eq(same, true, "every corner shows its own place, one off the screen too: the rest of the disc would be stretched")
	hooks.RenderScreenspaceEffects(); local mine = kept[2]
	KH2Sora.Smear("sora.1", now, at); draw(); check.eq(#drawn, 1, "the player's own lens has the kept pictures"); check.eq(used.name, "kh2sora_smear")
	hooks.RenderScreenspaceEffects(); check.eq(#kept, 3); check.eq(mine ~= nil, true)
	conv = 0; frame(1); draw(); check.eq(#drawn, 0, "the switch"); conv = 1; frame(10)
	KH2Sora.Smear("made.42", now, at); frame(9); kept = {}; draw(); hooks.RenderScreenspaceEffects(); check.eq(#drawn + #kept, 0, "over: no copy any more"); check.eq(#logs, 0, tostring(logs[1])); loose = false
end)

check.run("the afterimage costs nothing for who is far off or looks away, and an old picture never comes back", function()
	local x = 5000; loose = true
	KH2Sora.Smear("made.42", now, function() return Vector(x, 0, 0), nil, 0 end); kept = {}
	draw(); hooks.RenderScreenspaceEffects(); check.eq(#drawn + #kept, 0, "far off")
	x = -300; frame(1); draw(); hooks.RenderScreenspaceEffects(); check.eq(#drawn + #kept, 0, "behind the eye")
	x = 0; draw(); hooks.RenderScreenspaceEffects(); check.eq(#kept, 1); frame(1); draw(); check.eq(#drawn, 1)
	x = 5000; draw(); hooks.RenderScreenspaceEffects(); check.eq(#drawn + #kept, 1); x = 0; frame(2); draw(); check.eq(#drawn, 0, "the picture from before he was far off is forgotten"); frame(10)
	check.eq(#logs, 0, tostring(logs[1])); loose = false
end)

check.run("a disc is KH2's eight triangles as four quads, and each of its nine points is asked for on the screen once", function()
	local asked, was, old, got, at_ = 0, VM.ToScreen, {}, {}, nil
	for k, f in pairs(mesh) do old[k] = f end
	VM.ToScreen = function(s) asked = asked + 1; return { x = s.y * 1.5 + s.x, y = s.z } end
	mesh.Begin = function(prim, n) check.eq(prim, 7); check.eq(n, 8) end
	mesh.Position = function(v) at_ = string.format("%.4f %.4f %.4f", v.x, v.y, v.z) end
	mesh.TexCoord = function(_, u, v) at_ = at_ .. string.format(" | %.6f %.6f", u, v) end
	mesh.Color = function(_, _, _, a) got[#got + 1] = at_ .. " | " .. math.floor(a) end
	KH2Sora.Smear("sora.110", now, at); draw()
	VM.ToScreen = was; for k, f in pairs(old) do mesh[k] = f end
	check.eq(#got, 32); check.eq(asked, 18)
	for d = 0, 16, 16 do
		local tri = {}
		for q = d, d + 12, 4 do for _, c in ipairs({ 1, 2, 3, 1, 3, 4 }) do tri[#tri + 1] = got[q + c] end end -- (Source cuts a quad 0 1 2, 0 2 3)
		for k = 0, 7 do
			check.eq(tri[k * 3 + 1], got[d + 1], "the middle"); check.eq(tri[k * 3 + 3], tri[(k + 1) % 8 * 3 + 2], "the next one begins where it ends")
			check.eq(tri[k * 3 + 2] ~= tri[k * 3 + 3], true)
		end
	end
	check.eq(got[1] ~= got[17], true, "another disc: its own"); check.eq(got[1]:match("%d+$"), "255"); check.eq(got[17]:match("%d+$"), "127"); check.eq(got[2]:match("%d+$"), "0")
	frame(10)
end)

check.run("the switch: off = none of it, also what runs", function()
	KH2Sora.Smear("sora.110", now, at); conv = 0; frame(1); draw(); check.eq(#drawn, 0)
	mode, gfr = "drive", 0; frame(40); blur = {}; hooks.RenderScreenspaceEffects(); check.eq(#blur, 0); check.eq(KH2Sora.DriveDark.w, 1, "the dark has its own switch")
	KH2Sora.Smear("sora.110", now, at); conv = 1; mode = "idle"; draw(); check.eq(#drawn, 0)
end)

-- Data Axel plan Task 15: the heat over his burning floor is one that never ends (a loop of KH2's), before the camera
check.run("a pass that goes on: its last two thirds again and again until who asked for it says it is over", function()
	local e, live = gen.el["sora.110"], true
	loose = true
	gen.el["made.12"] = { n = 9, d = {} }
	for i = 1, 9 do gen.el["made.12"].d[i] = {}; for _ = 1, i do for _, v in ipairs(e.d[2]) do local d = gen.el["made.12"].d[i]; d[#d + 1] = v end end end
	KH2Sora.Smear("made.12", now, at, function() return live end)
	local seen = {}
	for i = 0, 24 do draw(); check.eq(logs[1], nil); check.eq(#drawn, 1, "at " .. i); seen[#seen + 1] = drawn[1] / 4; frame(2) end
	check.eq(table.concat(seen, " "), "1 2 3 4 5 6 7 8 9 4 5 6 7 8 9 4 5 6 7 8 9 4 5 6 7")
	-- its discs are wider than the picture: a corner outside takes its colour from outside (the picture's edge), else the whole disc would be squeezed into the picture
	gen.el["made.12"].d[1] = { 0, 0, 100, 0, 0, 2000, 1 }; uv = { 0, 0 }
	KH2Sora.Smear("made.12", now, at, function() return live end); draw(); check.eq(uv[1] < -0.1 and uv[2] > 0.1, true, uv[1] .. " " .. uv[2]); loose = false
	live = false; frame(1); draw(); check.eq(#drawn, 0); live = true; frame(1); draw(); check.eq(#drawn, 0, "over is over")
end)
check.run("the map's exposure does not touch the picture that is drawn again (it came out grey where it was white)", function()
	local scale, during = "map", nil
	render.GetToneMappingScaleLinear, render.SetToneMappingScaleLinear = function() return scale end, function(v) scale = v end
	local sm = render.SetMaterial; render.SetMaterial = function(m) during = scale; sm(m) end
	KH2Sora.Smear("sora.110", now, at); draw(); check.eq(#drawn, 1); check.eq(during.x == 1 and during.y == 1 and during.z == 1, true); check.eq(scale, "map", "put back")
	render.SetMaterial = function() error("made up") end; draw(); check.eq(scale, "map", "after an error too"); check.eq(#logs, 1); logs = {}
	render.SetMaterial, render.GetToneMappingScaleLinear = sm, nil; frame(10)
end)

check.run("one that goes on is never pushed out by others, and only hidden while the switch is off", function()
	frame(200); local live = true
	KH2Sora.Smear("made.12", now, at, function() return live end); loose = true
	for _ = 1, 12 do KH2Sora.Smear("sora.110", now, at) end
	draw(); check.eq(#drawn, 8, "eight at once, as before"); frame(20); draw(); check.eq(#drawn, 1, "the one that goes on is left")
	conv = 0; frame(3); draw(); check.eq(#drawn, 0); conv = 1; frame(1); draw(); check.eq(#drawn, 1, "back")
	conv = 0; frame(1); KH2Sora.Smear("made.12", now, at, function() return live end); live = false; frame(1); live = true; conv = 1; draw(); check.eq(#drawn, 0, "over while it was hidden")
	conv = 0; KH2Sora.Smear("made.12", now, at, function() return live end); conv = 1; frame(1); draw(); check.eq(#drawn, 1, "begun while it was off"); live = false; frame(1); loose = false
end)

-- user, 2026-12-24: "a blue outline around them": taken before the lava lay on the floor, the picture had the room's turquoise lines in it
check.run("the heat over the burning floor takes the finished picture, after every effect; the other passes stay among the effects", function()
	local hot = true
	_G.KH2Sora.Smear("sora.110", now, at); loose = true
	KH2Sora.Smear("made.12", now, at, function() return hot end)
	drawn, copies = {}, 0; hooks.PostDrawTranslucentRenderables(false, false, false); check.eq(#drawn .. " " .. copies, "1 1", "sora.110 alone")
	drawn, copies = {}, 0; hooks.PreDrawEffects(); check.eq(#drawn .. " " .. copies, "1 1", "then the heat, from a new copy")
	target = {}; hooks.PreDrawEffects(); target = nil; check.eq(#drawn, 1, "not in the water's picture")
	hot = false; frame(1); hooks.PreDrawEffects(); check.eq(#drawn, 1, "over"); loose = false
end)
