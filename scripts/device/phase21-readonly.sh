#!/bin/sh
# Read-only Phase 21 observations. Safe on a live SSH session:
# no Wi-Fi change, no modeset, no process kill, no /boot remount,
# no OTA install, no configuration restore.
#
# This fixture does not run unless the installed root hash is named.
# Host tests and CI do not invoke it.
set -eu

say() {
	printf '%s\n' "$*"
}

fail() {
	printf 'phase21-readonly: %s\n' "$*" >&2
	exit 1
}

[ "${ZLYME_HARDWARE_ACCEPT:-}" = 1 ] || fail "set ZLYME_HARDWARE_ACCEPT=1 after an identified install"
[ -n "${ZLYME_EXPECTED_ROOT_SHA256:-}" ] || fail "name the expected installed root SHA-256"
case "$ZLYME_EXPECTED_ROOT_SHA256" in
	*[!0-9a-f]* | "") fail "expected root hash is not lowercase hex" ;;
esac
[ "${#ZLYME_EXPECTED_ROOT_SHA256}" -eq 64 ] || fail "expected root hash is not 64 hex digits"

say "-- identity"
if [ -r /etc/os-release ]; then
	# shellcheck disable=SC1091
	. /etc/os-release
	say "name=${NAME:-} version=${VERSION:-} device=${HW_DEVICE:-}"
fi
say "kernel=$(uname -r)"
if [ -r /usr/share/zlyme/version ]; then
	printf 'zlyme_version='
	cat /usr/share/zlyme/version
fi
if [ -r /usr/share/zlyme/frontend ]; then
	printf 'frontend='
	cat /usr/share/zlyme/frontend
fi
if [ -r /proc/device-tree/chosen/u-boot,version ]; then
	printf 'uboot='
	tr -d '\0' < /proc/device-tree/chosen/u-boot,version
	printf '\n'
fi

say "-- boot"
grep ' /boot ' /proc/mounts || say "boot not mounted"
[ -f /boot/zlyme ] || fail "installed root is missing"
got=$(sha256sum /boot/zlyme | awk '{ print $1 }')
say "root=$got"
[ "$got" = "$ZLYME_EXPECTED_ROOT_SHA256" ] || fail "installed root does not match the named candidate"
ls /boot/*.dtb 2>/dev/null || true

say "-- session"
ps | awk '/zlyme-ui|nextui|zlyme-session|zlyme-keylidmon|pipewire|inputplumber|sshd/ && !/awk/ { print }'
if [ -r /run/zlyme/frontend-ready ]; then
	say "frontend-ready=$(tr '\n' ' ' < /run/zlyme/frontend-ready)"
else
	say "frontend-ready absent"
fi
if [ -r /run/zlyme/idle-suspend ]; then
	say "idle-suspend present"
else
	say "idle-suspend absent"
fi

say "-- helpers"
for helper in /usr/sbin/zlyme-ra-account /usr/sbin/zlyme-update \
	/usr/sbin/zlyme-release-preview /usr/sbin/zlyme-pak-spawn \
	/usr/bin/zlyme-ui /usr/bin/ra-run /usr/bin/portmaster \
	/usr/bin/moonlight /usr/lib/zlyme/moonlight/zlyme-moonlight-ui \
	/usr/lib/zlyme/music-player/musicplayer.elf \
	/usr/lib/zlyme/zcrapegoat/zcrapegoat \
	/usr/lib/zlyme/usb-transfer-launch; do
	if [ -e "$helper" ]; then
		say "present $helper"
	else
		say "missing $helper"
	fi
done

say "-- update"
if [ -x /usr/sbin/zlyme-update ]; then
	/usr/sbin/zlyme-update status || say "update status failed"
fi
if [ -e /storage/.update/uboot-migrate ]; then
	say "uboot-migrate present"
else
	say "uboot-migrate absent"
fi

say "-- power"
if [ -r /sys/class/power_supply/battery/capacity ]; then
	printf 'battery='
	cat /sys/class/power_supply/battery/capacity
fi
if [ -r /sys/class/power_supply/charger/online ]; then
	printf 'charger='
	cat /sys/class/power_supply/charger/online
fi

say "-- radios"
if [ -x /usr/sbin/zlyme-wifi ]; then
	/usr/sbin/zlyme-wifi status || say "wifi status failed"
fi
if [ -x /usr/sbin/zlyme-bluetooth ]; then
	/usr/sbin/zlyme-bluetooth status || say "bluetooth status failed"
fi

say "-- audio"
if [ -x /usr/sbin/zlyme-audio ]; then
	/usr/sbin/zlyme-audio get || say "audio get failed"
fi

say "-- storage"
df -h /storage /boot 2>/dev/null || true
if [ -r /run/zlyme/libraries ]; then
	say "libraries:"
	cat /run/zlyme/libraries
fi

say "phase21-readonly done"
