-- cl_itempalm.lua: where an item's sparks start = his raised palm on the motion's trigger frame, whatever the drawn bones hold.
local check = require("lib.check")
local made, removed, heights, noBone = {}, 0, {}, false
_G.IsValid = function(e) return e ~= nil and e.gone ~= true end
_G.RENDERGROUP_OTHER = 1
_G.Vector = function(x, y, z) return { x = x, y = y, z = z } end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.LocalToWorld = function(v, _, p, a) -- yaw only
	local r = math.rad(a.y)
	return { x = p.x + v.x * math.cos(r) - v.y * math.sin(r), y = p.y + v.x * math.sin(r) + v.y * math.cos(r), z = p.z + v.z }
end
-- a model whose palm is at the height of its cycle: 20 u at rest, 70 u at the trigger frame 18 of 50
_G.ClientsideModel = function(path)
	local c = { path = path, cyc = 0, seq = "idle" }
	c.SetNoDraw = function() end
	c.SetPos = function(_, v) c.pos = v end
	c.SetAngles = function(_, a) c.ang = a end
	c.LookupSequence = function(_, n) return (n == "idle" or (n == "item" and path ~= "old.mdl")) and (n == "item" and 2 or 1) or -1 end
	c.ResetSequence = function(_, id) c.seq = id end
	c.SetPlaybackRate = function() end
	c.SetCycle = function(_, v) c.cyc = v end
	c.InvalidateBoneCache = function() end
	c.SetupBones = function() c.ready = true end
	c.LookupBone = function(_, b) return not noBone and b == "b085" and 7 or nil end
	c.GetBoneMatrix = function(_, id)
		if not c.ready or id ~= 7 then return nil end
		local z = c.seq == 2 and 20 + 50 * c.cyc / 0.36 or 20
		return { GetTranslation = function() return _G.Vector(13, 4, z) end, GetAngles = function() return _G.Angle(0, 0, 0) end }
	end
	c.Remove = function() c.gone = true removed = removed + 1 end
	made[#made + 1] = c
	return c
end
package.path = "addon/kh2sora/lua/?.lua;" .. package.path
local Palm = dofile("addon/kh2sora/lua/kh2sora/cl_itempalm.lua")

check.run("the palm of the trigger frame, at his place and facing", function()
	local p = Palm.at("sora.mdl", "item", 18 / 50, "b085", 2, _G.Vector(100, 200, 10), 90)
	check.near(p.z, 80, 1e-6, "10 + 70, the raised hand")
	check.near(p.x, 100 - 6, 1e-6) check.near(p.y, 213, 1e-6)
	check.eq(removed, 1, "no model is left behind")
end)
check.run("posed once per model and frame", function()
	local n = #made
	Palm.at("sora.mdl", "item", 18 / 50, "b085", 2, _G.Vector(0, 0, 0), 0)
	check.eq(#made, n)
	check.near(Palm.at("final.mdl", "item", 20 / 50, "b085", 2, _G.Vector(0, 0, 0), 0).z, 20 + 50 * 0.4 / 0.36, 1e-6)
	check.eq(#made, n + 1)
end)
check.run("no motion, no bone, no model: nil (the caller's own way), asked again next time", function()
	check.eq(Palm.at("old.mdl", "item", 0.36, "b085", 2, _G.Vector(0, 0, 0), 0), nil)
	noBone = true
	check.eq(Palm.at("b.mdl", "item", 0.36, "b085", 2, _G.Vector(0, 0, 0), 0), nil)
	noBone = false
	check.eq(Palm.at("b.mdl", "item", 0.36, "b085", 2, _G.Vector(0, 0, 0), 0) ~= nil, true)
	check.eq(removed, #made, "every model is removed")
	_G.ClientsideModel = function() return nil end
	check.eq(Palm.at("c.mdl", "item", 0.36, "b085", 2, _G.Vector(0, 0, 0), 0), nil)
end)
check.run("the trigger frame of every form", function()
	local Items = require("kh2sora.core.items")
	check.eq(Items.use_frame(nil), 18) check.eq(Items.use_frame("valor"), 18) check.eq(Items.use_frame("final"), 20)
	check.eq(Items.task_new(1, 1, "final").use, 20)
end)
