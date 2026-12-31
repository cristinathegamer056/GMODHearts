-- The drawing side of lib/town_stub.lua (all = true): meshes, materials, matrices, the engine's state, one brush entity (the map's floor), and on a server
-- a navmesh. Used as: S = require("lib.town_screen")(W, G, V); G gets the globals.
--   S.alive meshes that are there, S.drawn = { { mat, tint, x, y, z (its matrix), t = corners, fog }, .. } since S.clear(), S.cloth = corners set one by one
--   S.floor the map's brush entity, S.text = lines on the screen, S.board = where the last flat picture in the world stood { at, ang, k }, S.eye / S.ahead, S.lit = the light the figures have | false, S.fog = { from, to, most, r, g, b }
--   S.dark = how dark the screen was painted, 0 .. 255 (since S.clear())
--   S.balanced() every matrix, camera and override is given back ; S.navs() the areas of the navmesh
return function(W, G, V)
	local S = { alive = 0, made = 0, drawn = {}, cloth = 0, text = {}, eye = V(0, 0, 64), ahead = V(1, 0, 0), lit = false, fog = {}, mats = {}, frame = 0 }
	local stack, cams, using, noZ, depth, open, tone, stencil, blend = {}, 0, nil, false, false, false, "map", false, false
	function S.clear() S.drawn, S.cloth, S.text, S.dark, S.white = {}, 0, {}, 0, 0 end
	function S.balanced() return #stack == 0 and cams == 0 and not noZ and not depth and not open and not stencil and not blend and tone == "map" end

	local function matrix()
		return { at = V(), SetScale = function() end, SetTranslation = function(s, v) s.at = V(v.x, v.y, v.z) end,
			SetUnpacked = function(s, ...) local m = { ... } assert(#m == 16) s.at = V(m[4], m[8], m[12]) end }
	end
	local function material(name)
		local m = S.mats[name]
		if not m then
			m = { name = name, GetName = function(s) return s.name end, IsError = function() return S.bad ~= nil and name:find(S.bad, 1, true) ~= nil end, SetVector = function(s, k, v) s[k] = v.x end, SetMatrix = function() end }
			S.mats[name] = m
		end
		return m
	end
	G.Matrix, G.Material, G.CreateMaterial = matrix, material, material
	G.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
	G.Mesh = function(mat)
		S.alive, S.made = S.alive + 1, S.made + 1
		return { mat = mat, ok = true,
			BuildFromTriangles = function(s, t) assert(#t > 0 and #t % 3 == 0 and #t <= 65535, "corners") s.t = t end,
			IsValid = function(s) return s.ok end,
			Destroy = function(s) assert(s.ok, "destroyed twice") s.ok = false S.alive = S.alive - 1 end,
			Draw = function(s)
				assert(s.ok, "a destroyed mesh is drawn") assert(using, "no material")
				local at = stack[#stack] and stack[#stack].at or V()
				S.drawn[#S.drawn + 1] = { mat = using.name, tint = using["$color2"], x = at.x, y = at.y, z = at.z, t = s.t, sky = cams > 0 }
			end }
	end
	G.mesh = { Begin = function() assert(not open) open = true end, Position = function() assert(open) end, TexCoord = function() end, Color = function() end,
		AdvanceVertex = function() S.cloth = S.cloth + 1 end, End = function() assert(open) open = false end }
	G.cam = { PushModelMatrix = function(m) stack[#stack + 1] = m end, PopModelMatrix = function() assert(#stack > 0) stack[#stack] = nil end,
		Start3D2D = function(at, ang, k) S.board = { at = at, ang = ang, k = k } cams = cams + 1 end, End3D2D = function() cams = cams - 1 end,
		Start2D = function() cams = cams + 1 end, End2D = function() cams = cams - 1 end, Start3D = function() cams = cams + 1 end, End3D = function() cams = cams - 1 end, IgnoreZ = function(b) noZ = b end }
	G.render = { SetMaterial = function(m) using = m end, DrawScreenQuad = function() assert(using, "no material") end, OverrideBlend = function() end, GetToneMappingScaleLinear = function() return tone end, SetToneMappingScaleLinear = function(v) tone = v end,
		OverrideDepthEnable = function(b) depth = b end, ClearDepth = function() end, GetRenderTarget = function() return nil end, GetFogMode = function() return 0 end, FogMode = function() end, FogStart = function(v) S.fog.from = v end, FogEnd = function(v) S.fog.to = v end,
		FogMaxDensity = function(v) S.fog.from, S.fog.to, S.fog.most = require("lib.haze")(S.fog.from, S.fog.to, v) end, FogColor = function(r, g, b) S.fog.r, S.fog.g, S.fog.b = r, g, b end,
		SuppressEngineLighting = function(b) if not b then S.lit = false end end, ResetModelLighting = function(r, g, b) S.lit = { r, g, b } end }
	-- the brighter sky (a real build's sky shines more than once): only that all of it is given back
	for _, n in ipairs({ "ClearStencil", "SetStencilWriteMask", "SetStencilTestMask", "SetStencilReferenceValue", "SetStencilCompareFunction", "SetStencilPassOperation", "SetStencilFailOperation",
		"SetStencilZFailOperation" }) do G.render[n] = function() end end
	G.render.SetStencilEnable = function(b) stencil = b end
	G.render.OverrideBlend = function(b) blend = b end
	G.render.SetColorModulation, G.render.SetBlend = function() end, function() end
	G.EyePos, G.EyeVector, G.EyeAngles = function() return S.eye end, function() return S.ahead end, function() return { p = 0, y = S.yaw or 0, r = 0, Forward = function() return S.ahead end, Right = function() return V(0, -1, 0) end, Up = function() return V(0, 0, 1) end } end
	G.RealTime, G.RealFrameTime, G.FrameNumber = function() return W.now end, function() return 1 / 64 end, function() return S.frame end
	S.w, S.h = 1920, 1080
	G.ScrW, G.ScrH = function() return S.w end, function() return S.h end
	G.surface = { CreateFont = function() end, SetDrawColor = function(r, g, b, a) assert(r == g and g == b and (r == 0 or r == 255)) S.ink, S.bright = a, r == 255 end,
		DrawRect = function(x, y, w, h) assert(x == 0 and y == 0 and w == S.w and h == S.h) if S.bright then S.white, S.dark = S.ink, S.dark * (1 - S.ink / 255) else S.dark = S.ink end end, SetMaterial = function() end }
	G.surface.DrawTexturedRect = G.surface.DrawRect -- (cl_white.lua draws its rectangle with a material: D-BOSS-476)
	G.draw = { SimpleTextOutlined = function(t) S.text[#S.text + 1] = t end }
	for k, v in pairs({ MATERIAL_FOG_NONE = 0, MATERIAL_FOG_LINEAR = 1, MATERIAL_TRIANGLES = 2, STUDIO_TRANSPARENCY = 0x80000000, TEXT_ALIGN_CENTER = 1 }) do G[k] = v end

	S.floor = { hid = false, GetModel = function() return "*1" end, GetClass = function() return "func_brush" end, GetNoDraw = function(s) return s.hid end, SetNoDraw = function(s, b) s.hid = b end,
		GetParent = function() return nil end, GetMoveType = function() return 0 end, IsNextBot = function() return false end, IsPlayer = function() return false end, IsNPC = function() return false end }
	local function no() return false end
	G.ents.GetAll = function()
		local out = { S.floor }
		for _, list in ipairs({ W.players, W.things, W.ents }) do for _, e in ipairs(list) do if not e.removed then out[#out + 1] = e end end end
		for _, e in ipairs(out) do for _, k in ipairs({ "IsRagdoll", "IsVehicle", "IsWeapon", "IsDormant" }) do if e[k] == nil then e[k] = no end end end -- (every entity has them)
		return out
	end

	local areas, ids = {}, 0
	function S.navs() local n = 0 for _ in pairs(areas) do n = n + 1 end return n end
	G.navmesh = { IsLoaded = function() return ids > 0 end, GetAllNavAreas = function() local out = {} for _, a in pairs(areas) do out[#out + 1] = a end return out end,
		CreateNavArea = function(a, b)
			ids = ids + 1
			local n = { id = ids, lo = a, hi = b, IsValid = function(s) return areas[s.id] ~= nil end, GetID = function(s) return s.id end, SetCorner = function() end, ConnectTo = function() end,
				IsConnectedAtSide = function() return true end, Remove = function(s) areas[s.id] = nil end }
			areas[ids] = n
			return n
		end }
	G.CreateConVar = function(name) error("the town makes no setting of its own: " .. tostring(name)) end
	return S
end
