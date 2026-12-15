#!/bin/sh
# Host checks for the read-only Wi-Fi and Bluetooth status lines.
# Neither command is asked to change the radio. Fixtures stand in for
# wpa_cli and dbus-send.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
WIFI="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi"
BT="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bluetooth"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() {
	printf 'FAIL %s\n' "$1" >&2
	exit 1
}

mkdir -p "$work/bin" "$work/sys/wlan0" "$work/hci"
cat > "$work/bin/wpa_cli" << 'EOF'
#!/bin/sh
printf '%s\n' "${ZLYME_WIFI_STATUS:-}"
EOF
cat > "$work/bin/dbus-send" << 'EOF'
#!/bin/sh
case "$*" in
	*Powered*)
		printf '%s\n' "${ZLYME_BT_POWER:-}"
		;;
	*GetManagedObjects*)
		printf '%s\n' "${ZLYME_BT_OBJECTS:-}"
		;;
	*)
		exit 1
		;;
esac
EOF
chmod 0755 "$work/bin/wpa_cli" "$work/bin/dbus-send"

link() {
	PATH="$work/bin:$PATH" \
		ZLYME_WIFI_SYS="$work/sys" \
		ZLYME_WIFI_ACTIVE="$1" \
		ZLYME_WIFI_STATUS="$2" \
		IFACE=wlan0 \
		"$WIFI" link
}

bt() {
	ZLYME_BT_HCI="$1" \
		ZLYME_BT_DBUS="$work/bin/dbus-send" \
		ZLYME_BT_POWER="$2" \
		ZLYME_BT_OBJECTS="$3" \
		"$BT" status
}

[ "$(link 0 '')" = "wifi=off" ] || fail "interface without supplicant is off"
[ "$(link 1 '')" = "wifi=disconnected" ] || fail "live supplicant without association is disconnected"
[ "$(ZLYME_WIFI_STATUS='wpa_state=SCANNING' link 1 'wpa_state=SCANNING')" = "wifi=disconnected" ] || fail "scanning is not connected"
[ "$(link 0 'wpa_state=COMPLETED')" = "wifi=connected" ] || fail "completed is not connected"
rmdir "$work/sys/wlan0"
[ "$(link 0 '')" = "wifi=unavailable" ] || fail "missing interface is not unavailable"
mkdir -p "$work/sys/wlan0"

[ "$(bt "$work/missing" '' '')" = "bluetooth=unavailable" ] || fail "missing hci is not unavailable"
[ "$(bt "$work/hci" 'variant boolean false' '')" = "bluetooth=off" ] || fail "powered false is not off"
[ "$(bt "$work/hci" 'variant boolean true' 'string "Connected"
boolean false')" = "bluetooth=disconnected" ] || fail "powered with no device is not disconnected"
[ "$(bt "$work/hci" 'variant boolean true' 'string "Connected"
boolean true')" = "bluetooth=connected" ] || fail "a connected device was missed"
[ "$(bt "$work/hci" '' '')" = "bluetooth=unknown" ] || fail "an empty adapter reply looked off"
grep -q 'zlyme-ctl' "$WIFI" && grep -n 'do_link' -A 30 "$WIFI" | grep -q 'zlyme-ctl' && fail "link reads the saved flag"

printf 'ok\n'
