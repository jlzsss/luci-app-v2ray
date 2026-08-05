-- Copyright 2019-2020 Xingwang Liao <kuoruan@gmail.com>
-- Licensed to the public under the MIT License.

local uci = require "luci.model.uci".cursor()
local util = require "luci.util"

local m, s1, s2, o

local dns_keys, dns_table = {}, {}

uci:foreach("v2ray", "dns_server", function(s)
	if s.alias then
		local key = s[".name"]
		util.append(dns_keys, key)
		dns_table[key] = s.alias
	end
end)

m = Map("v2ray", "%s - %s" % { translate("V2Ray"), translate("DNS") },
	translatef("Details: %s", "<a href=\"https://www.v2ray.com/en/configuration/dns.html#dnsobject\" target=\"_blank\">DnsObject</a>"))

s1 = m:section(NamedSection, "main_dns", "dns")
s1.anonymous = true
s1.addremove = false

o = s1:option(Flag, "enabled", translate("Enabled"))
o.rmempty = false

o = s1:option(Value, "tag", translate("Tag"))

o = s1:option(Value, "client_ip", translate("Client IP"),
	"<a href=\"https://icanhazip.com\" target=\"_blank\">%s</a>" % translate("Get my public IP address"))
o.datatype = "ipaddr"

o = s1:option(ListValue, "query_strategy", translate("Query strategy"),
	translate("Default query strategy for DNS resolution."))
o:value("", translate("Default"))
o:value("UseIP")
o:value("UseIPv4")
o:value("UseIPv6")

o = s1:option(Flag, "disable_cache", translate("Disable cache"),
	translate("Disable DNS cache."))

o = s1:option(Flag, "disable_fallback", translate("Disable fallback"),
	translate("Disable DNS fallback."))

o = s1:option(Flag, "disable_fallback_if_match", translate("Disable fallback if match"),
	translate("Disable DNS fallback if query matches."))

o = s1:option(DynamicList, "hosts", translate("Hosts"),
	translatef("A list of static addresses, format: <code>domain|address</code>. eg: %s", "google.com|127.0.0.1"))

o = s1:option(MultiValue, "servers", translate("DNS Servers"), translate("Select DNS servers to use"))
o.template = "v2ray/multiselect"
for _, v in ipairs(dns_keys) do
	o:value(v, dns_table[v])
end

s2 = m:section(TypedSection, "dns_server", translate("DNS server"), translate("Add DNS servers here"))
s2.anonymous = true
s2.addremove = true

o = s2:option(Value, "alias", translate("Alias"), translate("Any custom string"))
o.rmempty = false

o = s2:option(Value, "address", translate("Address"))

o = s2:option(Value, "port", translate("Port"))
o.datatype = "port"
o.placeholder = "53"

o = s2:option(DynamicList, "domains", translate("Domains"))

o = s2:option(DynamicList, "expect_ips", translate("Expect IPs"),
	translate("Expected IP addresses for DNS resolution results."))

o = s2:option(Flag, "skip_fallback", translate("Skip fallback"),
	translate("Skip DNS fallback for this server."))

return m
