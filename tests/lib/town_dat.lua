-- A player's own packed town pictures (data_static/kh2sora/town/<key>.dat) for the tests with real tables: what file.Read and util.Decompress are in the game.
--   KH2SORA_PYTHON = a python with numpy that unpacks LZMA (build/kit/python/python.exe; "python" without it)
--   local Dat = require("lib.town_dat")(gen)     gen = <addon>/lua/kh2sora/gen
--   Dat.Read(path) -> the file | nil ; Dat.Decompress(block) -> bytes | nil (only of a file that was read)
return function(gen)
	local root, known = gen:gsub("\\", "/"):gsub("/+$", ""):gsub("/lua/kh2sora/gen$", ""), {}
	local python = os.getenv("KH2SORA_PYTHON") or "python"
	local function u32(b, at) local x, y, z, w = b:byte(at, at + 3) return x + y * 256 + z * 65536 + w * 16777216 end
	local Dat = {}
	function Dat.Read(path)
		if not path:find("^data_static/kh2sora/town/%w+%.dat$") then return nil end
		local f = io.open(root .. "/" .. path, "rb")
		if not f then return nil end
		local b = f:read("*a") f:close()
		local p = assert(io.popen(('""%s" tests/lib/town_dat.py "%s/%s""'):format(python, root, path), "rb"))
		local out, at = p:read("*a"), 1
		p:close()
		assert(#out > 0, "nothing could be unpacked: is KH2SORA_PYTHON a python with numpy?")
		while at <= #out do
			local packed, raw = u32(out, at), u32(out, at + 4)
			known[out:sub(at + 8, at + 7 + packed)] = out:sub(at + 8 + packed, at + 7 + packed + raw)
			at = at + 8 + packed + raw
		end
		return b
	end
	function Dat.Decompress(block) return known[block] end
	return Dat
end
