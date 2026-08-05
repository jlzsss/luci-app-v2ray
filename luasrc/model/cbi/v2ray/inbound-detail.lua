-- Copyright 2019-2020 Xingwang Liao <kuoruan@gmail.com>
-- Licensed to the public under the MIT License.

local dsp = require "luci.dispatcher"
local http = require "luci.http"
local nixio = require "nixio"
local util = require "luci.util"

local m, s, o

local sid = arg[1]

m = Map("v2ray", "%s - %s" % { translate("V2Ray"), translate("Edit Inbound") },
	translatef("Details: %s", "<a href=\"https://www.v2ray.com/en/configuration/overview.html#inboundobject\" target=\"_blank\">InboundObject</a>"))
m.redirect = dsp.build_url("admin/services/v2ray/inbounds")

if m.uci:get("v2ray", sid) ~= "inbound" then
	http.redirect(m.redirect)
	return
end

local local_ips = { "0.0.0.0", "127.0.0.1", "::" }

for _, v in ipairs(nixio.getifaddrs()) do
	if v.addr and
		(v.family == "inet" or v.family == "inet6") and
		v.name ~= "lo" and
		not util.contains(local_ips, v.addr)
	then
		util.append(local_ips, v.addr)
	end
end

s = m:section(NamedSection, sid, "inbound")
s.anonymous = true
s.addremove = false

o = s:option(Value, "alias", translate("Alias"), translate("Any custom string"))
o.rmempty = false

o = s:option(Value, "listen", translate("Listen"))
for _, v in ipairs(local_ips) do
	o:value(v)
end
o.datatype = "ipaddr"

o = s:option(Value, "port", translate("Port"))
o.rmempty = false
o.datatype = "or(port, portrange)"

o = s:option(ListValue, "protocol", translate("Protocol"))
o:value("dokodemo-door", "Dokodemo-door")
o:value("http", "HTTP")
o:value("shadowsocks", "Shadowsocks")
o:value("socks", "Socks")
o:value("vmess", "VMess")
o:value("vless", "VLESS")
o:value("trojan", "Trojan")
o:value("wireguard", "WireGuard")

-- Settings - Dokodemo-door
o = s:option(Value, "s_dokodemo_door_address", "%s - %s" % { "Dokodemo-door", translate("Address") },
	translate("Address of the destination server."))
o:depends("protocol", "dokodemo-door")
o.datatype = "host"

o = s:option(Value, "s_dokodemo_door_port", "%s - %s" % { "Dokodemo-door", translate("Port") },
	translate("Port of the destination server."))
o:depends("protocol", "dokodemo-door")
o.datatype = "port"

o = s:option(MultiValue, "s_dokodemo_door_network", "%s - %s" % { "Dokodemo-door", translate("Network") },
	translate("If transparent proxy enabled on current inbound, this option will be ignored."))
o.template = "v2ray/multiselect"
o:depends("protocol", "dokodemo-door")
o:value("tcp")
o:value("udp")
o.default = "tcp"

o = s:option(Value, "s_dokodemo_door_timeout", "%s - %s" % { "Dokodemo-door", translate("Timeout") },
	translate("Time limit for inbound data(seconds)"))
o:depends("protocol", "dokodemo-door")
o.datatype = "uinteger"
o.placeholder = "300"

o = s:option(Flag, "s_dokodemo_door_follow_redirect", "%s - %s" % { "Dokodemo-door", translate("Follow redirect") },
	translate("If transparent proxy enabled on current inbound, this option will be ignored."))
o:depends("protocol", "dokodemo-door")

o = s:option(Value, "s_dokodemo_door_user_level", "%s - %s" % { "Dokodemo-door", translate("User level") },
	translate("All connections share this level"))
o:depends("protocol", "dokodemo-door")
o.datatype = "uinteger"

-- Settings - HTTP
o = s:option(Value, "s_http_account_user", "%s - %s" % { "HTTP", translate("Account user") })
o:depends("protocol", "http")

o = s:option(Value, "s_http_account_pass", "%s - %s" % { "HTTP", translate("Account password") })
o:depends("protocol", "http")
o.password = true

o = s:option(Flag, "s_http_allow_transparent", "%s - %s" % { "HTTP", translate("Allow transparent") })
o:depends("protocol", "http")

o = s:option(Value, "s_http_timeout", "%s - %s" % { "HTTP", translate("Timeout") },
	translate("Time limit for inbound data(seconds)"))
o:depends("protocol", "http")
o.datatype = "uinteger"
o.placeholder = "300"

o = s:option(Value, "s_http_user_level", "%s - %s" % { "HTTP", translate("User level") },
	translate("All connections share this level"))
o:depends("protocol", "http")
o.datatype = "uinteger"

-- Settings - MTProto
o = s:option(Value, "s_mtproto_user_email", "%s - %s" % { "MTProto", translate("User email") })
o:depends("protocol", "mtproto")

o = s:option(Value, "s_mtproto_user_secret", "%s - %s" % { "MTProto", translate("User secret") })
o:depends("protocol", "mtproto")
o.password = true

o = s:option(Value, "s_mtproto_user_level", "%s - %s" % { "MTProto", translate("User level") },
	translate("All connections share this level"))
o:depends("protocol", "mtproto")
o.datatype = "uinteger"

-- Settings - Shadowsocks
o = s:option(Value, "s_shadowsocks_email", "%s - %s" % { "Shadowsocks", translate("Email") })
o:depends("protocol", "shadowsocks")

o = s:option(ListValue, "s_shadowsocks_method", "%s - %s" % { "Shadowsocks", translate("Method") })
o:depends("protocol", "shadowsocks")
o:value("")
o:value("2022-blake3-aes-128-gcm")
o:value("2022-blake3-aes-256-gcm")
o:value("2022-blake3-chacha20-poly1305")
o:value("aes-256-gcm")
o:value("aes-128-gcm")
o:value("chacha20-poly1305")
o:value("chacha20-ietf-poly1305")
o:value("none")

o = s:option(Value, "s_shadowsocks_password", "%s - %s" % { "Shadowsocks", translate("Password") })
o:depends("protocol", "shadowsocks")
o.password = true

o = s:option(Value, "s_shadowsocks_level", "%s - %s" % { "Shadowsocks", translate("User level") })
o:depends("protocol", "shadowsocks")
o.datatype = "uinteger"

o = s:option(Flag, "s_shadowsocks_ota", "%s - %s" % { "Shadowsocks", translate("One Time Auth (OTA)") })
o:depends("protocol", "shadowsocks")

o = s:option(MultiValue, "s_shadowsocks_network", "%s - %s" % { "Shadowsocks", translate("Network") })
o.template = "v2ray/multiselect"
o:depends("protocol", "shadowsocks")
o:value("tcp")
o:value("udp")
o.default = "tcp"

-- Settings - Socks
o = s:option(ListValue, "s_socks_auth", "%s - %s" % { "Socks", translate("Auth") })
o:depends("protocol", "socks")
o:value("")
o:value("noauth", translate("No Auth"))
o:value("password", translate("Password"))
o.default = "noauth"

o = s:option(Value, "s_socks_account_user", "%s - %s" % { "Socks", translate("Account user") })
o:depends("s_socks_auth", "password")

o = s:option(Value, "s_socks_account_pass", "%s - %s" % { "Socks", translate("Account password") })
o:depends("s_socks_auth", "password")
o.password = true

o = s:option(Flag, "s_socks_udp", "%s - %s" % { "Socks", translate("UDP") })
o:depends("protocol", "socks")

o = s:option(Value, "s_socks_ip", "%s - %s" % { "Socks", translate("IP") },
	translate("When UDP is enabled, V2Ray needs to know the IP address of current host."))
o:depends("s_socks_udp", "1")
for _, v in ipairs(local_ips) do
	o:value(v)
end
o.datatype = "host"
o.placeholder = "127.0.0.1"

o = s:option(Value, "s_socks_user_level", "%s - %s" % { "Socks", translate("User level") },
	translate("All connections share this level"))
o:depends("protocol", "socks")
o.datatype = "uinteger"

-- Settings - VMess
o = s:option(Value, "s_vmess_client_id", "%s - %s" % { "VMess", translate("Client ID") })
o:depends("protocol", "vmess")

o = s:option(Value, "s_vmess_client_alter_id", "%s - %s" % { "VMess", translate("Client alter ID") })
o:depends("protocol", "vmess")
o.datatype = "and(uinteger, max(65535))"

o = s:option(Value, "s_vmess_client_email", "%s - %s" % { "VMess", translate("Client email") })
o:depends("protocol", "vmess")

o = s:option(Value, "s_vmess_client_user_level", "%s - %s" % { "VMess", translate("Client User level") })
o:depends("protocol", "vmess")
o.datatype = "uinteger"

o = s:option(Value, "s_vmess_default_alter_id", "%s - %s" % { "VMess", translate("Default alter ID") })
o:depends("protocol", "vmess")
o.datatype = "and(uinteger, max(65535))"

o = s:option(Value, "s_vmess_default_user_level", "%s - %s" % { "VMess", translate("Default user level") })
o:depends("protocol", "vmess")
o.datatype = "uinteger"

o = s:option(Value, "s_vmess_detour_to", "%s - %s" % { "VMess", translate("Detour to") },
	translate("Optional feature to suggest client to take a detour. If specified, this inbound will instruct the outbound to use another inbound."))
o:depends("protocol", "vmess")

o = s:option(Flag, "s_vmess_disable_insecure_encryption", "%s - %s" % { "VMess", translate("Disable insecure encryption") })
o:depends("protocol", "vmess")

-- Settings - VLESS
o = s:option(Value, "s_vless_client_id", "%s - %s" % { "VLESS", translate("Client ID") })
o:depends("protocol", "vless")

o = s:option(Value, "s_vless_client_email", "%s - %s" % { "VLESS", translate("Client email") })
o:depends("protocol", "vless")

o = s:option(Value, "s_vless_client_user_level", "%s - %s" % { "VLESS", translate("Client User level") })
o:depends("protocol", "vless")
o.datatype = "uinteger"

o = s:option(ListValue, "s_vless_flow", "%s - %s" % { "VLESS", translate("Flow") })
o:depends("protocol", "vless")
o:value("", translate("None"))
o:value("xtls-rprx-vision")
o:value("xtls-rprx-vision-udp443")

-- Settings - Trojan
o = s:option(Value, "s_trojan_password", "%s - %s" % { "Trojan", translate("Password") })
o:depends("protocol", "trojan")
o.password = true

o = s:option(Value, "s_trojan_email", "%s - %s" % { "Trojan", translate("Email") })
o:depends("protocol", "trojan")

o = s:option(Value, "s_trojan_level", "%s - %s" % { "Trojan", translate("User level") })
o:depends("protocol", "trojan")
o.datatype = "uinteger"

-- Settings - WireGuard
o = s:option(Value, "s_wireguard_secret_key", "%s - %s" % { "WireGuard", translate("Secret key") })
o:depends("protocol", "wireguard")
o.password = true

o = s:option(Value, "s_wireguard_address", "%s - %s" % { "WireGuard", translate("Address") },
	translate("WireGuard interface address, e.g., 10.0.0.1/24"))
o:depends("protocol", "wireguard")
o.datatype = "cidr"

o = s:option(Value, "s_wireguard_listen_port", "%s - %s" % { "WireGuard", translate("Listen port") })
o:depends("protocol", "wireguard")
o.datatype = "port"

o = s:option(Value, "s_wireguard_mtu", "%s - %s" % { "WireGuard", translate("MTU") })
o:depends("protocol", "wireguard")
o.datatype = "uinteger"
o.placeholder = "1420"

o = s:option(DynamicList, "s_wireguard_peer_public_key", "%s - %s" % { "WireGuard", translate("Peer public key") })
o:depends("protocol", "wireguard")

o = s:option(DynamicList, "s_wireguard_peer_allowed_ips", "%s - %s" % { "WireGuard", translate("Peer allowed IPs") })
o:depends("protocol", "wireguard")
o.placeholder = "0.0.0.0/0"

o = s:option(DynamicList, "s_wireguard_peer_endpoint", "%s - %s" % { "WireGuard", translate("Peer endpoint") })
o:depends("protocol", "wireguard")
o.placeholder = "example.com:51820"

o = s:option(Value, "s_wireguard_persistent_keepalive", "%s - %s" % { "WireGuard", translate("Persistent keepalive") })
o:depends("protocol", "wireguard")
o.datatype = "uinteger"
o.placeholder = "25"

-- Stream Settings
o = s:option(ListValue, "ss_network", "%s - %s" % { translate("Stream settings"), translate("Network") })
o:value("")
o:value("tcp", "TCP")
o:value("kcp", "mKCP")
o:value("ws", "WebSocket")
o:value("http", "HTTP/2")
o:value("domainsocket", "Domain Socket")
o:value("quic", "QUIC")
o:value("grpc", "gRPC")
o:value("httpupgrade", "HTTPUpgrade")

o = s:option(ListValue, "ss_security", "%s - %s" % { translate("Stream settings"), translate("Security") })
o:value("")
o:value("none", translate("None"))
o:value("tls", "TLS")
o:value("reality", "REALITY")

-- Stream Settings - TLS
o = s:option(Value, "ss_tls_server_name", "%s - %s" % { "TLS", translate("Server name") })
o:depends("ss_security", "tls")
o.datatype = "host"

o = s:option(DynamicList, "ss_tls_alpn", "%s - %s" % { "TLS", "ALPN" })
o:depends("ss_security", "tls")
o.placeholder = "http/1.1"

o = s:option(Flag, "ss_tls_allow_insecure", "%s - %s" % { "TLS", translate("Allow insecure") })
o:depends("ss_security", "tls")

o = s:option(Flag, "ss_tls_allow_insecure_ciphers", "%s - %s" % { "TLS", translate("Allow insecure ciphers") })
o:depends("ss_security", "tls")

o = s:option(Flag, "ss_tls_disable_system_root", "%s - %s" % { "TLS", translate("Disable system root") })
o:depends("ss_security", "tls")

o = s:option(ListValue, "ss_tls_fingerprint", "%s - %s" % { "TLS", translate("Fingerprint") })
o:depends("ss_security", "tls")
o:value("")
o:value("chrome")
o:value("firefox")
o:value("safari")
o:value("ios")
o:value("android")
o:value("edge")
o:value("360")
o:value("qq")
o:value("random")
o:value("randomized")

o = s:option(ListValue, "ss_tls_cert_usage", "%s - %s" % { "TLS", translate("Certificate usage") })
o:depends("ss_security", "tls")
o:value("")
o:value("encipherment")
o:value("verify")
o:value("issue")

o = s:option(Value, "ss_tls_cert_file", "%s - %s" % { "TLS", translate("Certificate file") })
o:depends("ss_security", "tls")

o = s:option(Value, "ss_tls_key_file", "%s - %s" % { "TLS", translate("Key file") })
o:depends("ss_security", "tls")

o = s:option(Flag, "ss_tls_reject_unknown_sni", "%s - %s" % { "TLS", translate("Reject unknown SNI") })
o:depends("ss_security", "tls")

-- Stream Settings - REALITY
o = s:option(Flag, "ss_reality_show", "%s - %s" % { "REALITY", translate("Show debug") })
o:depends("ss_security", "reality")

o = s:option(Value, "ss_reality_dest", "%s - %s" % { "REALITY", translate("Dest") },
	translate("Destination address for REALITY, e.g., www.microsoft.com:443"))
o:depends("ss_security", "reality")

o = s:option(Value, "ss_reality_type", "%s - %s" % { "REALITY", translate("Type") })
o:depends("ss_security", "reality")
o.placeholder = "tcp"

o = s:option(Value, "ss_reality_xver", "%s - %s" % { "REALITY", translate("Xver") })
o:depends("ss_security", "reality")
o.datatype = "uinteger"

o = s:option(DynamicList, "ss_reality_server_names", "%s - %s" % { "REALITY", translate("Server names") })
o:depends("ss_security", "reality")

o = s:option(Value, "ss_reality_private_key", "%s - %s" % { "REALITY", translate("Private key") })
o:depends("ss_security", "reality")
o.password = true

o = s:option(ListValue, "ss_reality_fingerprint", "%s - %s" % { "REALITY", translate("Fingerprint") })
o:depends("ss_security", "reality")
o:value("")
o:value("chrome")
o:value("firefox")
o:value("safari")
o:value("ios")
o:value("android")
o:value("edge")
o:value("360")
o:value("qq")
o:value("random")
o:value("randomized")

o = s:option(Value, "ss_reality_server_name", "%s - %s" % { "REALITY", translate("Server name") })
o:depends("ss_security", "reality")

o = s:option(Value, "ss_reality_public_key", "%s - %s" % { "REALITY", translate("Public key") })
o:depends("ss_security", "reality")

o = s:option(Value, "ss_reality_short_id", "%s - %s" % { "REALITY", translate("Short ID") })
o:depends("ss_security", "reality")

o = s:option(Value, "ss_reality_spider_x", "%s - %s" % { "REALITY", translate("SpiderX") })
o:depends("ss_security", "reality")
o.placeholder = "/"

o = s:option(Value, "ss_reality_max_timediff", "%s - %s" % { "REALITY", translate("Max time diff") },
	translate("Maximum time difference in milliseconds."))
o:depends("ss_security", "reality")
o.datatype = "uinteger"

-- Stream Settings - TCP
o = s:option(ListValue, "ss_tcp_header_type", "%s - %s" % { "TCP", translate("Header type") })
o:depends("ss_network", "tcp")
o:value("")
o:value("none", translate("None"))
o:value("http", "HTTP")

o = s:option(Value, "ss_tcp_header_request_version", "%s - %s" % { "TCP", translate("HTTP request version") })
o:depends("ss_tcp_header_type", "http")
o.placeholder = "1.1"

o = s:option(ListValue, "ss_tcp_header_request_method", "%s - %s" % { "TCP", translate("HTTP request method") })
o:depends("ss_tcp_header_type", "http")
o:value("")
o:value("GET")
o:value("HEAD")
o:value("POST")
o:value("DELETE")
o:value("PUT")
o:value("PATCH")
o:value("OPTIONS")
o.default = "GET"

o = s:option(Value, "ss_tcp_header_request_path", "%s - %s" % { "TCP", translate("Request path") })
o:depends("ss_tcp_header_type", "http")

o = s:option(DynamicList, "ss_tcp_header_request_headers", "%s - %s" % { "TCP", translate("Request headers") },
	translatef("A list of HTTP headers, format: <code>header=value</code>. eg: %s", "Host=www.bing.com"))
o:depends("ss_tcp_header_type", "http")

o = s:option(Value, "ss_tcp_header_response_version", "%s - %s" % { "TCP", translate("HTTP response version") })
o:depends("ss_tcp_header_type", "http")
o.placeholder = "1.1"

o = s:option(Value, "ss_tcp_header_response_status", "%s - %s" % { "TCP", translate("HTTP response status") })
o:depends("ss_tcp_header_type", "http")
o.placeholder = "200"

o = s:option(Value, "ss_tcp_header_response_reason", "%s - %s" % { "TCP", translate("HTTP response reason") })
o:depends("ss_tcp_header_type", "http")
o.placeholder = "OK"

o = s:option(DynamicList, "ss_tcp_header_response_headers", "%s - %s" % { "TCP", translate("Response headers") },
	translatef("A list of HTTP headers, format: <code>header=value</code>. eg: %s", "Host=www.bing.com"))
o:depends("ss_tcp_header_type", "http")

-- Stream Settings - KCP
o = s:option(Value, "ss_kcp_mtu", "%s - %s" % { "mKCP", translate("Maximum transmission unit (MTU)") })
o:depends("ss_network", "kcp")
o.datatype = "and(min(576), max(1460))"
o.placeholder = "1350"

o = s:option(Value, "ss_kcp_tti", "%s - %s" % { "mKCP", translate("Transmission time interval (TTI)") })
o:depends("ss_network", "kcp")
o.datatype = "and(min(10), max(100))"
o.placeholder = "50"

o = s:option(Value, "ss_kcp_uplink_capacity", "%s - %s" % { "mKCP", translate("Uplink capacity") })
o:depends("ss_network", "kcp")
o.datatype = "uinteger"
o.placeholder = "5"

o = s:option(Value, "ss_kcp_downlink_capacity", "%s - %s" % { "mKCP", translate("Downlink capacity") })
o:depends("ss_network", "kcp")
o.datatype = "uinteger"
o.placeholder = "20"

o = s:option(Flag, "ss_kcp_congestion", "%s - %s" % { "mKCP", translate("Congestion enabled") })
o:depends("ss_network", "kcp")

o = s:option(Value, "ss_kcp_read_buffer_size", "%s - %s" % { "mKCP", translate("Read buffer size") })
o:depends("ss_network", "kcp")
o.datatype = "uinteger"
o.placeholder = "2"

o = s:option(Value, "ss_kcp_write_buffer_size", "%s - %s" % { "mKCP", translate("Write buffer size") })
o:depends("ss_network", "kcp")
o.datatype = "uinteger"
o.placeholder = "2"

o = s:option(ListValue, "ss_kcp_header_type", "%s - %s" % { "mKCP", translate("Header type") })
o:depends("ss_network", "kcp")
o:value("")
o:value("none", translate("None"))
o:value("srtp", "SRTP")
o:value("utp", "uTP")
o:value("wechat-video", translate("Wechat Video"))
o:value("dtls", "DTLS 1.2")
o:value("wireguard", "WireGuard")

-- Stream Settings - WebSocket
o = s:option(Value, "ss_websocket_path", "%s - %s" % { "WebSocket", translate("Path") })
o:depends("ss_network", "ws")

o = s:option(DynamicList, "ss_websocket_headers", "%s - %s" % { "WebSocket", translate("Headers") },
	translatef("A list of HTTP headers, format: <code>header=value</code>. eg: %s", "Host=www.bing.com"))
o:depends("ss_network", "ws")

-- Stream Settings - HTTP/2
o = s:option(DynamicList, "ss_http_host", "%s - %s" % { "HTTP/2", translate("Host") })
o:depends("ss_network", "http")

o = s:option(Value, "ss_http_path", "%s - %s" % { "HTTP/2", translate("Path") })
o:depends("ss_network", "http")
o.placeholder = "/"

-- Stream Settings - Domain Socket
o = s:option(Value, "ss_domainsocket_path", "%s - %s" % { "Domain Socket", translate("Path") })
o:depends("ss_network", "domainsocket")

-- Stream Settings - QUIC
o = s:option(ListValue, "ss_quic_security", "%s - %s" % { "QUIC", translate("Security") })
o:depends("ss_network", "quic")
o:value("")
o:value("none", translate("None"))
o:value("aes-128-gcm")
o:value("chacha20-poly1305")

o = s:option(Value, "ss_quic_key", "%s - %s" % { "QUIC", translate("Key") })
o:depends("ss_quic_security", "aes-128-gcm")
o:depends("ss_quic_security", "chacha20-poly1305")

o = s:option(ListValue, "ss_quic_header_type", "%s - %s" % { "QUIC", translate("Header type") })
o:depends("ss_network", "quic")
o:value("")
o:value("none", translate("None"))
o:value("srtp", "SRTP")
o:value("utp", "uTP")
o:value("wechat-video", translate("Wechat Video"))
o:value("dtls", "DTLS 1.2")
o:value("wireguard", "WireGuard")

-- Stream Settings - gRPC
o = s:option(Value, "ss_grpc_service_name", "%s - %s" % { "gRPC", translate("Service name") })
o:depends("ss_network", "grpc")
o.placeholder = "GunService"

o = s:option(Flag, "ss_grpc_multi_mode", "%s - %s" % { "gRPC", translate("Multi mode") })
o:depends("ss_network", "grpc")

o = s:option(Value, "ss_grpc_idle_timeout", "%s - %s" % { "gRPC", translate("Idle timeout") })
o:depends("ss_network", "grpc")
o.datatype = "uinteger"
o.placeholder = "10"

o = s:option(Value, "ss_grpc_health_check_timeout", "%s - %s" % { "gRPC", translate("Health check timeout") })
o:depends("ss_network", "grpc")
o.datatype = "uinteger"
o.placeholder = "20"

o = s:option(Flag, "ss_grpc_permit_without_stream", "%s - %s" % { "gRPC", translate("Permit without stream") })
o:depends("ss_network", "grpc")

o = s:option(Value, "ss_grpc_initial_windows_size", "%s - %s" % { "gRPC", translate("Initial windows size") })
o:depends("ss_network", "grpc")
o.datatype = "uinteger"
o.placeholder = "0"

-- Stream Settings - HTTPUpgrade
o = s:option(Value, "ss_httpupgrade_path", "%s - %s" % { "HTTPUpgrade", translate("Path") })
o:depends("ss_network", "httpupgrade")
o.placeholder = "/"

o = s:option(Value, "ss_httpupgrade_host", "%s - %s" % { "HTTPUpgrade", translate("Host") })
o:depends("ss_network", "httpupgrade")

-- Stream Settings - Socket Options
o = s:option(ListValue, "ss_sockopt_tcp_fast_open", "%s - %s" % { translate("Sockopt"), translate("TCP fast open") })
o:value("")
o:value("0", translate("False"))
o:value("1", translate("True"))

o = s:option(ListValue, "ss_sockopt_tproxy", "%s - %s" % { translate("Sockopt"), translate("TProxy") },
	translate("If transparent proxy enabled on current inbound, this option will be ignored."))
o:value("")
o:value("redirect", "Redirect")
o:value("tproxy", "TProxy")
o:value("off", translate("Off"))

o = s:option(Flag, "ss_sockopt_tcp_mptcp", "%s - %s" % { translate("Sockopt"), translate("TCP MPTCP") })

o = s:option(Flag, "ss_sockopt_tcp_no_delay", "%s - %s" % { translate("Sockopt"), translate("TCP no delay") })

o = s:option(Value, "ss_sockopt_tcp_keep_alive_interval", "%s - %s" % { translate("Sockopt"), translate("TCP keep alive interval") })
o.datatype = "uinteger"

o = s:option(Value, "ss_sockopt_tcp_keep_alive_idle", "%s - %s" % { translate("Sockopt"), translate("TCP keep alive idle") })
o.datatype = "uinteger"

o = s:option(Value, "ss_sockopt_tcp_user_timeout", "%s - %s" % { translate("Sockopt"), translate("TCP user timeout") })
o.datatype = "uinteger"

o = s:option(Value, "ss_sockopt_tcp_congestion", "%s - %s" % { translate("Sockopt"), translate("TCP congestion") })
o.placeholder = "bbr"

o = s:option(Value, "ss_sockopt_interface", "%s - %s" % { translate("Sockopt"), translate("Interface") })

o = s:option(Flag, "ss_sockopt_v6only", "%s - %s" % { translate("Sockopt"), translate("IPv6 only") })

o = s:option(Value, "ss_sockopt_dialer_proxy", "%s - %s" % { translate("Sockopt"), translate("Dialer proxy") })

-- Other Settings
o = s:option(Value, "tag", translate("Tag"))

o = s:option(Flag, "sniffing_enabled", "%s - %s" %{ translate("Sniffing"), translate("Enabled") })

o = s:option(MultiValue, "sniffing_dest_override", "%s - %s" % { translate("Sniffing"), translate("Dest override") })
o.template = "v2ray/multiselect"
o:value("http")
o:value("tls")
o:value("quic")
o:value("fakedns")

o = s:option(Flag, "sniffing_metadata_only", "%s - %s" % { translate("Sniffing"), translate("Metadata only") })

o = s:option(Flag, "sniffing_route_only", "%s - %s" % { translate("Sniffing"), translate("Route only") })

o = s:option(DynamicList, "sniffing_domains_excluded", "%s - %s" % { translate("Sniffing"), translate("Domains excluded") })

o = s:option(ListValue, "allocate_strategy", "%s - %s" % { translate("Allocate"), translate("Strategy") })
o:value("")
o:value("always")
o:value("random")

o = s:option(Value, "allocate_refresh", "%s - %s" % { translate("Allocate"), translate("Refresh") })
o.datatype = "uinteger"

o = s:option(Value, "allocate_concurrency", "%s - %s" % { translate("Allocate"), translate("Concurrency") })
o.datatype = "uinteger"

return m
