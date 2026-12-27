#!/bin/sh
# Host checks for the established radio enable/disable helpers.
# These fixtures do not touch a live radio.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
RADIOS="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-radios"
BT="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bluetooth"
WIFI="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi"
COMBO="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-combo"
BTINIT="$ROOT/package/system/nextui/zlyme/bt_init.sh"
WIFIINIT="$ROOT/package/system/nextui/zlyme/wifi_init.sh"
fail() { echo "radio-lifecycle: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/init" "$work/run" "$work/state" "$work/rfkill/rfkill0" \
	"$work/rfkill/rfkill1" "$work/hci0" "$work/bbpath" "$work/sbin" \
	/sys/class/net/wlan0
BB=${ZLYME_TEST_BUSYBOX:-/tmp/zlyme-bb-host/busybox}
[ -x "$BB" ] || fail "BusyBox ash 1.38 is required at $BB"
ln -sf "$BB" "$work/bbpath/timeout"
ln -sf "$BB" "$work/bbpath/flock"
PATH="$work/bin:$work/bbpath:$PATH"

export ZLYME_WIFI_S30="$work/init/S30wifi"
export ZLYME_BT_S35="$work/init/S35btusb"
export ZLYME_BT_S40="$work/init/S40bluetoothd"
export ZLYME_BT_LOCK="$work/enable.lock"
export ZLYME_BT_HCI="$work/hci0"
export ZLYME_CTL_STATE="$work/state"
export ZLYME_RADIO_LOG="$work/order.log"
export ZLYME_BT_POWERED="$work/powered"
export IFACE=wlan0

printf 'wlan\n' > "$work/rfkill/rfkill0/type"
printf '1\n' > "$work/rfkill/rfkill0/state"
printf 'bluetooth\n' > "$work/rfkill/rfkill1/type"
printf '1\n' > "$work/rfkill/rfkill1/state"
printf 'on\n' > "$work/state/wifi"
printf 'on\n' > "$work/state/bluetooth"
printf 'true\n' > "$work/powered"
: > "$work/order.log"

cat >"$work/bin/zlyme-ctl" <<'EOF'
#!/bin/sh
state=${ZLYME_CTL_STATE:?}
case "${1:-}" in
	want) [ "$(cat "$state/${2:-}" 2>/dev/null || true)" = on ] ;;
	set) printf '%s\n' "${3:-}" > "$state/${2:-}" ;;
	get) cat "$state/${2:-}" ;;
	*) exit 1 ;;
esac
EOF

cat >"$work/bin/zlyme-combo" <<'EOF'
#!/bin/sh
log=${ZLYME_RADIO_LOG:?}
printf 'combo %s\n' "$1" >> "$log"
case "$1" in
	wlan-on) printf '1\n' > "${ZLYME_RFKILL_SYS}/rfkill0/state" ;;
	wlan-off) printf '0\n' > "${ZLYME_RFKILL_SYS}/rfkill0/state" ;;
	bt-on) printf '1\n' > "${ZLYME_RFKILL_SYS}/rfkill1/state" ;;
	bt-off) printf '0\n' > "${ZLYME_RFKILL_SYS}/rfkill1/state" ;;
esac
exit 0
EOF
export ZLYME_RFKILL_SYS="$work/rfkill"

cat >"$work/init/S30wifi" <<'EOF'
#!/bin/sh
log=${ZLYME_RADIO_LOG:?}
printf 's30 %s\n' "$1" >> "$log"
case "$1" in
	start)
		[ "$(cat "${ZLYME_CTL_STATE}/wifi")" = on ] || exit 0
		"${ZLYME_COMBO_BIN}" wlan-on
		mkdir -p /sys/class/net/wlan0
		;;
	stop)
		"${ZLYME_COMBO_BIN}" wlan-off
		rm -rf /sys/class/net/wlan0
		;;
esac
EOF

cat >"$work/init/S35btusb" <<'EOF'
#!/bin/sh
log=${ZLYME_RADIO_LOG:?}
printf 's35 %s\n' "$1" >> "$log"
case "$1" in
	start)
		[ "$(cat "${ZLYME_CTL_STATE}/bluetooth")" = on ] || exit 0
		"${ZLYME_COMBO_BIN}" bt-on
		mkdir -p "${ZLYME_BT_HCI}"
		;;
	stop)
		"${ZLYME_COMBO_BIN}" bt-off
		rm -rf "${ZLYME_BT_HCI}"
		;;
esac
EOF

cat >"$work/init/S40bluetoothd" <<'EOF'
#!/bin/sh
log=${ZLYME_RADIO_LOG:?}
printf 's40 %s\n' "$1" >> "$log"
case "$1" in
	start)
		[ "$(cat "${ZLYME_CTL_STATE}/bluetooth")" = on ] || exit 0
		PATH="${ZLYME_BT_PATH:?}" ZLYME_BT_HCI="${ZLYME_BT_HCI}" \
			"${ZLYME_BT_BIN}" adapter-on
		;;
	stop)
		PATH="${ZLYME_BT_PATH:?}" ZLYME_BT_HCI="${ZLYME_BT_HCI}" \
			"${ZLYME_BT_BIN}" adapter-off || true
		;;
esac
EOF

cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
state=${ZLYME_BT_POWERED:?}
case " $* " in
	*Powered*boolean:false*) printf 'false\n' > "$state" ;;
	*Powered*boolean:true*) printf 'true\n' > "$state" ;;
esac
case " $* " in
	*' string:Pairable '*) printf 'variant boolean true\n' ;;
	*' string:Powered '*)
		if [ "$(cat "$state")" = false ]; then
			printf 'variant boolean false\n'
		else
			printf 'variant boolean true\n'
		fi
		;;
	*) printf 'variant boolean true\n' ;;
esac
exit 0
EOF

cat >"$work/bin/bluetoothctl" <<'EOF'
#!/bin/sh
exit 0
EOF
cat >"$work/bin/start-stop-daemon" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod 0755 "$work/bin/zlyme-ctl" "$work/bin/zlyme-combo" "$work/bin/dbus-send" \
	"$work/bin/bluetoothctl" "$work/bin/start-stop-daemon" \
	"$work/init/S30wifi" "$work/init/S35btusb" \
	"$work/init/S40bluetoothd"

export ZLYME_COMBO_BIN="$work/bin/zlyme-combo"
export ZLYME_BT_BIN="$BT"
export ZLYME_BT_PATH="$work/bin:$work/bbpath:$PATH"

expect_order() {
	got=$(tr '\n' ' ' < "$work/order.log" | sed 's/[[:space:]]*$//')
	[ "$got" = "$1" ] || fail "order '$got' != '$1'"
}

both_off() {
	printf 'off\n' > "$work/state/wifi"
	printf 'off\n' > "$work/state/bluetooth"
	printf '0\n' > "$work/rfkill/rfkill0/state"
	printf '0\n' > "$work/rfkill/rfkill1/state"
	printf 'false\n' > "$work/powered"
	rm -rf /sys/class/net/wlan0
	rm -rf "$work/hci0"
	: > "$work/order.log"
}

# Both radios off to Wi-Fi only.
both_off
"$WIFI" enable || fail "wifi enable from both off failed"
[ "$(cat "$work/state/wifi")" = on ] || fail "wifi enable did not save wifi on"
[ "$(cat "$work/rfkill/rfkill0/state")" = 1 ] || fail "wifi enable did not unblock wlan"
[ "$(cat "$work/rfkill/rfkill1/state")" = 0 ] || fail "wifi enable changed Bluetooth rfkill"
expect_order "s30 start combo wlan-on"
if [ "${ZLYME_RADIO_TEST_FIRST_ONLY:-}" = 1 ]; then
	echo "radio-lifecycle first path ok"
	exit 0
fi

# Both radios off to Bluetooth only. Enable from a missing HCI state.
both_off
"$BT" enable || fail "bluetooth enable from missing HCI failed"
[ "$(cat "$work/state/bluetooth")" = on ] || fail "bluetooth enable did not save bluetooth on"
[ "$(cat "$work/rfkill/rfkill1/state")" = 1 ] || fail "bluetooth enable did not unblock bluetooth"
[ "$(cat "$work/rfkill/rfkill0/state")" = 0 ] || fail "bluetooth enable changed Wi-Fi rfkill"
[ -d "$work/hci0" ] || fail "bluetooth enable did not create hci0"
grep -q '^s35 start$' "$work/order.log" || fail "bluetooth enable did not start S35btusb"
grep -q '^s40 start$' "$work/order.log" || fail "bluetooth enable did not start S40bluetoothd"
grep -q '^combo bt-on$' "$work/order.log" || fail "Bluetooth-only start did not load combo firmware"

# Wi-Fi only to both enabled.
"$WIFI" enable || fail "wifi enable from Bluetooth only failed"
[ "$(cat "$work/rfkill/rfkill1/state")" = 1 ] || fail "wifi enable blocked active Bluetooth"
[ "$(cat "$work/rfkill/rfkill0/state")" = 1 ] || fail "wifi enable did not unblock wlan"

# Complete Bluetooth disable while Wi-Fi stays up.
: > "$work/order.log"
"$BT" disable || fail "bluetooth disable failed"
[ "$(cat "$work/state/bluetooth")" = off ] || fail "bluetooth disable left the flag on"
[ "$(cat "$work/rfkill/rfkill1/state")" = 0 ] || fail "bluetooth disable left Bluetooth unblocked"
[ "$(cat "$work/rfkill/rfkill0/state")" = 1 ] || fail "bluetooth disable blocked active Wi-Fi"
awk '
	/^s40 stop$/ { bt = NR }
	/^s35 stop$/ { hw = NR }
	END { exit !(bt && hw && bt < hw) }
' "$work/order.log" || fail "disable did not stop BlueZ before btusb"

# Wi-Fi disable after Bluetooth is already off.
"$WIFI" disable || fail "wifi disable failed"
[ "$(cat "$work/state/wifi")" = off ] || fail "wifi disable left the flag on"
[ "$(cat "$work/rfkill/rfkill0/state")" = 0 ] || fail "wifi disable left Wi-Fi unblocked"

# Repeated already-effective requests stay successful.
"$WIFI" enable || fail "repeated wifi enable failed"
"$BT" enable || fail "repeated bluetooth enable failed"
"$WIFI" enable || fail "second wifi enable failed"
"$BT" enable || fail "second bluetooth enable failed"

# Missing helper fails closed.
if ZLYME_BT_S35="$work/missing-s35" "$BT" enable; then
	fail "enable succeeded without S35btusb"
fi
if ZLYME_BT_S40="$work/missing-s40" "$BT" enable; then
	fail "enable succeeded without S40bluetoothd"
fi
if ZLYME_WIFI_S30="$work/missing-s30" "$WIFI" enable; then
	fail "wifi enable succeeded without S30wifi"
fi
if ZLYME_WIFI_S30="$work/missing-s30" "$WIFI" disable; then
	fail "wifi disable succeeded without S30wifi"
fi

# Missing S30wifi must not fall back to the NextUI wrapper. That wrapper
# now calls zlyme-wifi, so a fallback would recurse.
mkdir -p "$work/system/etc/wifi"
cat >"$work/system/etc/wifi/wifi_init.sh" <<EOF
#!/bin/sh
printf 'wifi_init %s\n' "\$1" >> "$work/wifi-init-fallback.log"
exit 0
EOF
chmod 0755 "$work/system/etc/wifi/wifi_init.sh"
: > "$work/wifi-init-fallback.log"
: > "$work/order.log"
if SYSTEM_PATH="$work/system" ZLYME_WIFI_S30="$work/missing-s30" "$WIFI" enable; then
	fail "wifi enable succeeded through a missing S30wifi fallback"
fi
if SYSTEM_PATH="$work/system" ZLYME_WIFI_S30="$work/missing-s30" "$WIFI" disable; then
	fail "wifi disable succeeded through a missing S30wifi fallback"
fi
[ ! -s "$work/wifi-init-fallback.log" ] || fail "missing S30wifi executed wifi_init.sh"
[ ! -s "$work/order.log" ] || fail "missing S30wifi started an init script"
grep -q 'SYSTEM_PATH' "$WIFI" && fail "zlyme-wifi still falls back through SYSTEM_PATH"

# A missing or unusable preference helper, or a failed preference write,
# must fail before S30wifi starts. The isolated PATH has no fixture
# helper; /usr/sbin/zlyme-ctl is the fail-closed sentinel.
mv "$work/bin/zlyme-ctl" "$work/zlyme-ctl.saved"
: > "$work/order.log"
if PATH="$work/bin:$work/bbpath" "$WIFI" enable; then
	fail "wifi enable succeeded without a usable zlyme-ctl"
fi
if PATH="$work/bin:$work/bbpath" "$WIFI" disable; then
	fail "wifi disable succeeded without a usable zlyme-ctl"
fi
[ ! -s "$work/order.log" ] || fail "unusable zlyme-ctl still started S30wifi"
mv "$work/zlyme-ctl.saved" "$work/bin/zlyme-ctl"
cat >"$work/bin/zlyme-ctl" <<'EOF'
#!/bin/sh
state=${ZLYME_CTL_STATE:?}
case "${1:-}" in
	want) [ "$(cat "$state/${2:-}" 2>/dev/null || true)" = on ] ;;
	set) exit 1 ;;
	get) cat "$state/${2:-}" ;;
	*) exit 1 ;;
esac
EOF
chmod 0755 "$work/bin/zlyme-ctl"
printf 'off\n' > "$work/state/wifi"
: > "$work/order.log"
if "$WIFI" enable; then
	fail "wifi enable succeeded after a failed preference write"
fi
[ "$(cat "$work/state/wifi")" = off ] || fail "failed wifi enable still saved the flag"
[ ! -s "$work/order.log" ] || fail "failed wifi preference write still started S30wifi"
printf 'on\n' > "$work/state/wifi"
if "$WIFI" disable; then
	fail "wifi disable succeeded after a failed preference write"
fi
[ "$(cat "$work/state/wifi")" = on ] || fail "failed wifi disable still saved the flag"
[ ! -s "$work/order.log" ] || fail "failed wifi preference write still stopped S30wifi"
cat >"$work/bin/zlyme-ctl" <<'EOF'
#!/bin/sh
state=${ZLYME_CTL_STATE:?}
case "${1:-}" in
	want) [ "$(cat "$state/${2:-}" 2>/dev/null || true)" = on ] ;;
	set) printf '%s\n' "${3:-}" > "$state/${2:-}" ;;
	get) cat "$state/${2:-}" ;;
	*) exit 1 ;;
esac
EOF
chmod 0755 "$work/bin/zlyme-ctl"

# Failed initialization is a failed enable.
cat >"$work/init/S35fail" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod 0755 "$work/init/S35fail"
if ZLYME_BT_S35="$work/init/S35fail" "$BT" enable; then
	fail "enable succeeded after S35btusb failed"
fi

# NextUI wrappers call the same helpers.
sed -e "s|/usr/sbin/zlyme-bluetooth|$BT|g" \
	-e "/zlyme.conf/d" "$BTINIT" > "$work/bt_init.sh"
sed -e "s|/usr/sbin/zlyme-wifi|$WIFI|g" \
	-e "/zlyme.conf/d" "$WIFIINIT" > "$work/wifi_init.sh"
chmod 0755 "$work/bt_init.sh" "$work/wifi_init.sh"
both_off
"$work/wifi_init.sh" start || fail "NextUI wifi start failed"
[ "$(cat "$work/state/wifi")" = on ] || fail "NextUI wifi start did not save wifi on"
"$work/bt_init.sh" start || fail "NextUI bluetooth start failed"
[ "$(cat "$work/state/bluetooth")" = on ] || fail "NextUI bluetooth start did not save bluetooth on"
"$work/bt_init.sh" stop || fail "NextUI bluetooth stop failed"
[ "$(cat "$work/state/bluetooth")" = off ] || fail "NextUI bluetooth stop left the flag on"
"$work/wifi_init.sh" stop || fail "NextUI wifi stop failed"
[ "$(cat "$work/state/wifi")" = off ] || fail "NextUI wifi stop left the flag on"

# Suspend preserves saved flags and stops Bluetooth before Wi-Fi.
# Production radios uses absolute init paths. Rewrite a fixture copy.
sed -e "s|/usr/sbin/zlyme-bluetooth|$BT|g" \
	-e "s|/etc/init.d/S40bluetoothd|$work/init/S40bluetoothd|g" \
	-e "s|/etc/init.d/S30wifi|$work/init/S30wifi|g" \
	-e "s|/etc/init.d/S35btusb|$work/init/S35btusb|g" \
	-e "s|/etc/init.d/S49ntp|$work/init/S49ntp|g" \
	"$RADIOS" > "$work/zlyme-radios"
chmod 0755 "$work/zlyme-radios"
cat >"$work/init/S49ntp" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod 0755 "$work/init/S49ntp"
printf 'on\n' > "$work/state/wifi"
printf 'on\n' > "$work/state/bluetooth"
: > "$work/order.log"
"$work/zlyme-radios" pre || fail "pre failed"
[ "$(cat "$work/state/wifi")" = on ] || fail "pre cleared the Wi-Fi flag"
[ "$(cat "$work/state/bluetooth")" = on ] || fail "pre cleared the Bluetooth flag"
awk '
	/^s40 stop$/ { bt = NR }
	/^s30 stop$/ { wifi = NR }
	END { exit !(bt && wifi && bt < wifi) }
' "$work/order.log" || fail "pre did not stop Bluetooth before Wi-Fi"

: > "$work/order.log"
"$work/zlyme-radios" resume || fail "resume failed"
awk '
	/^s30 start$/ { wifi = NR }
	/^s35 start$/ { hw = NR }
	/^s40 start$/ { bt = NR }
	END { exit !(wifi && hw && bt && wifi < hw && hw < bt) }
' "$work/order.log" || fail "resume did not start Wi-Fi before Bluetooth"

# Production helpers no longer depend on the rejected coordinator.
grep -q 'ZLYME_RADIO_INNER' "$WIFI" "$BT" "$COMBO" \
	"$ROOT/board/my355/fsoverlay/etc/init.d/S30wifi" \
	"$ROOT/board/my355/fsoverlay/etc/init.d/S35btusb" \
	"$ROOT/board/my355/fsoverlay/etc/init.d/S40bluetoothd" && \
	fail "selected helpers still require coordinator re-entry"
grep -q 'wifi-enable\|bt-enable\|zlyme-radios boot' "$WIFI" "$BT" \
	"$ROOT/board/my355/fsoverlay/etc/init.d/rc.late" && \
	fail "selected helpers still call coordinator verbs"

if ! flock -n "$work/enable.lock" -c 'exit 0'; then
	fail "lifecycle tests left the Bluetooth lock held"
fi

echo "radio-lifecycle ok"
