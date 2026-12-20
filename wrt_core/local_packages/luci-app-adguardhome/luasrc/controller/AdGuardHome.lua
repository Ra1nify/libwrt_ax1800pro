module("luci.controller.AdGuardHome",package.seeall)
local fs=require"nixio.fs"
local http=require"luci.http"
local sys=require"luci.sys"
local util=require"luci.util"
local uci=require"luci.model.uci".cursor()
function index()
-- Pages are declared in root/usr/share/luci/menu.d/luci-app-adguardhome.json
-- (JS views under htdocs/luci-static/resources/view/adguardhome/).  This
-- controller only provides the data endpoints those views call.
entry({"admin","services","AdGuardHome","status"},call("act_status")).leaf=true
entry({"admin", "services", "AdGuardHome", "check"}, call("check_update"))
entry({"admin", "services", "AdGuardHome", "doupdate"}, call("do_update"))
entry({"admin", "services", "AdGuardHome", "getlog"}, call("get_log"))
entry({"admin", "services", "AdGuardHome", "dodellog"}, call("do_dellog"))
entry({"admin", "services", "AdGuardHome", "reloadconfig"}, call("reload_config"))
entry({"admin", "services", "AdGuardHome", "gettemplateconfig"}, call("get_template_config"))
entry({"admin", "services", "AdGuardHome", "export_config"}, call("export_config"))
entry({"admin", "services", "AdGuardHome", "import_apply"}, call("import_apply"))
entry({"admin", "services", "AdGuardHome", "import_cancel"}, call("import_cancel"))
entry({"admin", "services", "AdGuardHome", "import_upload"}, call("import_upload"))
entry({"admin", "services", "AdGuardHome", "import_preview"}, call("import_preview"))
entry({"admin", "services", "AdGuardHome", "test_mirror"}, call("test_mirror"))
entry({"admin", "services", "AdGuardHome", "test_mirror_speed"}, call("test_mirror_speed"))
entry({"admin", "services", "AdGuardHome", "mirror_status"}, call("mirror_status"))
entry({"admin", "services", "AdGuardHome", "mirror_speed_result"}, call("mirror_speed_result"))
entry({"admin", "services", "AdGuardHome", "save_config"}, call("save_config"))
entry({"admin", "services", "AdGuardHome", "apply_name_visibility"}, call("apply_name_visibility"))
end 

local function reply_file(path, content_type, disposition)
	http.prepare_content(content_type)
	if disposition then http.header("Content-Disposition", disposition) end
	local f = io.open(path, "rb")
	if f then
		while true do
			local chunk = f:read(32768)
			if not chunk then break end
			http.write(chunk)
		end
		f:close()
	end
end

local function update_running()
	local pid = (fs.readfile("/tmp/AdGuardHome_update.lock/pid") or ""):match("%d+")
	if not pid then return false end
	return luci.sys.call("kill -0 " .. pid .. " 2>/dev/null") == 0
end

function get_template_config()
	local configpath = uci:get("AdGuardHome","AdGuardHome","configpath") or "/etc/AdGuardHome.yaml"
	http.prepare_content("text/plain; charset=utf-8")

	-- AdGuard Home itself is the single source of truth: prefer the active
	-- configuration and fall back to a minimal skeleton that the core fills
	-- with its own defaults on the next start.
	if fs.access(configpath) then
		http.write(fs.readfile(configpath) or "")
	else
		http.write(require("luci.adguardhome_defaults"))
	end
end



function export_config()
	local stamp = os.date("%Y%m%d-%H%M%S")
	local archive = "/tmp/AdGuardHome_export.tar.gz"
	if sys.call("/usr/share/AdGuardHome/export_config.sh "..archive.." >/dev/null 2>&1") ~= 0 or not fs.access(archive) then
		http.status(500, "Internal Server Error")
		http.prepare_content("text/plain; charset=utf-8")
		http.write("Failed to create the configuration archive")
		return
	end
	reply_file(archive, "application/gzip", 'attachment; filename="adguardhome-luci-'..stamp..'.tar.gz"')
	os.remove(archive)
end

function import_apply()
	local out = sys.exec("/usr/share/AdGuardHome/import_config.sh --apply 2>&1")
	http.prepare_content("text/plain; charset=utf-8")
	http.write(out)
end

function import_cancel()
	local out = sys.exec("/usr/share/AdGuardHome/import_config.sh --cancel 2>&1")
	http.prepare_content("text/plain; charset=utf-8")
	http.write(out)
end

local yaml_edit=require"luci.yaml_edit"

-- Read a scalar option from the active core YAML (single source of truth).
local function read_dns_option(path, name)
	if not path or not fs.access(path) then return nil end
	return yaml_edit.read_dns_option(fs.readfile(path) or "", name)
end

function reload_config()
	fs.remove("/tmp/AdGuardHometmpconfig.yaml")
	http.prepare_content("application/json")
	http.write("{}")
end
function act_status()
	local e = {}
	local binpath = uci:get("AdGuardHome","AdGuardHome","binpath") or "/usr/bin/AdGuardHome/AdGuardHome"
	local configpath = uci:get("AdGuardHome","AdGuardHome","configpath") or "/etc/AdGuardHome.yaml"
	e.running = luci.sys.call("pgrep -f "..util.shellquote(binpath).." >/dev/null 2>&1") == 0
	e.redirect = (fs.readfile("/var/run/AdG_redir") == "1")

	-- Core availability mirrors the freeze logic of the settings page.
	-- The version probe is cached by binary mtime so polling stays cheap.
	local version = nil
	local binmtime = fs.stat(binpath, "mtime")
	local cachefile = "/tmp/AdGuardHome_version_cache"
	if binmtime then
		local cached = fs.readfile(cachefile)
		if cached and cached:match("^" .. binmtime .. "\n") then
			version = cached:match("\n([^\n]+)")
		end
	end
	if not version and fs.access(binpath) then
		local out = luci.sys.exec(util.shellquote(binpath).." --version 2>/dev/null") or ""
		version = out:match("v?[0-9]+[.][%w%.%-]+")
		if version and binmtime then
			fs.writefile(cachefile, binmtime .. "\n" .. version .. "\n")
		end
	end
	e.core_ok = version ~= nil
	e.version = version or ""
	e.httpport = uci:get("AdGuardHome","AdGuardHome","httpport") or "3000"

	local logfile = uci:get("AdGuardHome","AdGuardHome","logfile") or ""
	e.has_log = logfile ~= ""
	e.timereplace = logfile ~= "" and logfile ~= "syslog"

	-- Effective redirect-style mode derived from work_mode (with legacy
	-- enabled+redirect fallback before the first migration ran).
	local work_mode = uci:get("AdGuardHome","AdGuardHome","work_mode")
	if not work_mode or work_mode == "" then
		if (uci:get("AdGuardHome","AdGuardHome","enabled") or "0") ~= "1" then
			work_mode = "off"
		else
			local legacy = uci:get("AdGuardHome","AdGuardHome","redirect") or "none"
			if legacy == "redirect" or legacy == "dnsmasq-upstream" or legacy == "exchange" then
				work_mode = legacy == "dnsmasq-upstream" and "upstream" or legacy
			else
				work_mode = "standalone"
			end
		end
	end
	e.work_mode = work_mode
	if work_mode == "redirect" then
		e.mode = "redirect"
	elseif work_mode == "upstream" then
		e.mode = "dnsmasq-upstream"
	elseif work_mode == "exchange" then
		e.mode = "exchange"
	else
		e.mode = "none"
	end

	if e.mode == "exchange" then
		-- Exchange is applied once the core owns port 53 and dnsmasq has
		-- moved off it. The AdG_redir flag only records the moment of
		-- swapping, so verify the ports directly.
		local dnsmasq_port = tostring(uci:get("dhcp", "@dnsmasq[0]", "port") or "53")
		e.redirect = (dnsmasq_port ~= "53" and read_dns_option(configpath, "port") == "53")
	end

	-- Failure reason for the status table (empty when everything works).
	e.failure = ""
	e.failure_detail = ""
	if not e.core_ok then
		if not fs.access(binpath) then
			e.failure, e.failure_detail = "core-missing", binpath
		else
			e.failure, e.failure_detail = "core-unusable", binpath
		end
	elseif not e.running then
		local ipset_file = read_dns_option(configpath, "ipset_file") or ""
		if not fs.access(configpath) then
			e.failure, e.failure_detail = "config-missing", configpath
		elseif ipset_file ~= "" and not fs.access(ipset_file) then
			e.failure, e.failure_detail = "ipset-missing", ipset_file
		else
			local out = luci.sys.exec("ubus call service list '{\"name\":\"AdGuardHome\"}' 2>/dev/null") or ""
			local code = out:match('"exit_code"%s*:%s*(%d+)') or ""
			e.failure, e.failure_detail = "service-not-running", code
		end
	elseif (e.mode == "redirect" or e.mode == "dnsmasq-upstream" or e.mode == "exchange") and not e.redirect then
		e.failure, e.failure_detail = "redirect-not-applied", e.mode
	end

	-- Web UI readiness probe (cached for 10 seconds).
	e.web_ok = false
	e.web_code = ""
	if e.running then
		local port = tonumber(e.httpport) or 3000
		local now = os.time()
		local cachefile = "/tmp/AdGuardHome_web_probe"
		local cached = fs.readfile(cachefile) or ""
		local ctime, cok, ccode = cached:match("^(%d+) (%d) (%S*)")
		if ctime and now - tonumber(ctime) < 10 then
			e.web_ok = cok == "1"
			e.web_code = ccode or ""
		else
			local code = (luci.sys.exec("curl -s -o /dev/null -w '%{http_code}' --max-time 2 http://127.0.0.1:"..port.."/ 2>/dev/null") or ""):gsub("%s+", "")
			e.web_code = code
			e.web_ok = code == "200" or code == "301" or code == "302" or code == "303"
			fs.writefile(cachefile, now.." "..(e.web_ok and "1" or "0").." "..code)
		end
	end

	-- Recent log lines help diagnose a stopped service from the status area.
	e.log_tail = ""
	if not e.running and logfile ~= "" and logfile ~= "syslog" and fs.access(logfile) then
		local lines = {}
		for line in io.lines(logfile) do
			lines[#lines + 1] = line
			if #lines > 5 then table.remove(lines, 1) end
		end
		e.log_tail = table.concat(lines, "\n")
	end

	http.prepare_content("application/json")
	http.write_json(e)
end
function do_update()
	local arg
	if luci.http.formvalue("force") == "1" then
		arg="force"
	else
		arg=""
	end
	if update_running() then
		if arg=="force" then
			local pid = (fs.readfile("/tmp/AdGuardHome_update.lock/pid") or ""):match("%d+")
			luci.sys.exec("kill "..(pid or "").." 2>/dev/null; sleep 1; sh /usr/share/AdGuardHome/update_core.sh "..arg.." >/tmp/AdGuardHome_update.log 2>&1 &")
		end
	else
		luci.sys.exec("sh /usr/share/AdGuardHome/update_core.sh "..arg.." >/tmp/AdGuardHome_update.log 2>&1 &")
	end
	http.prepare_content("application/json")
	http.write("{}")
end
function get_log()
	http.prepare_content("application/json")
	local logfile=uci:get("AdGuardHome","AdGuardHome","logfile")
	if (logfile==nil) then
		http.write_json({ pos = 0, content = "" })
		return
	elseif (logfile=="syslog") then
		if not fs.access("/var/run/AdG_syslog") then
			luci.sys.exec("(/usr/share/AdGuardHome/getsyslog.sh &); sleep 1;")
		end
		logfile="/tmp/AdGuardHome.log"
		fs.writefile("/var/run/AdG_syslog","1")
	elseif not fs.access(logfile) then
		http.write_json({ pos = 0, content = "" })
		return
	end
	-- support client-managed position via ?pos=
	local pos = tonumber(luci.http.formvalue("pos")) or 0
	local f = io.open(logfile, "r")
	local content = ""
	local newpos = pos
	if f then
		f:seek("set", pos)
		content = f:read(1048576) or ""
		newpos = f:seek()
		f:close()
	end
	http.write_json({ pos = newpos, content = content })
end
function do_dellog()
	local logfile=uci:get("AdGuardHome","AdGuardHome","logfile")
	fs.writefile(logfile,"")
	http.prepare_content("application/json")
	http.write("{}")
end
function check_update()
	-- Now supports client-managed position: accepts `pos` param and returns JSON
	local pos = tonumber(luci.http.formvalue("pos")) or 0
	local fpath = "/tmp/AdGuardHome_update.log"
	local content = ""
	local newpos = pos
	if fs.access(fpath) then
		local f = io.open(fpath, "r")
		if f then
			f:seek("set", pos)
			content = f:read(1048576) or ""
			newpos = f:seek()
			f:close()
		end
	end

	local running = update_running()
	local status
	if running then
		status = "running"
	elseif fs.access("/var/run/AdG_update_error") then
		status = "failed"
	else
		status = "succeeded"
	end

	http.prepare_content("application/json")
	http.write_json({ pos = newpos, content = content, status = status })
end

local function command_running(pattern)
	return luci.sys.call("pgrep -f '"..pattern.."' >/dev/null 2>&1") == 0
end

local function reply_json(data)
	http.prepare_content("application/json")
	http.write_json(data)
end


function test_mirror()
	if command_running("/usr/share/AdGuardHome/test_mirror.sh") then
		reply_json({ started = false, already = true })
		return
	end
	local hosts = {}
	for _, mirror in ipairs(require"luci.mirrors") do
		hosts[#hosts + 1] = mirror.host
	end
	sys.exec("/usr/share/AdGuardHome/test_mirror.sh "..table.concat(hosts, " ").." >/dev/null 2>&1 &")
	reply_json({ started = true })
end

function test_mirror_speed()
	local mirror = (luci.http.formvalue("mirror") or ""):gsub("[^A-Za-z0-9.-]", "")
	if command_running("/usr/share/AdGuardHome/test_mirror_speed.sh") then
		reply_json({ started = false, already = true })
		return
	end
	sys.exec("/usr/share/AdGuardHome/test_mirror_speed.sh '"..mirror.."' >/dev/null 2>&1 &")
	reply_json({ started = true })
end

function mirror_status()
	local result = {}
	local f = io.open("/tmp/AdGuardHome_mirror_latency", "r")
	if f then
		for line in f:lines() do
			local host, ms, status = line:match("^(%S+)%s+(%S+)%s+(%S+)")
			if host then result[host] = { ms = ms, status = status } end
		end
		f:close()
	end
	reply_json(result)
end


function mirror_speed_result()
	reply_file("/tmp/AdGuardHome_mirror_speed", "text/plain; charset=utf-8")
end



-- Validate a candidate YAML with the core and atomically replace the
-- active configuration.  Returns true, or false plus an error string.
local function write_validated_yaml(content)
	local configpath = uci:get("AdGuardHome","AdGuardHome","configpath") or "/etc/AdGuardHome.yaml"
	local binpath = uci:get("AdGuardHome","AdGuardHome","binpath") or "/usr/bin/AdGuardHome/AdGuardHome"
	local workdir = uci:get("AdGuardHome","AdGuardHome","workdir") or "/usr/bin/AdGuardHome"
	content = content:gsub("\r\n", "\n")

	-- The core owns the YAML: without a runnable binary nothing is written.
	local core_ok = false
	if fs.access(binpath) then
		core_ok = luci.sys.call("test -x "..util.shellquote(binpath).." && "..util.shellquote(binpath).." --version >/dev/null 2>&1") == 0
	end
	if not core_ok then
		return false, "core-unavailable"
	end

	local candidate = "/tmp/AdGuardHome_candidate.yaml"
	if not fs.writefile(candidate, content) then
		return false, "write-failed"
	end
	local code = luci.sys.call(util.shellquote(binpath).." --check-config -c "..util.shellquote(candidate).." -w "..util.shellquote(workdir).." >/tmp/AdGuardHome_check.log 2>&1")
	if code ~= 0 then
		local err = fs.readfile("/tmp/AdGuardHome_check.log") or ""
		fs.remove(candidate)
		return false, err
	end

	local tmp = configpath..".tmp"
	local mode = fs.stat(configpath, "mode")
	local ok = fs.writefile(tmp, content)
	if ok and mode then fs.chmod(tmp, mode % 4096) end
	if ok then ok = fs.rename(tmp, configpath) end
	fs.remove(candidate)
	return ok == true, ok and "" or "write-failed"
end

function save_config()
	local ok, err = write_validated_yaml(luci.http.formvalue("content") or "")
	reply_json({ ok = ok, error = err })
end

-- One-click device-name visibility setup: point the core's private reverse
-- DNS at dnsmasq, enable expand-hosts, ensure a loopback persistent client
-- exists, and turn on the IPv6 neighbor sync.  Later port drift is healed
-- by the service preflight (see init.d sync_local_ptr).
function apply_name_visibility()
	local configpath = uci:get("AdGuardHome","AdGuardHome","configpath") or "/etc/AdGuardHome.yaml"
	local data = fs.readfile(configpath)
	if not data then
		reply_json({ ok = false, error = "config-missing" })
		return
	end

	local domain = uci:get("dhcp","@dnsmasq[0]","domain") or "lan"
	local hostname = uci:get("system","@system[0]","hostname") or "router"
	local client_name = hostname:match("%.") and hostname or (hostname .. "." .. domain)
	local lan_raw = uci:get("network","lan","ipaddr") or ""
	if type(lan_raw) == "table" then lan_raw = lan_raw[1] or "" end
	local lan_ip = tostring(lan_raw):match("^(%S+)") or ""
	local port = uci:get("dhcp","@dnsmasq[0]","port") or "53"
	if not port:match("^%d+$") then port = "53" end
	local entry = "127.0.0.1:" .. port

	local newdata = yaml_edit.with_loopback_ptr(data, entry, lan_ip)
	newdata = yaml_edit.ensure_loopback_client(newdata, client_name)
	local changed = newdata ~= data
	if changed then
		local ok, err = write_validated_yaml(newdata)
		if not ok then
			reply_json({ ok = false, error = err })
			return
		end
	end

	local expand_changed = false
	if (uci:get("dhcp","@dnsmasq[0]","expandhosts") or "") ~= "1" then
		uci:set("dhcp","@dnsmasq[0]","expandhosts","1")
		uci:commit("dhcp")
		expand_changed = true
		sys.exec("/etc/init.d/dnsmasq reload >/dev/null 2>&1")
	end

	uci:set("AdGuardHome","AdGuardHome","sync_hosts6","1")
	uci:set("AdGuardHome","AdGuardHome","name_visibility","1")
	uci:commit("AdGuardHome")

	sys.exec("/usr/share/AdGuardHome/sync_hosts6.sh >/dev/null 2>&1")
	if changed then
		sys.exec("/etc/init.d/AdGuardHome reload >/dev/null 2>&1 &")
	end

	reply_json({
		ok = true,
		changed = changed,
		expand_changed = expand_changed,
		client_name = client_name,
		ptr = entry,
	})
end

function import_preview()
	reply_file("/tmp/AdGuardHome_import/preview.txt", "text/plain; charset=utf-8")
end

function import_upload()
	-- The JS view posts the archive as a Base64 form field; decode it here so
	-- no raw binary body handling is needed.
	local data = luci.http.formvalue("data") or ""
	if data == "" then
		reply_json({ ok = false, output = "empty upload" })
		return
	end
	local binary = require"luci.base64".decode(data)
	if not binary or binary == "" then
		reply_json({ ok = false, output = "base64 decode failed" })
		return
	end
	local archive = "/tmp/AdGuardHome_import_upload_"..os.time()..".tar.gz"
	if not fs.writefile(archive, binary) then
		reply_json({ ok = false, output = "cannot store upload" })
		return
	end
	local out = sys.exec("/usr/share/AdGuardHome/import_config.sh --stage '"..archive.."' 2>&1")
	reply_json({ ok = true, output = out })
end
