-- Copyright 2019-2020 Xingwang Liao <kuoruan@gmail.com>
-- Licensed to the public under the MIT License.

local dsp = require "luci.dispatcher"
local http = require "luci.http"
local nixio = require "nixio"
local util = require "luci.util"

local m, s, o

local sid = arg[1]

m = Map("v2ray", "%s - %s" % { translate("V2Ray"), translate("Edit Outbound") },
	translatef("Details: %s", "<a href=\"https://www.v2ray.com/en/configuration/overview.html#outboundobject\" target=\"_blank\">OutboundObject</a>"))
m.redirect = dsp.build_url("admin/services/v2ray/outbounds")

if m.uci:get("v2ray", sid) ~= "outbound" then
	http.redirect(m.redirect)
	return
end

local local_ips = { "0.0.0.0", "::" }

for _, v in ipairs(nixio.getifaddrs()) do
	if v.addr and
		(v.family == "inet" or v.family == "inet6") and
		v.name ~= "lo" and
		not util.contains(local_ips, v.addr)
	then
		util.append(local_ips, v.addr)
	end
end

s = m:section(NamedSection, sid, "outbound")
s.anonymous = true
s.addremove = false

o = s:option(Value, "alias", translate("Alias"), translate("Any custom string"))
o.rmempty = false

o = s:option(Value, "send_through", translate("Send through"), translate("An IP address for sending traffic out."))
o.datatype = "ipaddr"
for _, v in ipairs(local_ips) do
	o:value(v)
end

o = s:option(ListValue, "protocol", translate("Protocol"))
o:value("blackhole", "Blackhole")
o:value("dns", "DNS")
o:value("freedom", "Freedom")
o:value("http", "HTTP/2")
o:value("loopback", "Loopback")
o:value("shadowsocks", "Shadowsocks")
o:value("socks", "Socks")
o:value("vmess", "VMess")
o:value("vless", "VLESS")
o:value("trojan", "Trojan")
o:value("wireguard", "WireGuard")

-- Settings Blackhole
o = s:option(ListValue, "s_blackhole_response_type", "%s - %s" % { "Blackhole", translate("Response type") } )
o:depends("protocol", "blackhole")
o:value("")
o:value("none", translate("None"))
o:value("http", "HTTP")

-- Settings DNS
o = s:option(ListValue, "s_dns_network", "%s - %s" % { "DNS", translate("Network") } )
o:depends("protocol", "dns")
o:value("")
o:value("tcp", "TCP")
o:value("udp", "UDP")

o = s:option(Value, "s_dns_address", "%s - %s" % { "DNS", translate("Address") } )
o:depends("protocol", "dns")

o = s:option(Value, "s_dns_port", "%s - %s" % { "DNS", translate("Port") } )
o:depends("protocol", "dns")
o.datatype = "port"

-- Settings Freedom
o = s:option(ListValue, "s_freedom_domain_strategy", "%s - %s" % { "Freedom", translate("Domain strategy") } )
o:depends("protocol", "freedom")
o:value("")
o:value("AsIs")
o:value("UseIP")
o:value("UseIPv4")
o:value("UseIPv6")
o:value("UseIPv4v6")
o:value("UseIPv6v4")
o:value("ForceIP")
o:value("ForceIPv4")
o:value("ForceIPv6")
o:value("ForceIPv4v6")
o:value("ForceIPv6v4")

o = s:option(Value, "s_freedom_redirect", "%s - %s" % { "Freedom", translate("Redirect") } )
o:depends("protocol", "freedom")

o = s:option(Value, "s_freedom_user_level", "%s - %s" % { "Freedom", translate("User level") } )
o:depends("protocol", "freedom")
o.datatype = "uinteger"

o = s:option(Value, "s_freedom_fragment_packets", "%s - %s" % { "Freedom", translate("Fragment packets") },
	translate("Fragmentation method, e.g., 1-3, tlshello"))
o:depends("protocol", "freedom")

o = s:option(Value, "s_freedom_fragment_length", "%s - %s" % { "Freedom", translate("Fragment length") },
	translate("Fragment length range, e.g., 100-200"))
o:depends("protocol", "freedom")

o = s:option(Value, "s_freedom_fragment_interval", "%s - %s" % { "Freedom", translate("Fragment interval") },
	translate("Fragment interval range in ms, e.g., 10-20"))
o:depends("protocol", "freedom")

-- Settings - HTTP
o = s:option(Value, "s_http_server_address", "%s - %s" % { "HTTP", translate("Server address") } )
o:depends("protocol", "http")
o.datatype = "host"

o = s:option(Value, "s_http_server_port", "%s - %s" % { "HTTP", translate("Server port") } )
o:depends("protocol", "http")
o.datatype = "port"

o = s:option(Value, "s_http_account_user", "%s - %s" % { "HTTP", translate("User") } )
o:depends("protocol", "http")

o = s:option(Value, "s_http_account_pass", "%s - %s" % { "HTTP", translate("Password") } )
o:depends("protocol", "http")
o.password = true

-- Settings - Shadowsocks
o = s:option(Value, "s_shadowsocks_email", "%s - %s" % { "Shadowsocks", translate("Email") } )
o:depends("protocol", "shadowsocks")

o = s:option(Value, "s_shadowsocks_address", "%s - %s" % { "Shadowsocks", translate("Address") } )
o:depends("protocol", "shadowsocks")
o.datatype = "host"

o = s:option(Value, "s_shadowsocks_port", "%s - %s" % { "Shadowsocks", translate("Port") } )
o:depends("protocol", "shadowsocks")
o.datatype = "port"

o = s:option(ListValue, "s_shadowsocks_method", "%s - %s" % { "Shadowsocks", translate("Method") } )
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

o = s:option(Flag, "s_shadowsocks_ota", "%s - %s" % { "Shadowsocks", translate("OTA") })
o:depends("protocol", "shadowsocks")

-- Settings - Socks
o = s:option(Value, "s_socks_server_address", "%s - %s" % { "Socks", translate("Server address") })
o:depends("protocol", "socks")
o.datatype = "host"

o = s:option(Value, "s_socks_server_port", "%s - %s" % { "Socks", translate("Server port") })
o:depends("protocol", "socks")
o.datatype = "port"

o = s:option(Value, "s_socks_account_user", "%s - %s" % { "Socks", translate("User") })
o:depends("protocol", "socks")

o = s:option(Value, "s_socks_account_pass", "%s - %s" % { "Socks", translate("Password") })
o:depends("protocol", "socks")
o.password = true

o = s:option(Value, "s_socks_user_level", "%s - %s" % { "Socks", translate("User level") })
o:depends("protocol", "socks")
o.datatype = "uinteger"

-- Settings - VMess
o = s:option(Value, "s_vmess_address", "%s - %s" % { "VMess", translate("Address") })
o:depends("protocol", "vmess")
o.datatype = "host"

o = s:option(Value, "s_vmess_port", "%s - %s" % { "VMess", translate("Port") })
o:depends("protocol", "vmess")
o.datatype = "port"

o = s:option(Value, "s_vmess_user_id", "%s - %s" % { "VMess", translate("User ID") })
o:depends("protocol", "vmess")

o = s:option(Value, "s_vmess_user_alter_id", "%s - %s" % { "VMess", translate("Alter ID") })
o:depends("protocol", "vmess")
o.datatype = "and(uinteger, max(65535))"

o = s:option(ListValue, "s_vmess_user_security", "%s - %s" % { "VMess", translate("Security") })
o:depends("protocol", "vmess")
o:value("")
o:value("auto", translate("Auto"))
o:value("aes-128-gcm")
o:value("chacha20-poly1305")
o:value("none", translate("None"))

o = s:option(Value, "s_vmess_user_level", "%s - %s" % { "VMess", translate("User level") })
o:depends("protocol", "vmess")
o.datatype = "uinteger"

-- Settings - VLESS
o = s:option(Value, "s_vless_address", "%s - %s" % { "VLESS", translate("Address") })
o:depends("protocol", "vless")
o.datatype = "host"

o = s:option(Value, "s_vless_port", "%s - %s" % { "VLESS", translate("Port") })
o:depends("protocol", "vless")
o.datatype = "port"

o = s:option(Value, "s_vless_user_id", "%s - %s" % { "VLESS", translate("User ID") })
o:depends("protocol", "vless")

o = s:option(ListValue, "s_vless_flow", "%s - %s" % { "VLESS", translate("Flow") })
o:depends("protocol", "vless")
o:value("", translate("None"))
o:value("xtls-rprx-vision")
o:value("xtls-rprx-vision-udp443")

o = s:option(Value, "s_vless_encryption", "%s - %s" % { "VLESS", translate("Encryption") })
o:depends("protocol", "vless")
o.placeholder = "none"

o = s:option(Value, "s_vless_user_level", "%s - %s" % { "VLESS", translate("User level") })
o:depends("protocol", "vless")
o.datatype = "uinteger"

-- Settings - Trojan
o = s:option(Value, "s_trojan_address", "%s - %s" % { "Trojan", translate("Address") })
o:depends("protocol", "trojan")
o.datatype = "host"

o = s:option(Value, "s_trojan_port", "%s - %s" % { "Trojan", translate("Port") })
o:depends("protocol", "trojan")
o.datatype = "port"

o = s:option(Value, "s_trojan_password", "%s - %s" % { "Trojan", translate("Password") })
o:depends("protocol", "trojan")
o.password = true

o = s:option(Value, "s_trojan_level", "%s - %s" % { "Trojan", translate("User level") })
o:depends("protocol", "trojan")
o.datatype = "uinteger"

-- Settings - WireGuard
o = s:option(Value, "s_wireguard_secret_key", "%s - %s" % { "WireGuard", translate("Secret key") })
o:depends("protocol", "wireguard")
o.password = true

o = s:option(Value, "s_wireguard_address", "%s - %s" % { "WireGuard", translate("Address") },
	translate("WireGuard interface address, e.g., 10.0.0.2/24"))
o:depends("protocol", "wireguard")
o.datatype = "cidr"

o = s:option(Value, "s_wireguard_peer_public_key", "%s - %s" % { "WireGuard", translate("Peer public key") })
o:depends("protocol", "wireguard")

o = s:option(Value, "s_wireguard_peer_endpoint", "%s - %s" % { "WireGuard", translate("Peer endpoint") })
o:depends("protocol", "wireguard")
o.placeholder = "example.com:51820"

o = s:option(DynamicList, "s_wireguard_allowed_ips", "%s - %s" % { "WireGuard", translate("Allowed IPs") })
o:depends("protocol", "wireguard")
o.placeholder = "0.0.0.0/0"

o = s:option(Value, "s_wireguard_persistent_keepalive", "%s - %s" % { "WireGuard", translate("Persistent keepalive") })
o:depends("protocol", "wireguard")
o.datatype = "uinteger"
o.placeholder = "25"

o = s:option(Value, "s_wireguard_mtu", "%s - %s" % { "WireGuard", translate("MTU") })
o:depends("protocol", "wireguard")
o.datatype = "uinteger"
o.placeholder = "1420"

-- Settings - Loopback
o = s:option(Value, "s_loopback_inbound_tag", "%s - %s" % { "Loopback", translate("Inbound tag") },
	translate("Tag of the inbound to forward traffic to."))
o:depends("protocol", "loopback")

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

o = s:option(DynamicList, "ss_tls_alpn", "%s - %s" % { "TLS", "ALPN" })
o:depends("ss_security", "tls")
o.placeholder = "http/1.1"

o = s:option(Flag, "ss_tls_allow_insecure", "%s - %s" % { "TLS", translate("Allow insecure") })
o:depends("ss_security", "tls")

o = s:option(Flag, "ss_tls_allow_insecure_ciphers", "%s - %s" % { "TLS", translate("Allow insecure ciphers") })
o:depends("ss_security", "tls")

o = s:option(Flag, "ss_tls_disable_system_root", "%s - %s" % { "TLS", translate("Disable system root") })
o:depends("ss_security", "tls")

o = s:option(ListValue, "ss_tls_fingerprint", "%s - %s" % { "TLS", translate("Fingerprint") },
	translate("uTLS fingerprint for TLS client hello."))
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

o = s:option(Value, "ss_tls_min_version", "%s - %s" % { "TLS", translate("Min version") })
o:depends("ss_security", "tls")
o.placeholder = "1.0"

o = s:option(Value, "ss_tls_max_version", "%s - %s" % { "TLS", translate("Max version") })
o:depends("ss_security", "tls")
o.placeholder = "1.3"

o = s:option(Value, "ss_tls_cipher_suites", "%s - %s" % { "TLS", translate("Cipher suites") })
o:depends("ss_security", "tls")

o = s:option(Value, "ss_tls_pinned_peer_certificate_chain", "%s - %s" % { "TLS", translate("Pinned peer certificate chain") })
o:depends("ss_security", "tls")

-- Stream Settings - REALITY
o = s:option(Value, "ss_reality_server_name", "%s - %s" % { "REALITY", translate("Server name") })
o:depends("ss_security", "reality")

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

o = s:option(Value, "ss_reality_public_key", "%s - %s" % { "REALITY", translate("Public key") })
o:depends("ss_security", "reality")

o = s:option(Value, "ss_reality_short_id", "%s - %s" % { "REALITY", translate("Short ID") })
o:depends("ss_security", "reality")

o = s:option(Value, "ss_reality_spider_x", "%s - %s" % { "REALITY", translate("SpiderX") })
o:depends("ss_security", "reality")
o.placeholder = "/"

o = s:option(Flag, "ss_reality_show", "%s - %s" % { "REALITY", translate("Show debug") })
o:depends("ss_security", "reality")

-- Stream Settings - TCP
o = s:option(ListValue, "ss_tcp_header_type", "%s - %s" % { "TCP", translate("Header type") })
o:depends("ss_network", "tcp")
o:value("")
o:value("none", translate("None"))
o:value("http", "HTTP")

o = s:option(Value, "ss_tcp_header_request_version", "%s - %s" % { "TCP", translate("HTTP request version") })
o:depends("ss_tcp_header_type", "http")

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

o = s:option(Value, "ss_tcp_header_request_path", "%s - %s" % { "TCP", translate("Request path") })
o:depends("ss_tcp_header_type", "http")

o = s:option(DynamicList, "ss_tcp_header_request_headers", "%s - %s" % { "TCP", translate("Request headers") },
	translatef("A list of HTTP headers, format: <code>header=value</code>. eg: %s", "Host=www.bing.com"))
o:depends("ss_tcp_header_type", "http")

o = s:option(Value, "ss_tcp_header_response_version", "%s - %s" % { "TCP", translate("HTTP response version") })
o:depends("ss_tcp_header_type", "http")

o = s:option(Value, "ss_tcp_header_response_status", "%s - %s" % { "TCP", translate("HTTP response status") })
o:depends("ss_tcp_header_type", "http")

o = s:option(Value, "ss_tcp_header_response_reason", "%s - %s" % { "TCP", translate("HTTP response reason") })
o:depends("ss_tcp_header_type", "http")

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
o = s:option(Value, "ss_sockopt_mark", "%s - %s" % { translate("Sockopt"), translate("Mark") },
	translate("If transparent proxy is enabled, this option is ignored and will be set to 255."))
o.placeholder = "255"

o = s:option(ListValue, "ss_sockopt_tcp_fast_open", "%s - %s" % { translate("Sockopt"), translate("TCP fast open") })
o:value("")
o:value("0", translate("False"))
o:value("1", translate("True"))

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

o = s:option(Value, "ss_sockopt_interface", "%s - %s" % { translate("Sockopt"), translate("Interface") },
	translate("Bind outbound traffic to a specific network interface."))

o = s:option(Flag, "ss_sockopt_v6only", "%s - %s" % { translate("Sockopt"), translate("IPv6 only") })

o = s:option(Value, "ss_sockopt_dialer_proxy", "%s - %s" % { translate("Sockopt"), translate("Dialer proxy") },
	translate("Tag of the outbound to use as dialer proxy."))

-- Other Settings
o = s:option(Value, "tag", translate("Tag"))

o = s:option(Value, "proxy_settings_tag", "%s - %s" % { translate("Proxy settings"), translate("Tag") })

o = s:option(Flag, "mux_enabled", "%s - %s" % { translate("Mux"), translate("Enabled") })

o = s:option(Value, "mux_concurrency", "%s - %s" % { translate("Mux"), translate("Concurrency") })
o.datatype = "uinteger"
o.placeholder = "8"

o = s:option(Value, "mux_xudp_concurrency", "%s - %s" % { translate("Mux"), translate("XUDP concurrency") })
o.datatype = "uinteger"
o.placeholder = "8"

o = s:option(ListValue, "mux_xudp_proxy_udp443", "%s - %s" % { translate("Mux"), translate("XUDP proxy UDP 443") })
o:value("")
o:value("reject", translate("Reject"))
o:value("allow", translate("Allow"))
o:value("skip", translate("Skip"))

return m
