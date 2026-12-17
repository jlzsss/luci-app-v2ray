-- Copyright 2019-2020 Xingwang Liao <kuoruan@gmail.com>
-- Licensed to the public under the MIT License.

local dsp = require "luci.dispatcher"
local http = require "luci.http"
local uci = require "luci.model.uci".cursor()

-- Remove outbound nodes whose subscription no longer exists. Besides being a
-- safety net for the cascade delete below, this heals configurations where a
-- subscription was removed earlier (or by another tool / older version) and
-- left its imported nodes behind. Also drops dangling entries from
-- main.outbounds and repoints routing rules that referenced removed nodes.
local function cleanup_orphan_nodes()
	local subscriptions = {}

	uci:foreach("v2ray", "subscribe_list", function (s)
		subscriptions[s[".name"]] = true
	end)

	local to_delete = {}
	local deleted_tags = {}

	uci:foreach("v2ray", "outbound", function (o)
		local st = o["subscribe_tag"]
		if st and st ~= "" and not subscriptions[st] then
			to_delete[#to_delete + 1] = o[".name"]
			local node_tag = o["tag"]
			if not node_tag or node_tag == "" then
				node_tag = o[".name"]
			end
			deleted_tags[node_tag] = true
		end
	end)

	if #to_delete == 0 then
		return 0
	end

	local delete_set = {}
	for _, sid in ipairs(to_delete) do
		delete_set[sid] = true
	end

	-- Rebuild main.outbounds, dropping deleted and dangling references.
	local outbounds = uci:get_list("v2ray", "main", "outbounds") or {}
	local new_outbounds = {}
	for _, sid in ipairs(outbounds) do
		if not delete_set[sid] and uci:get("v2ray", sid) then
			new_outbounds[#new_outbounds + 1] = sid
		end
	end

	for _, sid in ipairs(to_delete) do
		uci:delete("v2ray", sid)
	end

	if #new_outbounds > 0 then
		uci:set_list("v2ray", "main", "outbounds", new_outbounds)
	else
		uci:delete("v2ray", "main", "outbounds")
	end

	-- Repoint routing rules that referenced the removed node tags.
	local fallback_tag = nil
	if #new_outbounds > 0 then
		local first = new_outbounds[1]
		fallback_tag = uci:get("v2ray", first, "tag")
		if not fallback_tag or fallback_tag == "" then
			fallback_tag = first
		end
	end

	uci:foreach("v2ray", "routing_rule", function (r)
		if r["outbound_tag"] and deleted_tags[r["outbound_tag"]] then
			if fallback_tag then
				uci:set("v2ray", r[".name"], "outbound_tag", fallback_tag)
			else
				uci:delete("v2ray", r[".name"], "outbound_tag")
			end
		end
	end)

	uci:save("v2ray")
	uci:commit("v2ray")

	return #to_delete
end

cleanup_orphan_nodes()

local m, s, o

m = Map("v2ray", "%s - %s" % { translate("V2Ray"), translate("Subscription") })

-- Global subscribe settings
s = m:section(NamedSection, "global_subscribe", "global_subscribe", translate("Global Subscribe Settings"))
s.anonymous = true
s.addremove = false

o = s:option(Flag, "auto_update", translate("Auto Update"))
o.default = "0"
o.rmempty = false

o = s:option(Value, "auto_update_time", translate("Auto Update Time"))
o.description = translate("Cron expression, e.g. 0 6 * * * (daily at 6:00)")
o.default = "0 6 * * *"
o:depends("auto_update", "1")

o = s:option(ListValue, "user_agent", translate("User-Agent"))
o:value("v2rayN/9.99", "v2rayN")
o:value("clash.meta", "Clash.Meta")
o:value("Clash", "Clash")
o:value("curl", "Curl")
o:value("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36", "Chrome")
o.default = "v2rayN/9.99"

o = s:option(ListValue, "filter_mode", translate("Filter Keyword Mode"))
o:value("0", translate("Disable"))
o:value("1", translate("Discard List"))
o:value("2", translate("Keep List"))
o:value("3", translate("Discard List, But Keep List First"))
o:value("4", translate("Keep List, But Discard List First"))
o.default = "0"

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

-- Subscribe list
s = m:section(TypedSection, "subscribe_list", translate("Subscribe List"),
	"<font color='red'>" .. translate("After adding a new subscription, please Save & Apply first, then use Manual Update.") .. "</font>")
s.anonymous = true
s.addremove = true
s.sortable = true
s.template = "cbi/tblsection"
s.extedit = dsp.build_url("admin/services/v2ray/subscription/%s")
s.create = function(...)
	local sid = TypedSection.create(...)
	if sid then
		uci:set("v2ray", sid, "enabled", "1")
		uci:set("v2ray", sid, "filter_mode", "5")
		uci:save("v2ray")
		http.redirect(s.extedit % sid)
		return
	end
end

-- Cascade delete: removing a subscription row must also remove its
-- imported outbound nodes, otherwise they become orphans in Outbound list.
s.remove = function (self, sid)
	local map_uci = self.map.uci

	local to_delete = {}
	local deleted_tags = {}
	map_uci:foreach("v2ray", "outbound", function (o)
		if o["subscribe_tag"] == sid then
			to_delete[#to_delete + 1] = o[".name"]
			-- Nodes without explicit tag use section name as V2Ray tag
			local node_tag = o["tag"]
			if not node_tag or node_tag == "" then
				node_tag = o[".name"]
			end
			deleted_tags[node_tag] = true
		end
	end)

	if #to_delete > 0 then
		-- Remove nodes from main.outbounds list
		local outbounds = map_uci:get_list("v2ray", "main", "outbounds") or {}
		local new_outbounds = {}
		for _, v in ipairs(outbounds) do
			local found = false
			for _, del in ipairs(to_delete) do
				if v == del then
					found = true
					break
				end
			end
			if not found then
				new_outbounds[#new_outbounds + 1] = v
			end
		end

		-- Delete outbound sections
		for _, v in ipairs(to_delete) do
			map_uci:delete("v2ray", v)
		end

		if #new_outbounds > 0 then
			map_uci:set_list("v2ray", "main", "outbounds", new_outbounds)
		else
			map_uci:delete("v2ray", "main", "outbounds")
		end

		-- Fix routing rules that reference deleted node tags
		if next(deleted_tags) then
			local fallback_tag = nil
			if #new_outbounds > 0 then
				fallback_tag = map_uci:get("v2ray", new_outbounds[1], "tag")
				if not fallback_tag or fallback_tag == "" then
					fallback_tag = new_outbounds[1]
				end
			end

			map_uci:foreach("v2ray", "routing_rule", function (r)
				if r["outbound_tag"] and deleted_tags[r["outbound_tag"]] then
					if fallback_tag then
						map_uci:set("v2ray", r[".name"], "outbound_tag", fallback_tag)
					else
						map_uci:delete("v2ray", r[".name"], "outbound_tag")
					end
				end
			end)
		end
	end

	return TypedSection.remove(self, sid)
end

o = s:option(Flag, "enabled", translate("Enable"))
o.default = "1"
o.rmempty = false
o.width = "5%"

o = s:option(DummyValue, "remark", translate("Remarks"))
o.width = "20%"
function o.cfgvalue(self, section)
	local val = self.map:get(section, "remark") or ""
	if val == "" then
		val = translate("(Unnamed)")
	end
	return val
end

o = s:option(DummyValue, "_url", translate("Subscribe URL"))
o.width = "25%"
o.rawhtml = true
function o.cfgvalue(self, section)
	local url = self.map:get(section, "url") or ""
	if url == "" then
		return "<em>" .. translate("(Not set)") .. "</em>"
	end
	-- URL desensitization: show only domain part
	local domain = string.match(url, "https?://([^/]+)")
	if domain then
		return string.format("<span title='%s'>https://%s/****</span>", url, domain)
	end
	return "****"
end

o = s:option(DummyValue, "_node_count", translate("Node Count"))
o.width = "10%"
function o.cfgvalue(self, section)
	return self.map:get(section, "node_count") or "0"
end

o = s:option(DummyValue, "_last_update", translate("Last Update"))
o.width = "20%"
function o.cfgvalue(self, section)
	local val = self.map:get(section, "last_update") or ""
	if val == "" then
		return translate("Never")
	end
	return val
end

o = s:option(DummyValue, "_status", translate("Status"))
o.width = "10%"
o.rawhtml = true
function o.cfgvalue(self, section)
	local status = self.map:get(section, "status") or ""
	if status == "success" then
		return "<span style='color:green'>" .. translate("Success") .. "</span>"
	elseif status == "failed" then
		return "<span style='color:red'>" .. translate("Failed") .. "</span>"
	elseif status == "updating" then
		return "<span style='color:orange'>" .. translate("Updating") .. "</span>"
	elseif status == "nodes_deleted" then
		return "<span style='color:gray'>" .. translate("Nodes Deleted") .. "</span>"
	elseif status == "" then
		return "<span style='color:gray'>" .. translate("Idle") .. "</span>"
	end
	return status
end

o = s:option(DummyValue, "_update", translate("Manual Update"))
o.width = "10%"
o.rawhtml = true
function o.cfgvalue(self, section)
	return string.format(
		[[<input type="button" class="cbi-button cbi-button-apply" value="%s" onclick="return manual_subscribe('%s', this);" />]],
		translate("Update"), section)
end

o = s:option(DummyValue, "_delete_nodes", translate("Delete Nodes"))
o.width = "10%"
o.rawhtml = true
function o.cfgvalue(self, section)
	return string.format(
		[[<input type="button" class="cbi-button cbi-button-remove" value="%s" onclick="return delete_subscribe_nodes('%s', this);" />]],
		translate("Delete"), section)
end

-- Append status template
m:append(Template("v2ray/subscription_status"))

return m
