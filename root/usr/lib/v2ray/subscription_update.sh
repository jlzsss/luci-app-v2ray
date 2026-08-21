#!/bin/sh
# V2Ray Subscription Update Script
# Usage: subscription_update.sh update <section> [restart]
#        subscription_update.sh update_all [restart]

NAME="v2ray"
LOG_TAG="v2ray-subscribe"
TIMEOUT=30
RETRY=3
TMP_DIR="/tmp/v2ray_subscribe"

log_info() {
	logger -p daemon.info -t "$LOG_TAG" "$1"
	echo "[info] $1"
}

log_err() {
	logger -p daemon.err -t "$LOG_TAG" "$1"
	echo "[error] $1" >&2
}

# Check dependencies
check_deps() {
	local has_downloader=0
	if command -v curl >/dev/null 2>&1; then
		has_downloader=1
		DOWNLOADER="curl"
	elif command -v wget >/dev/null 2>&1; then
		has_downloader=1
		DOWNLOADER="wget"
	fi

	if [ "$has_downloader" = "0" ]; then
		log_err "No downloader found (curl or wget required)"
		return 1
	fi

	if ! command -v base64 >/dev/null 2>&1; then
		log_err "base64 command not found"
		return 1
	fi

	return 0
}

# Download subscription content
download_content() {
	local url="$1"
	local user_agent="$2"
	local output="$3"
	local attempt=0

	while [ $attempt -lt $RETRY ]; do
		attempt=$((attempt + 1))
		log_info "Download attempt $attempt/$RETRY: ${url%%\?*}..."

		if [ "$DOWNLOADER" = "curl" ]; then
			curl -fsSL --connect-timeout "$TIMEOUT" --max-time $((TIMEOUT * 2)) \
				-H "User-Agent: $user_agent" \
				-o "$output" "$url" 2>/dev/null
		else
			wget -q --timeout="$TIMEOUT" \
				--header="User-Agent: $user_agent" \
				-O "$output" "$url" 2>/dev/null
		fi

		if [ $? -eq 0 ] && [ -s "$output" ]; then
			return 0
		fi

		sleep 2
	done

	log_err "Download failed after $RETRY attempts"
	return 1
}

# Decode base64 content if needed
decode_content() {
	local input="$1"
	local output="$2"

	# Check if content looks like base64 (no :// in first line)
	local first_line
	first_line=$(head -n1 "$input" | tr -d '\r\n')

	if echo "$first_line" | grep -qE "^(vmess|vless|trojan|ss)://"; then
		# Already plain links
		cp "$input" "$output"
		return 0
	fi

	# Try base64 decode
	base64 -d "$input" > "$output" 2>/dev/null
	if [ $? -eq 0 ] && [ -s "$output" ]; then
		# Verify decoded content has valid links
		if grep -qE "(vmess|vless|trojan|ss)://" "$output"; then
			return 0
		fi
	fi

	# Maybe it's a clash/mixed format, try as-is
	cp "$input" "$output"
	return 0
}

# URL decode function
urldecode() {
	local encoded="$1"
	printf '%b' "$(echo "$encoded" | sed 's/+/ /g; s/%\([0-9A-Fa-f][0-9A-Fa-f]\)/\\x\1/g')"
}

# Parse vmess link and create UCI outbound
parse_vmess() {
	local link="$1"
	local subscribe_tag="$2"

	local content
	content=$(echo "$link" | sed 's|^vmess://||')
	# Add padding if needed
	local mod=$((${#content} % 4))
	if [ $mod -eq 2 ]; then
		content="${content}=="
	elif [ $mod -eq 3 ]; then
		content="${content}="
	fi

	local decoded
	decoded=$(echo "$content" | base64 -d 2>/dev/null)
	if [ -z "$decoded" ]; then
		return 1
	fi

	# Parse JSON fields using grep/sed (avoid jq dependency)
	local add port id aid ps net type host path tls sni
	add=$(echo "$decoded" | grep -o '"add"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"add"[[:space:]]*:[[:space:]]*"//;s/"//')
	port=$(echo "$decoded" | grep -o '"port"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"port"[[:space:]]*:[[:space:]]*"//;s/"//')
	if [ -z "$port" ]; then
		port=$(echo "$decoded" | grep -o '"port"[[:space:]]*:[[:space:]]*[0-9]*' | sed 's/.*:[[:space:]]*//')
	fi
	id=$(echo "$decoded" | grep -o '"id"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"id"[[:space:]]*:[[:space:]]*"//;s/"//')
	aid=$(echo "$decoded" | grep -o '"aid"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"aid"[[:space:]]*:[[:space:]]*"//;s/"//')
	if [ -z "$aid" ]; then
		aid=$(echo "$decoded" | grep -o '"aid"[[:space:]]*:[[:space:]]*[0-9]*' | sed 's/.*:[[:space:]]*//')
	fi
	ps=$(echo "$decoded" | grep -o '"ps"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"ps"[[:space:]]*:[[:space:]]*"//;s/"//')
	net=$(echo "$decoded" | grep -o '"net"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"net"[[:space:]]*:[[:space:]]*"//;s/"//')
	type=$(echo "$decoded" | grep -o '"type"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"type"[[:space:]]*:[[:space:]]*"//;s/"//')
	host=$(echo "$decoded" | grep -o '"host"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"host"[[:space:]]*:[[:space:]]*"//;s/"//')
	path=$(echo "$decoded" | grep -o '"path"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"path"[[:space:]]*:[[:space:]]*"//;s/"//')
	tls=$(echo "$decoded" | grep -o '"tls"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"tls"[[:space:]]*:[[:space:]]*"//;s/"//')
	sni=$(echo "$decoded" | grep -o '"sni"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"sni"[[:space:]]*:[[:space:]]*"//;s/"//')

	if [ -z "$add" ] || [ -z "$port" ] || [ -z "$id" ]; then
		return 1
	fi

	[ -z "$ps" ] && ps="${add}:${port}"
	[ -z "$aid" ] && aid="0"
	[ -z "$net" ] && net="tcp"

	local sid
	sid=$(uci add v2ray outbound)
	uci set "v2ray.${sid}.alias=${ps}"
	uci set "v2ray.${sid}.protocol=vmess"
	uci set "v2ray.${sid}.s_vmess_address=${add}"
	uci set "v2ray.${sid}.s_vmess_port=${port}"
	uci set "v2ray.${sid}.s_vmess_user_id=${id}"
	uci set "v2ray.${sid}.s_vmess_user_alter_id=${aid}"
	uci set "v2ray.${sid}.s_vmess_user_security=auto"
	uci set "v2ray.${sid}.subscribe_tag=${subscribe_tag}"

	if [ "$tls" = "tls" ]; then
		uci set "v2ray.${sid}.ss_security=tls"
		if [ -n "$sni" ]; then
			uci set "v2ray.${sid}.ss_tls_server_name=${sni}"
		elif [ -n "$host" ]; then
			uci set "v2ray.${sid}.ss_tls_server_name=${host}"
		fi
	fi

	apply_network "$sid" "$net" "$type" "$path" "$host" "$tls"

	echo "$sid"
	return 0
}

# Parse vless link
parse_vless() {
	local link="$1"
	local subscribe_tag="$2"

	local rest
	rest=$(echo "$link" | sed 's|^vless://||')

	local id addr port params remark
	# Extract remark
	remark=$(echo "$rest" | grep -o '#.*$' | sed 's/^#//')
	[ -n "$remark" ] && remark=$(urldecode "$remark")
	rest=$(echo "$rest" | sed 's/#.*$//')

	# Extract id@addr:port?params
	id=$(echo "$rest" | sed 's/@.*//')
	rest=$(echo "$rest" | sed 's/^[^@]*@//')

	# Handle IPv6 [addr]:port
	if echo "$rest" | grep -q '^\['; then
		addr=$(echo "$rest" | sed 's/^\[\([^]]*\)\].*/\1/')
		port=$(echo "$rest" | sed 's/^\[[^]]*\]://; s/?.*//')
		params=$(echo "$rest" | grep -o '?.*$' | sed 's/^?//')
	else
		addr=$(echo "$rest" | sed 's/:.*//')
		port=$(echo "$rest" | sed 's/^[^:]*://; s/?.*//')
		params=$(echo "$rest" | grep -o '?.*$' | sed 's/^?//')
	fi

	if [ -z "$id" ] || [ -z "$addr" ] || [ -z "$port" ]; then
		return 1
	fi

	[ -z "$remark" ] && remark="${addr}:${port}"

	# Parse query params
	local net path host security sni flow fp pbk sid_param spx
	net=$(echo "$params" | tr '&' '\n' | grep '^type=' | cut -d= -f2)
	path=$(echo "$params" | tr '&' '\n' | grep '^path=' | cut -d= -f2)
	host=$(echo "$params" | tr '&' '\n' | grep '^host=' | cut -d= -f2)
	security=$(echo "$params" | tr '&' '\n' | grep '^security=' | cut -d= -f2)
	sni=$(echo "$params" | tr '&' '\n' | grep '^sni=' | cut -d= -f2)
	flow=$(echo "$params" | tr '&' '\n' | grep '^flow=' | cut -d= -f2)
	fp=$(echo "$params" | tr '&' '\n' | grep '^fp=' | cut -d= -f2)
	pbk=$(echo "$params" | tr '&' '\n' | grep -E '^(pbk|publicKey)=' | cut -d= -f2)
	sid_param=$(echo "$params" | tr '&' '\n' | grep -E '^(sid|shortId)=' | cut -d= -f2)
	spx=$(echo "$params" | tr '&' '\n' | grep -E '^(spx|spiderX)=' | cut -d= -f2)

	[ -n "$path" ] && path=$(urldecode "$path")
	[ -n "$host" ] && host=$(urldecode "$host")
	[ -z "$net" ] && net="tcp"

	local sid
	sid=$(uci add v2ray outbound)
	uci set "v2ray.${sid}.alias=${remark}"
	uci set "v2ray.${sid}.protocol=vless"
	uci set "v2ray.${sid}.s_vless_address=${addr}"
	uci set "v2ray.${sid}.s_vless_port=${port}"
	uci set "v2ray.${sid}.s_vless_user_id=${id}"
	uci set "v2ray.${sid}.s_vless_encryption=none"
	uci set "v2ray.${sid}.subscribe_tag=${subscribe_tag}"

	[ -n "$flow" ] && uci set "v2ray.${sid}.s_vless_flow=${flow}"

	if [ "$security" = "tls" ]; then
		uci set "v2ray.${sid}.ss_security=tls"
		[ -n "$sni" ] && uci set "v2ray.${sid}.ss_tls_server_name=${sni}"
		[ -n "$fp" ] && uci set "v2ray.${sid}.ss_tls_fingerprint=${fp}"
	elif [ "$security" = "reality" ]; then
		uci set "v2ray.${sid}.ss_security=reality"
		[ -n "$sni" ] && uci set "v2ray.${sid}.ss_reality_server_name=${sni}"
		[ -n "$fp" ] && uci set "v2ray.${sid}.ss_reality_fingerprint=${fp}"
		[ -n "$pbk" ] && uci set "v2ray.${sid}.ss_reality_public_key=${pbk}"
		[ -n "$sid_param" ] && uci set "v2ray.${sid}.ss_reality_short_id=${sid_param}"
		[ -n "$spx" ] && uci set "v2ray.${sid}.ss_reality_spider_x=${spx}"
	fi

	apply_network "$sid" "$net" "" "$path" "$host" "$security"

	echo "$sid"
	return 0
}

# Parse trojan link
parse_trojan() {
	local link="$1"
	local subscribe_tag="$2"

	local rest
	rest=$(echo "$link" | sed 's|^trojan://||')

	local password addr port params remark
	remark=$(echo "$rest" | grep -o '#.*$' | sed 's/^#//')
	[ -n "$remark" ] && remark=$(urldecode "$remark")
	rest=$(echo "$rest" | sed 's/#.*$//')

	password=$(echo "$rest" | sed 's/@.*//')
	rest=$(echo "$rest" | sed 's/^[^@]*@//')

	if echo "$rest" | grep -q '^\['; then
		addr=$(echo "$rest" | sed 's/^\[\([^]]*\)\].*/\1/')
		port=$(echo "$rest" | sed 's/^\[[^]]*\]://; s/?.*//')
		params=$(echo "$rest" | grep -o '?.*$' | sed 's/^?//')
	else
		addr=$(echo "$rest" | sed 's/:.*//')
		port=$(echo "$rest" | sed 's/^[^:]*://; s/?.*//')
		params=$(echo "$rest" | grep -o '?.*$' | sed 's/^?//')
	fi

	if [ -z "$password" ] || [ -z "$addr" ] || [ -z "$port" ]; then
		return 1
	fi

	[ -z "$remark" ] && remark="${addr}:${port}"
	password=$(urldecode "$password")

	local sni net path host
	sni=$(echo "$params" | tr '&' '\n' | grep '^sni=' | cut -d= -f2)
	net=$(echo "$params" | tr '&' '\n' | grep '^type=' | cut -d= -f2)
	path=$(echo "$params" | tr '&' '\n' | grep '^path=' | cut -d= -f2)
	host=$(echo "$params" | tr '&' '\n' | grep '^host=' | cut -d= -f2)
	[ -n "$path" ] && path=$(urldecode "$path")
	[ -n "$host" ] && host=$(urldecode "$host")
	[ -z "$net" ] && net="tcp"

	local sid
	sid=$(uci add v2ray outbound)
	uci set "v2ray.${sid}.alias=${remark}"
	uci set "v2ray.${sid}.protocol=trojan"
	uci set "v2ray.${sid}.s_trojan_address=${addr}"
	uci set "v2ray.${sid}.s_trojan_port=${port}"
	uci set "v2ray.${sid}.s_trojan_password=${password}"
	uci set "v2ray.${sid}.ss_security=tls"
	uci set "v2ray.${sid}.subscribe_tag=${subscribe_tag}"

	[ -n "$sni" ] && uci set "v2ray.${sid}.ss_tls_server_name=${sni}"

	apply_network "$sid" "$net" "" "$path" "$host" "tls"

	echo "$sid"
	return 0
}

# Parse shadowsocks link
parse_shadowsocks() {
	local link="$1"
	local subscribe_tag="$2"

	local rest
	rest=$(echo "$link" | sed 's|^ss://||')

	local remark
	remark=$(echo "$rest" | grep -o '#.*$' | sed 's/^#//')
	[ -n "$remark" ] && remark=$(urldecode "$remark")
	rest=$(echo "$rest" | sed 's/#.*$//')

	local method password addr port

	# Format: base64(method:password)@addr:port
	if echo "$rest" | grep -q '@'; then
		local userinfo serverinfo
		userinfo=$(echo "$rest" | sed 's/@.*//')
		serverinfo=$(echo "$rest" | sed 's/^[^@]*@//')

		# Try decode userinfo
		local decoded_user
		decoded_user=$(echo "$userinfo" | base64 -d 2>/dev/null)
		if [ -n "$decoded_user" ] && echo "$decoded_user" | grep -q ':'; then
			method=$(echo "$decoded_user" | cut -d: -f1)
			password=$(echo "$decoded_user" | cut -d: -f2-)
		else
			method=$(echo "$userinfo" | cut -d: -f1)
			password=$(echo "$userinfo" | cut -d: -f2-)
		fi

		if echo "$serverinfo" | grep -q '^\['; then
			addr=$(echo "$serverinfo" | sed 's/^\[\([^]]*\)\].*/\1/')
			port=$(echo "$serverinfo" | sed 's/^\[[^]]*\]://; s/?.*//')
		else
			addr=$(echo "$serverinfo" | sed 's/:.*//; s/?.*//')
			port=$(echo "$serverinfo" | sed 's/^[^:]*://; s/?.*//')
		fi
	else
		# Full base64 format: base64(method:password@addr:port)
		local mod=$((${#rest} % 4))
		if [ $mod -eq 2 ]; then rest="${rest}=="; elif [ $mod -eq 3 ]; then rest="${rest}="; fi
		local decoded
		decoded=$(echo "$rest" | base64 -d 2>/dev/null)
		if [ -z "$decoded" ]; then
			return 1
		fi
		method=$(echo "$decoded" | sed 's/:[^@]*@.*//')
		password=$(echo "$decoded" | sed 's/^[^:]*://; s/@.*//')
		local server_part
		server_part=$(echo "$decoded" | sed 's/^[^@]*@//')
		addr=$(echo "$server_part" | sed 's/:.*//')
		port=$(echo "$server_part" | sed 's/^[^:]*://')
	fi

	if [ -z "$method" ] || [ -z "$password" ] || [ -z "$addr" ] || [ -z "$port" ]; then
		return 1
	fi

	[ -z "$remark" ] && remark="${addr}:${port}"

	local sid
	sid=$(uci add v2ray outbound)
	uci set "v2ray.${sid}.alias=${remark}"
	uci set "v2ray.${sid}.protocol=shadowsocks"
	uci set "v2ray.${sid}.s_shadowsocks_address=${addr}"
	uci set "v2ray.${sid}.s_shadowsocks_port=${port}"
	uci set "v2ray.${sid}.s_shadowsocks_method=${method}"
	uci set "v2ray.${sid}.s_shadowsocks_password=${password}"
	uci set "v2ray.${sid}.subscribe_tag=${subscribe_tag}"

	echo "$sid"
	return 0
}

# Apply network/stream settings
apply_network() {
	local sid="$1"
	local net="$2"
	local type="$3"
	local path="$4"
	local host="$5"
	local security="$6"

	case "$net" in
		tcp)
			uci set "v2ray.${sid}.ss_network=tcp"
			if [ "$type" = "http" ]; then
				uci set "v2ray.${sid}.ss_tcp_header_type=http"
				if [ -n "$host" ]; then
					uci add_list "v2ray.${sid}.ss_tcp_header_request_headers=Host=${host}"
				fi
			fi
			;;
		ws)
			uci set "v2ray.${sid}.ss_network=ws"
			[ -n "$path" ] && uci set "v2ray.${sid}.ss_websocket_path=${path}"
			if [ -n "$host" ]; then
				uci add_list "v2ray.${sid}.ss_websocket_headers=Host=${host}"
				if [ "$security" = "tls" ]; then
					uci set "v2ray.${sid}.ss_tls_server_name=${host}"
				fi
			fi
			;;
		kcp|mkcp)
			uci set "v2ray.${sid}.ss_network=kcp"
			[ -n "$type" ] && uci set "v2ray.${sid}.ss_kcp_header_type=${type}"
			;;
		http|h2)
			uci set "v2ray.${sid}.ss_network=http"
			[ -n "$path" ] && uci set "v2ray.${sid}.ss_http_path=${path}"
			if [ -n "$host" ]; then
				uci add_list "v2ray.${sid}.ss_http_host=${host}"
			fi
			;;
		grpc)
			uci set "v2ray.${sid}.ss_network=grpc"
			[ -n "$path" ] && uci set "v2ray.${sid}.ss_grpc_service_name=${path}"
			;;
		quic)
			uci set "v2ray.${sid}.ss_network=quic"
			[ -n "$type" ] && uci set "v2ray.${sid}.ss_quic_header_type=${type}"
			[ -n "$path" ] && uci set "v2ray.${sid}.ss_quic_key=${path}"
			;;
		httpupgrade)
			uci set "v2ray.${sid}.ss_network=httpupgrade"
			[ -n "$path" ] && uci set "v2ray.${sid}.ss_httpupgrade_path=${path}"
			[ -n "$host" ] && uci set "v2ray.${sid}.ss_httpupgrade_host=${host}"
			;;
		*)
			uci set "v2ray.${sid}.ss_network=tcp"
			;;
	esac
}

# Filter node by keyword
should_filter() {
	local remark="$1"
	local filter_mode="$2"
	local discard_list="$3"
	local keep_list="$4"

	[ "$filter_mode" = "0" ] && return 1

	case "$filter_mode" in
		1)
			# Discard list mode
			for kw in $discard_list; do
				if echo "$remark" | grep -qi "$kw"; then
					return 0
				fi
			done
			return 1
			;;
		2)
			# Keep list mode
			for kw in $keep_list; do
				if echo "$remark" | grep -qi "$kw"; then
					return 1
				fi
			done
			return 0
			;;
		3)
			# Discard first, then keep
			for kw in $discard_list; do
				if echo "$remark" | grep -qi "$kw"; then
					return 0
				fi
			done
			if [ -n "$keep_list" ]; then
				for kw in $keep_list; do
					if echo "$remark" | grep -qi "$kw"; then
						return 1
					fi
				done
				return 0
			fi
			return 1
			;;
		4)
			# Keep first, then discard
			if [ -n "$keep_list" ]; then
				for kw in $keep_list; do
					if echo "$remark" | grep -qi "$kw"; then
						return 1
					fi
				done
			fi
			for kw in $discard_list; do
				if echo "$remark" | grep -qi "$kw"; then
					return 0
				fi
			done
			if [ -n "$keep_list" ]; then
				return 0
			fi
			return 1
			;;
	esac
	return 1
}

# Delete old subscribed nodes for a section
delete_old_nodes() {
	local subscribe_tag="$1"
	local outbounds
	outbounds=$(uci get "v2ray.main.outbounds" 2>/dev/null)

	local new_outbounds=""
	local deleted_tags=""

	# NOTE: do NOT use "uci foreach" here, it runs the block in a subshell
	# where local variables (e.g. deleted_tags) are NOT propagated back.
	local sections sid
	sections=$(uci -q show v2ray | grep '=outbound$' | sed 's/^v2ray\.\([^=]*\)=outbound$/\1/')

	for sid in $sections; do
		local _st
		_st=$(uci -q get "v2ray.${sid}.subscribe_tag")
		if [ "$_st" = "$subscribe_tag" ]; then
			local _tag
			_tag=$(uci -q get "v2ray.${sid}.tag")
			# If node has no explicit tag, V2Ray uses section name as tag
			[ -z "$_tag" ] && _tag="$sid"
			deleted_tags="$deleted_tags $_tag"
			uci -q delete "v2ray.${sid}"
		fi
	done

	# Rebuild outbounds list
	for sid in $outbounds; do
		if uci get "v2ray.${sid}" >/dev/null 2>&1; then
			if [ -z "$new_outbounds" ]; then
				new_outbounds="$sid"
			else
				new_outbounds="$new_outbounds $sid"
			fi
		fi
	done

	uci set "v2ray.main.outbounds=$new_outbounds"

	# Clean up routing rules that reference deleted tags
	if [ -n "$deleted_tags" ]; then
		# Get fallback tag from first remaining outbound
		local fallback_tag=""
		for sid in $new_outbounds; do
			fallback_tag=$(uci get "v2ray.${sid}.tag" 2>/dev/null)
			if [ -n "$fallback_tag" ]; then
				break
			fi
			# If no explicit tag, use section name
			fallback_tag="$sid"
			break
		done

		# Update routing rules that reference deleted tags
		local rules rule
		rules=$(uci -q show v2ray | grep '=routing_rule$' | sed 's/^v2ray\.\([^=]*\)=routing_rule$/\1/')
		for rule in $rules; do
			local _ot
			_ot=$(uci -q get "v2ray.${rule}.outbound_tag")
			if [ -n "$_ot" ]; then
				local dt
				for dt in $deleted_tags; do
					if [ "$_ot" = "$dt" ]; then
						if [ -n "$fallback_tag" ]; then
							uci -q set "v2ray.${rule}.outbound_tag=$fallback_tag"
						else
							uci -q delete "v2ray.${rule}.outbound_tag"
						fi
						break
					fi
				done
			fi
		done
	fi
}

# Update a single subscription
update_subscription() {
	local section="$1"
	local restart="${2:-0}"

	local enabled url remark user_agent filter_mode
	local filter_discard_list filter_keep_list

	enabled=$(uci get "v2ray.${section}.enabled" 2>/dev/null)
	if [ "$enabled" != "1" ]; then
		log_info "Subscription $section is disabled, skip"
		return 0
	fi

	url=$(uci get "v2ray.${section}.url" 2>/dev/null)
	if [ -z "$url" ]; then
		log_err "Subscription $section has no URL"
		uci set "v2ray.${section}.status=failed"
		uci commit v2ray
		return 1
	fi

	remark=$(uci get "v2ray.${section}.remark" 2>/dev/null)
	[ -z "$remark" ] && remark="$section"

	# Get user agent (per-subscription or global)
	user_agent=$(uci get "v2ray.${section}.user_agent" 2>/dev/null)
	if [ -z "$user_agent" ]; then
		user_agent=$(uci get "v2ray.@global_subscribe[0].user_agent" 2>/dev/null)
	fi
	[ -z "$user_agent" ] && user_agent="v2rayN/9.99"

	# Get filter settings
	filter_mode=$(uci get "v2ray.${section}.filter_mode" 2>/dev/null)
	if [ "$filter_mode" = "5" ] || [ -z "$filter_mode" ]; then
		filter_mode=$(uci get "v2ray.@global_subscribe[0].filter_mode" 2>/dev/null)
		[ -z "$filter_mode" ] && filter_mode="0"
	fi
	filter_discard_list=$(uci get "v2ray.${section}.filter_discard_list" 2>/dev/null)
	if [ -z "$filter_discard_list" ]; then
		filter_discard_list=$(uci get "v2ray.@global_subscribe[0].filter_discard_list" 2>/dev/null)
	fi
	filter_keep_list=$(uci get "v2ray.${section}.filter_keep_list" 2>/dev/null)
	if [ -z "$filter_keep_list" ]; then
		filter_keep_list=$(uci get "v2ray.@global_subscribe[0].filter_keep_list" 2>/dev/null)
	fi

	log_info "Updating subscription: $remark"
	uci set "v2ray.${section}.status=updating"
	uci commit v2ray

	# Create temp dir
	mkdir -p "$TMP_DIR"
	local raw_file="$TMP_DIR/${section}_raw"
	local decoded_file="$TMP_DIR/${section}_decoded"

	# Download
	if ! download_content "$url" "$user_agent" "$raw_file"; then
		log_err "Failed to download subscription: $remark"
		uci set "v2ray.${section}.status=failed"
		uci set "v2ray.${section}.last_update=$(date '+%Y-%m-%d %H:%M:%S')"
		uci commit v2ray
		rm -rf "$TMP_DIR"
		return 1
	fi

	# Decode
	decode_content "$raw_file" "$decoded_file"

	if [ ! -s "$decoded_file" ]; then
		log_err "Empty content after decode: $remark"
		uci set "v2ray.${section}.status=failed"
		uci set "v2ray.${section}.last_update=$(date '+%Y-%m-%d %H:%M:%S')"
		uci commit v2ray
		rm -rf "$TMP_DIR"
		return 1
	fi

	# Delete old nodes
	delete_old_nodes "$section"

	# Parse and import nodes
	local node_count=0
	local added_sections=""

	while IFS= read -r line; do
		# Remove carriage returns
		line=$(echo "$line" | tr -d '\r')
		[ -z "$line" ] && continue

		local sid=""
		case "$line" in
			vmess://*)
				sid=$(parse_vmess "$line" "$section")
				;;
			vless://*)
				sid=$(parse_vless "$line" "$section")
				;;
			trojan://*)
				sid=$(parse_trojan "$line" "$section")
				;;
			ss://*)
				sid=$(parse_shadowsocks "$line" "$section")
				;;
		esac

		if [ -n "$sid" ]; then
			# Apply keyword filter
			local alias
			alias=$(uci get "v2ray.${sid}.alias" 2>/dev/null)
			if should_filter "$alias" "$filter_mode" "$filter_discard_list" "$filter_keep_list"; then
				uci delete "v2ray.${sid}" 2>/dev/null
				continue
			fi
			node_count=$((node_count + 1))
			added_sections="$added_sections $sid"
		fi
	done < "$decoded_file"

	# Add new nodes to outbounds list
	if [ -n "$added_sections" ]; then
		local current_outbounds
		current_outbounds=$(uci get "v2ray.main.outbounds" 2>/dev/null)
		for sid in $added_sections; do
			current_outbounds="$current_outbounds $sid"
		done
		uci set "v2ray.main.outbounds=$current_outbounds"
	fi

	# Update status
	uci set "v2ray.${section}.node_count=$node_count"
	uci set "v2ray.${section}.last_update=$(date '+%Y-%m-%d %H:%M:%S')"
	uci set "v2ray.${section}.status=success"
	uci commit v2ray

	log_info "Subscription $remark: imported $node_count node(s)"

	# Cleanup
	rm -rf "$TMP_DIR"

	# Restart service if requested
	if [ "$restart" = "1" ] && [ "$node_count" -gt 0 ]; then
		log_info "Restarting v2ray service..."
		/etc/init.d/v2ray restart >/dev/null 2>&1 &
	fi

	return 0
}

# Update all subscriptions
# NOTE: do NOT use "uci foreach" here, it runs the block in a subshell
# where shell functions and variables (e.g. DOWNLOADER) are NOT inherited.
update_all() {
	local restart="${1:-0}"
	local ret=0
	local sections section

	sections=$(uci -q show v2ray | grep '=subscribe_list$' | sed 's/^v2ray\.\([^=]*\)=subscribe_list$/\1/')

	if [ -z "$sections" ]; then
		log_err "No subscription found"
		return 1
	fi

	for section in $sections; do
		# Skip restarting service for each subscription; do it once at the end
		update_subscription "$section" 0 || ret=$?
	done

	# Restart service only once after all subscriptions updated
	if [ "$restart" = "1" ]; then
		log_info "Restarting v2ray service..."
		/etc/init.d/v2ray restart >/dev/null 2>&1 &
	fi

	return $ret
}

# Main
case "${1:-}" in
	update)
		if [ -z "${2:-}" ]; then
			echo "Usage: $0 update <section> [restart]"
			exit 1
		fi
		check_deps || exit 1
		update_subscription "$2" "${3:-0}"
		;;
	update_all)
		check_deps || exit 1
		update_all "${2:-0}"
		;;
	*)
		echo "V2Ray Subscription Update Script"
		echo "Usage:"
		echo "  $0 update <section> [restart]  - Update single subscription"
		echo "  $0 update_all [restart]        - Update all subscriptions"
		exit 1
		;;
esac

exit $?
