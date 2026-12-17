-- A KH2Sora.GenLoad (core/genload.lua) over a test's own _G.file / _G.include stubs, as sh_gen.lua builds it in GMod:
-- client realm, kh2sora_feature_ownbuild 0, the server's mode "lua" (main's path). Glue tests that dofile a reader
-- (cl_sound.lua ...) set KH2Sora.GenLoad = require("lib.genload_stub")().
local GenLoad = require("kh2sora.core.genload")
return function(opts)
	opts = opts or {}
	return GenLoad.new({
		realm = opts.realm or "client",
		read_own = function(rel) return _G.file.Read("lua/" .. rel, "GAME") end,
		lua_exists = function(rel) return _G.file.Exists(rel, "LUA") end,
		include = function(rel) return _G.include(rel) end,
		compile = function(src, rel)
			local fn = loadstring(src, rel)
			if fn then setfenv(fn, {}) end
			return fn
		end,
		ownbuild = function() return opts.ownbuild == true end,
		server_mode = function() return opts.mode or "lua" end,
		server_hash = function(rel) return opts.hashes and opts.hashes[rel] or nil end,
		publish = function() end,
		local_lua = function() return false end,
		log = function(fmt, ...) if _G.KH2Sora and _G.KH2Sora.Log then _G.KH2Sora.Log(fmt, ...) end end,
	})
end
