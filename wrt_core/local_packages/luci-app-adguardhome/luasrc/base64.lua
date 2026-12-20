-- Pure Lua Base64 decoder (the OpenWrt base64 utility is not always present).
local M = {}

local B64CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local B64MAP = {}
for i = 1, 64 do
	B64MAP[string.byte(B64CHARS, i)] = i - 1
end
B64MAP[string.byte('=')] = 0

function M.decode(data)
	if not data then return nil end
	data = string.gsub(data, '[^' .. B64CHARS .. '=]', '')
	local result = {}
	local len = #data
	local padding = 0
	if string.sub(data, -1) == '=' then
		padding = padding + 1
		if string.sub(data, -2, -2) == '=' then padding = padding + 1 end
	end
	for i = 1, len, 4 do
		local c1, c2, c3, c4 = string.byte(data, i, i + 3)
		if not (c1 and c2 and c3 and c4) then return nil end
		local v1, v2, v3, v4 = B64MAP[c1], B64MAP[c2], B64MAP[c3], B64MAP[c4]
		if not (v1 and v2 and v3 and v4) then return nil end
		local packed = (v1 * 0x40000) + (v2 * 0x1000) + (v3 * 0x40) + v4
		local b1 = math.floor(packed / 0x10000)
		local b2 = math.floor((packed % 0x10000) / 0x100)
		local b3 = packed % 0x100
		table.insert(result, string.char(b1))
		if i < len - 3 or padding < 2 then table.insert(result, string.char(b2)) end
		if i < len - 3 or padding < 1 then table.insert(result, string.char(b3)) end
	end
	return table.concat(result)
end

return M
