#!/bin/sh
# Host checks for zlyme-wifi connect-psk. No radio and no /storage writes.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
WIFI="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi"
fail() { echo "wifi-connect: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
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

echo "wifi connect ok"
