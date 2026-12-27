#!/bin/sh
# Host fault injection for zlyme-wifi scan-details. No radio and no /storage writes.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
WIFI="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi"
fail() { echo "wifi-scan-states: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/sys/wlan0" "$work/empty"

cat >"$work/bin/wpa_cli" <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do
	case "$1" in
		-p|-i) shift 2 ;;
		*) break ;;
	esac
done
mode=${ZLYME_WPA_MODE:-ok}
case "$1" in
	status)
		case "$mode" in
			off|missing) exit 1 ;;
			unknown) sleep 2; exit 1 ;;
			*) printf 'wpa_state=DISCONNECTED\n' ;;
		esac
		;;
	scan)
		case "$mode" in
			refuse) printf 'FAIL\n'; exit 0 ;;
			scan-timeout) sleep 2; exit 1 ;;
			*)
				if [ -n "${ZLYME_SCAN_STAMP:-}" ]; then
					date +%s > "$ZLYME_SCAN_STAMP"
				fi
				printf 'OK\n'
				;;
		esac
		;;
	scan_results)
		case "$mode" in
			malformed) printf 'not a snapshot\n'; exit 0 ;;
			empty) printf 'bssid / frequency / signal level / flags / ssid\n'; exit 0 ;;
			*)
				if [ -n "${ZLYME_SCAN_STAMP:-}" ] && [ -f "$ZLYME_SCAN_STAMP" ]; then
					then=$(cat "$ZLYME_SCAN_STAMP")
					now=$(date +%s)
					if [ $((now - then)) -lt 1 ]; then
						printf 'early cache\n'
						exit 0
					fi
				fi
				printf 'bssid / frequency / signal level / flags / ssid\n00:11:22:33:44:55\t2412\t-40\t[WPA2-PSK]\tCafe\n'
				;;
		esac
		;;
	*) exit 1 ;;
esac
EOF
chmod 0755 "$work/bin/wpa_cli"

run() {
	PATH="$work/bin:$PATH" IFACE=wlan0 ZLYME_WIFI_SCAN_WAIT=0 \
		ZLYME_WIFI_SYS="$1" ZLYME_WPA_MODE="$2" ZLYME_WIFI_ACTIVE="${3:-0}" \
		"$WIFI" scan-details
}

out=$(run "$work/sys" ok 0) || fail "completed scan failed"
printf '%s\n' "$out" | head -n 1 | grep -qx 'bssid / frequency / signal level / flags / ssid' ||
	fail "completed scan omitted the snapshot header"
printf '%s\n' "$out" | grep -q $'\tCafe$' || fail "completed scan omitted the access point"

out=$(PATH="$work/bin:$PATH" IFACE=wlan0 ZLYME_WIFI_SYS="$work/sys" ZLYME_WPA_MODE=ok \
	ZLYME_WIFI_SCAN_WAIT=0 ZLYME_SCAN_STAMP="$work/stamp" "$WIFI" scan-details) &&
	fail "an immediate scan_results read was treated as a new snapshot"
printf '%s\n' "$out" | grep -qx 'wifi-scan=malformed' || fail "early cache was not rejected ($out)"
out=$(PATH="$work/bin:$PATH" IFACE=wlan0 ZLYME_WIFI_SYS="$work/sys" ZLYME_WPA_MODE=ok \
	ZLYME_WIFI_SCAN_WAIT=1 ZLYME_SCAN_STAMP="$work/stamp" "$WIFI" scan-details) ||
	fail "the collection window did not produce a snapshot"
printf '%s\n' "$out" | grep -q $'\tCafe$' || fail "the waited scan omitted the access point"

out=$(run "$work/sys" empty 0) || fail "a header with no stations failed"
[ "$(printf '%s\n' "$out" | wc -l)" -eq 1 ] || fail "an empty snapshot invented a station"

out=$(run "$work/sys" off 0) && fail "radio off was reported as a snapshot"
printf '%s\n' "$out" | grep -qx 'wifi-scan=radio-off' || fail "radio off was not classified ($out)"

out=$(run "$work/empty" missing 0) && fail "missing adapter was reported as a snapshot"
printf '%s\n' "$out" | grep -qx 'wifi-scan=adapter-missing' || fail "missing adapter was not classified ($out)"

out=$(run "$work/sys" unknown 1) && fail "a dead supplicant was reported as a snapshot"
printf '%s\n' "$out" | grep -qx 'wifi-scan=service-unavailable' || fail "service failure was not classified ($out)"

out=$(run "$work/sys" refuse 0) && fail "a refused scan was reported as a snapshot"
printf '%s\n' "$out" | grep -qx 'wifi-scan=request-refused' || fail "refused scan was not classified ($out)"

out=$(run "$work/sys" scan-timeout 0) && fail "a timed-out scan was reported as a snapshot"
printf '%s\n' "$out" | grep -qx 'wifi-scan=request-timed-out' || fail "timed-out scan was not classified ($out)"

mkdir -p "$work/no-timeout"
for cmd in sh sed awk grep sleep cat mkdir rm mv chmod tr wc head tail cut sort uniq \
	basename dirname mktemp od expr test [ printf kill; do
	src=$(command -v "$cmd") || continue
	ln -sf "$src" "$work/no-timeout/$cmd"
done
ln -sf "$work/bin/wpa_cli" "$work/no-timeout/wpa_cli"
out=$(PATH="$work/no-timeout" IFACE=wlan0 ZLYME_WIFI_SCAN_WAIT=0 \
	ZLYME_WIFI_SYS="$work/sys" ZLYME_WPA_MODE=ok ZLYME_WIFI_ACTIVE=0 \
	/bin/sh "$WIFI" scan-details) && fail "a missing timeout applet was reported as a snapshot"
printf '%s\n' "$out" | grep -qx 'wifi-scan=helper-missing' || fail "missing timeout was not classified ($out)"

out=$(run "$work/sys" malformed 0) && fail "a malformed snapshot was accepted"
printf '%s\n' "$out" | grep -qx 'wifi-scan=malformed' || fail "malformed snapshot was not classified ($out)"

echo "wifi-scan-states ok"
