#!/bin/sh
# Joining, forgetting and rejoining a saved Wi-Fi network.
# CI: no. Hosted runners refuse the user namespace of the radio sandbox.
set -eu
isolated=1
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# Join with a passphrase
(
fresh
WIFI="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi"
bin=$work/bin
mkdir -p "$bin" /sys/class/net/lo
log=$work/wpa.log
: >"$log"

cat >"$bin/wpa_cli" <<'EOF'
#!/bin/sh
# Drop -p/-i so the recorded command is the wpa verb.
while [ $# -gt 0 ]; do
	case "$1" in
		-p|-i) shift 2 ;;
		*) break ;;
	esac
done
printf 'argv:%s\n' "$*" >> "$ZLYME_WPA_LOG"
if [ $# -eq 0 ]; then
	while IFS= read -r line; do
		printf 'stdin:%s\n' "$line" >> "$ZLYME_WPA_LOG"
		case "$line" in
			quit) exit 0 ;;
			'set_network '*' psk '*)
				[ "${ZLYME_WPA_PSK_OK:-1}" = 1 ] && printf 'OK\n' || printf 'FAIL\n'
				;;
			*) printf 'OK\n' ;;
		esac
	done
	exit 0
fi
case "$1" in
	add_network) printf '3\n' ;;
	list_networks) printf 'network id / ssid / bssid / flags\n' ;;
	status)
		printf 'wpa_state=COMPLETED\n'
		printf 'ssid=%s\n' "${ZLYME_WPA_SSID:-Local}"
		;;
	set_network|select_network|save_config)
		[ "${ZLYME_WPA_OK:-1}" = 1 ] && printf 'OK\n' || printf 'FAIL\n'
		;;
	*) printf 'OK\n' ;;
esac
EOF
cat >"$bin/udhcpc" <<'EOF'
#!/bin/sh
exit 0
EOF
cat >"$bin/start-stop-daemon" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod 0755 "$bin/wpa_cli" "$bin/udhcpc" "$bin/start-stop-daemon"

run_psk() {
	PATH="$bin:$PATH" IFACE=lo ZLYME_WPA_LOG="$log" \
		ZLYME_WPA_OK="${ZLYME_WPA_OK:-1}" ZLYME_WPA_PSK_OK="${ZLYME_WPA_PSK_OK:-1}" \
		ZLYME_WPA_SSID="${ZLYME_WPA_SSID:-Local}" \
		"$WIFI" connect-psk Local
}

printf '%s\n' 'secretpsk' | run_psk || fail "connect-psk failed on the success path"
grep -q 'secretpsk' "$log" || fail "passphrase was not delivered on wpa_cli stdin"
grep -q 'argv:.*secretpsk' "$log" && fail "passphrase appeared in wpa_cli argv"
grep -q 'argv:set_network 3 key_mgmt WPA-PSK' "$log" || fail "key_mgmt was not set"
grep -q 'argv:select_network 3' "$log" || fail "profile was not selected"
grep -q 'argv:save_config' "$log" || fail "save_config was not called"

: >"$log"
if printf '%s\n' 'secretpsk' | ZLYME_WPA_PSK_OK=0 run_psk; then
	fail "connect-psk succeeded after a failed psk assignment"
fi

: >"$log"
if printf '%s\n' 'secretpsk' | ZLYME_WPA_OK=0 run_psk; then
	fail "connect-psk succeeded after a failed set_network or save"
fi
)

# Forget one saved profile
(
fresh
WIFI="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi"
bin=$work/bin
mkdir -p "$bin"
store=$work/networks
log=$work/wpa.log
: >"$log"

write_store() {
	cat >"$store" <<'EOF'
network id / ssid / bssid / flags
3	dup	any	
7	dup	any	
9	solo	any	
11		any	[P2P-PERSISTENT]
EOF
}

cat >"$bin/wpa_cli" <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do
	case "$1" in
		-p|-i) shift 2 ;;
		*) break ;;
	esac
done
printf 'argv:%s\n' "$*" >> "$ZLYME_WPA_LOG"
case "$1" in
	list_networks)
		cat "$ZLYME_WPA_STORE"
		;;
	remove_network)
		id=$2
		awk -F '\t' -v id="$id" 'NR == 1 { print; next } $1 != id { print }' \
			"$ZLYME_WPA_STORE" > "$ZLYME_WPA_STORE.next"
		mv "$ZLYME_WPA_STORE.next" "$ZLYME_WPA_STORE"
		printf 'OK\n'
		;;
	save_config)
		printf 'OK\n'
		;;
	log_level)
		if [ $# -ge 2 ]; then
			printf '%s\n' "$2" > "$ZLYME_WPA_STORE.level"
			printf 'OK\n'
		elif [ -f "$ZLYME_WPA_STORE.level" ]; then
			printf 'Current log level: %s\n' "$(cat "$ZLYME_WPA_STORE.level")"
		else
			printf 'Current log level: INFO\n'
		fi
		;;
	*)
		printf 'OK\n'
		;;
esac
EOF
chmod 0755 "$bin/wpa_cli"

run_wifi() {
	PATH="$bin:$PATH" IFACE=lo ZLYME_WPA_LOG="$log" ZLYME_WPA_STORE="$store" \
		"$WIFI" "$@"
}

write_store
if run_wifi forget-id 7 other; then
	fail "forget-id accepted a mismatched SSID"
fi
grep -q "$(printf '7\tdup\t')" "$store" || fail "mismatched SSID removed the saved profile"

write_store
run_wifi forget-id 7 dup || fail "forget-id refused the selected duplicate SSID"
grep -q "$(printf '7\tdup\t')" "$store" && fail "selected profile remained after forget-id"
grep -q "$(printf '3\tdup\t')" "$store" || fail "duplicate SSID removed the other profile"
grep -q "$(printf '9\tsolo\t')" "$store" || fail "unrelated profile was removed"

write_store
if run_wifi forget-id 11 ''; then
	fail "forget-id accepted an empty SSID"
fi
if run_wifi forget-id 11 p2p; then
	fail "forget-id removed a P2P-persistent profile"
fi
grep -q "$(printf '11\t')" "$store" || fail "P2P-persistent profile disappeared"

write_store
if run_wifi forget-id 99 dup; then
	fail "forget-id accepted a missing profile id"
fi

[ "$(run_wifi log-level)" = warning ] || fail "default diagnostics level was not warning"
run_wifi log-level debug || fail "debug diagnostics were refused"
[ "$(run_wifi log-level)" = debug ] || fail "debug diagnostics were not read back"
run_wifi log-level warning || fail "warning diagnostics were refused"
[ "$(run_wifi log-level)" = warning ] || fail "warning diagnostics were not read back"
if run_wifi log-level info; then
	fail "obsolete info diagnostics level was accepted"
fi
)

# Rejoin only the named profile
(
fresh
mkdir -p "$work/owner"
cat > "$work/owner/wpa_cli" <<'EOF'
#!/bin/sh
shift 4
if [ "$1" = list_networks ]; then
	printf 'network id / ssid / bssid / flags\n7\t01\tany\t\n'
else
	printf '%s\n' "$*" > "$0.unexpected"
	exit 1
fi
EOF
chmod +x "$work/owner/wpa_cli"
if PATH="$work/owner:$PATH" "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi" reconnect 7 1; then
	fail "owner accepted the wrong numeric-looking SSID"
fi
[ ! -e "$work/owner/wpa_cli.unexpected" ] || fail "owner attempted to select the wrong profile"
)

echo "$suite ok"
