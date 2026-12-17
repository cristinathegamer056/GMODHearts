-- kh2sora logging. Every line the addon writes starts with "kh2sora: " (grep target in console.log).
--   KH2Sora.Log(fmt, ...)  printf-style; one line per call
KH2Sora = KH2Sora or {}

function KH2Sora.Log(fmt, ...)
	local ok, s = pcall(string.format, fmt, ...)
	if not ok then s = tostring(fmt) .. " (bad log format: " .. tostring(s) .. ")" end
	print("kh2sora: " .. s)
end
