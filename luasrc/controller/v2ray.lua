-- Copyright 2019-2020 Xingwang Liao <kuoruan@gmail.com>
-- Licensed to the public under the MIT License.

local http = require "luci.http"
local sys = require "luci.sys"
local fs = require "nixio.fs"

-- Self-heal /etc/config/v2ray when it is empty, zero-filled or has lost its
-- "main" section. A power loss while a flash write was in progress can leave
-- the file full of NUL bytes; libuci then fails to parse it, LuCI renders no
-- configuration at all and the service loads no section. Restore the pristine
-- copy from the read-only rootfs (or a minimal default) so the web UI works.
local MINIMAL_CONFIG = [[
config v2ray 'main'
	option enabled '0'
	option core_type 'v2ray'
	option firewall_backend 'auto'

config dns 'main_dns'
	option enabled '0'

config routing 'main_routing'
	option enabled '0'

config policy 'main_policy'
	option enabled '0'

config reverse 'main_reverse'
	option enabled '0'

config transparent_proxy 'main_transparent_proxy'
	option redirect_port ''
]]

local function repair_config_file()
	local dst = "/etc/config/v2ray"
	local data = fs.readfile(dst)

	local unreadable = not data or #data == 0 or data:find("\0", 1, true)
	if not unreadable then
		local dump = sys.exec("uci -q show v2ray 2>/dev/null") or ""
		if dump:find("v2ray.main=", 1, true) then
			return
		end
		if dump ~= "" then
			-- The file still parses, only the anchor section is gone: keep
			-- the existing configuration (servers, subscriptions) intact.
			sys.exec("uci -q set v2ray.main=v2ray; " ..
				"uci -q set v2ray.main.enabled=0; " ..
				"uci -q commit v2ray")
			return
		end
	end

	-- Keep the broken file around for post-mortem analysis.
	if data and #data > 0 then
		fs.writefile("/tmp/v2ray.config.corrupt", data)
	end

	local replacement = fs.readfile("/rom/etc/config/v2ray")
	if not replacement or #replacement == 0 or replacement:find("\0", 1, true) then
		replacement = MINIMAL_CONFIG
	end

	local tmp = "/etc/config/.v2ray.repair"
	if not (fs.writefile(tmp, replacement) and fs.rename(tmp, dst)) then
		fs.writefile(dst, replacement)
		fs.unlink(tmp)
	end
end

repair_config_file()

local uci = require "luci.model.uci".cursor()
local v2ray = require "luci.model.v2ray"
local i18n = require "luci.i18n"
local util = require "luci.util"

module("luci.controller.v2ray", package.seeall)

function index()
	if not fs.access("/etc/config/v2ray") then
		return
	end

	entry({"admin", "services", "v2ray"},
		firstchild(), _("V2Ray")).dependent = false

	entry({"admin", "services", "v2ray", "global"},
		cbi("v2ray/main"), _("Global Settings"), 1)

	entry({"admin", "services", "v2ray", "inbounds"},
		arcombine(cbi("v2ray/inbound-list"), cbi("v2ray/inbound-detail")),
		_("Inbound"), 2).leaf = true

	entry({"admin", "services", "v2ray", "outbounds"},
		arcombine(cbi("v2ray/outbound-list"), cbi("v2ray/outbound-detail")),
		_("Outbound"), 3).leaf = true

	entry({"admin", "services", "v2ray", "subscription"},
		arcombine(cbi("v2ray/subscription-list"), cbi("v2ray/subscription-detail")),
		_("Subscription"), 4).leaf = true

	entry({"admin", "services", "v2ray", "dns"},
		cbi("v2ray/dns"), _("DNS"), 5)

	entry({"admin", "services", "v2ray", "routing"},
		arcombine(cbi("v2ray/routing"), cbi("v2ray/routing-rule-detail")),
		_("Routing"), 6)

	entry({"admin", "services", "v2ray", "policy"},
		arcombine(cbi("v2ray/policy"), cbi("v2ray/policy-level-detail")),
		_("Policy"), 7)

	entry({"admin", "services", "v2ray", "reverse"},
		cbi("v2ray/reverse"), _("Reverse"), 8)

	entry({"admin", "services", "v2ray", "transparent-proxy"},
		cbi("v2ray/transparent-proxy"), _("Transparent Proxy"), 9)

	entry({"admin", "services", "v2ray", "about"},
		form("v2ray/about"), _("About"), 10)

	entry({"admin", "services", "v2ray", "routing", "rules"},
		cbi("v2ray/routing-rule-detail")).leaf = true

	entry({"admin", "services", "v2ray", "policy", "levels"},
		cbi("v2ray/policy-level-detail")).leaf = true

	entry({"admin", "services", "v2ray", "status"}, call("action_status"))

	entry({"admin", "services", "v2ray", "version"}, call("action_version"))

	entry({"admin", "services", "v2ray", "list-status"},
		call("list_status")).leaf = true

	entry({"admin", "services", "v2ray", "list-update"}, call("list_update"))

	entry({"admin", "services", "v2ray", "import-outbound"}, call("import_outbound"))

	entry({"admin", "services", "v2ray", "subscribe-update"}, call("subscribe_update"))

	entry({"admin", "services", "v2ray", "subscribe-status"}, call("subscribe_status"))

	entry({"admin", "services", "v2ray", "subscribe-delete-nodes"}, call("subscribe_delete_nodes"))
end

function action_status()
	local running = false

	-- Method 1: Query procd via ubus (most reliable on OpenWrt)
	local service_data = util.ubus("service", "list", { name = "v2ray" })
	if service_data and service_data["v2ray"] then
		local instances = service_data["v2ray"]["instances"]
		if instances then
			for _, inst in pairs(instances) do
				if inst["running"] == true then
					running = true
					break
				end
			end
		end
	end

	-- Method 2: Fallback - check process directly via pgrep
	if not running then
		local file = uci:get("v2ray", "main", "v2ray_file") or ""
		if file ~= "" then
			local file_name = fs.basename(file)
			running = sys.call("pgrep -x %s >/dev/null 2>&1" % file_name) == 0
		end
	end

	-- Method 3: Fallback - check PID file (legacy)
	if not running then
		local pid = util.trim(fs.readfile("/var/run/v2ray.main.pid") or "")
		if pid ~= "" then
			local cmdline = fs.readfile("/proc/%s/cmdline" % pid) or ""
			running = (cmdline ~= "")
		end
	end

	http.prepare_content("application/json")
	http.write_json({
		running = running
	})
end

function action_version()
	local file = uci:get("v2ray", "main", "v2ray_file") or ""

	local info

	if file == "" or not fs.stat(file) then
		info = {
			valid = false,
			message = i18n.translate("Invalid V2Ray file")
		}
	else
		if not fs.access(file, "rwx", "rx", "rx") then
			fs.chmod(file, 755)
		end

		local version = util.trim(sys.exec("%s version 2>/dev/null | head -n1" % file))

		if version ~= "" then
			info = {
				valid = true,
				version = version
			}
		else
			info = {
				valid = false,
				message = i18n.translate("Can't get V2Ray version")
			}
		end
	end

	http.prepare_content("application/json")
	http.write_json(info)
end

function list_status(type)
	if type == "chnroute" then
		http.prepare_content("application/json")
		http.write_json(v2ray.get_routelist_status())
	elseif type == "gfwlist" then
		http.prepare_content("application/json")
		http.write_json(v2ray.get_gfwlist_status())
	else
		http.status(500, "Bad address")
	end
end

function list_update()
	local type = http.formvalue("type")

	if type == "chnroute" then
		local chnroute_result, chnroute6_result = v2ray.generate_routelist()
		http.prepare_content("application/json")
		http.write_json({
			chnroute = chnroute_result,
			chnroute6 = chnroute6_result
		})
	elseif type == "gfwlist" then
		local result = v2ray.generate_gfwlist()
		http.prepare_content("application/json")
		http.write_json({
			gfwlist = result
		})
	else
		http.status(500, "Bad address")
	end
end

function import_outbound()
	local link = http.formvalue("link")

	local objs = v2ray.parse_vmess_links(link or "")

	if not objs or #objs == 0 then
		http.prepare_content("application/json")
		http.write_json({
			success = false,
			message = i18n.translate("Invalid link")
		})
		return
	end

	for i=1, #objs do
		local obj = objs[i]
		if not obj or not next(obj) then
			http.prepare_content("application/json")
			http.write_json({
				success = false,
				message = i18n.translate("Invalid link")
			})
			return
		end
	end

	local outbounds = uci:get_list("v2ray", "main", "outbounds") or {}
	local added_sections = {}

	for i=1, #objs do
		local obj = objs[i]
		local section_name = uci:add("v2ray", "outbound")

		if not section_name then
			http.prepare_content("application/json")
			http.write_json({
				success = false,
				message = i18n.translate("Failed to create new section")
			})
			return
		end

		local address = obj["add"] or "0.0.0.0"
		local port = obj["port"] or "0"
		local alias = obj["ps"] or string.format("%s:%s", address, port)
		local protocol = obj["protocol"] or "vmess"

		uci:set("v2ray", section_name, "alias", alias)
		uci:set("v2ray", section_name, "protocol", protocol)

		if protocol == "vmess" then
			import_vmess_outbound(section_name, obj)
		elseif protocol == "vless" then
			import_vless_outbound(section_name, obj)
		elseif protocol == "trojan" then
			import_trojan_outbound(section_name, obj)
		elseif protocol == "shadowsocks" then
			import_shadowsocks_outbound(section_name, obj)
		end

		table.insert(added_sections, section_name)
	end

	for _, sid in ipairs(added_sections) do
		local found = false
		for _, v in ipairs(outbounds) do
			if v == sid then
				found = true
				break
			end
		end
		if not found then
			table.insert(outbounds, sid)
		end
	end
	uci:set_list("v2ray", "main", "outbounds", outbounds)

	local success = uci:save("v2ray")

	if not success then
		http.prepare_content("application/json")
		http.write_json({
			success = false,
			message = i18n.translate("Failed to save section")
		})
		return
	end

	http.prepare_content("application/json")
	http.write_json({
		success = true
	})
end

function import_vmess_outbound(section_name, obj)
	local tls = obj["tls"] or ""
	uci:set("v2ray", section_name, "s_vmess_address", obj["add"] or "0.0.0.0")
	uci:set("v2ray", section_name, "s_vmess_port", obj["port"] or "0")
	uci:set("v2ray", section_name, "s_vmess_user_id", obj["id"] or "")
	uci:set("v2ray", section_name, "s_vmess_user_alter_id", obj["aid"] or "0")
	uci:set("v2ray", section_name, "s_vmess_user_security", "auto")
	uci:set("v2ray", section_name, "ss_security", tls)

	-- Keep the explicit SNI from the link; apply_network_settings() will
	-- only fall back to Host when this is empty.
	if tls == "tls" and obj["sni"] and obj["sni"] ~= "" then
		uci:set("v2ray", section_name, "ss_tls_server_name", obj["sni"])
	end

	local network = obj["net"] or ""
	local header_type = obj["type"] or ""
	local path = obj["path"] or ""
	local hosts = {}

	for h in string.gmatch(obj["host"] or "", "([^,%s]+),?") do
		hosts[#hosts+1] = h
	end

	apply_network_settings(section_name, network, header_type, path, hosts, tls)
end

function import_vless_outbound(section_name, obj)
	local security = obj["tls"] or obj["security"] or ""
	uci:set("v2ray", section_name, "s_vless_address", obj["add"] or "0.0.0.0")
	uci:set("v2ray", section_name, "s_vless_port", obj["port"] or "0")
	uci:set("v2ray", section_name, "s_vless_user_id", obj["id"] or "")
	uci:set("v2ray", section_name, "s_vless_user_security", "auto")

	if obj["flow"] and obj["flow"] ~= "" then
		uci:set("v2ray", section_name, "s_vless_flow", obj["flow"])
	end

	if security == "tls" then
		uci:set("v2ray", section_name, "ss_security", "tls")
	elseif security == "reality" then
		uci:set("v2ray", section_name, "ss_security", "reality")
	end

	if obj["sni"] and obj["sni"] ~= "" then
		uci:set("v2ray", section_name, "ss_tls_server_name", obj["sni"])
	end

	if obj["fp"] and obj["fp"] ~= "" then
		uci:set("v2ray", section_name, "ss_tls_fingerprint", obj["fp"])
		uci:set("v2ray", section_name, "ss_reality_fingerprint", obj["fp"])
	end

	-- REALITY specific parameters
	if obj["publicKey"] and obj["publicKey"] ~= "" then
		uci:set("v2ray", section_name, "ss_reality_public_key", obj["publicKey"])
	end
	if obj["shortId"] and obj["shortId"] ~= "" then
		uci:set("v2ray", section_name, "ss_reality_short_id", obj["shortId"])
	end
	if obj["spiderX"] and obj["spiderX"] ~= "" then
		uci:set("v2ray", section_name, "ss_reality_spider_x", obj["spiderX"])
	end
	if obj["sni"] and obj["sni"] ~= "" and security == "reality" then
		uci:set("v2ray", section_name, "ss_reality_server_name", obj["sni"])
	end

	local network = obj["net"] or "tcp"
	local path = obj["path"] or ""
	local hosts = {}
	if obj["host"] then
		for h in string.gmatch(obj["host"], "([^,%s]+),?") do
			hosts[#hosts+1] = h
		end
	end

	apply_network_settings(section_name, network, "", path, hosts, security)
end

function import_trojan_outbound(section_name, obj)
	uci:set("v2ray", section_name, "s_trojan_address", obj["add"] or "0.0.0.0")
	uci:set("v2ray", section_name, "s_trojan_port", obj["port"] or "0")
	uci:set("v2ray", section_name, "s_trojan_password", obj["password"] or "")
	uci:set("v2ray", section_name, "ss_security", "tls")
	
	if obj["sni"] then
		uci:set("v2ray", section_name, "ss_tls_server_name", obj["sni"])
	end
	
	if obj["allowInsecure"] == "1" or obj["allowInsecure"] == true then
		uci:set("v2ray", section_name, "ss_tls_allow_insecure", "1")
	end
	
	if obj["alpn"] then
		uci:set("v2ray", section_name, "ss_tls_alpn", obj["alpn"])
	end
	
	local network = obj["net"] or "tcp"
	local path = obj["path"] or ""
	local hosts = {}
	if obj["host"] then
		for h in string.gmatch(obj["host"], "([^,%s]+),?") do
			hosts[#hosts+1] = h
		end
	end
	
	apply_network_settings(section_name, network, "", path, hosts, "tls")
end

function import_shadowsocks_outbound(section_name, obj)
	uci:set("v2ray", section_name, "s_shadowsocks_address", obj["add"] or "0.0.0.0")
	uci:set("v2ray", section_name, "s_shadowsocks_port", obj["port"] or "0")
	uci:set("v2ray", section_name, "s_shadowsocks_password", obj["password"] or "")
	uci:set("v2ray", section_name, "s_shadowsocks_method", obj["method"] or "")
end

-- Use the Host fallback for the TLS server name only when the link did not
-- provide an explicit SNI: CDN nodes often use SNI != Host.
local function apply_tls_sni_fallback(section_name, hosts)
	if not hosts or not hosts[1] then
		return
	end

	local current = uci:get("v2ray", section_name, "ss_tls_server_name")
	if not current or current == "" then
		uci:set("v2ray", section_name, "ss_tls_server_name", hosts[1])
	end
end

function apply_network_settings(section_name, network, header_type, path, hosts, security)
	if network == "tcp" then
		uci:set("v2ray", section_name, "ss_network", "tcp")
		if header_type and header_type ~= "" then
			uci:set("v2ray", section_name, "ss_tcp_header_type", header_type)
			if header_type == "http" and next(hosts) then
				local host_header = string.format("Host=%s", hosts[1])
				uci:set_list("v2ray", section_name, "ss_tcp_header_request_headers", host_header)
			end
		end
		if security == "tls" then
			apply_tls_sni_fallback(section_name, hosts)
		end
	elseif network == "kcp" or network == "mkcp" then
		uci:set("v2ray", section_name, "ss_network", "kcp")
		if header_type then
			uci:set("v2ray", section_name, "ss_kcp_header_type", header_type)
		end
	elseif network == "ws" then
		uci:set("v2ray", section_name, "ss_network", "ws")
		if path and path ~= "" then
			uci:set("v2ray", section_name, "ss_websocket_path", path)
		end
		if next(hosts) then
			local host_header = string.format("Host=%s", hosts[1])
			uci:set_list("v2ray", section_name, "ss_websocket_headers", host_header)
		end
		if security == "tls" then
			apply_tls_sni_fallback(section_name, hosts)
		end
	elseif network == "http" or network == "h2" then
		uci:set("v2ray", section_name, "ss_network", "http")
		if path and path ~= "" then
			uci:set("v2ray", section_name, "ss_http_path", path)
		end
		if next(hosts) then
			uci:set_list("v2ray", section_name, "ss_http_host", hosts)
			if security == "tls" then
				apply_tls_sni_fallback(section_name, hosts)
			end
		end
	elseif network == "grpc" then
		uci:set("v2ray", section_name, "ss_network", "grpc")
		if path and path ~= "" then
			uci:set("v2ray", section_name, "ss_grpc_service_name", path)
		end
	elseif network == "httpupgrade" then
		uci:set("v2ray", section_name, "ss_network", "httpupgrade")
		if path and path ~= "" then
			uci:set("v2ray", section_name, "ss_httpupgrade_path", path)
		end
		if next(hosts) then
			uci:set("v2ray", section_name, "ss_httpupgrade_host", hosts[1])
		end
	elseif network == "quic" then
		uci:set("v2ray", section_name, "ss_network", "quic")
		if header_type then
			uci:set("v2ray", section_name, "ss_quic_header_type", header_type)
		end
		if path then
			uci:set("v2ray", section_name, "ss_quic_key", path)
		end
		if next(hosts) then
			uci:set("v2ray", section_name, "ss_quic_security", hosts[1])
			if security == "tls" then
				apply_tls_sni_fallback(section_name, hosts)
			end
		end
	end
end

function subscribe_update()
	local section = http.formvalue("section") or ""
	local restart = http.formvalue("restart") or "0"

	local script = "/usr/lib/v2ray/subscription_update.sh"
	if not fs.access(script) then
		http.prepare_content("application/json")
		http.write_json({
			success = false,
			message = i18n.translate("Subscription update script not found")
		})
		return
	end

	if not fs.access(script, "rwx", "rx", "rx") then
		fs.chmod(script, 755)
	end

	local cmd
	if section == "" or section == "all" then
		cmd = string.format("%s update_all %s >/tmp/v2ray_subscribe.log 2>&1 &",
			util.shellquote(script), restart)
	else
		cmd = string.format("%s update %s %s >/tmp/v2ray_subscribe.log 2>&1 &",
			util.shellquote(script), util.shellquote(section), restart)
	end

	sys.call(cmd)

	http.prepare_content("application/json")
	http.write_json({
		success = true,
		message = i18n.translate("Subscription update started")
	})
end

function subscribe_status()
	local result = {}

	uci:foreach("v2ray", "subscribe_list", function(s)
		local sid = s[".name"]
		result[sid] = {
			remark = s["remark"] or "",
			enabled = s["enabled"] or "0",
			node_count = s["node_count"] or "0",
			last_update = s["last_update"] or "",
			status = s["status"] or ""
		}
	end)

	-- Check if update script is running
	local running = sys.call("pgrep -f subscription_update.sh >/dev/null 2>&1") == 0

	http.prepare_content("application/json")
	http.write_json({
		subscriptions = result,
		updating = running
	})
end

function subscribe_delete_nodes()
	local section = http.formvalue("section") or ""

	if section == "" then
		http.prepare_content("application/json")
		http.write_json({
			success = false,
			message = i18n.translate("Invalid subscription section")
		})
		return
	end

	local outbounds = uci:get_list("v2ray", "main", "outbounds") or {}
	local new_outbounds = {}
	local deleted = 0

	-- Find and delete outbound sections with matching subscribe_tag
	local to_delete = {}
	local deleted_tags = {}
	uci:foreach("v2ray", "outbound", function(s)
		-- When section is "all", match any node that has a subscribe_tag
		-- Otherwise, match nodes with the specific subscribe_tag
		if section == "all" then
			if s["subscribe_tag"] and s["subscribe_tag"] ~= "" then
				to_delete[#to_delete + 1] = s[".name"]
				-- Collect tags of deleted nodes for routing rule cleanup
				local node_tag = s["tag"]
				if not node_tag or node_tag == "" then
					node_tag = s[".name"]
				end
				deleted_tags[node_tag] = true
			end
		else
			if s["subscribe_tag"] == section then
				to_delete[#to_delete + 1] = s[".name"]
				-- Collect tags of deleted nodes for routing rule cleanup
				local node_tag = s["tag"]
				if not node_tag or node_tag == "" then
					node_tag = s[".name"]
				end
				deleted_tags[node_tag] = true
			end
		end
	end)

	-- Remove from outbounds list
	for _, sid in ipairs(outbounds) do
		local found = false
		for _, del in ipairs(to_delete) do
			if sid == del then
				found = true
				break
			end
		end
		if not found then
			new_outbounds[#new_outbounds + 1] = sid
		end
	end

	-- Delete sections
	for _, sid in ipairs(to_delete) do
		uci:delete("v2ray", sid)
		deleted = deleted + 1
	end

	uci:set_list("v2ray", "main", "outbounds", new_outbounds)

	-- Clean up routing rules that reference deleted tags
	if next(deleted_tags) then
		local rules_to_fix = {}
		uci:foreach("v2ray", "routing_rule", function(r)
			if r["outbound_tag"] and deleted_tags[r["outbound_tag"]] then
				table.insert(rules_to_fix, r[".name"])
			end
		end)

		-- For each affected routing rule, try to find a valid replacement
		-- Strategy: use first available outbound from remaining outbounds
		local fallback_tag = nil
		if #new_outbounds > 0 then
			-- Get the tag of the first remaining outbound
			local first_sid = new_outbounds[1]
			fallback_tag = uci:get("v2ray", first_sid, "tag")
			-- If no explicit tag, use the section name
			if not fallback_tag or fallback_tag == "" then
				fallback_tag = first_sid
			end
		end

		-- Update or remove affected routing rules
		for _, rule_name in ipairs(rules_to_fix) do
			if fallback_tag then
				-- Replace with fallback tag
				uci:set("v2ray", rule_name, "outbound_tag", fallback_tag)
			else
				-- No valid outbound available, disable the rule
				uci:delete("v2ray", rule_name, "outbound_tag")
			end
		end
	end

	-- Update node count
	if section ~= "all" then
		-- Guard: subscription entry may have been removed already
		if uci:get("v2ray", section) == "subscribe_list" then
			uci:set("v2ray", section, "node_count", "0")
			uci:set("v2ray", section, "status", "nodes_deleted")
		end
	else
		-- Delete all subscribed nodes
		uci:foreach("v2ray", "subscribe_list", function(s)
			uci:set("v2ray", s[".name"], "node_count", "0")
			uci:set("v2ray", s[".name"], "status", "nodes_deleted")
		end)
	end

	uci:save("v2ray")
	uci:commit("v2ray")

	http.prepare_content("application/json")
	http.write_json({
		success = true,
		deleted = deleted,
		message = string.format(i18n.translate("Deleted %d subscribed node(s)"), deleted)
	})
end
