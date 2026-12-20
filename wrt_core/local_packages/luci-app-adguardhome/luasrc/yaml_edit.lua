-- Line-based helpers to read and edit options inside the dns blocks of
-- AdGuardHome.yaml.
-- Kept free of LuCI dependencies so they can be tested on their own
-- (tests/test_yaml_edit.lua).
local M = {}

local function yaml_lines(data)
	local lines = {}
	data = (data or ""):gsub("\r\n", "\n")
	if data:sub(-1) ~= "\n" then data = data.."\n" end
	for line in data:gmatch("([^\n]*)\n") do lines[#lines + 1] = line end
	return lines
end

-- Replace (or remove, when values is empty) a list option inside the dns block.
function M.replace_dns_list(data, name, values)
	local out, in_dns, done, skip = {}, false, false, false
	local function emit()
		if done then return end
		if #values > 0 then
			out[#out + 1] = "  "..name..":"
			for _, value in ipairs(values) do out[#out + 1] = "    - "..value end
		end
		done = true
	end
	for _, line in ipairs(yaml_lines(data)) do
		if line:match("^dns:%s*$") then
			in_dns, skip = true, false
			out[#out + 1] = line
		elseif in_dns and line:match("^%S") then
			emit()
			in_dns, skip = false, false
			out[#out + 1] = line
		elseif in_dns and not skip and line:match("^%s+"..name.."%s*:") then
			emit()
			skip = true
		elseif in_dns and skip and line:match("^%s+%-") then
			-- Drop the old list items.
		else
			skip = false
			out[#out + 1] = line
		end
	end
	emit()
	return table.concat(out, "\n").."\n"
end

-- Trim surrounding whitespace.
function M.trim(value)
	return ((value or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Read a scalar option from the dns block.  Returns nil when it is absent.
function M.read_dns_option(data, name)
	local in_dns = false
	for raw_line in (data or ""):gmatch("[^\n]+") do
		local line = raw_line:gsub("\r$", "")
		if line:match("^dns:%s*$") then
			in_dns = true
		elseif in_dns and line:match("^%S") then
			break
		end
		if in_dns then
			local value = line:match("^%s+"..name..":%s*(.-)%s*$")
			if value ~= nil then
				value = M.trim(value)
				if (value:sub(1, 1) == "'" and value:sub(-1) == "'") or
				   (value:sub(1, 1) == '"' and value:sub(-1) == '"') then
					value = value:sub(2, -2)
				end
				return value
			end
		end
	end
	return nil
end

-- Read a list option from the dns block as newline-separated text.
function M.read_dns_list(data, name)
	local in_dns, in_list = false, false
	local result = {}
	for raw_line in (data or ""):gmatch("[^\n]+") do
		local line = raw_line:gsub("\r$", "")
		if line:match("^dns:%s*$") then
			in_dns, in_list = true, false
		elseif in_dns and line:match("^%S") then
			break
		elseif in_dns then
			if in_list then
				local item = line:match("^%s+%-%s*(.-)%s*$")
				if item then
					if item ~= "" then
						if (item:sub(1, 1) == "'" and item:sub(-1) == "'") or
						   (item:sub(1, 1) == '"' and item:sub(-1) == '"') then
							item = item:sub(2, -2)
						end
						result[#result + 1] = item
					end
				elseif line:match("^%s*#") then
					-- Comment inside the list.
				elseif line:match("^%s+%S") then
					in_list = false
				end
			end
			if not in_list then
				local key, value = line:match("^%s+([%w_]+):%s*(.-)%s*$")
				if key == name then
					in_list = true
					if value ~= "" and value ~= "[]" then
						value = value:gsub("^%[%s*", ""):gsub("%s*%]$", "")
						for raw_item in value:gmatch("[^,]+") do
							local item = M.trim(raw_item)
							if item ~= "" then result[#result + 1] = item end
						end
					end
				end
			end
		end
	end
	return table.concat(result, "\n")
end

local function is_loopback_entry(item, lan_ip)
	if item == "127.0.0.1" or item:sub(1, 10) == "127.0.0.1:" then
		return true
	end
	if lan_ip and lan_ip ~= "" and #item > #lan_ip and
	   item:sub(1, #lan_ip) == lan_ip and item:sub(#lan_ip + 1, #lan_ip + 1) == ":" then
		return true
	end
	return false
end

-- Ensure local_ptr_upstreams contains <entry> (a loopback upstream such as
-- 127.0.0.1:5333), replacing any stale loopback/LAN entries while keeping
-- unrelated private resolvers.
function M.with_loopback_ptr(data, entry, lan_ip)
	local values = {}
	for raw_item in (M.read_dns_list(data, "local_ptr_upstreams") or ""):gmatch("[^\n]+") do
		local item = M.trim(raw_item)
		if item ~= "" and not is_loopback_entry(item, lan_ip) then
			values[#values + 1] = item
		end
	end
	values[#values + 1] = entry
	return M.replace_dns_list(data, "local_ptr_upstreams", values)
end

-- Ensure a persistent client covering the loopback addresses exists under
-- clients.persistent.  Returns the data unchanged when one already does.
function M.ensure_loopback_client(data, name)
	local lines = yaml_lines(data)
	local clients_idx, persistent_idx, flow_list = nil, nil, false
	for i, line in ipairs(lines) do
		if line:match("^clients:%s*$") and not clients_idx then
			clients_idx = i
		elseif clients_idx and line:match("^%S") then
			break
		elseif clients_idx and line:match("^%s+persistent:") then
			persistent_idx = i
			flow_list = line:match("^%s+persistent:%s*%[%s*%]") ~= nil
			break
		end
	end

	local function block_has_loopback(from, to)
		for i = from, to do
			if lines[i] and lines[i]:match("^%s+%-%s*\"?127%.0%.0%.1\"?%s*$") then
				return true
			end
		end
		return false
	end

	if persistent_idx then
		-- The block ends at the next key indented by two spaces or less.
		local block_end = #lines
		for i = persistent_idx + 1, #lines do
			if lines[i]:match("^%S") or lines[i]:match("^  %S") then
				block_end = i - 1
				break
			end
		end
		if block_has_loopback(persistent_idx + 1, block_end) then
			return data
		end
	end

	local item = {
		"    - name: " .. name,
		"      ids:",
		"        - 127.0.0.1",
		"        - \"::1\"",
	}

	if persistent_idx and flow_list then
		lines[persistent_idx] = "  persistent:"
		for offset = #item, 1, -1 do
			table.insert(lines, persistent_idx + 1, item[offset])
		end
	elseif persistent_idx then
		for offset = #item, 1, -1 do
			table.insert(lines, persistent_idx + 1, item[offset])
		end
	elseif clients_idx then
		local insert_at = clients_idx + 1
		table.insert(lines, insert_at, "  persistent:")
		for offset = 1, #item do
			table.insert(lines, insert_at + offset, item[offset])
		end
	else
		return data
	end
	return table.concat(lines, "\n") .. "\n"
end

return M
