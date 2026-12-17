-- keyblades task 9: cl_menu.lua's Keyblade rows under stubs: a choice sends, following the value does not.
local check = require("lib.check")
local cv = { kh2sora_my_keyblade = "", kh2sora_keyblade = "30", kh2sora_keyblade_lock = "0", kh2sora_drive_max = "9" }
local cmds, ran, build = {}, {}, nil
_G.CLIENT = true
_G.IsValid = function(e) return e ~= nil end
_G.LocalPlayer = function() return { IsAdmin = function() return true end, IsSuperAdmin = function() return true end } end
_G.game = { SinglePlayer = function() return false end }
_G.RunConsoleCommand = function(...) ran[#ran + 1] = table.concat({ ... }, " ") end
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
_G.GetConVar = function(n)
	return { GetString = function() return cv[n] or "" end, GetInt = function() return tonumber(cv[n]) or 0 end,
		GetBool = function() return cv[n] == "1" end }
end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(_, _, fn) build = fn end }
local page
_G.spawnmenu = { AddToolMenuOption = function(_, _, _, _, _, _, fn) page = fn end }
local on, sora, held = false, false, "00"
local Forms = require("kh2sora.core.forms")
_G.KH2Sora = { Log = function() end, IsSora = function() return sora end, ItemsOn = function() return false end, KbOn = function() return on end, AbilOn = function() return on end,
	HeldKeyblade = function() return held end,
	KbPickList = function() local o = {}; for i, r in ipairs(Forms.KEYBLADES) do o[i] = { set = r.set, name = r.name, str = r.str, mag = 1 } end return o end }
-- what the Command Menu list (menu looks) on the same page needs
_G.CreateClientConVar = function() end
_G.RealTime = function() return 0 end
_G.cvars = { AddChangeCallback = function() end }
_G.file = { Exists = function() return false end }
_G.vgui = { Create = function() return setmetatable({}, { __index = function() return function() end end }) end }
dofile("addon/kh2sora/lua/kh2sora/cl_menu.lua")
local ctl = {}
local function combo(label)
	local c = { n = 0, data = {} }
	c.SetSortItems = function() end
	c.Clear = function(s) s.n, s.data = 0, {} end
	c.AddChoice = function(s, _, d) s.n = s.n + 1; s.data[s.n] = d; return s.n end
	c.ChooseOptionID = function(s, i) s.cur = i; if s.OnSelect then s.OnSelect(s, i, "", s.data[i]) end end
	c.GetSelected = function(s) return "", s.data[s.cur] end
	c.IsMenuOpen = function() return false end
	c.SetEnabled = function() end
	c.GetParent = function() return nil end -- Master's list hides by its row
	ctl[label] = c
	return c
end
local panel = { ClearControls = function() end, ComboBox = function(_, l) return combo(l) end,
	CheckBox = function(_, l)
		local c = { v = false, GetChecked = function(s) return s.v end, SetEnabled = function() end }
		c.SetChecked = function(s, v) s.v = v; if s.OnChange then s.OnChange(s, v) end end
		ctl[l] = c
		return c
	end,
	NumSlider = function() return { SetValue = function(s, v) s.v = v end, GetValue = function(s) return s.v end, IsEditing = function() return false end, SetEnabled = function() end } end }
panel.Help = function() return { SetText = function() end, GetText = function() return "" end, SetTall = function() end, GetParent = function() return nil end } end
panel.AddItem = function() end
panel.SetName, panel.InvalidateLayout, panel.GetParent = function() end, function() end, function() return nil end
_G.vgui.Create = function(k)
	if k == "DForm" then return panel end
	return setmetatable({}, { __index = function() return function() end end })
end
panel.Button = function() return { SetEnabled = function() end } end -- the ability screen's button (HUD H4)
build(); page(panel)
local mine, srv, lock = ctl["Keyblade"], ctl["First Keyblade"], ctl["Everyone holds that Keyblade"]

check.run("test_keyblade_menu_follow", function()
	check.eq(mine.data[mine.cur], "30", "no own value: the server's"); check.eq(srv.data[srv.cur], "30"); check.eq(mine.n, 24)
	cv.kh2sora_my_keyblade, cv.kh2sora_keyblade, cv.kh2sora_keyblade_lock = "c0", "00", "1"
	mine:Think(); srv:Think(); lock:Think()
	check.eq(mine.data[mine.cur], "c0"); check.eq(srv.data[srv.cur], "00"); check.eq(lock.v, true)
	on, sora, held = true, true, "m0"
	mine:Think()
	check.eq(mine.data[mine.cur], "m0", "what he holds"); check.eq(#ran, 0, "following sends nothing")
end)

check.run("test_keyblade_menu_valor_kingdom_key", function()
	ran, on = {}, true
	cmds.kh2sora_menu_valor_keyblade(nil, nil, { "00" }); cmds.kh2sora_menu_valor_keyblade(nil, nil, { "zz" })
	check.eq(table.concat(ran, "|"), "kh2sora_set_valor_keyblade 00", "feature on: the Kingdom Key is a choice")
	ran, on = {}, false
	cmds.kh2sora_menu_valor_keyblade(nil, nil, { "00" }); cmds.kh2sora_menu_valor_keyblade(nil, nil, { "30" })
	check.eq(table.concat(ran, "|"), "kh2sora_set_valor_keyblade 30", "feature off: refused, as on main")
end)

check.run("test_keyblade_menu_choose", function()
	on, sora, ran = true, true, {}
	mine:ChooseOptionID(4)
	check.eq(table.concat(ran, "|"), "kh2sora_my_keyblade 30|kh2sora_keyblade_pick 30")
	on, ran = false, {}
	mine:ChooseOptionID(21)
	check.eq(table.concat(ran, "|"), "kh2sora_my_keyblade m0", "feature off: kept for later")
	ran = {}
	srv:ChooseOptionID(1); lock:SetChecked(false)
	cmds.kh2sora_menu_keyblade(nil, nil, { "zz" }); cmds.kh2sora_menu_keyblade_lock(nil, nil, { "2" })
	check.eq(table.concat(ran, "|"), "kh2sora_set_keyblade 00|kh2sora_set_keyblade_lock 0", "wrong arguments send nothing")
	ran = {}
	on = true
	cmds.kh2sora_menu_keyblade(nil, nil, { "C0" }); cmds.kh2sora_menu_keyblade_lock(nil, nil, { "1" })
	check.eq(table.concat(ran, "|"), "kh2sora_my_keyblade c0|kh2sora_keyblade_pick c0|kh2sora_set_keyblade_lock 1")
end)
