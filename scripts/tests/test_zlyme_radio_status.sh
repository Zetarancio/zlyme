#!/bin/sh
# Host checks for the read-only Wi-Fi and Bluetooth status lines.
# Neither command is asked to change the radio. Fixtures stand in for
# wpa_cli and dbus-send.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
# This CI test is strictly read-only: it calls only `zlyme-wifi link`
# and `zlyme-bluetooth status` against fixture paths and mock helpers.
# It does not enable, disable, scan, or change a radio.
WIFI="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi"
BT="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bluetooth"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail() {
	printf 'FAIL %s\n' "$1" >&2
	exit 1
}

mkdir -p "$work/bin" "$work/sys/wlan0" "$work/hci0"
cat > "$work/bin/wpa_cli" << 'EOF'
#!/bin/sh
printf '%s\n' "${ZLYME_WIFI_STATUS:-}"
exit "${ZLYME_WIFI_RC:-0}"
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
		ZLYME_WIFI_RC="${3:-0}" \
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
[ "$(link 1 '' 1)" = "wifi=unknown" ] || fail "a failed status read looked disconnected"
[ "$(link 1 'wpa_state=SCANNING')" = "wifi=disconnected" ] || fail "scanning is not disconnected"
[ "$(link 1 'wpa_state=NOT_A_STATE')" = "wifi=unknown" ] || fail "an unknown wpa_state looked disconnected"
[ "$(link 1 'wpa_state=INTERFACE_DISABLED')" = "wifi=off" ] || fail "a disabled interface looked disconnected"
[ "$(link 0 'wpa_state=COMPLETED')" = "wifi=connected" ] || fail "completed is not connected"
[ "$(link 1 'wpa_state=COMPLETED
wpa_state=DISCONNECTED')" = "wifi=unknown" ] || fail "conflicting wpa_state lines were accepted"
rmdir "$work/sys/wlan0"
[ "$(link 0 '')" = "wifi=unavailable" ] || fail "missing interface is not unavailable"
mkdir -p "$work/sys/wlan0"

own='object path "/org/bluez/hci0/dev_AA"
string "org.bluez.Device1"
string "Connected"
boolean true'
other='object path "/org/bluez/hci1/dev_BB"
string "org.bluez.Device1"
string "Connected"
boolean true
object path "/org/bluez/hci0/dev_AA"
string "org.bluez.MediaTransport1"
string "Connected"
boolean true'
quiet='object path "/org/bluez/hci0/dev_AA"
string "org.bluez.Device1"
string "Connected"
boolean false'
[ "$(bt "$work/missing" '' '')" = "bluetooth=unavailable" ] || fail "missing hci is not unavailable"
[ "$(bt "$work/hci0" 'variant boolean false' '')" = "bluetooth=off" ] || fail "powered false is not off"
[ "$(bt "$work/hci0" 'variant boolean true' "$quiet")" = "bluetooth=disconnected" ] || fail "powered with no device is not disconnected"
[ "$(bt "$work/hci0" 'variant boolean true' "$own")" = "bluetooth=connected" ] || fail "a connected device was missed"
[ "$(bt "$work/hci0" 'variant boolean true' "$other")" = "bluetooth=disconnected" ] || fail "another adapter looked connected"
carry='object path "/org/bluez/hci0/dev_AA"
string "org.bluez.Device1"
string "Connected"
object path "/org/bluez/hci1/dev_BB"
string "org.bluez.Device1"
boolean true'
bad='object path "/org/bluez/hci0/dev_AA"
string "org.bluez.Device1"
string "Connected"
boolean true boolean false'
[ "$(bt "$work/hci0" 'variant boolean true' "$carry")" = "bluetooth=disconnected" ] || fail "a pending Connected crossed objects"
[ "$(bt "$work/hci0" 'variant boolean true' "$bad")" = "bluetooth=disconnected" ] || fail "a malformed Connected looked true"
[ "$(bt "$work/hci0" 'variant boolean true
variant boolean false' '')" = "bluetooth=unknown" ] || fail "a mixed Powered reply looked on"
[ "$(bt "$work/hci0" '' '')" = "bluetooth=unknown" ] || fail "an empty adapter reply looked off"
grep -q 'zlyme-ctl' "$WIFI" && grep -n 'do_link' -A 30 "$WIFI" | grep -q 'zlyme-ctl' && fail "link reads the saved flag"

printf 'ok\n'
