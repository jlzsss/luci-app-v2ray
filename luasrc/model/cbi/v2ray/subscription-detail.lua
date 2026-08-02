-- Copyright 2019-2020 Xingwang Liao <kuoruan@gmail.com>
-- Licensed to the public under the MIT License.

local dsp = require "luci.dispatcher"
local http = require "luci.http"

local m, s, o

m = Map("v2ray", "%s - %s" % { translate("V2Ray"), translate("Subscription Detail") })
m.redirect = dsp.build_url("admin/services/v2ray/subscription")

if not arg[1] or not m:get(arg[1]) then
	http.redirect(m.redirect)
	return
end

s = m:section(NamedSection, arg[1], "subscribe_list")
s.addremove = false
s.dynamic = false

o = s:option(Flag, "enabled", translate("Enable"))
o.default = "1"
o.rmempty = false

o = s:option(Value, "remark", translate("Remarks"))
o.rmempty = false
o.validate = function(self, value, section)
	if not value or value == "" then
		return nil, translate("Remark cannot be empty")
	end
	return value
end

o = s:option(TextValue, "url", translate("Subscribe URL"))
o.rows = 5
o.rmempty = false
o.description = translate("Supports subscription links or multiple node links (one per line)")
o.validate = function(self, value)
	if not value or value == "" then
		return nil, translate("URL cannot be empty")
	end
	return value:gsub("%s+$", "")
end

o = s:option(ListValue, "user_agent", translate("User-Agent"))
o.description = translate("Custom User-Agent for subscription request. Leave empty to use global setting.")
o:value("", translate("Use Global Setting"))
o:value("v2rayN/9.99", "v2rayN")
o:value("clash.meta", "Clash.Meta")
o:value("Clash", "Clash")
o:value("curl", "Curl")
o:value("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36", "Chrome")
o.default = ""

o = s:option(ListValue, "filter_mode", translate("Filter Keyword Mode"))
o:value("5", translate("Use Global Setting"))
o:value("0", translate("Disable"))
o:value("1", translate("Discard List"))
o:value("2", translate("Keep List"))
o:value("3", translate("Discard List, But Keep List First"))
o:value("4", translate("Keep List, But Discard List First"))
o.default = "5"

o = s:option(DynamicList, "filter_discard_list", translate("Discard List"))
o.description = translate("Nodes containing these keywords will be discarded")
o:depends("filter_mode", "1")
o:depends("filter_mode", "3")
o:depends("filter_mode", "4")

o = s:option(DynamicList, "filter_keep_list", translate("Keep List"))
o.description = translate("Only nodes containing these keywords will be kept")
o:depends("filter_mode", "2")
o:depends("filter_mode", "3")
o:depends("filter_mode", "4")

o = s:option(ListValue, "update_week_mode", translate("Auto Update Mode"))
o:value("", translate("Disable"))
o:value("7", translate("Every day"))
o:value("1", translate("Every Monday"))
o:value("2", translate("Every Tuesday"))
o:value("3", translate("Every Wednesday"))
o:value("4", translate("Every Thursday"))
o:value("5", translate("Every Friday"))
o:value("6", translate("Every Saturday"))
o:value("0", translate("Every Sunday"))
o.default = ""

o = s:option(ListValue, "update_time_mode", translate("Update Time"))
for t = 0, 23 do
	o:value(t .. ":00")
end
o.default = "6:00"
o:depends("update_week_mode", "0")
o:depends("update_week_mode", "1")
o:depends("update_week_mode", "2")
o:depends("update_week_mode", "3")
o:depends("update_week_mode", "4")
o:depends("update_week_mode", "5")
o:depends("update_week_mode", "6")
o:depends("update_week_mode", "7")

o = s:option(Flag, "boot_update", translate("Update on Boot"))
o.description = translate("Update this subscription when system starts")
o.default = "0"

return m
